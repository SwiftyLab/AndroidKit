#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation

/// Identifies a protocol in a stack, its options and its metadata.
public class NWProtocolDefinition: Equatable, CustomDebugStringConvertible, @unchecked Sendable {
    public final let name: String

    init(name: String) { self.name = name }

    public static func == (lhs: NWProtocolDefinition, rhs: NWProtocolDefinition) -> Bool { lhs.name == rhs.name }

    public var debugDescription: String { name }
}

/// A protocol's settings for a connection or listener.
public class NWProtocolOptions: @unchecked Sendable {
    let definition: NWProtocolDefinition
    init(definition: NWProtocolDefinition) { self.definition = definition }
}

/// What a protocol says about a message or a connection.
public class NWProtocolMetadata: @unchecked Sendable {
    let definition: NWProtocolDefinition
    init(definition: NWProtocolDefinition) { self.definition = definition }
}

/// The base of the protocol namespaces (`NWProtocolTCP`, `NWProtocolUDP`, …).
public class NWProtocol: @unchecked Sendable {
    init() {}
}

/// TCP.
public class NWProtocolTCP: NWProtocol, @unchecked Sendable {
    public static let definition = NWProtocolDefinition(name: "tcp")

    /// TCP's settings, applied to the socket where Linux has the option.
    public class Options: NWProtocolOptions, @unchecked Sendable {
        /// `TCP_NODELAY`.
        public var noDelay = false
        /// Not applied (Linux has no `TCP_NOPUSH`).
        public var noPush = false
        /// Not applied.
        public var noOptions = false
        /// `SO_KEEPALIVE`.
        public var enableKeepalive = false
        /// `TCP_KEEPCNT`; 0 keeps the system's.
        public var keepaliveCount = 0
        /// `TCP_KEEPIDLE`, in seconds; 0 keeps the system's.
        public var keepaliveIdle = 0
        /// `TCP_KEEPINTVL`, in seconds; 0 keeps the system's.
        public var keepaliveInterval = 0
        /// `TCP_MAXSEG`; 0 keeps the system's.
        public var maximumSegmentSize = 0
        /// How long, in seconds, connecting may take before it fails with `ETIMEDOUT`; 0 means the system's.
        public var connectionTimeout = 0
        /// Not applied.
        public var persistTimeout = 0
        /// `TCP_USER_TIMEOUT`, in seconds; 0 keeps the system's.
        public var connectionDropTime = 0
        /// Not applied.
        public var retransmitFinDrop = false
        /// Not applied.
        public var disableAckStretching = false
        /// Not applied (connections don't send data with the SYN).
        public var enableFastOpen = false
        /// Not applied.
        public var disableECN = false

        public init() { super.init(definition: NWProtocolTCP.definition) }

        /// Applies the options Linux and Android have to a TCP socket.
        func apply(to fd: Int32) {
            if noDelay { Socket.setOption(fd, Socket.tcpProtocol, TCP_NODELAY, 1) }
            if enableKeepalive {
                Socket.setOption(fd, SOL_SOCKET, SO_KEEPALIVE, 1)
                if keepaliveCount > 0 { Socket.setOption(fd, Socket.tcpProtocol, TCP_KEEPCNT, Int32(keepaliveCount)) }
                if keepaliveIdle > 0 { Socket.setOption(fd, Socket.tcpProtocol, TCP_KEEPIDLE, Int32(keepaliveIdle)) }
                if keepaliveInterval > 0 { Socket.setOption(fd, Socket.tcpProtocol, TCP_KEEPINTVL, Int32(keepaliveInterval)) }
            }
            if maximumSegmentSize > 0 { Socket.setOption(fd, Socket.tcpProtocol, TCP_MAXSEG, Int32(maximumSegmentSize)) }
            if connectionDropTime > 0 { Socket.setOption(fd, Socket.tcpProtocol, 18 /* TCP_USER_TIMEOUT */, Int32(connectionDropTime * 1000)) }
        }
    }

    /// A TCP connection's state.
    public class Metadata: NWProtocolMetadata, @unchecked Sendable {
        private let fd: Int32

        init(fd: Int32) {
            self.fd = fd
            super.init(definition: NWProtocolTCP.definition)
        }

        /// Bytes received and not read yet (`FIONREAD`).
        public var availableReceiveBuffer: UInt32 {
            var count: Int32 = 0
            return ioctl(fd, UInt(FIONREAD), &count) == 0 ? UInt32(max(count, 0)) : 0
        }

        /// Room left in the send buffer (`SO_SNDBUF` less what's queued, `TIOCOUTQ`).
        public var availableSendBuffer: UInt32 {
            var queued: Int32 = 0
            guard let size = Socket.intOption(fd, SOL_SOCKET, SO_SNDBUF), ioctl(fd, UInt(TIOCOUTQ), &queued) == 0 else { return 0 }
            return UInt32(max(size - queued, 0))
        }

        /// `SO_MAX_PACING_RATE`; nil removes the limit.
        public func setMaximumPacingRateBytesPerSecond(_ maximumPacingRateBytesPerSecond: UInt64?) {
            let rate = maximumPacingRateBytesPerSecond.map { UInt32(clamping: $0) } ?? UInt32.max
            Socket.setOption(fd, SOL_SOCKET, 47 /* SO_MAX_PACING_RATE */, Int32(bitPattern: rate))
        }
    }
}

/// UDP.
public class NWProtocolUDP: NWProtocol, @unchecked Sendable {
    public static let definition = NWProtocolDefinition(name: "udp")

    public class Options: NWProtocolOptions, @unchecked Sendable {
        /// `SO_NO_CHECK` on IPv4.
        public var preferNoChecksum = false
        public init() { super.init(definition: NWProtocolUDP.definition) }
    }

    public class Metadata: NWProtocolMetadata, @unchecked Sendable {
        public init() { super.init(definition: NWProtocolUDP.definition) }
    }
}

/// IP, the internet protocol under TCP and UDP.
public class NWProtocolIP: NWProtocol, @unchecked Sendable {
    public static let definition = NWProtocolDefinition(name: "ip")

    /// Explicit Congestion Notification bits.
    public enum ECN: Hashable {
        case nonECT, ect0, ect1, ce
    }

    public class Options: NWProtocolOptions, @unchecked Sendable {
        public enum Version: Hashable {
            case any, v4, v6
        }

        public enum AddressPreference: Hashable {
            case `default`, temporary, stable
        }

        /// The IP version connections may use; `.any` tries every address the name resolves to.
        public var version: NWProtocolIP.Options.Version = .any
        /// `IP_TTL` / `IPV6_UNICAST_HOPS`; 0 keeps the system's.
        public var hopLimit: UInt8 = 0
        /// Not applied.
        public var useMinimumMTU = false
        /// `IP_MTU_DISCOVER` set to `IP_PMTUDISC_DO`.
        public var disableFragmentation = false
        /// Records when each datagram arrived (`receiveTime`).
        public var shouldCalculateReceiveTime = false
        /// Not applied: Android picks the source address.
        public var localAddressPreference: NWProtocolIP.Options.AddressPreference = .default
        /// `IP_MULTICAST_LOOP` off.
        public var disableMulticastLoopback = false

        init() { super.init(definition: NWProtocolIP.definition) }

        func apply(to fd: Int32, family: Int32) {
            if hopLimit > 0 {
                if family == AF_INET6 { Socket.setOption(fd, Int32(IPPROTO_IPV6), IPV6_UNICAST_HOPS, Int32(hopLimit)) }
                else { Socket.setOption(fd, Int32(IPPROTO_IP), IP_TTL, Int32(hopLimit)) }
            }
            if disableFragmentation, family == AF_INET { Socket.setOption(fd, Int32(IPPROTO_IP), IP_MTU_DISCOVER, 2) }
            if disableMulticastLoopback {
                if family == AF_INET6 { Socket.setOption(fd, Int32(IPPROTO_IPV6), IPV6_MULTICAST_LOOP, 0) }
                else { Socket.setOption(fd, Int32(IPPROTO_IP), IP_MULTICAST_LOOP, 0) }
            }
        }
    }

    /// A datagram's IP details.
    public class Metadata: NWProtocolMetadata, @unchecked Sendable {
        public var ecn: NWProtocolIP.ECN = .nonECT
        public var serviceClass: NWParameters.ServiceClass = .bestEffort
        var received: UInt64 = 0
        /// When the datagram arrived, in nanoseconds of the monotonic clock; 0 unless the IP options asked.
        public var receiveTime: UInt64 { received }

        public init() { super.init(definition: NWProtocolIP.definition) }

        public func ecn(_ ecn: NWProtocolIP.ECN) -> Self {
            self.ecn = ecn
            return self
        }

        public func serviceClass(_ serviceClass: NWParameters.ServiceClass) -> Self {
            self.serviceClass = serviceClass
            return self
        }
    }
}

/// TLS, over TCP.
public class NWProtocolTLS: NWProtocol, @unchecked Sendable {
    public static let definition = NWProtocolDefinition(name: "tls")

    /// TLS's settings. On Android the platform's TLS (`SSLSocket`) checks the server's certificate against the
    /// system's trusted roots and the host name.
    public class Options: NWProtocolOptions, @unchecked Sendable {
        public init() { super.init(definition: NWProtocolTLS.definition) }
    }

    public class Metadata: NWProtocolMetadata, @unchecked Sendable {
        init() { super.init(definition: NWProtocolTLS.definition) }
    }
}

extension NWProtocolDefinition {
    static let dtls = NWProtocolDefinition(name: "dtls")
}
