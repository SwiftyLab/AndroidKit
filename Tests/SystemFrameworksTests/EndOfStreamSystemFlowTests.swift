import Foundation
@testable import Network
import Testing

@Suite struct EndOfStreamSystemFlowTests {
    @Test func missingNextFrameDistinguishesExactReadsFromStreamCompletion() async throws {
        let local = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)
        let options = NWParametersBuilder.parameters { TCP() }.localEndpoint(local)
        let listener = try NetworkListener(using: options)
        let server = Task {
            try await listener.run { peer in
                let (request, _) = try await peer.receive(exactly: 1)
                try await peer.send(request, endOfStream: true)
            }
        }
        defer { server.cancel() }
        for _ in 0..<200 {
            if let port = listener.port, port != .any { break }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        let port = try #require(listener.port)
        try #require(port != .any)
        let destination = NWEndpoint.hostPort(host: .ipv4(.loopback), port: port)
        try await withNetworkConnection(to: destination, using: options) { client in
            let timeout = Task {
                do { try await Task.sleep(nanoseconds: 10_000_000_000) } catch { return }
                client.cancel()
            }
            defer { timeout.cancel() }
            try await client.send(Data([17]))
            let (reply, _) = try await client.receive(exactly: 1)
            #expect(reply == Data([17]))
            do {
                _ = try await client.receive(exactly: 1)
                Issue.record("An exact read after the final byte must fail")
            } catch let error as NWError {
                #expect(error == .posix(.ENODATA))
            }
            let (end, metadata) = try await client.receive(atLeast: 1, atMost: 8)
            #expect(end.isEmpty && metadata.endOfStream)
        }
    }
}
