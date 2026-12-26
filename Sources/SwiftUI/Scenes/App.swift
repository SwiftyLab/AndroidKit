// App, Scene and WindowGroup: an app written in SwiftUI from `@main` down, run on UIKit's app and window scene.
import UIKit

/// An app whose structure is described by scenes: mark it `@main` and give it a `body`.
///
/// `main()` starts UIKit with a scene delegate that shows the first `WindowGroup` (or `DocumentGroup`) of `body` in
/// the window, inside a `UIHostingController`. The app's own `@State`, `@StateObject` and `@Environment` properties
/// live in the window's root view, so `body` updates when they change.
@MainActor @preconcurrency
public protocol App {
    /// The type of scene the app is made of.
    associatedtype Body: Scene

    /// The app's scenes.
    @SceneBuilder @MainActor @preconcurrency var body: Self.Body { get }

    /// Makes the app: `main()` calls it once.
    @MainActor @preconcurrency init()
}

extension App {
    /// Starts the app. `@main` calls it.
    @MainActor @preconcurrency public static func main() {
        _SwiftUIAppRunner.appType = Self.self
        _SwiftUIAppDelegate.main()
    }
}

/// A part of an app's interface that the system manages: a window, in AndroidKit.
@MainActor @preconcurrency
public protocol Scene {
    /// The type of scene this scene is made of.
    associatedtype Body: Scene

    /// The scene's content.
    @SceneBuilder @MainActor @preconcurrency var body: Self.Body { get }
}

extension Never: Scene {}

/// Marks a scene a builder made from an `if #available` branch.
public protocol _LimitedAvailabilitySceneMarker {}

/// Builds scenes from the statements of an app's or scene's `body`.
@resultBuilder
public struct SceneBuilder {
    public static func buildExpression<Content>(_ content: Content) -> Content where Content: Scene { content }

    public static func buildBlock<Content>(_ content: Content) -> Content where Content: Scene { content }

    public static func buildBlock<each Content>(_ content: repeat each Content) -> some Scene where repeat each Content: Scene {
        var scenes: [any Scene] = []
        repeat scenes.append(each content)
        return _TupleScene(scenes: scenes)
    }

    public static func buildOptional(_ scene: (any Scene & _LimitedAvailabilitySceneMarker)?) -> some Scene {
        _TupleScene(scenes: scene.map { [$0] } ?? [])
    }

    public static func buildLimitedAvailability(_ scene: some Scene) -> any Scene & _LimitedAvailabilitySceneMarker {
        _LimitedAvailabilityScene(scene: scene)
    }
}

// MARK: Resolving scenes

/// One window a scene describes: how to make its content, and what the scene modifiers around it change.
@MainActor struct _SceneWindow {
    var id: String?
    var title: String?
    var make: @MainActor () -> AnyView
}

/// A scene AndroidKit reads itself rather than through `body`.
@MainActor protocol _PrimitiveScene {
    func _windows() -> [_SceneWindow]
}

@MainActor enum _SceneResolver {
    /// The windows `scene` describes, outermost scene first.
    static func windows(of scene: any Scene) -> [_SceneWindow] {
        if let primitive = scene as? any _PrimitiveScene { return primitive._windows() }
        return open(scene)
    }

    private static func open<S: Scene>(_ scene: S) -> [_SceneWindow] {
        guard S.Body.self != Never.self else { return [] }
        return windows(of: scene.body)
    }
}

/// Several scenes, as a builder makes from several statements.
struct _TupleScene: Scene, _PrimitiveScene {
    let scenes: [any Scene]
    var body: Never { fatalError("_TupleScene has no body") }
    @MainActor func _windows() -> [_SceneWindow] { scenes.flatMap { _SceneResolver.windows(of: $0) } }
}

struct _LimitedAvailabilityScene: Scene, _PrimitiveScene, _LimitedAvailabilitySceneMarker {
    let scene: any Scene
    var body: Never { fatalError("_LimitedAvailabilityScene has no body") }
    @MainActor func _windows() -> [_SceneWindow] { _SceneResolver.windows(of: scene) }
}

/// A scene whose windows' content a scene modifier changes.
nonisolated struct _ModifiedScene<Base: Scene>: Scene, _PrimitiveScene {
    let base: Base
    let transform: @MainActor (AnyView) -> AnyView
    var body: Never { fatalError("_ModifiedScene has no body") }

    @MainActor func _windows() -> [_SceneWindow] {
        _SceneResolver.windows(of: base).map { window in
            var window = window
            let make = window.make
            let transform = transform
            window.make = { transform(make()) }
            return window
        }
    }
}

extension Scene {
    nonisolated func _modifyingContent(_ transform: @escaping @MainActor (AnyView) -> AnyView) -> _ModifiedScene<Self> {
        _ModifiedScene(base: self, transform: transform)
    }
}

// MARK: WindowGroup

/// A scene that shows the same content in each of its windows. Android shows one window, with this content.
nonisolated public struct WindowGroup<Content>: Scene, _PrimitiveScene where Content: View {
    let id: String?
    let title: Text?
    let makeContent: @MainActor () -> Content

    nonisolated init(_id id: String?, title: Text?, makeContent: @escaping @MainActor () -> Content) {
        self.id = id
        self.title = title
        self.makeContent = makeContent
    }

    public var body: Never { fatalError("WindowGroup has no body") }

    @MainActor func _windows() -> [_SceneWindow] {
        let makeContent = makeContent
        return [_SceneWindow(id: id, title: title?.plainString(in: EnvironmentValues()), make: { AnyView(makeContent()) })]
    }

    @_disfavoredOverload
    nonisolated public init(@ViewBuilder content: () -> Content) {
        let content = content()
        self.init(_id: nil, title: nil) { content }
    }

    @_disfavoredOverload
    nonisolated public init(_ title: Text, @ViewBuilder content: () -> Content) {
        let content = content()
        self.init(_id: nil, title: title) { content }
    }

    @_disfavoredOverload
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        let content = content()
        self.init(_id: nil, title: Text(titleKey)) { content }
    }

    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, @ViewBuilder content: () -> Content) where S: StringProtocol {
        let content = content()
        self.init(_id: nil, title: Text(title)) { content }
    }

    @_disfavoredOverload
    nonisolated public init(id: String, @ViewBuilder content: () -> Content) {
        let content = content()
        self.init(_id: id, title: nil) { content }
    }

    @_disfavoredOverload
    nonisolated public init(_ title: Text, id: String, @ViewBuilder content: () -> Content) {
        let content = content()
        self.init(_id: id, title: title) { content }
    }

    @_disfavoredOverload
    nonisolated public init(_ titleKey: LocalizedStringKey, id: String, @ViewBuilder content: () -> Content) {
        let content = content()
        self.init(_id: id, title: Text(titleKey)) { content }
    }

    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, id: String, @ViewBuilder content: () -> Content) where S: StringProtocol {
        let content = content()
        self.init(_id: id, title: Text(title)) { content }
    }

    nonisolated public init(@ViewBuilder makeContent: @escaping () -> Content) {
        self.init(_id: nil, title: nil, makeContent: makeContent)
    }

    nonisolated public init(_ title: Text, @ViewBuilder makeContent: @escaping () -> Content) {
        self.init(_id: nil, title: title, makeContent: makeContent)
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder makeContent: @escaping () -> Content) {
        self.init(_id: nil, title: Text(titleKey), makeContent: makeContent)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, @ViewBuilder makeContent: @escaping () -> Content) {
        self.init(_id: nil, title: Text(titleResource), makeContent: makeContent)
    }

    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, @ViewBuilder makeContent: @escaping () -> Content) where S: StringProtocol {
        self.init(_id: nil, title: Text(title), makeContent: makeContent)
    }

    nonisolated public init(id: String, @ViewBuilder makeContent: @escaping () -> Content) {
        self.init(_id: id, title: nil, makeContent: makeContent)
    }

    nonisolated public init(_ title: Text, id: String, @ViewBuilder makeContent: @escaping () -> Content) {
        self.init(_id: id, title: title, makeContent: makeContent)
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, id: String, @ViewBuilder makeContent: @escaping () -> Content) {
        self.init(_id: id, title: Text(titleKey), makeContent: makeContent)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, id: String, @ViewBuilder makeContent: @escaping () -> Content) {
        self.init(_id: id, title: Text(titleResource), makeContent: makeContent)
    }

    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, id: String, @ViewBuilder makeContent: @escaping () -> Content) where S: StringProtocol {
        self.init(_id: id, title: Text(title), makeContent: makeContent)
    }
}

/// The content of a window that shows a value, as `WindowGroup(for:)` makes it. Android has one window, which
/// shows no value: the content gets a binding to nil, or to the default value.
nonisolated public struct PresentedWindowContent<Data, Content>: View where Data: Decodable, Data: Encodable, Data: Hashable, Content: View {
    let make: @MainActor () -> Content

    nonisolated init(make: @escaping @MainActor () -> Content) {
        self.make = make
    }

    @MainActor public var body: some View { make() }
}

extension WindowGroup {
    nonisolated public init<D, C>(id: String, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: id, title: nil) { PresentedWindowContent { _PresentedValue<D>.content(content) } }
    }

    nonisolated public init<D, C>(_ title: Text, id: String, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: id, title: title) { PresentedWindowContent { _PresentedValue<D>.content(content) } }
    }

    nonisolated public init<D, C>(_ titleKey: LocalizedStringKey, id: String, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: id, title: Text(titleKey)) { PresentedWindowContent { _PresentedValue<D>.content(content) } }
    }

    @_disfavoredOverload
    nonisolated public init<D, C>(_ titleResource: LocalizedStringResource, id: String, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: id, title: Text(titleResource)) { PresentedWindowContent { _PresentedValue<D>.content(content) } }
    }

    @_disfavoredOverload
    nonisolated public init<S, D, C>(_ title: S, id: String, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C>, S: StringProtocol, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: id, title: Text(title)) { PresentedWindowContent { _PresentedValue<D>.content(content) } }
    }

    nonisolated public init<D, C>(for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: nil, title: nil) { PresentedWindowContent { _PresentedValue<D>.content(content) } }
    }

    nonisolated public init<D, C>(_ title: Text, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: nil, title: title) { PresentedWindowContent { _PresentedValue<D>.content(content) } }
    }

    nonisolated public init<D, C>(_ titleKey: LocalizedStringKey, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: nil, title: Text(titleKey)) { PresentedWindowContent { _PresentedValue<D>.content(content) } }
    }

    @_disfavoredOverload
    nonisolated public init<D, C>(_ titleResource: LocalizedStringResource, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: nil, title: Text(titleResource)) { PresentedWindowContent { _PresentedValue<D>.content(content) } }
    }

    @_disfavoredOverload
    nonisolated public init<S, D, C>(_ title: S, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C>, S: StringProtocol, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: nil, title: Text(title)) { PresentedWindowContent { _PresentedValue<D>.content(content) } }
    }

    nonisolated public init<D, C>(id: String, for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: id, title: nil) { PresentedWindowContent { _PresentedValue<D>.content(content, defaultValue: defaultValue) } }
    }

    nonisolated public init<D, C>(_ title: Text, id: String, for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: id, title: title) { PresentedWindowContent { _PresentedValue<D>.content(content, defaultValue: defaultValue) } }
    }

    nonisolated public init<D, C>(_ titleKey: LocalizedStringKey, id: String, for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: id, title: Text(titleKey)) { PresentedWindowContent { _PresentedValue<D>.content(content, defaultValue: defaultValue) } }
    }

    @_disfavoredOverload
    nonisolated public init<D, C>(_ titleResource: LocalizedStringResource, id: String, for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: id, title: Text(titleResource)) { PresentedWindowContent { _PresentedValue<D>.content(content, defaultValue: defaultValue) } }
    }

    @_disfavoredOverload
    nonisolated public init<S, D, C>(_ title: S, id: String, for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C>, S: StringProtocol, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: id, title: Text(title)) { PresentedWindowContent { _PresentedValue<D>.content(content, defaultValue: defaultValue) } }
    }

    nonisolated public init<D, C>(for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: nil, title: nil) { PresentedWindowContent { _PresentedValue<D>.content(content, defaultValue: defaultValue) } }
    }

    nonisolated public init<D, C>(_ title: Text, for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: nil, title: title) { PresentedWindowContent { _PresentedValue<D>.content(content, defaultValue: defaultValue) } }
    }

    nonisolated public init<D, C>(_ titleKey: LocalizedStringKey, for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: nil, title: Text(titleKey)) { PresentedWindowContent { _PresentedValue<D>.content(content, defaultValue: defaultValue) } }
    }

    @_disfavoredOverload
    nonisolated public init<D, C>(_ titleResource: LocalizedStringResource, for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: nil, title: Text(titleResource)) { PresentedWindowContent { _PresentedValue<D>.content(content, defaultValue: defaultValue) } }
    }

    @_disfavoredOverload
    nonisolated public init<S, D, C>(_ title: S, for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C>, S: StringProtocol, D: Decodable, D: Encodable, D: Hashable, C: View {
        self.init(_id: nil, title: Text(title)) { PresentedWindowContent { _PresentedValue<D>.content(content, defaultValue: defaultValue) } }
    }
}

/// The value the one window shows: kept for the life of the process.
@MainActor final class _PresentedValue<D: Hashable> {
    private static var stores: [ObjectIdentifier: AnyObject] { get { _PresentedValueStores.stores } set { _PresentedValueStores.stores = newValue } }

    var value: D?

    static var shared: _PresentedValue<D> {
        if let store = stores[ObjectIdentifier(D.self)] as? _PresentedValue<D> { return store }
        let store = _PresentedValue<D>()
        stores[ObjectIdentifier(D.self)] = store
        return store
    }

    static func content<C>(_ content: (Binding<D?>) -> C) -> C {
        let store = shared
        return content(Binding(get: { store.value }, set: { store.value = $0 }))
    }

    static func content<C>(_ content: (Binding<D>) -> C, defaultValue: @escaping () -> D) -> C {
        let store = shared
        if store.value == nil { store.value = defaultValue() }
        return content(Binding(get: { store.value ?? defaultValue() }, set: { store.value = $0 }))
    }
}

@MainActor enum _PresentedValueStores {
    static var stores: [ObjectIdentifier: AnyObject] = [:]
}

// MARK: Running the app

/// What `App.main()` runs: the app's type, and the instance the window shows.
@MainActor enum _SwiftUIAppRunner {
    static var appType: (any App.Type)?
    static var app: (any App)?

    /// The app instance, made on first use.
    static func makeApp() -> (any App)? {
        if let app { return app }
        guard let appType else { return nil }
        let made = appType.init()
        app = made
        return made
    }

    /// A hosting controller showing the app's first window.
    static func makeRootController(for app: any App) -> UIViewController {
        UIHostingController(rootView: AnyView(_AppRootView(app: _AppBox(app: app))))
    }
}

/// The app delegate `App.main()` starts UIKit with: it asks for the scene delegate that shows the app's window.
final class _SwiftUIAppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: "SwiftUI", sessionRole: connectingSceneSession.role)
        configuration.delegateClass = _SwiftUISceneDelegate.self
        return configuration
    }
}

/// Shows the app's first window in the window scene.
final class _SwiftUISceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene, let app = _SwiftUIAppRunner.makeApp() else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = _SwiftUIAppRunner.makeRootController(for: app)
        self.window = window
        window.makeKeyAndVisible()
        for context in connectionOptions.urlContexts { _OpenURLHandlers.handle(context.url) }
        if let activity = connectionOptions.userActivities.first { _UserActivityHandlers.handle(activity) }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        for context in URLContexts { _OpenURLHandlers.handle(context.url) }
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        _UserActivityHandlers.handle(userActivity)
    }
}

/// Holds the app so its dynamic properties are installed in the root view's node.
struct _AppBox: DynamicProperty, _NodeInstallable {
    let app: any App
    func _install(in node: ViewNode, key: String) { DynamicProperties.install(app, in: node, path: key) }
}

/// The window's root: the app's first window, with the scene phase in its environment.
struct _AppRootView: View {
    let app: _AppBox
    @StateObject private var phase = _ScenePhaseModel()

    var body: some View {
        let windows = _SceneResolver.windows(of: app.app.body)
        let content = windows.first?.make() ?? AnyView(EmptyView())
        return content.environment(\.scenePhase, phase.phase)
    }
}

/// Follows the app's state for `scenePhase`.
@MainActor final class _ScenePhaseModel: ObservableObject {
    @Published var phase: ScenePhase
    private var observers: [NSObjectProtocol] = []

    init() {
        phase = switch UIApplication._running?.applicationState {
        case .background: .background
        case .inactive: .inactive
        default: .active
        }
        let center = NotificationCenter.default
        let pairs: [(Notification.Name, ScenePhase)] = [
            (UIApplication.didBecomeActiveNotification, .active),
            (UIApplication.willResignActiveNotification, .inactive),
            (UIApplication.didEnterBackgroundNotification, .background),
            (UIApplication.willEnterForegroundNotification, .inactive),
        ]
        for (name, value) in pairs {
            observers.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { if self?.phase != value { self?.phase = value } }
            })
        }
    }

    isolated deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }
}

