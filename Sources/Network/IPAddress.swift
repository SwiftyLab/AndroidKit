#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation

/// An IP address, version 4 or 6, optionally scoped to an interface.
public protocol IPAddress: Sendable {
    /// The address in network byte order: 4 bytes for IPv4, 16 for IPv6.
    var rawValue: Data { get }
    init?(_ rawValue: Data, _ interface: NWInterface?)
    /// Parses the textual form, optionally followed by `%` and an interface name (`fe80::1%wlan0`).
    init?(_ string: String)
    var interface: NWInterface? { get }
    var isLoopback: Bool { get }
    var isLinkLocal: Bool { get }
    var isMulticast: Bool { get }
}

/// Splits `address%interface`; the interface must exist.
private func splitScope(_ string: String) -> (address: String, interface: NWInterface?)? {
    guard let percent = string.firstIndex(of: "%") else { return (string, nil) }
    let name = String(string[string.index(after: percent)...])
    let interface: NWInterface?
    // Only a number an interface index can be (unsigned, 32 bits) is one: "-3" or "99999999999" isn't an
    // interface, so the address doesn't parse.
    if let index = UInt32(name) { interface = NWInterface(index: Int(index)) } else { interface = NWInterface(named: name) }
    guard let interface else { return nil }
    return (String(string[..<percent]), interface)
}

private func presentation(_ family: Int32, _ bytes: [UInt8]) -> String {
    var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
    _ = bytes.withUnsafeBytes { inet_ntop(family, $0.baseAddress!, &buffer, socklen_t(buffer.count)) }
    return buffer.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
}

/// An IPv4 address.
public struct IPv4Address: IPAddress, Hashable, CustomDebugStringConvertible {
    fileprivate let bytes: [UInt8]
    public let interface: NWInterface?

    public static let any = IPv4Address(raw: [0, 0, 0, 0])
    public static let broadcast = IPv4Address(raw: [255, 255, 255, 255])
    public static let loopback = IPv4Address(raw: [127, 0, 0, 1])
    public static let allHostsGroup = IPv4Address(raw: [224, 0, 0, 1])
    public static let allRoutersGroup = IPv4Address(raw: [224, 0, 0, 2])
    public static let allReportsGroup = IPv4Address(raw: [224, 0, 0, 22])
    public static let mdnsGroup = IPv4Address(raw: [224, 0, 0, 251])

    private init(raw: [UInt8], interface: NWInterface? = nil) {
        bytes = raw
        self.interface = interface
    }

    public init?(_ rawValue: Data, _ interface: NWInterface? = nil) {
        guard rawValue.count == 4 else { return nil }
        self.init(raw: Array(rawValue), interface: interface)
    }

    public init?(_ string: String) {
        guard let (text, interface) = splitScope(string) else { return nil }
        var address = in_addr()
        guard inet_pton(AF_INET, text, &address) == 1 else { return nil }
        self.init(raw: withUnsafeBytes(of: address) { Array($0) }, interface: interface)
    }

    public var rawValue: Data { Data(bytes) }
    public var isLoopback: Bool { bytes[0] == 127 }
    public var isLinkLocal: Bool { bytes[0] == 169 && bytes[1] == 254 }
    public var isMulticast: Bool { bytes[0] & 0xF0 == 0xE0 }

    public static func == (lhs: IPv4Address, rhs: IPv4Address) -> Bool {
        lhs.bytes == rhs.bytes && lhs.interface == rhs.interface
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(bytes)
        hasher.combine(interface)
    }

    public var debugDescription: String {
        let text = presentation(AF_INET, bytes)
        guard let interface else { return text }
        return text + "%" + interface.name
    }
}

/// An IPv6 address.
public struct IPv6Address: IPAddress, Hashable, CustomDebugStringConvertible {
    fileprivate let bytes: [UInt8]
    public let interface: NWInterface?

    public static let any = IPv6Address(raw: [UInt8](repeating: 0, count: 16))
    public static let broadcast = IPv6Address(raw: [UInt8](repeating: 0xFF, count: 16))
    public static let loopback = IPv6Address(raw: [UInt8](repeating: 0, count: 15) + [1])
    public static let nodeLocalNodes = IPv6Address(raw: [0xFF, 0x01] + [UInt8](repeating: 0, count: 13) + [1])
    public static let linkLocalNodes = IPv6Address(raw: [0xFF, 0x02] + [UInt8](repeating: 0, count: 13) + [1])
    public static let linkLocalRouters = IPv6Address(raw: [0xFF, 0x02] + [UInt8](repeating: 0, count: 13) + [2])

    /// How far a multicast address reaches.
    public enum Scope: UInt8, Hashable {
        case nodeLocal = 1
        case linkLocal = 2
        case siteLocal = 5
        case organizationLocal = 8
        case global = 14
    }

    private init(raw: [UInt8], interface: NWInterface? = nil) {
        bytes = raw
        self.interface = interface
    }

    public init?(_ rawValue: Data, _ interface: NWInterface? = nil) {
        guard rawValue.count == 16 else { return nil }
        self.init(raw: Array(rawValue), interface: interface)
    }

    public init?(_ string: String) {
        guard let (text, interface) = splitScope(string) else { return nil }
        var address = in6_addr()
        guard inet_pton(AF_INET6, text, &address) == 1 else { return nil }
        self.init(raw: withUnsafeBytes(of: address) { Array($0) }, interface: interface)
    }

    public var rawValue: Data { Data(bytes) }
    public var isAny: Bool { bytes.allSatisfy { $0 == 0 } }
    public var isLoopback: Bool { bytes.prefix(15).allSatisfy { $0 == 0 } && bytes[15] == 1 }
    /// `::a.b.c.d`, the deprecated IPv4-compatible form (not `::` or `::1`).
    public var isIPv4Compatabile: Bool {
        bytes.prefix(12).allSatisfy { $0 == 0 } && !(bytes[12] == 0 && bytes[13] == 0 && bytes[14] == 0 && bytes[15] <= 1)
    }
    /// `::ffff:a.b.c.d`.
    public var isIPv4Mapped: Bool { bytes.prefix(10).allSatisfy { $0 == 0 } && bytes[10] == 0xFF && bytes[11] == 0xFF }
    /// The IPv4 address an IPv4-mapped or IPv4-compatible address carries.
    public var asIPv4: IPv4Address? {
        guard isIPv4Mapped || isIPv4Compatabile else { return nil }
        return IPv4Address(Data(bytes.suffix(4)), interface)
    }
    /// `2002::/16`.
    public var is6to4: Bool { bytes[0] == 0x20 && bytes[1] == 0x02 }
    /// `fe80::/10`.
    public var isLinkLocal: Bool { bytes[0] == 0xFE && bytes[1] & 0xC0 == 0x80 }
    public var isMulticast: Bool { bytes[0] == 0xFF }
    /// `fc00::/7`.
    public var isUniqueLocal: Bool { bytes[0] & 0xFE == 0xFC }
    public var multicastScope: IPv6Address.Scope? {
        guard isMulticast else { return nil }
        return Scope(rawValue: bytes[1] & 0x0F)
    }

    public static func == (lhs: IPv6Address, rhs: IPv6Address) -> Bool {
        lhs.bytes == rhs.bytes && lhs.interface == rhs.interface
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(bytes)
        hasher.combine(interface)
    }

    public var debugDescription: String {
        let text = presentation(AF_INET6, bytes)
        guard let interface else { return text }
        return text + "%" + interface.name
    }
}
