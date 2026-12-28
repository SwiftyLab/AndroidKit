import Dispatch
import Foundation
@testable import Network
import Testing

private struct MultiplexLayer: MultiplexProtocol {
    typealias BelowProtocol = UDP
    struct Metadata: NetworkMetadataProtocol {}
}

private final class TransparentFramer: NWProtocolFramerImplementation, FramerProtocol {
    static var label: String { "transparent" }
    required init(framer: NWProtocolFramer.Instance) {}
    func start(framer: NWProtocolFramer.Instance) -> NWProtocolFramer.StartResult { .ready }
    func handleInput(framer: NWProtocolFramer.Instance) -> Int { 0 }
    func handleOutput(framer: NWProtocolFramer.Instance, message: NWProtocolFramer.Message, messageLength: Int, isComplete: Bool) {}
    func wakeup(framer: NWProtocolFramer.Instance) {}
    func stop(framer: NWProtocolFramer.Instance) -> Bool { true }
    func cleanup(framer: NWProtocolFramer.Instance) {}
}

@Suite struct NetworkTransportJourneyTests {
    @Test func dispatchDataSurvivesALoopbackWriteAndTransferAccounting() throws {
        let queue = DispatchQueue(label: "journey.network.transport")
        let tcp = NWParameters.tcp.localEndpoint(.hostPort(host: "127.0.0.1", port: .any))
        let listener = try NWListener(using: tcp, on: .any)
        defer { listener.cancel() }
        let ready = Inbox<Bool>()
        listener.stateUpdateHandler = { state in
            if state == .ready { ready.put(true) }
            if case .failed = state { ready.put(false) }
        }
        let payload = Data([10, 20, 30, 40])
        let received = Inbox<Data>()
        listener.newConnectionHandler = { peer in
            peer.start(queue: queue)
            peer.receiveDiscontiguous(minimumIncompleteLength: 4, maximumLength: 4) { bytes, _, _, _ in
                received.put(bytes.map { Data($0) } ?? Data())
                peer.send(content: bytes, completion: .contentProcessed { _ in peer.cancel() })
            }
        }
        listener.start(queue: queue)
        try #require(ready.wait() == true)
        let port = try #require(listener.port)
        let client = NWConnection(host: "127.0.0.1", port: port, using: .tcp)
        defer { client.cancel() }
        let connected = Inbox<Bool>()
        client.stateUpdateHandler = { state in
            if state == .ready { connected.put(true) }
            if case .failed = state { connected.put(false) }
        }
        client.start(queue: queue)
        try #require(connected.wait() == true)
        let metadata = try #require(client.metadata(definition: NWProtocolTCP.definition) as? NWProtocolTCP.Metadata)
        #expect(metadata.availableReceiveBuffer == 0 && metadata.availableSendBuffer > 0)
        metadata.setMaximumPacingRateBytesPerSecond(1_000_000)
        metadata.setMaximumPacingRateBytesPerSecond(nil)
        let established = Inbox<Bool>()
        client.requestEstablishmentReport(queue: queue) { established.put($0 != nil) }
        #expect(established.wait() == true)
        let report = client.startDataTransferReport()
        let echo = Inbox<Data>()
        client.receiveMessageDiscontiguous { bytes, _, _, _ in echo.put(bytes.map { Data($0) } ?? Data()) }
        client.send(content: payload.withUnsafeBytes { DispatchData(bytes: $0) }, completion: .contentProcessed { _ in })
        #expect(received.wait() == payload)
        #expect(echo.wait() == payload)
        let summary = Inbox<Bool>()
        report.collect(queue: queue) { result in
            summary.put(result.aggregatePathReport.radioType == nil && result.aggregatePathReport.sentApplicationByteCount == 4
                        && result.aggregatePathReport.receivedApplicationByteCount == 4)
        }
        #expect(summary.wait() == true)
    }

    @Test func framerConfigurationRejectsAdditionalLayersAndRetainsMessageMetadata() {
        let definition = TransparentFramer.definition
        #expect(definition === TransparentFramer.definition)
        let framer = NWProtocolFramer.Instance(options: .init(definition: definition), parameters: .tcp)
        let handle = NWCObject(framer)
        let message = nw_framer_message_create(handle)
        nw_framer_message_set_object_value(message, "id", 7)
        nw_framer_deliver_input(handle, [1, 2], 2, message, true)
        let bytes = Data([3, 4])
        framer.writeOutput(data: bytes.withUnsafeBytes { DispatchData(bytes: $0) })
        nw_framer_pass_through_input(handle)
        nw_framer_pass_through_output(handle)
        let udp = nw_udp_create_options()
        #expect(!nw_framer_prepend_application_protocol(handle, udp))
        let options: NWProtocolUDP.Options = nwUnwrap(udp)
        #expect(throws: NWError.self) { try framer.prependApplicationProtocol(options: options) }
        #expect(throws: NWError.self) { try framer.prependApplicationProtocolIgnoringReady(options: options) }
        nw_framer_mark_failed_with_error(handle, 22)
        #expect(nw_framer_message_copy_object_value(message, "id") as? Int == 7)
    }

    @Test func webSocketHandshakeBridgesRequestedProtocolsHeadersAndPongs() throws {
        let queue = DispatchQueue(label: "journey.ws.handshake")
        let options = nw_ws_create_options(nw_ws_version_13)
        nw_ws_options_set_client_request_handler(options, queue) { request in
            var protocols: [String] = []
            var headers: [String: String] = [:]
            nw_ws_request_enumerate_subprotocols(request) { protocols.append(String(cString: $0)); return true }
            nw_ws_request_enumerate_additional_headers(request) { headers[String(cString: $0)] = String(cString: $1); return true }
            if protocols.contains("events"), headers["Version"] == "2" {
                return nw_ws_response_create(nw_ws_response_status_accept, "events")
            }
            return nw_ws_response_create(nw_ws_response_status_reject, nil)
        }
        let configured: NWProtocolWebSocket.Options = nwUnwrap(options)
        let responder = try #require(configured.clientRequestHandler)
        #expect(responder.handler(["chat", "events"], [("Version", "2")]).subprotocol == "events")
        #expect(responder.handler(["chat"], []).status == .reject)
        let ping = nw_ws_create_metadata(nw_ws_opcode_ping)
        let replies = Inbox<Bool>()
        nw_ws_metadata_set_pong_handler(ping, queue) { replies.put($0 == nil) }
        let metadata: NWProtocolWebSocket.Metadata = nwUnwrap(ping)
        let pong = try #require(metadata.pongHandler)
        pong.handler(nil)
        #expect(replies.wait() == true)
    }

    @Test func multicastMembersAndMultiplexBuildersUseTheSpecifiedDestinations() async throws {
        let target = NWEndpoint.hostPort(host: "239.2.3.4", port: 54321)
        let multicast = try NWMulticastGroup(for: [target])
        let group = NWConnectionGroup(with: multicast, using: .udp)
        defer { group.cancel() }
        let member = try #require(NWConnection(from: group))
        #expect(member.endpoint == target)
        #expect(NWConnection(message: NWConnectionGroup.Message(identifier: "unbound")) == nil)
        let builder = NWParametersBuilder.parameters { MultiplexLayer() }
        let fromStack = NetworkConnection(to: target) { MultiplexLayer() }
        let configured = NetworkConnection(to: target, using: builder)
        #expect(fromStack.remoteEndpoint == configured.remoteEndpoint)
        try await withNetworkConnection(to: target, using: { MultiplexLayer() }) { connection in
            #expect(connection.remoteEndpoint == target)
        }
        try await withNetworkConnection(to: target, using: builder) { connection in
            #expect(connection.remoteEndpoint == target)
        }
        struct Missing: Connectable {}
        let unavailable = NetworkConnection(to: Missing()) { MultiplexLayer() }
        let second = NetworkConnection(to: Missing(), using: builder)
        for connection in [unavailable, second] {
            let started = connection.onPathUpdate { _, _ in }
                .onViabilityUpdate { _, _ in }
                .onBetterPathUpdate { _, _ in }
                .start()
            #expect(started === connection && started.state == .failed(.posix(.EAFNOSUPPORT)))
        }
        let storage: any ConnectionStorage = DefaultProtocolStorage()
        #expect(storage is DefaultProtocolStorage)
        let coder: NetworkPropertyListCoder = .propertyList
        let encoded = try coder.makeEncoder().encode(["index": 4])
        #expect(try coder.makeDecoder().decode([String: Int].self, from: encoded) == ["index": 4])
        let tlv = NetworkConnection(to: Missing()) { TLV { TCP() } }
        tlv.sendIdempotent(encoded, type: 7, lastMessage: true)
        #expect(tlv.state == .failed(.posix(.EAFNOSUPPORT)))
    }
}
