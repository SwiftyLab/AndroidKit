#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation

// The POSIX calls under Network's connections and listeners, with the spellings glibc and Bionic differ on.

enum Socket {
    #if canImport(Glibc)
    static let stream = Int32(SOCK_STREAM.rawValue)
    static let datagram = Int32(SOCK_DGRAM.rawValue)
    static let tcpProtocol = Int32(IPPROTO_TCP)
    static let udpProtocol = Int32(IPPROTO_UDP)
    #else
    static let stream = SOCK_STREAM
    static let datagram = SOCK_DGRAM
    static let tcpProtocol = Int32(IPPROTO_TCP)
    static let udpProtocol = Int32(IPPROTO_UDP)
    #endif
    #if canImport(Glibc)
    static let closeOnExec = Int32(SOCK_CLOEXEC.rawValue)
    #else
    static let closeOnExec = Int32(SOCK_CLOEXEC)
    #endif

    /// Where an empty buffer points: Bionic's calls take no null pointer, even for no bytes.
    nonisolated(unsafe) static let emptyBytes = UnsafeRawPointer(UnsafeMutableRawPointer.allocate(byteCount: 1, alignment: 1))

    /// The last error as a POSIX code, `EIO` when it isn't one Swift knows.
    static var lastError: POSIXErrorCode { POSIXErrorCode(rawValue: errno) ?? .EIO }

    /// Sets an integer socket option; false when the system refused it.
    @discardableResult
    static func setOption(_ fd: Int32, _ level: Int32, _ name: Int32, _ value: Int32) -> Bool {
        var value = value
        return setsockopt(fd, level, name, &value, socklen_t(MemoryLayout<Int32>.size)) == 0
    }

    static func intOption(_ fd: Int32, _ level: Int32, _ name: Int32) -> Int32? {
        var value: Int32 = 0
        var length = socklen_t(MemoryLayout<Int32>.size)
        return getsockopt(fd, level, name, &value, &length) == 0 ? value : nil
    }

    static func setBlocking(_ fd: Int32, _ blocking: Bool) {
        let flags = fcntl(fd, F_GETFL, 0)
        _ = fcntl(fd, F_SETFL, blocking ? flags & ~O_NONBLOCK : flags | O_NONBLOCK)
    }

    /// Writes all of `bytes`, waiting while the socket's buffer is full. Returns the error that stopped it.
    static func writeAll(_ fd: Int32, _ bytes: UnsafeRawBufferPointer) -> POSIXErrorCode? {
        var offset = 0
        while offset < bytes.count {
            let written = send(fd, bytes.baseAddress! + offset, bytes.count - offset, Int32(MSG_NOSIGNAL))
            if written < 0 {
                if errno == EINTR { continue }
                return lastError
            }
            offset += written
        }
        return nil
    }

    /// The address a socket is bound to, or its peer's.
    static func address(of fd: Int32, peer: Bool) -> SocketAddress? {
        var storage = sockaddr_storage()
        var length = socklen_t(MemoryLayout<sockaddr_storage>.size)
        let result = withUnsafeMutablePointer(to: &storage) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                peer ? getpeername(fd, $0, &length) : getsockname(fd, $0, &length)
            }
        }
        guard result == 0 else { return nil }
        return SocketAddress(storage: storage, length: length)
    }
}

/// An IPv4 or IPv6 socket address.
struct SocketAddress: @unchecked Sendable {
    var storage: sockaddr_storage
    var length: socklen_t

    init(storage: sockaddr_storage, length: socklen_t) {
        self.storage = storage
        self.length = length
    }

    init?(_ pointer: UnsafePointer<sockaddr>, length: socklen_t) {
        guard Int(length) <= MemoryLayout<sockaddr_storage>.size else { return nil }
        var storage = sockaddr_storage()
        withUnsafeMutableBytes(of: &storage) { $0.copyMemory(from: UnsafeRawBufferPointer(start: pointer, count: Int(length))) }
        self.init(storage: storage, length: length)
    }

    /// The address for an IP address and a port.
    init(host: NWEndpoint.Host, port: UInt16) {
        var storage = sockaddr_storage()
        switch host {
        case .ipv6(let address):
            var socketAddress = sockaddr_in6()
            socketAddress.sin6_family = sa_family_t(AF_INET6)
            socketAddress.sin6_port = port.bigEndian
            address.rawValue.withUnsafeBytes { raw in
                withUnsafeMutableBytes(of: &socketAddress.sin6_addr) { $0.copyMemory(from: raw) }
            }
            socketAddress.sin6_scope_id = UInt32(address.interface?.index ?? 0)
            withUnsafeMutableBytes(of: &storage) { target in
                withUnsafeBytes(of: socketAddress) { target.copyMemory(from: $0) }
            }
            self.init(storage: storage, length: socklen_t(MemoryLayout<sockaddr_in6>.size))
        default:
            var socketAddress = sockaddr_in()
            socketAddress.sin_family = sa_family_t(AF_INET)
            socketAddress.sin_port = port.bigEndian
            if case .ipv4(let address) = host {
                address.rawValue.withUnsafeBytes { raw in
                    withUnsafeMutableBytes(of: &socketAddress.sin_addr) { $0.copyMemory(from: raw) }
                }
            }
            withUnsafeMutableBytes(of: &storage) { target in
                withUnsafeBytes(of: socketAddress) { target.copyMemory(from: $0) }
            }
            self.init(storage: storage, length: socklen_t(MemoryLayout<sockaddr_in>.size))
        }
    }

    var family: Int32 { Int32(storage.ss_family) }

    var port: UInt16 {
        withUnsafeBytes(of: storage) { raw in
            family == AF_INET6
                ? UInt16(bigEndian: raw.load(as: sockaddr_in6.self).sin6_port)
                : UInt16(bigEndian: raw.load(as: sockaddr_in.self).sin_port)
        }
    }

    var host: NWEndpoint.Host {
        withUnsafeBytes(of: storage) { raw in
            if family == AF_INET6 {
                let address = raw.load(as: sockaddr_in6.self)
                let bytes = withUnsafeBytes(of: address.sin6_addr) { Data($0) }
                let interface = address.sin6_scope_id == 0 ? nil : NWInterface(index: Int(address.sin6_scope_id))
                return .ipv6(IPv6Address(bytes, interface)!)
            }
            let address = raw.load(as: sockaddr_in.self)
            return .ipv4(IPv4Address(withUnsafeBytes(of: address.sin_addr) { Data($0) })!)
        }
    }

    var endpoint: NWEndpoint { .hostPort(host: host, port: NWEndpoint.Port(rawValue: port)!) }

    func withPointer<T>(_ body: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T {
        withUnsafeBytes(of: storage) { body($0.baseAddress!.assumingMemoryBound(to: sockaddr.self), length) }
    }

    /// Same family, address and port.
    func matches(_ other: SocketAddress) -> Bool {
        guard family == other.family, length == other.length else { return false }
        return withUnsafeBytes(of: storage) { a in
            withUnsafeBytes(of: other.storage) { b in memcmp(a.baseAddress!, b.baseAddress!, Int(length)) == 0 }
        }
    }
}

extension NWInterface {
    /// The interface with a system index, named and typed from the system's name for it.
    init(index: Int) {
        var buffer = [CChar](repeating: 0, count: Int(IF_NAMESIZE) + 1)
        let name = if_indextoname(UInt32(index), &buffer) != nil ? buffer.withUnsafeBufferPointer { String(cString: $0.baseAddress!) } : ""
        self.init(type: NWInterface.InterfaceType(InterfaceScan.transport(forInterfaceNamed: name)), name: name, index: index)
    }

    /// The interface with a system name, e.g. `wlan0`; nil when there's none.
    init?(named name: String) {
        let index = if_nametoindex(name)
        guard index != 0 else { return nil }
        self.init(type: NWInterface.InterfaceType(InterfaceScan.transport(forInterfaceNamed: name)), name: name, index: Int(index))
    }
}
