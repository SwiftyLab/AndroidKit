import Foundation
import Security

// The protocols of the structured API (`NetworkConnection`, `NetworkListener`): values that describe a stack
// (`TLS { TCP { IP() } }`) and turn into `NWParameters`, and the metadata each gives a received message.

extension NetworkProtocolOptions {
    /// What a receive returns: the content and the protocol's metadata for it.
    public typealias Message<T> = (content: T, metadata: Self.Metadata)
}

public struct DefaultProtocolStorage: ConnectionStorage, Sendable {
    public init() {}
}

@resultBuilder public struct ProtocolStackBuilder<ApplicationProtocol, each P> where ApplicationProtocol: NetworkProtocolOptions, repeat each P: NetworkProtocolOptions {
    public static func buildBlock(_ applicationProtocol: ApplicationProtocol, _ belowProtocols: repeat each P) -> (ApplicationProtocol, repeat each P) {
        (applicationProtocol, repeat each belowProtocols)
    }
}

@resultBuilder public struct ProtocolMetadataBuilder {
    public static func buildBlock(_ metadata: NWProtocolMetadata...) -> [NWProtocolMetadata] { metadata }
}

/// The error for an endpoint a protocol can't connect to.
public struct UnexpectedEndpointType: Error, Sendable {
    public var endpoint: NWEndpoint
    public init(endpoint: NWEndpoint) { self.endpoint = endpoint }
}

extension UInt8: NetworkFixedWidthInteger {}
extension UInt16: NetworkFixedWidthInteger {}
extension UInt32: NetworkFixedWidthInteger {}
extension UInt64: NetworkFixedWidthInteger {}
extension Int8: NetworkFixedWidthInteger {}
extension Int16: NetworkFixedWidthInteger {}
extension Int32: NetworkFixedWidthInteger {}
extension Int64: NetworkFixedWidthInteger {}

// MARK: Building parameters

/// A protocol of the structured API: adds itself, then what's below it, to the parameters' stack.
protocol NetworkStackLayer {
    func configure(_ parameters: NWParameters)
}

/// What a received message came with, from which each protocol makes its `Metadata`.
struct NetworkReceived {
    var data: Data?
    var context: NWConnection.ContentContext?
    var isComplete: Bool

    var other: [NWProtocolMetadata] { context?.protocolMetadata ?? [] }
    var lastMessage: Bool { context?.isFinal ?? false }
    var endOfStream: Bool { isComplete && (context?.isFinal ?? true) }
}

/// A protocol's `Metadata`, made from what came with a message.
protocol NetworkReceivedMetadata: NetworkMetadataProtocol {
    init(received: NetworkReceived)
}

enum NetworkStack {
    /// Parameters for a stack, from the top protocol down; `initial`'s settings are kept and its stack replaced.
    static func parameters(_ layers: [Any], initial: NWParameters? = nil) -> NWParameters {
        let parameters = initial?.copy() ?? NWParameters()
        parameters.defaultProtocolStack.applicationProtocols = []
        parameters.defaultProtocolStack.transportProtocol = nil
        if !(parameters.defaultProtocolStack.internetProtocol is NWProtocolIP.Options) {
            parameters.defaultProtocolStack.internetProtocol = NWProtocolIP.Options()
        }
        for layer in layers { (layer as? any NetworkStackLayer)?.configure(parameters) }
        return parameters
    }

    /// The protocols a builder gives: the protocol itself, or each element of a tuple of them. (Generic over the
    /// whole result rather than its parameter pack, which the compiler can't lower here.)
    static func parameters<Stack>(building builder: () -> Stack, initial: NWParameters? = nil) -> NWParameters {
        let value: Any = builder()
        if value is any NetworkStackLayer { return parameters([value], initial: initial) }
        return parameters(Mirror(reflecting: value).children.map(\.value), initial: initial)
    }

    static func metadata<P: NetworkProtocolOptions>(_ type: P.Type, _ received: NetworkReceived) -> P.Metadata {
        guard let maker = P.Metadata.self as? any NetworkReceivedMetadata.Type, let made = maker.init(received: received) as? P.Metadata else {
            fatalError("\(P.self) has no metadata for received messages")
        }
        return made
    }

    static func application(_ parameters: NWParameters, _ options: NWProtocolOptions) {
        parameters.defaultProtocolStack.applicationProtocols.append(options)
    }
}

public struct NWParametersBuilder<Top, each P>: NWParametersProvider where Top: NetworkProtocolOptions, repeat each P: NetworkProtocolOptions {
    public var parameters: NWParameters

    public init(@ProtocolStackBuilder<Top, repeat each P> _ builder: () -> (Top, repeat each P)) {
        parameters = NetworkStack.parameters(building: builder)
    }

    /// The stack `builder` gives, as written.
    public init(auto: () -> (Top, repeat each P)) {
        parameters = NetworkStack.parameters(building: auto)
    }

    init(parameters: NWParameters) { self.parameters = parameters }

    public static func parameters(@ProtocolStackBuilder<Top, repeat each P> _ builder: () -> (Top, repeat each P)) -> NWParametersBuilder<Top, repeat each P> {
        NWParametersBuilder(builder)
    }

    public static func parameters(initialParameters: NWParameters,
                                  @ProtocolStackBuilder<Top, repeat each P> _ builder: () -> (Top, repeat each P)) -> NWParametersBuilder<Top, repeat each P> {
        NWParametersBuilder(parameters: NetworkStack.parameters(building: builder, initial: initialParameters))
    }
}

// MARK: IP, TCP, UDP

public struct IP: NetworkProtocolOptions, NetworkStackLayer {
    public typealias BelowProtocol = Void
    public typealias ProtocolStorage = DefaultProtocolStorage

    public struct Metadata: NetworkMetadataProtocol, NetworkReceivedMetadata {
        public let other: [NWProtocolMetadata]
        init(received: NetworkReceived) { other = received.other }
    }

    private var edits: [(NWProtocolIP.Options) -> Void] = []

    public init() {}

    private func with(_ edit: @escaping (NWProtocolIP.Options) -> Void) -> IP {
        var copy = self
        copy.edits.append(edit)
        return copy
    }

    public func version(_ version: NWProtocolIP.Options.Version) -> IP { with { $0.version = version } }
    public func hopLimit(_ limit: UInt8) -> IP { with { $0.hopLimit = limit } }
    public func localAddressPreference(_ preference: NWProtocolIP.Options.AddressPreference) -> IP { with { $0.localAddressPreference = preference } }
    public func fragmentationDisabled(_ dontFragment: Bool) -> IP { with { $0.disableFragmentation = dontFragment } }
    public func minimumMTU(_ useMinimumMTU: Bool) -> IP { with { $0.useMinimumMTU = useMinimumMTU } }
    public func multicastLoopbackDisabled(_ disableMulticastLoopback: Bool) -> IP { with { $0.disableMulticastLoopback = disableMulticastLoopback } }
    public func receiveTimeCalculated(_ calculateReceiveTime: Bool) -> IP { with { $0.shouldCalculateReceiveTime = calculateReceiveTime } }

    func configure(_ parameters: NWParameters) {
        let options = (parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options) ?? NWProtocolIP.Options()
        for edit in edits { edit(options) }
        parameters.defaultProtocolStack.internetProtocol = options
    }
}

public struct TCP: StreamProtocol, OneToOneProtocol, NetworkProtocolOptions, NetworkStackLayer {
    public typealias BelowProtocol = IP
    public typealias ProtocolStorage = DefaultProtocolStorage

    public struct Metadata: NetworkMetadataProtocol, NetworkReceivedMetadata {
        public let endOfStream: Bool
        public let other: [NWProtocolMetadata]
        init(received: NetworkReceived) {
            endOfStream = received.endOfStream
            other = received.other
        }
    }

    private var edits: [(NWProtocolTCP.Options) -> Void] = []
    private let ip: IP

    public init() { ip = IP() }
    public init(@ProtocolStackBuilder<IP> _ builder: () -> IP) { ip = builder() }

    private func with(_ edit: @escaping (NWProtocolTCP.Options) -> Void) -> TCP {
        var copy = self
        copy.edits.append(edit)
        return copy
    }

    public func noDelay(_ noDelay: Bool) -> TCP { with { $0.noDelay = noDelay } }
    public func noPush(_ noPush: Bool) -> TCP { with { $0.noPush = noPush } }
    public func noOptions(_ noOptions: Bool) -> TCP { with { $0.noOptions = noOptions } }
    public func keepalive(idleTimeInSeconds: UInt32, count: UInt32, intervalInSeconds: UInt32) -> TCP {
        with {
            $0.enableKeepalive = true
            $0.keepaliveIdle = Int(idleTimeInSeconds)
            $0.keepaliveCount = Int(count)
            $0.keepaliveInterval = Int(intervalInSeconds)
        }
    }
    public func maximumSegmentSize(_ bytes: UInt32) -> TCP { with { $0.maximumSegmentSize = Int(bytes) } }
    public func connectionTimeout(_ timeout: UInt32) -> TCP { with { $0.connectionTimeout = Int(timeout) } }
    public func persistTimeout(_ timeout: UInt32) -> TCP { with { $0.persistTimeout = Int(timeout) } }
    public func retransmitConnectionDropTime(_ timeout: UInt32) -> TCP { with { $0.connectionDropTime = Int(timeout) } }
    public func retransmitFinDrop(_ drop: Bool) -> TCP { with { $0.retransmitFinDrop = drop } }
    public func ackStretchingDisabled(_ disableAckStretching: Bool) -> TCP { with { $0.disableAckStretching = disableAckStretching } }
    public func fastOpenAllowed(_ allowed: Bool) -> TCP { with { $0.enableFastOpen = allowed } }
    public func ecnDisabled(_ disableECN: Bool) -> TCP { with { $0.disableECN = disableECN } }

    func configure(_ parameters: NWParameters) {
        let options = NWProtocolTCP.Options()
        for edit in edits { edit(options) }
        parameters.defaultProtocolStack.transportProtocol = options
        ip.configure(parameters)
    }
}

public struct UDP: DatagramProtocol, MessageProtocol, OneToOneProtocol, NetworkProtocolOptions, NetworkStackLayer {
    public typealias BelowProtocol = IP
    public typealias ContentType = Data
    public typealias LegacyMessage = (content: Data, metadata: [NWProtocolMetadata]?)
    public typealias ProtocolStorage = DefaultProtocolStorage

    public struct Metadata: NetworkMetadataProtocol, NetworkReceivedMetadata {
        public let other: [NWProtocolMetadata]
        init(received: NetworkReceived) { other = received.other }
    }

    private var noChecksum = false
    private let ip: IP

    public init() { ip = IP() }
    public init(@ProtocolStackBuilder<IP> _ builder: () -> IP) { ip = builder() }

    public func noChecksumPreferred(_ noChecksum: Bool) -> UDP {
        var copy = self
        copy.noChecksum = noChecksum
        return copy
    }

    func configure(_ parameters: NWParameters) {
        let options = NWProtocolUDP.Options()
        options.preferNoChecksum = noChecksum
        parameters.defaultProtocolStack.transportProtocol = options
        ip.configure(parameters)
    }
}

// MARK: TLS

public struct TLS: StreamProtocol, OneToOneProtocol, NetworkProtocolOptions, NetworkStackLayer {
    public typealias BelowProtocol = TCP
    public typealias ProtocolStorage = DefaultProtocolStorage

    public struct Metadata: NetworkMetadataProtocol, NetworkReceivedMetadata {
        public let endOfStream: Bool
        public let other: [NWProtocolMetadata]
        init(received: NetworkReceived) {
            endOfStream = received.endOfStream
            other = received.other
        }
    }

    public enum PeerAuthentication: Equatable, Hashable {
        case none
        case optional
        case required
    }

    private let tcp: TCP
    // Kept, not applied: the platform's TLS runs with its defaults (see docs/frameworks/network.md's limits).
    private(set) var alpn: [String] = []
    private(set) var earlyData = false
    private(set) var tickets = false
    private(set) var peerAuthenticationPreference: PeerAuthentication?
    private(set) var versions: (min: Security.tls_protocol_version_t?, max: Security.tls_protocol_version_t?) = (nil, nil)

    public init() { tcp = TCP() }
    public init(@ProtocolStackBuilder<TCP> _ builder: () -> TCP) { tcp = builder() }

    public func applicationProtocols(_ protocols: [String]) -> TLS {
        var copy = self
        copy.alpn = protocols
        return copy
    }

    public func earlyDataEnabled(_ enabled: Bool) -> TLS {
        var copy = self
        copy.earlyData = enabled
        return copy
    }

    public func ticketsEnabled(_ enabled: Bool) -> TLS {
        var copy = self
        copy.tickets = enabled
        return copy
    }

    public func peerAuthentication(_ preference: TLS.PeerAuthentication) -> TLS {
        var copy = self
        copy.peerAuthenticationPreference = preference
        return copy
    }

    public func version(min: Security.tls_protocol_version_t? = nil, max: Security.tls_protocol_version_t? = nil) -> TLS {
        var copy = self
        copy.versions = (min, max)
        return copy
    }

    func configure(_ parameters: NWParameters) {
        NetworkStack.application(parameters, NWProtocolTLS.Options())
        tcp.configure(parameters)
    }
}

// MARK: WebSocket

public struct WebSocket: MessageProtocol, OneToOneProtocol, NetworkProtocolOptions, NetworkStackLayer {
    public typealias BelowProtocol = any NetworkProtocolOptions
    public typealias ContentType = Data
    public typealias LegacyMessage = (type: NWProtocolWebSocket.Opcode, content: Data, metadata: [NWProtocolMetadata]?, isFinal: Bool)
    public typealias ProtocolStorage = DefaultProtocolStorage

    public struct Metadata: NetworkMetadataProtocol, NetworkReceivedMetadata {
        public let opcode: NWProtocolWebSocket.Opcode
        public let closeCode: NWProtocolWebSocket.CloseCode?
        public let isComplete: Bool
        public let lastMessage: Bool
        public let other: [NWProtocolMetadata]
        init(received: NetworkReceived) {
            let socket = received.context?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata
            opcode = socket?.opcode ?? .binary
            closeCode = socket?.opcode == .close ? socket?.closeCode : nil
            isComplete = received.isComplete
            lastMessage = received.lastMessage
            other = received.other.filter { $0.definition != NWProtocolWebSocket.definition }
        }
    }

    private let below: Any
    private var edits: [(NWProtocolWebSocket.Options) -> Void] = []

    public init<BelowProtocol>(@ProtocolStackBuilder<BelowProtocol> _ builder: () -> BelowProtocol) where BelowProtocol: StreamProtocol { below = builder() }
    public init<BelowProtocol>(@ProtocolStackBuilder<BelowProtocol> _ builder: () -> BelowProtocol) where BelowProtocol: MessageProtocol { below = builder() }

    private func with(_ edit: @escaping (NWProtocolWebSocket.Options) -> Void) -> WebSocket {
        var copy = self
        copy.edits.append(edit)
        return copy
    }

    public func additionalHeaders(_ headers: [(name: String, value: String)]) -> WebSocket { with { $0.setAdditionalHeaders(headers) } }
    public func autoReplyPing(_ reply: Bool) -> WebSocket { with { $0.autoReplyPing = reply } }
    public func maximumMessageSize(_ size: Int) -> WebSocket { with { $0.maximumMessageSize = size } }
    public func skipHandshake(_ skip: Bool) -> WebSocket { with { $0.skipHandshake = skip } }
    public func subprotocols(_ subprotocols: [String]) -> WebSocket { with { $0.setSubprotocols(subprotocols) } }

    func configure(_ parameters: NWParameters) {
        let options = NWProtocolWebSocket.Options()
        for edit in edits { edit(options) }
        NetworkStack.application(parameters, options)
        (below as? any NetworkStackLayer)?.configure(parameters)
    }
}

// MARK: Framers: the app's own, TLV and the coder's

public protocol FramerProtocol {
    static var definition: NWProtocolFramer.Definition { get }
}

private let framerDefinitions = NSLock()
nonisolated(unsafe) private var madeFramerDefinitions: [ObjectIdentifier: NWProtocolFramer.Definition] = [:]

extension FramerProtocol {
    /// For a framer that's also an `NWProtocolFramerImplementation`, a definition made from it once.
    public static var definition: NWProtocolFramer.Definition {
        guard let implementation = Self.self as? any NWProtocolFramerImplementation.Type else {
            fatalError("\(Self.self) must give its framer definition or be an NWProtocolFramerImplementation")
        }
        return framerDefinitions.withLock {
            if let made = madeFramerDefinitions[ObjectIdentifier(Self.self)] { return made }
            let made = NWProtocolFramer.Definition(implementation: implementation)
            madeFramerDefinitions[ObjectIdentifier(Self.self)] = made
            return made
        }
    }
}

public struct Framer<T>: MessageProtocol, OneToOneProtocol, NetworkProtocolOptions, NetworkStackLayer where T: FramerProtocol {
    public typealias BelowProtocol = any NetworkProtocolOptions
    public typealias ContentType = Data
    public typealias LegacyMessage = (Data, Framer<T>.Metadata)
    public typealias ProtocolStorage = DefaultProtocolStorage

    public struct Metadata: NetworkMetadataProtocol, NetworkReceivedMetadata {
        public let framer: NWProtocolFramer.Message
        public let isComplete: Bool
        public let lastMessage: Bool
        public let other: [NWProtocolMetadata]

        public init(framer: NWProtocolFramer.Message, isComplete: Bool, lastMessage: Bool, other: [NWProtocolMetadata]?) {
            self.framer = framer
            self.isComplete = isComplete
            self.lastMessage = lastMessage
            self.other = other ?? []
        }

        init(received: NetworkReceived) {
            let definition = T.definition
            let message = received.context?.protocolMetadata(definition: definition) as? NWProtocolFramer.Message
            self.init(framer: message ?? NWProtocolFramer.Message(definition: definition), isComplete: received.isComplete,
                      lastMessage: received.lastMessage, other: received.other.filter { $0.definition != definition })
        }
    }

    public let options: NWProtocolFramer.Options
    private let below: Any

    public init<BelowProtocol>(@ProtocolStackBuilder<BelowProtocol> _ builder: () -> BelowProtocol) where BelowProtocol: StreamProtocol {
        options = NWProtocolFramer.Options(definition: T.definition)
        below = builder()
    }

    public init<BelowProtocol>(@ProtocolStackBuilder<BelowProtocol> _ builder: () -> BelowProtocol) where BelowProtocol: MessageProtocol {
        options = NWProtocolFramer.Options(definition: T.definition)
        below = builder()
    }

    public init<BelowProtocol>(using framer: T.Type, @ProtocolStackBuilder<BelowProtocol> _ builder: () -> BelowProtocol) where BelowProtocol: StreamProtocol {
        self.init(builder)
    }

    public init<BelowProtocol>(using framer: T.Type, @ProtocolStackBuilder<BelowProtocol> _ builder: () -> BelowProtocol) where BelowProtocol: MessageProtocol {
        self.init(builder)
    }

    func configure(_ parameters: NWParameters) {
        NetworkStack.application(parameters, options)
        (below as? any NetworkStackLayer)?.configure(parameters)
    }
}

/// A framer that puts a header before each message: a big-endian type of `typeSize` bytes (none when 0), then a
/// big-endian length of `lengthSize` bytes. The sizes come from the options.
class HeaderFramer: NWProtocolFramerImplementation {
    class var label: String { "Header" }
    static let typeSizeKey = "type size"
    static let lengthSizeKey = "length size"
    static let typeKey = "type"
    static let lengthKey = "length"

    private let typeSize: Int
    private let lengthSize: Int
    private let definition: NWProtocolFramer.Definition

    required init(framer: NWProtocolFramer.Instance) {
        typeSize = framer.options[Self.typeSizeKey] as? Int ?? 0
        lengthSize = framer.options[Self.lengthSizeKey] as? Int ?? 4
        definition = framer.options.framerDefinition
    }

    func start(framer: NWProtocolFramer.Instance) -> NWProtocolFramer.StartResult { .ready }
    func wakeup(framer: NWProtocolFramer.Instance) {}
    func stop(framer: NWProtocolFramer.Instance) -> Bool { true }
    func cleanup(framer: NWProtocolFramer.Instance) {}

    private static func bigEndian(_ value: UInt64, size: Int) -> Data {
        Data((0..<size).map { UInt8(truncatingIfNeeded: value >> (8 * UInt64(size - 1 - $0))) })
    }

    func handleOutput(framer: NWProtocolFramer.Instance, message: NWProtocolFramer.Message, messageLength: Int, isComplete: Bool) {
        let type = UInt64(truncatingIfNeeded: message[Self.typeKey] as? Int ?? 0)
        framer.writeOutput(data: Self.bigEndian(type, size: typeSize) + Self.bigEndian(UInt64(messageLength), size: lengthSize))
        try? framer.writeOutputNoCopy(length: messageLength)
    }

    func handleInput(framer: NWProtocolFramer.Instance) -> Int {
        let headerSize = typeSize + lengthSize
        while true {
            var type: UInt64 = 0
            var length: UInt64 = 0
            let parsed = framer.parseInput(minimumIncompleteLength: headerSize, maximumLength: headerSize) { buffer, _ in
                guard let buffer, buffer.count >= headerSize else { return 0 }
                for index in 0..<typeSize { type = type << 8 | UInt64(buffer[index]) }
                for index in typeSize..<headerSize { length = length << 8 | UInt64(buffer[index]) }
                return headerSize
            }
            guard parsed else { return headerSize }
            let message = NWProtocolFramer.Message(definition: definition)
            message[Self.typeKey] = Int(truncatingIfNeeded: type)
            message[Self.lengthKey] = Int(truncatingIfNeeded: length)
            if !framer.deliverInputNoCopy(length: Int(clamping: length), message: message, isComplete: true) { return 0 }
        }
    }
}

final class TLVFramer: HeaderFramer {
    override class var label: String { "TLV" }
    static let definition = NWProtocolFramer.Definition(implementation: TLVFramer.self)
}

final class CoderFramer: HeaderFramer {
    override class var label: String { "Coder" }
    static let definition = NWProtocolFramer.Definition(implementation: CoderFramer.self)
}

/// Type, length and value: each message has a type and a length before it. The default sizes are 4 bytes each.
public struct TLV: MessageProtocol, OneToOneProtocol, NetworkProtocolOptions, NetworkStackLayer {
    public typealias BelowProtocol = any NetworkProtocolOptions
    public typealias ContentType = Data
    public typealias LegacyMessage = (type: Int, content: Data, metadata: [NWProtocolMetadata]?, isFinal: Bool)
    public typealias ProtocolStorage = DefaultProtocolStorage

    public struct Metadata: NetworkMetadataProtocol, NetworkReceivedMetadata {
        public let type: Int
        public let length: Int
        public let isComplete: Bool
        public let lastMessage: Bool
        public let other: [NWProtocolMetadata]
        init(received: NetworkReceived) {
            let message = received.context?.protocolMetadata(definition: TLVFramer.definition) as? NWProtocolFramer.Message
            type = message?[HeaderFramer.typeKey] as? Int ?? 0
            length = message?[HeaderFramer.lengthKey] as? Int ?? received.data?.count ?? 0
            isComplete = received.isComplete
            lastMessage = received.lastMessage
            other = received.other.filter { $0.definition != TLVFramer.definition }
        }
    }

    private let below: Any
    private let typeSize: Int
    private let lengthSize: Int

    public init<BelowProtocol>(@ProtocolStackBuilder<BelowProtocol> _ builder: () -> BelowProtocol) where BelowProtocol: StreamProtocol {
        (below, typeSize, lengthSize) = (builder(), 4, 4)
    }

    public init<BelowProtocol>(@ProtocolStackBuilder<BelowProtocol> _ builder: () -> BelowProtocol) where BelowProtocol: MessageProtocol {
        (below, typeSize, lengthSize) = (builder(), 4, 4)
    }

    public init<T, L, BelowProtocol>(type: T.Type, length: L.Type, @ProtocolStackBuilder<BelowProtocol> _ builder: () -> BelowProtocol)
    where T: Sendable, T: UnsignedInteger, L: Sendable, L: UnsignedInteger, BelowProtocol: StreamProtocol {
        (below, typeSize, lengthSize) = (builder(), MemoryLayout<T>.size, MemoryLayout<L>.size)
    }

    public init<T, L, BelowProtocol>(type: T.Type, length: L.Type, @ProtocolStackBuilder<BelowProtocol> _ builder: () -> BelowProtocol)
    where T: Sendable, T: UnsignedInteger, L: Sendable, L: UnsignedInteger, BelowProtocol: MessageProtocol {
        (below, typeSize, lengthSize) = (builder(), MemoryLayout<T>.size, MemoryLayout<L>.size)
    }

    func configure(_ parameters: NWParameters) {
        let options = NWProtocolFramer.Options(definition: TLVFramer.definition)
        options[HeaderFramer.typeSizeKey] = typeSize
        options[HeaderFramer.lengthSizeKey] = lengthSize
        NetworkStack.application(parameters, options)
        (below as? any NetworkStackLayer)?.configure(parameters)
    }
}

// MARK: Coders

public protocol NetworkEncoder {
    func encode<T>(_ value: T) throws -> Data where T: Encodable
}

public protocol NetworkDecoder {
    func decode<T>(_ type: T.Type, from data: Data) throws -> T where T: Decodable
}

public protocol NetworkCoder: Sendable {
    associatedtype Decoder: NetworkDecoder
    associatedtype Encoder: NetworkEncoder
    init()
    func makeDecoder() -> Self.Decoder
    func makeEncoder() -> Self.Encoder
}

extension NetworkCoder where Self == NetworkJSONCoder {
    public static var json: NetworkJSONCoder { NetworkJSONCoder() }
}

extension NetworkCoder where Self == NetworkPropertyListCoder {
    public static var propertyList: NetworkPropertyListCoder { NetworkPropertyListCoder() }
}

extension JSONEncoder: NetworkEncoder {}
extension PropertyListEncoder: NetworkEncoder {}
extension JSONDecoder: NetworkDecoder {}
extension PropertyListDecoder: NetworkDecoder {}

public struct NetworkJSONCoder: NetworkCoder, Sendable {
    public typealias Decoder = JSONDecoder
    public typealias Encoder = JSONEncoder
    public init() {}
    public func makeEncoder() -> JSONEncoder { JSONEncoder() }
    public func makeDecoder() -> JSONDecoder { JSONDecoder() }
}

public struct NetworkPropertyListCoder: NetworkCoder, Sendable {
    public typealias Decoder = PropertyListDecoder
    public typealias Encoder = PropertyListEncoder
    public init() {}
    public func makeEncoder() -> PropertyListEncoder { PropertyListEncoder() }
    public func makeDecoder() -> PropertyListDecoder { PropertyListDecoder() }
}

/// Values sent and received as encoded messages: a datagram each over UDP, and over a stream each after a 4-byte
/// big-endian length.
public struct Coder<Sending, Receiving, CoderType>: MessageProtocol, OneToOneProtocol, NetworkProtocolOptions, NetworkStackLayer
where Sending: Encodable, Receiving: Decodable, CoderType: NetworkCoder {
    public typealias BelowProtocol = any NetworkProtocolOptions
    public typealias ContentType = Receiving
    public typealias LegacyMessage = (content: Coder<Sending, Receiving, CoderType>.ContentType, metadata: [NWProtocolMetadata]?, isFinal: Bool)
    public typealias ProtocolStorage = DefaultProtocolStorage

    public struct Metadata: NetworkMetadataProtocol, NetworkReceivedMetadata {
        public let isComplete: Bool
        public let lastMessage: Bool
        public let other: [NWProtocolMetadata]
        init(received: NetworkReceived) {
            isComplete = received.isComplete
            lastMessage = received.lastMessage
            other = received.other.filter { $0.definition != CoderFramer.definition }
        }
    }

    let coder: CoderType
    private let below: Any
    private let framed: Bool

    public init<BelowProtocol>(receiving: Receiving.Type, sending: Sending.Type, using: CoderType,
                               @ProtocolStackBuilder<BelowProtocol> _ builder: () -> BelowProtocol) where BelowProtocol: DatagramProtocol {
        (coder, below, framed) = (using, builder(), false)
    }

    public init<BelowProtocol>(receiving: Receiving.Type, sending: Sending.Type, using: CoderType,
                               @ProtocolStackBuilder<BelowProtocol> _ builder: () -> BelowProtocol) where BelowProtocol: StreamProtocol {
        (coder, below, framed) = (using, builder(), true)
    }

    public init<BelowProtocol>(sending: Sending.Type, receiving: Receiving.Type, using: CoderType,
                               @ProtocolStackBuilder<BelowProtocol> _ builder: () -> BelowProtocol) where BelowProtocol: DatagramProtocol {
        (coder, below, framed) = (using, builder(), false)
    }

    public init<BelowProtocol>(sending: Sending.Type, receiving: Receiving.Type, using: CoderType,
                               @ProtocolStackBuilder<BelowProtocol> _ builder: () -> BelowProtocol) where BelowProtocol: StreamProtocol {
        (coder, below, framed) = (using, builder(), true)
    }

    func configure(_ parameters: NWParameters) {
        if framed { NetworkStack.application(parameters, NWProtocolFramer.Options(definition: CoderFramer.definition)) }
        (below as? any NetworkStackLayer)?.configure(parameters)
    }
}

extension Coder where Sending: Decodable, Sending: Encodable, Sending == Receiving, CoderType: NetworkCoder {
    public init<BelowProtocol>(_ type: Sending.Type, using: CoderType, @ProtocolStackBuilder<BelowProtocol> _ builder: () -> BelowProtocol)
    where BelowProtocol: DatagramProtocol {
        self.init(sending: type, receiving: type, using: using, builder)
    }

    public init<BelowProtocol>(_ type: Sending.Type, using: CoderType, @ProtocolStackBuilder<BelowProtocol> _ builder: () -> BelowProtocol)
    where BelowProtocol: StreamProtocol {
        self.init(sending: type, receiving: type, using: using, builder)
    }
}
