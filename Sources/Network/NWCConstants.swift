// The values of the nw_* C API's enumerations, as the SDK's headers number them.

public var NW_FRAMER_CREATE_FLAGS_DEFAULT: Int32 { 0 }
public var NW_FRAMER_WAKEUP_TIME_FOREVER: UInt64 { UInt64.max }

public var nw_connection_group_state_cancelled: nw_connection_group_state_t { nw_connection_group_state_t(4) }
public var nw_connection_group_state_failed: nw_connection_group_state_t { nw_connection_group_state_t(3) }
public var nw_connection_group_state_invalid: nw_connection_group_state_t { nw_connection_group_state_t(0) }
public var nw_connection_group_state_ready: nw_connection_group_state_t { nw_connection_group_state_t(2) }
public var nw_connection_group_state_waiting: nw_connection_group_state_t { nw_connection_group_state_t(1) }

public var nw_connection_state_cancelled: nw_connection_state_t { nw_connection_state_t(5) }
public var nw_connection_state_failed: nw_connection_state_t { nw_connection_state_t(4) }
public var nw_connection_state_invalid: nw_connection_state_t { nw_connection_state_t(0) }
public var nw_connection_state_preparing: nw_connection_state_t { nw_connection_state_t(2) }
public var nw_connection_state_ready: nw_connection_state_t { nw_connection_state_t(3) }
public var nw_connection_state_waiting: nw_connection_state_t { nw_connection_state_t(1) }

public var nw_data_transfer_report_state_collected: nw_data_transfer_report_state_t { nw_data_transfer_report_state_t(2) }
public var nw_data_transfer_report_state_collecting: nw_data_transfer_report_state_t { nw_data_transfer_report_state_t(1) }

public var nw_endpoint_type_address: nw_endpoint_type_t { nw_endpoint_type_t(1) }
public var nw_endpoint_type_bonjour_service: nw_endpoint_type_t { nw_endpoint_type_t(3) }
public var nw_endpoint_type_host: nw_endpoint_type_t { nw_endpoint_type_t(2) }
public var nw_endpoint_type_invalid: nw_endpoint_type_t { nw_endpoint_type_t(0) }
public var nw_endpoint_type_url: nw_endpoint_type_t { nw_endpoint_type_t(4) }

public var nw_error_domain_dns: nw_error_domain_t { nw_error_domain_t(2) }
public var nw_error_domain_invalid: nw_error_domain_t { nw_error_domain_t(0) }
public var nw_error_domain_posix: nw_error_domain_t { nw_error_domain_t(1) }
public var nw_error_domain_tls: nw_error_domain_t { nw_error_domain_t(3) }
public var nw_error_domain_wifi_aware: nw_error_domain_t { nw_error_domain_t(4) }

public var nw_framer_start_result_ready: nw_framer_start_result_t { nw_framer_start_result_t(1) }
public var nw_framer_start_result_will_mark_ready: nw_framer_start_result_t { nw_framer_start_result_t(2) }

public var nw_interface_radio_type_cell_cdma: nw_interface_radio_type_t { nw_interface_radio_type_t(0x87) }
public var nw_interface_radio_type_cell_endc_mmw: nw_interface_radio_type_t { nw_interface_radio_type_t(0x82) }
public var nw_interface_radio_type_cell_endc_sub6: nw_interface_radio_type_t { nw_interface_radio_type_t(0x81) }
public var nw_interface_radio_type_cell_evdo: nw_interface_radio_type_t { nw_interface_radio_type_t(0x88) }
public var nw_interface_radio_type_cell_gsm: nw_interface_radio_type_t { nw_interface_radio_type_t(0x86) }
public var nw_interface_radio_type_cell_lte: nw_interface_radio_type_t { nw_interface_radio_type_t(0x80) }
public var nw_interface_radio_type_cell_nr_sa_mmw: nw_interface_radio_type_t { nw_interface_radio_type_t(0x84) }
public var nw_interface_radio_type_cell_nr_sa_sub6: nw_interface_radio_type_t { nw_interface_radio_type_t(0x83) }
public var nw_interface_radio_type_cell_wcdma: nw_interface_radio_type_t { nw_interface_radio_type_t(0x85) }
public var nw_interface_radio_type_unknown: nw_interface_radio_type_t { nw_interface_radio_type_t(0) }
public var nw_interface_radio_type_wifi_a: nw_interface_radio_type_t { nw_interface_radio_type_t(2) }
public var nw_interface_radio_type_wifi_ac: nw_interface_radio_type_t { nw_interface_radio_type_t(5) }
public var nw_interface_radio_type_wifi_ax: nw_interface_radio_type_t { nw_interface_radio_type_t(6) }
public var nw_interface_radio_type_wifi_b: nw_interface_radio_type_t { nw_interface_radio_type_t(1) }
public var nw_interface_radio_type_wifi_g: nw_interface_radio_type_t { nw_interface_radio_type_t(3) }
public var nw_interface_radio_type_wifi_n: nw_interface_radio_type_t { nw_interface_radio_type_t(4) }

public var nw_interface_type_cellular: nw_interface_type_t { nw_interface_type_t(2) }
public var nw_interface_type_loopback: nw_interface_type_t { nw_interface_type_t(4) }
public var nw_interface_type_other: nw_interface_type_t { nw_interface_type_t(0) }
public var nw_interface_type_wifi: nw_interface_type_t { nw_interface_type_t(1) }
public var nw_interface_type_wired: nw_interface_type_t { nw_interface_type_t(3) }

public var nw_ip_ecn_flag_ce: nw_ip_ecn_flag_t { nw_ip_ecn_flag_t(3) }
public var nw_ip_ecn_flag_ect_0: nw_ip_ecn_flag_t { nw_ip_ecn_flag_t(2) }
public var nw_ip_ecn_flag_ect_1: nw_ip_ecn_flag_t { nw_ip_ecn_flag_t(1) }
public var nw_ip_ecn_flag_non_ect: nw_ip_ecn_flag_t { nw_ip_ecn_flag_t(0) }

public var nw_ip_local_address_preference_default: nw_ip_local_address_preference_t { nw_ip_local_address_preference_t(0) }
public var nw_ip_local_address_preference_stable: nw_ip_local_address_preference_t { nw_ip_local_address_preference_t(2) }
public var nw_ip_local_address_preference_temporary: nw_ip_local_address_preference_t { nw_ip_local_address_preference_t(1) }

public var nw_ip_version_4: nw_ip_version_t { nw_ip_version_t(4) }
public var nw_ip_version_6: nw_ip_version_t { nw_ip_version_t(6) }
public var nw_ip_version_any: nw_ip_version_t { nw_ip_version_t(0) }

public var nw_link_quality_good: nw_link_quality_t { nw_link_quality_t(30) }
public var nw_link_quality_minimal: nw_link_quality_t { nw_link_quality_t(10) }
public var nw_link_quality_moderate: nw_link_quality_t { nw_link_quality_t(20) }
public var nw_link_quality_unknown: nw_link_quality_t { nw_link_quality_t(0) }

public var nw_listener_state_cancelled: nw_listener_state_t { nw_listener_state_t(4) }
public var nw_listener_state_failed: nw_listener_state_t { nw_listener_state_t(3) }
public var nw_listener_state_invalid: nw_listener_state_t { nw_listener_state_t(0) }
public var nw_listener_state_ready: nw_listener_state_t { nw_listener_state_t(2) }
public var nw_listener_state_waiting: nw_listener_state_t { nw_listener_state_t(1) }

public var nw_multipath_service_aggregate: nw_multipath_service_t { nw_multipath_service_t(3) }
public var nw_multipath_service_disabled: nw_multipath_service_t { nw_multipath_service_t(0) }
public var nw_multipath_service_handover: nw_multipath_service_t { nw_multipath_service_t(1) }
public var nw_multipath_service_interactive: nw_multipath_service_t { nw_multipath_service_t(2) }

public var nw_multipath_version_0: nw_multipath_version_t { nw_multipath_version_t(0) }
public var nw_multipath_version_1: nw_multipath_version_t { nw_multipath_version_t(1) }
public var nw_multipath_version_unspecified: nw_multipath_version_t { nw_multipath_version_t(-1) }

public var nw_parameters_expired_dns_behavior_allow: nw_parameters_expired_dns_behavior_t { nw_parameters_expired_dns_behavior_t(1) }
public var nw_parameters_expired_dns_behavior_default: nw_parameters_expired_dns_behavior_t { nw_parameters_expired_dns_behavior_t(0) }
public var nw_parameters_expired_dns_behavior_persistent: nw_parameters_expired_dns_behavior_t { nw_parameters_expired_dns_behavior_t(3) }
public var nw_parameters_expired_dns_behavior_prohibit: nw_parameters_expired_dns_behavior_t { nw_parameters_expired_dns_behavior_t(2) }

public var nw_path_status_invalid: nw_path_status_t { nw_path_status_t(0) }
public var nw_path_status_satisfiable: nw_path_status_t { nw_path_status_t(3) }
public var nw_path_status_satisfied: nw_path_status_t { nw_path_status_t(1) }
public var nw_path_status_unsatisfied: nw_path_status_t { nw_path_status_t(2) }

public var nw_path_unsatisfied_reason_cellular_denied: nw_path_unsatisfied_reason_t { nw_path_unsatisfied_reason_t(1) }
public var nw_path_unsatisfied_reason_local_network_denied: nw_path_unsatisfied_reason_t { nw_path_unsatisfied_reason_t(3) }
public var nw_path_unsatisfied_reason_not_available: nw_path_unsatisfied_reason_t { nw_path_unsatisfied_reason_t(0) }
public var nw_path_unsatisfied_reason_vpn_inactive: nw_path_unsatisfied_reason_t { nw_path_unsatisfied_reason_t(4) }
public var nw_path_unsatisfied_reason_wifi_denied: nw_path_unsatisfied_reason_t { nw_path_unsatisfied_reason_t(2) }

public var nw_report_resolution_protocol_https: nw_report_resolution_protocol_t { nw_report_resolution_protocol_t(4) }
public var nw_report_resolution_protocol_tcp: nw_report_resolution_protocol_t { nw_report_resolution_protocol_t(2) }
public var nw_report_resolution_protocol_tls: nw_report_resolution_protocol_t { nw_report_resolution_protocol_t(3) }
public var nw_report_resolution_protocol_udp: nw_report_resolution_protocol_t { nw_report_resolution_protocol_t(1) }
public var nw_report_resolution_protocol_unknown: nw_report_resolution_protocol_t { nw_report_resolution_protocol_t(0) }

public var nw_report_resolution_source_cache: nw_report_resolution_source_t { nw_report_resolution_source_t(2) }
public var nw_report_resolution_source_expired_cache: nw_report_resolution_source_t { nw_report_resolution_source_t(3) }
public var nw_report_resolution_source_query: nw_report_resolution_source_t { nw_report_resolution_source_t(1) }

public var nw_service_class_background: nw_service_class_t { nw_service_class_t(1) }
public var nw_service_class_best_effort: nw_service_class_t { nw_service_class_t(0) }
public var nw_service_class_interactive_video: nw_service_class_t { nw_service_class_t(2) }
public var nw_service_class_interactive_voice: nw_service_class_t { nw_service_class_t(3) }
public var nw_service_class_responsive_data: nw_service_class_t { nw_service_class_t(4) }
public var nw_service_class_signaling: nw_service_class_t { nw_service_class_t(5) }

public var nw_ws_close_code_abnormal_closure: nw_ws_close_code_t { nw_ws_close_code_t(1006) }
public var nw_ws_close_code_going_away: nw_ws_close_code_t { nw_ws_close_code_t(1001) }
public var nw_ws_close_code_internal_server_error: nw_ws_close_code_t { nw_ws_close_code_t(1011) }
public var nw_ws_close_code_invalid_frame_payload_data: nw_ws_close_code_t { nw_ws_close_code_t(1007) }
public var nw_ws_close_code_mandatory_extension: nw_ws_close_code_t { nw_ws_close_code_t(1010) }
public var nw_ws_close_code_message_too_big: nw_ws_close_code_t { nw_ws_close_code_t(1009) }
public var nw_ws_close_code_no_status_received: nw_ws_close_code_t { nw_ws_close_code_t(1005) }
public var nw_ws_close_code_normal_closure: nw_ws_close_code_t { nw_ws_close_code_t(1000) }
public var nw_ws_close_code_policy_violation: nw_ws_close_code_t { nw_ws_close_code_t(1008) }
public var nw_ws_close_code_protocol_error: nw_ws_close_code_t { nw_ws_close_code_t(1002) }
public var nw_ws_close_code_tls_handshake: nw_ws_close_code_t { nw_ws_close_code_t(1015) }
public var nw_ws_close_code_unsupported_data: nw_ws_close_code_t { nw_ws_close_code_t(1003) }

public var nw_ws_opcode_binary: nw_ws_opcode_t { nw_ws_opcode_t(0x2) }
public var nw_ws_opcode_close: nw_ws_opcode_t { nw_ws_opcode_t(0x8) }
public var nw_ws_opcode_cont: nw_ws_opcode_t { nw_ws_opcode_t(0x0) }
public var nw_ws_opcode_invalid: nw_ws_opcode_t { nw_ws_opcode_t(-1) }
public var nw_ws_opcode_ping: nw_ws_opcode_t { nw_ws_opcode_t(0x9) }
public var nw_ws_opcode_pong: nw_ws_opcode_t { nw_ws_opcode_t(0xA) }
public var nw_ws_opcode_text: nw_ws_opcode_t { nw_ws_opcode_t(0x1) }

public var nw_ws_response_status_accept: nw_ws_response_status_t { nw_ws_response_status_t(1) }
public var nw_ws_response_status_invalid: nw_ws_response_status_t { nw_ws_response_status_t(0) }
public var nw_ws_response_status_reject: nw_ws_response_status_t { nw_ws_response_status_t(2) }

public var nw_ws_version_13: nw_ws_version_t { nw_ws_version_t(1) }
public var nw_ws_version_invalid: nw_ws_version_t { nw_ws_version_t(0) }
