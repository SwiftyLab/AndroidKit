import Dispatch
import Foundation
@testable import Network
import Testing
import UIKitPlatform

extension NetworkConnectionTests {
    @Suite(.serialized) struct NetworkTLSStreamTests {
        private final class BrokenStream: TLSStream, @unchecked Sendable {
            let localAddress: (host: String, port: UInt16)? = ("127.0.0.1", 4321)
            let remoteAddress: (host: String, port: UInt16)? = ("127.0.0.1", 9443)
            let failure: TLSStreamError
            let requestedSizes = Inbox<Int>()
            let closures = Inbox<Bool>()

            init(_ kind: TLSStreamError.Kind) { failure = TLSStreamError(kind, "stream failure") }
            func read(maximum: Int) throws(TLSStreamError) -> [UInt8]? {
                requestedSizes.put(maximum)
                throw failure
            }
            func write(_ bytes: [UInt8]) throws(TLSStreamError) { throw failure }
            func close() { closures.put(true) }
        }

        @Test func streamErrorsPropagateThroughBothSidesOfTheChannel() {
            let failures: [(TLSStreamError.Kind, NWError)] = [
                (.unknownHost, .noSuchRecord), (.refused, .posix(.ECONNREFUSED)), (.timedOut, .posix(.ETIMEDOUT)),
                (.unreachable, .posix(.EHOSTUNREACH)), (.certificate, .tls(-9807)), (.handshake, .tls(-9824)),
                (.io, .posix(.ECONNRESET))
            ]
            for (kind, expected) in failures {
                let stream = BrokenStream(kind)
                let channel = TLSChannel(stream)
                #expect(channel.localEndpoint == .hostPort(host: "127.0.0.1", port: 4321))
                #expect(channel.remoteEndpoint == .hostPort(host: "127.0.0.1", port: 9443))
                #expect(channel.write(Data([1])) == expected)
                channel.shutdownWrite()
                #expect(stream.closures.all.isEmpty)
                for maximum in [0, Int.max] {
                    if case .failed(let error) = channel.read(maximum: maximum) {
                        #expect(error == expected)
                    } else {
                        Issue.record("A failed read should expose the platform error")
                    }
                }
                #expect(stream.requestedSizes.all == [1, 1 << 20])
                channel.close()
                #expect(stream.closures.all == [true])
            }
        }

        @Test func finalTLSContextPreservesProtocolMetadataUntilTheLastFragment() {
            let tls = NWProtocolTLS.Metadata()
            let context = NWConnection.ContentContext(identifier: "receipt", isFinal: true, metadata: [tls])
            var received = NetworkReceived(data: Data([1]), context: context, isComplete: false)
            #expect(!TLS.Metadata(received: received).endOfStream)
            #expect(IP.Metadata(received: received).other.first === tls)
            received.isComplete = true
            let last = TLS.Metadata(received: received)
            #expect(last.endOfStream)
            #expect(last.other.first === tls)
        }

        private final class RejectingService: TLSService, @unchecked Sendable {
            let opens = Inbox<String>()
            func open(host: String, port: UInt16, timeout: Int) throws(TLSStreamError) -> any TLSStream {
                opens.put("\(host):\(port) timeout \(timeout)")
                throw TLSStreamError(.handshake, "peer rejected handshake")
            }
        }

        private final class ObservedNetwork: ConnectivityService, @unchecked Sendable {
            let service = FakeConnectivity(NetworkPathSnapshot(isSatisfied: true, transports: [.wifi],
                                                                interfaceName: "wlan0", hasIPv4: true, hasDNS: true))
            let installed = Inbox<Int>()
            func currentPath() -> NetworkPathSnapshot? { service.currentPath() }
            func addObserver(_ handler: @escaping @Sendable (NetworkPathSnapshot) -> Void) -> Int {
                let token = service.addObserver(handler)
                installed.put(token)
                return token
            }
            func removeObserver(_ token: Int) { service.removeObserver(token) }
        }

        @Test(.sharedState) func interfaceChangeRetriesTheHandshakeAndCancellationDrainsReceives() throws {
            let network = ObservedNetwork()
            let tls = RejectingService()
            let savedTLS = NetworkServices.tlsOverride
            let savedConnectivity = NetworkServices.connectivityOverride
            NetworkServices.tlsOverride = tls
            NetworkServices.connectivityOverride = network
            defer {
                NetworkServices.tlsOverride = savedTLS
                NetworkServices.connectivityOverride = savedConnectivity
            }
            let options = NWProtocolTCP.Options()
            options.connectionTimeout = 3
            let parameters = NWParameters(tls: NWProtocolTLS.Options(), tcp: options)
            parameters.preferNoProxies = true
            parameters.requiredInterfaceType = .cellular
            let url = try #require(URL(string: "https://127.0.0.1:9443/"))
            let connection = NWConnection(to: .url(url), using: parameters)
            let states = Inbox<NWConnection.State>()
            let reads = Inbox<NWError>()
            connection.stateUpdateHandler = { states.put($0) }
            connection.start(queue: DispatchQueue(label: "path-retry"))
            defer { if connection.state != .cancelled { connection.cancel() } }
            try #require(states.wait { $0 == .waiting(.posix(.ENETDOWN)) } != nil)
            try #require(network.installed.wait() != nil)
            #expect(tls.opens.all.isEmpty)
            connection.receiveMessage { _, _, _, error in
                if let error { reads.put(error) }
            }
            network.service.change(to: NetworkPathSnapshot(isSatisfied: true, transports: [.cellular],
                                                            interfaceName: "rmnet0", hasIPv4: true, hasDNS: true))
            try #require(states.wait { $0 == .failed(.tls(-9824)) } != nil)
            #expect(tls.opens.all == ["127.0.0.1:9443 timeout 3"])
            #expect(states.all.filter { $0 == .preparing }.count == 2)
            connection.cancel()
            #expect(states.wait { $0 == .cancelled } == .cancelled)
            #expect(reads.wait() == .cancelled)
            #expect(network.service.observerCount == 0)
        }
    }
}
