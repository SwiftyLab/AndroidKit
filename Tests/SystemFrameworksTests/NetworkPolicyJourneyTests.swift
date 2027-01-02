import Foundation
@testable import Network
import Testing

@Suite struct NetworkPolicyJourneyTests {
    @Test func changingAServiceRecordKeepsTheListenerAndBrowserIndependent() throws {
        let fields: [String: Data] = ["name": Data("Local".utf8), "version": Data([0xff, 0xfe])]
        let record = NWTXTRecord(fields)
        #expect(record.dataDictionary == fields)
        let restored = NWTXTRecord(record.entries)
        #expect(restored == record)
        #expect(restored["name"] == "Local")
        var service = NWListener.Service(name: "Timetable", type: "_schedule._tcp", domain: "local.")
        service.txtRecordObject = restored
        let listener = try NWListener(service: service, using: .tcp)
        defer { listener.cancel() }
        #expect(listener.service?.txtRecordObject == record && listener.service?.name == "Timetable")
        listener.newConnectionLimit = 4
        listener.newConnectionGroupHandler = { _ in }
        #expect(listener.newConnectionLimit == 4 && listener.newConnectionGroupHandler != nil)
        #expect(listener.state == .setup && listener.stateUpdateHandler == nil && listener.queue == nil)
        #expect(listener.serviceRegistrationUpdateHandler == nil)
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: service.type, domain: service.domain), using: .tcp)
        defer { browser.cancel() }
        #expect(browser.state == .setup && browser.queue == nil)
        #expect(browser.stateUpdateHandler == nil && browser.browseResultsChangedHandler == nil)
    }

    @Test func aScopedHostAndItsPathUseTheSameInterface() throws {
        let device = NWInterface(type: .loopback, name: "lo")
        let host = NWEndpoint.Host.name("localhost", device)
        let port: NWEndpoint.Port = 7400
        let endpoint = NWEndpoint.hostPort(host: host, port: port)
        #expect(host.interface == device && endpoint.interface == device && port.rawValue == 7400)
        let monitor = NWPathMonitor(requiredInterfaceType: .loopback)
        monitor.currentPath = NWPath(status: .satisfied, availableInterfaces: [device], localEndpoint: endpoint)
        #expect(monitor.currentPath.availableInterfaces == [device])
        #expect(monitor.pathUpdateHandler == nil && monitor.cancelHandler == nil)
        monitor.cancel()
        let ip = NWProtocolIP.Metadata().ecn(.ect1).serviceClass(.interactiveVoice)
        #expect(ip.ecn == .ect1 && ip.serviceClass == .interactiveVoice)
        #expect(NWProtocolIP.definition.name == "ip")
        let compatible = try #require(IPv6Address("::192.0.2.5"))
        #expect(compatible.isIPv4Compatabile && !compatible.isIPv4Mapped)
        let connection = NWConnection(to: endpoint, using: .tcp)
        defer { connection.cancel() }
        #expect(connection.queue == nil && connection.stateUpdateHandler == nil && connection.pathUpdateHandler == nil)
        #expect(connection.viabilityUpdateHandler == nil && connection.betterPathUpdateHandler == nil)
    }

    @Test func anAddressScopedToAnInterfaceThatCantExistDoesntParse() {
        // A scope that isn't an interface's name or index makes the whole address invalid, as on iOS.
        #expect(IPv4Address("10.0.0.1%-3") == nil)
        #expect(IPv6Address("fe80::1%-1") == nil)
        #expect(IPv6Address("fe80::1%99999999999") == nil)
        #expect(IPv6Address("fe80::1%") == nil)
        #expect(IPv6Address("fe80::1%1")?.interface?.index == 1)
    }

    @Test func aTXTRecordFromTheNetworkReadsAsOnIOS() {
        func entry(_ text: String) -> [UInt8] { [UInt8(text.utf8.count)] + Array(text.utf8) }
        // A key alone has no value to list; with `=`, an empty one.
        let flags = NWTXTRecord(Data(entry("beta") + entry("tag=")))
        #expect(flags.dictionary == ["tag": ""])
        #expect(flags.getEntry(for: "beta") == NWTXTRecord.Entry.none)
        // A repeated key takes its last value, whatever its case.
        #expect(NWTXTRecord(Data(entry("room=1") + entry("ROOM=2"))).dictionary == ["room": "2"])
        // Keys are whatever comes before `=`: spaces, control characters, UTF-8, or nothing.
        #expect(NWTXTRecord(Data(entry("a b=1") + [3, 1, UInt8(ascii: "="), UInt8(ascii: "2")] + entry("é=3") + entry("=4"))).dictionary
                == ["a b": "1", "\u{01}": "2", "é": "3", "": "4"])
        // The record gives back the bytes it came from, an entry cut short included.
        let cut = Data(entry("v=2") + [9, UInt8(ascii: "x")])
        #expect(NWTXTRecord(cut).data == cut)
        // Once changed, it's written again: an entry that wasn't UTF-8 keeps its bytes.
        let odd = [UInt8](repeating: 0xFF, count: 90) + [UInt8(ascii: "="), UInt8(ascii: "1")]
        var record = NWTXTRecord(Data([UInt8(odd.count)] + odd))
        let added = record.setEntry(.string("2"), for: "v")
        #expect(added)
        #expect(record.data == Data([UInt8(odd.count)] + odd + entry("v=2")))
        #expect(NWTXTRecord(record.data).dictionary == record.dictionary)
    }

    @Test func anUnboundMulticastMessageHasNoReplyDestination() throws {
        let endpoint = NWEndpoint.hostPort(host: "239.10.1.1", port: 7400)
        let descriptor = try NWMulticastGroup(for: [endpoint], from: .hostPort(host: "127.0.0.1", port: 7401))
        #expect(descriptor.sourceFilter != nil && !descriptor.isUnicastDisabled)
        let group = try NWConnectionGroup(with: descriptor, using: .udp)
        defer { group.cancel() }
        group.newConnectionHandler = { _ in }
        #expect(group.newConnectionHandler != nil)
        #expect(group.stateUpdateHandler == nil && group.queue == nil)
        let message = NWConnectionGroup.Message.default
        #expect(message.path == nil && message.localEndpoint == nil)
        #expect(message.metadata(definition: NWProtocolUDP.definition) == nil)
        #expect(message.extractConnection() == nil)
    }
}
