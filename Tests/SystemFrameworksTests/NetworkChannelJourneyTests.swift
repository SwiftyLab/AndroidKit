import Foundation
@testable import Network
import Testing

@Suite(.serialized) struct NetworkChannelJourneyTests {
    private func endpoint<P>(_ listener: NetworkListener<P>) async throws -> NWEndpoint {
        for _ in 0..<200 {
            if let port = listener.port, port != .any { return .hostPort(host: "127.0.0.1", port: port) }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        throw NWError.posix(.ETIMEDOUT)
    }

    private func timeout<P>(_ connection: NetworkConnection<P>) -> Task<Void, Never> {
        Task {
            do { try await Task.sleep(nanoseconds: 10_000_000_000) } catch { return }
            connection.cancel()
        }
    }

    private let loopback = NWEndpoint.hostPort(host: "127.0.0.1", port: .any)

    @Test func structuredDatagramsCarryMetadataAndExposeTheirLoopbackPath() async throws {
        let configuration = NWParametersBuilder.parameters { UDP() }.localEndpoint(loopback)
        let states = Inbox<Bool>()
        let listener = try NetworkListener(using: configuration).newConnectionLimit(3)
            .onStateUpdate { _, state in states.put(state == .ready) }
        #expect(listener.newConnectionLimit == 3)
        let server = Task {
            try await listener.run { peer in
                let (request, _) = try await peer.receive()
                try await peer.send(request + Data([42]))
            }
        }
        defer { server.cancel() }
        let target = try await endpoint(listener)
        let client = NetworkConnection(to: target, using: configuration)
        let watchdog = timeout(client)
        defer { watchdog.cancel(); client.cancel() }
        let ready = Inbox<Bool>()
        let paths = Inbox<Bool>()
        client.onStateUpdate { _, state in ready.put(state == .ready) }
            .onPathUpdate { _, path in paths.put(path.usesInterfaceType(.loopback)) }
            .onViabilityUpdate { _, _ in }
            .onBetterPathUpdate { _, _ in }
        let request = Data([1, 2, 3])
        try await client.send(request) { NWProtocolIP.Metadata() }
        let (answer, _) = try await client.receive()
        #expect(answer == request + Data([42]))
        #expect(states.wait(where: { $0 }) == true && ready.wait(where: { $0 }) == true)
        #expect(paths.wait(where: { $0 }) == true)
        #expect(client.currentPath?.localEndpoint == client.localEndpoint && client.localEndpoint != nil)
        #expect(client.metadata(definition: NWProtocolUDP.definition) is NWProtocolUDP.Metadata)
        #expect(client.maximumDatagramSize >= request.count && client.parameters !== configuration.parameters)
        #expect(Set([client, client]).count == 1)
        client.tryNextEndpoint()
    }

    @Test func anIdempotentLengthAndPayloadReachTheSameStreamInOrder() async throws {
        let config = NWParametersBuilder.parameters { TCP() }.localEndpoint(loopback)
        let listener = try NetworkListener(using: config)
        let server = Task {
            try await listener.run { peer in
                let (size, _) = try await peer.receive(as: UInt16.self)
                let (data, _) = try await peer.receive(exactly: Int(size))
                try await peer.send(data, endOfStream: true)
            }
        }
        defer { server.cancel() }
        let target = try await endpoint(listener)
        try await withNetworkConnection(to: target, using: config) { client in
            let watchdog = timeout(client)
            defer { watchdog.cancel() }
            let payload = Data("schedule".utf8)
            client.sendIdempotent(UInt16(payload.count))
            client.sendIdempotent(payload)
            let (reply, _) = try await client.receive(exactly: payload.count)
            #expect(reply == payload && client.remoteEndpoint == target)
            // Read once more after consuming the payload. The FIN must surface as an empty
            // message, even when the caller requested a nonempty minimum.
            let (end, metadata) = try await client.receive(atLeast: 1, atMost: 16)
            #expect(end.isEmpty && metadata.endOfStream)
        }
    }

    @Test func websocketFragmentsRetainOpcodeAndCompletionAcrossReads() async throws {
        let stack = NWParametersBuilder.parameters { WebSocket { TCP() }.autoReplyPing(true) }.localEndpoint(loopback)
        let listener = try NetworkListener(using: stack)
        let server = Task {
            try await listener.run { peer in
                for _ in 0..<4 {
                    let (request, metadata) = try await peer.receive()
                    if metadata.opcode == .text { try await peer.send(String(decoding: request, as: UTF8.self)) }
                    else { try await peer.send(request) }
                }
                let (pong, acknowledgement) = try await peer.receive()
                #expect(pong == Data([2]) && acknowledgement.opcode == .pong)
                let (reason, closing) = try await peer.receive()
                #expect(reason == Data("done".utf8) && closing.opcode == .close)
            }
        }
        defer { server.cancel() }
        let target = try await endpoint(listener)
        let client = NetworkConnection(to: target, using: stack)
        let watchdog = timeout(client)
        defer { watchdog.cancel(); client.cancel() }
        try await client.startSend("train") { append in
            try await append(" 4", false)
            try await append("2", true)
        }
        try await client.startReceive { read in
            let (first, initial) = try await read(5, 5)
            let (last, final) = try await read(1, 10)
            #expect(String(decoding: first + last, as: UTF8.self) == "train 42")
            #expect(initial.opcode == .text && !initial.isComplete && final.isComplete)
        }
        // A pending read processes the automatic pong before delivering the next data frame.
        async let binary = client.receive()
        try await client.ping(Data([1]))
        try await client.startSend(Data([1])) { append in try await append(Data([2, 3]), true) }
        let (bytes, info) = try await binary
        #expect(bytes == Data([1, 2, 3]) && info.opcode == .binary)
        client.sendIdempotent("next")
        let (next, text) = try await client.receive()
        #expect(text.opcode == .text && next == Data("next".utf8))
        client.sendIdempotent(Data([9]))
        let (final, _) = try await client.receive()
        #expect(final == Data([9]))
        try await client.pong(Data([2]))
        try await client.close(reason: "done")
        let (reason, closing) = try await client.receive()
        // The automatic close reply echoes just the status code.
        #expect(closing.opcode == .close && reason.isEmpty)
    }

    @Test func unsupportedProviderReportsItsFailureBeforeOpeningASocket() async {
        struct Missing: Connectable {}
        let builder = NWParametersBuilder.parameters { TCP() }
        let channel = NetworkConnection(to: Missing(), using: builder)
        await #expect(throws: NWError.self) { try await channel.send(Data([0])) }
        #expect(channel.state == .failed(.posix(.EAFNOSUPPORT)))
    }
}
