#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation

/// Where a connection goes or a listener is reached: a host and port, a DNS-SD service, a Unix socket path or a URL.
public enum NWEndpoint: Hashable, CustomDebugStringConvertible, Sendable {
    case hostPort(host: NWEndpoint.Host, port: NWEndpoint.Port)
    case service(name: String, type: String, domain: String, interface: NWInterface?)
    case unix(path: String)
    case url(URL)
    case opaque(nw_endpoint_t)

    /// A name or an address.
    public enum Host: Hashable, CustomDebugStringConvertible, ExpressibleByStringLiteral, Sendable {
        public typealias StringLiteralType = String
        public typealias ExtendedGraphemeClusterLiteralType = NWEndpoint.Host.StringLiteralType
        public typealias UnicodeScalarLiteralType = NWEndpoint.Host.StringLiteralType

        case name(String, NWInterface?)
        case ipv4(IPv4Address)
        case ipv6(IPv6Address)

        /// An address when `string` is one (with an optional `%interface`), else a name.
        public init(_ string: String) {
            if let address = IPv4Address(string) {
                self = .ipv4(address)
            } else if let address = IPv6Address(string) {
                self = .ipv6(address)
            } else if let percent = string.firstIndex(of: "%"), let interface = NWInterface(named: String(string[string.index(after: percent)...])) {
                self = .name(String(string[..<percent]), interface)
            } else {
                self = .name(string, nil)
            }
        }

        public init(stringLiteral: NWEndpoint.Host.StringLiteralType) { self.init(stringLiteral) }

        public var interface: NWInterface? {
            switch self {
            case .name(_, let interface): interface
            case .ipv4(let address): address.interface
            case .ipv6(let address): address.interface
            }
        }

        public var debugDescription: String {
            switch self {
            case .name(let name, let interface): interface.map { name + "%" + $0.name } ?? name
            case .ipv4(let address): address.debugDescription
            case .ipv6(let address): address.debugDescription
            }
        }
    }

    /// A TCP or UDP port.
    public struct Port: Hashable, CustomDebugStringConvertible, ExpressibleByIntegerLiteral, RawRepresentable, Sendable {
        public typealias IntegerLiteralType = UInt16
        public typealias RawValue = UInt16

        public static let any = Port(integerLiteral: 0)
        public static let ssh = Port(integerLiteral: 22)
        public static let smtp = Port(integerLiteral: 25)
        public static let http = Port(integerLiteral: 80)
        public static let pop = Port(integerLiteral: 110)
        public static let imap = Port(integerLiteral: 143)
        public static let https = Port(integerLiteral: 443)
        public static let imaps = Port(integerLiteral: 993)
        public static let socks = Port(integerLiteral: 1080)

        public let rawValue: UInt16

        /// A number ("8080") or a service name the system knows ("https").
        public init?(_ service: String) {
            if let number = UInt16(service) {
                rawValue = number
                return
            }
            if let known = Self.wellKnown[service.lowercased()] {
                rawValue = known
                return
            }
            guard let entry = getservbyname(service, nil) else { return nil }
            rawValue = UInt16(bigEndian: UInt16(truncatingIfNeeded: entry.pointee.s_port))
        }

        public init(integerLiteral value: NWEndpoint.Port.IntegerLiteralType) { rawValue = value }
        public init?(rawValue: UInt16) { self.rawValue = rawValue }

        public var debugDescription: String { String(rawValue) }

        // Android's services database is small, so the common names don't depend on it.
        private static let wellKnown: [String: UInt16] = [
            "ftp": 21, "ssh": 22, "telnet": 23, "smtp": 25, "domain": 53, "http": 80, "pop3": 110, "imap": 143,
            "https": 443, "submission": 587, "imaps": 993, "pop3s": 995, "socks": 1080,
        ]
    }

    /// The interface the endpoint is scoped to.
    public var interface: NWInterface? {
        switch self {
        case .hostPort(let host, _): host.interface
        case .service(_, _, _, let interface): interface
        default: nil
        }
    }

    /// The TXT record a browsed service came with: for a `.service` endpoint, the record a browser for
    /// `.bonjourWithTXTRecord` last saw for it; nil for other endpoints.
    public var txtRecord: NWTXTRecord? {
        guard case .service = self else { return nil }
        return ServiceTXTRecords.record(for: self)
    }

    /// A host and port endpoint with another port; nil for other kinds.
    public init?(copying endpoint: NWEndpoint, newPort: NWEndpoint.Port) {
        guard case .hostPort(let host, _) = endpoint else { return nil }
        self = .hostPort(host: host, port: newPort)
    }

    public var debugDescription: String {
        switch self {
        case .hostPort(let host, let port):
            if case .ipv6 = host { return "[\(host.debugDescription)]:\(port.rawValue)" }
            return "\(host.debugDescription):\(port.rawValue)"
        case .service(let name, let type, let domain, _):
            // "name.type.domain." as Apple's Network writes it: one dot between the parts, whether or not the
            // type and domain end in one, and no domain part when the domain is empty.
            func trimmed(_ s: String) -> Substring { s.hasSuffix(".") ? s.dropLast() : Substring(s) }
            let domainPart = domain.isEmpty ? "" : ".\(trimmed(domain))."
            return "\(name).\(trimmed(type))\(domainPart)"
        case .unix(let path): return path
        case .url(let url): return url.absoluteString
        case .opaque(let endpoint): return endpoint.description
        }
    }

    public static func == (lhs: NWEndpoint, rhs: NWEndpoint) -> Bool {
        switch (lhs, rhs) {
        case let (.hostPort(a, b), .hostPort(c, d)): a == c && b == d
        case let (.service(a, b, c, d), .service(e, f, g, h)): a == e && b == f && c == g && d == h
        case let (.unix(a), .unix(b)): a == b
        case let (.url(a), .url(b)): a == b
        case let (.opaque(a), .opaque(b)): a === b
        default: false
        }
    }

    public func hash(into hasher: inout Hasher) {
        switch self {
        case .hostPort(let host, let port): hasher.combine(0); hasher.combine(host); hasher.combine(port)
        case .service(let name, let type, let domain, let interface):
            hasher.combine(1); hasher.combine(name); hasher.combine(type); hasher.combine(domain); hasher.combine(interface)
        case .unix(let path): hasher.combine(2); hasher.combine(path)
        case .url(let url): hasher.combine(3); hasher.combine(url)
        case .opaque(let endpoint): hasher.combine(4); hasher.combine(ObjectIdentifier(endpoint))
        }
    }
}

/// A DNS service discovery error code (`kDNSServiceErr_…`).
public typealias DNSServiceErrorType = Int32

/// An error from a connection, listener or browser.
public enum NWError: Error, CustomDebugStringConvertible, Equatable, Sendable {
    /// A POSIX error: refused, unreachable, timed out, cancelled.
    case posix(POSIXErrorCode)
    /// Name resolution failed (`kDNSServiceErr_…`).
    case dns(DNSServiceErrorType)
    /// The TLS handshake or session failed (`errSSL…`).
    case tls(OSStatus)
    /// A Wi-Fi Aware error.
    case wifiAware(Int32)

    public var debugDescription: String {
        switch self {
        case .posix(let code): "POSIXErrorCode(rawValue: \(code.rawValue)): \(String(cString: strerror(code.rawValue)))"
        case .dns(let code): "DNSServiceErrorType(\(code)): \(NWError.dnsMessage(code))"
        case .tls(let status): "OSStatus(\(status)): TLS error"
        case .wifiAware(let code): "Wi-Fi Aware error \(code)"
        }
    }

    public var localizedDescription: String {
        switch self {
        case .posix(let code): "The operation couldn’t be completed. (\(String(cString: strerror(code.rawValue))))"
        case .dns(let code): "The operation couldn’t be completed. (\(NWError.dnsMessage(code)))"
        case .tls(let status): "The operation couldn’t be completed. (TLS error \(status))"
        case .wifiAware(let code): "The operation couldn’t be completed. (Wi-Fi Aware error \(code))"
        }
    }

    private static func dnsMessage(_ code: DNSServiceErrorType) -> String {
        switch code {
        case -65554: "NoSuchRecord"
        case -65538: "NoSuchName"
        case -65537: "Unknown"
        case -65540: "BadParam"
        case -65568: "Timeout"
        default: "DNS error"
        }
    }
}

extension NWError: CustomNSError {
    public static var errorDomain: String { "Network.NWError" }

    public var errorCode: Int {
        switch self {
        case .posix(let code): Int(code.rawValue)
        case .dns(let code): Int(code)
        case .tls(let status): Int(status)
        case .wifiAware(let code): Int(code)
        }
    }

    public var errorUserInfo: [String: Any] { [NSLocalizedDescriptionKey: localizedDescription] }
}

// The DNS-SD codes the resolver's errors are reported as.
extension NWError {
    static let noSuchName = NWError.dns(-65538)
    static let noSuchRecord = NWError.dns(-65554)
    static let unknownDNS = NWError.dns(-65537)
    static let cancelled = NWError.posix(.ECANCELED)
}

/// The error domains of the nw_* C API's errors.
public let kNWErrorDomainPOSIX: CFString = "NSPOSIXErrorDomain"
public let kNWErrorDomainDNS: CFString = "kNWErrorDomainDNS"
public let kNWErrorDomainTLS: CFString = "NSOSStatusErrorDomain"
public let kNWErrorDomainWiFiAware: CFString = "kNWErrorDomainWiFiAware"

/// No limit on a listener's new connections (`NWListener.InfiniteConnectionLimit`).
public var NW_LISTENER_INFINITE_CONNECTION_LIMIT: UInt32 { UInt32.max }
