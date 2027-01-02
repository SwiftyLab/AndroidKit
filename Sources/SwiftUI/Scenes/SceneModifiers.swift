// Scene modifiers, window actions and the menu bar commands, for an app whose one window is Android's activity.
import UIKit

// MARK: Scene modifiers

extension Scene {
    /// Sets an environment value for the scene's views.
    nonisolated public func environment<V>(_ keyPath: WritableKeyPath<EnvironmentValues, V>, _ value: V) -> some Scene {
        _modifyingContent { AnyView($0.environment(keyPath, value)) }
    }

    /// Changes an environment value for the scene's views.
    nonisolated public func transformEnvironment<V>(_ keyPath: WritableKeyPath<EnvironmentValues, V>, transform: @escaping (inout V) -> Void) -> some Scene {
        _modifyingContent { AnyView($0.transformEnvironment(keyPath, transform: transform)) }
    }

    /// Puts an `@Observable` object in the environment of the scene's views.
    nonisolated public func environment<T>(_ object: T?) -> some Scene where T: AnyObject, T: Observable {
        _modifyingContent { AnyView($0.environment(object)) }
    }

    /// Puts an `ObservableObject` in the environment of the scene's views.
    nonisolated public func environmentObject<T>(_ object: T) -> some Scene where T: ObservableObject {
        _modifyingContent { AnyView($0.environmentObject(object)) }
    }

    /// Runs `action` when `value` changes, with the old and new values.
    nonisolated public func onChange<V>(of value: V, initial: Bool = false, _ action: @escaping (V, V) -> Void) -> some Scene where V: Equatable {
        _modifyingContent { AnyView($0.onChange(of: value, initial: initial, action)) }
    }

    /// Runs `action` when `value` changes.
    nonisolated public func onChange<V>(of value: V, initial: Bool = false, _ action: @escaping () -> Void) -> some Scene where V: Equatable {
        _modifyingContent { AnyView($0.onChange(of: value, initial: initial, action)) }
    }

    /// Runs `action` with the new value when `value` changes.
    @available(*, deprecated, message: "Use onChange with a two or zero parameter action closure instead.")
    nonisolated public func onChange<V>(of value: V, perform action: @escaping (V) -> Void) -> some Scene where V: Equatable {
        _modifyingContent { AnyView($0.onChange(of: value, initial: false) { _, new in action(new) }) }
    }

    /// The store `@AppStorage` reads in the scene's views when it names none.
    nonisolated public func defaultAppStorage(_ store: UserDefaults) -> some Scene {
        _modifyingContent { AnyView($0.defaultAppStorage(store)) }
    }

    /// Whether the system's overlays (the navigation bar's gesture handle) stay shown while the scene's views do.
    nonisolated public func persistentSystemOverlays(_ preferredVisibility: Visibility) -> some Scene {
        _modifyingContent { AnyView($0.persistentSystemOverlays(preferredVisibility)) }
    }

    /// The URLs and activities the scene handles. Android has one scene, which handles them all.
    nonisolated public func handlesExternalEvents(matching conditions: Set<String>) -> some Scene { self }

    /// Whether the system restores the scene. Android recreates the one activity's window either way.
    nonisolated public func restorationBehavior(_ behavior: SceneRestorationBehavior) -> some Scene { self }

    /// The window's size when it first opens: Android's window fills the screen or its part of a split screen.
    nonisolated public func defaultSize(_ size: CGSize) -> some Scene { self }

    /// The window's size when it first opens: Android's window fills the screen or its part of a split screen.
    nonisolated public func defaultSize(width: CGFloat, height: CGFloat) -> some Scene { self }

    /// How the window can be resized: Android sizes it.
    nonisolated public func windowResizability(_ resizability: WindowResizability) -> some Scene { self }

    /// The window's role in the window manager: Android has none to set.
    nonisolated public func windowManagerRole(_ role: WindowManagerRole) -> some Scene { self }

    /// The label style of the window's toolbar items, which Android has no window toolbar for.
    nonisolated public func windowToolbarLabelStyle(fixed: ToolbarLabelStyle) -> some Scene { self }

    /// The label style of the window's toolbar items, which Android has no window toolbar for.
    nonisolated public func windowToolbarLabelStyle(_ toolbarLabelStyle: Binding<ToolbarLabelStyle>) -> some Scene { self }

    /// Adds commands to the app's main menu. Android has no menu bar: the commands' keyboard shortcuts work from a
    /// hardware keyboard while the scene shows, and holding Ctrl lists them.
    nonisolated public func commands<Content>(@CommandsBuilder content: () -> Content) -> some Scene where Content: Commands {
        let commands = content()
        return _modifyingContent { AnyView($0.modifier(_SceneCommandsModifier(commands: commands))) }
    }

    /// Removes the scene's default commands; there are none on Android.
    nonisolated public func commandsRemoved() -> some Scene { self }

    /// Replaces the scene's commands with these: as `commands(content:)`, since Android's scenes have no others.
    nonisolated public func commandsReplaced<Content>(@CommandsBuilder content: () -> Content) -> some Scene where Content: Commands {
        let commands = content()
        return _modifyingContent { AnyView($0.modifier(_SceneCommandsModifier(commands: commands))) }
    }

    /// The title of a document group's launch screen.
    nonisolated public func documentLaunchTitle(_ title: Text) -> some Scene { self }
    nonisolated public func documentLaunchTitle(_ titleKey: LocalizedStringKey) -> some Scene { self }
    @_disfavoredOverload
    nonisolated public func documentLaunchTitle(_ titleResource: LocalizedStringResource) -> some Scene { self }
    nonisolated public func documentLaunchTitle<S>(_ title: S) -> some Scene where S: StringProtocol { self }

    /// The subtitle of a document group's launch screen.
    nonisolated public func documentLaunchSubtitle(_ subtitle: Text) -> some Scene { self }
    nonisolated public func documentLaunchSubtitle(_ subtitleKey: LocalizedStringKey) -> some Scene { self }
    @_disfavoredOverload
    nonisolated public func documentLaunchSubtitle(_ subtitleResource: LocalizedStringResource) -> some Scene { self }
    nonisolated public func documentLaunchSubtitle<S>(_ subtitle: S) -> some Scene where S: StringProtocol { self }

    /// The context menu of a document browser's files.
    @MainActor @preconcurrency public func documentBrowserContextMenu(@ViewBuilder _ menu: @escaping ([URL]?) -> some View) -> some Scene { self }
}

// MARK: Window options

/// How a window can be resized.
public struct WindowResizability: Sendable {
    let raw: Int
    public static var automatic: WindowResizability { get { WindowResizability(raw: 0) } set {} }
    public static var contentSize: WindowResizability { get { WindowResizability(raw: 1) } set {} }
    public static var contentMinSize: WindowResizability { get { WindowResizability(raw: 2) } set {} }
}

/// A window's role in the window manager.
public struct WindowManagerRole: Sendable {
    let raw: Int
    public static let automatic = WindowManagerRole(raw: 0)
}

/// Whether the system restores a scene when the app launches again.
public struct SceneRestorationBehavior: Sendable {
    let raw: Int
    public static let automatic = SceneRestorationBehavior(raw: 0)
}

/// Whether a window's toolbar shows in full screen.
public struct WindowToolbarFullScreenVisibility: Sendable {
    let raw: Int
    public static let automatic = WindowToolbarFullScreenVisibility(raw: 0)
}

/// How a window's toolbar items show their labels.
public struct ToolbarLabelStyle: Equatable, Sendable {
    let raw: Int
    public static var automatic: ToolbarLabelStyle { ToolbarLabelStyle(raw: 0) }
    public static func == (a: ToolbarLabelStyle, b: ToolbarLabelStyle) -> Bool { a.raw == b.raw }
}

enum _ToolbarLabelStyleKey: EnvironmentKey { static var defaultValue: ToolbarLabelStyle { .automatic } }

extension EnvironmentValues {
    /// The label style of the window's toolbar items.
    public var toolbarLabelStyle: ToolbarLabelStyle {
        get { self[_ToolbarLabelStyleKey.self] }
        set { self[_ToolbarLabelStyleKey.self] = newValue }
    }
}

// MARK: Window actions

/// Opens a window of a `WindowGroup`. Android shows an app in one window, as an iPhone does, so this opens none.
@MainActor @preconcurrency
public struct OpenWindowAction: Sendable {
    nonisolated init() {}
    @MainActor @preconcurrency public func callAsFunction(id: String) {}
    @MainActor @preconcurrency public func callAsFunction<D>(value: D) where D: Decodable, D: Encodable, D: Hashable {}
    @MainActor @preconcurrency public func callAsFunction<D>(id: String, value: D) where D: Decodable, D: Encodable, D: Hashable {}
}

/// Closes a window. Android's one window stays, as an iPhone's does.
@MainActor @preconcurrency
public struct DismissWindowAction: Sendable {
    nonisolated init() {}
    @MainActor @preconcurrency public func callAsFunction() {}
    @MainActor @preconcurrency public func callAsFunction(id: String) {}
    @MainActor @preconcurrency public func callAsFunction<D>(value: D) where D: Decodable, D: Encodable, D: Hashable {}
    @MainActor @preconcurrency public func callAsFunction<D>(id: String, value: D) where D: Decodable, D: Encodable, D: Hashable {}
}

extension EnvironmentValues {
    /// Opens windows: none on Android.
    public var openWindow: OpenWindowAction { OpenWindowAction() }

    /// Closes windows: none on Android.
    public var dismissWindow: DismissWindowAction { DismissWindowAction() }

    /// Whether the app can show several windows: an Android app shows one.
    public var supportsMultipleWindows: Bool { false }

    /// Whether the app can show scenes on other devices: never on Android.
    public var supportsRemoteScenes: Bool { false }
}

// MARK: Scene delegates

/// A scene delegate whose scene shows SwiftUI scenes.
public protocol UIHostingSceneDelegate: UISceneDelegate {
    associatedtype RootScene: Scene
    @SceneBuilder static var rootScene: Self.RootScene { get }
}

extension UISceneSessionActivationRequest {
    /// A request for a scene of `hostingDelegateClass`. Android can't show another scene, so activating it reports
    /// `multipleScenesNotSupported`.
    public init?<D>(hostingDelegateClass: D.Type) where D: UIHostingSceneDelegate {
        self.init(role: .windowApplication)
    }

    public init?<D>(hostingDelegateClass: D.Type, id: String) where D: UIHostingSceneDelegate {
        self.init(role: .windowApplication)
    }

    public init?<H, D>(hostingDelegateClass: H.Type, value: D) where H: UIHostingSceneDelegate, D: Decodable, D: Encodable, D: Hashable {
        self.init(role: .windowApplication)
    }

    public init?<H, D>(hostingDelegateClass: H.Type, id: String, value: D) where H: UIHostingSceneDelegate, D: Decodable, D: Encodable, D: Hashable {
        self.init(role: .windowApplication)
    }
}

// MARK: Commands

/// Menu bar commands. Android has no menu bar: they go in UIKit's main menu, where the buttons' keyboard shortcuts
/// work from a hardware keyboard and are listed while Ctrl is held.
@MainActor @preconcurrency
public protocol Commands {
    associatedtype Body: Commands
    @CommandsBuilder @MainActor @preconcurrency var body: Self.Body { get }
}

extension Never: Commands {}

extension _ConditionalContent: Commands where TrueContent: Commands, FalseContent: Commands {
    public var body: Never { fatalError("_ConditionalContent has no body") }
}

extension Optional: Commands where Wrapped: Commands {
    public var body: Never { fatalError("Optional has no body") }
}

/// Several commands, as a builder makes from several statements.
public struct _TupleCommands: Commands {
    let commands: [any Commands]
    public var body: Never { fatalError("_TupleCommands has no body") }
}

/// No commands.
nonisolated public struct EmptyCommands: Commands {
    nonisolated public init() {}
    public typealias Body = Never
    public var body: Never { fatalError("EmptyCommands has no body") }
}

/// Builds commands from statements.
@resultBuilder
public struct CommandsBuilder {
    public static func buildExpression<Content>(_ content: Content) -> Content where Content: Commands { content }
    public static func buildBlock() -> EmptyCommands { EmptyCommands() }
    public static func buildBlock<C>(_ content: C) -> C where C: Commands { content }
    public static func buildIf<C>(_ content: C?) -> C? where C: Commands { content }
    public static func buildEither<T, F>(first: T) -> _ConditionalContent<T, F> where T: Commands, F: Commands {
        _ConditionalContent(storage: .trueContent(first))
    }
    public static func buildEither<T, F>(second: F) -> _ConditionalContent<T, F> where T: Commands, F: Commands {
        _ConditionalContent(storage: .falseContent(second))
    }
    public static func buildLimitedAvailability(_ content: any Commands) -> some Commands { _TupleCommands(commands: [content]) }
    public static func buildBlock<C0, C1>(_ c0: C0, _ c1: C1) -> some Commands where C0: Commands, C1: Commands {
        _TupleCommands(commands: [c0, c1])
    }
    public static func buildBlock<C0, C1, C2>(_ c0: C0, _ c1: C1, _ c2: C2) -> some Commands
    where C0: Commands, C1: Commands, C2: Commands { _TupleCommands(commands: [c0, c1, c2]) }
    public static func buildBlock<C0, C1, C2, C3>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3) -> some Commands
    where C0: Commands, C1: Commands, C2: Commands, C3: Commands { _TupleCommands(commands: [c0, c1, c2, c3]) }
    public static func buildBlock<C0, C1, C2, C3, C4>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4) -> some Commands
    where C0: Commands, C1: Commands, C2: Commands, C3: Commands, C4: Commands { _TupleCommands(commands: [c0, c1, c2, c3, c4]) }
    public static func buildBlock<C0, C1, C2, C3, C4, C5>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5) -> some Commands
    where C0: Commands, C1: Commands, C2: Commands, C3: Commands, C4: Commands, C5: Commands {
        _TupleCommands(commands: [c0, c1, c2, c3, c4, c5])
    }
    public static func buildBlock<C0, C1, C2, C3, C4, C5, C6>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6) -> some Commands
    where C0: Commands, C1: Commands, C2: Commands, C3: Commands, C4: Commands, C5: Commands, C6: Commands {
        _TupleCommands(commands: [c0, c1, c2, c3, c4, c5, c6])
    }
    public static func buildBlock<C0, C1, C2, C3, C4, C5, C6, C7>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7) -> some Commands
    where C0: Commands, C1: Commands, C2: Commands, C3: Commands, C4: Commands, C5: Commands, C6: Commands, C7: Commands {
        _TupleCommands(commands: [c0, c1, c2, c3, c4, c5, c6, c7])
    }
    public static func buildBlock<C0, C1, C2, C3, C4, C5, C6, C7, C8>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8) -> some Commands
    where C0: Commands, C1: Commands, C2: Commands, C3: Commands, C4: Commands, C5: Commands, C6: Commands, C7: Commands, C8: Commands {
        _TupleCommands(commands: [c0, c1, c2, c3, c4, c5, c6, c7, c8])
    }
    public static func buildBlock<C0, C1, C2, C3, C4, C5, C6, C7, C8, C9>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9) -> some Commands
    where C0: Commands, C1: Commands, C2: Commands, C3: Commands, C4: Commands, C5: Commands, C6: Commands, C7: Commands, C8: Commands, C9: Commands {
        _TupleCommands(commands: [c0, c1, c2, c3, c4, c5, c6, c7, c8, c9])
    }
}

/// A group of menu commands placed next to, or instead of, one of the system's groups.
nonisolated public struct CommandGroup<Content>: Commands where Content: View {
    let placement: _CommandPlacement
    let content: Content

    nonisolated public init(before group: CommandGroupPlacement, @ViewBuilder addition: () -> Content) {
        placement = _CommandPlacement(group: group, mode: .before)
        content = addition()
    }

    nonisolated public init(after group: CommandGroupPlacement, @ViewBuilder addition: () -> Content) {
        placement = _CommandPlacement(group: group, mode: .after)
        content = addition()
    }

    nonisolated public init(replacing group: CommandGroupPlacement, @ViewBuilder addition: () -> Content) {
        placement = _CommandPlacement(group: group, mode: .replacing)
        content = addition()
    }

    nonisolated public var body: some Commands { EmptyCommands() }
}

/// A menu of commands of its own in the menu bar.
nonisolated public struct CommandMenu<Content>: Commands where Content: View {
    let name: Text
    let content: Content

    nonisolated public init(_ nameKey: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        name = Text(nameKey)
        self.content = content()
    }

    @_disfavoredOverload
    nonisolated public init(_ name: LocalizedStringResource, @ViewBuilder content: () -> Content) {
        self.name = Text(name)
        self.content = content()
    }

    nonisolated public init(_ name: Text, @ViewBuilder content: () -> Content) {
        self.name = name
        self.content = content()
    }

    @_disfavoredOverload
    nonisolated public init<S>(_ name: S, @ViewBuilder content: () -> Content) where S: StringProtocol {
        self.name = Text(name)
        self.content = content()
    }

    nonisolated public var body: some Commands { EmptyCommands() }
}

/// Where a command group goes among the system's groups.
public struct CommandGroupPlacement: Sendable {
    let name: String
    public static let appInfo = CommandGroupPlacement(name: "appInfo")
    public static let appSettings = CommandGroupPlacement(name: "appSettings")
    public static let systemServices = CommandGroupPlacement(name: "systemServices")
    public static let appVisibility = CommandGroupPlacement(name: "appVisibility")
    public static let appTermination = CommandGroupPlacement(name: "appTermination")
    public static let newItem = CommandGroupPlacement(name: "newItem")
    public static let saveItem = CommandGroupPlacement(name: "saveItem")
    public static let importExport = CommandGroupPlacement(name: "importExport")
    public static let printItem = CommandGroupPlacement(name: "printItem")
    public static let undoRedo = CommandGroupPlacement(name: "undoRedo")
    public static let pasteboard = CommandGroupPlacement(name: "pasteboard")
    public static let textEditing = CommandGroupPlacement(name: "textEditing")
    public static let textFormatting = CommandGroupPlacement(name: "textFormatting")
    public static let toolbar = CommandGroupPlacement(name: "toolbar")
    public static let sidebar = CommandGroupPlacement(name: "sidebar")
    public static let windowSize = CommandGroupPlacement(name: "windowSize")
    public static let windowArrangement = CommandGroupPlacement(name: "windowArrangement")
    public static let help = CommandGroupPlacement(name: "help")
}

/// The commands that show and hide the sidebar.
nonisolated public struct SidebarCommands: Commands {
    nonisolated public init() {}
    nonisolated public var body: some Commands { EmptyCommands() }
}

/// The commands that show, hide and customize the toolbar.
nonisolated public struct ToolbarCommands: Commands {
    nonisolated public init() {}
    nonisolated public var body: some Commands { EmptyCommands() }
}

/// The commands that edit text: find, spelling, substitutions.
nonisolated public struct TextEditingCommands: Commands {
    nonisolated public init() {}
    nonisolated public var body: some Commands { EmptyCommands() }
}

/// The commands that format text: fonts, alignment.
nonisolated public struct TextFormattingCommands: Commands {
    nonisolated public init() {}
    nonisolated public var body: some Commands { EmptyCommands() }
}

/// The commands that show and hide an inspector.
nonisolated public struct InspectorCommands: Commands {
    nonisolated public init() {}
    nonisolated public var body: some Commands { EmptyCommands() }
}
