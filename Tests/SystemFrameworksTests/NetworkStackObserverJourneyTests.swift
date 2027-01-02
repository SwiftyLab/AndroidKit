import Foundation
@testable import Network
import Testing

@Suite struct NetworkStackObserverJourneyTests {
    private struct Length: FramerProtocol {
        static var definition: NWProtocolFramer.Definition { LengthPrefixFramer.definition }
    }

    @Test func messageLayersKeepTheirFramingAndTransport() throws {
        let stream = NWParametersBuilder.parameters { Framer(using: Length.self) { TCP() } }.parameters
        let datagram = NWParametersBuilder.parameters { Framer(using: Length.self) { UDP() } }.parameters
        for stack in [stream, datagram] {
            let framer = try #require(stack.framerOptions.first)
            #expect(framer.definition == LengthPrefixFramer.definition)
        }
        #expect(stream.defaultProtocolStack.transportProtocol is NWProtocolTCP.Options)
        #expect(datagram.defaultProtocolStack.transportProtocol is NWProtocolUDP.Options)
        let upgraded = NWParametersBuilder.parameters {
            WebSocket { Framer<Length> { UDP() } }.autoReplyPing(true)
        }.parameters
        #expect(upgraded.webSocketOptions?.autoReplyPing == true)
        #expect(upgraded.framerOptions.count == 1)
        #expect(upgraded.defaultProtocolStack.transportProtocol is NWProtocolUDP.Options)
    }

    @Test func headerFieldsUseTheSelectedIntegerWidths() throws {
        let standard = NWParametersBuilder.parameters { TLV { UDP() } }.parameters
        let compact = NWParametersBuilder.parameters { TLV(type: UInt8.self, length: UInt16.self) { TCP() } }.parameters
        let wide = NWParametersBuilder.parameters { TLV(type: UInt16.self, length: UInt64.self) { UDP() } }.parameters
        for (stack, type, length) in [(standard, 4, 4), (compact, 1, 2), (wide, 2, 8)] {
            let header = try #require(stack.framerOptions.first)
            #expect(header.definition == TLVFramer.definition)
            #expect(header[HeaderFramer.typeSizeKey] as? Int == type)
            #expect(header[HeaderFramer.lengthSizeKey] as? Int == length)
        }
    }

    @Test func asymmetricJSONAddsLengthFramingOnlyForStreams() {
        let stream = NWParametersBuilder.parameters {
            Coder(receiving: String.self, sending: Int.self, using: .json) { TCP() }
        }.parameters
        let datagram = NWParametersBuilder.parameters {
            Coder(receiving: String.self, sending: Int.self, using: .json) { UDP() }
        }.parameters
        #expect(stream.framerOptions.map(\.definition) == [CoderFramer.definition])
        #expect(datagram.framerOptions.isEmpty)
        #expect(datagram.defaultProtocolStack.transportProtocol is NWProtocolUDP.Options)
    }
}
