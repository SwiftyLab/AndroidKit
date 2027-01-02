import Foundation
import CoreGraphics
import QuartzCore
import Compositor
import UIKitFoundationShims
import UIKitPlatform
import CoreText
#if os(Android)
import NDKPlatform
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport
#endif

@preconcurrency @MainActor open class UIApplication: UIResponder {
    nonisolated(unsafe) static var _shared: UIApplication?
    /// The app, when `UIApplicationMain` has made it (for the package's other modules).
    nonisolated package static var _running: UIApplication? { _shared }
    open class var shared: UIApplication {
        guard let app = _shared else { fatalError("UIKit: UIApplication.shared used before UIApplicationMain") }
        return app
    }

    private var _delegate: (any UIApplicationDelegate)?
    open var delegate: (any UIApplicationDelegate)? {
        get { _delegate }
        set { _delegate = newValue }
    }

    open private(set) var applicationState: UIApplication.State = .inactive
    /// Keeps the screen on while the app is in front (the window's `FLAG_KEEP_SCREEN_ON`).
    open var isIdleTimerDisabled = false {
        didSet { if isIdleTimerDisabled != oldValue { _SystemEnvironment.service?.setKeepScreenOn(isIdleTimerDisabled) } }
    }
    /// Kept, but not shown: Android launchers draw their own notification dots.
    open var applicationIconBadgeNumber = 0
    open var supportsMultipleScenes: Bool { false }
    /// Right to left when the system's language is written that way.
    open var userInterfaceLayoutDirection: UIUserInterfaceLayoutDirection {
        _SystemEnvironment.appearance.isRightToLeft ? .rightToLeft : .leftToRight
    }
    var _extras = _ApplicationExtras()
    /// From the system font scale (see `UIContentSizeCategory._category(fontScale:)`).
    open var preferredContentSizeCategory: UIContentSizeCategory {
        UIContentSizeCategory._category(fontScale: _AccessibilityState.current.fontScale)
    }
    open var isIgnoringInteractionEvents: Bool { _ignoringEvents > 0 }
    private var _ignoringEvents = 0

    /// The app's windows, held weakly as on iOS: a window the app lets go of (even a visible one) goes away.
    var _windows: [UIWindow] {
        get { _windowRefs.compactMap(\.window) }
        set { _windowRefs = newValue.map(_WeakWindow.init) }
    }
    private var _windowRefs: [_WeakWindow] = []
    var _scenes: [UIScene] = []

    open var windows: [UIWindow] { _windows.sorted { $0.windowLevel.rawValue < $1.windowLevel.rawValue } }
    open var keyWindow: UIWindow? { _windows.first { $0.isKeyWindow } }
    open var connectedScenes: Set<UIScene> { Set(_scenes) }
    open var openSessions: Set<UISceneSession> { Set(_scenes.map(\.session)) }

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    open override var next: UIResponder? { _delegate as? UIResponder }

    open func beginIgnoringInteractionEvents() { _ignoringEvents += 1 }
    open func endIgnoringInteractionEvents() { _ignoringEvents = max(0, _ignoringEvents - 1) }

    // MARK: Actions

    /// The event of the action `sendAction(_:to:from:for:)` is sending, while it does (`SelectorPerforming`
    /// targets get only the sender).
    static var _actionEvent: UIEvent?

    /// Sends an action up the responder chain (or to `target`). Targets must adopt `SelectorPerforming`,
    /// as Android has no ObjC runtime to call a selector on any object.
    @discardableResult
    open func sendAction(_ action: Selector, to target: Any?, from sender: Any?, for event: UIEvent?) -> Bool {
        var receiver: Any? = target
        if receiver == nil {
            let start: UIResponder? = (sender as? UIResponder) ?? UIResponder._firstResponder ?? keyWindow
            receiver = start?.target(forAction: action, withSender: sender)
        }
        if let performer = receiver as? SelectorPerforming {
            let outer = Self._actionEvent
            Self._actionEvent = event
            defer { Self._actionEvent = outer }
            performer.perform(action, with: sender)
            return true
        }
        // Standard edit actions (`cut:`, `copy:`...) reach any responder (Interaction/EditActions.swift).
        if let responder = receiver as? UIResponder { return _StandardEditAction.perform(action, on: responder, sender: sender) }
        return false
    }

    open func sendEvent(_ event: UIEvent) {
        guard _ignoringEvents == 0 else { return }
        var windows: [UIWindow] = []
        for t in event.allTouches ?? [] {
            if let w = t.window, !windows.contains(where: { $0 === w }) { windows.append(w) }
        }
        for w in windows { w.sendEvent(event) }
    }

    // MARK: URLs (UIApplication+System.swift)

    /// Hands the URL to the app that handles it (an Android intent, see `_open`). The completion runs on the main
    /// queue with whether an app took it.
    open func open(_ url: URL, options: [UIApplication.OpenExternalURLOptionsKey: Any] = [:],
                   completionHandler completion: (@MainActor @Sendable (Bool) -> Void)? = nil) {
        let opened = _open(url, nonBrowserOnly: (options[.universalLinksOnly] as? Bool) ?? false)
        if let completion { DispatchQueue.main.async { completion(opened) } }
    }

    @available(*, deprecated)
    open func openURL(_ url: URL) -> Bool { _open(url, nonBrowserOnly: false) }

    /// Whether an installed app handles the URL (`PackageManager.resolveActivity`; Android 11 and later see only
    /// what the manifest's `<queries>` lists, like iOS's `LSApplicationQueriesSchemes`).
    @discardableResult nonisolated open func canOpenURL(_ url: URL) -> Bool { _canOpenURL(url) }

    // MARK: State

    func _setState(_ state: UIApplication.State) {
        applicationState = state
    }

    // MARK: @generated stubs begin UIApplication
    nonisolated public static let backgroundRefreshStatusDidChangeNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIApplicationBackgroundRefreshStatusDidChangeNotification")
    nonisolated public static let didBecomeActiveNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIApplicationDidBecomeActiveNotification")
    nonisolated public static let didChangeStatusBarFrameNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIApplicationDidChangeStatusBarFrameNotification")
    nonisolated public static let didChangeStatusBarOrientationNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIApplicationDidChangeStatusBarOrientationNotification")
    nonisolated public static let didEnterBackgroundNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIApplicationDidEnterBackgroundNotification")
    nonisolated public static let didFinishLaunchingNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIApplicationDidFinishLaunchingNotification")
    nonisolated public static let didReceiveMemoryWarningNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIApplicationDidReceiveMemoryWarningNotification")
    public static let invalidInterfaceOrientationException: NSExceptionName = NSExceptionName(rawValue: "UIApplicationInvalidInterfaceOrientation")
    nonisolated public static let openDefaultApplicationsSettingsURLString: String = "app-settings:default-applications"
    nonisolated public static let openSettingsURLString: String = "app-settings:"
    nonisolated public static let protectedDataDidBecomeAvailableNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIApplicationProtectedDataDidBecomeAvailable")
    nonisolated public static let protectedDataWillBecomeUnavailableNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIApplicationProtectedDataWillBecomeUnavailable")
    nonisolated public static let significantTimeChangeNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIApplicationSignificantTimeChangeNotification")
    public static let stateRestorationBundleVersionKey: String = "UIApplicationStateRestorationBundleVersion"
    public static let stateRestorationSystemVersionKey: String = "UIApplicationStateRestorationSystemVersion"
    public static let stateRestorationTimestampKey: String = "UIApplicationStateRestorationTimestamp"
    public static let stateRestorationUserInterfaceIdiomKey: String = "UIApplicationStateRestorationUserInterfaceIdiom"
    public static let stateRestorationViewControllerStoryboardKey: String = "UIStateRestorationViewControllerStoryboard"
    nonisolated public static let statusBarFrameUserInfoKey: String = "UIApplicationStatusBarFrameUserInfoKey"
    nonisolated public static let statusBarOrientationUserInfoKey: String = "UIApplicationStatusBarOrientationUserInfoKey"
    nonisolated public static let userDidTakeScreenshotNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIApplicationUserDidTakeScreenshotNotification")
    nonisolated public static let willChangeStatusBarFrameNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIApplicationWillChangeStatusBarFrameNotification")
    nonisolated public static let willChangeStatusBarOrientationNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIApplicationWillChangeStatusBarOrientationNotification")
    nonisolated public static let willEnterForegroundNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIApplicationWillEnterForegroundNotification")
    nonisolated public static let willResignActiveNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIApplicationWillResignActiveNotification")
    nonisolated public static let willTerminateNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIApplicationWillTerminateNotification")
    // MARK: @generated stubs end
}

// MARK: - Entry point

extension UIApplicationDelegate {
    /// What `@main` calls: starts UIKit with this type as the app delegate.
    @preconcurrency @MainActor public static func main() {
        _UIApplicationRun(delegateType: Self.self)
    }
}

public func UIApplicationMain(_ argc: Int32, _ argv: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>,
                              _ principalClassName: String?, _ delegateClassName: String?) -> Int32 {
    let type = delegateClassName.flatMap { NSClassFromString($0) }
    MainActor.assumeIsolated { _UIApplicationRun(delegateType: type) }
    return 0
}

/// The older spelling of the arguments, as `CommandLine.unsafeArgv` used to be typed.
public func UIApplicationMain(_ argc: Int32, _ argv: UnsafeMutablePointer<UnsafeMutablePointer<Int8>>!,
                              _ principalClassName: String?, _ delegateClassName: String?) -> Int32 {
    UIApplicationMain(argc, UnsafeMutableRawPointer(argv).assumingMemoryBound(to: UnsafeMutablePointer<CChar>?.self),
                      principalClassName, delegateClassName)
}

extension UIApplication {
    /// The bundle whose `UIAppFonts` the launch registers, when it isn't `Bundle.main`: for tests.
    nonisolated(unsafe) static var _appFontsBundle: Bundle?
}

/// Starts the app: makes the application and its delegate, connects to the platform and runs the
/// launch sequence. Returns once the platform drives events (on Android, the activity's looper).
@MainActor func _UIApplicationRun(delegateType: Any.Type?) {
    if Platforms.current == nil {
        #if os(Android)
        Platforms.current = NDKPlatform.make()
        #endif
    }
    guard let platform = Platforms.current else {
        fatalError("UIKit: no platform: run inside an Android NativeActivity, or set Platforms.current (tests)")
    }
    let app = UIApplication()
    UIApplication._shared = app
    UITheme._readPackagedTheme(from: platform)
    // As on iOS, the fonts Info.plist lists under UIAppFonts work from the start, before the delegate is made.
    _CTFontSystem._registerAppFonts(in: UIApplication._appFontsBundle ?? .main)
    if let type = delegateType {
        guard let responderType = type as? UIResponder.Type, let made = responderType.init(coder: NSCoder()) else {
            fatalError("UIKit: the app delegate \(type) must subclass UIResponder (and inherit init(coder:)) on Android")
        }
        guard let delegate = made as? UIApplicationDelegate else { fatalError("UIKit: \(type) isn't a UIApplicationDelegate") }
        app.delegate = delegate
    }
    let host = _AppHost(app: app, platform: platform)
    _AppHost.current = host
    host.launch()
}

/// Connects UIApplication to the platform: lifecycle, frames and input.
@MainActor final class _AppHost: PlatformClient {
    nonisolated(unsafe) static var current: _AppHost?
    let app: UIApplication
    let platform: any Platform
    private var launched = false
    private var hasWindow = false
    private var pendingActivation = false
    private var lastAppearance = SystemAppearance()
    private var lastOrientation: UIInterfaceOrientation = .portrait

    init(app: UIApplication, platform: any Platform) {
        self.app = app
        self.platform = platform
    }

    func launch() {
        CALayer.onDirty = { [weak self] in self?.platform.requestFrame() }
        // CoreText and text layers set their text with UIKit's text engine.
        _UIKitTextEngine.install()
        // The font scale sets the screen's content size category, so read the settings first.
        _AccessibilityState.refresh(posting: false)
        if let display = platform.display { UIScreen.main._update(display) }
        lastAppearance = _SystemEnvironment.appearance
        lastOrientation = _SystemEnvironment.interfaceOrientation
        let launch = _SystemEnvironment.service?.takeLaunchIntent()
        var options: [UIApplication.LaunchOptionsKey: Any] = [:]
        if let url = launch?.url.flatMap(URL.init(string:)) { options[.url] = url }
        if let source = launch?.sourceApplication { options[.sourceApplication] = source }
        let shortcut = launch?.shortcutType.flatMap { type in app._shortcutItem(type: type) }
        if let shortcut { options[.shortcutItem] = shortcut }
        if let notification = _LocalNotifications.takeLaunchNotification() { options[.localNotification] = notification }
        _UserNotificationsBridge.install()
        let delegate = app.delegate
        // As on iOS, a delegate that returns false from either launch method has handled the shortcut itself.
        var shortcutHandled = shortcut == nil
        var launchRefused = false
        if let delegate {
            let launchOptions = options.isEmpty ? nil : options
            let willFinish = _OptionalRequirement.probe { delegate.application(app, willFinishLaunchingWithOptions: launchOptions) }
            // The main storyboard's initial view controller, in a window that becomes the delegate's. iOS loads it
            // before willFinishLaunching; here it comes after, so the app can register its compiled storyboards there.
            let storyboardWindow = loadMainStoryboard(into: delegate)
            var didFinish: Bool?
            if willFinish != false { didFinish = _OptionalRequirement.probe { delegate.application(app, didFinishLaunchingWithOptions: launchOptions) } }
            if willFinish == false || didFinish == false { shortcutHandled = true; launchRefused = true }
            // As on iOS, it's shown once launching is done, unless the app already has, or replaced it.
            if let storyboardWindow, delegate.window === storyboardWindow, !storyboardWindow.isKeyWindow {
                storyboardWindow.makeKeyAndVisible()
            }
        }
        NotificationCenter.default.post(name: UIApplication.didFinishLaunchingNotification, object: app,
                                        userInfo: options.isEmpty ? nil : Dictionary(uniqueKeysWithValues: options.map { ($0.key.rawValue, $0.value) }))
        connectScene(launch: launch, shortcut: shortcut)
        UITheme._finishReadingPackagedTheme()
        // View controller state, once the windows are up (built in didFinishLaunching or willConnectTo).
        _StateRestoration.restoreApplication(app)
        // As on iOS, a delegate that returns false from a launch method isn't asked to open the URL.
        if app._scenes.isEmpty, !launchRefused, let delegate, let url = options[.url] as? URL {
            var openOptions: [UIApplication.OpenURLOptionsKey: Any] = [:]
            if let source = launch?.sourceApplication { openOptions[.sourceApplication] = source }
            _ = _OptionalRequirement.probe { delegate.application(app, open: url, options: openOptions) }
        }
        if app._scenes.isEmpty, !shortcutHandled, let delegate, let shortcut {
            DispatchQueue.main.async { [app] in
                _ = _OptionalRequirement.probe { delegate.application(app, performActionFor: shortcut) { _ in } }
            }
        }
        launched = true
        platform.start(client: self)
        platform.requestFrame()
    }

    /// The window of `UIMainStoryboardFile`'s initial view controller, set as the delegate's `window`, for an app
    /// without scenes.
    private func loadMainStoryboard(into delegate: any UIApplicationDelegate) -> UIWindow? {
        guard let name = _InfoPlist.mainStoryboardName else { return nil }
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = UIStoryboard(name: name, bundle: nil).instantiateInitialViewController()
        delegate.window = window
        if delegate.window !== window {
            platform.log(.warning, "UIKit: the app delegate must have a window property to use the main storyboard file '\(name)'")
            return nil
        }
        return window
    }

    /// Makes the window scene when the app uses scenes: its delegate answers `configurationForConnecting`,
    /// or `assets/Info.plist` names a scene delegate class.
    private func connectScene(launch: LaunchIntent?, shortcut: UIApplicationShortcutItem?) {
        let session = UISceneSession(role: .windowApplication, configuration: UISceneConfiguration(name: "Default Configuration", sessionRole: .windowApplication))
        let options = UIScene.ConnectionOptions()
        options._sourceApplication = launch?.sourceApplication
        options._shortcutItem = shortcut
        if let url = launch?.url.flatMap(URL.init(string:)) {
            options._urlContexts = [UIOpenURLContext(_url: url, options: UIScene.OpenURLOptions(_sourceApplication: launch?.sourceApplication))]
        }
        var config: UISceneConfiguration?
        if let delegate = app.delegate {
            config = _OptionalRequirement.probe { delegate.application(app, configurationForConnecting: session, options: options) }
        }
        let manifestClass = _InfoPlist.sceneDelegateClassName(configuration: config?.name).flatMap { _resolveClass($0) }
        guard let delegateClass = config?.delegateClass ?? manifestClass else { return }
        let finalConfig = config ?? session.configuration
        if finalConfig.delegateClass == nil { finalConfig.delegateClass = delegateClass }
        let realSession = UISceneSession(role: .windowApplication, configuration: finalConfig)
        _StateRestoration.prepare(realSession, options: options)
        let scene = UIWindowScene(session: realSession, connectionOptions: options)
        guard let responderType = delegateClass as? UIResponder.Type, let made = responderType.init(coder: NSCoder()) as? UISceneDelegate else {
            platform.log(.error, "UIKit: scene delegate \(delegateClass) must subclass UIResponder and adopt UISceneDelegate")
            return
        }
        scene.delegate = made
        app._scenes.append(scene)
        // The configuration's storyboard, or the manifest's UISceneStoryboardFile: its initial view controller, in
        // the scene delegate's window, before it's told of the connection.
        let storyboard = finalConfig.storyboard
            ?? _InfoPlist.sceneStoryboardName(configuration: config?.name).map { UIStoryboard(name: $0, bundle: nil) }
        var storyboardWindow: UIWindow?
        if let storyboard, let windowDelegate = made as? UIWindowSceneDelegate {
            let window = UIWindow(windowScene: scene)
            window.rootViewController = storyboard.instantiateInitialViewController()
            windowDelegate.window = window
            storyboardWindow = windowDelegate.window === window ? window : nil
        }
        made.scene(scene, willConnectTo: realSession, options: options)
        if let storyboardWindow, (made as? UIWindowSceneDelegate)?.window === storyboardWindow, !storyboardWindow.isKeyWindow {
            storyboardWindow.makeKeyAndVisible()
        }
        NotificationCenter.default.post(name: UIScene.willConnectNotification, object: scene)
        if let activity = realSession.stateRestorationActivity, let windowDelegate = made as? UIWindowSceneDelegate {
            _ = _OptionalRequirement.probe { windowDelegate.scene(scene, restoreInteractionStateWith: activity) }
        }
    }

    /// A new intent (or the activity's, after it was recreated): URLs go to `scene(_:openURLContexts:)` or
    /// `application(_:open:options:)`, shortcuts to `windowScene(_:performActionFor:)` or
    /// `application(_:performActionFor:)`.
    private func handleNewIntent() {
        guard launched, let launch = _SystemEnvironment.service?.takeLaunchIntent() else { return }
        let scene = app._scenes.first as? UIWindowScene
        if let url = launch.url.flatMap(URL.init(string:)) {
            if let scene, let delegate = scene.delegate {
                let context = UIOpenURLContext(_url: url, options: UIScene.OpenURLOptions(_sourceApplication: launch.sourceApplication))
                _ = _OptionalRequirement.probe { delegate.scene(scene, openURLContexts: [context]) }
            } else if let delegate = app.delegate {
                var options: [UIApplication.OpenURLOptionsKey: Any] = [:]
                if let source = launch.sourceApplication { options[.sourceApplication] = source }
                _ = _OptionalRequirement.probe { delegate.application(app, open: url, options: options) }
            }
        }
        if let item = launch.shortcutType.flatMap({ app._shortcutItem(type: $0) }) {
            if let scene, let delegate = scene.delegate as? UIWindowSceneDelegate {
                _ = _OptionalRequirement.probe { delegate.windowScene(scene, performActionFor: item) { _ in } }
            } else if let delegate = app.delegate {
                _ = _OptionalRequirement.probe { delegate.application(app, performActionFor: item) { _ in } }
            }
        }
    }

    /// A class by name; `$(PRODUCT_MODULE_NAME).X` resolves against the app delegate's module.
    private func _resolveClass(_ name: String) -> AnyClass? {
        var name = name
        if name.hasPrefix("$(PRODUCT_MODULE_NAME)."), let d = app.delegate {
            let module = String(reflecting: type(of: d)).split(separator: ".").first.map(String.init) ?? ""
            name = module + "." + name.dropFirst("$(PRODUCT_MODULE_NAME).".count)
        }
        return NSClassFromString(name) ?? (_typeByName(name) as? AnyClass)
    }

    // MARK: PlatformClient

    nonisolated func platformWindowDidAppear(_ display: DisplayInfo) {
        MainActor.assumeIsolated {
            hasWindow = true
            displayChanged(display)
            if pendingActivation { activate() }
            _TextInputSession.shared.platformWindowDidAppear()
        }
    }

    nonisolated func platformWindowDidChange(_ display: DisplayInfo) {
        MainActor.assumeIsolated { displayChanged(display) }
    }

    nonisolated func platformWindowDidDisappear() {
        MainActor.assumeIsolated { hasWindow = false }
    }

    private func displayChanged(_ display: DisplayInfo) {
        // Which windows fill the screen has to be read before the screen takes its new size (rotation).
        let filling = app._windows.filter(\._fillsScreen)
        let traits = UIScreen.main.traitCollection
        let scene = app._scenes.first as? UIWindowScene
        // The orientation as it was at the last change: the display's rotation already reads as the new one.
        let geometry = scene.map { (lastOrientation, _OrientationLock.isLocked, $0.screen.bounds, $0.traitCollection) }
        UIScreen.main._update(display)
        let sizeTransitions = _SizeTransitions.begin(windows: filling, previousTraits: traits)
        for w in filling {
            w.frame = UIScreen.main.bounds
            w._setNeedsLayoutRecursively()
        }
        _SizeTransitions.end(sizeTransitions)
        lastAppearance = _SystemEnvironment.appearance
        _TraitChanges.notify(from: traits)
        UIDevice._current._displayDidChange()
        // The scene delegate hears about a new size, orientation or traits, with the previous ones.
        let orientation = _SystemEnvironment.interfaceOrientation
        if let scene, let (before, locked, bounds, sceneTraits) = geometry, let delegate = scene.delegate as? UIWindowSceneDelegate,
           bounds != scene.screen.bounds || before != orientation || scene.traitCollection._differs(from: sceneTraits) {
            let previousSpace = _FrozenCoordinateSpace(bounds: bounds)
            delegate.windowScene(scene, didUpdate: previousSpace, interfaceOrientation: before, traitCollection: sceneTraits)
            delegate.windowScene(scene, didUpdateEffectiveGeometry: UIWindowScene.Geometry(
                _coordinateSpace: previousSpace, interfaceOrientation: before, locked: locked))
        }
        lastOrientation = orientation
        _KeyboardFrames.update(height: CGFloat(display.keyboardHeight) / CGFloat(max(display.scale, 0.01)), screen: UIScreen.main.bounds)
        platform.requestFrame()
    }

    nonisolated func platformFrame(timestamp: Double, targetTimestamp: Double) {
        MainActor.assumeIsolated { frame(timestamp: timestamp, duration: targetTimestamp - timestamp) }
    }

    private func frame(timestamp: Double, duration: Double) {
        _TraitChanges.flushIfNeeded()
        _OrientationLock.update(app._scenes.first as? UIWindowScene)
        _StatusBarContent.update()
        _SystemBars.update()
        CADisplayLink._tick(timestamp: timestamp, duration: duration)
        let now = CACurrentMediaTime()
        CALayer._advanceAnimations(to: now)
        let windows = app.windows.filter { !$0.isHidden }
        // Layout, then drawing, then compositing, as Core Animation's commit does.
        for w in windows { w.layer.layoutIfNeeded() }
        _SearchSuggestionsController.active?.place()
        CATransaction.flush()
        for w in windows { w.layer.layoutIfNeeded() }
        CALayer._clearDirty()
        if hasWindow, let display = platform.display {
            var root = RenderNode()
            root.children = windows.compactMap { $0.layer._renderNode(at: now) }
            if let ring = _AccessibilityTree.shared.focusRing() { root.children.append(ring) }
            if let halo = _FocusEngine.haloNode() { root.children.append(halo) }
            let items = DrawList.make(root, scale: display.scale, viewport: SIMD2(Float(display.width), Float(display.height)))
            platform.present(items, clear: .black)
        }
        CATransaction._runCompletions()
        // The elements accessibility services read, after the frame's layout (when a service is reading).
        _AccessibilityTree.shared.update()
        if CADisplayLink._wantsFrames || CALayer._hasActiveAnimations || CALayer.isDirty { platform.requestFrame() }
    }

    nonisolated func platformTouches(_ touches: [PlatformTouch]) {
        MainActor.assumeIsolated { _TouchRouter.shared.handle(touches, app: app, scale: CGFloat(platform.display?.scale ?? 1)) }
    }

    nonisolated func platformKey(_ key: PlatformKey) -> Bool {
        MainActor.assumeIsolated { _RemoteControl.handle(key) || _KeyRouter.handle(key, app: app) }
    }

    nonisolated func platformSettingsDidChange() {
        MainActor.assumeIsolated {
            _AccessibilityState.refresh(posting: true)
            UIPasteboard.general._noticeExternalChange()
            // Android keeps the clipboard from an app until its window has focus, which comes after it's active.
            NotificationCenter.default.post(name: UIPasteControl._clipboardMayBeReadable, object: nil)
            UIDevice._current._refreshBattery()
            // Dark mode or the language's direction changed while the window kept its size.
            let appearance = _SystemEnvironment.appearance
            if appearance != lastAppearance, let display = platform.display { displayChanged(display) }
            // After the appearance, whose change the scene delegate hears about: this gives the screen both.
            _SystemEnvironment.checkDeviceColors()
            if app.isIdleTimerDisabled { _SystemEnvironment.service?.setKeepScreenOn(true) }
            _OrientationLock.reapply()
            _SystemBars.reapply()
            handleNewIntent()
        }
    }

    nonisolated func platformLifecycle(_ event: PlatformLifecycle) {
        MainActor.assumeIsolated { lifecycle(event) }
    }

    /// iOS's order: each scene's delegate, then the scene's notification, then the app's notification. The app
    /// delegate's lifecycle methods only run when the app has no scenes, as on iOS.
    private func lifecycle(_ event: PlatformLifecycle) {
        let center = NotificationCenter.default
        let delegate = app._scenes.isEmpty ? app.delegate : nil
        let sceneDelegates = app._scenes.compactMap { scene in scene.delegate.map { (scene, $0) } }
        switch event {
        case .willEnterForeground:
            guard app.applicationState == .background else { return }
            _BackgroundTasks.shared.willEnterForeground()
            for (scene, d) in sceneDelegates {
                scene.activationState = .foregroundInactive
                d.sceneWillEnterForeground(scene)
                center.post(name: UIScene.willEnterForegroundNotification, object: scene)
            }
            delegate?.applicationWillEnterForeground(app)
            app._setState(.inactive)
            center.post(name: UIApplication.willEnterForegroundNotification, object: app)
        case .didBecomeActive:
            if hasWindow { activate() } else { pendingActivation = true }
        case .willResignActive:
            pendingActivation = false
            guard app.applicationState == .active else { return }
            for (scene, d) in sceneDelegates {
                scene.activationState = .foregroundInactive
                d.sceneWillResignActive(scene)
                center.post(name: UIScene.willDeactivateNotification, object: scene)
            }
            delegate?.applicationWillResignActive(app)
            app._setState(.inactive)
            center.post(name: UIApplication.willResignActiveNotification, object: app)
            _LocalNotifications.applicationWillResignActive()
            _UserNotificationsBridge.applicationWillResignActive()
        case .didEnterBackground:
            guard app.applicationState != .background else { return }
            app._setState(.background)
            for (scene, d) in sceneDelegates {
                scene.activationState = .background
                d.sceneDidEnterBackground(scene)
                center.post(name: UIScene.didEnterBackgroundNotification, object: scene)
            }
            delegate?.applicationDidEnterBackground(app)
            center.post(name: UIApplication.didEnterBackgroundNotification, object: app)
            _StateRestoration.save(app)
            _BackgroundTasks.shared.didEnterBackground()
        case .willTerminate:
            for (scene, d) in sceneDelegates {
                scene.activationState = .unattached
                d.sceneDidDisconnect(scene)
                center.post(name: UIScene.didDisconnectNotification, object: scene)
            }
            app.delegate?.applicationWillTerminate(app)
            center.post(name: UIApplication.willTerminateNotification, object: app)
            _StateRestoration.discard()
        }
    }

    private var enteredForeground = false

    private func activate() {
        pendingActivation = false
        guard app.applicationState != .active else { return }
        let center = NotificationCenter.default
        // A scene's first activation enters the foreground too (iOS calls sceneWillEnterForeground at launch).
        if !enteredForeground {
            enteredForeground = true
            for scene in app._scenes where scene.activationState == .unattached {
                scene.activationState = .foregroundInactive
                scene.delegate?.sceneWillEnterForeground(scene)
                center.post(name: UIScene.willEnterForegroundNotification, object: scene)
            }
        }
        app._setState(.active)
        for scene in app._scenes {
            scene.activationState = .foregroundActive
            scene.delegate?.sceneDidBecomeActive(scene)
            center.post(name: UIScene.didActivateNotification, object: scene)
        }
        if app._scenes.isEmpty { app.delegate?.applicationDidBecomeActive(app) }
        center.post(name: UIApplication.didBecomeActiveNotification, object: app)
        _LocalNotifications.applicationDidBecomeActive()
        _UserNotificationsBridge.applicationDidBecomeActive()
        _OrientationLock.needsUpdate = true
        platform.requestFrame()
    }

    nonisolated func platformMemoryWarning() {
        MainActor.assumeIsolated {
            app.delegate?.applicationDidReceiveMemoryWarning(app)
            UIViewController._broadcastMemoryWarning()
            NotificationCenter.default.post(name: UIApplication.didReceiveMemoryWarningNotification, object: app)
        }
    }

    nonisolated func platformBack() -> Bool {
        MainActor.assumeIsolated { _handleBack() }
    }

    /// The system back gesture (or key), handled by the frontmost thing that can take it: an open menu (context,
    /// button, bar button or edit menu) or picker pop-up closes; else the topmost presented controller is asked
    /// (a navigation stack inside it pops first; otherwise a sheet, popover or alert dismisses as a swipe down or
    /// a tap outside would, see `_backDismissesPresentation()`); else the visible navigation stack pops, through
    /// containers' visible children (a tab bar controller's selected tab, a split view's shown columns).
    private func _handleBack() -> Bool {
        _InteractivePopGestureRecognizer.takesBack(in: app.keyWindow) || _MenuPresentation.dismissAll() || Self._dismissPickerPopover() || _TextServicesBack.handle() || Self._handleBack(root: app.keyWindow?.rootViewController)
    }

    private static func _dismissPickerPopover() -> Bool {
        guard let popup = _PickerPopover.current, popup.window != nil else { return false }
        popup.dismiss(animated: true)
        return true
    }

    static func _handleBack(root: UIViewController?) -> Bool {
        if let window = root?.viewIfLoaded?.window, _MenuPresentation.dismissAll(in: window) { return true }
        if _dismissPickerPopover() { return true }
        guard let root else { return false }
        let top = root._topmostPresentedInHierarchy ?? root
        if top !== root, top.presentingViewController != nil, top._backDismissesPresentation() { return true }
        return _backPops(top)
    }

    /// Back taken by a navigation stack on screen in `vc` (its top's first): it pops, or ends an active search.
    /// Only children on screen count: a tab bar controller's other tabs keep their stacks. With `dryRun`,
    /// only says whether it would.
    static func _backPops(_ vc: UIViewController, dryRun: Bool = false) -> Bool {
        if let nav = vc as? UINavigationController {
            if let child = nav.topViewController, _backPops(child, dryRun: dryRun) { return true }
            return dryRun ? nav._takesSystemBack : nav._handleSystemBack()
        }
        for child in vc.children.reversed() where child.viewIfLoaded?.window != nil && _backPops(child, dryRun: dryRun) {
            return true
        }
        return false
    }
}

/// The app's Info.plist, read once: iOS apps keep their scene manifest and main storyboard there. It's the APK's
/// `assets/Info.plist`, else the main bundle's (where Gradle packaging's BundlePacker puts it).
enum _InfoPlist {
    nonisolated(unsafe) static var cached: [String: Any]?? = nil
    /// The bundle to read when the APK has no `assets/Info.plist`, when it isn't `Bundle.main`: for tests.
    nonisolated(unsafe) static var bundle: Bundle?

    static var dictionary: [String: Any]? {
        if let cached { return cached }
        var data = Platforms.current?.asset(named: "Info.plist").map { Data($0) }
        if data == nil {
            let path = ((bundle ?? .main).bundlePath as NSString).appendingPathComponent("Info.plist")
            data = FileManager.default.contents(atPath: path)
        }
        let result = data.flatMap { try? PropertyListSerialization.propertyList(from: $0, options: [], format: nil) } as? [String: Any]
        cached = .some(result)
        return result
    }

    /// The manifest's application scene configuration named `name`, else its first.
    static func sceneConfiguration(_ name: String?) -> [String: Any]? {
        guard let manifest = dictionary?["UIApplicationSceneManifest"] as? [String: Any],
              let configs = manifest["UISceneConfigurations"] as? [String: Any],
              let app = configs["UIWindowSceneSessionRoleApplication"] as? [[String: Any]] else { return nil }
        return app.first { name == nil || ($0["UISceneConfigurationName"] as? String) == name } ?? app.first
    }

    static func sceneDelegateClassName(configuration name: String?) -> String? {
        sceneConfiguration(name)?["UISceneDelegateClassName"] as? String
    }

    static func sceneStoryboardName(configuration name: String?) -> String? {
        (sceneConfiguration(name)?["UISceneStoryboardFile"] as? String).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// `UIMainStoryboardFile`, which iOS loads at launch when the app doesn't use scenes.
    static var mainStoryboardName: String? {
        guard dictionary?["UIApplicationSceneManifest"] == nil else { return nil }
        return (dictionary?["UIMainStoryboardFile"] as? String).flatMap { $0.isEmpty ? nil : $0 }
    }
}

/// A window held weakly (UIApplication's and UIWindowScene's window lists).
struct _WeakWindow {
    weak var window: UIWindow?
    init(_ window: UIWindow) { self.window = window }
}
