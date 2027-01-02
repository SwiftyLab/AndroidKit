// As on iOS, `import UserNotificationsUI` brings UserNotifications and UIKit along.
@_exported import UserNotifications
@_exported import UIKit

// Notification content extensions: custom views for expanded notifications. Android has nothing like them, so this
// module exists so that code shared with such an extension compiles: nothing ever creates the view controller or
// calls it, and `UNUserNotificationCenter.supportsContentExtensions` is false.

public enum UNNotificationContentExtensionMediaPlayPauseButtonType: UInt, Sendable {
    case none = 0, `default`, overlay
}

public enum UNNotificationContentExtensionResponseOption: UInt, Sendable {
    case doNotDismiss = 0, dismiss, dismissAndForwardAction
}

/// A view controller that draws a notification's expanded content. Never shown on Android.
public protocol UNNotificationContentExtension: NSObjectProtocol {
    @preconcurrency @MainActor func didReceive(_ notification: UNNotification)
    @preconcurrency @MainActor func didReceive(_ response: UNNotificationResponse,
                               completionHandler completion: @escaping (UNNotificationContentExtensionResponseOption) -> Void)
    @preconcurrency @MainActor var mediaPlayPauseButtonType: UNNotificationContentExtensionMediaPlayPauseButtonType { get }
    @preconcurrency @MainActor var mediaPlayPauseButtonFrame: CGRect { get }
    @preconcurrency @MainActor var mediaPlayPauseButtonTintColor: UIColor { get }
    @preconcurrency @MainActor func mediaPlay()
    @preconcurrency @MainActor func mediaPause()
}

extension UNNotificationContentExtension {
    @preconcurrency @MainActor public func didReceive(_ response: UNNotificationResponse,
                                      completionHandler completion: @escaping (UNNotificationContentExtensionResponseOption) -> Void) {
        completion(.dismissAndForwardAction)
    }
    @preconcurrency @MainActor public var mediaPlayPauseButtonType: UNNotificationContentExtensionMediaPlayPauseButtonType { .none }
    @preconcurrency @MainActor public var mediaPlayPauseButtonFrame: CGRect { .zero }
    @preconcurrency @MainActor public var mediaPlayPauseButtonTintColor: UIColor { .white }
    @preconcurrency @MainActor public func mediaPlay() {}
    @preconcurrency @MainActor public func mediaPause() {}
}

/// The actions a content extension shows, per context (kept, never shown). Each entry holds its context weakly, so
/// a new context at a freed one's address doesn't inherit its actions.
private struct _ContextActions {
    weak var context: NSExtensionContext?
    var actions: [UNNotificationAction]
}
nonisolated(unsafe) private var _notificationActions: [ObjectIdentifier: _ContextActions] = [:]
private let _notificationActionsLock = NSLock()

extension NSExtensionContext {
    /// Kept: no extension shows them.
    public var notificationActions: [UNNotificationAction] {
        get {
            _notificationActionsLock.withLock {
                guard let entry = _notificationActions[ObjectIdentifier(self)], entry.context === self else { return [] }
                return entry.actions
            }
        }
        set {
            _notificationActionsLock.withLock {
                _notificationActions = _notificationActions.filter { $0.value.context != nil }
                _notificationActions[ObjectIdentifier(self)] = _ContextActions(context: self, actions: newValue)
            }
        }
    }

    /// Opens the URL as the app's `UIApplication.open(_:options:completionHandler:)` does (the extension's code runs
    /// in the app on Android). The completion runs on the main queue with whether an app took the URL; false before
    /// `UIApplicationMain`.
    public func open(_ URL: URL, completionHandler: ((Bool) -> Void)? = nil) {
        let done = _OpenCompletion(completionHandler)
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard let app = UIApplication._running else {
                    done.handler?(false)
                    return
                }
                app.open(URL, options: [:]) { opened in done.handler?(opened) }
            }
        }
    }

    /// Does nothing on Linux; Android has no content extension to act for.
    @available(Android, unavailable, message: "Not available on Android: notifications have no content extensions")
    public func performNotificationDefaultAction() {}
    @available(Android, unavailable, message: "Not available on Android: notifications have no content extensions")
    public func dismissNotificationContentExtension() {}
    @available(Android, unavailable, message: "Not available on Android: notifications have no content extensions")
    public func mediaPlayingStarted() {}
    @available(Android, unavailable, message: "Not available on Android: notifications have no content extensions")
    public func mediaPlayingPaused() {}
}

/// Carries `open`'s completion to the main queue.
private struct _OpenCompletion: @unchecked Sendable {
    let handler: ((Bool) -> Void)?
    init(_ handler: ((Bool) -> Void)?) { self.handler = handler }
}
