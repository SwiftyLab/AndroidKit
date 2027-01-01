import Foundation
import UIKitPlatform

/// What answers ASIdentifierManager on Android. The default, `PlayServicesAdvertisingIdentifierProvider`, gives
/// Google Play services' advertising ID when the user allows ads personalization, and otherwise the all-zero
/// identifier iOS gives when tracking isn't authorized; `ZeroAdvertisingIdentifierProvider` always gives zeros.
public protocol AdvertisingIdentifierProvider: AnyObject, Sendable {
    var advertisingIdentifier: UUID { get }
}

/// The default: `00000000-0000-0000-0000-000000000000`.
public final class ZeroAdvertisingIdentifierProvider: AdvertisingIdentifierProvider {
    public init() {}
    public var advertisingIdentifier: UUID { UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)) }
}

/// Google Play services' advertising ID, as `AdvertisingIdCache` has it: all zeros without Play services, when the
/// user opted out of ads personalization or deleted the ID, and on the main thread until Play services first
/// answers (asking blocks, so the main thread gets the latest answer while it's asked again in the background).
public final class PlayServicesAdvertisingIdentifierProvider: AdvertisingIdentifierProvider {
    private let cache: AdvertisingIdCache

    public init(cache: AdvertisingIdCache = .shared) { self.cache = cache }

    public var advertisingIdentifier: UUID {
        guard case .available(let info) = cache.current(), info.allowsTracking, let id = UUID(uuidString: info.id) else {
            return UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
        }
        return id
    }
}

/// The device's advertising identifier, from the `AdvertisingIdentifierProvider` installed.
open class ASIdentifierManager: NSObject, @unchecked Sendable {
    private static let instance = ASIdentifierManager()

    public class func shared() -> ASIdentifierManager { instance }

    /// The advertising identifier service. AndroidKit only.
    public static var provider: any AdvertisingIdentifierProvider {
        get { lock.withLock { storage } }
        set { lock.withLock { storage = newValue } }
    }
    nonisolated(unsafe) private static var storage: any AdvertisingIdentifierProvider = PlayServicesAdvertisingIdentifierProvider()
    private static let lock = NSLock()

    open var advertisingIdentifier: UUID { Self.provider.advertisingIdentifier }

    /// Whether the identifier is a real one (not all zeros).
    @available(*, deprecated, message: "Use ATTrackingManager.trackingAuthorizationStatus")
    open var isAdvertisingTrackingEnabled: Bool {
        advertisingIdentifier != UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
    }
}
