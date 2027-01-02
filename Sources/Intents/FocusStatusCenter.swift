import Foundation
import UIKitPlatform

/// Whether the user's Focus silences notifications, once the app is authorized to know. On Android the status is
/// Do Not Disturb's, from `NotificationManager.getCurrentInterruptionFilter()`, which every app may read: asking
/// for authorization grants it at once, and the answer is kept as iOS keeps it.
open class INFocusStatusCenter: NSObject, @unchecked Sendable {
    private static let shared = INFocusStatusCenter()
    /// Where the authorization is kept, in the standard user defaults.
    static let authorizationKey = "AndroidKit.INFocusStatusCenter.authorized"

    open class var `default`: INFocusStatusCenter { shared }

    /// `.notDetermined` until the app asks, then `.authorized`.
    open var authorizationStatus: INFocusStatusAuthorizationStatus {
        UserDefaults.standard.bool(forKey: Self.authorizationKey) ? .authorized : .notDetermined
    }

    /// With authorization, whether notifications are silenced now (nil when the system doesn't say); without it, a
    /// status whose `isFocused` is nil.
    open var focusStatus: INFocusStatus {
        guard authorizationStatus == .authorized else { return INFocusStatus(focused: nil) }
        return INFocusStatus(focused: DeviceFeatureServices.focusStatus?.isFocused())
    }

    open func requestAuthorization(completionHandler: (@Sendable (INFocusStatusAuthorizationStatus) -> Void)? = nil) {
        UserDefaults.standard.set(true, forKey: Self.authorizationKey)
        let status = authorizationStatus
        guard let completionHandler else { return }
        DispatchQueue.global().async { completionHandler(status) }
    }

    @discardableResult
    open func requestAuthorization() async -> INFocusStatusAuthorizationStatus {
        await withCheckedContinuation { continuation in
            requestAuthorization { continuation.resume(returning: $0) }
        }
    }
}
