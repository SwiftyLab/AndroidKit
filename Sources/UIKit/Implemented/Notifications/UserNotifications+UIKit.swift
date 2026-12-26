import Foundation
import UserNotifications

// Connects the UserNotifications module (which doesn't depend on UIKit) to the app: the notification center
// hears when the app comes to the front and goes, remote notifications reach the app delegate, and the badge
// count is kept in `applicationIconBadgeNumber`.

extension UIApplicationDelegate {
    /// Not implemented: remote notifications go to `application(_:didReceiveRemoteNotification:)` instead, as on iOS.
    public func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                            fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        _optionalRequirementSkipped()
    }
}

/// Runs its body once, whichever thread asks first (a delegate may call its completion handler from any).
final class _RunOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var body: (() -> Void)?

    init(_ body: @escaping () -> Void) { self.body = body }

    func run() {
        let take = lock.withLock { () -> (() -> Void)? in
            defer { body = nil }
            return body
        }
        take?()
    }
}

@MainActor enum _UserNotificationsBridge {
    static let registeredKey = "UIKit.registeredForRemoteNotifications"

    /// Kept across launches, as iOS keeps the registration: true from the first token until unregistering.
    static var registeredForRemoteNotifications: Bool {
        get { UserDefaults.standard.bool(forKey: registeredKey) }
        set { UserDefaults.standard.set(newValue, forKey: registeredKey) }
    }

    /// Sets the module's hooks (again, which is harmless).
    static func install() {
        UNUserNotificationCenter._badgeCountChanged = { count in
            MainActor.assumeIsolated { UIApplication._shared?.applicationIconBadgeNumber = count }
        }
        RemotePush._remoteNotificationHandler = { userInfo, completion in
            MainActor.assumeIsolated { deliverRemoteNotification(userInfo, completion: completion) }
        }
    }

    /// Hands a remote notification to the app delegate: to its fetch-completion form when it has one, else to the
    /// older form (whereupon the completion runs at once).
    static func deliverRemoteNotification(_ userInfo: [AnyHashable: Any], completion: @escaping () -> Void) {
        guard let app = UIApplication._shared, let delegate = app.delegate else { completion(); return }
        let once = _RunOnce(completion)
        let handled = _OptionalRequirement.probe {
            delegate.application(app, didReceiveRemoteNotification: userInfo) { _ in once.run() }
        }
        if handled == nil {
            delegate.application(app, didReceiveRemoteNotification: userInfo)
            once.run()
        }
    }

    static func applicationDidBecomeActive() {
        install()
        UNUserNotificationCenter.current()._applicationDidBecomeActive()
    }

    static func applicationWillResignActive() {
        UNUserNotificationCenter.current()._applicationWillResignActive()
    }
}
