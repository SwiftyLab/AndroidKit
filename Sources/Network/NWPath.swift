import Foundation
import UIKitPlatform

/// A network interface the path can use.
public struct NWInterface: Hashable, Sendable, CustomDebugStringConvertible {
    /// The kind of link an interface is.
    public enum InterfaceType: Hashable, Sendable {
        case other, wifi, cellular, wiredEthernet, loopback
    }

    public let type: InterfaceType
    /// The system's name for it, e.g. `wlan0` (Android) or `eth0`.
    public let name: String
    /// The system's index for it, or 0 when unknown.
    public let index: Int

    public init(type: InterfaceType, name: String, index: Int = 0) {
        self.type = type
        self.name = name
        self.index = index
    }

    public var debugDescription: String { name }

    /// The radio technology a Wi-Fi or cellular interface used, in a data transfer report.
    public enum RadioType: Sendable {
        /// The 802.11 generation.
        public enum WiFi: Hashable, Sendable {
            case b, a, g, n, ac, ax
        }

        /// The cellular radio access technology.
        public enum Cellular: Sendable {
            /// The 5G New Radio band.
            public enum NewRadio5GVariant: Hashable, Sendable {
                case sub6GHz, mmWave
            }

            case lte
            case dualConnectivity5G(NWInterface.RadioType.Cellular.NewRadio5GVariant)
            case standalone5G(NWInterface.RadioType.Cellular.NewRadio5GVariant)
            case wcdma, gsm, cdma, evdo
        }

        case wifi(NWInterface.RadioType.WiFi)
        case cell(NWInterface.RadioType.Cellular)
    }
}

/// What the device's network can do for the app: whether it reaches the internet, over what, and at what cost.
public struct NWPath: Equatable, Sendable, CustomDebugStringConvertible {
    public enum Status: Hashable, Sendable {
        /// A route to the internet exists.
        case satisfied
        /// No usable network.
        case unsatisfied
        /// A network may come up on demand (a VPN on demand); never reported on Android.
        case requiresConnection
    }

    public enum UnsatisfiedReason: Hashable, Sendable {
        case notAvailable, cellularDenied, wifiDenied, localNetworkDenied
        case vpnInactive
    }

    /// How well the link is doing. Android doesn't say, so it's always `.unknown`.
    public enum LinkQuality: Hashable, Sendable {
        case unknown, minimal, moderate, good
    }

    public let status: Status
    /// Why the path is unsatisfied: always `.notAvailable` when it is (Android doesn't tell the app it was
    /// denied a network).
    public let unsatisfiedReason: UnsatisfiedReason
    /// The interfaces the path uses, the one carrying traffic first.
    public let availableInterfaces: [NWInterface]
    /// Metered: cellular, a hotspot, or a network the user marked metered.
    public let isExpensive: Bool
    /// Data Saver is on for the app, Android's counterpart of Low Data Mode.
    public let isConstrained: Bool
    public let supportsIPv4: Bool
    public let supportsIPv6: Bool
    public let supportsDNS: Bool
    /// The connection's local address, on a connection's path; nil on a monitor's.
    public let localEndpoint: NWEndpoint?
    /// The connection's remote address, on a connection's path; nil on a monitor's.
    public let remoteEndpoint: NWEndpoint?
    /// Satellite-class links don't exist on Android: always false.
    public var isUltraConstrained: Bool { false }
    /// The routers the path goes through. Android doesn't let apps read the routing table, so it's empty.
    public var gateways: [NWEndpoint] { [] }
    /// Always `.unknown` (see `LinkQuality`).
    public var linkQuality: NWPath.LinkQuality { .unknown }

    public init(status: Status, availableInterfaces: [NWInterface] = [], isExpensive: Bool = false,
                isConstrained: Bool = false, supportsIPv4: Bool = false, supportsIPv6: Bool = false,
                supportsDNS: Bool = false, unsatisfiedReason: UnsatisfiedReason? = nil,
                localEndpoint: NWEndpoint? = nil, remoteEndpoint: NWEndpoint? = nil) {
        self.localEndpoint = localEndpoint
        self.remoteEndpoint = remoteEndpoint
        self.status = status
        self.availableInterfaces = availableInterfaces
        self.isExpensive = isExpensive
        self.isConstrained = isConstrained
        self.supportsIPv4 = supportsIPv4
        self.supportsIPv6 = supportsIPv6
        self.supportsDNS = supportsDNS
        self.unsatisfiedReason = unsatisfiedReason ?? .notAvailable
    }

    /// Whether the path goes over an interface of this type.
    public func usesInterfaceType(_ type: NWInterface.InterfaceType) -> Bool {
        availableInterfaces.contains { $0.type == type }
    }

    public var debugDescription: String {
        let interfaces = availableInterfaces.map(\.name).joined(separator: ", ")
        var text = "\(status)"
        if !interfaces.isEmpty { text += " (\(interfaces))" }
        if isExpensive { text += ", expensive" }
        if isConstrained { text += ", constrained" }
        return text
    }
}

extension NWPath {
    /// The path for a snapshot from the platform, filtered by a monitor's interface rules.
    /// The snapshot's interface name is its network's: on a VPN (a physical transport and `.other`) that's the
    /// tunnel's, so it goes to the interface of its kind, and the others are named after the device's interfaces
    /// of theirs.
    init(_ snapshot: NetworkPathSnapshot, required: NWInterface.InterfaceType?, prohibited: [NWInterface.InterfaceType],
         interfaceNamed: (NetworkTransport) -> String? = InterfaceScan.name(of:)) {
        let name = snapshot.interfaceName ?? ""
        let named = snapshot.interfaceName.map(InterfaceScan.transport(forInterfaceNamed:))
        let owner = snapshot.transports.firstIndex { $0 == named } ?? 0
        var interfaces = snapshot.transports.enumerated().map { offset, transport in
            NWInterface(type: NWInterface.InterfaceType(transport),
                        name: offset == owner ? name : interfaceNamed(transport) ?? "", index: 0)
        }
        interfaces.removeAll { prohibited.contains($0.type) }
        var satisfied = snapshot.isSatisfied && !interfaces.isEmpty
        if let required, !interfaces.contains(where: { $0.type == required }) { satisfied = false }
        // A satisfied snapshot without transports still reaches the internet over something.
        if snapshot.isSatisfied, snapshot.transports.isEmpty, required == nil, !prohibited.contains(.other) {
            interfaces = [NWInterface(type: .other, name: name)]
            satisfied = true
        }
        self.init(status: satisfied ? .satisfied : .unsatisfied,
                  availableInterfaces: satisfied ? interfaces : [],
                  isExpensive: satisfied && snapshot.isExpensive,
                  isConstrained: snapshot.isConstrained,
                  supportsIPv4: satisfied && snapshot.hasIPv4,
                  supportsIPv6: satisfied && snapshot.hasIPv6,
                  supportsDNS: satisfied && snapshot.hasDNS)
    }
}

extension NWInterface.InterfaceType {
    init(_ transport: NetworkTransport) {
        switch transport {
        case .wifi: self = .wifi
        case .cellular: self = .cellular
        case .wiredEthernet: self = .wiredEthernet
        case .loopback: self = .loopback
        case .other: self = .other
        }
    }
}
