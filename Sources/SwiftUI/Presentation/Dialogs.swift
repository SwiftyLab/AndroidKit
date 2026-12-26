// More alerts and confirmation dialogs (for an item, an error, or before a sheet is dismissed), action sheets,
// inspectors shown as sheets, and custom sheet heights.
import UIKit

// MARK: Alerts for an item or an error

extension View {
    /// An alert's spec for the item `data` holds, with its actions and message made now.
    fileprivate func _itemAlert<T>(_ title: Text, data: Binding<T?>, style: UIAlertController.Style, actions: AnyView?, message: AnyView?) -> some View {
        modifier(_AlertModifier(isPresented: _presence(data), style: style) { environment in
            _AlertSpec(title: title.plainString(in: environment),
                       message: message.flatMap { ViewInspection.text(in: $0, environment: environment) },
                       buttons: actions.map { ViewInspection.buttons(in: $0, environment: environment) } ?? [])
        })
    }

    public func alert<A, T>(_ titleKey: LocalizedStringKey, item data: Binding<T?>, @ViewBuilder actions: (T) -> A) -> some View where A: View {
        alert(Text(titleKey), item: data, actions: actions)
    }

    @_disfavoredOverload
    public func alert<A, T>(_ titleResource: LocalizedStringResource, item data: Binding<T?>, @ViewBuilder actions: (T) -> A) -> some View where A: View {
        alert(Text(titleResource), item: data, actions: actions)
    }

    @_disfavoredOverload
    public func alert<S, A, T>(_ title: S, item data: Binding<T?>, @ViewBuilder actions: (T) -> A) -> some View where S: StringProtocol, A: View {
        alert(Text(title), item: data, actions: actions)
    }

    /// Shows an alert while `data` holds an item, with actions made for it.
    public func alert<A, T>(_ title: Text, item data: Binding<T?>, @ViewBuilder actions: (T) -> A) -> some View where A: View {
        let actions = data.wrappedValue.map { AnyView(actions($0)) }
        return _itemAlert(title, data: data, style: .alert, actions: actions, message: nil)
    }

    public func alert<A, M, T>(_ titleKey: LocalizedStringKey, item data: Binding<T?>, @ViewBuilder actions: (T) -> A,
                                           @ViewBuilder message: (T) -> M) -> some View where A: View, M: View {
        alert(Text(titleKey), item: data, actions: actions, message: message)
    }

    @_disfavoredOverload
    public func alert<A, M, T>(_ titleResource: LocalizedStringResource, item data: Binding<T?>, @ViewBuilder actions: (T) -> A,
                                           @ViewBuilder message: (T) -> M) -> some View where A: View, M: View {
        alert(Text(titleResource), item: data, actions: actions, message: message)
    }

    @_disfavoredOverload
    public func alert<S, A, M, T>(_ title: S, item data: Binding<T?>, @ViewBuilder actions: (T) -> A,
                                              @ViewBuilder message: (T) -> M) -> some View where S: StringProtocol, A: View, M: View {
        alert(Text(title), item: data, actions: actions, message: message)
    }

    /// Shows an alert while `data` holds an item, with actions and a message made for it.
    public func alert<A, M, T>(_ title: Text, item data: Binding<T?>, @ViewBuilder actions: (T) -> A,
                                           @ViewBuilder message: (T) -> M) -> some View where A: View, M: View {
        let actions = data.wrappedValue.map { AnyView(actions($0)) }
        let message = data.wrappedValue.map { AnyView(message($0)) }
        return _itemAlert(title, data: data, style: .alert, actions: actions, message: message)
    }

    /// Shows an alert for the error `error` holds, titled with its description.
    public func alert<E, A>(error: Binding<E?>, @ViewBuilder actions: () -> A) -> some View where E: Error, A: View {
        let title = Text(verbatim: error.wrappedValue.map { Self._errorTitle($0) } ?? "")
        let actions = AnyView(actions())
        return _itemAlert(title, data: error, style: .alert, actions: actions, message: nil)
    }

    @_disfavoredOverload
    public func alert<E, A>(error: Binding<E?>, @ViewBuilder actions: () -> A) -> some View where E: LocalizedError, A: View {
        let title = Text(verbatim: error.wrappedValue.map { Self._errorTitle($0) } ?? "")
        let actions = AnyView(actions())
        return _itemAlert(title, data: error, style: .alert, actions: actions, message: nil)
    }

    /// Shows an alert for the error `error` holds, with actions and a message made for it.
    public func alert<E, A, M>(error: Binding<E?>, @ViewBuilder actions: (E) -> A, @ViewBuilder message: (E) -> M) -> some View
    where E: Error, A: View, M: View {
        let title = Text(verbatim: error.wrappedValue.map { Self._errorTitle($0) } ?? "")
        let actions = error.wrappedValue.map { AnyView(actions($0)) }
        let message = error.wrappedValue.map { AnyView(message($0)) }
        return _itemAlert(title, data: error, style: .alert, actions: actions, message: message)
    }

    @_disfavoredOverload
    public func alert<E, A, M>(error: Binding<E?>, @ViewBuilder actions: (E) -> A, @ViewBuilder message: (E) -> M) -> some View
    where E: LocalizedError, A: View, M: View {
        let title = Text(verbatim: error.wrappedValue.map { Self._errorTitle($0) } ?? "")
        let actions = error.wrappedValue.map { AnyView(actions($0)) }
        let message = error.wrappedValue.map { AnyView(message($0)) }
        return _itemAlert(title, data: error, style: .alert, actions: actions, message: message)
    }

    nonisolated static func _errorTitle(_ error: any Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}

// MARK: Confirmation dialogs

extension View {
    /// Shows a confirmation dialog with a message for `data` while `isPresented` is true and `data` isn't nil.
    public func confirmationDialog<A, M, T>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic,
                                            presenting data: T?, @ViewBuilder actions: @escaping (T) -> A,
                                            @ViewBuilder message: @escaping (T) -> M) -> some View where A: View, M: View {
        confirmationDialog(Text(titleKey), isPresented: isPresented, titleVisibility: titleVisibility, presenting: data, actions: actions, message: message)
    }

    @_disfavoredOverload
    public func confirmationDialog<A, M, T>(_ titleResource: LocalizedStringResource, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic,
                                            presenting data: T?, @ViewBuilder actions: @escaping (T) -> A,
                                            @ViewBuilder message: @escaping (T) -> M) -> some View where A: View, M: View {
        confirmationDialog(Text(titleResource), isPresented: isPresented, titleVisibility: titleVisibility, presenting: data, actions: actions, message: message)
    }

    @_disfavoredOverload
    public func confirmationDialog<S, A, M, T>(_ title: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic,
                                               presenting data: T?, @ViewBuilder actions: @escaping (T) -> A,
                                               @ViewBuilder message: @escaping (T) -> M) -> some View where S: StringProtocol, A: View, M: View {
        confirmationDialog(Text(title), isPresented: isPresented, titleVisibility: titleVisibility, presenting: data, actions: actions, message: message)
    }

    public func confirmationDialog<A, T>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic,
                                                     presenting data: T?, @ViewBuilder actions: (T) -> A) -> some View where A: View {
        confirmationDialog(Text(titleKey), isPresented: isPresented, titleVisibility: titleVisibility, presenting: data, actions: actions)
    }

    @_disfavoredOverload
    public func confirmationDialog<A, T>(_ titleResource: LocalizedStringResource, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic,
                                                     presenting data: T?, @ViewBuilder actions: (T) -> A) -> some View where A: View {
        confirmationDialog(Text(titleResource), isPresented: isPresented, titleVisibility: titleVisibility, presenting: data, actions: actions)
    }

    @_disfavoredOverload
    public func confirmationDialog<S, A, T>(_ title: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic,
                                                        presenting data: T?, @ViewBuilder actions: (T) -> A) -> some View where S: StringProtocol, A: View {
        confirmationDialog(Text(title), isPresented: isPresented, titleVisibility: titleVisibility, presenting: data, actions: actions)
    }

    /// Shows a confirmation dialog for `data` while `isPresented` is true and `data` isn't nil.
    public func confirmationDialog<A, T>(_ title: Text, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic,
                                                     presenting data: T?, @ViewBuilder actions: (T) -> A) -> some View where A: View {
        let actions = data.map { AnyView(actions($0)) }
        let present = data != nil
        let shown = Binding(get: { isPresented.wrappedValue && present }, set: { isPresented.wrappedValue = $0 })
        return modifier(_AlertModifier(isPresented: shown, style: .actionSheet) { environment in
            _AlertSpec(title: titleVisibility == .visible ? title.plainString(in: environment) : "", message: nil,
                       buttons: actions.map { ViewInspection.buttons(in: $0, environment: environment) } ?? [])
        })
    }

    public func confirmationDialog<A, T>(_ titleKey: LocalizedStringKey, item data: Binding<T?>, titleVisibility: Visibility = .automatic,
                                                     @ViewBuilder actions: (T) -> A) -> some View where A: View {
        confirmationDialog(Text(titleKey), item: data, titleVisibility: titleVisibility, actions: actions)
    }

    @_disfavoredOverload
    public func confirmationDialog<A, T>(_ titleResource: LocalizedStringResource, item data: Binding<T?>, titleVisibility: Visibility = .automatic,
                                                     @ViewBuilder actions: (T) -> A) -> some View where A: View {
        confirmationDialog(Text(titleResource), item: data, titleVisibility: titleVisibility, actions: actions)
    }

    @_disfavoredOverload
    public func confirmationDialog<S, A, T>(_ title: S, item data: Binding<T?>, titleVisibility: Visibility = .automatic,
                                                        @ViewBuilder actions: (T) -> A) -> some View where S: StringProtocol, A: View {
        confirmationDialog(Text(title), item: data, titleVisibility: titleVisibility, actions: actions)
    }

    /// Shows a confirmation dialog while `data` holds an item, with actions made for it.
    public func confirmationDialog<A, T>(_ title: Text, item data: Binding<T?>, titleVisibility: Visibility = .automatic,
                                                     @ViewBuilder actions: (T) -> A) -> some View where A: View {
        let actions = data.wrappedValue.map { AnyView(actions($0)) }
        return _itemAlert(titleVisibility == .visible ? title : Text(verbatim: ""), data: data, style: .actionSheet, actions: actions, message: nil)
    }

    public func confirmationDialog<A, M, T>(_ titleKey: LocalizedStringKey, item data: Binding<T?>, titleVisibility: Visibility = .automatic,
                                                        @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View where A: View, M: View {
        confirmationDialog(Text(titleKey), item: data, titleVisibility: titleVisibility, actions: actions, message: message)
    }

    @_disfavoredOverload
    public func confirmationDialog<A, M, T>(_ titleResource: LocalizedStringResource, item data: Binding<T?>, titleVisibility: Visibility = .automatic,
                                                        @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View where A: View, M: View {
        confirmationDialog(Text(titleResource), item: data, titleVisibility: titleVisibility, actions: actions, message: message)
    }

    @_disfavoredOverload
    public func confirmationDialog<S, A, M, T>(_ title: S, item data: Binding<T?>, titleVisibility: Visibility = .automatic,
                                                           @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View
    where S: StringProtocol, A: View, M: View {
        confirmationDialog(Text(title), item: data, titleVisibility: titleVisibility, actions: actions, message: message)
    }

    /// Shows a confirmation dialog while `data` holds an item, with actions and a message made for it.
    public func confirmationDialog<A, M, T>(_ title: Text, item data: Binding<T?>, titleVisibility: Visibility = .automatic,
                                                        @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View where A: View, M: View {
        let actions = data.wrappedValue.map { AnyView(actions($0)) }
        let message = data.wrappedValue.map { AnyView(message($0)) }
        return _itemAlert(titleVisibility == .visible ? title : Text(verbatim: ""), data: data, style: .actionSheet, actions: actions, message: message)
    }

    /// An icon for the dialogs inside: Android's alert dialogs show none.
    public func dialogIcon(_ icon: Image?) -> some View { self }

    /// A toggle in the dialogs inside that stops them showing again: Android's dialogs show none, so the binding
    /// stays as it is.
    public func dialogSuppressionToggle(_ titleKey: LocalizedStringKey, isSuppressed: Binding<Bool>) -> some View { self }
    @_disfavoredOverload
    public func dialogSuppressionToggle(_ titleResource: LocalizedStringResource, isSuppressed: Binding<Bool>) -> some View { self }
    @_disfavoredOverload
    public func dialogSuppressionToggle<S>(_ title: S, isSuppressed: Binding<Bool>) -> some View where S: StringProtocol { self }
    public func dialogSuppressionToggle(_ label: Text, isSuppressed: Binding<Bool>) -> some View { self }
    public func dialogSuppressionToggle(isSuppressed: Binding<Bool>) -> some View { self }
}

/// How serious a dialog is.
public struct DialogSeverity: Equatable, Sendable {
    let raw: Int
    public static let automatic = DialogSeverity(raw: 0)
    public static let critical = DialogSeverity(raw: 1)
    public static let standard = DialogSeverity(raw: 2)
    public static func == (a: DialogSeverity, b: DialogSeverity) -> Bool { a.raw == b.raw }
}

// MARK: Confirming a sheet's dismissal

struct _DismissalConfirmationModifier: ViewModifier, _PrimitiveModifier {
    let title: Text
    let shouldPresent: Bool
    let actions: AnyView
    let message: AnyView?
    typealias Body = Never
    func makeNode() -> ViewNode { DismissalConfirmationNode() }
}

/// While `shouldPresent`, keeps the sheet this view is in from being swiped or backed away, and asks with a
/// confirmation dialog of the actions instead.
@MainActor final class DismissalConfirmationNode: ModifierNode<_DismissalConfirmationModifier> {
    override var isTransparent: Bool { true }
    private let delegate = _DismissalConfirmationDelegate()

    override func didUpdateContent() {
        host?.afterLayout { [weak self] in self?.apply() }
    }

    private func apply() {
        guard isMounted, let controller = presentedController() else { return }
        delegate.node = self
        controller.isModalInPresentation = modifier.shouldPresent
        if let presentation = controller.presentationController, presentation.delegate !== delegate {
            delegate.previous = presentation.delegate
            presentation.delegate = delegate
        }
    }

    /// The controller presented with this view in it.
    private func presentedController() -> UIViewController? {
        var controller = viewController
        while let current = controller {
            if current.presentingViewController != nil, current.parent == nil { return current }
            controller = current.parent
        }
        return nil
    }

    func confirm(from controller: UIViewController) {
        let spec = _AlertSpec(title: modifier.title.plainString(in: environment),
                              message: modifier.message.flatMap { ViewInspection.text(in: $0, environment: environment) },
                              buttons: ViewInspection.buttons(in: modifier.actions, environment: environment))
        let alert = UIAlertController(title: spec.title.isEmpty ? nil : spec.title, message: spec.message, preferredStyle: .actionSheet)
        for button in spec.buttons {
            let style: UIAlertAction.Style = button.role == .cancel ? .cancel : button.role == .destructive ? .destructive : .default
            alert.addAction(UIAlertAction(title: button.title, style: style) { _ in button.action() })
        }
        if !spec.buttons.contains(where: { $0.role == .cancel }) { alert.addAction(UIAlertAction(title: "Cancel", style: .cancel)) }
        controller.present(alert, animated: true)
    }
}

@MainActor final class _DismissalConfirmationDelegate: NSObject, UIAdaptivePresentationControllerDelegate {
    weak var node: DismissalConfirmationNode?
    weak var previous: (any UIAdaptivePresentationControllerDelegate)?

    func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
        node?.confirm(from: presentationController.presentedViewController)
        previous?.presentationControllerDidAttemptToDismiss(presentationController)
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        previous?.presentationControllerDidDismiss(presentationController)
    }
}

extension View {
    public func dismissalConfirmationDialog<A>(_ titleKey: LocalizedStringKey, shouldPresent: Bool, @ViewBuilder actions: () -> A) -> some View where A: View {
        dismissalConfirmationDialog(Text(titleKey), shouldPresent: shouldPresent, actions: actions)
    }

    @_disfavoredOverload
    public func dismissalConfirmationDialog<A>(_ titleResource: LocalizedStringResource, shouldPresent: Bool, @ViewBuilder actions: () -> A) -> some View
    where A: View {
        dismissalConfirmationDialog(Text(titleResource), shouldPresent: shouldPresent, actions: actions)
    }

    @_disfavoredOverload
    public func dismissalConfirmationDialog<S, A>(_ title: S, shouldPresent: Bool, @ViewBuilder actions: () -> A) -> some View
    where S: StringProtocol, A: View {
        dismissalConfirmationDialog(Text(title), shouldPresent: shouldPresent, actions: actions)
    }

    /// While `shouldPresent`, swiping the sheet this view is in down, or Back, shows a dialog of `actions` instead
    /// of dismissing it.
    public func dismissalConfirmationDialog<A>(_ title: Text, shouldPresent: Bool, @ViewBuilder actions: () -> A) -> some View where A: View {
        let actions = AnyView(actions())
        return modifier(_DismissalConfirmationModifier(title: title, shouldPresent: shouldPresent, actions: actions, message: nil))
    }

    public func dismissalConfirmationDialog<A, M>(_ titleKey: LocalizedStringKey, shouldPresent: Bool, @ViewBuilder actions: () -> A,
                                                              @ViewBuilder message: () -> M) -> some View where A: View, M: View {
        dismissalConfirmationDialog(Text(titleKey), shouldPresent: shouldPresent, actions: actions, message: message)
    }

    @_disfavoredOverload
    public func dismissalConfirmationDialog<A, M>(_ titleResource: LocalizedStringResource, shouldPresent: Bool, @ViewBuilder actions: () -> A,
                                                              @ViewBuilder message: () -> M) -> some View where A: View, M: View {
        dismissalConfirmationDialog(Text(titleResource), shouldPresent: shouldPresent, actions: actions, message: message)
    }

    @_disfavoredOverload
    public func dismissalConfirmationDialog<S, A, M>(_ title: S, shouldPresent: Bool, @ViewBuilder actions: () -> A,
                                                                 @ViewBuilder message: () -> M) -> some View where S: StringProtocol, A: View, M: View {
        dismissalConfirmationDialog(Text(title), shouldPresent: shouldPresent, actions: actions, message: message)
    }

    public func dismissalConfirmationDialog<A, M>(_ title: Text, shouldPresent: Bool, @ViewBuilder actions: () -> A,
                                                              @ViewBuilder message: () -> M) -> some View where A: View, M: View {
        let actions = AnyView(actions())
        let message = AnyView(message())
        return modifier(_DismissalConfirmationModifier(title: title, shouldPresent: shouldPresent, actions: actions, message: message))
    }
}

// MARK: Action sheets

/// The older form of a confirmation dialog.
@available(*, deprecated, message: "use `confirmationDialog(title:isPresented:titleVisibility:presenting::actions:)`instead.")
public struct ActionSheet {
    let title: Text
    let message: Text?
    let buttons: [Alert.Button]

    public typealias Button = Alert.Button

    public init(title: Text, message: Text? = nil, buttons: [ActionSheet.Button] = [.cancel()]) {
        self.title = title
        self.message = message
        self.buttons = buttons
    }

    @MainActor func spec(_ environment: EnvironmentValues) -> _AlertSpec {
        _AlertSpec(title: title.plainString(in: environment), message: message?.plainString(in: environment),
                   buttons: buttons.map { button in
                       let action = button.action
                       return (button.label?.plainString(in: environment) ?? "Cancel", button.role, { action?() })
                   })
    }
}

extension View {
    /// Shows `content()` as an action sheet while `isPresented` is true.
    @available(*, deprecated, message: "use `confirmationDialog(title:isPresented:titleVisibility:presenting:actions:)` instead.")
    public func actionSheet(isPresented: Binding<Bool>, content: () -> ActionSheet) -> some View {
        let sheet = content()
        return modifier(_AlertModifier(isPresented: isPresented, style: .actionSheet) { sheet.spec($0) })
    }

    /// Shows the action sheet for the item while it isn't nil.
    @available(*, deprecated, message: "use `confirmationDialog(title:isPresented:titleVisibility:presenting:actions:)` instead.")
    public func actionSheet<T>(item: Binding<T?>, content: (T) -> ActionSheet) -> some View where T: Identifiable {
        let sheet = item.wrappedValue.map(content)
        return modifier(_AlertModifier(isPresented: _presence(item), style: .actionSheet) { environment in
            sheet?.spec(environment) ?? _AlertSpec(title: "", buttons: [])
        })
    }
}

// MARK: Inspectors

extension View {
    /// Shows `content` as an inspector while `isPresented` is true: in a sheet, as on an iPhone.
    public func inspector<V>(isPresented: Binding<Bool>, @ViewBuilder content: () -> V) -> some View where V: View {
        let content = AnyView(content())
        return sheet(isPresented: isPresented) { content }
    }

    /// The width of the inspector column this view is in: inspectors are sheets on Android.
    public func inspectorColumnWidth(_ width: CGFloat) -> some View { self }

    public func inspectorColumnWidth(min: CGFloat? = nil, ideal: CGFloat, max: CGFloat? = nil) -> some View { self }

    /// Where a presentation shows on a wide screen: AndroidKit's sheets span the width.
    public func presentationPlacement(_ placement: PresentationPlacement) -> some View { self }
}

/// Where a presentation shows.
public struct PresentationPlacement: Hashable, Sendable {
    let raw: Int
    public static let automatic = PresentationPlacement(raw: 0)
    public static let leading = PresentationPlacement(raw: 1)
    public static let center = PresentationPlacement(raw: 2)
    public static let trailing = PresentationPlacement(raw: 3)
    public static func == (a: PresentationPlacement, b: PresentationPlacement) -> Bool { a.raw == b.raw }
    public func hash(into hasher: inout Hasher) { hasher.combine(raw) }
}

// MARK: Custom detents

/// A sheet height worked out from the space the sheet has.
public protocol CustomPresentationDetent {
    static func height(in context: Self.Context) -> CGFloat?
    typealias Context = PresentationDetent.Context
}

extension PresentationDetent {
    /// What a custom detent's height is worked out from: the tallest the sheet can be, and the environment.
    @dynamicMemberLookup
    public struct Context {
        public let maxDetentValue: CGFloat
        let environment: EnvironmentValues

        public subscript<T>(dynamicMember keyPath: KeyPath<EnvironmentValues, T>) -> T { environment[keyPath: keyPath] }
    }

    /// The height `type` works out.
    public static func custom<D>(_ type: D.Type) -> PresentationDetent where D: CustomPresentationDetent {
        PresentationDetent(kind: .custom(_CustomDetentBox(name: String(reflecting: D.self)) { max in
            D.height(in: Context(maxDetentValue: max, environment: EnvironmentValues()))
        }))
    }
}

/// A custom detent, compared by its type.
struct _CustomDetentBox: Hashable, @unchecked Sendable {
    let name: String
    let height: (CGFloat) -> CGFloat?
    static func == (a: _CustomDetentBox, b: _CustomDetentBox) -> Bool { a.name == b.name }
    func hash(into hasher: inout Hasher) { hasher.combine(name) }
}
