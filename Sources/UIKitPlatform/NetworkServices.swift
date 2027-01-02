// The device's network connection and cellular carrier, which the Network and CoreTelephony modules report.
// Android has them only in Java (`ConnectivityManager`, `TelephonyManager`), so AndroidJNIServices provides
// them through JNI and NDKPlatform adopts `NetworkServicesProviding`. Without them, Network reads the
// interfaces from `getifaddrs` and CoreTelephony reports no carrier.

import Foundation

/// The kind of link a network goes over.
public enum NetworkTransport: Sendable, Hashable {
    case wifi, cellular, wiredEthernet, loopback, other
}

/// The default network as the system sees it now.
public struct NetworkPathSnapshot: Equatable, Sendable {
    /// There's a network that reaches the internet (Android's `NET_CAPABILITY_INTERNET`, not a captive portal).
    public var isSatisfied: Bool
    /// The transports it uses, most specific first. Empty when there's no network.
    public var transports: [NetworkTransport]
    /// The interface's name (e.g. `wlan0`), when the system says.
    public var interfaceName: String?
    /// Metered (no `NET_CAPABILITY_NOT_METERED`).
    public var isExpensive: Bool
    /// Data Saver restricts the app (`RESTRICT_BACKGROUND_STATUS_ENABLED`).
    public var isConstrained: Bool
    public var hasIPv4: Bool
    public var hasIPv6: Bool
    public var hasDNS: Bool

    public init(isSatisfied: Bool, transports: [NetworkTransport] = [], interfaceName: String? = nil,
                isExpensive: Bool = false, isConstrained: Bool = false,
                hasIPv4: Bool = false, hasIPv6: Bool = false, hasDNS: Bool = false) {
        self.isSatisfied = isSatisfied
        self.transports = transports
        self.interfaceName = interfaceName
        self.isExpensive = isExpensive
        self.isConstrained = isConstrained
        self.hasIPv4 = hasIPv4
        self.hasIPv6 = hasIPv6
        self.hasDNS = hasDNS
    }

    /// No network.
    public static let none = NetworkPathSnapshot(isSatisfied: false)

    /// The flags AndroidKit's `ConnectivityBridge.java` reports.
    public struct AndroidFlags: OptionSet, Sendable {
        public let rawValue: Int32
        public init(rawValue: Int32) { self.rawValue = rawValue }
        public static let satisfied = AndroidFlags(rawValue: 1)
        public static let wifi = AndroidFlags(rawValue: 1 << 1)
        public static let cellular = AndroidFlags(rawValue: 1 << 2)
        public static let ethernet = AndroidFlags(rawValue: 1 << 3)
        public static let other = AndroidFlags(rawValue: 1 << 4)
        public static let expensive = AndroidFlags(rawValue: 1 << 5)
        public static let constrained = AndroidFlags(rawValue: 1 << 6)
        public static let ipv4 = AndroidFlags(rawValue: 1 << 7)
        public static let ipv6 = AndroidFlags(rawValue: 1 << 8)
        public static let dns = AndroidFlags(rawValue: 1 << 9)
    }

    /// The snapshot `ConnectivityBridge.java`'s flags describe.
    public init(androidFlags flags: AndroidFlags, interfaceName: String?) {
        var transports: [NetworkTransport] = []
        if flags.contains(.wifi) { transports.append(.wifi) }
        if flags.contains(.cellular) { transports.append(.cellular) }
        if flags.contains(.ethernet) { transports.append(.wiredEthernet) }
        if flags.contains(.other) { transports.append(.other) }
        self.init(isSatisfied: flags.contains(.satisfied), transports: transports, interfaceName: interfaceName,
                  isExpensive: flags.contains(.expensive), isConstrained: flags.contains(.constrained),
                  hasIPv4: flags.contains(.ipv4), hasIPv6: flags.contains(.ipv6), hasDNS: flags.contains(.dns))
    }
}

/// The system's view of the default network, and its changes.
public protocol ConnectivityService: AnyObject {
    /// The default network now, or nil while the system hasn't said yet. Any thread.
    func currentPath() -> NetworkPathSnapshot?
    /// Calls `handler` with every change of the default network, on any thread, until `removeObserver` is
    /// called with the returned token. A service may call it once soon after with the network it knows.
    func addObserver(_ handler: @escaping @Sendable (NetworkPathSnapshot) -> Void) -> Int
    func removeObserver(_ token: Int)
}

/// A SIM's operator, as `TelephonyManager` reports it.
public struct CellularProviderDetails: Equatable, Sendable {
    public var carrierName: String?
    /// Mobile country code, e.g. "310".
    public var mobileCountryCode: String?
    /// Mobile network code, e.g. "260".
    public var mobileNetworkCode: String?
    /// ISO 3166-1 country code, lowercase.
    public var isoCountryCode: String?

    public init(carrierName: String? = nil, mobileCountryCode: String? = nil, mobileNetworkCode: String? = nil,
                isoCountryCode: String? = nil) {
        self.carrierName = carrierName
        self.mobileCountryCode = mobileCountryCode
        self.mobileNetworkCode = mobileNetworkCode
        self.isoCountryCode = isoCountryCode
    }

    /// From `TelephonyManager`'s values: `simOperator` is the MCC and MNC run together ("310260"). Empty
    /// strings are nil.
    public init(simOperatorName: String?, simOperator: String?, simCountryIso: String?) {
        func value(_ text: String?) -> String? {
            guard let text = text?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return nil }
            return text
        }
        let code = value(simOperator).flatMap { $0.count >= 5 && $0.allSatisfy(\.isNumber) ? $0 : nil }
        self.init(carrierName: value(simOperatorName),
                  mobileCountryCode: code.map { String($0.prefix(3)) },
                  mobileNetworkCode: code.map { String($0.dropFirst(3)) },
                  isoCountryCode: value(simCountryIso)?.lowercased())
    }
}

/// The cellular radio and SIM.
public protocol TelephonyService: AnyObject {
    /// The SIM's operator, or nil without a ready SIM. Any thread; may be the last value read on the main thread.
    func cellularProvider() -> CellularProviderDetails?
    /// `TelephonyManager.getDataNetworkType()` (`NETWORK_TYPE_*`), or nil when unknown or not permitted
    /// (it needs `READ_PHONE_STATE`).
    func dataNetworkType() -> Int32?
    /// Whether the device has an eSIM that takes profiles (`EuiccManager.isEnabled()`).
    func supportsEmbeddedSubscriptions() -> Bool
}

extension TelephonyService {
    /// No eSIM, for services that can't tell.
    public func supportsEmbeddedSubscriptions() -> Bool { false }
}

/// Why opening or using a TLS stream failed.
public struct TLSStreamError: Error, Sendable {
    public enum Kind: Sendable {
        /// The name didn't resolve.
        case unknownHost
        /// The peer refused the connection.
        case refused
        /// Connecting took longer than allowed.
        case timedOut
        /// No route to the peer.
        case unreachable
        /// The server's certificate isn't trusted, or isn't for the host.
        case certificate
        /// The TLS handshake failed for another reason.
        case handshake
        /// The connection broke.
        case io
    }

    public var kind: Kind
    /// The platform's description, for logs.
    public var message: String

    public init(_ kind: Kind, _ message: String) {
        self.kind = kind
        self.message = message
    }
}

/// A TLS connection that's open, read and written with blocking calls from any thread (one reader and one
/// writer at a time).
public protocol TLSStream: AnyObject, Sendable {
    /// Up to `maximum` bytes, waiting for at least one; nil at the end of the stream.
    func read(maximum: Int) throws(TLSStreamError) -> [UInt8]?
    func write(_ bytes: [UInt8]) throws(TLSStreamError)
    /// Closes it; a read waiting in another thread returns.
    func close()
    var localAddress: (host: String, port: UInt16)? { get }
    var remoteAddress: (host: String, port: UInt16)? { get }
}

/// The platform's TLS client: on Android `SSLSocket`, which checks certificates against the system's trusted roots.
public protocol TLSService: AnyObject, Sendable {
    /// Connects to `host`, completes the handshake and checks the certificate is for `host`. Blocks.
    /// `timeout` is in seconds; 0 means the system's.
    func open(host: String, port: UInt16, timeout: Int) throws(TLSStreamError) -> any TLSStream
}

/// A kind of network slice: Android 13's prioritized cellular networks (`NET_CAPABILITY_PRIORITIZE_LATENCY` and
/// `NET_CAPABILITY_PRIORITIZE_BANDWIDTH`).
public enum NetworkSliceKind: Sendable, Hashable {
    case lowLatency
    case highBandwidth
}

/// Why a network slice couldn't be used.
public enum NetworkSliceFailure: Error, Sendable, Equatable {
    /// The system has no network slicing (Android 12 and earlier).
    case unsupported
    /// The carrier didn't give the app a network with the slice in time.
    case unavailable
    /// The app may not ask for the network (no `CHANGE_NETWORK_STATE`, or not entitled to the capability).
    case notPermitted
    /// The user or the carrier declined to provide the slice (Android 14's premium capability purchase).
    case declined
}

/// The carrier's network slices, for CoreTelephony's `CTSlicingManager`: on Android `ConnectivityManager`'s
/// requests for prioritized networks, and on Android 14 and later `TelephonyManager`'s premium capabilities.
public protocol NetworkSlicingService: AnyObject, Sendable {
    /// The kinds the carrier offers now, as far as the system says; nil without network slicing. Any thread.
    func availableSlices() -> Set<NetworkSliceKind>?
    /// Asks for a network with the slice and routes the app's traffic over it, replacing any slice it routes over
    /// now; calls `completion` once, on any thread, with the network's interface name.
    func activate(_ kind: NetworkSliceKind, completion: @escaping @Sendable (Result<String, NetworkSliceFailure>) -> Void)
    /// Lets go of the slice's network, and routes the app's traffic over the default network again.
    func deactivate()
}

/// A platform with the network services. `NDKPlatform` adopts it; so does `JNIServices`.
public protocol NetworkServicesProviding: AnyObject {
    var connectivity: (any ConnectivityService)? { get }
    var telephony: (any TelephonyService)? { get }
    /// TLS for Network's connections; nil (the default) when the platform has none.
    var tls: (any TLSService)? { get }
    /// DNS-SD browsing, resolving and advertising for Network's `NWBrowser` and `NWListener.service`; nil (the
    /// default) when the platform has none.
    var serviceDiscovery: (any ServiceDiscoveryService)? { get }
    /// The phone's call state for CoreTelephony's `CTCallCenter`; nil (the default) when the platform has none.
    var callState: (any CallStateService)? { get }
    /// Network slices for CoreTelephony's `CTSlicingManager`; nil (the default) when the platform has none.
    var slicing: (any NetworkSlicingService)? { get }
}

extension NetworkServicesProviding {
    public var tls: (any TLSService)? { nil }
    public var serviceDiscovery: (any ServiceDiscoveryService)? { nil }
    public var callState: (any CallStateService)? { nil }
    public var slicing: (any NetworkSlicingService)? { nil }
}

/// Where Network and CoreTelephony find their services: the overrides (tests), else `Platforms.current` when it
/// adopts `NetworkServicesProviding`.
public enum NetworkServices {
    public static var connectivityOverride: (any ConnectivityService)? {
        get { lock.withLock { connectivityStorage } }
        set { lock.withLock { connectivityStorage = newValue } }
    }

    public static var telephonyOverride: (any TelephonyService)? {
        get { lock.withLock { telephonyStorage } }
        set { lock.withLock { telephonyStorage = newValue } }
    }

    public static var tlsOverride: (any TLSService)? {
        get { lock.withLock { tlsStorage } }
        set { lock.withLock { tlsStorage = newValue } }
    }

    public static var serviceDiscoveryOverride: (any ServiceDiscoveryService)? {
        get { lock.withLock { discoveryStorage } }
        set { lock.withLock { discoveryStorage = newValue } }
    }

    public static var callStateOverride: (any CallStateService)? {
        get { lock.withLock { callStateStorage } }
        set { lock.withLock { callStateStorage = newValue } }
    }

    public static var slicingOverride: (any NetworkSlicingService)? {
        get { lock.withLock { slicingStorage } }
        set { lock.withLock { slicingStorage = newValue } }
    }

    public static var slicing: (any NetworkSlicingService)? {
        slicingOverride ?? (Platforms.current as? any NetworkServicesProviding)?.slicing
    }

    public static var tls: (any TLSService)? {
        tlsOverride ?? (Platforms.current as? any NetworkServicesProviding)?.tls
    }

    public static var serviceDiscovery: (any ServiceDiscoveryService)? {
        serviceDiscoveryOverride ?? (Platforms.current as? any NetworkServicesProviding)?.serviceDiscovery
    }

    public static var callState: (any CallStateService)? {
        callStateOverride ?? (Platforms.current as? any NetworkServicesProviding)?.callState
    }

    public static var connectivity: (any ConnectivityService)? {
        connectivityOverride ?? (Platforms.current as? any NetworkServicesProviding)?.connectivity
    }

    public static var telephony: (any TelephonyService)? {
        telephonyOverride ?? (Platforms.current as? any NetworkServicesProviding)?.telephony
    }

    nonisolated(unsafe) private static var connectivityStorage: (any ConnectivityService)?
    nonisolated(unsafe) private static var telephonyStorage: (any TelephonyService)?
    nonisolated(unsafe) private static var tlsStorage: (any TLSService)?
    nonisolated(unsafe) private static var discoveryStorage: (any ServiceDiscoveryService)?
    nonisolated(unsafe) private static var callStateStorage: (any CallStateService)?
    nonisolated(unsafe) private static var slicingStorage: (any NetworkSlicingService)?
    private static let lock = NSLock()
}
