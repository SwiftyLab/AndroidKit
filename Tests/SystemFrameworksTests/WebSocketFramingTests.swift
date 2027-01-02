import Dispatch
import Foundation
@testable import Network
import Testing

@Suite struct WebSocketFramingTests {
    private final class Script: Channel, @unchecked Sendable {
        let descriptor: Int32? = nil
        let localEndpoint: NWEndpoint? = nil
        let remoteEndpoint: NWEndpoint? = nil
        let isDatagram = false
        let writes = Inbox<Data>()
        private let lock = NSLock()
        private var input: Data

        init(_ input: Data) { self.input = input }
        func read(maximum: Int) -> ChannelRead {
            lock.withLock {
                guard !input.isEmpty else { return .end }
                let chunk = input.prefix(maximum)
                input.removeFirst(chunk.count)
                return .data(Data(chunk))
            }
        }
        func write(_ data: Data) -> NWError? { writes.put(data); return nil }
        func shutdownWrite() {}
        func close() {}
    }

    @Test func serverResponseHeadersReachTheMetadataAndCloseCancelsOutstandingPings() throws {
        let request = "GET /feed HTTP/1.1\r\nHost: local\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n" +
                      "Sec-WebSocket-Key: AAECAwQFBgcICQoLDA0ODw==\r\nSec-WebSocket-Version: 13\r\n\r\n"
        let stream = Script(Data(request.utf8))
        let options = NWProtocolWebSocket.Options()
        options.setAdditionalHeaders([("X-Stream", "desk")])
        let channel = try WebSocketChannel.handshake(over: stream, role: .server, options: options,
                                                     path: "/feed", host: "local").get()
        let socket = try #require(channel as? WebSocketChannel)
        let handshake = try #require(stream.writes.all.first)
        #expect(String(decoding: handshake, as: UTF8.self).contains("X-Stream: desk\r\n"))
        let response = nw_ws_metadata_copy_server_response(NWCObject(socket.connectionMetadata))
        var headers: [String: String] = [:]
        nw_ws_response_enumerate_additional_headers(response) {
            headers[String(cString: $0)] = String(cString: $1)
            return true
        }
        #expect(headers == ["X-Stream": "desk"])
        let outcomes = Inbox<Bool>()
        let ping = NWProtocolWebSocket.Metadata(opcode: .ping)
        ping.setPongHandler(DispatchQueue(label: "feed.pong")) { outcomes.put($0 == .cancelled) }
        #expect(socket.writeMessage(Data([5]), metadata: [ping]) == nil)
        #expect(stream.writes.all.last == Data([0x89, 1, 5]))
        socket.close()
        #expect(outcomes.wait() == true)
    }

    @Test func largeBinaryMessageUsesExtendedLengthAndRespectsTheReceiversLimit() throws {
        let output = Script(Data())
        let options = NWProtocolWebSocket.Options()
        options.skipHandshake = true
        let sender = try WebSocketChannel.handshake(over: output, role: .server, options: options,
                                                    path: "/", host: "local").get()
        let payload = Data(repeating: 42, count: 65536)
        #expect(sender.write(payload) == nil)
        sender.close()
        let frame = try #require(output.writes.all.first)
        #expect(Array(frame.prefix(10)) == [0x82, 127, 0, 0, 0, 0, 0, 1, 0, 0])
        for limit in [65535, 65536] {
            let settings = NWProtocolWebSocket.Options()
            settings.skipHandshake = true
            settings.maximumMessageSize = limit
            let receiver = try WebSocketChannel.handshake(over: Script(frame), role: .client, options: settings,
                                                          path: "/", host: "local").get()
            defer { receiver.close() }
            switch receiver.read(maximum: payload.count) {
            case .failed(let error):
                #expect(limit < payload.count && error == .posix(.EMSGSIZE))
            case .data(let received):
                #expect(limit == payload.count && received == payload)
            default:
                Issue.record("A complete binary frame must produce data or a size failure")
            }
        }
    }
}
