#if canImport(Android)
import Android
#endif
import Dispatch
import Foundation
@testable import Network
import Testing

@Suite(.serialized) struct NetworkFramingJourneyTests {
    @Test func theCFramerPreservesTheTagAndLengthAcrossALoopbackEcho() throws {
        let queue = DispatchQueue(label: "test.network.framer.wire")
        let tcp = NWParameters.tcp.localEndpoint(.hostPort(host: "127.0.0.1", port: .any))
        let listener = try NWListener(using: tcp, on: .any)
        defer { listener.cancel() }
        let listening = Inbox<Bool>()
        let wire = Inbox<Data>()
        listener.stateUpdateHandler = { state in
            if state == .ready { listening.put(true) }
            if case .failed = state { listening.put(false) }
        }
        listener.newConnectionHandler = { connection in
            connection.start(queue: queue)
            connection.receive(minimumIncompleteLength: 4, maximumLength: 4) { data, _, _, _ in
                wire.put(data ?? Data())
                connection.send(content: data, completion: .contentProcessed { _ in connection.cancel() })
            }
        }
        listener.start(queue: queue)
        try #require(listening.wait() == true)
        let port = try #require(listener.port)
        let events = Inbox<String>()
        let definition = nw_framer_create_definition("tagged", 0) { framer in
            let remote = nw_framer_copy_remote_endpoint(framer)
            let local = nw_framer_copy_local_endpoint(framer)
            let params = nw_framer_copy_parameters(framer)
            let options = nw_framer_copy_options(framer)
            if nw_endpoint_get_port(remote) == port.rawValue, nw_endpoint_get_port(local) != 0,
               !nw_parameters_get_local_only(params), nw_framer_options_copy_object_value(options, "format") as? String == "tagged" {
                events.put("bound")
            }
            nw_framer_set_input_handler(framer) { input in
                var tag: UInt8 = 0
                var length = 0
                let parsed = nw_framer_parse_input(input, 2, 2, nil) { bytes, count, _ in
                    guard let bytes, count == 2 else { return 0 }
                    tag = bytes[0]
                    length = Int(bytes[1])
                    return 2
                }
                guard parsed else { return 2 }
                let message = nw_framer_message_create(input)
                nw_framer_message_set_object_value(message, "tag", tag)
                if length == 0 {
                    nw_framer_mark_failed_with_error(input, POSIXErrorCode.EINVAL.rawValue)
                    return 0
                }
                _ = nw_framer_deliver_input_no_copy(input, length, message, true)
                return 2
            }
            nw_framer_set_output_handler(framer) { output, message, length, complete in
                guard complete, length == 2,
                      let tag = nw_framer_message_copy_object_value(message, "tag") as? UInt8 else { return }
                // A request longer than this complete message reports an empty window. Retrying
                // with the actual length must still see both original bytes.
                var emptyWindow = false
                let oversized = nw_framer_parse_output(output, length + 1, length + 1, nil) { bytes, count, end in
                    emptyWindow = bytes == nil && count == 0 && end
                    return 0
                }
                #expect(!oversized && emptyWindow)
                nw_framer_parse_output(output, length, length, nil) { bytes, count, _ in
                    if let bytes, count == 2, bytes[0] == 11 { events.put("inspected") }
                    return 0
                }
                nw_framer_write_output(output, [tag], 1)
                let header = Data([UInt8(length)])
                header.withUnsafeBytes { nw_framer_write_output_data(output, DispatchData(bytes: $0)) }
                if nw_framer_write_output_no_copy(output, length) { events.put("sent") }
            }
            nw_framer_set_stop_handler(framer) { _ in true }
            nw_framer_set_cleanup_handler(framer) { _ in events.put("cleanup") }
            nw_framer_set_wakeup_handler(framer) { _ in events.put("wake") }
            nw_framer_schedule_wakeup(framer, NW_FRAMER_WAKEUP_TIME_FOREVER)
            nw_framer_async(framer) { events.put("started") }
            nw_framer_mark_ready(framer)
            return nw_framer_start_result_will_mark_ready
        }
        let options = nw_framer_create_options(definition)
        nw_framer_options_set_object_value(options, "format", "tagged")
        let parameters = NWParameters.tcp
        let layer: NWProtocolFramer.Options = nwUnwrap(options)
        parameters.defaultProtocolStack.applicationProtocols = [layer]
        let connection = NWConnection(host: "127.0.0.1", port: port, using: parameters)
        defer { connection.cancel() }
        connection.start(queue: queue)
        let message = nw_framer_protocol_create_message(definition)
        nw_framer_message_set_object_value(message, "tag", UInt8(7))
        let outgoing: NWProtocolFramer.Message = nwUnwrap(message)
        let context = NWConnection.ContentContext(identifier: "tagged", metadata: [outgoing])
        let payload = Data([11, 12])
        let received = Inbox<Data>()
        let tags = Inbox<UInt8>()
        connection.receiveMessage { data, context, _, _ in
            let metadata = context?.protocolMetadata(definition: outgoing.definition) as? NWProtocolFramer.Message
            if let tag = metadata?["tag"] as? UInt8 { tags.put(tag) }
            received.put(data ?? Data())
        }
        connection.send(content: payload, contentContext: context, isComplete: true, completion: .idempotent)
        try #require(wire.wait() == Data([7, 2, 11, 12]))
        try #require(received.wait() == payload)
        #expect(tags.all == [7])
        #expect(Set(events.all).isSuperset(of: ["bound", "inspected", "sent", "started"]))
    }

    @Test func rawMessageValuesCanBeReadAndRemovedWithoutAffectingOptions() {
        let definition = nw_framer_create_definition("counter", 0) { _ in nw_framer_start_result_ready }
        let message = nw_framer_protocol_create_message(definition)
        let options = nw_framer_create_options(definition)
        nw_framer_options_set_object_value(options, "count", 3)
        var count: UInt32 = 9
        withUnsafeMutablePointer(to: &count) { pointer in
            nw_framer_message_set_value(message, "count", pointer, nil)
            let read = nw_framer_message_access_value(message, "count") { $0?.load(as: UInt32.self) == 9 }
            #expect(read)
            nw_framer_message_set_value(message, "count", nil, nil)
        }
        let empty = nw_framer_message_access_value(message, "count") { $0 == nil }
        #expect(empty && nw_framer_options_copy_object_value(options, "count") as? Int == 3)
    }
}
