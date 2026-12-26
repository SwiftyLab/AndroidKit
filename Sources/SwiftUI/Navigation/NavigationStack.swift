// NavigationStack, NavigationLink, navigationDestination and NavigationPath, on a UINavigationController whose
// pushed screens are hosting controllers.
import UIKit

/// A list of values pushed on a navigation stack, of any hashable types.
public struct NavigationPath: Equatable {
    var elements: [AnyHashable]

    public init() { elements = [] }

    public init<S: Sequence>(_ elements: S) where S.Element: Hashable { self.elements = elements.map(AnyHashable.init) }

    public var count: Int { elements.count }
    public var isEmpty: Bool { elements.isEmpty }

    public mutating func append<V: Hashable>(_ value: V) { elements.append(AnyHashable(value)) }

    public mutating func removeLast(_ k: Int = 1) { elements.removeLast(k) }
}

/// What a navigation stack shares with the views inside: where to push, what values push, the path.
@MainActor final class NavigationContext: NSObject, UINavigationControllerDelegate {
    weak var navigationController: UINavigationController?
    private var destinations: [ObjectIdentifier: (environment: EnvironmentValues, make: (AnyHashable) -> AnyView)] = [:]
    /// The screens pushed, in order, with the value that pushed each, if one did.
    private var entries: [(value: AnyHashable?, controller: UIHostingController<AnyView>, update: (() -> AnyView)?)] = []
    var path: (get: () -> [AnyHashable], set: ([AnyHashable]) -> Void)?
    private var syncing = false

    func register(_ type: Any.Type, environment: EnvironmentValues, make: @escaping (AnyHashable) -> AnyView) {
        destinations[ObjectIdentifier(type)] = (environment, make)
        // Screens for values of this type pushed before the destination was known.
        for entry in entries where entry.update == nil {
            if let value = entry.value, ObjectIdentifier(Swift.type(of: value.base)) == ObjectIdentifier(type) {
                entry.controller.rootView = make(value)
            }
        }
    }

    /// Pushes a screen showing `view`, made again from `make` when the view that pushed it updates.
    @discardableResult
    func push(_ view: AnyView, environment: EnvironmentValues, animated: Bool = true) -> UIHostingController<AnyView>? {
        guard let navigationController else { return nil }
        let controller = makeController(view, environment: environment)
        entries.append((nil, controller, nil))
        navigationController.pushViewController(controller, animated: animated)
        return controller
    }

    /// Pushes the screen the matching `navigationDestination` shows for `value`, and adds it to the path.
    func push(value: AnyHashable) {
        if let path {
            path.set(path.get() + [value])
        }
        pushScreen(for: value, animated: true)
    }

    private func pushScreen(for value: AnyHashable, animated: Bool) {
        guard let navigationController else { return }
        let destination = destinations[ObjectIdentifier(type(of: value.base))]
        let view = destination?.make(value) ?? AnyView(EmptyView())
        let controller = makeController(view, environment: destination?.environment ?? EnvironmentValues())
        entries.append((value, controller, nil))
        navigationController.pushViewController(controller, animated: animated)
    }

    private func makeController(_ view: AnyView, environment: EnvironmentValues) -> UIHostingController<AnyView> {
        let controller = UIHostingController(rootView: view)
        var environment = environment
        environment.navigationContext = self
        controller.inheritedEnvironment = environment
        controller.onRemoval = { [weak self] in self?.prune() }
        return controller
    }

    /// Updates the screen `controller` with the latest view and environment of what pushed it.
    func refresh(_ controller: UIHostingController<AnyView>, view: AnyView, environment: EnvironmentValues) {
        var environment = environment
        environment.navigationContext = self
        controller.rootView = view
        controller.setInheritedEnvironment(environment)
    }

    /// Pops `controller` and the screens above it.
    func pop(_ controller: UIViewController, animated: Bool = true) {
        guard let navigationController, let index = navigationController.viewControllers.firstIndex(where: { $0 === controller }), index > 0 else { return }
        navigationController.popToViewController(navigationController.viewControllers[index - 1], animated: animated)
        prune()
    }

    /// Forgets screens no longer on the stack, and drops their values from the path.
    func prune() {
        guard let navigationController, !syncing else { return }
        let shown = Set(navigationController.viewControllers.map(ObjectIdentifier.init))
        let before = entries.count
        entries.removeAll { !shown.contains(ObjectIdentifier($0.controller)) }
        guard entries.count != before, let path else { return }
        let values = entries.compactMap(\.value)
        if values != path.get() { path.set(values) }
    }

    /// Makes the pushed screens match the path.
    func syncPath() {
        guard let path, let navigationController else { return }
        let wanted = path.get()
        let valueEntries = entries.filter { $0.value != nil }
        var common = 0
        while common < wanted.count, common < valueEntries.count, valueEntries[common].value == wanted[common] { common += 1 }
        guard common < wanted.count || common < valueEntries.count else { return }
        syncing = true
        defer { syncing = false }
        if common < valueEntries.count {
            let first = valueEntries[common].controller
            if let index = navigationController.viewControllers.firstIndex(where: { $0 === first }), index > 0 {
                navigationController.popToViewController(navigationController.viewControllers[index - 1], animated: common == wanted.count)
            }
            let shown = Set(navigationController.viewControllers.map(ObjectIdentifier.init))
            entries.removeAll { !shown.contains(ObjectIdentifier($0.controller)) }
        }
        for value in wanted[common...] { pushScreen(for: value, animated: true) }
    }

    func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) {
        prune()
    }
}

enum _NavigationContextKey: EnvironmentKey { static var defaultValue: NavigationContext? { nil } }

extension EnvironmentValues {
    var navigationContext: NavigationContext? {
        get { self[_NavigationContextKey.self] }
        set { self[_NavigationContextKey.self] = newValue }
    }
}

/// A stack of screens: `root`, then the screens links push.
public struct NavigationStack<Data, Root: View>: View {
    let root: Root
    let path: (get: () -> [AnyHashable], set: ([AnyHashable]) -> Void)?

    public init(@ViewBuilder root: () -> Root) where Data == NavigationPath {
        self.root = root()
        path = nil
    }

    public init(path: Binding<NavigationPath>, @ViewBuilder root: () -> Root) where Data == NavigationPath {
        self.root = root()
        self.path = ({ path.wrappedValue.elements }, { path.wrappedValue.elements = $0 })
    }

    public init(path: Binding<Data>, @ViewBuilder root: () -> Root)
    where Data: MutableCollection, Data: RandomAccessCollection, Data: RangeReplaceableCollection, Data.Element: Hashable {
        self.root = root()
        self.path = ({ path.wrappedValue.map(AnyHashable.init) }, { path.wrappedValue = Data($0.compactMap { $0.base as? Data.Element }) })
    }

    public var body: some View { _NavigationHost(root: AnyView(root), path: path) }
}

/// The older navigation view: shown as a navigation stack.
public struct NavigationView<Content: View>: View {
    let content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public var body: some View { NavigationStack { content } }
}

public protocol NavigationViewStyle {}
public struct StackNavigationViewStyle: NavigationViewStyle { public init() {} }
public struct DefaultNavigationViewStyle: NavigationViewStyle { public init() {} }
extension NavigationViewStyle where Self == StackNavigationViewStyle { public static var stack: StackNavigationViewStyle { .init() } }
extension NavigationViewStyle where Self == DefaultNavigationViewStyle { public static var automatic: DefaultNavigationViewStyle { .init() } }

extension View {
    /// The navigation view style: AndroidKit always shows a stack.
    public func navigationViewStyle<S: NavigationViewStyle>(_ style: S) -> some View { self }
}

struct _NavigationHost: UIViewControllerRepresentable {
    let root: AnyView
    let path: (get: () -> [AnyHashable], set: ([AnyHashable]) -> Void)?

    func makeCoordinator() -> NavigationContext { NavigationContext() }

    private func rootEnvironment(_ context: Context) -> EnvironmentValues {
        var environment = context.environment
        environment.navigationContext = context.coordinator
        return environment
    }

    func makeUIViewController(context: Context) -> UINavigationController {
        let rootController = UIHostingController(rootView: root)
        rootController.inheritedEnvironment = rootEnvironment(context)
        let navigation = UINavigationController(rootViewController: rootController)
        navigation.delegate = context.coordinator
        context.coordinator.navigationController = navigation
        return navigation
    }

    func updateUIViewController(_ navigation: UINavigationController, context: Context) {
        context.coordinator.path = path
        if let rootController = navigation.viewControllers.first as? UIHostingController<AnyView> {
            rootController.rootView = root
            rootController.setInheritedEnvironment(rootEnvironment(context))
        }
        context.coordinator.syncPath()
    }
}

/// A view that pushes a screen when tapped: a destination view, or a value a `navigationDestination` shows.
public struct NavigationLink<Label: View, Destination: View>: View, _PrimitiveView {
    let label: Label
    let destination: Destination?
    let value: AnyHashable?
    let isPresented: Binding<Bool>?

    public typealias Body = Never
    func _makeNode() -> ViewNode { NavigationLinkNode() }

    public init(@ViewBuilder destination: () -> Destination, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.destination = destination()
        value = nil
        isPresented = nil
    }

    public init(destination: Destination, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.destination = destination
        value = nil
        isPresented = nil
    }

    /// A link pushed while `isPresented` is true (deprecated in SwiftUI, kept for older code).
    public init(destination: Destination, isActive: Binding<Bool>, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.destination = destination
        value = nil
        isPresented = isActive
    }
}

extension NavigationLink where Destination == Never {
    public init<P: Hashable>(value: P?, @ViewBuilder label: () -> Label) {
        self.label = label()
        destination = nil
        self.value = value.map { AnyHashable($0) }
        isPresented = nil
    }
}

extension NavigationLink where Label == Text, Destination == Never {
    public init<P: Hashable>(_ titleKey: LocalizedStringKey, value: P?) { self.init(value: value) { Text(titleKey) } }

    @_disfavoredOverload
    public init<S: StringProtocol, P: Hashable>(_ title: S, value: P?) { self.init(value: value) { Text(title) } }
}

extension NavigationLink where Label == Text {
    public init(_ titleKey: LocalizedStringKey, @ViewBuilder destination: () -> Destination) {
        self.init(destination: destination) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, @ViewBuilder destination: () -> Destination) {
        self.init(destination: destination) { Text(title) }
    }

    public init(_ titleKey: LocalizedStringKey, destination: Destination) { self.init(destination: destination) { Text(titleKey) } }
}

protocol _NavigationLinkProtocol {
    var anyLabel: any View { get }
    var anyDestination: (any View)? { get }
    var anyValue: AnyHashable? { get }
    var isPresentedBinding: Binding<Bool>? { get }
}

extension NavigationLink: _NavigationLinkProtocol {
    var anyLabel: any View { label }
    var anyDestination: (any View)? { destination.map { $0 } }
    var anyValue: AnyHashable? { value }
    var isPresentedBinding: Binding<Bool>? { isPresented }
}

/// A link: a button that pushes, and keeps the screen it pushed up to date.
@MainActor final class NavigationLinkNode: SingleChildNode {
    private var link: (any _NavigationLinkProtocol)?
    private weak var pushed: UIHostingController<AnyView>?

    override func update(_ view: any View) {
        let link = view as! any _NavigationLinkProtocol
        self.link = link
        let button = Button(action: { [weak self] in self?.activate() }) { AnyView(any: link.anyLabel) }
        child = reconcile(child, with: button.buttonStyle(_NavigationLinkButtonStyle()))
        if let pushed, let destination = link.anyDestination, let context = environment.navigationContext {
            context.refresh(pushed, view: AnyView(any: destination), environment: environment)
        }
        if let binding = link.isPresentedBinding {
            let wanted = binding.wrappedValue
            host?.afterLayout { [weak self] in
                guard let self, self.isMounted else { return }
                if wanted, self.pushed == nil { self.push() }
                if !wanted, let pushed = self.pushed { self.environment.navigationContext?.pop(pushed) }
            }
        }
    }

    private func activate() {
        if let binding = link?.isPresentedBinding { binding.wrappedValue = true; return }
        push()
    }

    private func push() {
        guard let link, let context = environment.navigationContext else { return }
        if let value = link.anyValue {
            context.push(value: value)
        } else if let destination = link.anyDestination {
            pushed = context.push(AnyView(any: destination), environment: environment)
            if let binding = link.isPresentedBinding {
                let onRemoval = pushed?.onRemoval
                pushed?.onRemoval = { onRemoval?(); if binding.wrappedValue { binding.wrappedValue = false } }
            }
        }
    }
}

/// A link's look: its label as is, like a plain button, in the tint color for text.
struct _NavigationLinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

// MARK: Destinations

struct _NavigationDestinationModifier: ViewModifier, _PrimitiveModifier {
    let type: Any.Type
    let make: (AnyHashable) -> AnyView
    typealias Body = Never
    func makeNode() -> ViewNode { NavigationDestinationNode() }
}

@MainActor final class NavigationDestinationNode: ModifierNode<_NavigationDestinationModifier> {
    override var isTransparent: Bool { true }

    override func didUpdateContent() {
        environment.navigationContext?.register(modifier.type, environment: environment, make: modifier.make)
    }
}

struct _NavigationPresentedModifier: ViewModifier, _PrimitiveModifier {
    let isPresented: Binding<Bool>
    let destination: () -> AnyView
    typealias Body = Never
    func makeNode() -> ViewNode { NavigationPresentedNode() }
}

/// Pushes its destination while a binding is true.
@MainActor final class NavigationPresentedNode: ModifierNode<_NavigationPresentedModifier> {
    override var isTransparent: Bool { true }
    private weak var pushed: UIHostingController<AnyView>?

    override func didUpdateContent() {
        let wanted = modifier.isPresented.wrappedValue
        if let pushed, wanted, let context = environment.navigationContext {
            context.refresh(pushed, view: modifier.destination(), environment: environment)
        }
        host?.afterLayout { [weak self] in
            guard let self, self.isMounted, let context = self.environment.navigationContext else { return }
            if wanted, self.pushed == nil {
                let binding = self.modifier.isPresented
                self.pushed = context.push(self.modifier.destination(), environment: self.environment)
                let onRemoval = self.pushed?.onRemoval
                self.pushed?.onRemoval = { onRemoval?(); if binding.wrappedValue { binding.wrappedValue = false } }
            } else if !wanted, let pushed = self.pushed {
                context.pop(pushed)
                self.pushed = nil
            }
        }
    }
}

extension View {
    /// What to push for values of type `data` that links in this stack push.
    public func navigationDestination<D: Hashable, C: View>(for data: D.Type, @ViewBuilder destination: @escaping (D) -> C) -> some View {
        modifier(_NavigationDestinationModifier(type: D.self) { value in
            guard let value = value.base as? D else { return AnyView(EmptyView()) }
            return AnyView(destination(value))
        })
    }

    /// Pushes `destination` while `isPresented` is true.
    public func navigationDestination<V: View>(isPresented: Binding<Bool>, @ViewBuilder destination: @escaping () -> V) -> some View {
        modifier(_NavigationPresentedModifier(isPresented: isPresented) { AnyView(destination()) })
    }

    /// Pushes `destination` for the item while it isn't nil.
    public func navigationDestination<D: Hashable, C: View>(item: Binding<D?>, @ViewBuilder destination: @escaping (D) -> C) -> some View {
        modifier(_NavigationPresentedModifier(isPresented: _presence(item)) {
            item.wrappedValue.map { AnyView(destination($0)) } ?? AnyView(EmptyView())
        })
    }
}
