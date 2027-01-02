import Foundation
@testable import Network
import Testing

@Suite struct NetworkResolverTests {
    @Test func numericResolverRoundTripsEachFamilyThroughSocketStorage() throws {
        let v4 = try Connector.resolve(.name("127.0.0.1", nil), port: 8901, datagram: false, version: .v4).get()
        let v6 = try Connector.resolve(.name("::1", nil), port: 8901, datagram: true, version: .v6).get()
        let tcp = try #require(v4.first)
        let udp = try #require(v6.first)
        #expect(tcp.matches(SocketAddress(host: .ipv4(.loopback), port: 8901)))
        #expect(udp.matches(SocketAddress(host: .ipv6(.loopback), port: 8901)))
        #expect(!tcp.matches(udp))
        #expect(!tcp.matches(SocketAddress(host: .ipv4(.loopback), port: 8902)))
        for candidate in v4 + v6 {
            let rebuilt = try #require(candidate.withPointer { SocketAddress($0, length: $1) })
            #expect(rebuilt.endpoint == candidate.endpoint)
            #expect(rebuilt.matches(candidate))
        }
        #expect(NWInterface(named: "no-such-interface-1234") == nil)
        #expect(NWInterface(index: 0).name.isEmpty)
        if let loop = NWInterface(named: "lo") {
            #expect(NWInterface(index: loop.index).name == loop.name)
            let scoped = try #require(IPv6Address(IPv6Address.loopback.rawValue, loop))
            let bound = SocketAddress(host: .ipv6(scoped), port: 8901)
            #expect(bound.host == .ipv6(scoped))
        }
    }

    @Test func urlTargetsAndCObjectsPreservePortsAndQueries() throws {
        let url = try #require(URL(string: "wss://127.0.0.1:9010/events?a=1"))
        let endpoint = NWEndpoint.url(url)
        let target = try #require(Connector.target(of: endpoint))
        #expect(target.path == "/events?a=1")
        #expect(target.port == 9010)
        let relative = try #require(URL(string: "//127.0.0.1/"))
        #expect(Connector.target(of: .url(relative))?.port == 80)
        let box = NWCObject(endpoint)
        #expect(box.isEqual(NWCObject(endpoint)))
        #expect(box.hash == NWCObject(endpoint).hash)
        #expect(nw_endpoint_get_port(box) == 9010)
        box.value = NWEndpoint.hostPort(host: target.host, port: 80)
        #expect(!box.isEqual(NWCObject(endpoint)))
        #expect(nw_endpoint_get_port(box) == 80)
    }

    @Test func unusableDestinationsFailBeforeConnecting() throws {
        func failure(_ endpoint: NWEndpoint, _ parameters: NWParameters, cancelled: Bool = false) -> NWError? {
            switch Connector.connect(to: endpoint, using: parameters, isCancelled: { cancelled }) {
            case .failure(let error): return error
            case .success(let result):
                result.channel.close()
                Issue.record("Unexpected connection")
                return nil
            }
        }
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(String(UUID().uuidString.prefix(8))).path
        #expect(failure(.unix(path: path), .tcp) == .posix(.ENOENT))
        #expect(failure(.unix(path: String(repeating: "x", count: 120)), .udp) == .posix(.ENAMETOOLONG))
        let host = NWEndpoint.hostPort(host: "127.0.0.1", port: 9010)
        #expect(failure(host, NWParameters(dtls: NWProtocolTLS.Options())) == .tls(-9810))
        #expect(failure(host, .tcp.noProxiesPreferred(true), cancelled: true) == .cancelled)
        let noHost = try #require(URL(string: "about:blank"))
        #expect(failure(.url(noHost), .tcp) == .unknownDNS)
    }

    @Test func dnsFailuresBridgeToNSErrorWithoutLosingTheirCodes() {
        let cases: [NWError] = [.noSuchName, .noSuchRecord, .unknownDNS, .dns(-65540), .dns(-65568)]
        for error in cases {
            let nsError = error as NSError
            #expect(nsError.domain == NWError.errorDomain)
            #expect(nsError.code == error.errorCode)
        }
    }

    @Test func interfaceRulesConsiderThePrimaryTransportAndMetering() {
        let wifi = NWInterface(type: .wifi, name: "wlan0", index: 8)
        let cellular = NWInterface(type: .cellular, name: "rmnet0", index: 9)
        let path = NWPath(status: .satisfied, availableInterfaces: [wifi, cellular], isExpensive: true, isConstrained: true)
        let parameters = NWParameters.tcp
        parameters.requiredInterfaceType = .wiredEthernet
        #expect(!parameters.allows(path))
        parameters.requiredInterfaceType = .cellular
        #expect(parameters.allows(path))
        parameters.prohibitedInterfaceTypes = [.wifi]
        #expect(!parameters.allows(path))
        parameters.prohibitedInterfaceTypes = nil
        parameters.prohibitExpensivePaths = true
        #expect(!parameters.allows(path))
        parameters.prohibitExpensivePaths = false
        parameters.prohibitConstrainedPaths = true
        #expect(!parameters.allows(path))
        #expect(NWCObject(path).isEqual(NWCObject(path)))
        #expect(NWCObject(wifi).isEqual(NWCObject(wifi)))
        #expect(NWCObject(wifi).hash == NWCObject(wifi).hash)
        #expect(!NWCObject(wifi).isEqual(NWCObject(cellular)))
        let tcp = NWCObject(NWProtocolTCP.definition)
        #expect(tcp.isEqual(NWCObject(NWProtocolTCP.definition)))
        #expect(tcp.hash == NWCObject(NWProtocolTCP.definition).hash)
        #expect(!tcp.isEqual(NWCObject(NWProtocolUDP.definition)))
    }

    @Test func datagramPeerRetainsBoundariesAndClosesExactlyOnce() {
        let peer = SocketAddress(host: .ipv4(.loopback), port: 8042)
        let channel = DemuxChannel(fd: -1, peer: peer)
        let closures = Inbox<Bool>()
        channel.onClose = { closures.put(true) }
        #expect(channel.descriptor == nil)
        #expect(channel.remoteEndpoint == peer.endpoint)
        let packets = [Data(), Data([1, 2, 3])]
        for packet in packets { channel.deliver(packet) }
        channel.shutdownWrite()
        for packet in packets {
            if case .data(let payload) = channel.read(maximum: 1) {
                #expect(payload == packet)
            } else {
                Issue.record("Lost datagram")
            }
        }
        channel.close()
        channel.close()
        channel.deliver(Data([4]))
        #expect(closures.all == [true])
        #expect(channel.write(Data()) == .cancelled)
        if case .failed(let error) = channel.read(maximum: 1) {
            #expect(error == .cancelled)
        } else {
            Issue.record("A closed peer accepted a packet")
        }
    }
}
