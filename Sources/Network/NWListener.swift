#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation
import UIKitPlatform

/// Listens for TCP connections or UDP peers on a port and hands each to `newConnectionHandler` as an
/// `NWConnection`, which the app starts. WebSocket in the parameters' stack makes each connection answer the
/// opening handshake.
public final class NWListener: CustomDebugStringConvertible, @unchecked Sendable {
    /// A DNS-SD service to advertise the listener as.
    public struct Service: Equatable, CustomDebugStringConvertible, Sendable {
        public let name: String?
        public let type: String
        public let domain: String?
        public private(set) var txtRecord: Data?
        public var noAutoRename = false

        public init(name: String? = nil, type: String, domain: String? = nil, txtRecord: Data? = nil) {
            self.name = name
            self.type = type
            self.domain = domain
            self.txtRecord = txtRecord
        }

        public init(name: String? = nil, type: String, domain: String? = nil, txtRecord: NWTXTRecord) {
            self.init(name: name, type: type, domain: domain, txtRecord: txtRecord.data)
        }

        /// The record as an `NWTXTRecord`; setting it replaces `txtRecord`.
        public var txtRecordObject: NWTXTRecord? {
            get { txtRecord.map { NWTXTRecord($0) } }
            set { txtRecord = newValue?.data }
        }

        public var debugDescription: String { [name, type, domain].compactMap { $0 }.joined(separator: ".") }
    }

    public enum State: Equatable, Sendable {
        case setup
        case waiting(NWError)
        case ready
        case failed(NWError)
        case cancelled
    }

    /// A change to the advertised service.
    public enum ServiceRegistrationChange: Sendable {
        case add(NWEndpoint)
        case remove(NWEndpoint)
    }

    /// No limit on new connections.
    public static let InfiniteConnectionLimit = Int(UInt32.max)

    public final let parameters: NWParameters
    private let requestedPort: NWEndpoint.Port
    private let lock = NSLock()
    private var currentState: State = .setup
    private var startedQueue: DispatchQueue?
    private var connectionHandler: (@Sendable (NWConnection) -> Void)?
    private var groupHandler: (@Sendable (NWConnectionGroup) -> Void)?
    private var stateHandler: (@Sendable (State) -> Void)?
    private var limit = NWListener.InfiniteConnectionLimit
    private var boundPort: NWEndpoint.Port?
    private var fd: Int32 = -1
    private var peers: [Data: DemuxChannel] = [:]
    private var advertised: Service?
    private var registrationHandler: (@Sendable (ServiceRegistrationChange) -> Void)?
    private var registration: (service: any ServiceDiscoveryService, token: Int)?

    /// A listener on `on` (`.any` lets the system pick; read `port` once it's ready). Throws
    /// `NWError.posix(.EINVAL)` for a stack Android can't serve (TLS or DTLS: there's no server identity).
    public init(using: NWParameters, on: NWEndpoint.Port = .any) throws {
        if using.tlsOptions != nil || using.usesDTLS { throw NWError.posix(.EINVAL) }
        parameters = using
        requestedPort = on
    }

    /// A listener on any port, advertised as `service` once it's ready.
    public convenience init(service: NWListener.Service, using parameters: NWParameters) throws {
        try self.init(using: parameters)
        self.service = service
    }

    /// The DNS-SD service the listener is advertised as, through the platform's service discovery (Android's
    /// `NsdManager`), while it's ready. Setting it while ready advertises the new one instead.
    public final var service: NWListener.Service? {
        get { lock.withLock { advertised } }
        set {
            let ready = lock.withLock { () -> Bool in
                advertised = newValue
                return currentState == .ready
            }
            if ready {
                withdraw()
                advertise()
            }
        }
    }

    /// Hears when the service is advertised (`.add`, with the name it got) and withdrawn (`.remove`).
    @preconcurrency
    public final var serviceRegistrationUpdateHandler: (@Sendable (NWListener.ServiceRegistrationChange) -> Void)? {
        get { lock.withLock { registrationHandler } }
        set { lock.withLock { registrationHandler = newValue } }
    }

    @preconcurrency
    public final var newConnectionHandler: (@Sendable (NWConnection) -> Void)? {
        get { lock.withLock { connectionHandler } }
        set { lock.withLock { connectionHandler = newValue } }
    }

    /// Kept and never called: only QUIC listeners hand over multiplexed connection groups, and Android has no QUIC.
    @preconcurrency
    public final var newConnectionGroupHandler: (@Sendable (NWConnectionGroup) -> Void)? {
        get { lock.withLock { groupHandler } }
        set { lock.withLock { groupHandler = newValue } }
    }

    public final var state: NWListener.State { lock.withLock { currentState } }

    @preconcurrency
    public final var stateUpdateHandler: (@Sendable (NWListener.State) -> Void)? {
        get { lock.withLock { stateHandler } }
        set { lock.withLock { stateHandler = newValue } }
    }

    /// How many more connections the listener hands over; at 0 new ones wait until it's raised.
    public final var newConnectionLimit: Int {
        get { lock.withLock { limit } }
        set { lock.withLock { limit = newValue } }
    }

    /// The port it listens on, once ready.
    public final var port: NWEndpoint.Port? { lock.withLock { boundPort } }

    public final var queue: DispatchQueue? { lock.withLock { startedQueue } }

    public final var debugDescription: String {
        "[\(parameters.debugDescription) port \(port.map { String($0.rawValue) } ?? "\(requestedPort.rawValue)")] \(state)"
    }

    private func transition(to next: State) {
        let (queue, handler) = lock.withLock { () -> (DispatchQueue?, (@Sendable (State) -> Void)?) in
            if currentState == .cancelled || currentState == next { return (nil, nil) }
            if case .failed = currentState, next != .cancelled { return (nil, nil) }
            currentState = next
            return (startedQueue, stateHandler)
        }
        if let queue, let handler { queue.async { handler(next) } }
    }

    /// Binds and starts listening; the state and the connections come on `queue`.
    public final func start(queue: DispatchQueue) {
        let begin = lock.withLock { () -> Bool in
            guard startedQueue == nil, currentState == .setup else { return false }
            startedQueue = queue
            return true
        }
        guard begin else { return }
        guard newConnectionHandler != nil else {
            transition(to: .failed(.posix(.EINVAL)))
            return
        }
        let datagram = parameters.transport == .udp
        switch bind(datagram: datagram) {
        case .failure(let error):
            transition(to: .failed(error))
        case .success(let (socket, port)):
            lock.withLock {
                fd = socket
                boundPort = port
            }
            transition(to: .ready)
            advertise()
            Thread.detachNewThread { [self] in
                if datagram { receiveLoop(socket) } else { acceptLoop(socket) }
            }
        }
    }

    private func bind(datagram: Bool) -> Result<(Int32, NWEndpoint.Port), NWError> {
        var host: NWEndpoint.Host = .ipv6(.any)
        var port = requestedPort
        if case .hostPort(let localHost, let localPort)? = parameters.requiredLocalEndpoint {
            host = localHost
            if requestedPort == .any { port = localPort }
        }
        if case .name = host {
            guard case .success(let addresses) = Connector.resolve(host, port: port.rawValue, datagram: datagram, version: .any),
                  let first = addresses.first else { return .failure(.noSuchRecord) }
            host = first.host
        }
        var families = [host]
        if case .ipv6(let address) = host, address.isAny { families.append(.ipv4(.any)) }
        var lastError = NWError.posix(.EADDRNOTAVAIL)
        for candidate in families {
            let address = SocketAddress(host: candidate, port: port.rawValue)
            let fd: Int32
            switch Connector.makeSocket(family: address.family, datagram: datagram, parameters: parameters) {
            case .success(let made): fd = made
            case .failure(let error): lastError = error; continue
            }
            if !datagram { Socket.setOption(fd, SOL_SOCKET, SO_REUSEADDR, 1) }
            let bound = address.withPointer { systemBind(fd, $0, $1) }
            if bound != 0 || (!datagram && listen(fd, 128) != 0) {
                lastError = .posix(Socket.lastError)
                closeSocket(fd)
                continue
            }
            let actual = Socket.address(of: fd, peer: false)?.port ?? port.rawValue
            return .success((fd, NWEndpoint.Port(rawValue: actual)!))
        }
        return .failure(lastError)
    }

    private var isCancelled: Bool { lock.withLock { currentState == .cancelled } }

    /// Waits while the connection limit is 0; false once the listener is cancelled.
    private func takeConnectionSlot() -> Bool {
        while true {
            let (granted, cancelled) = lock.withLock { () -> (Bool, Bool) in
                if currentState == .cancelled { return (false, true) }
                guard limit > 0 else { return (false, false) }
                if limit != NWListener.InfiniteConnectionLimit { limit -= 1 }
                return (true, false)
            }
            if cancelled { return false }
            if granted { return true }
            usleep(50_000)
        }
    }

    private func isAcceptable(_ peer: SocketAddress) -> Bool {
        guard parameters.acceptLocalOnly else { return true }
        switch peer.host {
        case .ipv4(let address):
            let bytes = [UInt8](address.rawValue)
            return address.isLoopback || address.isLinkLocal || bytes[0] == 10 || (bytes[0] == 172 && bytes[1] & 0xF0 == 16)
                || (bytes[0] == 192 && bytes[1] == 168)
        case .ipv6(let address):
            if let mapped = address.asIPv4, address.isIPv4Mapped {
                let bytes = [UInt8](mapped.rawValue)
                return mapped.isLoopback || mapped.isLinkLocal || bytes[0] == 10 || (bytes[0] == 172 && bytes[1] & 0xF0 == 16)
                    || (bytes[0] == 192 && bytes[1] == 168)
            }
            return address.isLoopback || address.isLinkLocal || address.isUniqueLocal
        case .name: return false
        }
    }

    private func hand(_ channel: any Channel) {
        let connection = NWConnection(accepted: channel, parameters: parameters.copy())
        let (queue, handler) = lock.withLock { (startedQueue, connectionHandler) }
        guard let queue, let handler else { channel.close(); return }
        queue.async { handler(connection) }
    }

    private func acceptLoop(_ listening: Int32) {
        while takeConnectionSlot() {
            var storage = sockaddr_storage()
            var length = socklen_t(MemoryLayout<sockaddr_storage>.size)
            let client = withUnsafeMutablePointer(to: &storage) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { accept(listening, $0, &length) }
            }
            if client < 0 {
                if errno == EINTR || errno == ECONNABORTED { lock.withLock { if limit != NWListener.InfiniteConnectionLimit { limit += 1 } }; continue }
                if !isCancelled { transition(to: .failed(.posix(Socket.lastError))) }
                return
            }
            let peer = SocketAddress(storage: storage, length: length)
            guard isAcceptable(peer) else {
                closeSocket(client)
                lock.withLock { if limit != NWListener.InfiniteConnectionLimit { limit += 1 } }
                continue
            }
            if let tcp = parameters.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options { tcp.apply(to: client) }
            hand(SocketChannel(fd: client, datagram: false))
        }
    }

    private func receiveLoop(_ socket: Int32) {
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while !isCancelled {
            var storage = sockaddr_storage()
            var length = socklen_t(MemoryLayout<sockaddr_storage>.size)
            let count = buffer.withUnsafeMutableBytes { raw in
                withUnsafeMutablePointer(to: &storage) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(socket, raw.baseAddress!, raw.count, 0, $0, &length) }
                }
            }
            if count < 0 {
                if errno == EINTR { continue }
                if !isCancelled { transition(to: .failed(.posix(Socket.lastError))) }
                return
            }
            let peer = SocketAddress(storage: storage, length: length)
            guard isAcceptable(peer) else { continue }
            let key = withUnsafeBytes(of: storage) { Data($0.prefix(Int(length))) }
            let datagram = Data(buffer[0..<count])
            if let existing = lock.withLock({ peers[key] }) {
                existing.deliver(datagram)
                continue
            }
            guard lock.withLock({ limit > 0 }) else { continue }
            lock.withLock { if limit != NWListener.InfiniteConnectionLimit { limit -= 1 } }
            let channel = DemuxChannel(fd: socket, peer: peer)
            channel.onClose = { [weak self] in _ = self?.lock.withLock { self?.peers.removeValue(forKey: key) } }
            lock.withLock { peers[key] = channel }
            channel.deliver(datagram)
            hand(channel)
        }
    }

    /// Stops listening. Connections already handed over go on.
    public final func cancel() {
        let socket = lock.withLock { () -> Int32 in
            defer { fd = -1 }
            return fd
        }
        withdraw()
        transition(to: .cancelled)
        if socket >= 0 {
            _ = shutdown(socket, Int32(SHUT_RDWR))
            closeSocket(socket)
        }
    }

    /// Advertises `service` on the bound port, if there's one to advertise.
    private func advertise() {
        let (wanted, port) = lock.withLock { (advertised, boundPort) }
        guard let wanted, let port else { return }
        guard let discovery = NetworkServices.serviceDiscovery else {
            // kDNSServiceErr_ServiceNotRunning: there's no service discovery to advertise with.
            transition(to: .failed(.dns(-65563)))
            return
        }
        let attributes = wanted.txtRecordObject?.attributes ?? []
        let token = discovery.register(name: wanted.name, type: NWBrowser.normalized(wanted.type), domain: wanted.domain,
                                       port: port.rawValue, attributes: attributes) { [weak self] event in
            self?.registrationChanged(event)
        }
        lock.withLock { registration = (discovery, token) }
    }

    private func withdraw() {
        let current = lock.withLock { () -> (any ServiceDiscoveryService, Int)? in
            defer { registration = nil }
            return registration
        }
        if let (discovery, token) = current { discovery.unregister(token) }
    }

    private func registrationChanged(_ event: ServiceRegistrationEvent) {
        let change: ServiceRegistrationChange
        switch event {
        case .registered(let found):
            change = .add(.service(name: found.name, type: found.type, domain: found.domain, interface: nil))
        case .unregistered(let found):
            change = .remove(.service(name: found.name, type: found.type, domain: found.domain, interface: nil))
        case .failed(let code):
            withdraw()
            transition(to: .failed(.dns(code)))
            return
        }
        let (queue, handler) = lock.withLock { (startedQueue, registrationHandler) }
        if let queue, let handler { queue.async { handler(change) } }
    }

    private func closeSocket(_ socket: Int32) {
        #if canImport(Glibc)
        _ = Glibc.close(socket)
        #else
        _ = Android.close(socket)
        #endif
    }
}

/// `bind(2)`, which `NWListener`'s own `bind` would otherwise hide.
private func systemBind(_ fd: Int32, _ address: UnsafePointer<sockaddr>, _ length: socklen_t) -> Int32 {
    bind(fd, address, length)
}
