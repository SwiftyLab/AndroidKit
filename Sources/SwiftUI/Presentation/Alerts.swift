// alert and confirmationDialog: UIAlertControllers made from the buttons in the actions.
import UIKit

struct _AlertSpec {
    var title: String
    var message: String?
    var buttons: [(title: String, role: ButtonRole?, action: @MainActor () -> Void)]
}

struct _AlertModifier: ViewModifier, _PrimitiveModifier {
    let isPresented: Binding<Bool>
    let style: UIAlertController.Style
    let spec: @MainActor (EnvironmentValues) -> _AlertSpec
    typealias Body = Never
    func makeNode() -> ViewNode { AlertNode() }
}

@MainActor final class AlertNode: ModifierNode<_AlertModifier> {
    override var isTransparent: Bool { true }
    private weak var presented: UIAlertController?
    private var isShowing = false

    override func didUpdateContent() {
        host?.afterLayout { [weak self] in self?.apply() }
    }

    private func apply() {
        guard isMounted else { return }
        let wanted = modifier.isPresented.wrappedValue
        if wanted, !isShowing {
            guard let presenter = presentingController(for: self) else { return }
            let spec = modifier.spec(environment)
            let alert = UIAlertController(title: spec.title.isEmpty ? nil : spec.title, message: spec.message, preferredStyle: modifier.style)
            var buttons = spec.buttons
            if buttons.isEmpty { buttons = [("OK", .cancel, {})] }
            let binding = modifier.isPresented
            for button in buttons {
                let style: UIAlertAction.Style = switch button.role {
                case .some(.cancel): .cancel
                case .some(.destructive): .destructive
                default: .default
                }
                alert.addAction(UIAlertAction(title: button.title, style: style) { [weak self] _ in
                    self?.isShowing = false
                    if binding.wrappedValue { binding.wrappedValue = false }
                    button.action()
                })
            }
            if modifier.style == .actionSheet, !buttons.contains(where: { $0.role == .cancel }) {
                alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in
                    self?.isShowing = false
                    if binding.wrappedValue { binding.wrappedValue = false }
                })
            }
            isShowing = true
            presented = alert
            presenter.present(alert, animated: true)
        } else if !wanted, isShowing {
            isShowing = false
            presented?.dismiss(animated: true)
        }
    }

    override func didUnmount() { if isShowing { presented?.dismiss(animated: false) } }
}

extension View {
    func _alert<A: View, M: View>(_ title: Text, isPresented: Binding<Bool>, style: UIAlertController.Style, actions: @escaping () -> A, message: @escaping () -> M) -> some View {
        modifier(_AlertModifier(isPresented: isPresented, style: style) { environment in
            _AlertSpec(title: title.plainString(in: environment),
                       message: ViewInspection.text(in: message(), environment: environment),
                       buttons: ViewInspection.buttons(in: actions(), environment: environment))
        })
    }

    /// Shows an alert with the buttons in `actions` while `isPresented` is true.
    public func alert<A: View>(_ title: Text, isPresented: Binding<Bool>, @ViewBuilder actions: @escaping () -> A) -> some View {
        _alert(title, isPresented: isPresented, style: .alert, actions: actions) { EmptyView() }
    }

    public func alert<A: View, M: View>(_ title: Text, isPresented: Binding<Bool>, @ViewBuilder actions: @escaping () -> A, @ViewBuilder message: @escaping () -> M) -> some View {
        _alert(title, isPresented: isPresented, style: .alert, actions: actions, message: message)
    }

    public func alert<A: View>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: @escaping () -> A) -> some View {
        alert(Text(titleKey), isPresented: isPresented, actions: actions)
    }

    public func alert<A: View, M: View>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: @escaping () -> A, @ViewBuilder message: @escaping () -> M) -> some View {
        alert(Text(titleKey), isPresented: isPresented, actions: actions, message: message)
    }

    @_disfavoredOverload
    public func alert<S: StringProtocol, A: View>(_ title: S, isPresented: Binding<Bool>, @ViewBuilder actions: @escaping () -> A) -> some View {
        alert(Text(title), isPresented: isPresented, actions: actions)
    }

    @_disfavoredOverload
    public func alert<S: StringProtocol, A: View, M: View>(_ title: S, isPresented: Binding<Bool>, @ViewBuilder actions: @escaping () -> A, @ViewBuilder message: @escaping () -> M) -> some View {
        alert(Text(title), isPresented: isPresented, actions: actions, message: message)
    }

    /// Shows an alert for `data` while `isPresented` is true and `data` isn't nil.
    public func alert<A: View, M: View, T>(_ title: Text, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: @escaping (T) -> A, @ViewBuilder message: @escaping (T) -> M) -> some View {
        let shown = Binding(get: { isPresented.wrappedValue && data != nil }, set: { isPresented.wrappedValue = $0 })
        return _alert(title, isPresented: shown, style: .alert,
                      actions: { data.map { AnyView(actions($0)) } ?? AnyView(EmptyView()) },
                      message: { data.map { AnyView(message($0)) } ?? AnyView(EmptyView()) })
    }

    public func alert<A: View, T>(_ title: Text, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: @escaping (T) -> A) -> some View {
        alert(title, isPresented: isPresented, presenting: data, actions: actions) { _ in EmptyView() }
    }

    public func alert<A: View, M: View, T>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: @escaping (T) -> A, @ViewBuilder message: @escaping (T) -> M) -> some View {
        alert(Text(titleKey), isPresented: isPresented, presenting: data, actions: actions, message: message)
    }

    public func alert<A: View, T>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: @escaping (T) -> A) -> some View {
        alert(Text(titleKey), isPresented: isPresented, presenting: data, actions: actions)
    }

    @_disfavoredOverload
    public func alert<S: StringProtocol, A: View, M: View, T>(_ title: S, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: @escaping (T) -> A, @ViewBuilder message: @escaping (T) -> M) -> some View {
        alert(Text(title), isPresented: isPresented, presenting: data, actions: actions, message: message)
    }

    /// Shows an alert for an error, titled with its description.
    public func alert<E: LocalizedError, A: View>(isPresented: Binding<Bool>, error: E?, @ViewBuilder actions: @escaping () -> A) -> some View {
        _alert(Text(verbatim: error?.errorDescription ?? ""), isPresented: isPresented, style: .alert, actions: actions) {
            Text(verbatim: error?.recoverySuggestion ?? "")
        }
    }

    public func alert<E: LocalizedError, A: View, M: View>(isPresented: Binding<Bool>, error: E?, @ViewBuilder actions: @escaping (E) -> A, @ViewBuilder message: @escaping (E) -> M) -> some View {
        alert(Text(verbatim: error?.errorDescription ?? ""), isPresented: isPresented, presenting: error, actions: actions, message: message)
    }

    /// Shows an action sheet with the buttons in `actions` while `isPresented` is true.
    public func confirmationDialog<A: View>(_ title: Text, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: @escaping () -> A) -> some View {
        _alert(titleVisibility == .visible ? title : Text(verbatim: ""), isPresented: isPresented, style: .actionSheet, actions: actions) { EmptyView() }
    }

    public func confirmationDialog<A: View, M: View>(_ title: Text, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: @escaping () -> A, @ViewBuilder message: @escaping () -> M) -> some View {
        _alert(titleVisibility == .visible ? title : Text(verbatim: ""), isPresented: isPresented, style: .actionSheet, actions: actions, message: message)
    }

    public func confirmationDialog<A: View>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: @escaping () -> A) -> some View {
        confirmationDialog(Text(titleKey), isPresented: isPresented, titleVisibility: titleVisibility, actions: actions)
    }

    public func confirmationDialog<A: View, M: View>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: @escaping () -> A, @ViewBuilder message: @escaping () -> M) -> some View {
        confirmationDialog(Text(titleKey), isPresented: isPresented, titleVisibility: titleVisibility, actions: actions, message: message)
    }

    @_disfavoredOverload
    public func confirmationDialog<S: StringProtocol, A: View>(_ title: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: @escaping () -> A) -> some View {
        confirmationDialog(Text(title), isPresented: isPresented, titleVisibility: titleVisibility, actions: actions)
    }

    public func confirmationDialog<A: View, M: View, T>(_ title: Text, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting data: T?, @ViewBuilder actions: @escaping (T) -> A, @ViewBuilder message: @escaping (T) -> M) -> some View {
        let shown = Binding(get: { isPresented.wrappedValue && data != nil }, set: { isPresented.wrappedValue = $0 })
        return _alert(titleVisibility == .visible ? title : Text(verbatim: ""), isPresented: shown, style: .actionSheet,
                      actions: { data.map { AnyView(actions($0)) } ?? AnyView(EmptyView()) },
                      message: { data.map { AnyView(message($0)) } ?? AnyView(EmptyView()) })
    }

    // MARK: The older Alert

    /// Shows `content()` while `isPresented` is true.
    public func alert(isPresented: Binding<Bool>, content: @escaping () -> Alert) -> some View {
        modifier(_AlertModifier(isPresented: isPresented, style: .alert) { environment in content().spec(environment) })
    }

    /// Shows the alert for the item while it isn't nil.
    public func alert<Item: Identifiable>(item: Binding<Item?>, content: @escaping (Item) -> Alert) -> some View {
        modifier(_AlertModifier(isPresented: _presence(item), style: .alert) { environment in
            item.wrappedValue.map { content($0).spec(environment) } ?? _AlertSpec(title: "", buttons: [])
        })
    }
}

/// An alert's description, for `alert(isPresented:content:)`.
public struct Alert {
    let title: Text
    let message: Text?
    let buttons: [Button]

    public init(title: Text, message: Text? = nil, dismissButton: Button? = nil) {
        self.title = title
        self.message = message
        buttons = dismissButton.map { [$0] } ?? []
    }

    public init(title: Text, message: Text? = nil, primaryButton: Button, secondaryButton: Button) {
        self.title = title
        self.message = message
        buttons = [primaryButton, secondaryButton]
    }

    /// A button in an alert.
    public struct Button {
        let label: Text?
        let role: ButtonRole?
        let action: (() -> Void)?

        public static func `default`(_ label: Text, action: (() -> Void)? = {}) -> Button { Button(label: label, role: nil, action: action) }
        public static func cancel(_ label: Text, action: (() -> Void)? = {}) -> Button { Button(label: label, role: .cancel, action: action) }
        public static func cancel(_ action: (() -> Void)? = {}) -> Button { Button(label: nil, role: .cancel, action: action) }
        public static func destructive(_ label: Text, action: (() -> Void)? = {}) -> Button { Button(label: label, role: .destructive, action: action) }
    }

    @MainActor func spec(_ environment: EnvironmentValues) -> _AlertSpec {
        _AlertSpec(title: title.plainString(in: environment), message: message?.plainString(in: environment),
                   buttons: buttons.map { button in
                       let action = button.action
                       return (button.label?.plainString(in: environment) ?? "Cancel", button.role, { action?() })
                   })
    }
}
