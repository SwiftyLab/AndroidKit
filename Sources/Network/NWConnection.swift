import Foundation
import UIKitPlatform

/// A connection to an endpoint over TCP (with TLS or WebSocket on top) or UDP, on POSIX sockets, or on Android's
/// `SSLSocket` for TLS.
///
/// Set `stateUpdateHandler`, call `start(queue:)`, and send and receive once it's `.ready`. Every handler and
/// completion runs on the queue given to `start(queue:)`.
public final class NWConnection: CustomDebugStringConvertible, @unchecked Sendable {
    /// Where the connection is in its life.
    public enum State: Equatable, Sendable {
        /// Made, not started.
        case setup
        /// Couldn't connect (refused, no network, the name didn't resolve); tries again when the network changes
        /// or `restart()` is called.
        case waiting(NWError)
        /// Resolving, connecting and handshaking.
        case preparing
        case ready
        /// Ended with an error; it won't recover.
        case failed(NWError)
        case cancelled
    }

    /// A message's place in a connection and the protocols' details about it.
    public class ContentContext: @unchecked Sendable {
        public final let identifier: String
        public final let expirationMilliseconds: UInt64
        public final let relativePriority: Double
        public final let antecedent: NWConnection.ContentContext?
        /// The last message: after it, a stream's sending side is closed.
        public final let isFinal: Bool
        private let metadata: [NWProtocolMetadata]

        public init(identifier: String, expiration: UInt64 = 0, priority: Double = 0.5, isFinal: Bool = false,
                    antecedent: NWConnection.ContentContext? = nil, metadata: [NWProtocolMetadata]? = []) {
            self.identifier = identifier
            expirationMilliseconds = expiration
            relativePriority = priority
            self.isFinal = isFinal
            self.antecedent = antecedent
            self.metadata = metadata ?? []
        }

        public var protocolMetadata: [NWProtocolMetadata] { metadata }

        public func protocolMetadata(definition: NWProtocolDefinition) -> NWProtocolMetadata? {
            metadata.first { $0.definition == definition }
        }

        /// A whole message, not the last.
        public static let defaultMessage = ContentContext(identifier: "Default Message")
        /// The last message: sending it closes the sending side.
        public static let finalMessage = ContentContext(identifier: "Final Message", isFinal: true)
        /// The stream as one message: completing it closes the sending side.
        public static let defaultStream = ContentContext(identifier: "Default Stream", isFinal: true)
    }

    /// What to do once content is sent.
    public enum SendCompletion {
        /// Called on the connection's queue when the content was handed to the system, or with the error.
        @preconcurrency case contentProcessed(@Sendable (NWError?) -> Void)
        /// Content that may be sent again safely, without a completion.
        case idempotent
    }

    public final let endpoint: NWEndpoint
    public final let parameters: NWParameters

    private let lock = NSLock()
    private var currentState: State = .setup
    private var startedQueue: DispatchQueue?
    private var stateHandler: (@Sendable (State) -> Void)?
    private var pathHandler: (@Sendable (NWPath) -> Void)?
    private var viabilityHandler: (@Sendable (Bool) -> Void)?
    private var betterPathHandler: (@Sendable (Bool) -> Void)?
    private var channel: (any Channel)?
    private var path: NWPath?
    private var report: EstablishmentReport?
    private var generation = 0
    private var pathObservation: (service: any ConnectivityService, token: Int)?
    private var sentBytes: UInt64 = 0
    private var receivedBytes: UInt64 = 0
    private var sentPackets: UInt64 = 0
    private var receivedPackets: UInt64 = 0
    private var pendingSend = Data()
    /// Sends run here in order; it's suspended until the connection is ready (or ends), as sends made before then
    /// wait for it.
    private let writer = DispatchQueue(label: "Network.NWConnection.send")
    private var writerSuspended = true
    /// A started connection keeps itself until it's cancelled or fails, as on iOS.
    private var keepAlive: NWConnection?
    private let receiver = ReceiveQueue()
    /// A connection a listener accepted, already connected.
    private var accepted: (any Channel)?
    private var acceptedRole: WebSocketChannel.Role?

    public init(to: NWEndpoint, using: NWParameters) {
        endpoint = to
        parameters = using
        writer.suspend()
    }

    public convenience init(host: NWEndpoint.Host, port: NWEndpoint.Port, using: NWParameters) {
        self.init(to: .hostPort(host: host, port: port), using: using)
    }

    /// A connection a listener accepted.
    init(accepted channel: any Channel, parameters: NWParameters) {
        endpoint = channel.remoteEndpoint ?? .hostPort(host: .ipv4(.any), port: .any)
        self.parameters = parameters
        accepted = channel
        acceptedRole = parameters.webSocketOptions != nil ? .server : nil
        writer.suspend()
    }

    deinit {
        if writerSuspended { writer.resume() }
        if let channel { channel.close() }
        if let pathObservation { pathObservation.service.removeObserver(pathObservation.token) }
    }

    // MARK: State and handlers

    public final var state: NWConnection.State { lock.withLock { currentState } }

    @preconcurrency
    public final var stateUpdateHandler: (@Sendable (NWConnection.State) -> Void)? {
        get { lock.withLock { stateHandler } }
        set { lock.withLock { stateHandler = newValue } }
    }

    @preconcurrency
    public final var pathUpdateHandler: (@Sendable (NWPath) -> Void)? {
        get { lock.withLock { pathHandler } }
        set { lock.withLock { pathHandler = newValue } }
    }

    /// Kept; a connection's path doesn't change on Android, so it's never called.
    @preconcurrency
    public final var viabilityUpdateHandler: (@Sendable (Bool) -> Void)? {
        get { lock.withLock { viabilityHandler } }
        set { lock.withLock { viabilityHandler = newValue } }
    }

    /// Kept; never called (see `viabilityUpdateHandler`).
    @preconcurrency
    public final var betterPathUpdateHandler: (@Sendable (Bool) -> Void)? {
        get { lock.withLock { betterPathHandler } }
        set { lock.withLock { betterPathHandler = newValue } }
    }

    /// The path once the connection is ready, with its local and remote addresses.
    public final var currentPath: NWPath? { lock.withLock { path } }

    public final var queue: DispatchQueue? { lock.withLock { startedQueue } }

    /// The largest datagram a UDP connection may send in one message.
    public final var maximumDatagramSize: Int {
        guard parameters.transport == .udp else { return 0 }
        if case .hostPort(.ipv6, _)? = currentPath?.remoteEndpoint { return 65_487 }
        return 65_507
    }

    public final var debugDescription: String {
        "[\(endpoint.debugDescription) \(parameters.debugDescription)] \(state)"
    }

    /// Moves to a state and tells the handler on the queue, unless the connection already ended.
    private func transition(to next: State, generation expected: Int? = nil) {
        let (queue, handler) = lock.withLock { () -> (DispatchQueue?, (@Sendable (State) -> Void)?) in
            if let expected, expected != generation { return (nil, nil) }
            switch currentState {
            case .cancelled: return (nil, nil)
            case .failed: if next != .cancelled { return (nil, nil) }
            default: break
            }
            if currentState == next { return (nil, nil) }
            currentState = next
            switch next {
            case .ready, .failed, .cancelled:
                if writerSuspended {
                    writerSuspended = false
                    writer.resume()
                }
            default: break
            }
            return (startedQueue, stateHandler)
        }
        if let queue, let handler { queue.async { handler(next) } }
        switch next {
        case .failed, .cancelled:
            // Released after the handler was queued, which holds the connection until it ran.
            let kept = lock.withLock { () -> NWConnection? in
                defer { keepAlive = nil }
                return keepAlive
            }
            if let kept { (queue ?? .global()).async { withExtendedLifetime(kept) {} } }
        default: break
        }
    }

    // MARK: Lifecycle

    /// Starts connecting; states and results come on `queue`. Starting again does nothing.
    public final func start(queue: DispatchQueue) {
        let begin = lock.withLock { () -> Bool in
            guard startedQueue == nil, currentState == .setup else { return false }
            startedQueue = queue
            keepAlive = self
            return true
        }
        guard begin else { return }
        if let accepted {
            transition(to: .preparing)
            let role = acceptedRole
            DispatchQueue.global().async { [self] in
                if let role, let options = parameters.webSocketOptions {
                    finishSetUp(WebSocketChannel.handshake(over: accepted, role: role, options: options, path: "/", host: ""), generation: 0, started: Date(), attempts: 1, resolution: nil)
                } else {
                    finishSetUp(.success(accepted), generation: 0, started: Date(), attempts: 1, resolution: nil)
                }
            }
            return
        }
        attempt()
    }

    private func attempt() {
        let attemptGeneration = lock.withLock { () -> Int in
            generation += 1
            return generation
        }
        transition(to: .preparing)
        let started = Date()
        Thread.detachNewThread { [self] in
            let cancelled = { [weak self] () -> Bool in
                guard let self else { return true }
                return self.lock.withLock { self.generation != attemptGeneration || self.currentState == .cancelled }
            }
            if let blocked = blockingPathError() {
                enterWaiting(blocked, generation: attemptGeneration)
                return
            }
            switch Connector.connect(to: endpoint, using: parameters, isCancelled: cancelled) {
            case .success(let outcome):
                var result: Result<any Channel, NWError> = .success(outcome.channel)
                if let options = parameters.webSocketOptions, let target = Connector.target(of: outcome.resolvedService ?? endpoint) {
                    result = WebSocketChannel.handshake(over: outcome.channel, role: .client, options: options, path: target.path,
                                                        host: target.host.debugDescription + (target.port == 80 || target.port == 443 ? "" : ":\(target.port)"))
                }
                finishSetUp(result, generation: attemptGeneration, started: started, attempts: outcome.attempts, resolution: outcome.resolution)
            case .failure(let error):
                if error == .cancelled { return }
                // TLS failures and timeouts end the connection; the rest wait for the network to change.
                if case .tls = error { transition(to: .failed(error), generation: attemptGeneration) }
                else if error == .posix(.ETIMEDOUT) { transition(to: .failed(error), generation: attemptGeneration) }
                else { enterWaiting(error, generation: attemptGeneration) }
            }
        }
    }

    /// Why the device's network can't be used for this connection now, if the platform says it can't. Loopback
    /// and Unix destinations need no network.
    private func blockingPathError() -> NWError? {
        if case .unix = endpoint { return nil }
        if case .hostPort(let host, _) = endpoint {
            switch host {
            case .ipv4(let address) where address.isLoopback || address.isLinkLocal: return nil
            case .ipv6(let address) where address.isLoopback || address.isLinkLocal: return nil
            case .name(let name, _) where name == "localhost": return nil
            default: break
            }
        }
        guard let snapshot = NetworkServices.connectivity?.currentPath() else { return nil }
        let monitorPath = NWPath(snapshot, required: nil, prohibited: [])
        if monitorPath.status != .satisfied { return .posix(.ENETDOWN) }
        if !parameters.allows(monitorPath) { return .posix(.ENETDOWN) }
        return nil
    }

    private func enterWaiting(_ error: NWError, generation expected: Int) {
        transition(to: .waiting(error), generation: expected)
        guard let service = NetworkServices.connectivity else { return }
        let token = service.addObserver { [weak self] _ in self?.retryIfWaiting() }
        let previous = lock.withLock { () -> (any ConnectivityService, Int)? in
            defer { pathObservation = (service, token) }
            return pathObservation
        }
        if let previous { previous.0.removeObserver(previous.1) }
    }

    private func retryIfWaiting() {
        let waiting = lock.withLock { () -> Bool in
            if case .waiting = currentState { return true }
            return false
        }
        if waiting { attempt() }
    }

    private func finishSetUp(_ result: Result<any Channel, NWError>, generation expected: Int, started: Date, attempts: Int,
                             resolution: EstablishmentReport.Resolution?) {
        switch result {
        case .failure(let error):
            if case .tls = error { transition(to: .failed(error), generation: expected) } else { transition(to: .failed(error), generation: expected) }
        case .success(let unframed):
            var made = unframed
            if !parameters.framerOptions.isEmpty {
                switch FramerChannel.wrap(unframed, parameters: parameters) {
                case .success(let framed): made = framed
                case .failure(let error):
                    transition(to: .failed(error), generation: expected)
                    return
                }
            }
            let snapshot = NetworkServices.connectivity?.currentPath() ?? InterfaceScan.snapshot()
            var basePath = NWPath(snapshot, required: nil, prohibited: [])
            if case .hostPort(let host, _)? = made.remoteEndpoint, host.isLoopback {
                basePath = NWPath(status: .satisfied, availableInterfaces: [NWInterface(type: .loopback, name: "lo")],
                                  supportsIPv4: true, supportsIPv6: true, supportsDNS: basePath.supportsDNS)
            }
            let connectionPath = NWPath(status: .satisfied, availableInterfaces: basePath.availableInterfaces,
                                        isExpensive: basePath.isExpensive, isConstrained: basePath.isConstrained,
                                        supportsIPv4: basePath.supportsIPv4, supportsIPv6: basePath.supportsIPv6,
                                        supportsDNS: basePath.supportsDNS, localEndpoint: made.localEndpoint, remoteEndpoint: made.remoteEndpoint)
            var handshakes = [EstablishmentReport.Handshake(definition: FramerChannel.transport(of: made).isDatagram ? NWProtocolUDP.definition : NWProtocolTCP.definition,
                                                             handshakeDuration: Date().timeIntervalSince(started), handshakeRTT: 0)]
            if parameters.tlsOptions != nil {
                handshakes.append(.init(definition: NWProtocolTLS.definition, handshakeDuration: Date().timeIntervalSince(started), handshakeRTT: 0))
            }
            let established = EstablishmentReport(duration: Date().timeIntervalSince(started), attemptStartedAfterInterval: 0,
                                                  previousAttemptCount: max(attempts - 1, 0), usedProxy: false, proxyConfigured: false,
                                                  proxyEndpoint: nil, resolutions: resolution.map { [$0] } ?? [], handshakes: handshakes)
            let (keep, queue, handler) = lock.withLock { () -> (Bool, DispatchQueue?, (@Sendable (NWPath) -> Void)?) in
                guard expected == generation || accepted != nil, currentState == .preparing else { return (false, nil, nil) }
                channel = made
                path = connectionPath
                report = established
                return (true, startedQueue, pathHandler)
            }
            guard keep else { made.close(); return }
            receiver.start(channel: made, connection: self)
            if let queue, let handler { queue.async { handler(connectionPath) } }
            transition(to: .ready)
        }
    }

    /// Closes the connection gracefully: what was sent before goes out first. Pending receives complete with
    /// `ECANCELED`.
    public final func cancel() {
        let closing = lock.withLock { () -> (any Channel)? in
            guard currentState != .cancelled else { return nil }
            generation += 1
            if writerSuspended {
                writerSuspended = false
                writer.resume()
            }
            return channel ?? accepted
        }
        writer.async { [self] in
            closing?.close()
            receiver.cancel(self)
            let observation = lock.withLock { () -> (any ConnectivityService, Int)? in
                defer { pathObservation = nil }
                return pathObservation
            }
            if let observation { observation.0.removeObserver(observation.1) }
            transition(to: .cancelled)
        }
    }

    /// Closes the connection at once, without sending what's queued.
    public final func forceCancel() {
        let closing = lock.withLock { () -> (any Channel)? in
            generation += 1
            return channel ?? accepted
        }
        closing?.close()
        receiver.cancel(self)
        transition(to: .cancelled)
    }

    /// Gives up on the address being tried and tries the next. A connected connection fails with `ECONNABORTED`.
    public final func cancelCurrentEndpoint() {
        let current = lock.withLock { channel }
        if let current {
            current.close()
            transition(to: .failed(.posix(.ECONNABORTED)))
        } else if case .preparing = state {
            attempt()
        }
    }

    /// Tries again now, when the connection is waiting.
    public final func restart() {
        let waiting = lock.withLock { () -> Bool in
            if case .waiting = currentState { return true }
            return false
        }
        if waiting { attempt() }
    }

    /// Runs `block` at once: sends and receives are already processed in the order they're made.
    public final func batch(_ block: () -> Void) { block() }

    // MARK: Sending

    @preconcurrency
    public final func send(content: Data?, contentContext: NWConnection.ContentContext = .defaultMessage, isComplete: Bool = true,
                           completion: NWConnection.SendCompletion) {
        let metadata = contentContext.protocolMetadata
        let processed: (@Sendable (NWError?) -> Void)?
        if case .contentProcessed(let handler) = completion { processed = handler } else { processed = nil }
        writer.async { [self] in
            let (current, queue) = lock.withLock { (channel, startedQueue) }
            var error: NWError?
            if let current {
                if current.isDatagram {
                    if let content { pendingSend.append(content) }
                    if isComplete {
                        let message = pendingSend
                        pendingSend = Data()
                        if content != nil || !message.isEmpty || current is WebSocketChannel || current is FramerChannel || metadata.isEmpty == false {
                            error = current.write(message, metadata: metadata)
                            if error == nil { count(sent: message.count) }
                        }
                    }
                } else {
                    if let content, !content.isEmpty {
                        error = current.write(content, metadata: metadata)
                        if error == nil { count(sent: content.count) }
                    }
                    if error == nil, isComplete, contentContext.isFinal { current.shutdownWrite() }
                }
            } else {
                error = lock.withLock { currentState == .cancelled } ? .cancelled : .posix(.ENOTCONN)
            }
            if let handler = processed {
                let result = error
                (queue ?? DispatchQueue.global()).async { handler(result) }
            }
        }
    }

    @preconcurrency
    public final func send<Content>(content: Content?, contentContext: NWConnection.ContentContext = .defaultMessage,
                                    isComplete: Bool = true, completion: NWConnection.SendCompletion) where Content: DataProtocol {
        send(content: content.map { Data($0) }, contentContext: contentContext, isComplete: isComplete, completion: completion)
    }

    private func count(sent: Int) {
        lock.withLock {
            sentBytes += UInt64(sent)
            sentPackets += 1
        }
    }

    func count(received: Int) {
        lock.withLock {
            receivedBytes += UInt64(received)
            receivedPackets += 1
        }
    }

    // MARK: Receiving

    /// Receives at least `minimumIncompleteLength` bytes (or the end of the stream) and at most `maximumLength`.
    @preconcurrency
    public final func receive(minimumIncompleteLength: Int, maximumLength: Int,
                              completion: @escaping @Sendable (Data?, NWConnection.ContentContext?, Bool, NWError?) -> Void) {
        enqueue(.init(minimum: minimumIncompleteLength, maximum: maximumLength, wholeMessage: false, completion: completion))
    }

    @preconcurrency
    public final func receiveDiscontiguous(minimumIncompleteLength: Int, maximumLength: Int,
                                           completion: @escaping @Sendable (DispatchData?, NWConnection.ContentContext?, Bool, NWError?) -> Void) {
        receive(minimumIncompleteLength: minimumIncompleteLength, maximumLength: maximumLength) { data, context, isComplete, error in
            completion(data.map(Self.dispatchData), context, isComplete, error)
        }
    }

    /// Receives one whole message: a datagram, a WebSocket message, or for a stream everything until its end.
    @preconcurrency
    public final func receiveMessage(completion: @escaping @Sendable (Data?, NWConnection.ContentContext?, Bool, NWError?) -> Void) {
        enqueue(.init(minimum: 1, maximum: Int.max, wholeMessage: true, completion: completion))
    }

    @preconcurrency
    public final func receiveMessageDiscontiguous(completion: @escaping @Sendable (DispatchData?, NWConnection.ContentContext?, Bool, NWError?) -> Void) {
        receiveMessage { data, context, isComplete, error in completion(data.map(Self.dispatchData), context, isComplete, error) }
    }

    private static func dispatchData(_ data: Data) -> DispatchData {
        data.withUnsafeBytes { DispatchData(bytes: $0) }
    }

    private func enqueue(_ request: ReceiveQueue.Request) {
        let (queue, ended) = lock.withLock { () -> (DispatchQueue?, Bool) in
            switch currentState {
            case .cancelled, .failed: return (startedQueue, true)
            default: return (startedQueue, false)
            }
        }
        if ended {
            (queue ?? .global()).async { request.completion(nil, nil, false, .cancelled) }
            return
        }
        receiver.add(request, connection: self)
    }

    /// Delivers a receive's result on the connection's queue.
    func complete(_ request: ReceiveQueue.Request, _ data: Data?, _ context: ContentContext?, _ isComplete: Bool, _ error: NWError?) {
        let queue = lock.withLock { startedQueue } ?? .global()
        queue.async { request.completion(data, context, isComplete, error) }
    }

    func receiveFailed(_ error: NWError) {
        if error == .cancelled { return }
        transition(to: .failed(error))
    }

    // MARK: Metadata and reports

    /// The connection's metadata for a protocol in its stack: TCP's buffers, IP's, WebSocket's choices.
    public final func metadata(definition: NWProtocolDefinition) -> NWProtocolMetadata? {
        let current = lock.withLock { channel }
        guard let current else { return nil }
        let transport = FramerChannel.transport(of: current)
        if definition == NWProtocolTCP.definition, let fd = transport.descriptor, !transport.isDatagram {
            return NWProtocolTCP.Metadata(fd: fd)
        }
        if definition == NWProtocolUDP.definition, transport.isDatagram { return NWProtocolUDP.Metadata() }
        if let framer = definition as? NWProtocolFramer.Definition, parameters.framerOptions.contains(where: { $0.definition == framer }) {
            return NWProtocolFramer.Message(definition: framer)
        }
        if definition == NWProtocolIP.definition { return NWProtocolIP.Metadata() }
        if definition == NWProtocolTLS.definition, parameters.tlsOptions != nil { return NWProtocolTLS.Metadata() }
        if definition == NWProtocolWebSocket.definition, let socket = Self.webSocket(in: current) { return socket.connectionMetadata }
        return nil
    }

    private static func webSocket(in channel: any Channel) -> WebSocketChannel? {
        if let socket = channel as? WebSocketChannel { return socket }
        if let framer = channel as? FramerChannel { return webSocket(in: framer.base) }
        return nil
    }

    /// How the connection was set up: the resolution and each protocol's handshake.
    public struct EstablishmentReport: CustomDebugStringConvertible, Sendable {
        /// A name's resolution.
        public struct Resolution: Sendable {
            public enum Source: Hashable, Sendable {
                case query, cache, expiredCache
            }

            public enum DNSProtocol: Hashable, Sendable {
                case unknown, udp, tcp, tls, https
            }

            public let source: NWConnection.EstablishmentReport.Resolution.Source
            public let duration: TimeInterval
            public let endpointCount: Int
            public let successfulEndpoint: NWEndpoint
            public let preferredEndpoint: NWEndpoint
            /// How the system's resolver asked; Android doesn't say.
            public var dnsProtocol: NWConnection.EstablishmentReport.Resolution.DNSProtocol { .unknown }

            init(source: Source, duration: TimeInterval, endpointCount: Int, successfulEndpoint: NWEndpoint, preferredEndpoint: NWEndpoint) {
                self.source = source
                self.duration = duration
                self.endpointCount = endpointCount
                self.successfulEndpoint = successfulEndpoint
                self.preferredEndpoint = preferredEndpoint
            }
        }

        public struct Handshake: Sendable {
            public let definition: NWProtocolDefinition
            public let handshakeDuration: TimeInterval
            public let handshakeRTT: TimeInterval
        }

        public let duration: TimeInterval
        public let attemptStartedAfterInterval: TimeInterval
        public let previousAttemptCount: Int
        public let usedProxy: Bool
        public let proxyConfigured: Bool
        public let proxyEndpoint: NWEndpoint?
        public let resolutions: [NWConnection.EstablishmentReport.Resolution]
        public let handshakes: [NWConnection.EstablishmentReport.Handshake]

        public var debugDescription: String {
            "Established in \(Int(duration * 1000)) ms" + (resolutions.first.map { ", resolved \($0.endpointCount) endpoint(s)" } ?? "")
        }
    }

    /// The establishment report once the connection is ready, else nil.
    @preconcurrency
    public final func requestEstablishmentReport(queue: DispatchQueue, completion: @escaping @Sendable (NWConnection.EstablishmentReport?) -> Void) {
        let current = lock.withLock { report }
        queue.async { completion(current) }
    }

    /// The traffic over a span of the connection's life.
    public struct DataTransferReport: CustomDebugStringConvertible, Sendable {
        public struct PathReport: Sendable {
            public let interface: NWInterface
            /// Android doesn't tell apps the radio technology: nil.
            public var radioType: NWInterface.RadioType? { nil }
            public let receivedIPPacketCount: UInt64
            public let sentIPPacketCount: UInt64
            public let receivedTransportByteCount: UInt64
            public let receivedTransportDuplicateByteCount: UInt64
            public let receivedTransportOutOfOrderByteCount: UInt64
            public let sentTransportByteCount: UInt64
            public let retransmittedTransportByteCount: UInt64
            public let transportSmoothedRTT: TimeInterval
            public let transportMinimumRTT: TimeInterval
            public let transportRTTVariance: TimeInterval
            public let receivedApplicationByteCount: UInt64
            public let sentApplicationByteCount: UInt64
        }

        public let duration: TimeInterval
        public let aggregatePathReport: NWConnection.DataTransferReport.PathReport
        public let pathReports: [NWConnection.DataTransferReport.PathReport]

        public var debugDescription: String {
            "\(aggregatePathReport.sentApplicationByteCount) bytes sent, \(aggregatePathReport.receivedApplicationByteCount) received in \(Int(duration * 1000)) ms"
        }
    }

    /// A report being collected, from `startDataTransferReport()` to `collect(queue:completion:)`.
    public class PendingDataTransferReport: @unchecked Sendable {
        private weak var connection: NWConnection?
        private let start: (date: Date, sent: UInt64, received: UInt64, sentPackets: UInt64, receivedPackets: UInt64)

        fileprivate init(connection: NWConnection) {
            self.connection = connection
            start = connection.lock.withLock { (Date(), connection.sentBytes, connection.receivedBytes, connection.sentPackets, connection.receivedPackets) }
        }

        /// Ends the span and reports what was sent and received in it.
        @preconcurrency
        public func collect(queue: DispatchQueue, completion: @escaping @Sendable (NWConnection.DataTransferReport) -> Void) {
            let now = connection.map { connection in
                connection.lock.withLock { (connection.sentBytes, connection.receivedBytes, connection.sentPackets, connection.receivedPackets, connection.path) }
            }
            let sent = (now?.0 ?? start.sent) - start.sent
            let received = (now?.1 ?? start.received) - start.received
            let interface = now?.4?.availableInterfaces.first ?? NWInterface(type: .other, name: "")
            let path = DataTransferReport.PathReport(
                interface: interface, receivedIPPacketCount: (now?.3 ?? start.receivedPackets) - start.receivedPackets,
                sentIPPacketCount: (now?.2 ?? start.sentPackets) - start.sentPackets, receivedTransportByteCount: received,
                receivedTransportDuplicateByteCount: 0, receivedTransportOutOfOrderByteCount: 0, sentTransportByteCount: sent,
                retransmittedTransportByteCount: 0, transportSmoothedRTT: 0, transportMinimumRTT: 0, transportRTTVariance: 0,
                receivedApplicationByteCount: received, sentApplicationByteCount: sent)
            let report = DataTransferReport(duration: Date().timeIntervalSince(start.date), aggregatePathReport: path, pathReports: [path])
            queue.async { completion(report) }
        }
    }

    public final func startDataTransferReport() -> NWConnection.PendingDataTransferReport {
        PendingDataTransferReport(connection: self)
    }
}

extension NWEndpoint.Host {
    var isLoopback: Bool {
        switch self {
        case .ipv4(let address): address.isLoopback
        case .ipv6(let address): address.isLoopback || address.asIPv4?.isLoopback == true
        case .name(let name, _): name == "localhost"
        }
    }
}

/// A connection's pending receives, served in order by a thread of their own that reads the channel.
final class ReceiveQueue: @unchecked Sendable {
    struct Request: Sendable {
        var minimum: Int
        var maximum: Int
        var wholeMessage: Bool
        var completion: @Sendable (Data?, NWConnection.ContentContext?, Bool, NWError?) -> Void
    }

    private let condition = NSCondition()
    private var requests: [Request] = []
    private var cancelled = false
    private var started = false

    func add(_ request: Request, connection: NWConnection) {
        // Cancellation can drain the queue before NWConnection publishes its cancelled state.
        // Decide under the same lock as the drain so neither side can lose a receive.
        let accepted = condition.withLock {
            guard !cancelled else { return false }
            requests.append(request)
            condition.signal()
            return true
        }
        if !accepted { connection.complete(request, nil, nil, false, .cancelled) }
    }

    /// Stops serving; before the reader started, the pending receives complete with `ECANCELED` here.
    func cancel(_ connection: NWConnection) {
        let leftover = condition.withLock { () -> [Request] in
            cancelled = true
            condition.broadcast()
            guard !started else { return [] }
            defer { requests = [] }
            return requests
        }
        for request in leftover { connection.complete(request, nil, nil, false, .cancelled) }
    }

    func start(channel: any Channel, connection: NWConnection) {
        let begin = condition.withLock { () -> Bool in
            defer { started = true }
            return !started
        }
        guard begin else { return }
        Thread.detachNewThread { [weak connection] in
            var buffer = Data()
            var leftover: (Data, NWConnection.ContentContext)?
            var ended = false
            var failure: NWError?
            while true {
                let next = self.condition.withLock { () -> Request? in
                    while self.requests.isEmpty, !self.cancelled { self.condition.wait() }
                    return self.cancelled ? nil : self.requests.removeFirst()
                }
                guard let request = next else { break }
                guard let connection else { break }
                if let failure {
                    connection.complete(request, nil, nil, false, failure)
                    continue
                }
                if channel.isDatagram {
                    if let (rest, context) = leftover {
                        // The rest of a framed message bigger than the last receive took.
                        let count = request.wholeMessage ? rest.count : min(rest.count, max(request.maximum, 1))
                        leftover = count < rest.count ? (Data(rest.dropFirst(count)), context) : nil
                        connection.complete(request, Data(rest.prefix(count)), context, leftover == nil, nil)
                        continue
                    }
                    if ended { connection.complete(request, nil, .finalMessage, true, nil); continue }
                    let (read, metadata) = channel.readWithMetadata(maximum: request.maximum)
                    switch read {
                    case .data(let data):
                        connection.count(received: data.count)
                        let context = NWConnection.ContentContext(identifier: "Message", metadata: metadata)
                        if channel is FramerChannel, !request.wholeMessage, data.count > max(request.maximum, 1) {
                            let count = max(request.maximum, 1)
                            leftover = (Data(data.dropFirst(count)), context)
                            connection.complete(request, Data(data.prefix(count)), context, false, nil)
                            continue
                        }
                        connection.complete(request, request.wholeMessage ? data : Data(data.prefix(request.maximum)), context, true, nil)
                    case .end:
                        ended = true
                        connection.complete(request, nil, .finalMessage, true, nil)
                    case .failed(let error):
                        failure = error
                        connection.complete(request, nil, nil, false, error)
                        connection.receiveFailed(error)
                    }
                    continue
                }
                let wanted = request.wholeMessage ? Int.max : max(request.minimum, 1)
                while buffer.count < wanted, !ended, failure == nil {
                    let room = request.wholeMessage ? 65_536 : max(request.maximum - buffer.count, 1)
                    switch channel.read(maximum: room) {
                    case .data(let data):
                        connection.count(received: data.count)
                        buffer.append(data)
                        if !request.wholeMessage, buffer.count >= wanted { break }
                    case .end: ended = true
                    case .failed(let error): failure = error
                    }
                }
                if let error = failure, buffer.isEmpty {
                    connection.complete(request, nil, nil, false, error)
                    connection.receiveFailed(error)
                    continue
                }
                let count = request.wholeMessage ? buffer.count : min(buffer.count, request.maximum)
                let chunk = buffer.prefix(count)
                buffer.removeFirst(count)
                let finished = ended && buffer.isEmpty
                connection.complete(request, chunk.isEmpty ? nil : Data(chunk), finished ? .finalMessage : .defaultStream, finished, nil)
            }
            // What's still pending ends with the connection.
            let unanswered = self.condition.withLock { () -> [Request] in
                defer { self.requests = [] }
                return self.requests
            }
            for request in unanswered { connection?.complete(request, nil, nil, false, .cancelled) }
        }
    }
}

extension Channel {
    func readWithMetadata(maximum: Int) -> (ChannelRead, [NWProtocolMetadata]) {
        if let socket = self as? WebSocketChannel { return socket.readMessage() }
        if let framer = self as? FramerChannel { return framer.readMessage() }
        return (read(maximum: maximum), [])
    }

    func write(_ data: Data, metadata: [NWProtocolMetadata]) -> NWError? {
        if let socket = self as? WebSocketChannel { return socket.writeMessage(data, metadata: metadata) }
        if let framer = self as? FramerChannel { return framer.writeMessage(data, metadata: metadata) }
        return write(data)
    }
}
