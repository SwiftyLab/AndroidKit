import Foundation
import CoreGraphics
import UIKitFoundationShims
import UIKitPlatform
import UserNotifications

/// What `UIApplication` keeps for the members below.
@MainActor final class _ApplicationExtras {
    var isNetworkActivityIndicatorVisible = false
    var isStatusBarHidden = false
    var statusBarStyle: UIStatusBarStyle = .default
    var applicationSupportsShakeToEdit = true
    var shortcutItems: [UIApplicationShortcutItem]?
}

/// Background tasks: Android lets a backgrounded app run until the system needs its memory, but makes no
/// promise, so UIKit emulates iOS's budget: tasks begun before or after the app enters the background get 30
/// seconds from then, after which their expiration handlers run on the main queue.
final class _BackgroundTasks: @unchecked Sendable {
    static let shared = _BackgroundTasks()
    static let budget: TimeInterval = 30

    private let lock = NSLock()
    private var next = 1
    private var handlers: [Int: (@MainActor @Sendable () -> Void)?] = [:]
    private var deadline: Date?
    private var timer: DispatchSourceTimer?

    func begin(_ handler: (@MainActor @Sendable () -> Void)?) -> UIBackgroundTaskIdentifier {
        lock.lock()
        defer { lock.unlock() }
        let id = next
        next += 1
        handlers[id] = handler
        return UIBackgroundTaskIdentifier(rawValue: id)
    }

    /// The budget's timer keeps running: a task begun later in the background still expires with it.
    func end(_ identifier: UIBackgroundTaskIdentifier) {
        lock.lock()
        handlers[identifier.rawValue] = nil
        lock.unlock()
    }

    var activeCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return handlers.count
    }

    var timeRemaining: TimeInterval {
        lock.lock()
        defer { lock.unlock() }
        guard let deadline else { return .greatestFiniteMagnitude }
        return max(0, deadline.timeIntervalSinceNow)
    }

    /// The app entered the background: the budget starts.
    func didEnterBackground(budget: TimeInterval = _BackgroundTasks.budget) {
        lock.lock()
        deadline = Date().addingTimeInterval(budget)
        lock.unlock()
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + budget)
        timer.setEventHandler { [weak self] in self?.expire() }
        timer.resume()
        lock.lock()
        self.timer?.cancel()
        self.timer = timer
        lock.unlock()
    }

    /// The app came back: no budget applies.
    func willEnterForeground() {
        lock.lock()
        deadline = nil
        lock.unlock()
        cancelTimer()
    }

    private func cancelTimer() {
        lock.lock()
        timer?.cancel()
        timer = nil
        lock.unlock()
    }

    private func expire() {
        lock.lock()
        let pending = handlers.values.compactMap { $0 }
        timer = nil
        lock.unlock()
        MainActor.assumeIsolated { for handler in pending { handler() } }
    }
}

extension UIApplication {
    // MARK: Opening URLs

    nonisolated public static var openNotificationSettingsURLString: String { "app-settings:notifications" }

    /// Hands the URL to the app that handles it, through an Android intent: `ACTION_VIEW` (web pages, `geo:`,
    /// other apps' schemes), `ACTION_DIAL` for `tel:`, `ACTION_SENDTO` for `mailto:` and `sms:`.
    /// `openSettingsURLString` shows the app's page in Settings. `.universalLinksOnly` only opens an app that
    /// isn't a browser (`FLAG_ACTIVITY_REQUIRE_NON_BROWSER`). The completion runs on the main queue with whether
    /// an app took it.
    func _open(_ url: URL, nonBrowserOnly: Bool) -> Bool {
        guard let service = _SystemEnvironment.service else {
            Platforms.current?.log(.warning, "UIApplication.open(\(url)): there's no system service to start another app")
            return false
        }
        if url.absoluteString.hasPrefix("app-settings:") { return service.openAppSettings() }
        return service.open(url: url.absoluteString, nonBrowserOnly: nonBrowserOnly)
    }

    /// Whether an installed app handles the URL (`PackageManager.resolveActivity`). From Android 11, apps only
    /// see the apps their manifest's `<queries>` names, much like iOS's `LSApplicationQueriesSchemes`.
    nonisolated func _canOpenURL(_ url: URL) -> Bool {
        if url.absoluteString.hasPrefix("app-settings:") { return true }
        return _SystemEnvironment.service?.canOpen(url: url.absoluteString) ?? false
    }

    // MARK: Alternate icons

    /// Android apps can't change their launcher icon at run time (short of activity aliases declared ahead).
    public var supportsAlternateIcons: Bool { false }
    public var alternateIconName: String? { nil }
    public func setAlternateIconName(_ alternateIconName: String?, completionHandler: (@Sendable ((any Error)?) -> Void)? = nil) {
        let error = NSError(domain: NSCocoaErrorDomain, code: 3328 /* NSFeatureUnsupportedError */, userInfo: [
            NSLocalizedDescriptionKey: "Alternate app icons aren't supported on Android.",
        ])
        DispatchQueue.main.async { completionHandler?(error) }
    }

    // MARK: Background

    public class var backgroundFetchIntervalMinimum: TimeInterval { 0 }
    public class var backgroundFetchIntervalNever: TimeInterval { .greatestFiniteMagnitude }
    /// Android has no background fetch for apps to opt into.
    public var backgroundRefreshStatus: UIBackgroundRefreshStatus { .restricted }
    public func setMinimumBackgroundFetchInterval(_ minimumBackgroundFetchInterval: TimeInterval) {}

    @discardableResult nonisolated public func beginBackgroundTask(expirationHandler handler: (@MainActor @Sendable () -> Void)? = nil) -> UIBackgroundTaskIdentifier {
        _BackgroundTasks.shared.begin(handler)
    }

    @discardableResult nonisolated public func beginBackgroundTask(withName taskName: String?, expirationHandler handler: (@MainActor @Sendable () -> Void)? = nil) -> UIBackgroundTaskIdentifier {
        _BackgroundTasks.shared.begin(handler)
    }

    nonisolated public func endBackgroundTask(_ identifier: UIBackgroundTaskIdentifier) {
        _BackgroundTasks.shared.end(identifier)
    }

    /// In the background, what's left of the 30 seconds background tasks get; in the foreground, unlimited.
    nonisolated public var backgroundTimeRemaining: TimeInterval { _BackgroundTasks.shared.timeRemaining }

    @discardableResult public func setKeepAliveTimeout(_ timeout: TimeInterval, handler keepAliveHandler: (() -> Void)? = nil) -> Bool { false }
    public func clearKeepAliveTimeout() {}
    /// Media keys then reach the responder chain as remote-control events (UIResponder+Extras.swift).
    public func beginReceivingRemoteControlEvents() { _RemoteControl.isReceiving = true }
    public func endReceivingRemoteControlEvents() { _RemoteControl.isReceiving = false }
    public func ignoreSnapshotOnNextApplicationLaunch() {}
    nonisolated public var isProtectedDataAvailable: Bool { true }
    public var systemPrefersReducedResourceUsage: Bool { false }
    nonisolated public class var systemPrefersReducedResourceUsageDidChangeNotification: NSNotification.Name {
        NSNotification.Name(rawValue: "UIApplicationSystemPrefersReducedResourceUsageDidChangeNotification")
    }
    nonisolated public func isDefault(_ category: UIApplication.Category) throws -> Bool { false }

    // MARK: Remote notifications

    /// Registers with the push service set in `RemotePush.provider` (UserNotifications), whose token goes to the
    /// delegate's `application(_:didRegisterForRemoteNotificationsWithDeviceToken:)`. Without one, the delegate's
    /// `application(_:didFailToRegisterForRemoteNotificationsWithError:)` hears why: Android delivers push through
    /// a push service's SDK (Firebase Cloud Messaging), which AndroidKit doesn't include.
    public func registerForRemoteNotifications() {
        _UserNotificationsBridge.install()
        guard let provider = RemotePush.provider else {
            let error = NSError(domain: NSCocoaErrorDomain, code: 3010 /* REMOTE_NOTIFICATION_SIMULATOR_NOT_SUPPORTED_ERROR */, userInfo: [
                NSLocalizedDescriptionKey: "Remote notifications aren't available: Android delivers push through a push service such as Firebase Cloud Messaging, and no RemotePush.provider is set.",
            ])
            DispatchQueue.main.async { [self] in
                guard let delegate else { return }
                _ = _OptionalRequirement.probe { delegate.application(self, didFailToRegisterForRemoteNotificationsWithError: error) }
            }
            return
        }
        provider.register { result in
            DispatchQueue.main.async { [self] in
                switch result {
                case .success(let token):
                    _UserNotificationsBridge.registeredForRemoteNotifications = true
                    guard let delegate else { return }
                    _ = _OptionalRequirement.probe { delegate.application(self, didRegisterForRemoteNotificationsWithDeviceToken: token) }
                case .failure(let error):
                    guard let delegate else { return }
                    _ = _OptionalRequirement.probe { delegate.application(self, didFailToRegisterForRemoteNotificationsWithError: error) }
                }
            }
        }
    }
    public func unregisterForRemoteNotifications() {
        RemotePush.provider?.unregister()
        _UserNotificationsBridge.registeredForRemoteNotifications = false
    }
    public var isRegisteredForRemoteNotifications: Bool { _UserNotificationsBridge.registeredForRemoteNotifications }
    public func registerForRemoteNotifications(matching types: UIRemoteNotificationType) { registerForRemoteNotifications() }
    @discardableResult public func enabledRemoteNotificationTypes() -> UIRemoteNotificationType { [] }
    /// Asks for permission to post notifications (Android 13's POST_NOTIFICATIONS); see UILocalNotification.swift.
    public func registerUserNotificationSettings(_ notificationSettings: UIUserNotificationSettings) {
        _LocalNotifications.register(notificationSettings)
    }
    public var currentUserNotificationSettings: UIUserNotificationSettings? { _LocalNotifications.current }

    // MARK: Status bar (deprecated on iOS)

    public var isNetworkActivityIndicatorVisible: Bool {
        get { _extras.isNetworkActivityIndicatorVisible }
        set { _extras.isNetworkActivityIndicatorVisible = newValue }
    }
    /// Stored only: Android's status bar stays (UIKit draws under it, see the safe area).
    public var isStatusBarHidden: Bool {
        get { _extras.isStatusBarHidden }
        set { _extras.isStatusBarHidden = newValue }
    }
    public func setStatusBarHidden(_ hidden: Bool, with animation: UIStatusBarAnimation) { isStatusBarHidden = hidden }
    /// Stored only: the activity theme picks dark icons by day and light ones in dark mode.
    public var statusBarStyle: UIStatusBarStyle {
        get { _extras.statusBarStyle }
        set { _extras.statusBarStyle = newValue }
    }
    public func setStatusBarStyle(_ statusBarStyle: UIStatusBarStyle, animated: Bool) { self.statusBarStyle = statusBarStyle }
    public var statusBarFrame: CGRect { _statusBarFrame }
    var _statusBarFrame: CGRect {
        CGRect(x: 0, y: 0, width: UIScreen.main.bounds.width, height: UIScreen.main._safeAreaInsets.top)
    }
    public var statusBarOrientation: UIInterfaceOrientation {
        get { _SystemEnvironment.interfaceOrientation }
        set {}
    }
    public func setStatusBarOrientation(_ interfaceOrientation: UIInterfaceOrientation, animated: Bool) {}
    public var statusBarOrientationAnimationDuration: TimeInterval { 0.4 }
    public var applicationSupportsShakeToEdit: Bool {
        get { _extras.applicationSupportsShakeToEdit }
        set { _extras.applicationSupportsShakeToEdit = newValue }
    }
    public func setNewsstandIconImage(_ image: UIImage?) {}

    // MARK: Shortcuts

    /// The app's dynamic launcher shortcuts (Android's `ShortcutManager`, at most four). Choosing one launches
    /// the app with it: the scene's `connectionOptions.shortcutItem`, or the delegate's
    /// `application(_:performActionFor:completionHandler:)`. Icons aren't passed on: the launcher shows the app's.
    public var shortcutItems: [UIApplicationShortcutItem]? {
        get { _extras.shortcutItems }
        set {
            _extras.shortcutItems = newValue
            _SystemEnvironment.service?.setShortcuts((newValue ?? []).map {
                AppShortcut(type: $0.type, title: $0.localizedTitle, subtitle: $0.localizedSubtitle)
            })
        }
    }

    /// The item for a shortcut the launcher started the app with: one set this run, else one from
    /// `UIApplicationShortcutItems` in `assets/Info.plist`, else one with the type for its title (the app was
    /// restarted since it set its items).
    func _shortcutItem(type: String) -> UIApplicationShortcutItem {
        if let item = shortcutItems?.first(where: { $0.type == type }) { return item }
        let declared = (_InfoPlist.dictionary?["UIApplicationShortcutItems"] as? [[String: Any]]) ?? []
        if let entry = declared.first(where: { ($0["UIApplicationShortcutItemType"] as? String) == type }) {
            return UIApplicationShortcutItem(type: type, localizedTitle: entry["UIApplicationShortcutItemTitle"] as? String ?? type,
                                             localizedSubtitle: entry["UIApplicationShortcutItemSubtitle"] as? String, icon: nil)
        }
        return UIApplicationShortcutItem(type: type, localizedTitle: type)
    }

    // MARK: Orientation

    /// The delegate's `application(_:supportedInterfaceOrientationsFor:)`, else `UISupportedInterfaceOrientations` in
    /// `assets/Info.plist`, else all but upside down on a phone and all on a pad.
    @discardableResult public func supportedInterfaceOrientations(for window: UIWindow?) -> UIInterfaceOrientationMask {
        if let delegate, let mask = _OptionalRequirement.probe({ delegate.application(self, supportedInterfaceOrientationsFor: window) }) {
            return mask
        }
        let pad = UIScreen.main.traitCollection.userInterfaceIdiom == .pad
        if let list = (_InfoPlist.dictionary?[pad ? "UISupportedInterfaceOrientations~ipad" : "UISupportedInterfaceOrientations"]
                        ?? _InfoPlist.dictionary?["UISupportedInterfaceOrientations"]) as? [String] {
            var mask: UIInterfaceOrientationMask = []
            for name in list {
                switch name {
                case "UIInterfaceOrientationPortrait": mask.insert(.portrait)
                case "UIInterfaceOrientationPortraitUpsideDown": mask.insert(.portraitUpsideDown)
                case "UIInterfaceOrientationLandscapeLeft": mask.insert(.landscapeLeft)
                case "UIInterfaceOrientationLandscapeRight": mask.insert(.landscapeRight)
                default: break
                }
            }
            if !mask.isEmpty { return mask }
        }
        return pad ? .all : .allButUpsideDown
    }

    // MARK: Scenes

    /// Android shows an app in one window: the one scene can't be joined by more.
    @preconcurrency @MainActor public func activateSceneSession(for request: UISceneSessionActivationRequest, errorHandler: ((any Error) -> Void)? = nil) {
        errorHandler?(UISceneError(.multipleScenesNotSupported))
    }

    /// Activating the existing session brings nothing new (it's already in front); a new one isn't supported.
    public func requestSceneSessionActivation(_ sceneSession: UISceneSession?, userActivity: NSUserActivity?, options: UIScene.ActivationRequestOptions?, errorHandler: ((any Error) -> Void)? = nil) {
        if let sceneSession, openSessions.contains(sceneSession) { return }
        errorHandler?(UISceneError(.multipleScenesNotSupported))
    }

    /// Destroying the app's only session closes the app, like swiping it away.
    public func requestSceneSessionDestruction(_ sceneSession: UISceneSession, options: UISceneDestructionRequestOptions?, errorHandler: ((any Error) -> Void)? = nil) {
        guard openSessions.contains(sceneSession) else {
            errorHandler?(UISceneError(.requestDenied))
            return
        }
        Platforms.current?.finish()
    }

    public func requestSceneSessionRefresh(_ sceneSession: UISceneSession) {}

    // MARK: State restoration and local notifications

    /// State is saved when the app goes to the background (see `_StateRestoration`); nothing to wait for.
    public func extendStateRestoration() {}
    public func completeStateRestoration() {}
    /// Objects other than view controllers and views aren't restored.
    public class func registerObject(forStateRestoration object: any UIStateRestoring, restorationIdentifier: String) {}

    /// Local notifications go through Android's AlarmManager and NotificationManager (UILocalNotification.swift).
    public func scheduleLocalNotification(_ notification: UILocalNotification) { _LocalNotifications.schedule(notification) }
    public func presentLocalNotificationNow(_ notification: UILocalNotification) { _LocalNotifications.schedule(notification, now: true) }
    public func cancelLocalNotification(_ notification: UILocalNotification) { _LocalNotifications.cancel(notification) }
    public func cancelAllLocalNotifications() { _LocalNotifications.cancelAll() }
    public var scheduledLocalNotifications: [UILocalNotification]? {
        get { _LocalNotifications.scheduled }
        set { _LocalNotifications.setScheduled(newValue) }
    }
}
