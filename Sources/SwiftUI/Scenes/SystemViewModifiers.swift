// View modifiers that reach the scene and the system: URLs and activities the app is opened with, the status bar,
// the navigation bar's gesture handle, and the window.
import UIKit

// MARK: Opened URLs and activities

/// The `onOpenURL` and `onContinueUserActivity` handlers of the views shown, newest last.
@MainActor enum _OpenURLHandlers {
    static var handlers: [(owner: ObjectIdentifier, action: (URL) -> Void)] = []

    /// Gives `url` to every view that handles URLs. Returns whether one did.
    @discardableResult
    static func handle(_ url: URL) -> Bool {
        let current = handlers
        for handler in current { handler.action(url) }
        return !current.isEmpty
    }
}

@MainActor enum _UserActivityHandlers {
    static var handlers: [(owner: ObjectIdentifier, type: String, action: (NSUserActivity) -> Void)] = []

    @discardableResult
    static func handle(_ activity: NSUserActivity) -> Bool {
        var handled = false
        for handler in handlers where handler.type == activity.activityType {
            handler.action(activity)
            handled = true
        }
        // A universal link with no activity handler goes to the URL handlers, as on iOS.
        if !handled, activity.activityType == NSUserActivityTypeBrowsingWeb, let url = activity.webpageURL {
            handled = _OpenURLHandlers.handle(url)
        }
        return handled
    }
}

struct _OpenURLModifier: ViewModifier, _PrimitiveModifier {
    let action: (URL) -> Void
    typealias Body = Never
    func makeNode() -> ViewNode { OpenURLNode() }
}

@MainActor final class OpenURLNode: ModifierNode<_OpenURLModifier> {
    override var isTransparent: Bool { true }

    override func didUpdateContent() {
        let id = ObjectIdentifier(self)
        let action = modifier.action
        if let index = _OpenURLHandlers.handlers.firstIndex(where: { $0.owner == id }) {
            _OpenURLHandlers.handlers[index].action = action
        } else {
            _OpenURLHandlers.handlers.append((id, action))
        }
    }

    override func didUnmount() {
        let id = ObjectIdentifier(self)
        _OpenURLHandlers.handlers.removeAll { $0.owner == id }
    }
}

struct _ContinueUserActivityModifier: ViewModifier, _PrimitiveModifier {
    let type: String
    let action: (NSUserActivity) -> Void
    typealias Body = Never
    func makeNode() -> ViewNode { ContinueUserActivityNode() }
}

@MainActor final class ContinueUserActivityNode: ModifierNode<_ContinueUserActivityModifier> {
    override var isTransparent: Bool { true }

    override func didUpdateContent() {
        let id = ObjectIdentifier(self)
        _UserActivityHandlers.handlers.removeAll { $0.owner == id }
        _UserActivityHandlers.handlers.append((id, modifier.type, modifier.action))
    }

    override func didUnmount() {
        let id = ObjectIdentifier(self)
        _UserActivityHandlers.handlers.removeAll { $0.owner == id }
    }
}

/// Advertises an activity while the view is shown: the hosting controller's `userActivity`.
struct _UserActivityModifier: ViewModifier, _PrimitiveModifier {
    let type: String
    let isActive: Bool
    let update: (NSUserActivity) -> Void
    typealias Body = Never
    func makeNode() -> ViewNode { UserActivityNode() }
}

@MainActor final class UserActivityNode: ModifierNode<_UserActivityModifier> {
    override var isTransparent: Bool { true }
    private var activity: NSUserActivity?

    override func didUpdateContent() {
        guard modifier.isActive else {
            activity?.resignCurrent()
            if let activity, viewController?.userActivity === activity { viewController?.userActivity = nil }
            activity = nil
            return
        }
        let activity = activity?.activityType == modifier.type ? activity! : NSUserActivity(activityType: modifier.type)
        self.activity = activity
        modifier.update(activity)
        activity.becomeCurrent()
        viewController?.userActivity = activity
    }

    override func didUnmount() {
        activity?.invalidate()
        if let activity, viewController?.userActivity === activity { viewController?.userActivity = nil }
        activity = nil
    }
}

extension View {
    /// Runs `action` with each URL the app is asked to open while this view is shown: a deep link or a universal
    /// link the app is launched or brought back with, which the app's `WindowGroup` scene passes on.
    public func onOpenURL(perform action: @escaping (URL) -> ()) -> some View {
        modifier(_OpenURLModifier(action: action))
    }

    /// Opens the URLs that links and `openURL` open inside this view in the app, or outside it. Android opens them in
    /// the browser either way.
    @MainActor @preconcurrency public func onOpenURL(prefersInApp: Bool) -> some View {
        environment(\.openURL, OpenURLAction { url in .systemAction(url, prefersInApp: prefersInApp) })
    }

    /// Runs `action` with each activity of `activityType` the app is continued with while this view is shown.
    public func onContinueUserActivity(_ activityType: String, perform action: @escaping (NSUserActivity) -> ()) -> some View {
        modifier(_ContinueUserActivityModifier(type: activityType, action: action))
    }

    /// Advertises an activity of `activityType` while this view is shown and `isActive`, filled in by `update`.
    public func userActivity(_ activityType: String, isActive: Bool = true, _ update: @escaping (NSUserActivity) -> ()) -> some View {
        modifier(_UserActivityModifier(type: activityType, isActive: isActive, update: update))
    }

    /// Advertises an activity for `element` while it isn't nil.
    public func userActivity<P>(_ activityType: String, element: P?, _ update: @escaping (P, NSUserActivity) -> ()) -> some View {
        modifier(_UserActivityModifier(type: activityType, isActive: element != nil) { activity in
            if let element { update(element, activity) }
        })
    }

    /// Which scene handles the URLs and activities this view's scene is opened with. Android has one scene.
    public func handlesExternalEvents(preferring: Set<String>, allowing: Set<String>) -> some View { self }
}

extension OpenURLAction.Result {
    /// Has the system open `url` (or the URL given), in the app if `prefersInApp`. Android opens it in the browser.
    public static func systemAction(_ url: URL? = nil, prefersInApp: Bool) -> OpenURLAction.Result {
        OpenURLAction.Result(handled: false, url: url, prefersInApp: prefersInApp)
    }
}

extension OpenURLAction {
    /// Opens `url`, in the app if `prefersInApp`. Android opens it in the browser.
    @MainActor @preconcurrency public func callAsFunction(_ url: URL, prefersInApp: Bool) { callAsFunction(url) }
}

// MARK: System bars

/// What a hosting controller's content asks of Android's system bars.
struct _HostingSystemBars: Equatable {
    var statusBarHidden: Bool?
    var overlaysHidden: Bool?
    var deferredEdges: UIRectEdge?
}

@MainActor protocol _HostingSystemBarsOwner: AnyObject {
    var _systemBars: _HostingSystemBars { get set }
}

struct _SystemBarsModifier: ViewModifier, _PrimitiveModifier {
    let keyPath: WritableKeyPath<_HostingSystemBars, Bool?>?
    let value: Bool?
    let edges: UIRectEdge?
    typealias Body = Never
    func makeNode() -> ViewNode { SystemBarsNode() }
}

/// Sets a preference of the hosting controller the view is in, and clears it when the view goes.
@MainActor final class SystemBarsNode: ModifierNode<_SystemBarsModifier> {
    override var isTransparent: Bool { true }
    private weak var owner: (any _HostingSystemBarsOwner)?

    override func didUpdateContent() {
        apply()
        host?.afterLayout { [weak self] in self?.apply() }
    }

    private func apply() {
        guard isMounted, let owner = viewController as? any _HostingSystemBarsOwner else { return }
        self.owner = owner
        if let keyPath = modifier.keyPath {
            if owner._systemBars[keyPath: keyPath] != modifier.value { owner._systemBars[keyPath: keyPath] = modifier.value }
        } else if owner._systemBars.deferredEdges != modifier.edges {
            owner._systemBars.deferredEdges = modifier.edges
        }
    }

    override func didUnmount() {
        guard let owner else { return }
        if let keyPath = modifier.keyPath { owner._systemBars[keyPath: keyPath] = nil } else { owner._systemBars.deferredEdges = nil }
    }
}

extension View {
    /// Hides or shows the status bar while this view is shown.
    @available(*, deprecated, renamed: "statusBarHidden(_:)")
    public func statusBar(hidden: Bool) -> some View { statusBarHidden(hidden) }

    /// Hides or shows the status bar while this view is shown.
    public func statusBarHidden(_ hidden: Bool = true) -> some View {
        modifier(_SystemBarsModifier(keyPath: \.statusBarHidden, value: hidden, edges: nil))
    }

    /// Whether the system's overlays stay shown while this view is: `.hidden` hides Android's navigation bar (the
    /// gesture handle) until a swipe from the edge shows it for a moment.
    public func persistentSystemOverlays(_ visibility: Visibility) -> some View {
        modifier(_SystemBarsModifier(keyPath: \.overlaysHidden, value: visibility == .automatic ? nil : visibility == .hidden, edges: nil))
    }

    /// Keeps the system's gestures off `edges` while this view is shown: Android keeps its back gesture off the
    /// leading and trailing edges, and can't defer the top or bottom one.
    public func defersSystemGestures(on edges: Edge.Set) -> some View {
        var rect: UIRectEdge = []
        if edges.contains(.top) { rect.insert(.top) }
        if edges.contains(.bottom) { rect.insert(.bottom) }
        if edges.contains(.leading) { rect.insert(.left) }
        if edges.contains(.trailing) { rect.insert(.right) }
        return modifier(_SystemBarsModifier(keyPath: nil, value: nil, edges: rect))
    }

    // MARK: Windows

    /// Whether a click in an inactive window both activates it and reaches this view. Android's one window is
    /// active while it shows.
    public func allowsWindowActivationEvents() -> some View { self }

    public func allowsWindowActivationEvents(_ value: Bool?) -> some View { self }

    /// Runs `action` as a person starts and stops resizing the window. Android resizes its window in one step, so it
    /// isn't called.
    public func onInteractiveResizeChange(_ action: @escaping (Bool) -> Void) -> some View { self }

    /// Whether the window's toolbar shows in full screen; Android's window has no toolbar of its own.
    public func windowToolbarFullScreenVisibility(_ visibility: WindowToolbarFullScreenVisibility) -> some View { self }
}
