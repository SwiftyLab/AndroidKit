// The device's advertising ID, for AdSupport's `ASIdentifierManager` and AppTrackingTransparency's
// `ATTrackingManager`. Android's comes from Google Play services, which AndroidJNIServices asks through
// AndroidKit's AdvertisingIdBridge (Android/java) without Play services' client library.

import Dispatch
import Foundation

/// What Google Play services says about the advertising ID.
public struct AdvertisingIdInfo: Equatable, Sendable {
    /// The ID, a UUID string; all zeros when the user deleted it (Android 12 and later) or the app may not read it
    /// (Android 13 and later without the `com.google.android.gms.permission.AD_ID` permission).
    public var id: String
    /// The user opted out of ads personalization.
    public var isLimitAdTrackingEnabled: Bool

    public init(id: String, isLimitAdTrackingEnabled: Bool) {
        self.id = id
        self.isLimitAdTrackingEnabled = isLimitAdTrackingEnabled
    }

    /// AdvertisingIdBridge's answer: the ID, a newline, and 1 when the user opted out of ads personalization (else 0).
    public init?(bridgeAnswer answer: String) {
        let parts = answer.split(separator: "\n", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, parts[1] == "0" || parts[1] == "1" else { return nil }
        self.init(id: String(parts[0]), isLimitAdTrackingEnabled: parts[1] == "1")
    }

    /// Whether the app may use the ID to track: it's a real one and the user didn't opt out.
    public var allowsTracking: Bool {
        !isLimitAdTrackingEnabled && UUID(uuidString: id).map { $0 != UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)) } == true
    }
}

/// Google Play services' advertising ID service. Blocking, for up to a few seconds while Play services starts:
/// never on the main thread.
public protocol AdvertisingIdService: AnyObject, Sendable {
    /// The ID and the user's choice; nil when Play services isn't on the device or doesn't answer.
    func advertisingInfo() -> AdvertisingIdInfo?
}

/// What's known about the advertising ID.
public enum AdvertisingIdLookup: Equatable, Sendable {
    /// Not asked yet: the first answer is on its way.
    case unknown
    /// There's no advertising ID service (no Google Play services, or off Android).
    case unavailable
    case available(AdvertisingIdInfo)
}

/// The advertising ID's latest answer, shared by AdSupport and AppTrackingTransparency. Off the main thread it asks
/// Play services when its answer is older than `maximumAge`; on the main thread, where asking would block, it gives
/// the latest answer and asks in the background. Any thread.
public final class AdvertisingIdCache: @unchecked Sendable {
    /// The process's cache, over `DeviceFeatureServices.advertisingId`.
    public static let shared = AdvertisingIdCache { DeviceFeatureServices.advertisingId }

    /// How old an answer can be before it's asked again: the user can reset or delete the ID at any time.
    public let maximumAge: TimeInterval
    private let service: @Sendable () -> (any AdvertisingIdService)?
    private let isMainThread: @Sendable () -> Bool
    private let now: @Sendable () -> Date
    private let lock = NSLock()
    private var latest: AdvertisingIdLookup = .unknown
    private var answered: Date?
    private var asking = false

    /// A cache over `service`. `isMainThread` and `now` are seams for tests.
    public init(maximumAge: TimeInterval = 60, isMainThread: @escaping @Sendable () -> Bool = { MediaPlatform.isMainQueue },
                now: @escaping @Sendable () -> Date = Date.init,
                service: @escaping @Sendable () -> (any AdvertisingIdService)?) {
        self.maximumAge = maximumAge
        self.service = service
        self.isMainThread = isMainThread
        self.now = now
    }

    /// The answer to use now. Without a service it's `.unavailable` at once; on the main thread it may be
    /// `.unknown` until the first answer comes.
    public func current() -> AdvertisingIdLookup {
        guard let service = service() else { return .unavailable }
        let (value, fresh) = lock.withLock { (latest, answered.map { now().timeIntervalSince($0) < maximumAge } ?? false) }
        if fresh { return value }
        guard !isMainThread() else {
            refreshInBackground(service)
            return value
        }
        return ask(service)
    }

    /// Asks Play services now, off the calling task's thread, and returns its answer.
    public func refresh() async -> AdvertisingIdLookup {
        guard let service = service() else { return .unavailable }
        return await withCheckedContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async { done.resume(returning: self.ask(service)) }
        }
    }

    private func refreshInBackground(_ service: any AdvertisingIdService) {
        let start = lock.withLock { () -> Bool in
            if asking { return false }
            asking = true
            return true
        }
        guard start else { return }
        DispatchQueue.global(qos: .utility).async {
            _ = self.ask(service)
            self.lock.withLock { self.asking = false }
        }
    }

    private func ask(_ service: any AdvertisingIdService) -> AdvertisingIdLookup {
        let value: AdvertisingIdLookup = service.advertisingInfo().map { .available($0) } ?? .unavailable
        lock.withLock {
            latest = value
            answered = now()
        }
        return value
    }
}
