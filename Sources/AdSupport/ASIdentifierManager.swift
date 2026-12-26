import Foundation

/// What answers ASIdentifierManager on Android. The default, `ZeroAdvertisingIdentifierProvider`, gives the
/// all-zero identifier iOS gives when tracking isn't authorized. A provider backed by Google Play services'
/// `AdvertisingIdClient` can give the device's advertising ID (call it off the main thread, as that client
/// blocks).
public protocol AdvertisingIdentifierProvider: AnyObject, Sendable {
    var advertisingIdentifier: UUID { get }
}

/// The default: `00000000-0000-0000-0000-000000000000`.
public final class ZeroAdvertisingIdentifierProvider: AdvertisingIdentifierProvider {
    public init() {}
    public var advertisingIdentifier: UUID { UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)) }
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
    nonisolated(unsafe) private static var storage: any AdvertisingIdentifierProvider = ZeroAdvertisingIdentifierProvider()
    private static let lock = NSLock()

    open var advertisingIdentifier: UUID { Self.provider.advertisingIdentifier }

    /// Whether the identifier is a real one (not all zeros).
    @available(*, deprecated, message: "Use ATTrackingManager.trackingAuthorizationStatus")
    open var isAdvertisingTrackingEnabled: Bool {
        advertisingIdentifier != UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
    }
}
