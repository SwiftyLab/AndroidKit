import Foundation

/// What answers ATTrackingManager on Android, which has no App Tracking Transparency prompt. The default,
/// `DefaultTrackingAuthorizationProvider`, reports `.restricted` (the system doesn't let the app ask). A
/// provider backed by Google Play services' advertising ID info could map "opt out of ads personalization" to
/// `.denied` and its absence to `.authorized`; one backed by a consent dialog could ask the user.
public protocol TrackingAuthorizationProvider: AnyObject, Sendable {
    var trackingAuthorizationStatus: ATTrackingManager.AuthorizationStatus { get }
    /// Asks, if the provider can, and returns the status after.
    func requestTrackingAuthorization() async -> ATTrackingManager.AuthorizationStatus
    /// Asks with a fuller explanation when `preferExpandedInterface` is true, offering `additionalInformationAction`
    /// as a way for the user to learn more. By default the same as `requestTrackingAuthorization()`.
    func requestTrackingAuthorization(preferExpandedInterface: Bool,
                                      additionalInformationAction: (() -> Void)?) async -> ATTrackingManager.AuthorizationStatus
}

extension TrackingAuthorizationProvider {
    public func requestTrackingAuthorization(preferExpandedInterface: Bool,
                                             additionalInformationAction: (() -> Void)?) async -> ATTrackingManager.AuthorizationStatus {
        await requestTrackingAuthorization()
    }
}

/// The default: tracking authorization is `.restricted`, and asking changes nothing.
public final class DefaultTrackingAuthorizationProvider: TrackingAuthorizationProvider {
    public let status: ATTrackingManager.AuthorizationStatus

    public init(status: ATTrackingManager.AuthorizationStatus = .restricted) { self.status = status }

    public var trackingAuthorizationStatus: ATTrackingManager.AuthorizationStatus { status }
    public func requestTrackingAuthorization() async -> ATTrackingManager.AuthorizationStatus { status }
}

/// Whether the user lets the app track them across other companies' apps and sites, from the
/// `TrackingAuthorizationProvider` installed.
open class ATTrackingManager: NSObject, @unchecked Sendable {
    public enum AuthorizationStatus: UInt, Sendable, Equatable {
        case notDetermined = 0
        case restricted = 1
        case denied = 2
        case authorized = 3
    }

    /// The tracking authorization service. AndroidKit only.
    public static var provider: any TrackingAuthorizationProvider {
        get { lock.withLock { storage } }
        set { lock.withLock { storage = newValue } }
    }
    nonisolated(unsafe) private static var storage: any TrackingAuthorizationProvider = DefaultTrackingAuthorizationProvider()
    private static let lock = NSLock()

    public class var trackingAuthorizationStatus: AuthorizationStatus { provider.trackingAuthorizationStatus }

    /// Calls `completion` with the status, on another thread.
    public class func requestTrackingAuthorization(completionHandler completion: @escaping @Sendable (AuthorizationStatus) -> Void) {
        let provider = self.provider
        Task { completion(await provider.requestTrackingAuthorization()) }
    }

    @discardableResult
    public class func requestTrackingAuthorization() async -> AuthorizationStatus {
        await provider.requestTrackingAuthorization()
    }

    /// Asks through the provider's expanded form (see `TrackingAuthorizationProvider`), then calls `completion` with
    /// the status, on another thread. The default provider never calls `additionalInformationAction`.
    public class func requestTrackingAuthorization(preferExpandedInterface: Bool, additionalInformationAction: (() -> Void)?,
                                                   completionHandler completion: @escaping @Sendable (AuthorizationStatus) -> Void) {
        let provider = self.provider
        let action = _UncheckedAction(additionalInformationAction)
        Task {
            completion(await provider.requestTrackingAuthorization(preferExpandedInterface: preferExpandedInterface,
                                                                   additionalInformationAction: action.body))
        }
    }

    @discardableResult
    public class func requestTrackingAuthorization(preferExpandedInterface: Bool,
                                                   additionalInformationAction: (() -> Void)?) async -> AuthorizationStatus {
        await provider.requestTrackingAuthorization(preferExpandedInterface: preferExpandedInterface,
                                                    additionalInformationAction: additionalInformationAction)
    }
}

/// Carries the app's "learn more" action to the provider's task; the provider decides where to call it.
private struct _UncheckedAction: @unchecked Sendable {
    let body: (() -> Void)?
    init(_ body: (() -> Void)?) { self.body = body }
}
