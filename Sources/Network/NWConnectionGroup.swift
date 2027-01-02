#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation
import UIKitPlatform

/// What a connection group is made of.
public protocol NWGroupDescriptor: AnyObject, Sendable {
    var members: [NWEndpoint] { get }
}

/// One or more IP multicast groups (with the port they're on) a connection group joins, on a UDP socket.
public class NWMulticastGroup: NWGroupDescriptor, @unchecked Sendable {
    private let lock = NSLock()
    private var groups: [NWEndpoint]
    private var source: NWEndpoint?
    private var unicastDisabled: Bool

    /// Throws `EINVAL` unless every address is an IP multicast address and port.
    public init(for groupAddresses: [NWEndpoint], from: NWEndpoint? = nil, disableUnicast: Bool = false) throws {
        guard !groupAddresses.isEmpty, groupAddresses.allSatisfy(Self.isMulticast) else { throw NWError.posix(.EINVAL) }
        groups = groupAddresses
        source = from
        unicastDisabled = disableUnicast
    }

    /// The C API's descriptor, which starts with one group.
    init(group: NWEndpoint) {
        groups = [group]
        unicastDisabled = false
    }

    static func isMulticast(_ endpoint: NWEndpoint) -> Bool {
        switch endpoint {
        case .hostPort(.ipv4(let address), _): address.isMulticast
        case .hostPort(.ipv6(let address), _): address.isMulticast
        default: false
        }
    }

    public var members: [NWEndpoint] { lock.withLock { groups } }

    /// Only datagrams from this sender are received (source-specific multicast).
    public final var sourceFilter: NWEndpoint? {
        get { lock.withLock { source } }
        set { lock.withLock { source = newValue } }
    }

    /// The group receives only what's sent to the multicast addresses, not to its port directly.
    public final var isUnicastDisabled: Bool {
        get { lock.withLock { unicastDisabled } }
        set { lock.withLock { unicastDisabled = newValue } }
    }

    func add(_ endpoint: NWEndpoint) -> Bool {
        guard Self.isMulticast(endpoint) else { return false }
        lock.withLock { if !groups.contains(endpoint) { groups.append(endpoint) } }
        return true
    }
}

/// UDP datagrams to and from multicast groups: what members send arrives at `setReceiveHandler`'s handler, and
/// `send` goes to the groups or to one member. The socket binds the groups' port with address reuse, so other
/// processes may join the same groups.
public final class NWConnectionGroup: CustomDebugStringConvertible, @unchecked Sendable {
    public enum State: Equatable, Sendable {
        case setup
        case waiting(NWError)
        case ready
        case failed(NWError)
        case cancelled
    }

    /// A datagram's place in the group: who sent it, and how to answer.
    public class Message: NWConnection.ContentContext, @unchecked Sendable {
        weak var group: NWConnectionGroup?
        var sender: NWEndpoint?
        var receiver: NWEndpoint?

        public static let `default` = Message(identifier: "Default Message")

        override public init(identifier: String, expiration: UInt64 = 0, priority: Double = 0.5, isFinal: Bool = false,
                             antecedent: NWConnection.ContentContext? = nil, metadata: [NWProtocolMetadata]? = []) {
            super.init(identifier: identifier, expiration: expiration, priority: priority, isFinal: isFinal,
                       antecedent: antecedent, metadata: metadata)
        }

        /// The message a C content context stands for.
        public init(nw: nw_content_context_t) {
            let box = NWCContentContext.unwrap(nw)
            super.init(identifier: box.identifier, expiration: box.expiration, priority: box.priority, isFinal: box.isFinal,
                       antecedent: box.antecedent?.context, metadata: box.metadata)
            if let message = box.received as? Message {
                group = message.group
                sender = message.sender
                receiver = message.receiver
            }
        }

        /// Who sent it.
        public var remoteEndpoint: NWEndpoint? { sender }
        /// The group's address and port it came to.
        public var localEndpoint: NWEndpoint? { receiver }

        public func metadata(definition: NWProtocolDefinition) -> NWProtocolMetadata? {
            protocolMetadata(definition: definition) ?? group?.metadata(definition: definition)
        }

        public var path: NWPath? { group?.currentPath }

        /// Sends `content` back to the sender alone.
        public func reply(content: Data?, message: NWConnectionGroup.Message = .default) {
            guard let group, let sender else { return }
            group.send(content: content, to: sender, message: message) { _ in }
        }

        /// A connection of its own to the sender.
        public func extractConnection() -> NWConnection? {
            guard let group, let sender else { return nil }
            return group.extract(connectionTo: sender)
        }
    }

    public final let descriptor: any NWGroupDescriptor
    public final let parameters: NWParameters

    private let lock = NSLock()
    private var currentState: State = .setup
    private var startedQueue: DispatchQueue?
    private var stateHandler: (@Sendable (State) -> Void)?
    private var receiveHandler: (@Sendable (Message, Data?, Bool) -> Void)?
    private var maximumMessage = Int.max
    private var rejectOversized = true
    private var connectionHandler: (@Sendable (NWConnection) -> Void)?
    private var socket: Int32 = -1
    private var boundPort: UInt16 = 0
    private var extracted: [ObjectIdentifier: NWConnection] = [:]
    private var keepAlive: NWConnectionGroup?
    private var path: NWPath?

    public init(with: any NWGroupDescriptor, using: NWParameters) {
        descriptor = with
        parameters = using
    }

    deinit { closeSocket() }

    public final var state: NWConnectionGroup.State { lock.withLock { currentState } }

    @preconcurrency
    public final var stateUpdateHandler: (@Sendable (_ state: NWConnectionGroup.State) -> Void)? {
        get { lock.withLock { stateHandler } }
        set { lock.withLock { stateHandler = newValue } }
    }

    /// Kept: only multiplexed groups (QUIC) get connections from the peer, which Android doesn't have.
    @preconcurrency
    public final var newConnectionHandler: (@Sendable (_ connection: NWConnection) -> Void)? {
        get { lock.withLock { connectionHandler } }
        set { lock.withLock { connectionHandler = newValue } }
    }

    public final var queue: DispatchQueue? { lock.withLock { startedQueue } }

    public final var debugDescription: String {
        "[group \(descriptor.members.map(\.debugDescription).joined(separator: ", "))] \(state)"
    }

    var currentPath: NWPath? { lock.withLock { path } }

    /// Messages that come later go to `handler`; datagrams over `maximumMessageSize` are dropped, or cut to it
    /// (and marked incomplete) when `rejectOversizedMessages` is false.
    @preconcurrency
    public final func setReceiveHandler(maximumMessageSize: Int = Int.max, rejectOversizedMessages: Bool = true,
                                        handler: (@Sendable (_ message: NWConnectionGroup.Message, _ content: Data?, _ isComplete: Bool) -> Void)?) {
        lock.withLock {
            receiveHandler = handler
            maximumMessage = maximumMessageSize
            rejectOversized = rejectOversizedMessages
        }
    }

    public final func metadata(definition: NWProtocolDefinition) -> NWProtocolMetadata? {
        if definition == NWProtocolUDP.definition { return NWProtocolUDP.Metadata() }
        if definition == NWProtocolIP.definition { return NWProtocolIP.Metadata() }
        return nil
    }

    private func transition(to next: State) {
        let (queue, handler) = lock.withLock { () -> (DispatchQueue?, (@Sendable (State) -> Void)?) in
            switch currentState {
            case .cancelled: return (nil, nil)
            case .failed: if next != .cancelled { return (nil, nil) }
            default: break
            }
            if currentState == next { return (nil, nil) }
            currentState = next
            return (startedQueue, stateHandler)
        }
        if let queue, let handler { queue.async { handler(next) } }
        if next == .cancelled || { if case .failed = next { return true } else { return false } }() {
            let kept = lock.withLock { () -> NWConnectionGroup? in
                defer { keepAlive = nil }
                return keepAlive
            }
            if let kept { (queue ?? .global()).async { withExtendedLifetime(kept) {} } }
        }
    }

    /// Opens the socket, joins the groups and starts receiving.
    public final func start(queue: DispatchQueue) {
        let begin = lock.withLock { () -> Bool in
            guard startedQueue == nil, currentState == .setup else { return false }
            startedQueue = queue
            keepAlive = self
            return true
        }
        guard begin else { return }
        Thread.detachNewThread { [self] in
            switch openSocket() {
            case .failure(let error):
                transition(to: .failed(error))
            case .success(let fd):
                let opened = lock.withLock { () -> Bool in
                    guard currentState == .setup else { return false }
                    socket = fd
                    return true
                }
                guard opened else { Self.close(fd); return }
                let snapshot = NetworkServices.connectivity?.currentPath() ?? InterfaceScan.snapshot()
                let base = NWPath(snapshot, required: nil, prohibited: [])
                lock.withLock {
                    path = NWPath(status: .satisfied, availableInterfaces: base.availableInterfaces, isExpensive: base.isExpensive,
                                  isConstrained: base.isConstrained, supportsIPv4: base.supportsIPv4, supportsIPv6: base.supportsIPv6,
                                  supportsDNS: base.supportsDNS, localEndpoint: Socket.address(of: fd, peer: false)?.endpoint)
                }
                transition(to: .ready)
                receiveLoop(fd)
            }
        }
    }

    private func openSocket() -> Result<Int32, NWError> {
        guard let multicast = descriptor as? NWMulticastGroup else { return .failure(.posix(.EOPNOTSUPP)) }
        let groups = multicast.members.compactMap { endpoint -> (NWEndpoint.Host, UInt16)? in
            guard case .hostPort(let host, let port) = endpoint else { return nil }
            return (host, port.rawValue)
        }
        guard let first = groups.first else { return .failure(.posix(.EINVAL)) }
        let wantsIPv6 = groups.contains { if case .ipv6 = $0.0 { return true } else { return false } }
        let family = wantsIPv6 ? AF_INET6 : AF_INET
        let fd: Int32
        switch Connector.makeSocket(family: family, datagram: true, parameters: parameters) {
        case .success(let made): fd = made
        case .failure(let error): return .failure(error)
        }
        Socket.setOption(fd, SOL_SOCKET, SO_REUSEADDR, 1)
        Socket.setOption(fd, SOL_SOCKET, SO_REUSEPORT, 1)
        // Bound to the group's address when only it may be received, else to any address.
        let bindHost: NWEndpoint.Host = multicast.isUnicastDisabled && groups.count == 1 ? first.0 : (family == AF_INET6 ? .ipv6(.any) : .ipv4(.any))
        var local = SocketAddress(host: bindHost, port: first.1)
        if family == AF_INET6, case .ipv4 = bindHost { local = SocketAddress(host: .ipv6(.any), port: first.1) }
        if local.withPointer({ bind(fd, $0, $1) }) != 0 {
            let error = NWError.posix(Socket.lastError)
            Self.close(fd)
            return .failure(error)
        }
        let interface = UInt32(parameters.requiredInterface?.index ?? 0)
        let source = multicast.sourceFilter.flatMap { endpoint -> SocketAddress? in
            guard case .hostPort(let host, _) = endpoint else { return nil }
            return SocketAddress(host: host, port: 0)
        }
        for (host, port) in groups {
            var group = SocketAddress(host: host, port: port)
            if family == AF_INET6, case .ipv4(let address) = host {
                // An IPv4 group on an IPv6 socket, as an IPv4-mapped address.
                group = SocketAddress(host: .ipv6(IPv6Address(Data(repeating: 0, count: 10) + Data([0xFF, 0xFF]) + address.rawValue)!), port: port)
            }
            if let error = Self.join(fd, group: group, source: source, interface: interface, family: family) {
                Self.close(fd)
                return .failure(error)
            }
        }
        return .success(fd)
    }

    // MCAST_JOIN_GROUP and MCAST_JOIN_SOURCE_GROUP, the same on Linux and Android, with `group_req` and
    // `group_source_req` laid out by hand: an interface index, then socket addresses at 8-byte boundaries.
    private static let joinGroup: Int32 = 42
    private static let joinSourceGroup: Int32 = 46

    private static func join(_ fd: Int32, group: SocketAddress, source: SocketAddress?, interface: UInt32, family: Int32) -> NWError? {
        let storageSize = MemoryLayout<sockaddr_storage>.size
        let offset = 8
        var request = [UInt8](repeating: 0, count: offset + storageSize * (source == nil ? 1 : 2))
        withUnsafeBytes(of: interface) { request.replaceSubrange(0..<4, with: $0) }
        withUnsafeBytes(of: group.storage) { request.replaceSubrange(offset..<(offset + storageSize), with: $0) }
        if let source {
            var matched = source
            if family == AF_INET6, source.family == AF_INET, case .ipv4(let address) = source.host {
                matched = SocketAddress(host: .ipv6(IPv6Address(Data(repeating: 0, count: 10) + Data([0xFF, 0xFF]) + address.rawValue)!), port: 0)
            }
            withUnsafeBytes(of: matched.storage) { request.replaceSubrange((offset + storageSize)..<(offset + 2 * storageSize), with: $0) }
        }
        let level = family == AF_INET6 ? Int32(IPPROTO_IPV6) : Int32(IPPROTO_IP)
        let result = request.withUnsafeBytes {
            setsockopt(fd, level, source == nil ? joinGroup : joinSourceGroup, $0.baseAddress, socklen_t($0.count))
        }
        return result == 0 ? nil : .posix(Socket.lastError)
    }

    private func receiveLoop(_ fd: Int32) {
        var buffer = [UInt8](repeating: 0, count: 65_536)
        let local = Socket.address(of: fd, peer: false)?.endpoint
        while true {
            var storage = sockaddr_storage()
            var length = socklen_t(MemoryLayout<sockaddr_storage>.size)
            let count = buffer.withUnsafeMutableBytes { bytes in
                withUnsafeMutablePointer(to: &storage) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(fd, bytes.baseAddress, bytes.count, 0, $0, &length) }
                }
            }
            if count < 0 {
                if errno == EINTR { continue }
                let error = NWError.posix(Socket.lastError)
                if state == .ready { transition(to: .failed(error)) }
                return
            }
            if state != .ready { return }
            let (handler, queue, maximum, reject) = lock.withLock { (receiveHandler, startedQueue, maximumMessage, rejectOversized) }
            guard let handler, let queue else { continue }
            var data = Data(buffer[0..<count])
            var complete = true
            if data.count > maximum {
                if reject { continue }
                data = Data(data.prefix(maximum))
                complete = false
            }
            let message = Message(identifier: "Message", metadata: [NWProtocolUDP.Metadata(), NWProtocolIP.Metadata()])
            message.group = self
            message.sender = SocketAddress(storage: storage, length: length).endpoint
            message.receiver = local
            let (delivered, isComplete) = (data, complete)
            queue.async { handler(message, delivered, isComplete) }
        }
    }

    /// Sends one datagram to `to`, or to every group when nil. The completion runs on the group's queue.
    @preconcurrency
    public final func send(content: Data?, to: NWEndpoint? = nil, message: NWConnectionGroup.Message = .default,
                           completion: @escaping (_ error: NWError?) -> Void) {
        let (fd, queue) = lock.withLock { (socket, startedQueue) }
        let done = UncheckedCompletion(completion)
        let finish: @Sendable (NWError?) -> Void = { error in (queue ?? .global()).async { done.run(error) } }
        guard fd >= 0, state == .ready else {
            finish(state == .cancelled ? .posix(.ECANCELED) : .posix(.ENOTCONN))
            return
        }
        let targets = to.map { [$0] } ?? descriptor.members
        let family = Socket.address(of: fd, peer: false)?.family ?? AF_INET
        let bytes = content ?? Data()
        var failure: NWError?
        for target in targets {
            guard case .hostPort(let host, let port) = target else { failure = .posix(.EINVAL); continue }
            var address = SocketAddress(host: host, port: port.rawValue)
            if family == AF_INET6, case .ipv4(let v4) = host {
                address = SocketAddress(host: .ipv6(IPv6Address(Data(repeating: 0, count: 10) + Data([0xFF, 0xFF]) + v4.rawValue)!), port: port.rawValue)
            }
            let sent = bytes.withUnsafeBytes { raw in
                address.withPointer { sendto(fd, raw.baseAddress ?? Socket.emptyBytes, raw.count, Int32(MSG_NOSIGNAL), $0, $1) }
            }
            if sent < 0 { failure = .posix(Socket.lastError) }
        }
        finish(failure)
    }

    /// A UDP connection of its own to one member (the first group when nil), from the group's port.
    public final func extract(connectionTo: NWEndpoint? = nil, using: NWProtocolOptions? = nil) -> NWConnection? {
        guard let (endpoint, connectionParameters) = extractionTarget(connectionTo, using: using) else { return nil }
        let connection = NWConnection(to: endpoint, using: connectionParameters)
        track(connection)
        return connection
    }

    func extractionTarget(_ to: NWEndpoint?, using: NWProtocolOptions?) -> (NWEndpoint, NWParameters)? {
        guard state == .ready || state == .setup, let target = to ?? descriptor.members.first else { return nil }
        let copied = parameters.copy()
        copied.allowLocalEndpointReuse = true
        if let port = lock.withLock({ socket >= 0 ? Socket.address(of: socket, peer: false)?.port : nil }) ?? descriptor.members.first.flatMap({
            if case .hostPort(_, let port) = $0 { return port.rawValue } else { return nil }
        }) {
            let isV6: Bool = { if case .hostPort(.ipv6, _) = target { return true } else { return false } }()
            copied.requiredLocalEndpoint = .hostPort(host: isV6 ? .ipv6(.any) : .ipv4(.any), port: NWEndpoint.Port(rawValue: port)!)
        }
        if let using { copied.defaultProtocolStack.applicationProtocols.insert(using, at: 0) }
        return (target, copied)
    }

    func track(_ connection: NWConnection) {
        lock.withLock { extracted[ObjectIdentifier(connection)] = connection }
    }

    /// Takes back a connection `extract` made: it's cancelled, and the group carries its traffic again.
    public final func reinsert(connection: NWConnection) -> Bool {
        let found = lock.withLock { extracted.removeValue(forKey: ObjectIdentifier(connection)) }
        guard let found else { return false }
        found.cancel()
        return true
    }

    /// Leaves the groups and closes the socket.
    public final func cancel() {
        let connections = lock.withLock { () -> [NWConnection] in
            defer { extracted = [:] }
            return Array(extracted.values)
        }
        for connection in connections { connection.cancel() }
        transition(to: .cancelled)
        closeSocket()
    }

    private func closeSocket() {
        let fd = lock.withLock { () -> Int32 in
            defer { socket = -1 }
            return socket
        }
        if fd >= 0 {
            _ = shutdown(fd, Int32(SHUT_RDWR))
            Self.close(fd)
        }
    }

    private static func close(_ fd: Int32) {
        #if canImport(Glibc)
        _ = Glibc.close(fd)
        #else
        _ = Android.close(fd)
        #endif
    }
}

/// A completion that's called on the group's queue though it isn't `Sendable`.
struct UncheckedCompletion: @unchecked Sendable {
    let run: (NWError?) -> Void
    init(_ run: @escaping (NWError?) -> Void) { self.run = run }
}

extension NWConnection {
    /// A connection to the member that sent `message`, from its group's port.
    public convenience init?(message: NWConnectionGroup.Message) {
        guard let group = message.group, let sender = message.sender,
              let (endpoint, parameters) = group.extractionTarget(sender, using: nil) else { return nil }
        self.init(to: endpoint, using: parameters)
        group.track(self)
    }

    /// A connection to one member of `from` (its first group when `to` is nil), from the group's port.
    public convenience init?(from: NWConnectionGroup, to: NWEndpoint? = nil, using: NWProtocolOptions? = nil) {
        guard let (endpoint, parameters) = from.extractionTarget(to, using: using) else { return nil }
        self.init(to: endpoint, using: parameters)
        from.track(self)
    }
}
