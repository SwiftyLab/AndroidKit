import Testing
import Foundation
import UIKitPlatform
import UserNotifications
import UserNotificationsUI
@testable import UIKit

// The app side of UserNotifications: remote registration through a push provider, remote messages reaching the app
// delegate, the badge count, and content extensions' shape. How the center hands responses over when the app becomes
// active is tested in UserNotificationsTests (whose suite shares the center with these, running at the same time).

/// A content extension's view controller, as shared code declares one (never shown on Android).
final class ContentExtensionShape: UIViewController, UNNotificationContentExtension {
    func didReceive(_ notification: UNNotification) {
        preferredContentSize = CGSize(width: view.bounds.width, height: 50)
        extensionContext?.notificationActions = [UNNotificationAction(identifier: "a", title: "A")]
    }

    func didReceive(_ response: UNNotificationResponse,
                    completionHandler completion: @escaping (UNNotificationContentExtensionResponseOption) -> Void) {
        completion(response.actionIdentifier == UNNotificationDismissActionIdentifier ? .dismiss : .dismissAndForwardAction)
    }
}

extension SharedStateTests {
@MainActor @Suite struct UserNotificationsAppTests {
    final class Provider: RemotePushProvider {
        var result: Result<Data, any Error> = .success(Data("token-123".utf8))
        var unregistered = false
        func register(completion: @escaping (Result<Data, any Error>) -> Void) { completion(result) }
        func unregister() { unregistered = true }
    }

    final class AppLog: UIResponder, UIApplicationDelegate {
        var token: Data?
        var failure: (any Error)?
        var remote: [[AnyHashable: Any]] = []
        func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) { token = deviceToken }
        func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) { failure = error }
        func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                         fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
            remote.append(userInfo)
            completionHandler(.newData)
        }
    }

    func withApp(_ body: (UIApplication, AppLog) async throws -> Void) async rethrows {
        let savedApp = UIApplication._shared
        let savedProvider = RemotePush.provider
        let app = UIApplication()
        let log = AppLog()
        app.delegate = log
        UIApplication._shared = app
        defer {
            UIApplication._shared = savedApp
            RemotePush.provider = savedProvider
        }
        try await body(app, log)
    }

    func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<200 where !condition() { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    @Test func registeringGoesThroughThePushProvider() async {
        await withApp { app, log in
            app.unregisterForRemoteNotifications()
            RemotePush.provider = nil
            app.registerForRemoteNotifications()
            await waitUntil { log.failure != nil }
            #expect(log.failure != nil && !app.isRegisteredForRemoteNotifications)

            let provider = Provider()
            RemotePush.provider = provider
            app.registerForRemoteNotifications()
            await waitUntil { log.token != nil }
            #expect(log.token == Data("token-123".utf8))
            #expect(app.isRegisteredForRemoteNotifications)
            // Kept for the next launch, as iOS keeps it.
            #expect(UserDefaults.standard.bool(forKey: _UserNotificationsBridge.registeredKey))
            app.unregisterForRemoteNotifications()
            #expect(provider.unregistered && !app.isRegisteredForRemoteNotifications)
        }
    }

    // The UserNotifications tests run at the same time and set the same hooks, so this one sets and uses them without
    // awaiting in between, and puts them back.

    @Test func remoteMessagesReachTheAppDelegate() async {
        await withApp { app, log in
            let savedHandler = RemotePush._remoteNotificationHandler, savedBadge = UNUserNotificationCenter._badgeCountChanged
            defer {
                RemotePush._remoteNotificationHandler = savedHandler
                UNUserNotificationCenter._badgeCountChanged = savedBadge
            }
            _UserNotificationsBridge.install()
            let info = RemotePush.userInfo(from: RemotePushMessage(data: ["content-available": "1", "itemId": "9"]))
            var done = false
            RemotePush._remoteNotificationHandler?(info) { done = true }
            #expect(done)
            #expect(log.remote.first?["itemId"] as? String == "9")
            #expect((log.remote.first?["aps"] as? [String: Any])?["content-available"] as? Int == 1)
            UNUserNotificationCenter._badgeCountChanged?(3)
            #expect(app.applicationIconBadgeNumber == 3)
        }
    }

    /// An app delegate with only the older remote notification method.
    final class LegacyAppLog: UIResponder, UIApplicationDelegate {
        var remote: [[AnyHashable: Any]] = []
        func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any]) {
            remote.append(userInfo)
        }
    }

    @Test func theOlderRemoteMethodIsTheFallback() async {
        await withApp { app, _ in
            let legacy = LegacyAppLog()
            app.delegate = legacy
            let savedHandler = RemotePush._remoteNotificationHandler, savedBadge = UNUserNotificationCenter._badgeCountChanged
            defer {
                RemotePush._remoteNotificationHandler = savedHandler
                UNUserNotificationCenter._badgeCountChanged = savedBadge
            }
            _UserNotificationsBridge.install()
            var done = 0
            RemotePush._remoteNotificationHandler?(["aps": ["content-available": 1], "k": "v"]) { done += 1 }
            #expect(done == 1)
            #expect(legacy.remote.count == 1 && legacy.remote.first?["k"] as? String == "v")
        }
    }

    @Test func extensionContextsKeepTheirOwnActions() async {
        let first = NSExtensionContext()
        first.notificationActions = [UNNotificationAction(identifier: "x", title: "X")]
        #expect(first.notificationActions.map(\.identifier) == ["x"])
        #expect(NSExtensionContext().notificationActions.isEmpty)
        await withApp { _, _ in
            // Through the app's open(_:options:completionHandler:): the completion comes, whether or not an app took it.
            var opened: Bool?
            first.open(URL(string: "https://example.com")!) { opened = $0 }
            await waitUntil { opened != nil }
            #expect(opened != nil)
            first.open(URL(string: "https://example.com")!)
        }
    }

    @Test func contentExtensionsCompileButNeverRun() {
        let controller = ContentExtensionShape()
        #expect(controller.mediaPlayPauseButtonType == .none)
        #expect(!UNUserNotificationCenter.current().supportsContentExtensions)
    }
}
}
