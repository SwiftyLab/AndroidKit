import Dispatch
import Foundation

// The structured-concurrency API: `NetworkConnection` and `NetworkListener` over `NWConnection` and `NWListener`,
// with sends and receives as async calls.

/// A connection's (or a listener's) events, given to its handlers one at a time, in order.
final class NetworkEvents<Event: Sendable>: @unchecked Sendable {
    private let continuation: AsyncStream<Event>.Continuation

    init(_ deliver: @escaping @Sendable (Event) async -> Void) {
        let (stream, continuation) = AsyncStream<Event>.makeStream()
        self.continuation = continuation
        Task {
            for await event in stream { await deliver(event) }
        }
    }

    func send(_ event: Event) { continuation.yield(event) }

    func finish() { continuation.finish() }

    deinit { continuation.finish() }
}

/// Where a `Connectable` value connects to. Endpoints of other modules (a browser's results) conform.
protocol NetworkConnectableEndpoint {
    var connectableEndpoint: NWEndpoint { get }
}

public class NetworkChannel<ApplicationProtocol>: CustomDebugStringConvertible, @unchecked Sendable where ApplicationProtocol: NetworkProtocolOptions {
    public enum State: Equatable, Sendable {
        case setup
        case waiting(NWError)
        case preparing
        case ready
        case failed(NWError)
        case cancelled

        public static func == (lhs: State, rhs: State) -> Bool {
            switch (lhs, rhs) {
            case (.setup, .setup), (.preparing, .preparing), (.ready, .ready), (.cancelled, .cancelled): true
            case (.waiting(let a), .waiting(let b)), (.failed(let a), .failed(let b)): a == b
            default: false
            }
        }

        init(_ state: NWConnection.State) {
            switch state {
            case .setup: self = .setup
            case .waiting(let error): self = .waiting(error)
            case .preparing: self = .preparing
            case .ready: self = .ready
            case .failed(let error): self = .failed(error)
            case .cancelled: self = .cancelled
            }
        }
    }

    enum Event: Sendable {
        case state(State)
        case path(NWPath)
        case viability(Bool)
        case betterPath(Bool)
    }

    typealias Handler<Value> = @isolated(any) @Sendable (NetworkChannel<ApplicationProtocol>, Value) async -> Void

    let connection: NWConnection
    /// Why the channel can't connect at all (a `Connectable` it can't use), if it can't.
    let unusable: NWError?
    public let id = UUID().uuidString
    private let queue = DispatchQueue(label: "Network.NetworkConnection")
    private let lock = NSLock()
    private var started = false
    private var waiters: [CheckedContinuation<Void, any Error>] = []
    private var stateHandler: Handler<State>?
    private var pathHandler: Handler<NWPath>?
    private var viabilityHandler: Handler<Bool>?
    private var betterPathHandler: Handler<Bool>?
    private var transferReport: NWConnection.PendingDataTransferReport?
    private var events: NetworkEvents<Event>?

    init(connection: NWConnection, unusable: NWError? = nil) {
        self.connection = connection
        self.unusable = unusable
        let events = NetworkEvents<Event> { [weak self] event in await self?.deliver(event) }
        self.events = events
        connection.stateUpdateHandler = { [weak self] state in
            events.send(.state(State(state)))
            self?.resumeWaiters(state)
            if case .cancelled = state { events.finish() }
        }
        connection.pathUpdateHandler = { events.send(.path($0)) }
        connection.viabilityUpdateHandler = { events.send(.viability($0)) }
        connection.betterPathUpdateHandler = { events.send(.betterPath($0)) }
    }

    deinit {
        events?.finish()
        connection.cancel()
    }

    private func deliver(_ event: Event) async {
        let handlers = lock.withLock { (stateHandler, pathHandler, viabilityHandler, betterPathHandler) }
        switch event {
        case .state(let state): await handlers.0?(self, state)
        case .path(let path): await handlers.1?(self, path)
        case .viability(let viable): await handlers.2?(self, viable)
        case .betterPath(let better): await handlers.3?(self, better)
        }
    }

    func setStateHandler(_ handler: Handler<State>?) { lock.withLock { stateHandler = handler } }
    func setPathHandler(_ handler: Handler<NWPath>?) { lock.withLock { pathHandler = handler } }
    func setViabilityHandler(_ handler: Handler<Bool>?) { lock.withLock { viabilityHandler = handler } }
    func setBetterPathHandler(_ handler: Handler<Bool>?) { lock.withLock { betterPathHandler = handler } }

    /// Starts the connection the first time it's used.
    func startIfNeeded() {
        let start = lock.withLock { () -> Bool in
            defer { started = true }
            return !started
        }
        guard start else { return }
        if let unusable {
            // Nothing to connect to: the connection fails without trying.
            events?.send(.state(.failed(unusable)))
            resumeWaiters(.failed(unusable))
            return
        }
        connection.start(queue: queue)
        let report = connection.startDataTransferReport()
        lock.withLock { transferReport = report }
    }

    private func resumeWaiters(_ state: NWConnection.State) {
        let result: Result<Void, any Error>
        switch state {
        case .ready: result = .success(())
        case .failed(let error): result = .failure(error)
        case .cancelled: result = .failure(NWError.posix(.ECANCELED))
        default: return
        }
        let waiting = lock.withLock { () -> [CheckedContinuation<Void, any Error>] in
            defer { waiters = [] }
            return waiters
        }
        for waiter in waiting { waiter.resume(with: result) }
    }

    /// Waits until the connection is ready; throws when it fails or is cancelled first.
    func waitUntilReady() async throws {
        startIfNeeded()
        if let unusable { throw unusable }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            let current = lock.withLock { () -> NWConnection.State? in
                let state = connection.state
                switch state {
                case .ready, .failed, .cancelled: return state
                default:
                    waiters.append(continuation)
                    return nil
                }
            }
            switch current {
            case .ready?: continuation.resume()
            case .failed(let error)?: continuation.resume(throwing: error)
            case .cancelled?: continuation.resume(throwing: NWError.posix(.ECANCELED))
            default: break
            }
        }
    }

    func cancel() {
        connection.cancel()
    }

    // MARK: Sending and receiving

    func send(_ content: Data?, context: NWConnection.ContentContext, isComplete: Bool = true) async throws {
        startIfNeeded()
        if let unusable { throw unusable }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            connection.send(content: content, contentContext: context, isComplete: isComplete, completion: .contentProcessed { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            })
        }
    }

    func sendIdempotent(_ content: Data?, context: NWConnection.ContentContext, isComplete: Bool = true) {
        startIfNeeded()
        guard unusable == nil else { return }
        connection.send(content: content, contentContext: context, isComplete: isComplete, completion: .idempotent)
    }

    func receiveBytes(atLeast minimum: Int, atMost maximum: Int) async throws -> NetworkReceived {
        startIfNeeded()
        if let unusable { throw unusable }
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<NetworkReceived, any Error>) in
            connection.receive(minimumIncompleteLength: minimum, maximumLength: maximum) { data, context, isComplete, error in
                if let error { continuation.resume(throwing: error) } else {
                    continuation.resume(returning: NetworkReceived(data: data, context: context, isComplete: isComplete))
                }
            }
        }
    }

    /// The next whole message; throws `NWError.posix(.ENODATA)` once the peer has ended.
    func receiveWholeMessage() async throws -> NetworkReceived {
        startIfNeeded()
        if let unusable { throw unusable }
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<NetworkReceived, any Error>) in
            connection.receiveMessage { data, context, isComplete, error in
                if let error { continuation.resume(throwing: error) } else if data == nil, isComplete {
                    continuation.resume(throwing: NWError.posix(.ENODATA))
                } else {
                    continuation.resume(returning: NetworkReceived(data: data, context: context, isComplete: isComplete))
                }
            }
        }
    }

    static func context(isFinal: Bool = false, _ metadata: [NWProtocolMetadata]) -> NWConnection.ContentContext {
        NWConnection.ContentContext(identifier: "NetworkChannel", isFinal: isFinal, metadata: metadata)
    }

    // MARK: Values

    public var state: NetworkChannel<ApplicationProtocol>.State {
        if let unusable, lock.withLock({ started }) { return .failed(unusable) }
        return State(connection.state)
    }

    public var maximumDatagramSize: Int { connection.maximumDatagramSize }

    public var parameters: NWParameters { connection.parameters }

    public func metadata(definition: NWProtocolDefinition) -> NWProtocolMetadata? { connection.metadata(definition: definition) }

    public var debugDescription: String { "\(Self.self) \(id) to \(connection.endpoint)" }

    /// How the connection was made; waits until it's ready.
    public func establishmentReport() async throws -> NWConnection.EstablishmentReport {
        try await waitUntilReady()
        let report = await withCheckedContinuation { (continuation: CheckedContinuation<NWConnection.EstablishmentReport?, Never>) in
            connection.requestEstablishmentReport(queue: queue) { continuation.resume(returning: $0) }
        }
        guard let report else { throw NWError.posix(.ENOTCONN) }
        return report
    }

    /// What the connection has sent and received since it started.
    public func dataTransferReport() async throws -> NWConnection.DataTransferReport {
        startIfNeeded()
        if let unusable { throw unusable }
        guard let pending = lock.withLock({ transferReport }) else { throw NWError.posix(.ENOTCONN) }
        return await withCheckedContinuation { (continuation: CheckedContinuation<NWConnection.DataTransferReport, Never>) in
            pending.collect(queue: queue) { continuation.resume(returning: $0) }
        }
    }

    public static func == (lhs: NetworkChannel, rhs: NetworkChannel) -> Bool { lhs === rhs }

    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

extension NetworkChannel: Identifiable, Hashable {
    public typealias ID = String
}

// MARK: Streams

extension NetworkChannel where ApplicationProtocol: StreamProtocol {
    public func send<Content>(_ content: Content, endOfStream: Bool = false,
                              @ProtocolMetadataBuilder metadata builder: () -> [NWProtocolMetadata] = { [] }) async throws where Content: DataProtocol {
        try await send(Data(content), context: Self.context(isFinal: endOfStream, builder()))
    }

    public func send<Value>(_ value: Value, endOfStream: Bool = false,
                            @ProtocolMetadataBuilder metadata builder: () -> [NWProtocolMetadata] = { [] }) async throws where Value: NetworkFixedWidthInteger {
        try await send(withUnsafeBytes(of: value.bigEndian) { Data($0) }, context: Self.context(isFinal: endOfStream, builder()))
    }

    public func sendIdempotent<Content>(_ content: Content, endOfStream: Bool = false,
                                        @ProtocolMetadataBuilder metadata builder: () -> [NWProtocolMetadata] = { [] }) where Content: DataProtocol {
        sendIdempotent(Data(content), context: Self.context(isFinal: endOfStream, builder()))
    }

    public func sendIdempotent<Value>(_ value: Value, endOfStream: Bool = false,
                                      @ProtocolMetadataBuilder metadata builder: () -> [NWProtocolMetadata] = { [] }) where Value: NetworkFixedWidthInteger {
        sendIdempotent(withUnsafeBytes(of: value.bigEndian) { Data($0) }, context: Self.context(isFinal: endOfStream, builder()))
    }

    /// Between `atLeast` and `atMost` bytes; at the end of the stream, what's left (perhaps nothing) with
    /// `endOfStream` set.
    public func receive(atLeast: Int = 1, atMost: Int) async throws -> ApplicationProtocol.Message<Data> {
        let received = try await receiveBytes(atLeast: atLeast, atMost: atMost)
        return (received.data ?? Data(), NetworkStack.metadata(ApplicationProtocol.self, received))
    }

    public func receive(exactly: Int) async throws -> ApplicationProtocol.Message<Data> {
        let received = try await receiveBytes(atLeast: exactly, atMost: exactly)
        let data = received.data ?? Data()
        if data.count < exactly { throw NWError.posix(.ENODATA) }
        return (data, NetworkStack.metadata(ApplicationProtocol.self, received))
    }

    /// A big-endian integer.
    public func receive<Value>(as type: Value.Type) async throws -> ApplicationProtocol.Message<Value> where Value: NetworkFixedWidthInteger {
        let (data, metadata) = try await receive(exactly: MemoryLayout<Value>.size)
        var value = Value.zero
        withUnsafeMutableBytes(of: &value) { $0.copyBytes(from: data) }
        return (Value(bigEndian: value), metadata)
    }
}

// MARK: Messages

extension NetworkChannel where ApplicationProtocol: DatagramProtocol {
    public func send<Content>(_ content: Content, @ProtocolMetadataBuilder metadata builder: () -> [NWProtocolMetadata] = { [] }) async throws
    where Content: DataProtocol {
        try await send(Data(content), context: Self.context(builder()))
    }

    public func receive() async throws -> ApplicationProtocol.Message<Data> {
        let received = try await receiveWholeMessage()
        return (received.data ?? Data(), NetworkStack.metadata(ApplicationProtocol.self, received))
    }
}

extension NetworkChannel where ApplicationProtocol: MessageProtocol {
    /// Each message as it comes; the sequence ends when the peer does and throws when the connection fails.
    public var messages: AsyncThrowingStream<ApplicationProtocol.Message<ApplicationProtocol.ContentType>, any Error> {
        AsyncThrowingStream(unfolding: { [self] in
            do {
                let received = try await receiveWholeMessage()
                return (try content(of: received), NetworkStack.metadata(ApplicationProtocol.self, received))
            } catch NWError.posix(.ENODATA) {
                return nil
            }
        })
    }

    func content(of received: NetworkReceived) throws -> ApplicationProtocol.ContentType {
        let data = received.data ?? Data()
        if let decoding = ApplicationProtocol.self as? any NetworkContentDecoding.Type,
           let value = try decoding.decodeContent(data) as? ApplicationProtocol.ContentType {
            return value
        }
        guard let value = data as? ApplicationProtocol.ContentType else { throw NWError.posix(.EPROTOTYPE) }
        return value
    }
}

/// A message protocol whose content isn't `Data`: the coder's.
protocol NetworkContentDecoding {
    static func decodeContent(_ data: Data) throws -> Any
}

extension Coder: NetworkContentDecoding {
    static func decodeContent(_ data: Data) throws -> Any { try CoderType().makeDecoder().decode(Receiving.self, from: data) }
}

extension NetworkChannel where ApplicationProtocol == WebSocket {
    private static func socketContext(_ opcode: NWProtocolWebSocket.Opcode, _ other: [NWProtocolMetadata]) -> NWConnection.ContentContext {
        context([NWProtocolWebSocket.Metadata(opcode: opcode)] + other)
    }

    public func send(_ content: String, @ProtocolMetadataBuilder metadata builder: () -> [NWProtocolMetadata] = { [] }) async throws {
        try await send(Data(content.utf8), context: Self.socketContext(.text, builder()))
    }

    public func sendIdempotent(_ content: String, @ProtocolMetadataBuilder metadata builder: () -> [NWProtocolMetadata] = { [] }) {
        sendIdempotent(Data(content.utf8), context: Self.socketContext(.text, builder()))
    }

    public func send<Content>(_ content: Content, @ProtocolMetadataBuilder metadata builder: () -> [NWProtocolMetadata] = { [] }) async throws
    where Content: DataProtocol {
        try await send(Data(content), context: Self.socketContext(.binary, builder()))
    }

    public func sendIdempotent<Content>(_ content: Content, @ProtocolMetadataBuilder metadata builder: () -> [NWProtocolMetadata] = { [] })
    where Content: DataProtocol {
        sendIdempotent(Data(content), context: Self.socketContext(.binary, builder()))
    }

    /// Sends a text message in parts: they're gathered and sent as one message when the last comes.
    public func startSend(_ content: String, @ProtocolMetadataBuilder metadata builder: () -> [NWProtocolMetadata] = { [] },
                          handler: (_ send: (_ content: String, _ isComplete: Bool) async throws -> Void) async throws -> Void) async throws {
        var gathered = content
        var sent = false
        let other = builder()
        try await handler { part, isComplete in
            guard !sent else { throw NWError.posix(.EALREADY) }
            gathered += part
            if isComplete {
                sent = true
                try await self.send(Data(gathered.utf8), context: Self.socketContext(.text, other))
            }
        }
        if !sent { try await send(Data(gathered.utf8), context: Self.socketContext(.text, other)) }
    }

    /// Sends a binary message in parts: they're gathered and sent as one message when the last comes.
    public func startSend<Content>(_ content: Content, @ProtocolMetadataBuilder metadata builder: () -> [NWProtocolMetadata] = { [] },
                                   handler: (_ send: (_ content: Content, _ isComplete: Bool) async throws -> Void) async throws -> Void) async throws
    where Content: DataProtocol {
        var gathered = Data(content)
        var sent = false
        let other = builder()
        try await handler { part, isComplete in
            guard !sent else { throw NWError.posix(.EALREADY) }
            gathered.append(contentsOf: part)
            if isComplete {
                sent = true
                try await self.send(gathered, context: Self.socketContext(.binary, other))
            }
        }
        if !sent { try await send(gathered, context: Self.socketContext(.binary, other)) }
    }

    public func ping<Content>(_ content: Content? = nil, @ProtocolMetadataBuilder metadata builder: () -> [NWProtocolMetadata] = { [] }) async throws
    where Content: DataProtocol {
        let ping = NWProtocolWebSocket.Metadata(opcode: .ping)
        let other = builder()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            ping.setPongHandler(DispatchQueue.global()) { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
            sendIdempotent(content.map { Data($0) } ?? Data(), context: Self.context([ping] + other))
        }
    }

    public func pong<Content>(_ content: Content? = nil, @ProtocolMetadataBuilder metadata builder: () -> [NWProtocolMetadata] = { [] }) async throws
    where Content: DataProtocol {
        try await send(content.map { Data($0) } ?? Data(), context: Self.socketContext(.pong, builder()))
    }

    public func close(code: NWProtocolWebSocket.CloseCode = .protocolCode(.normalClosure), reason: String? = nil,
                      @ProtocolMetadataBuilder metadata builder: () -> [NWProtocolMetadata] = { [] }) async throws {
        let close = NWProtocolWebSocket.Metadata(opcode: .close)
        close.closeCode = code
        try await send(Data((reason ?? "").utf8), context: Self.context([close] + builder()))
    }

    public func receive() async throws -> ApplicationProtocol.Message<Data> {
        let received = try await receiveWholeMessage()
        return (received.data ?? Data(), NetworkStack.metadata(ApplicationProtocol.self, received))
    }

    /// Reads the next message in parts: `receive` gives between `atLeast` and `atMost` bytes of it at a time.
    public func startReceive(_ handler: (_ receive: (_ atLeast: Int, _ atMost: Int) async throws -> ApplicationProtocol.Message<Data>) async throws -> Void) async throws {
        let received = try await receiveWholeMessage()
        var rest = received.data ?? Data()
        try await handler { atLeast, atMost in
            let count = min(rest.count, max(atMost, 0))
            if count < min(atLeast, rest.count) { throw NWError.posix(.EINVAL) }
            let part = Data(rest.prefix(count))
            rest.removeFirst(count)
            let partial = NetworkReceived(data: part, context: received.context, isComplete: rest.isEmpty && received.isComplete)
            return (part, NetworkStack.metadata(ApplicationProtocol.self, partial))
        }
    }
}

extension NetworkChannel where ApplicationProtocol == TLV {
    private static func tlvContext(type: Int, lastMessage: Bool, _ other: [NWProtocolMetadata]) -> NWConnection.ContentContext {
        let message = NWProtocolFramer.Message(definition: TLVFramer.definition)
        message[HeaderFramer.typeKey] = type
        return context(isFinal: lastMessage, [message] + other)
    }

    public func send<Content>(_ content: Content, type: Int, lastMessage: Bool = false,
                              @ProtocolMetadataBuilder metadata builder: () -> [NWProtocolMetadata] = { [] }) async throws where Content: DataProtocol {
        try await send(Data(content), context: Self.tlvContext(type: type, lastMessage: lastMessage, builder()))
    }

    public func sendIdempotent<Content>(_ content: Content, type: Int, lastMessage: Bool = false,
                                        @ProtocolMetadataBuilder metadata builder: () -> [NWProtocolMetadata] = { [] }) where Content: DataProtocol {
        sendIdempotent(Data(content), context: Self.tlvContext(type: type, lastMessage: lastMessage, builder()))
    }

    public func receive() async throws -> ApplicationProtocol.Message<Data> {
        let received = try await receiveWholeMessage()
        return (received.data ?? Data(), NetworkStack.metadata(ApplicationProtocol.self, received))
    }
}

extension NetworkChannel {
    public func send<Sending, Receiving, CoderType>(_ content: Sending, @ProtocolMetadataBuilder metadata builder: () -> [NWProtocolMetadata] = { [] }) async throws
    where ApplicationProtocol == Coder<Sending, Receiving, CoderType>, Sending: Encodable, Receiving: Decodable, CoderType: NetworkCoder {
        let data = try CoderType().makeEncoder().encode(content)
        try await send(data, context: Self.context(builder()))
    }

    public func receive<Sending, Receiving, CoderType>() async throws -> ApplicationProtocol.Message<Receiving>
    where ApplicationProtocol == Coder<Sending, Receiving, CoderType>, Sending: Encodable, Receiving: Decodable, CoderType: NetworkCoder {
        let received = try await receiveWholeMessage()
        let value = try CoderType().makeDecoder().decode(Receiving.self, from: received.data ?? Data())
        return (value, NetworkStack.metadata(ApplicationProtocol.self, received))
    }

    public func send<T>(_ content: Data, lastMessage: Bool = false, metadata: NWProtocolFramer.Message? = nil,
                        @ProtocolMetadataBuilder other builder: () -> [NWProtocolMetadata] = { [] }) async throws
    where ApplicationProtocol == Framer<T>, T: FramerProtocol {
        let message = metadata ?? NWProtocolFramer.Message(definition: T.definition)
        try await send(content, context: Self.context(isFinal: lastMessage, [message] + builder()))
    }

    public func receive<T>() async throws -> ApplicationProtocol.Message<Data> where ApplicationProtocol == Framer<T>, T: FramerProtocol {
        let received = try await receiveWholeMessage()
        return (received.data ?? Data(), NetworkStack.metadata(ApplicationProtocol.self, received))
    }
}

// MARK: Connections

public final class NetworkConnection<ApplicationProtocol>: NetworkChannel<ApplicationProtocol>, @unchecked Sendable where ApplicationProtocol: NetworkProtocolOptions {
    init(to endpoint: NWEndpoint, parameters: NWParameters) {
        super.init(connection: NWConnection(to: endpoint, using: parameters))
    }

    init(to provider: any Connectable, parameters: NWParameters) {
        if let endpoint = (provider as? any NetworkConnectableEndpoint)?.connectableEndpoint {
            super.init(connection: NWConnection(to: endpoint, using: parameters))
        } else {
            super.init(connection: NWConnection(to: .unix(path: ""), using: parameters), unusable: .posix(.EAFNOSUPPORT))
        }
    }

    /// A connection a listener accepted.
    init(accepted connection: NWConnection) {
        super.init(connection: connection)
    }

    public final var currentPath: NWPath? { connection.currentPath }
    public final var localEndpoint: NWEndpoint? { connection.currentPath?.localEndpoint }
    public final var remoteEndpoint: NWEndpoint? { connection.currentPath?.remoteEndpoint ?? connection.endpoint }

    /// Gives up on the address being tried and goes on to the next.
    public final func tryNextEndpoint() { connection.cancelCurrentEndpoint() }

    @discardableResult
    public final func onStateUpdate(_ handler: @escaping @isolated(any) @Sendable (_ connection: NetworkConnection<ApplicationProtocol>, _ state: NetworkChannel<ApplicationProtocol>.State) -> Void) -> Self {
        setStateHandler { channel, state in await handler(channel as! NetworkConnection<ApplicationProtocol>, state) }
        return self
    }

    func pathHandlers(_ path: (@isolated(any) @Sendable (NetworkConnection<ApplicationProtocol>, NWPath) -> Void)? = nil,
                      viability: (@isolated(any) @Sendable (NetworkConnection<ApplicationProtocol>, Bool) -> Void)? = nil,
                      betterPath: (@isolated(any) @Sendable (NetworkConnection<ApplicationProtocol>, Bool) -> Void)? = nil) -> Self {
        if let path { setPathHandler { channel, value in await path(channel as! NetworkConnection<ApplicationProtocol>, value) } }
        if let viability { setViabilityHandler { channel, value in await viability(channel as! NetworkConnection<ApplicationProtocol>, value) } }
        if let betterPath { setBetterPathHandler { channel, value in await betterPath(channel as! NetworkConnection<ApplicationProtocol>, value) } }
        return self
    }
}

extension NetworkConnection where ApplicationProtocol: OneToOneProtocol {
    public convenience init(to endpoint: NWEndpoint, @ProtocolStackBuilder<ApplicationProtocol> using builder: () -> ApplicationProtocol) {
        self.init(to: endpoint, parameters: NetworkStack.parameters([builder()]))
    }

    public convenience init(to provider: any Connectable, @ProtocolStackBuilder<ApplicationProtocol> using builder: () -> ApplicationProtocol) {
        self.init(to: provider, parameters: NetworkStack.parameters([builder()]))
    }

    public convenience init(to endpoint: NWEndpoint, using builder: NWParametersBuilder<ApplicationProtocol>) {
        self.init(to: endpoint, parameters: builder.parameters.copy())
    }

    public convenience init(to provider: any Connectable, using builder: NWParametersBuilder<ApplicationProtocol>) {
        self.init(to: provider, parameters: builder.parameters.copy())
    }

    @discardableResult
    public final func onPathUpdate(_ handler: @escaping @isolated(any) @Sendable (_ connection: NetworkConnection<ApplicationProtocol>, _ newPath: NWPath) -> Void) -> Self {
        pathHandlers(handler)
    }

    @discardableResult
    public final func onViabilityUpdate(_ handler: @escaping @isolated(any) @Sendable (_ connection: NetworkConnection<ApplicationProtocol>, _ newViable: Bool) -> Void) -> Self {
        pathHandlers(viability: handler)
    }

    @discardableResult
    public final func onBetterPathUpdate(_ handler: @escaping @isolated(any) @Sendable (_ connection: NetworkConnection<ApplicationProtocol>, _ newValue: Bool) -> Void) -> Self {
        pathHandlers(betterPath: handler)
    }
}

extension NetworkConnection where ApplicationProtocol: MultiplexProtocol {
    public convenience init(to endpoint: NWEndpoint, @ProtocolStackBuilder<ApplicationProtocol> using builder: () -> ApplicationProtocol) {
        self.init(to: endpoint, parameters: NetworkStack.parameters([builder()]))
    }

    public convenience init(to provider: any Connectable, @ProtocolStackBuilder<ApplicationProtocol> using builder: () -> ApplicationProtocol) {
        self.init(to: provider, parameters: NetworkStack.parameters([builder()]))
    }

    public convenience init(to endpoint: NWEndpoint, using builder: NWParametersBuilder<ApplicationProtocol>) {
        self.init(to: endpoint, parameters: builder.parameters.copy())
    }

    public convenience init(to provider: any Connectable, using builder: NWParametersBuilder<ApplicationProtocol>) {
        self.init(to: provider, parameters: builder.parameters.copy())
    }

    /// Starts the connection now rather than at its first use.
    public final func start() -> Self {
        startIfNeeded()
        return self
    }

    @discardableResult
    public final func onPathUpdate(_ handler: @escaping @isolated(any) @Sendable (_ connection: NetworkConnection<ApplicationProtocol>, _ newPath: NWPath) -> Void) -> Self {
        pathHandlers(handler)
    }

    @discardableResult
    public final func onViabilityUpdate(_ handler: @escaping @isolated(any) @Sendable (_ connection: NetworkConnection<ApplicationProtocol>, _ newViable: Bool) -> Void) -> Self {
        pathHandlers(viability: handler)
    }

    @discardableResult
    public final func onBetterPathUpdate(_ handler: @escaping @isolated(any) @Sendable (_ connection: NetworkConnection<ApplicationProtocol>, _ newValue: Bool) -> Void) -> Self {
        pathHandlers(betterPath: handler)
    }
}

/// Runs `handler` with a connection to `endpoint`, and cancels the connection when it returns or throws.
public func withNetworkConnection<ApplicationProtocol>(to endpoint: NWEndpoint, @ProtocolStackBuilder<ApplicationProtocol> using builder: () -> ApplicationProtocol,
                                                       _ handler: (NetworkConnection<ApplicationProtocol>) async throws -> Void) async throws
where ApplicationProtocol: OneToOneProtocol {
    let connection = NetworkConnection<ApplicationProtocol>(to: endpoint, using: builder)
    defer { connection.cancel() }
    try await handler(connection)
}

public func withNetworkConnection<ApplicationProtocol>(to endpoint: NWEndpoint, using builder: NWParametersBuilder<ApplicationProtocol>,
                                                       _ handler: (NetworkConnection<ApplicationProtocol>) async throws -> Void) async throws
where ApplicationProtocol: OneToOneProtocol {
    let connection = NetworkConnection<ApplicationProtocol>(to: endpoint, using: builder)
    defer { connection.cancel() }
    try await handler(connection)
}

public func withNetworkConnection<ApplicationProtocol>(to endpoint: NWEndpoint, @ProtocolStackBuilder<ApplicationProtocol> using builder: () -> ApplicationProtocol,
                                                       _ handler: (NetworkConnection<ApplicationProtocol>) async throws -> Void) async throws
where ApplicationProtocol: MultiplexProtocol {
    let connection = NetworkConnection<ApplicationProtocol>(to: endpoint, using: builder)
    defer { connection.cancel() }
    try await handler(connection)
}

public func withNetworkConnection<ApplicationProtocol>(to endpoint: NWEndpoint, using builder: NWParametersBuilder<ApplicationProtocol>,
                                                       _ handler: (NetworkConnection<ApplicationProtocol>) async throws -> Void) async throws
where ApplicationProtocol: MultiplexProtocol {
    let connection = NetworkConnection<ApplicationProtocol>(to: endpoint, using: builder)
    defer { connection.cancel() }
    try await handler(connection)
}

// MARK: Listeners

public final class NetworkListener<ApplicationProtocol>: @unchecked Sendable, CustomDebugStringConvertible where ApplicationProtocol: NetworkProtocolOptions {
    public enum State: Equatable, Sendable {
        case setup
        case waiting(NWError)
        case ready
        case failed(NWError)
        case cancelled

        public static func == (lhs: State, rhs: State) -> Bool {
            switch (lhs, rhs) {
            case (.setup, .setup), (.ready, .ready), (.cancelled, .cancelled): true
            case (.waiting(let a), .waiting(let b)), (.failed(let a), .failed(let b)): a == b
            default: false
            }
        }

        init(_ state: NWListener.State) {
            switch state {
            case .setup: self = .setup
            case .waiting(let error): self = .waiting(error)
            case .ready: self = .ready
            case .failed(let error): self = .failed(error)
            case .cancelled: self = .cancelled
            }
        }
    }

    public typealias StateUpdateHandler = @isolated(any) @Sendable (NetworkListener<ApplicationProtocol>, NetworkListener<ApplicationProtocol>.State) -> Void

    let listener: NWListener
    private let queue = DispatchQueue(label: "Network.NetworkListener")
    private let lock = NSLock()
    private var stateHandler: StateUpdateHandler?
    private var events: NetworkEvents<State>?

    init(parameters: NWParameters, provider: (any ListenerProvider)?) throws {
        var port = NWEndpoint.Port.any
        if case .hostPort(_, let local)? = parameters.requiredLocalEndpoint { port = local }
        listener = try NWListener(using: parameters, on: port)
        if let provider { listener.service = provider.service }
        events = NetworkEvents<State> { [weak self] state in
            guard let self, let handler = self.lock.withLock({ self.stateHandler }) else { return }
            await handler(self, state)
        }
    }

    public convenience init(for provider: (any ListenerProvider)? = nil,
                            @ProtocolStackBuilder<ApplicationProtocol> using builder: () -> ApplicationProtocol) throws {
        try self.init(parameters: NetworkStack.parameters([builder()]), provider: provider)
    }

    public convenience init(for provider: (any ListenerProvider)? = nil, using builder: NWParametersBuilder<ApplicationProtocol>) throws {
        try self.init(parameters: builder.parameters.copy(), provider: provider)
    }

    deinit {
        events?.finish()
        listener.cancel()
    }

    public final var debugDescription: String { "NetworkListener \(listener.debugDescription)" }

    /// The port it listens on, once it's ready.
    public final var port: NWEndpoint.Port? { listener.port }

    public final var newConnectionLimit: Int {
        get { listener.newConnectionLimit }
        set { listener.newConnectionLimit = newValue }
    }

    public final func newConnectionLimit(_ limit: Int) -> Self {
        newConnectionLimit = limit
        return self
    }

    @discardableResult
    public final func onStateUpdate(_ handler: @escaping @isolated(any) @Sendable (_ listener: NetworkListener<ApplicationProtocol>, _ state: NetworkListener<ApplicationProtocol>.State) -> Void) -> Self {
        lock.withLock { stateHandler = handler }
        return self
    }
}

extension NetworkListener where ApplicationProtocol: OneToOneProtocol {
    private enum Accepted: Sendable {
        case connection(NWConnection)
        case failed(NWError)
    }

    /// Listens, running `handler` for each connection in a task of its own and cancelling the connection when it
    /// returns. Throws when the listener fails; cancelling the task cancels the listener and its connections.
    public final func run(_ handler: @escaping @isolated(any) @Sendable (NetworkConnection<ApplicationProtocol>) async throws -> Void) async throws {
        let (accepted, continuation) = AsyncStream<Accepted>.makeStream()
        let events = self.events
        listener.newConnectionHandler = { continuation.yield(.connection($0)) }
        listener.stateUpdateHandler = { state in
            events?.send(State(state))
            switch state {
            case .failed(let error): continuation.yield(.failed(error))
            case .cancelled: continuation.finish()
            default: break
            }
        }
        let listener = self.listener
        listener.start(queue: queue)
        try await withTaskCancellationHandler {
            try await withThrowingDiscardingTaskGroup { group in
                for await event in accepted {
                    switch event {
                    case .connection(let made):
                        let connection = NetworkConnection<ApplicationProtocol>(accepted: made)
                        group.addTask {
                            // Cancelling the listener's task cancels its connections, which ends their receives.
                            await withTaskCancellationHandler {
                                try? await handler(connection)
                            } onCancel: {
                                connection.cancel()
                            }
                            connection.cancel()
                        }
                    case .failed(let error):
                        listener.cancel()
                        throw error
                    }
                }
            }
        } onCancel: {
            listener.cancel()
        }
    }
}
