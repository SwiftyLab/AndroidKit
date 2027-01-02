import Dispatch
import Foundation
@testable import Network
import Testing
import UIKitPlatform

@Suite struct NetworkFramerMessageTests {
    private final class MemoryStream: Channel, @unchecked Sendable {
        let descriptor: Int32? = nil
        let localEndpoint: NWEndpoint? = nil
        let remoteEndpoint: NWEndpoint? = nil
        let isDatagram = false
        let output = Inbox<Data>()
        let events = Inbox<String>()
        private let lock = NSLock()
        private var remaining: Data

        init(_ bytes: Data) { remaining = bytes }
        func read(maximum: Int) -> ChannelRead {
            lock.withLock {
                guard !remaining.isEmpty else { return .end }
                let bytes = remaining.prefix(maximum)
                remaining.removeFirst(bytes.count)
                return .data(Data(bytes))
            }
        }
        func write(_ data: Data) -> NWError? { output.put(data); return nil }
        func shutdownWrite() { events.put("shutdown") }
        func close() { events.put("close") }
    }

    private final class TransparentHeader: HeaderFramer {
        override func start(framer: NWProtocolFramer.Instance) -> NWProtocolFramer.StartResult {
            framer.passThroughInput()
            framer.passThroughOutput()
            framer.scheduleWakeup(wakeupTime: .milliseconds(0))
            return .ready
        }

        override func wakeup(framer: NWProtocolFramer.Instance) {
            super.wakeup(framer: framer)
            (framer.options["wake"] as? Inbox<Bool>)?.put(true)
        }
    }

    @Test func transparentHeaderPassesBytesAndForwardsHalfClose() throws {
        let payload = Data([9, 1, 2, 3])
        let stream = MemoryStream(payload)
        let definition = NWProtocolFramer.Definition(implementation: TransparentHeader.self)
        #expect(definition.name == "Header")
        let options = NWProtocolFramer.Options(definition: definition)
        let wake = Inbox<Bool>()
        options["wake"] = wake
        let parameters = NWParameters.tcp
        parameters.defaultProtocolStack.applicationProtocols.insert(options, at: 0)
        let channel = try FramerChannel.wrap(stream, parameters: parameters).get()
        #expect(channel.descriptor == nil)
        #expect(wake.wait() == true)
        if case .data(let received) = channel.read(maximum: 16) {
            #expect(received == payload)
        } else {
            Issue.record("Expected a transparent header to pass the payload")
        }
        #expect(channel.write(payload) == nil)
        #expect(stream.output.all == [payload])
        channel.shutdownWrite()
        channel.close()
        #expect(stream.events.wait { $0 == "close" } != nil)
        #expect(stream.events.all == ["shutdown", "close"])
    }

    @Test func upgradedSocketReassemblesBinaryFragmentsAndWritesOneReply() throws {
        let stream = MemoryStream(Data([0x02, 2, 0x11, 0x22, 0x80, 1, 0x33]))
        let options = NWProtocolWebSocket.Options()
        options.skipHandshake = true
        let channel = try WebSocketChannel.handshake(over: stream, role: .client, options: options,
                                                     path: "/stream", host: "127.0.0.1").get()
        defer { channel.close() }
        #expect(channel.descriptor == nil)
        if case .data(let received) = channel.read(maximum: 16) {
            #expect(received == Data([0x11, 0x22, 0x33]))
        } else {
            Issue.record("Expected a reassembled binary message")
        }
        #expect(channel.write(Data([1, 2])) == nil)
        let frame = try #require(stream.output.all.first)
        #expect(frame.count == 8)
        #expect(frame.prefix(2) == Data([0x82, 0x82]))
        channel.shutdownWrite()
        #expect(stream.events.all.isEmpty)
    }

    @Test func compatibleIPv6AddressesExcludeTheUnspecifiedAndLoopbackHosts() throws {
        let v4 = try #require(IPv6Address("::192.0.2.15"))
        #expect(v4.isIPv4Compatabile)
        #expect(v4.asIPv4 == IPv4Address("192.0.2.15"))
        #expect(IPv6Address.loopback.asIPv4 == nil)
        #expect(IPv6Address("::")?.asIPv4 == nil)
        #expect(IPv6Address("::2")?.asIPv4 == IPv4Address("0.0.0.2"))
    }
}

extension ServiceDiscoveryTests {
    @Suite struct NetworkDiscoveryTests {
        @Test func failedBrowseReleasesThePlatformObserverExactlyOnce() {
            let discovery = FakeServiceDiscovery()
            let saved = NetworkServices.serviceDiscoveryOverride
            NetworkServices.serviceDiscoveryOverride = discovery
            defer { NetworkServices.serviceDiscoveryOverride = saved }
            let browser = NWBrowser(for: .bonjour(type: "_sample._tcp", domain: nil), using: .tcp)
            let states = Inbox<NWBrowser.State>()
            browser.stateUpdateHandler = { states.put($0) }
            browser.start(queue: DispatchQueue(label: "browse-failure"))
            discovery.emit(.failed(-65568))
            #expect(states.wait { $0 == .failed(.dns(-65568)) } != nil)
            #expect(discovery.stopped.count == 1)
            browser.cancel()
            #expect(states.wait { $0 == .cancelled } != nil)
            #expect(discovery.stopped.count == 1)
        }
    }
}
