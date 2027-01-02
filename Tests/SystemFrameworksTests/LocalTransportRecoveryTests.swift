import Dispatch
import Foundation
@testable import Network
import Testing

@Suite(.serialized) struct LocalTransportRecoveryTests {
    @Test func datagramFlushCombinesFragmentsAndPreservesMetadataOnlyMessages() throws {
        let queue = DispatchQueue(label: "test.datagram.flush")
        let parameters = NWParameters.udp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        parameters.acceptLocalOnly = true
        let listener = try NWListener(using: parameters, on: .any)
        let ready = Inbox<NWListener.State>()
        let incoming = Inbox<NWConnection>()
        listener.stateUpdateHandler = { ready.put($0) }
        listener.newConnectionHandler = { incoming.put($0) }
        listener.start(queue: queue)
        defer { listener.cancel() }
        try #require(ready.wait { $0 == .ready } == .ready)
        let port = try #require(listener.port)
        let client = NWConnection(host: .ipv4(.loopback), port: port, using: .udp)
        let states = Inbox<NWConnection.State>()
        client.stateUpdateHandler = { states.put($0) }
        client.start(queue: queue)
        defer { client.cancel() }
        try #require(states.wait { $0 == .ready } == .ready)

        client.send(content: Data([4, 8]), isComplete: false, completion: .idempotent)
        client.send(content: nil, completion: .idempotent)
        let peer = try #require(incoming.wait())
        peer.start(queue: queue)
        defer { peer.cancel() }
        let context = NWConnection.ContentContext(identifier: "empty", metadata: [NWProtocolIP.Metadata()])
        client.send(content: nil, completion: .idempotent)
        client.send(content: nil, contentContext: context, completion: .idempotent)
        client.send(content: Data([16]), completion: .idempotent)

        let sent = Inbox<Data>()
        let received = Inbox<Data>()
        for _ in 0..<3 {
            peer.receiveMessage { data, _, complete, error in
                guard complete, error == nil, let data else { return }
                sent.put(data)
                peer.send(content: data, completion: .idempotent)
            }
            client.receiveMessage { data, _, complete, error in
                if complete, error == nil, let data { received.put(data) }
            }
        }
        try #require(received.wait { $0 == Data([16]) } != nil)
        #expect(sent.all == [Data([4, 8]), Data(), Data([16])])
        #expect(received.all == sent.all)
    }

    @Test func discoveryAdditionAndRemovalHaveAnEmptySideAndSnapshotTheRecord() throws {
        let endpoint = NWEndpoint.service(name: "Shelf", type: "_shelf._tcp", domain: "local.", interface: nil)
        let record = NWTXTRecord(["id": "7"])
        ServiceTXTRecords.set(record, for: endpoint)
        let result = NWBrowser.Result(endpoint: endpoint, metadata: .bonjour(record))
        let present = NWCObject(NWCBrowseResult(result: result))
        let absent = NWCObject(NWCBrowseResult(result: nil))
        #expect(nw_browse_result_get_interfaces_count(absent) == 0)
        nw_browse_result_enumerate_interfaces(absent) { _ in
            Issue.record("A removed service should have no interfaces")
            return false
        }
        #expect(nw_browse_result_get_changes(absent, present) == nw_browse_result_change_t(nw_browse_result_change_result_added))
        #expect(nw_browse_result_get_changes(present, absent) == nw_browse_result_change_t(nw_browse_result_change_result_removed))
        let service = nw_browse_result_copy_endpoint(present)
        let saved = try #require(nw_endpoint_copy_txt_record(service))
        ServiceTXTRecords.set(NWTXTRecord(["id": "8"]), for: endpoint)
        #expect(nw_txt_record_is_equal(saved, nw_browse_result_copy_txt_record_object(present)))
        #expect(!nw_txt_record_is_equal(saved, nw_endpoint_copy_txt_record(service)))
    }

    @Test func customGroupsCannotBeExtendedWithMulticastEndpoints() {
        final class FixedGroup: NWGroupDescriptor {
            let members: [NWEndpoint] = [.hostPort(host: .ipv4(.loopback), port: 4100)]
        }
        let group = NWCObject(FixedGroup())
        #expect(!nw_group_descriptor_add_endpoint(group, nw_endpoint_create_host("239.0.0.1", "4200")))
        var ports: [UInt16] = []
        nw_group_descriptor_enumerate_endpoints(group) { endpoint in
            ports.append(nw_endpoint_get_port(endpoint))
            return true
        }
        #expect(ports == [4100])
    }

    @Test func missingEndpointsRejectDefaultFramesAndEmptyControlMessages() async {
        struct Missing: Connectable {}
        struct Header: FramerProtocol {
            static var definition: NWProtocolFramer.Definition { LengthPrefixFramer.definition }
        }
        let framed = NetworkConnection(to: Missing()) { Framer<Header> { TCP() } }
        let socket = NetworkConnection(to: Missing()) { WebSocket { TCP() } }
        defer { framed.cancel(); socket.cancel() }
        await #expect(throws: NWError.self) { try await framed.send(Data([9])) }
        await #expect(throws: NWError.self) { try await socket.pong(nil as Data?) }
        await #expect(throws: NWError.self) { try await socket.close() }
        #expect(framed.state == .failed(.posix(.EAFNOSUPPORT)))
        #expect(socket.state == .failed(.posix(.EAFNOSUPPORT)))
    }
}

#if canImport(Android)
import Android
#else
import Glibc
#endif

extension LocalTransportRecoveryTests {
    @Test func writingToAnUnconnectedStreamPropagatesTheSocketError() throws {
        let descriptor = try Connector.makeSocket(family: AF_INET, datagram: false, parameters: .tcp).get()
        let channel = SocketChannel(fd: descriptor, datagram: false)
        defer { channel.close() }
        let failure = try #require(channel.write(Data([42])))
        #expect(failure == .posix(.EPIPE) || failure == .posix(.ENOTCONN))
        channel.close()
        #expect(channel.write(Data([42])) == .cancelled)
    }

    @Test func loopbackGroupDeliversTruncatedAndEmptyDatagramsThroughTheCHandler() throws {
        let descriptor = try NWMulticastGroup(for: [.hostPort(host: "239.255.42.99", port: .any)])
        let group = NWConnectionGroup(with: descriptor, using: .udp)
        let wrapper = NWCObject(NWCGroup(group))
        let states = Inbox<NWConnectionGroup.State>()
        let packets = Inbox<Data>()
        let completions = Inbox<Bool>()
        group.stateUpdateHandler = { states.put($0) }
        nw_connection_group_set_receive_handler(wrapper, 2, false) { content, context, complete in
            #expect(nw_connection_group_copy_remote_endpoint_for_message(wrapper, context) != nil)
            #expect(nw_connection_group_copy_path_for_message(wrapper, context) != nil)
            completions.put(complete)
            packets.put(content.map { Data($0) } ?? Data())
        }
        defer {
            nw_connection_group_set_receive_handler(wrapper, 2, false, nil)
            group.cancel()
        }
        group.start(queue: DispatchQueue(label: "test.group.bridge"))
        try #require(states.wait { $0 == .ready } == .ready)
        guard case .hostPort(_, let port)? = group.currentPath?.localEndpoint else {
            Issue.record("The ready group must expose its bound port")
            return
        }
        let loopback = NWEndpoint.hostPort(host: .ipv4(.loopback), port: port)
        group.send(content: Data([3, 5, 7]), to: loopback) { error in #expect(error == nil) }
        try #require(packets.wait() == Data([3, 5]))
        group.send(content: nil, to: loopback) { error in #expect(error == nil) }
        try #require(packets.wait { $0.isEmpty } != nil)
        #expect(completions.all == [false, true])
    }

    @Test func sourceSpecificMembershipCanBeCancelledWhetherOrNotTheKernelSupportsIt() throws {
        let source = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)
        let descriptor = try NWMulticastGroup(for: [.hostPort(host: "232.2.3.4", port: .any)],
                                               from: source, disableUnicast: true)
        let group = NWConnectionGroup(with: descriptor, using: .udp)
        let states = Inbox<NWConnectionGroup.State>()
        group.stateUpdateHandler = { states.put($0) }
        group.start(queue: DispatchQueue(label: "test.source-membership"))
        defer { group.cancel() }
        let state = try #require(states.wait())
        switch state {
        case .ready:
            #expect(group.currentPath != nil)
            #expect(descriptor.sourceFilter == source)
        case .failed(let error):
            #expect(group.currentPath == nil)
            #expect(error != .cancelled)
        default:
            Issue.record("Unexpected initial membership result")
        }
        group.cancel()
        #expect(states.wait { $0 == .cancelled } == .cancelled)
    }
}
