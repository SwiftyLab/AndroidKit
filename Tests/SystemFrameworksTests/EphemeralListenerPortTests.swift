import Dispatch
import Network
import Testing

@Suite struct EphemeralListenerPortTests {
    @Test func ephemeralListenerReportsItsAssignedPortOnlyAfterBinding() throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        let listener = try NWListener(using: parameters, on: .any)
        defer { listener.cancel() }
        #expect(listener.port == nil)
        let states = Inbox<NWListener.State>()
        listener.stateUpdateHandler = { states.put($0) }
        listener.newConnectionHandler = { $0.cancel() }
        listener.start(queue: DispatchQueue(label: "test.ephemeral-listener"))
        try #require(states.wait { $0 == .ready } == .ready)
        let port = try #require(listener.port)
        #expect(port.rawValue != 0)
    }
}
