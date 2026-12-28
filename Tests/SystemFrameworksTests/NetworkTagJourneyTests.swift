import Network
import Testing

/// Verify that the public C wrappers preserve their numeric tags across raw-value conversion.
@Suite struct NetworkTagJourneyTests {
    private func tags<T: RawRepresentable & Hashable>(_ values: [(T, Int)]) where T.RawValue: FixedWidthInteger {
        #expect(Set(values.map { $0.0 }).count == values.count)
        for (value, code) in values {
            #expect(Int(value.rawValue) == code && T(rawValue: T.RawValue(code)) == value)
        }
    }

    @Test func stateAndProtocolTags() {
        #expect(NW_FRAMER_CREATE_FLAGS_DEFAULT == 0)
        #expect(NW_FRAMER_WAKEUP_TIME_FOREVER == UInt64.max)
        tags([
            (nw_connection_group_state_cancelled, 4), (nw_connection_group_state_failed, 3),
            (nw_connection_group_state_invalid, 0), (nw_connection_group_state_ready, 2),
            (nw_connection_group_state_waiting, 1),
        ])
        tags([
            (nw_connection_state_cancelled, 5), (nw_connection_state_failed, 4),
            (nw_connection_state_invalid, 0), (nw_connection_state_preparing, 2),
            (nw_connection_state_ready, 3), (nw_connection_state_waiting, 1),
        ])
        tags([
            (nw_data_transfer_report_state_collected, 2), (nw_data_transfer_report_state_collecting, 1),
        ])
        tags([
            (nw_endpoint_type_address, 1), (nw_endpoint_type_bonjour_service, 3),
            (nw_endpoint_type_host, 2), (nw_endpoint_type_invalid, 0),
            (nw_endpoint_type_url, 4),
        ])
        tags([
            (nw_error_domain_dns, 2), (nw_error_domain_invalid, 0),
            (nw_error_domain_posix, 1), (nw_error_domain_tls, 3),
            (nw_error_domain_wifi_aware, 4),
        ])
        tags([
            (nw_framer_start_result_ready, 1), (nw_framer_start_result_will_mark_ready, 2),
        ])
        tags([
            (nw_interface_radio_type_cell_cdma, 0x87), (nw_interface_radio_type_cell_endc_mmw, 0x82),
            (nw_interface_radio_type_cell_endc_sub6, 0x81), (nw_interface_radio_type_cell_evdo, 0x88),
            (nw_interface_radio_type_cell_gsm, 0x86), (nw_interface_radio_type_cell_lte, 0x80),
            (nw_interface_radio_type_cell_nr_sa_mmw, 0x84), (nw_interface_radio_type_cell_nr_sa_sub6, 0x83),
            (nw_interface_radio_type_cell_wcdma, 0x85), (nw_interface_radio_type_unknown, 0),
            (nw_interface_radio_type_wifi_a, 2), (nw_interface_radio_type_wifi_ac, 5),
            (nw_interface_radio_type_wifi_ax, 6), (nw_interface_radio_type_wifi_b, 1),
            (nw_interface_radio_type_wifi_g, 3), (nw_interface_radio_type_wifi_n, 4),
        ])
        tags([
            (nw_interface_type_cellular, 2), (nw_interface_type_loopback, 4),
            (nw_interface_type_other, 0), (nw_interface_type_wifi, 1),
            (nw_interface_type_wired, 3),
        ])
        tags([
            (nw_ip_ecn_flag_ce, 3), (nw_ip_ecn_flag_ect_0, 2),
            (nw_ip_ecn_flag_ect_1, 1), (nw_ip_ecn_flag_non_ect, 0),
        ])
        tags([
            (nw_ip_local_address_preference_default, 0), (nw_ip_local_address_preference_stable, 2),
            (nw_ip_local_address_preference_temporary, 1),
        ])
        tags([
            (nw_ip_version_4, 4), (nw_ip_version_6, 6),
            (nw_ip_version_any, 0),
        ])
        tags([
            (nw_link_quality_good, 30), (nw_link_quality_minimal, 10),
            (nw_link_quality_moderate, 20), (nw_link_quality_unknown, 0),
        ])
        tags([
            (nw_listener_state_cancelled, 4), (nw_listener_state_failed, 3),
            (nw_listener_state_invalid, 0), (nw_listener_state_ready, 2),
            (nw_listener_state_waiting, 1),
        ])
        tags([
            (nw_multipath_service_aggregate, 3), (nw_multipath_service_disabled, 0),
            (nw_multipath_service_handover, 1), (nw_multipath_service_interactive, 2),
        ])
        tags([
            (nw_multipath_version_0, 0), (nw_multipath_version_1, 1),
            (nw_multipath_version_unspecified, -1),
        ])
        tags([
            (nw_parameters_expired_dns_behavior_allow, 1), (nw_parameters_expired_dns_behavior_default, 0),
            (nw_parameters_expired_dns_behavior_persistent, 3), (nw_parameters_expired_dns_behavior_prohibit, 2),
        ])
        tags([
            (nw_path_status_invalid, 0), (nw_path_status_satisfiable, 3),
            (nw_path_status_satisfied, 1), (nw_path_status_unsatisfied, 2),
        ])
        tags([
            (nw_path_unsatisfied_reason_cellular_denied, 1), (nw_path_unsatisfied_reason_local_network_denied, 3),
            (nw_path_unsatisfied_reason_not_available, 0), (nw_path_unsatisfied_reason_vpn_inactive, 4),
            (nw_path_unsatisfied_reason_wifi_denied, 2),
        ])
        tags([
            (nw_report_resolution_protocol_https, 4), (nw_report_resolution_protocol_tcp, 2),
            (nw_report_resolution_protocol_tls, 3), (nw_report_resolution_protocol_udp, 1),
            (nw_report_resolution_protocol_unknown, 0),
        ])
        tags([
            (nw_report_resolution_source_cache, 2), (nw_report_resolution_source_expired_cache, 3),
            (nw_report_resolution_source_query, 1),
        ])
        tags([
            (nw_service_class_background, 1), (nw_service_class_best_effort, 0),
            (nw_service_class_interactive_video, 2), (nw_service_class_interactive_voice, 3),
            (nw_service_class_responsive_data, 4), (nw_service_class_signaling, 5),
        ])
        tags([
            (nw_ws_close_code_abnormal_closure, 1006), (nw_ws_close_code_going_away, 1001),
            (nw_ws_close_code_internal_server_error, 1011), (nw_ws_close_code_invalid_frame_payload_data, 1007),
            (nw_ws_close_code_mandatory_extension, 1010), (nw_ws_close_code_message_too_big, 1009),
            (nw_ws_close_code_no_status_received, 1005), (nw_ws_close_code_normal_closure, 1000),
            (nw_ws_close_code_policy_violation, 1008), (nw_ws_close_code_protocol_error, 1002),
            (nw_ws_close_code_tls_handshake, 1015), (nw_ws_close_code_unsupported_data, 1003),
        ])
        tags([
            (nw_ws_opcode_binary, 0x2), (nw_ws_opcode_close, 0x8),
            (nw_ws_opcode_cont, 0x0), (nw_ws_opcode_invalid, -1),
            (nw_ws_opcode_ping, 0x9), (nw_ws_opcode_pong, 0xA),
            (nw_ws_opcode_text, 0x1),
        ])
        tags([
            (nw_ws_response_status_accept, 1), (nw_ws_response_status_invalid, 0),
            (nw_ws_response_status_reject, 2),
        ])
        tags([
            (nw_ws_version_13, 1), (nw_ws_version_invalid, 0),
        ])
    }
}
