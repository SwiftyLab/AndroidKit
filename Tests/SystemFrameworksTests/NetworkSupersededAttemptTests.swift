import Dispatch
import Foundation
@testable import Network
import Testing

extension NetworkConnectionTests {
    @Suite struct NetworkSupersededAttemptTests {
        /// A local peer trying to negotiate an unsupported protocol. Its Unix socket
        /// disappears before the server tries the next connection.
        private final class UpgradePeer: Channel {
            let descriptor: Int32? = nil
            let localEndpoint: NWEndpoint? = nil
            let remoteEndpoint: NWEndpoint? = .unix(path: "absent-\(UUID().uuidString).sock")
            let isDatagram = false
            let responses = Inbox<String>()
            let closed = DispatchSemaphore(value: 0)

            func read(maximum: Int) -> ChannelRead {
                let request = [
                    "GET /feed HTTP/1.1", "Host: localhost", "Upgrade: websocket", "Connection: Upgrade",
                    "Sec-WebSocket-Key: AAECAwQFBgcICQoLDA0ODw==", "Sec-WebSocket-Version: 13",
                    "Sec-WebSocket-Protocol: legacy", "", ""
                ]
                return .data(Data(request.joined(separator: "\r\n").utf8))
            }

            func write(_ data: Data) -> NWError? {
                responses.put(String(decoding: data, as: UTF8.self))
                return nil
            }

            func shutdownWrite() {}
            func close() { closed.signal() }
        }

        @Test(.sharedState) func rejectedUpgradeCannotFailTheReplacementEndpoint() throws {
            let peer = UpgradePeer()
            let options = NWProtocolWebSocket.Options()
            let parameters = NWParameters.tcp
            parameters.defaultProtocolStack.applicationProtocols.insert(options, at: 0)
            let connection = NWConnection(accepted: peer, parameters: parameters)
            let queue = DispatchQueue(label: "connection.endpoint.retry")
            let states = Inbox<NWConnection.State>()
            let waiting = DispatchSemaphore(value: 0)
            connection.stateUpdateHandler = { state in
                states.put(state)
                if case .waiting = state { waiting.signal() }
            }
            options.setClientRequestHandler(queue) { [weak connection] protocols, _ in
                #expect(protocols == ["legacy"])
                // Replace the endpoint while the original handshake is still being decided.
                connection?.cancelCurrentEndpoint()
                return .init(status: .reject, subprotocol: nil)
            }
            connection.start(queue: queue)
            defer { connection.cancel() }
            try #require(peer.closed.wait(timeout: .now() + 5) == .success)
            #expect(peer.responses.all.first?.hasPrefix("HTTP/1.1 400 ") == true)
            try #require(waiting.wait(timeout: .now() + 5) == .success)
            let unavailable = connection.state
            connection.restart()
            try #require(waiting.wait(timeout: .now() + 5) == .success)
            #expect(connection.currentPath == nil)
            connection.cancel()
            try #require(states.wait(where: { $0 == .cancelled }) != nil)
            #expect(states.all == [.preparing, unavailable, .preparing, unavailable, .cancelled])
        }

        private final class LocalGroup: NWGroupDescriptor {
            let members: [NWEndpoint] = [.hostPort(host: .ipv4(.loopback), port: 4050)]
            let released: DispatchSemaphore

            init(released: DispatchSemaphore) { self.released = released }
            deinit { released.signal() }
        }

        @Test func simultaneousGroupCancellationReleasesTheDescriptorOnceStartupFinishes() throws {
            let released = DispatchSemaphore(value: 0)
            let states = Inbox<NWConnectionGroup.State>()
            let queue = DispatchQueue(label: "connection.group.teardown")
            // An unsupported descriptor fails locally without opening a multicast socket.
            // Either startup or cancellation may win, but cancellation is terminal.
            do {
                let group = NWConnectionGroup(with: LocalGroup(released: released), using: .udp)
                group.stateUpdateHandler = { states.put($0) }
                group.start(queue: queue)
                DispatchQueue.concurrentPerform(iterations: 8) { _ in group.cancel() }
                #expect(group.state == .cancelled)
                #expect(group.currentPath == nil)
            }
            try #require(released.wait(timeout: .now() + 5) == .success)
            queue.sync {}
            #expect(states.all.filter { $0 == .cancelled }.count == 1)
            #expect(!states.all.contains(.ready))
            #expect(states.all.count <= 2)
        }
    }
}
