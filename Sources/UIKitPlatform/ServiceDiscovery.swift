// DNS-SD (Bonjour) on the local network, which Network's `NWBrowser`, `NWListener.service` and `.service` endpoints
// use, and the phone's call state, which CoreTelephony's `CTCallCenter` reports. Android has them only in Java
// (`NsdManager`, `TelephonyManager`), so AndroidJNIServices provides them through JNI and NDKPlatform returns them
// from `NetworkServicesProviding`. Without them, browsing and advertising fail and there are no calls.

import Foundation

/// A service instance seen on the network: its name, type (`_http._tcp`) and domain (`local.`).
public struct DiscoveredService: Hashable, Sendable {
    public var name: String
    public var type: String
    public var domain: String

    public init(name: String, type: String, domain: String = "local.") {
        self.name = name
        self.type = type
        self.domain = domain
    }
}

/// What resolving a service found: an address and port to connect to, and its TXT record's keys and values (a nil
/// value is a key alone).
public struct ResolvedService: Equatable, Sendable {
    /// A numeric IPv4 or IPv6 address.
    public var host: String
    public var port: UInt16
    public var attributes: [String: Data?]

    public init(host: String, port: UInt16, attributes: [String: Data?] = [:]) {
        self.host = host
        self.port = port
        self.attributes = attributes
    }
}

/// An event of a running browse.
public enum ServiceBrowseEvent: Equatable, Sendable {
    /// The browse is running.
    case started
    case found(DiscoveredService)
    case lost(DiscoveredService)
    /// The browse stopped with a DNS-SD error (`kDNSServiceErr_…`).
    case failed(Int32)
}

/// An event of an advertised service.
public enum ServiceRegistrationEvent: Equatable, Sendable {
    /// Advertised, under `name` (the system may have changed it to make it unique).
    case registered(DiscoveredService)
    /// Advertising failed with a DNS-SD error (`kDNSServiceErr_…`).
    case failed(Int32)
    /// No longer advertised.
    case unregistered(DiscoveredService)
}

/// DNS-SD on the local network: on Android `NsdManager`. Every call may come from any thread, and the handlers are
/// called on any thread.
public protocol ServiceDiscoveryService: AnyObject, Sendable {
    /// Starts browsing for `type` (`_http._tcp`) and reports to `handler` until `stopBrowsing` is called with the
    /// returned token.
    func browse(type: String, domain: String?, handler: @escaping @Sendable (ServiceBrowseEvent) -> Void) -> Int
    func stopBrowsing(_ token: Int)
    /// Looks up a service's address, port and TXT record, and calls `completion` once with them or a DNS-SD error.
    func resolve(_ service: DiscoveredService, completion: @escaping @Sendable (Result<ResolvedService, ServiceDiscoveryError>) -> Void)
    /// Advertises a service on `port` until `unregister` is called with the returned token. A nil name lets the
    /// system pick one (the device's name).
    func register(name: String?, type: String, domain: String?, port: UInt16, attributes: [(String, Data?)],
                  handler: @escaping @Sendable (ServiceRegistrationEvent) -> Void) -> Int
    func unregister(_ token: Int)
}

/// A DNS-SD failure, as a `kDNSServiceErr_…` code.
public struct ServiceDiscoveryError: Error, Equatable, Sendable {
    public var code: Int32
    public init(code: Int32) { self.code = code }

    /// `kDNSServiceErr_Unknown`.
    public static let unknown = ServiceDiscoveryError(code: -65537)
    /// `kDNSServiceErr_NoSuchName`.
    public static let noSuchName = ServiceDiscoveryError(code: -65538)
    /// `kDNSServiceErr_BadParam`.
    public static let badParam = ServiceDiscoveryError(code: -65540)
    /// `kDNSServiceErr_Unsupported`.
    public static let unsupported = ServiceDiscoveryError(code: -65544)
    /// `kDNSServiceErr_NotInitialized`.
    public static let notInitialized = ServiceDiscoveryError(code: -65545)
    /// `kDNSServiceErr_AlreadyRegistered`.
    public static let alreadyRegistered = ServiceDiscoveryError(code: -65547)
    /// `kDNSServiceErr_NameConflict`.
    public static let nameConflict = ServiceDiscoveryError(code: -65548)
    /// `kDNSServiceErr_NoAuth`.
    public static let noAuth = ServiceDiscoveryError(code: -65555)
    /// `kDNSServiceErr_Timeout`.
    public static let timeout = ServiceDiscoveryError(code: -65568)
    /// `kDNSServiceErr_PolicyDenied`.
    public static let policyDenied = ServiceDiscoveryError(code: -65570)

    /// The code for an `NsdManager.FAILURE_*` reason.
    public init(androidFailure reason: Int32) {
        switch reason {
        case 3: self = .alreadyRegistered  // FAILURE_ALREADY_ACTIVE
        case 4: self = .notInitialized  // FAILURE_MAX_LIMIT
        case 5: self = .unknown  // FAILURE_OPERATION_NOT_RUNNING
        case 6: self = .badParam  // FAILURE_BAD_PARAMETERS
        default: self = .unknown  // FAILURE_INTERNAL_ERROR
        }
    }
}

/// The phone's call state, as Android's `TelephonyManager.CALL_STATE_*` gives it: all its calls together.
public enum PhoneCallState: Int32, Sendable {
    /// No call.
    case idle = 0
    /// A call is ringing (and none, or one more, is going on).
    case ringing = 1
    /// At least one call is dialing, active or on hold, and none is ringing.
    case offHook = 2
}

/// The phone's call state and its changes: on Android `TelephonyManager`'s call state listener. Any thread.
public protocol CallStateService: AnyObject, Sendable {
    /// The state now; nil when the app may not read it (`READ_PHONE_STATE` not granted on Android 12 and later).
    func currentCallState() -> PhoneCallState?
    /// Calls `handler` with each change, on any thread, until `removeObserver` is called with the token. Nil when
    /// the app may not listen.
    func addObserver(_ handler: @escaping @Sendable (PhoneCallState) -> Void) -> Int?
    func removeObserver(_ token: Int)
}
