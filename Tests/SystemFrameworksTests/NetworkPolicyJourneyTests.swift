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
