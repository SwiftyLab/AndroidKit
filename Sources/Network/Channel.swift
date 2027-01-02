#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation
import UIKitPlatform

/// What one read from a channel gave.
enum ChannelRead {
    case data(Data)
    /// The peer finished sending.
    case end
    case failed(NWError)
}

/// A connected pipe for bytes (TCP, TLS) or datagrams (UDP), read and written with blocking calls: one reader
/// thread and one writer queue per connection.
protocol Channel: AnyObject, Sendable {
    var isDatagram: Bool { get }
    /// A stream's next bytes (up to `maximum`) or a datagram (whole).
    func read(maximum: Int) -> ChannelRead
    func write(_ data: Data) -> NWError?
    /// Sends the end of the stream; reading goes on.
    func shutdownWrite()
    /// Closes it; a blocked read returns.
    func close()
    var localEndpoint: NWEndpoint? { get }
    var remoteEndpoint: NWEndpoint? { get }
    /// The socket, for its metadata; nil when the platform owns it (TLS).
    var descriptor: Int32? { get }
}

/// A connected socket.
final class SocketChannel: Channel, @unchecked Sendable {
    let fd: Int32
    let isDatagram: Bool
    private let lock = NSLock()
    private var closed = false

    init(fd: Int32, datagram: Bool) {
        self.fd = fd
        isDatagram = datagram
    }

    deinit { close() }

    var descriptor: Int32? { lock.withLock { closed ? nil : fd } }

    func read(maximum: Int) -> ChannelRead {
        let capacity = isDatagram ? 65_536 : max(1, min(maximum, 1 << 20))
        var buffer = [UInt8](repeating: 0, count: capacity)
        while true {
            let count = buffer.withUnsafeMutableBytes { recv(fd, $0.baseAddress!, capacity, 0) }
            if count > 0 { return .data(Data(buffer[0..<count])) }
            if count == 0 { return isDatagram && !isClosed ? .data(Data()) : .end }
            if errno == EINTR { continue }
            if isClosed { return .failed(.cancelled) }
            return .failed(.posix(Socket.lastError))
        }
    }

    func write(_ data: Data) -> NWError? {
        if isClosed { return .cancelled }
        if isDatagram {
            let sent = data.withUnsafeBytes { send(fd, $0.baseAddress ?? Socket.emptyBytes, $0.count, Int32(MSG_NOSIGNAL)) }
            return sent < 0 ? .posix(Socket.lastError) : nil
        }
        return data.withUnsafeBytes { Socket.writeAll(fd, $0) }.map { NWError.posix($0) }
    }

    func shutdownWrite() { if !isDatagram, !isClosed { _ = shutdown(fd, Int32(SHUT_WR)) } }

    private var isClosed: Bool { lock.withLock { closed } }

    func close() {
        let first = lock.withLock { () -> Bool in
            defer { closed = true }
            return !closed
        }
        guard first else { return }
        // shutdown wakes a read blocked in another thread, which close alone doesn't on Linux.
        _ = shutdown(fd, Int32(SHUT_RDWR))
        #if canImport(Glibc)
        _ = Glibc.close(fd)
        #else
        _ = Android.close(fd)
        #endif
    }

    var localEndpoint: NWEndpoint? { Socket.address(of: fd, peer: false)?.endpoint }
    var remoteEndpoint: NWEndpoint? { Socket.address(of: fd, peer: true)?.endpoint }
}

/// A TLS stream from the platform.
final class TLSChannel: Channel, @unchecked Sendable {
    private let stream: any TLSStream
    let isDatagram = false
    let descriptor: Int32? = nil

    init(_ stream: any TLSStream) { self.stream = stream }

    func read(maximum: Int) -> ChannelRead {
        do {
            guard let bytes = try stream.read(maximum: max(1, min(maximum, 1 << 20))) else { return .end }
            return .data(Data(bytes))
        } catch {
            return .failed(NWError(error))
        }
    }

    func write(_ data: Data) -> NWError? {
        do {
            try stream.write([UInt8](data))
            return nil
        } catch {
            return NWError(error)
        }
    }

    /// TLS sockets can't half-close; the end of the stream is sent when the connection closes.
    func shutdownWrite() {}

    func close() { stream.close() }

    var localEndpoint: NWEndpoint? {
        stream.localAddress.map { .hostPort(host: NWEndpoint.Host($0.host), port: NWEndpoint.Port(rawValue: $0.port)!) }
    }

    var remoteEndpoint: NWEndpoint? {
        stream.remoteAddress.map { .hostPort(host: NWEndpoint.Host($0.host), port: NWEndpoint.Port(rawValue: $0.port)!) }
    }
}

extension NWError {
    /// The error a platform TLS failure is reported as.
    init(_ error: TLSStreamError) {
        switch error.kind {
        case .unknownHost: self = .noSuchRecord
        case .refused: self = .posix(.ECONNREFUSED)
        case .timedOut: self = .posix(.ETIMEDOUT)
        case .unreachable: self = .posix(.EHOSTUNREACH)
        case .certificate: self = .tls(-9807) // errSSLXCertChainInvalid
        case .handshake: self = .tls(-9824) // errSSLPeerHandshakeFail
        case .io: self = .posix(.ECONNRESET)
        }
    }
}

/// One peer of a UDP listener: datagrams from it arrive through the listener's socket, and replies go out of it.
final class DemuxChannel: Channel, @unchecked Sendable {
    let isDatagram = true
    private let fd: Int32
    private let peer: SocketAddress
    private let condition = NSCondition()
    private var inbox: [Data] = []
    private var closed = false
    var onClose: (@Sendable () -> Void)?

    init(fd: Int32, peer: SocketAddress) {
        self.fd = fd
        self.peer = peer
    }

    var descriptor: Int32? { nil }

    func deliver(_ datagram: Data) {
        condition.withLock {
            guard !closed else { return }
            inbox.append(datagram)
            condition.signal()
        }
    }

    func read(maximum: Int) -> ChannelRead {
        condition.withLock {
            while inbox.isEmpty, !closed { condition.wait() }
            if closed { return .failed(.cancelled) }
            return .data(inbox.removeFirst())
        }
    }

    func write(_ data: Data) -> NWError? {
        if condition.withLock({ closed }) { return .cancelled }
        let sent = data.withUnsafeBytes { bytes in
            peer.withPointer { sendto(fd, bytes.baseAddress ?? Socket.emptyBytes, bytes.count, Int32(MSG_NOSIGNAL), $0, $1) }
        }
        return sent < 0 ? .posix(Socket.lastError) : nil
    }

    func shutdownWrite() {}

    func close() {
        let first = condition.withLock { () -> Bool in
            defer { closed = true; condition.broadcast() }
            return !closed
        }
        if first { onClose?() }
    }

    var localEndpoint: NWEndpoint? { Socket.address(of: fd, peer: false)?.endpoint }
    var remoteEndpoint: NWEndpoint? { peer.endpoint }
}
