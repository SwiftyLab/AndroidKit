#if canImport(Android)
import Android
#elseif canImport(Glibc)
import Glibc
#endif
import Dispatch
import Foundation
@testable import Network
import Testing

@Suite struct NetworkReportJourneyTests {
    @Test func loopbackDatagramMatchesEstablishmentAndTransferReports() throws {
        let queue = DispatchQueue(label: "test.network.loopback.reports")
        let settings = nw_parameters_create_secure_udp(_nw_parameters_configure_protocol_disable,
                                                       _nw_parameters_configure_protocol_default_configuration)
        nw_parameters_set_local_endpoint(settings, nw_endpoint_create_host("127.0.0.1", "0"))
        let listener = try #require(nw_listener_create_with_port("0", settings))
        defer { nw_listener_cancel(listener) }
        nw_listener_set_queue(listener, queue)
        nw_listener_set_new_connection_limit(listener, 2)
        #expect(nw_listener_get_new_connection_limit(listener) == 2)
        nw_listener_set_new_connection_group_handler(listener, nil)
        let listening = Inbox<Bool>()
        nw_listener_set_state_changed_handler(listener) { state, _ in
            if state == nw_listener_state_ready { listening.put(true) }
            if state == nw_listener_state_failed { listening.put(false) }
        }
        nw_listener_set_new_connection_handler(listener) { peer in
            nw_connection_set_queue(peer, queue)
            nw_connection_start(peer)
            nw_connection_receive_message(peer) { bytes, _, _, _ in
                nw_connection_send(peer, bytes, _nw_content_context_default_message, true) { _ in
                    nw_connection_cancel(peer)
                }
            }
        }
        nw_listener_start(listener)
        try #require(listening.wait() == true)
        let port = nw_listener_get_port(listener)
        try #require(port > 0)
        let connection = nw_connection_create(nw_endpoint_create_host("127.0.0.1", "\(port)"), settings)
        defer { nw_connection_force_cancel(connection) }
        nw_connection_set_queue(connection, queue)
        #expect(nw_listener_create_with_connection(connection, settings) == nil)
        #expect(nw_endpoint_get_port(nw_connection_copy_endpoint(connection)) == port)
        #expect(!nw_parameters_get_local_only(nw_connection_copy_parameters(connection)))
        let pathEvents = Inbox<Bool>()
        nw_connection_set_path_changed_handler(connection) { path in
            pathEvents.put(nw_path_uses_interface_type(path, nw_interface_type_loopback))
        }
        let viability = Inbox<Bool>()
        nw_connection_set_viability_changed_handler(connection) { viability.put($0) }
        nw_connection_set_better_path_available_handler(connection) { _ in }
        let ready = Inbox<Bool>()
        nw_connection_set_state_changed_handler(connection) { state, _ in
            if state == nw_connection_state_ready { ready.put(true) }
            if state == nw_connection_state_failed { ready.put(false) }
        }
        nw_connection_start(connection)
        try #require(ready.wait() == true)
        #expect(pathEvents.wait() == true)
        let path = try #require(nw_connection_copy_current_path(connection))
        #expect(nw_path_get_status(path) == nw_path_status_satisfied)
        #expect(nw_connection_get_maximum_datagram_size(connection) == 65_507)
        #expect(nw_connection_copy_protocol_metadata(connection, nw_protocol_copy_udp_definition()) != nil)
        #expect(nw_connection_copy_protocol_metadata(connection, nw_protocol_copy_tcp_definition()) == nil)
        let transfer = nw_connection_create_new_data_transfer_report(connection)
        #expect(nw_data_transfer_report_get_state(transfer) == nw_data_transfer_report_state_collecting)
        let message = Data("platform 5".utf8)
        let reply = Inbox<Data>()
        let sent = Inbox<Bool>()
        nw_connection_batch(connection) {
            nw_connection_receive_message(connection) { bytes, _, complete, error in
                if complete, error == nil, let bytes { reply.put(Data(bytes)) }
                else { reply.put(Data()) }
            }
            message.withUnsafeBytes { bytes in
                nw_connection_send(connection, DispatchData(bytes: bytes), _nw_content_context_default_message, true) {
                    sent.put($0 == nil)
                }
            }
        }
        try #require(sent.wait() == true)
        try #require(reply.wait() == message)
        let collected = Inbox<Bool>()
        nw_data_transfer_report_collect(transfer, queue) { _ in collected.put(true) }
        try #require(collected.wait() == true)
        #expect(nw_data_transfer_report_get_state(transfer) == nw_data_transfer_report_state_collected)
        #expect(nw_data_transfer_report_get_path_count(transfer) == 1)
        let duration = nw_data_transfer_report_get_duration_milliseconds(transfer)
        let interface = nw_data_transfer_report_copy_path_interface(transfer, 0)
        #expect(nw_interface_get_type(interface) == nw_interface_type_loopback)
        #expect(nw_data_transfer_report_get_path_radio_type(transfer, 0) == nw_interface_radio_type_unknown)
        for index: UInt32 in [0, _nw_data_transfer_report_all_paths] {
            let bytes = UInt64(message.count)
            #expect(nw_data_transfer_report_get_sent_application_byte_count(transfer, index) == bytes)
            #expect(nw_data_transfer_report_get_received_application_byte_count(transfer, index) == bytes)
            #expect(nw_data_transfer_report_get_sent_ip_packet_count(transfer, index) == 1)
            #expect(nw_data_transfer_report_get_received_ip_packet_count(transfer, index) == 1)
            #expect(nw_data_transfer_report_get_sent_transport_byte_count(transfer, index) == bytes)
            #expect(nw_data_transfer_report_get_received_transport_byte_count(transfer, index) == bytes)
            #expect(nw_data_transfer_report_get_sent_transport_retransmitted_byte_count(transfer, index) == 0)
            #expect(nw_data_transfer_report_get_received_transport_duplicate_byte_count(transfer, index) == 0)
            #expect(nw_data_transfer_report_get_received_transport_out_of_order_byte_count(transfer, index) == 0)
            #expect(nw_data_transfer_report_get_transport_minimum_rtt_milliseconds(transfer, index) <= duration)
            #expect(nw_data_transfer_report_get_transport_smoothed_rtt_milliseconds(transfer, index) == 0)
            #expect(nw_data_transfer_report_get_transport_rtt_variance(transfer, index) == 0)
        }
        let checked = Inbox<Bool>()
        nw_connection_access_establishment_report(connection, queue) { report in
            guard let report else { checked.put(false); return }
            let elapsed = nw_establishment_report_get_duration_milliseconds(report)
            var transportMatches = false
            nw_establishment_report_enumerate_protocols(report) { definition, duration, _ in
                transportMatches = nw_protocol_definition_is_equal(definition, nw_protocol_copy_udp_definition()) && duration <= elapsed
                return true
            }
            var resolved = false
            nw_establishment_report_enumerate_resolutions(report) { source, _, count, endpoint, preferred in
                resolved = source == nw_report_resolution_source_query && count > 0
                    && nw_endpoint_get_port(endpoint) == port && nw_endpoint_get_port(preferred) == port
                return true
            }
            var detailMatches = false
            nw_establishment_report_enumerate_resolution_reports(report) { resolution in
                detailMatches = nw_resolution_report_get_source(resolution) == nw_report_resolution_source_query
                    && nw_resolution_report_get_protocol(resolution) == nw_report_resolution_protocol_unknown
                    && nw_resolution_report_get_milliseconds(resolution) <= elapsed
                    && nw_resolution_report_get_endpoint_count(resolution) > 0
                    && nw_endpoint_get_port(nw_resolution_report_copy_successful_endpoint(resolution)) == port
                    && nw_endpoint_get_port(nw_resolution_report_copy_preferred_endpoint(resolution)) == port
                return true
            }
            checked.put(transportMatches && resolved && detailMatches
                        && !nw_establishment_report_get_proxy_configured(report)
                        && !nw_establishment_report_get_used_proxy(report)
                        && nw_establishment_report_copy_proxy_endpoint(report) == nil
                        && nw_establishment_report_get_previous_attempt_count(report) == 0
                        && nw_establishment_report_get_attempt_started_after_milliseconds(report) == 0)
        }
        #expect(checked.wait() == true)
        nw_connection_set_viability_changed_handler(connection, nil)
        nw_connection_set_better_path_available_handler(connection, nil)
        nw_connection_set_path_changed_handler(connection, nil)
        nw_connection_cancel_current_endpoint(connection)
        nw_connection_restart(connection)
    }

    @Test func errorsKeepDomainAndStatusWhileBridging() {
        let cancelled = NWError.posix(.ECANCELED).nwObject
        #expect(nw_error_get_error_domain(cancelled) == nw_error_domain_posix)
        #expect(nw_error_get_error_code(cancelled) == POSIXErrorCode.ECANCELED.rawValue)
        let unavailable = NWError.tls(-9810).nwObject
        #expect(nw_error_get_error_domain(unavailable) == nw_error_domain_tls)
        #expect(nw_error_get_error_code(unavailable) == -9810)
    }
}
