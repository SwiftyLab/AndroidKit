#if canImport(Android)
import Android
#else
import Glibc
#endif
import Dispatch
import Foundation
@testable import Network
import Testing

/// Pause path construction before the accepted connection can publish its initial path.
private final class PausedPeer: Channel, @unchecked Sendable {
    let inspecting = DispatchSemaphore(value: 0)
    let resume = DispatchSemaphore(value: 0)
    let closed = DispatchSemaphore(value: 0)

    let isDatagram = false
    let descriptor: Int32? = nil
    let remoteEndpoint: NWEndpoint? = .hostPort(host: "127.0.0.1", port: 8041)
    var localEndpoint: NWEndpoint? {
        inspecting.signal()
        if resume.wait(timeout: .now() + 10) != .success { Issue.record("Path inspection timed out") }
        return .hostPort(host: "127.0.0.1", port: 8042)
    }

    func close() { closed.signal() }
    func shutdownWrite() {}
    func read(maximum: Int) -> ChannelRead { .end }
    func write(_ data: Data) -> NWError? { .cancelled }
}

@Suite struct AcceptedConnectionLifecycleTests {
    @Test func cancellingDuringPathConstructionDoesNotRepublishAnAcceptedConnection() throws {
        let peer = PausedPeer()
        let connection = NWConnection(accepted: peer, parameters: .tcp)
        let states = Inbox<NWConnection.State>()
        let queue = DispatchQueue(label: "accepted-cancellation")
        connection.stateUpdateHandler = { states.put($0) }
        connection.pathUpdateHandler = { _ in Issue.record("Published a path after cancellation") }
        connection.start(queue: queue)
        defer { peer.resume.signal(); connection.forceCancel() }
        try #require(peer.inspecting.wait(timeout: .now() + 5) == .success)
        try #require(states.wait(where: { $0 == .preparing }) == .preparing)
        connection.forceCancel()
        try #require(peer.closed.wait(timeout: .now() + 5) == .success)
        peer.resume.signal()
        // The stale result must dispose of the channel instead of installing it.
        try #require(peer.closed.wait(timeout: .now() + 5) == .success)
        queue.sync {}
        #expect(states.wait(where: { $0 == .cancelled }) == .cancelled)
        #expect(connection.state == .cancelled)
        #expect(connection.currentPath == nil)
    }

    @Test func anUnrecognizedSocketErrorSurfacesAsAnIOFailure() {
        let original = errno
        defer { errno = original }
        errno = Int32.max
        let failure = NWError.posix(Socket.lastError)
        errno = ECONNREFUSED
        let refused = NWError.posix(Socket.lastError)
        #expect(failure == .posix(.EIO))
        #expect(refused == .posix(.ECONNREFUSED))
    }

    @Test func transportOptionsKeepTheirDefinitionWhenTheStackIsCopied() {
        for transport: NWProtocol in [NWProtocolUDP(), NWProtocolTCP()] {
            let datagram = transport is NWProtocolUDP
            let parameters = datagram ? NWParameters.udp : NWParameters.tcp
            let copy = parameters.copy()
            let expected = datagram ? NWProtocolUDP.definition : NWProtocolTCP.definition
            #expect(copy.defaultProtocolStack.transportProtocol?.definition == expected)
            copy.defaultProtocolStack.transportProtocol = nil
            #expect(parameters.defaultProtocolStack.transportProtocol?.definition == expected)
        }
    }
}
