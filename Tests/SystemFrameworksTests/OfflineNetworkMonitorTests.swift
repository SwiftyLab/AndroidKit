import Dispatch
import Foundation
@testable import Network
import Testing
import UIKitPlatform

extension NetworkConnectionTests {
    @Suite(.serialized) struct OfflineNetworkMonitorTests {
        private final class OfflineTransport: TLSService, @unchecked Sendable {
            let hosts = Inbox<String>()

            func open(host: String, port: UInt16, timeout: Int) throws(TLSStreamError) -> any TLSStream {
                hosts.put(host)
                throw TLSStreamError(.handshake, "No local peer")
            }
        }

        @Test(.sharedState) func offlineMonitorAllowsLinkLocalDestinationsWithoutRoutingOtherAddresses() throws {
            let monitor = NetworkServices.connectivityOverride
            let service = NetworkServices.tlsOverride
            let transport = OfflineTransport()
            NetworkServices.connectivityOverride = FakeConnectivity(NetworkPathSnapshot(isSatisfied: false))
            NetworkServices.tlsOverride = transport
            defer {
                NetworkServices.connectivityOverride = monitor
                NetworkServices.tlsOverride = service
            }
            for literal in ["169.254.8.2", "fe80::2", "192.0.2.7", "2001:db8::9"] {
                let parameters = NWParameters(tls: NWProtocolTLS.Options(), tcp: NWProtocolTCP.Options())
                parameters.preferNoProxies = true
                let connection = NWConnection(host: NWEndpoint.Host(literal), port: 4096, using: parameters)
                let states = Inbox<NWConnection.State>()
                connection.stateUpdateHandler = { states.put($0) }
                connection.start(queue: DispatchQueue(label: "test.local.handshake"))
                defer { connection.cancel() }
                let terminal = try #require(states.wait {
                    switch $0 {
                    case .failed, .waiting: return true
                    default: return false
                    }
                })
                if literal == "169.254.8.2" || literal == "fe80::2" {
                    #expect(terminal == .failed(.tls(-9824)))
                } else {
                    #expect(terminal == .waiting(.posix(.ENETDOWN)))
                }
            }
            #expect(transport.hosts.all.count == 2)
        }

        @Test func anEmptyPingIsAcknowledgedSeparatelyFromTheFollowingPayload() async throws {
            let host = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)
            let options = NWParametersBuilder.parameters { WebSocket { TCP() }.autoReplyPing(true) }.localEndpoint(host)
            let listener = try NetworkListener(using: options)
            let server = Task {
                try await listener.run { peer in
                    let (request, details) = try await peer.receive()
                    #expect(details.opcode == .binary)
                    try await peer.send(request)
                }
            }
            defer { server.cancel() }
            for _ in 0..<200 {
                if let port = listener.port, port != .any { break }
                try await Task.sleep(nanoseconds: 50_000_000)
            }
            let port = try #require(listener.port)
            try #require(port != .any)
            let target = NWEndpoint.hostPort(host: .ipv4(.loopback), port: port)
            let client = NetworkConnection(to: target, using: options)
            let watchdog = Task {
                do { try await Task.sleep(nanoseconds: 10_000_000_000) } catch { return }
                client.cancel()
            }
            defer { watchdog.cancel(); client.cancel() }
            async let response = client.receive()
            try await client.ping(Optional<Data>.none)
            try await client.send(Data([10, 11]))
            let (bytes, metadata) = try await response
            #expect(bytes == Data([10, 11]))
            #expect(metadata.opcode == .binary && metadata.isComplete)
        }
    }
}

extension ServiceDiscoveryTests {
    @Suite(.serialized) struct EmptyAdvertisementTests {
        @Test(.sharedState) func missingTextRecordRegistersAnEmptyAttributeList() throws {
            let previous = NetworkServices.serviceDiscoveryOverride
            let discovery = FakeServiceDiscovery()
            NetworkServices.serviceDiscoveryOverride = discovery
            defer { NetworkServices.serviceDiscoveryOverride = previous }
            let settings = NWParameters.tcp
            settings.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
            let service = NWListener.Service(name: "Shelf", type: "_shelf._tcp")
            let listener = try NWListener(service: service, using: settings)
            let events = Inbox<String>()
            listener.serviceRegistrationUpdateHandler = { change in
                if case .add = change { events.put("added") }
                if case .remove = change { events.put("removed") }
            }
            listener.newConnectionHandler = { $0.cancel() }
            listener.start(queue: DispatchQueue(label: "test.empty.advertisement"))
            defer { listener.cancel() }
            try #require(events.wait() == "added")
            let registration = try #require(discovery.registered.first)
            #expect(registration.name == "Shelf")
            #expect(registration.attributes.isEmpty)
            #expect(registration.port == listener.port?.rawValue)
            listener.cancel()
            #expect(events.wait { $0 == "removed" } != nil)
            #expect(discovery.unregistered.count == 1)
        }
    }
}
