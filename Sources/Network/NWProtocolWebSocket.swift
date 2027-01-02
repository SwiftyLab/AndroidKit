import Foundation

/// WebSocket (RFC 6455), over TCP or TLS. AndroidKit frames the messages itself.
public class NWProtocolWebSocket: NWProtocol, @unchecked Sendable {
    public static let definition = NWProtocolDefinition(name: "websocket")

    public enum Version: Hashable, Sendable {
        case version13
    }

    /// A frame's kind.
    public enum Opcode: UInt8, Hashable, Sendable {
        case cont = 0x0
        case text = 0x1
        case binary = 0x2
        case close = 0x8
        case ping = 0x9
        case pong = 0xA
    }

    /// Why a connection closed.
    public enum CloseCode: Equatable, Sendable {
        /// The codes RFC 6455 defines.
        public enum Defined: UInt16, Hashable, Sendable {
            case normalClosure = 1000
            case goingAway = 1001
            case protocolError = 1002
            case unsupportedData = 1003
            case noStatusReceived = 1005
            case abnormalClosure = 1006
            case invalidFramePayloadData = 1007
            case policyViolation = 1008
            case messageTooBig = 1009
            case mandatoryExtension = 1010
            case internalServerError = 1011
            case tlsHandshake = 1015
        }

        case protocolCode(NWProtocolWebSocket.CloseCode.Defined)
        /// 3000–3999.
        case applicationCode(UInt16)
        /// 4000–4999.
        case privateCode(UInt16)

        /// Throws `NWError.posix(.EINVAL)` for a code outside the ranges.
        public init(rawValue: UInt16) throws {
            if let defined = Defined(rawValue: rawValue) { self = .protocolCode(defined) }
            else if (3000...3999).contains(rawValue) { self = .applicationCode(rawValue) }
            else if (4000...4999).contains(rawValue) { self = .privateCode(rawValue) }
            else { throw NWError.posix(.EINVAL) }
        }

        var rawValue: UInt16 {
            switch self {
            case .protocolCode(let code): code.rawValue
            case .applicationCode(let code), .privateCode(let code): code
            }
        }
    }

    /// A server's answer to a client's opening request.
    public struct Response: Sendable {
        public enum Status: Hashable, Sendable {
            case accept, reject
        }

        public let status: NWProtocolWebSocket.Response.Status
        public let subprotocol: String?
        public let additionalHeaders: [(name: String, value: String)]?

        public init(status: NWProtocolWebSocket.Response.Status, subprotocol: String?, additionalHeaders: [(name: String, value: String)]? = nil) {
            self.status = status
            self.subprotocol = subprotocol
            self.additionalHeaders = additionalHeaders
        }
    }

    public class Options: NWProtocolOptions, @unchecked Sendable {
        /// Answer pings with pongs without passing them to the app.
        public var autoReplyPing = false
        /// The largest message accepted; 0 means no limit.
        public var maximumMessageSize = 0
        /// Frame messages without the HTTP opening handshake.
        public var skipHandshake = false
        var additionalHeaders: [(name: String, value: String)] = []
        var subprotocols: [String] = []
        var clientRequestHandler: (queue: DispatchQueue, handler: @Sendable ([String], [(name: String, value: String)]) -> NWProtocolWebSocket.Response)?

        public init(_ version: NWProtocolWebSocket.Version = .version13) {
            super.init(definition: NWProtocolWebSocket.definition)
        }

        /// Headers a client sends with its request, or a server with its response.
        public func setAdditionalHeaders(_ headers: [(name: String, value: String)]) { additionalHeaders = headers }

        /// The subprotocols a client offers (`Sec-WebSocket-Protocol`).
        public func setSubprotocols(_ subprotocols: [String]) { self.subprotocols = subprotocols }

        /// On a listener, decides each client's request from its subprotocols and headers.
        @preconcurrency
        public func setClientRequestHandler(_ queue: DispatchQueue, handler: @escaping @Sendable ([String], [(name: String, value: String)]) -> NWProtocolWebSocket.Response) {
            clientRequestHandler = (queue, handler)
        }
    }

    /// A message's frame kind, and for the connection the server's choices.
    public class Metadata: NWProtocolMetadata, @unchecked Sendable {
        public final let opcode: NWProtocolWebSocket.Opcode
        /// The code a close frame carries (or will).
        public var closeCode: NWProtocolWebSocket.CloseCode = .protocolCode(.normalClosure)
        var pongHandler: (queue: DispatchQueue, handler: @Sendable (NWError?) -> Void)?
        var subprotocol: String?
        var serverHeaders: [(String, String)]?

        public init(opcode: NWProtocolWebSocket.Opcode) {
            self.opcode = opcode
            super.init(definition: NWProtocolWebSocket.definition)
        }

        /// For a ping being sent: called when its pong comes, or with an error when the connection ends first.
        @preconcurrency
        public func setPongHandler(_ queue: DispatchQueue, handler: @escaping @Sendable (NWError?) -> Void) {
            pongHandler = (queue, handler)
        }

        /// The subprotocol the server chose, on the connection's metadata.
        public var selectedSubprotocol: String? { subprotocol }
        /// The headers of the server's response, on the connection's metadata.
        public var additionalServerHeaders: [(String, String)]? { serverHeaders }
    }
}
