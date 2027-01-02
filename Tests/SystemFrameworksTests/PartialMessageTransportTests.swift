import Foundation
@testable import Network
import Testing

/// Delivers a header before any bytes. A real end of stream would be complete.
private final class HeaderChannel<Layer: NetworkProtocolOptions>: NetworkChannel<Layer>, @unchecked Sendable {
    private let frame: NetworkReceived

    init(metadata: [NWProtocolMetadata], data: Data? = nil) {
        let context = NWConnection.ContentContext(identifier: "fragment", metadata: metadata)
        frame = NetworkReceived(data: data, context: context, isComplete: data != nil)
        let endpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: 9001)
        super.init(connection: NWConnection(to: endpoint, using: .udp))
    }

    override func receiveWholeMessage() async throws -> NetworkReceived { frame }
}

@Suite struct PartialMessageTransportTests {
    private struct Header: FramerProtocol {
        static var definition: NWProtocolFramer.Definition { LengthPrefixFramer.definition }
    }

    @Test func datagramsAndFramersKeepProtocolMetadataBeforeThePayloadArrives() async throws {
        let udp = NWProtocolUDP.Metadata()
        let (bytes, datagram) = try await HeaderChannel<UDP>(metadata: [udp]).receive()
        #expect(bytes.isEmpty)
        #expect(datagram.other.first === udp)

        let item = NWProtocolFramer.Message(definition: TLVFramer.definition)
        item[HeaderFramer.typeKey] = 19
        item[HeaderFramer.lengthKey] = 42
        let (payload, record) = try await HeaderChannel<TLV>(metadata: [item, udp]).receive()
        #expect(payload.isEmpty)
        #expect(record.type == 19 && record.length == 42)
        #expect(!record.isComplete && !record.lastMessage)
        #expect(record.other.count == 1 && record.other.first === udp)

        let prefix = NWProtocolFramer.Message(definition: Header.definition)
        prefix["sequence"] = 37
        let (body, info) = try await HeaderChannel<Framer<Header>>(metadata: [prefix]).receive()
        #expect(body.isEmpty && !info.isComplete)
        #expect(info.framer["sequence"] as? Int == 37)
        #expect(info.other.isEmpty)
    }

    @Test func websocketPartialReadsKeepOpcodeAndCompletionState() async throws {
        let header = NWProtocolWebSocket.Metadata(opcode: .text)
        let channel = HeaderChannel<WebSocket>(metadata: [header])
        let (bytes, info) = try await channel.receive()
        #expect(bytes.isEmpty)
        #expect(info.opcode == .text && !info.isComplete)
        try await channel.startReceive { read in
            let (fragment, details) = try await read(1, 16)
            #expect(fragment.isEmpty)
            #expect(!details.lastMessage && !details.isComplete)
            #expect(details.opcode == .text)
        }
    }

    @Test func codedMessagesRejectMissingJSONButDecodeAnExplicitEmptyArray() async throws {
        typealias JSONChannel = HeaderChannel<Coder<[Int], [Int], NetworkJSONCoder>>
        let partial = JSONChannel(metadata: [])
        await #expect(throws: DecodingError.self) { _ = try await partial.receive() }
        let complete = JSONChannel(metadata: [], data: Data("[]".utf8))
        let (array, info) = try await complete.receive()
        #expect(array.isEmpty)
        #expect(info.isComplete && !info.lastMessage)
    }
}
