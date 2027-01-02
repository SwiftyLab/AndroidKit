import Dispatch
import Foundation
@testable import Network
import Testing

@Suite struct TransferWireEdgeTests {
    @Test func collectingReportDoesNotInventPathsOrTransportStatistics() throws {
        let settings = nw_parameters_create_secure_udp(_nw_parameters_configure_protocol_disable,
                                                       _nw_parameters_configure_protocol_default_configuration)
        let listener = try #require(nw_listener_create_with_port("0", settings))
        defer { nw_listener_cancel(listener) }
        #expect(nw_listener_get_port(listener) == 0)
        let connection = nw_connection_create(nw_endpoint_create_host("127.0.0.1", "42"), settings)
        defer { nw_connection_force_cancel(connection) }
        let transfer = nw_connection_create_new_data_transfer_report(connection)
        #expect(nw_data_transfer_report_get_state(transfer) == nw_data_transfer_report_state_collecting)
        #expect(nw_data_transfer_report_get_duration_milliseconds(transfer) == 0)
        #expect(nw_data_transfer_report_get_path_count(transfer) == 0)
        let index: UInt32 = 3
        #expect(nw_interface_get_type(nw_data_transfer_report_copy_path_interface(transfer, index)) == nw_interface_type_other)
        #expect(nw_data_transfer_report_get_path_radio_type(transfer, index) == nw_interface_radio_type_unknown)
        #expect(nw_data_transfer_report_get_sent_application_byte_count(transfer, index) == 0)
        #expect(nw_data_transfer_report_get_received_application_byte_count(transfer, index) == 0)
        #expect(nw_data_transfer_report_get_sent_ip_packet_count(transfer, index) == 0)
        #expect(nw_data_transfer_report_get_received_ip_packet_count(transfer, index) == 0)
        #expect(nw_data_transfer_report_get_sent_transport_byte_count(transfer, index) == 0)
        #expect(nw_data_transfer_report_get_received_transport_byte_count(transfer, index) == 0)
        #expect(nw_data_transfer_report_get_sent_transport_retransmitted_byte_count(transfer, index) == 0)
        #expect(nw_data_transfer_report_get_received_transport_duplicate_byte_count(transfer, index) == 0)
        #expect(nw_data_transfer_report_get_received_transport_out_of_order_byte_count(transfer, index) == 0)
        #expect(nw_data_transfer_report_get_transport_minimum_rtt_milliseconds(transfer, index) == 0)
        #expect(nw_data_transfer_report_get_transport_smoothed_rtt_milliseconds(transfer, index) == 0)
        #expect(nw_data_transfer_report_get_transport_rtt_variance(transfer, index) == 0)
    }

    @Test func protocolMetadataDefaultsRespectMessageBoundaries() throws {
        let empty = NetworkReceived(data: nil, context: nil, isComplete: true)
        #expect(empty.endOfStream)
        #expect(!empty.lastMessage)
        #expect(empty.other.isEmpty)
        let frame = WebSocket.Metadata(received: empty)
        #expect(frame.opcode == .binary)
        #expect(frame.closeCode == nil)
        #expect(TLV.Metadata(received: empty).length == 0)

        let first = NWConnection.ContentContext(identifier: "header")
        let second = NWConnection.ContentContext(identifier: "body", isFinal: true, antecedent: first)
        let record = TLV.Metadata(received: NetworkReceived(data: Data([4, 5]), context: second, isComplete: true))
        #expect(record.type == 0)
        #expect(record.length == 2)
        #expect(record.lastMessage)
        let context = NWCContentContext.object(second)
        let previous = try #require(nw_content_context_copy_antecedent(context))
        #expect(String(cString: nw_content_context_get_identifier(previous)) == "header")
        #expect(nw_content_context_copy_antecedent(previous) == nil)
    }

    @Test func unknownOpcodesAndForeignMetadataUseLayerDefaults() {
        let socket = nw_ws_create_metadata(nw_ws_opcode_t(127))
        #expect(nw_ws_metadata_get_opcode(socket) == nw_ws_opcode_binary)
        #expect(nw_ip_metadata_get_ecn_flag(socket) == nw_ip_ecn_flag_non_ect)
        #expect(nw_ip_metadata_get_service_class(socket) == nw_service_class_best_effort)
        #expect(nw_ip_metadata_get_receive_time(socket) == 0)
        let ip = nw_ip_create_metadata()
        #expect(nw_ws_metadata_get_opcode(ip) == nw_ws_opcode_invalid)
        #expect(nw_ws_metadata_get_close_code(ip).rawValue == 1000)
    }

    @Test func detachedFramerWakesWithoutReadingOrDeliveringBytes() {
        let definition = NWProtocolFramer.Definition(label: "metadata") { _ in .ready }
        let instance = NWProtocolFramer.Instance(options: .init(definition: definition), parameters: nil)
        let handle = instance.object
        let wakeups = Inbox<UInt16>()
        nw_framer_set_wakeup_handler(handle) { framer in
            wakeups.put(nw_endpoint_get_port(nw_framer_copy_local_endpoint(framer)))
        }
        instance.handlers.wakeup?(instance)
        #expect(wakeups.wait(timeout: 0) == 0)
        #expect(nw_endpoint_get_port(nw_framer_copy_remote_endpoint(handle)) == 0)
        #expect(!nw_parameters_get_reuse_local_address(nw_framer_copy_parameters(handle)))
        let input = instance.parseInput(minimumIncompleteLength: 1, maximumLength: 4) { _, _ in
            Issue.record("Input parser ran without a transport")
            return 0
        }
        let output = instance.parseOutput(minimumIncompleteLength: 1, maximumLength: 4) { _, _ in
            Issue.record("Output parser ran without a transport")
            return 0
        }
        #expect(!input)
        #expect(!output)
        #expect(!instance.deliverInputNoCopy(length: 1, message: .init(instance: instance), isComplete: true))
        nw_framer_mark_failed_with_error(handle, .max)
    }
}

extension TransferWireEdgeTests {
    private struct Header: FramerProtocol {
        static var definition: NWProtocolFramer.Definition { LengthPrefixFramer.definition }
    }

    @Test func stackRestoresMissingIPOptionsAndBuildsFramerMetadataForAnEmptyPayload() {
        let parameters = NWParameters.udp
        parameters.defaultProtocolStack.internetProtocol = nil
        IP().hopLimit(18).configure(parameters)
        let options = parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options
        #expect(options?.hopLimit == 18)
        let rebuilt = NetworkStack.parameters(building: { (IP().hopLimit(5), TCP()) })
        #expect(rebuilt.defaultProtocolStack.transportProtocol is NWProtocolTCP.Options)
        let received = NetworkReceived(data: nil, context: nil, isComplete: false)
        let metadata = Framer<Header>.Metadata(received: received)
        #expect(metadata.framer.definition == Header.definition)
        #expect(!metadata.isComplete)
        let outgoing = Framer<Header>.Metadata(framer: metadata.framer, isComplete: true, lastMessage: true, other: nil)
        #expect(outgoing.other.isEmpty && outgoing.lastMessage)
    }

    @Test func discoveryPreservesValuelessFlagsAndFallbackEndpointPorts() throws {
        let record = NWTXTRecord(attributes: ["text": Data([65]), "flag": nil])
        #expect(record.dataDictionary["flag"] == Data())
        #expect(record.dataDictionary["text"] == Data([65]))
        #expect(record.attributes.first?.0 == "flag")
        #expect(record.attributes.first?.1 == nil)
        let invalid = nw_endpoint_create_url("https://[")
        #expect(String(cString: nw_endpoint_get_hostname(invalid)).isEmpty)
        #expect(nw_endpoint_get_port(invalid) == 0)
        let service = nw_endpoint_create_host("localhost", "not-a-port")
        #expect(nw_endpoint_get_port(service) == 0)
        let listener = try NWListener(using: .udp, on: 2345)
        #expect(listener.port == nil)
    }

    @Test func invalidHandshakeDecisionDoesNotAcceptTheSocket() throws {
        let options = NWProtocolWebSocket.Options()
        nw_ws_options_set_client_request_handler(NWCObject(options), .global()) { _ in
            nw_ws_response_create(nw_ws_response_status_invalid, nil)
        }
        let callback = try #require(options.clientRequestHandler)
        let response = callback.handler([], [])
        #expect(response.status == .reject)
        #expect(response.subprotocol == nil)
    }
}

extension TransferWireEdgeTests {
    private final class IncomingFrames: Channel, @unchecked Sendable {
        let descriptor: Int32? = nil
        let localEndpoint: NWEndpoint? = nil
        let remoteEndpoint: NWEndpoint? = nil
        let isDatagram = false
        let writes = Inbox<Data>()
        private let lock = NSLock()
        private var bytes: Data

        init(_ frames: [UInt8]) {
            let request = "GET / HTTP/1.1\r\nHost: local\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n" +
                          "Sec-WebSocket-Key: AAECAwQFBgcICQoLDA0ODw==\r\nSec-WebSocket-Version: 13\r\n\r\n"
            bytes = Data(request.utf8) + Data(frames)
        }
        func read(maximum: Int) -> ChannelRead {
            lock.withLock {
                guard !bytes.isEmpty else { return .end }
                let part = Data(bytes.prefix(maximum))
                bytes.removeFirst(part.count)
                return .data(part)
            }
        }
        func write(_ data: Data) -> NWError? { writes.put(data); return nil }
        func shutdownWrite() {}
        func close() {}
    }

    @Test func unrecognizedFramesPreservePayloadAndMapUnknownCloseCodesToProtocolErrors() throws {
        let stream = IncomingFrames([0x83, 2, 10, 11, 0x88, 3, 0, 1, 65])
        let channel = try WebSocketChannel.handshake(over: stream, role: .server, options: .init(),
                                                     path: "/", host: "local").get()
        let socket = try #require(channel as? WebSocketChannel)
        defer { socket.close() }
        let (first, fields) = socket.readMessage()
        guard case .data(let payload) = first else {
            Issue.record("Missing frame payload")
            return
        }
        #expect(payload == Data([10, 11]))
        let binary = try #require(fields.first as? NWProtocolWebSocket.Metadata)
        #expect(binary.opcode == .binary)
        let (second, closingFields) = socket.readMessage()
        guard case .data(let reason) = second else {
            Issue.record("Missing close reason")
            return
        }
        #expect(reason == Data([65]))
        let closing = try #require(closingFields.first as? NWProtocolWebSocket.Metadata)
        #expect(closing.opcode == .close)
        #expect(closing.closeCode.rawValue == 1002)
        #expect(stream.writes.all.count == 2)
        guard case .end = socket.readMessage().0 else {
            Issue.record("Unexpected delivery after close")
            return
        }
    }
}

extension TransferWireEdgeTests {
    private final class ResetStream: Channel {
        let descriptor: Int32? = nil
        let localEndpoint: NWEndpoint? = nil
        let remoteEndpoint: NWEndpoint? = nil
        let isDatagram = false
        let reset = DispatchSemaphore(value: 0)

        func read(maximum: Int) -> ChannelRead {
            guard reset.wait(timeout: .now() + 10) == .success else { return .end }
            return .failed(.posix(.ECONNRESET))
        }

        func write(_ data: Data) -> NWError? { nil }
        func shutdownWrite() {}
        func close() { reset.signal() }
    }

    @Test func peerResetReachesBothFramedReceiveAndConnectionState() throws {
        let transport = ResetStream()
        let parameters = NWParameters.tcp
        let definition = NWProtocolFramer.Definition(label: "reset") { _ in .ready }
        parameters.defaultProtocolStack.applicationProtocols.insert(NWProtocolFramer.Options(definition: definition), at: 0)
        let connection = NWConnection(accepted: transport, parameters: parameters)
        defer { connection.cancel() }
        let states = Inbox<NWConnection.State>()
        let result = Inbox<Bool>()
        connection.stateUpdateHandler = { states.put($0) }
        connection.start(queue: DispatchQueue(label: "test.framed.reset"))
        try #require(states.wait(where: { $0 == .ready }) != nil)
        connection.receiveMessage { data, _, finished, error in
            result.put(data == nil && !finished && error == .posix(.ECONNRESET))
        }
        transport.reset.signal()
        #expect(result.wait() == true)
        #expect(states.wait(where: { $0 == .failed(.posix(.ECONNRESET)) }) != nil)
    }
}
