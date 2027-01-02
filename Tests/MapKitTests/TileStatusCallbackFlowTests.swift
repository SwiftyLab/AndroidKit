#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation
import MapKit
import Testing

struct TileStatusCallbackFlowTests {
    private enum Failure: Error { case listener, timeout, response }

    // Serve one missing tile on an ephemeral loopback port. A valid HTTP response has no transport error.
    private static func respond(_ server: Int32) throws -> String {
        var pending = pollfd(fd: server, events: Int16(POLLIN), revents: 0)
        guard poll(&pending, 1, 10_000) > 0 else { throw Failure.timeout }
        let client = accept(server, nil, nil)
        guard client >= 0 else { throw Failure.listener }
        defer { _ = close(client) }
        var bytes = [UInt8](repeating: 0, count: 2048)
        var request = ""
        while !request.contains("\r\n\r\n") && request.utf8.count < 8192 {
            var readable = pollfd(fd: client, events: Int16(POLLIN), revents: 0)
            guard poll(&readable, 1, 10_000) > 0 else { throw Failure.timeout }
            let count = recv(client, &bytes, bytes.count, 0)
            guard count > 0 else { throw Failure.response }
            request += String(decoding: bytes.prefix(count), as: UTF8.self)
        }
        let response = Array("HTTP/1.1 404 Not Found\r\nContent-Length: 4\r\nConnection: close\r\n\r\nnone".utf8)
        guard send(client, response, response.count, Int32(MSG_NOSIGNAL)) == response.count else { throw Failure.response }
        return request
    }

    @Test func missingTileRejectsTheErrorPageEvenWhenTheServerReturnsBytes() async throws {
        #if canImport(Glibc)
        let kind = Int32(SOCK_STREAM.rawValue)
        #else
        let kind = SOCK_STREAM
        #endif
        let server = socket(AF_INET, kind, 0)
        guard server >= 0 else { throw Failure.listener }
        defer { _ = close(server) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = UInt32(0x7f000001).bigEndian
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { pointer in
                bind(server, pointer, size) == 0 && listen(server, 1) == 0 && getsockname(server, pointer, &size) == 0
            }
        }
        guard bound else { throw Failure.listener }
        let port = UInt16(bigEndian: address.sin_port)
        let overlay = MKTileOverlay(urlTemplate: "http://127.0.0.1:\(port)/tiles/{z}/{x}/{y}.png")
        let request = Task.detached { try Self.respond(server) }
        let result: Result<Data, Error>
        do { result = .success(try await overlay.loadTile(at: MKTileOverlayPath())) }
        catch { result = .failure(error) }
        let received = try await request.value
        #expect(received.hasPrefix("GET /tiles/0/0/0.png HTTP/"))
        switch result {
        case .failure(let error): #expect((error as? MKError)?.code == .serverFailure)
        case .success: Issue.record("The tile loader accepted an HTTP error body")
        }
        #expect(overlay.cachedTileImage(at: MKTileOverlayPath()) == nil)
    }
}
