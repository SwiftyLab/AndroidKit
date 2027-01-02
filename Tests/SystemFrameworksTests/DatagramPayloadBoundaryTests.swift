import Foundation
@testable import Network
import Testing

@Suite struct DatagramPayloadBoundaryTests {
    @Test func metadataOnlyPacketIsEmptyForDatagramsButNotAValidJSONDocument() throws {
        let destination = NWEndpoint.hostPort(host: .ipv4(.loopback), port: 9001)
        let datagrams = NetworkConnection(to: destination) { UDP() }
        let decoded = NetworkConnection(to: destination) { Coder([Int].self, using: .json) { UDP() } }
        defer {
            datagrams.cancel()
            decoded.cancel()
        }
        let context = NWConnection.ContentContext(identifier: "observations", metadata: [NWProtocolUDP.Metadata()])
        var frame = NetworkReceived(data: nil, context: context, isComplete: true)
        #expect(!frame.endOfStream)
        #expect(try datagrams.content(of: frame).isEmpty)
        #expect(throws: DecodingError.self) { try decoded.content(of: frame) }

        let payload = Data("[2,3,5]".utf8)
        frame.data = payload
        #expect(try datagrams.content(of: frame) == payload)
        #expect(try decoded.content(of: frame) == [2, 3, 5])
    }
}
