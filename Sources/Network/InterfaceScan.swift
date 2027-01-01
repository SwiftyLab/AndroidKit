#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import UIKitPlatform

/// The network as the interfaces that are up say, for when the system's connectivity service isn't there: no
/// cost or Data Saver information, and no changes.
enum InterfaceScan {
    /// The interfaces that are up and running and have an address. Satisfied when one isn't loopback.
    // IFF_UP and IFF_RUNNING, which Android's headers declare as an enum and glibc's as macros.
    private static let up: UInt32 = 0x1
    private static let running: UInt32 = 0x40

    static func snapshot() -> NetworkPathSnapshot {
        ranked(interfaces())
    }

    /// The interfaces that are up and running, with an IPv4 or IPv6 address, in the system's order.
    private static func interfaces() -> [(name: String, ipv4: Bool, ipv6: Bool)] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return [] }
        defer { freeifaddrs(list) }
        var found: [(name: String, ipv4: Bool, ipv6: Bool)] = []
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = cursor {
            defer { cursor = entry.pointee.ifa_next }
            let flags = UInt32(entry.pointee.ifa_flags)
            guard flags & Self.up != 0, flags & Self.running != 0,
                  let address = entry.pointee.ifa_addr, let rawName = entry.pointee.ifa_name else { continue }
            let family = Int32(address.pointee.sa_family)
            guard family == AF_INET || family == AF_INET6 else { continue }
            let name = String(cString: rawName)
            if let index = found.firstIndex(where: { $0.name == name }) {
                if family == AF_INET { found[index].ipv4 = true } else { found[index].ipv6 = true }
            } else {
                found.append((name, family == AF_INET, family == AF_INET6))
            }
        }
        return found
    }

    /// The name of the first interface of a kind that's up, when there is one.
    static func name(of transport: NetworkTransport) -> String? {
        interfaces().first { Self.transport(forInterfaceNamed: $0.name) == transport }?.name
    }

    private static func ranked(_ found: [(name: String, ipv4: Bool, ipv6: Bool)]) -> NetworkPathSnapshot {
        let external = found.filter { transport(forInterfaceNamed: $0.name) != .loopback }
        guard !external.isEmpty else { return .none }
        // Wi-Fi first, then wired, then cellular, as Android prefers them for the default network.
        let ranked = external.sorted { rank(transport(forInterfaceNamed: $0.name)) < rank(transport(forInterfaceNamed: $1.name)) }
        var transports: [NetworkTransport] = []
        for interface in ranked {
            let kind = transport(forInterfaceNamed: interface.name)
            if !transports.contains(kind) { transports.append(kind) }
        }
        return NetworkPathSnapshot(
            isSatisfied: true, transports: transports, interfaceName: ranked[0].name,
            isExpensive: transports.first == .cellular, isConstrained: false,
            hasIPv4: external.contains { $0.ipv4 }, hasIPv6: external.contains { $0.ipv6 }, hasDNS: true)
    }

    /// The kind of link an interface is, from the names Linux and Android give them.
    static func transport(forInterfaceNamed name: String) -> NetworkTransport {
        let prefixes: [(String, NetworkTransport)] = [
            ("lo", .loopback),
            ("wlan", .wifi), ("wl", .wifi), ("swlan", .wifi), ("ap", .wifi),
            ("eth", .wiredEthernet), ("en", .wiredEthernet),
            ("rmnet", .cellular), ("v4-rmnet", .cellular), ("ccmni", .cellular), ("pdp", .cellular),
            ("wwan", .cellular), ("clat", .cellular), ("seth", .cellular),
        ]
        return prefixes.first { name.hasPrefix($0.0) }?.1 ?? .other
    }

    private static func rank(_ transport: NetworkTransport) -> Int {
        switch transport {
        case .wifi: 0
        case .wiredEthernet: 1
        case .cellular: 2
        case .other: 3
        case .loopback: 4
        }
    }
}
