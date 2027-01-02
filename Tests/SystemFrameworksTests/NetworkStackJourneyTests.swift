import Foundation
@testable import Network
import Testing

@Suite struct NetworkStackJourneyTests {
    @Test func copyingParametersIsolatesPolicyAndInterfaceChanges() throws {
        let original = nw_parameters_create()
        typealias Setter = (nw_parameters_t, Bool) -> Void
        typealias Getter = (nw_parameters_t) -> Bool
        let flags: [(Setter, Getter)] = [
            (nw_parameters_set_prohibit_expensive, nw_parameters_get_prohibit_expensive),
            (nw_parameters_set_prohibit_constrained, nw_parameters_get_prohibit_constrained),
            (nw_parameters_set_allow_ultra_constrained, nw_parameters_get_allow_ultra_constrained),
            (nw_parameters_set_reuse_local_address, nw_parameters_get_reuse_local_address),
            (nw_parameters_set_local_only, nw_parameters_get_local_only),
            (nw_parameters_set_prefer_no_proxy, nw_parameters_get_prefer_no_proxy),
            (nw_parameters_set_include_peer_to_peer, nw_parameters_get_include_peer_to_peer),
            (nw_parameters_set_fast_open_enabled, nw_parameters_get_fast_open_enabled),
            (nw_parameters_set_requires_dnssec_validation, nw_parameters_requires_dnssec_validation),
        ]
        for (set, get) in flags {
            set(original, true)
            let copy = nw_parameters_copy(original)
            set(original, false)
            #expect(get(copy) && !get(original))
        }
        for type in [nw_interface_type_wifi, nw_interface_type_cellular, nw_interface_type_wired,
                     nw_interface_type_loopback, nw_interface_type_other] {
            nw_parameters_set_required_interface_type(original, type)
            #expect(nw_parameters_get_required_interface_type(nw_parameters_copy(original)) == type)
        }
        nw_parameters_prohibit_interface_type(original, nw_interface_type_cellular)
        nw_parameters_prohibit_interface_type(original, nw_interface_type_wired)
        nw_parameters_set_local_endpoint(original, nw_endpoint_create_host("localhost", "7117"))
        nw_parameters_set_privacy_context(original, nw_privacy_context_create("Local transfer"))
        nw_parameters_set_attribution(original, .user)
        let copy = nw_parameters_copy(original)
        nw_parameters_clear_prohibited_interface_types(original)
        nw_parameters_set_local_endpoint(original, nil)
        #expect(nw_parameters_copy_local_endpoint(original) == nil)
        let endpoint = try #require(nw_parameters_copy_local_endpoint(copy))
        #expect(nw_endpoint_get_port(endpoint) == 7117 && String(cString: nw_endpoint_get_hostname(endpoint)) == "localhost")
        #expect(nw_parameters_get_attribution(copy) == .user)
        var types: [nw_interface_type_t] = []
        nw_parameters_iterate_prohibited_interface_types(original) { types.append($0); return true }
        #expect(types.isEmpty)
        nw_parameters_iterate_prohibited_interface_types(copy) { types.append($0); return false }
        #expect(types == [nw_interface_type_cellular])
        types.removeAll()
        nw_parameters_iterate_prohibited_interface_types(copy) { types.append($0); return true }
        #expect(types == [nw_interface_type_cellular, nw_interface_type_wired])
    }

    @Test func classOfServiceSurvivesTheParameterAndPacketBridges() {
        let params = nw_parameters_create()
        let metadata = nw_ip_create_metadata()
        for service in [nw_service_class_best_effort, nw_service_class_background, nw_service_class_interactive_video,
                        nw_service_class_interactive_voice, nw_service_class_responsive_data, nw_service_class_signaling] {
            nw_parameters_set_service_class(params, service)
            nw_ip_metadata_set_service_class(metadata, nw_parameters_get_service_class(params))
            #expect(nw_ip_metadata_get_service_class(metadata) == service)
        }
        for flag in [nw_ip_ecn_flag_ect_0, nw_ip_ecn_flag_ect_1, nw_ip_ecn_flag_ce, nw_ip_ecn_flag_non_ect] {
            nw_ip_metadata_set_ecn_flag(metadata, flag)
            #expect(nw_ip_metadata_get_ecn_flag(metadata) == flag)
        }
        #expect(nw_ip_metadata_get_receive_time(metadata) == 0)
        for service in [nw_multipath_service_disabled, nw_multipath_service_handover,
                        nw_multipath_service_interactive, nw_multipath_service_aggregate] {
            nw_parameters_set_multipath_service(params, service)
            #expect(nw_parameters_get_multipath_service(nw_parameters_copy(params)) == service)
        }
        for policy in [nw_parameters_expired_dns_behavior_allow, nw_parameters_expired_dns_behavior_prohibit,
                       nw_parameters_expired_dns_behavior_persistent, nw_parameters_expired_dns_behavior_default] {
            nw_parameters_set_expired_dns_behavior(params, policy)
            #expect(nw_parameters_get_expired_dns_behavior(nw_parameters_copy(params)) == policy)
        }
    }

    @Test func configuringTransportAndIPUpdatesTheSwiftStack() throws {
        let params = nw_parameters_create_secure_udp(_nw_parameters_configure_protocol_default_configuration) {
            nw_udp_options_set_prefer_no_checksum($0, true)
        }
        let stack = nw_parameters_copy_default_protocol_stack(params)
        let udp = try #require(nw_protocol_stack_copy_transport_protocol(stack))
        let udpOptions: NWProtocolUDP.Options = nwUnwrap(udp)
        #expect(udpOptions.preferNoChecksum && !nw_protocol_options_is_quic(udp))
        #expect(nw_protocol_definition_is_equal(nw_protocol_options_copy_definition(udp), nw_protocol_copy_udp_definition()))
        let tcp = nw_tcp_create_options()
        nw_tcp_options_set_no_delay(tcp, true)
        nw_tcp_options_set_no_push(tcp, true)
        nw_tcp_options_set_no_options(tcp, true)
        nw_tcp_options_set_enable_keepalive(tcp, true)
        nw_tcp_options_set_keepalive_count(tcp, 3)
        nw_tcp_options_set_keepalive_idle_time(tcp, 30)
        nw_tcp_options_set_keepalive_interval(tcp, 5)
        nw_tcp_options_set_maximum_segment_size(tcp, 1200)
        nw_tcp_options_set_connection_timeout(tcp, 15)
        nw_tcp_options_set_persist_timeout(tcp, 10)
        nw_tcp_options_set_retransmit_connection_drop_time(tcp, 90)
        nw_tcp_options_set_retransmit_fin_drop(tcp, true)
        nw_tcp_options_set_disable_ack_stretching(tcp, true)
        nw_tcp_options_set_enable_fast_open(tcp, true)
        nw_tcp_options_set_disable_ecn(tcp, true)
        nw_tcp_options_set_multipath_force_version(tcp, nw_multipath_version_unspecified)
        nw_protocol_stack_set_transport_protocol(stack, tcp)
        let options = try #require(nw_protocol_stack_copy_transport_protocol(stack))
        let settings: NWProtocolTCP.Options = nwUnwrap(options)
        #expect(nw_protocol_definition_is_equal(nw_protocol_options_copy_definition(options), nw_protocol_copy_tcp_definition()))
        #expect(settings.noDelay && settings.noPush && settings.noOptions && settings.enableKeepalive)
        #expect(settings.keepaliveCount == 3 && settings.keepaliveIdle == 30 && settings.keepaliveInterval == 5)
        #expect(settings.maximumSegmentSize == 1200 && settings.connectionTimeout == 15 && settings.persistTimeout == 10)
        #expect(settings.connectionDropTime == 90 && settings.retransmitFinDrop && settings.disableAckStretching)
        #expect(settings.enableFastOpen && settings.disableECN)

        let ip = try #require(nw_protocol_stack_copy_internet_protocol(stack))
        nw_ip_options_set_version(ip, nw_ip_version_6)
        nw_ip_options_set_hop_limit(ip, 42)
        nw_ip_options_set_use_minimum_mtu(ip, true)
        nw_ip_options_set_disable_fragmentation(ip, true)
        nw_ip_options_set_calculate_receive_time(ip, true)
        nw_ip_options_set_disable_multicast_loopback(ip, true)
        nw_ip_options_set_local_address_preference(ip, nw_ip_local_address_preference_temporary)
        let swift: NWParameters = nwUnwrap(params)
        let internet = try #require(swift.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)
        #expect(internet.version == .v6 && internet.hopLimit == 42 && internet.useMinimumMTU)
        #expect(internet.disableFragmentation && internet.shouldCalculateReceiveTime)
        #expect(internet.disableMulticastLoopback && internet.localAddressPreference == .temporary)
    }

    @Test func webSocketNegotiationPreservesProtocolOrderAndResponseHeaders() throws {
        let stack = nw_parameters_copy_default_protocol_stack(nw_parameters_create())
        nw_protocol_stack_clear_application_protocols(stack)
        nw_protocol_stack_prepend_application_protocol(stack, nw_tls_create_options())
        let socket = nw_ws_create_options(nw_ws_version_13)
        nw_ws_options_add_additional_header(socket, "X-Trace", "demo")
        nw_ws_options_add_subprotocol(socket, "notes")
        nw_ws_options_set_auto_reply_ping(socket, true)
        nw_ws_options_set_maximum_message_size(socket, 2048)
        nw_ws_options_set_skip_handshake(socket, false)
        nw_protocol_stack_prepend_application_protocol(stack, socket)
        var layers: [nw_protocol_definition_t] = []
        nw_protocol_stack_iterate_application_protocols(stack) { layers.append(nw_protocol_options_copy_definition($0)) }
        try #require(layers.count == 2)
        #expect(nw_protocol_definition_is_equal(layers[0], nw_protocol_copy_ws_definition()))
        #expect(nw_protocol_definition_is_equal(layers[1], nw_protocol_copy_tls_definition()))
        let response = nw_ws_response_create(nw_ws_response_status_accept, "notes")
        nw_ws_response_add_additional_header(response, "X-Trace", "demo")
        nw_ws_response_add_additional_header(response, "X-Count", "2")
        let selected = try #require(nw_ws_response_get_selected_subprotocol(response))
        #expect(String(cString: selected) == "notes" && nw_ws_response_get_status(response) == nw_ws_response_status_accept)
        var fields: [String: String] = [:]
        let hasHeaders = nw_ws_response_enumerate_additional_headers(response) { key, value in
            fields[String(cString: key)] = String(cString: value)
            return true
        }
        #expect(hasHeaders && fields == ["X-Trace": "demo", "X-Count": "2"])
        let rejection = nw_ws_response_create(nw_ws_response_status_reject, nil)
        #expect(nw_ws_response_get_status(rejection) == nw_ws_response_status_reject)
        #expect(nw_ws_response_get_selected_subprotocol(rejection) == nil && nw_ws_response_get_status(nil) == nw_ws_response_status_invalid)
    }

    @Test func finalContentCarriesOneMetadataRecordPerProtocol() throws {
        let first = nw_content_context_create("first")
        let last = nw_content_context_create("last")
        nw_content_context_set_antecedent(last, first)
        nw_content_context_set_is_final(last, true)
        nw_content_context_set_expiration_milliseconds(last, 2500)
        nw_content_context_set_relative_priority(last, 0.75)
        let previous = try #require(nw_content_context_copy_antecedent(last))
        #expect(String(cString: nw_content_context_get_identifier(previous)) == "first")
        #expect(nw_content_context_get_is_final(last) && !nw_content_context_get_is_final(previous))
        #expect(nw_content_context_get_expiration_milliseconds(last) == 2500)
        #expect(nw_content_context_get_relative_priority(last) == 0.75)
        let ip = nw_ip_create_metadata()
        let close = nw_ws_create_metadata(nw_ws_opcode_close)
        nw_ws_metadata_set_close_code(close, nw_ws_close_code_normal_closure)
        for item in [nw_ws_create_metadata(nw_ws_opcode_text), ip, close] {
            nw_content_context_set_metadata_for_protocol(last, item)
        }
        var count = 0
        nw_content_context_foreach_protocol_metadata(last) { definition, metadata in
            #expect(nw_protocol_definition_is_equal(definition, nw_protocol_metadata_copy_definition(metadata)))
            count += 1
        }
        #expect(count == 2 && nw_protocol_metadata_is_ip(ip))
        let ws = try #require(nw_content_context_copy_protocol_metadata(last, nw_protocol_copy_ws_definition()))
        #expect(nw_protocol_metadata_is_ws(ws) && nw_ws_metadata_get_opcode(ws) == nw_ws_opcode_close)
        #expect(nw_ws_metadata_get_close_code(ws) == nw_ws_close_code_normal_closure)
        let response = nw_ws_metadata_copy_server_response(ws)
        #expect(nw_ws_response_get_status(response) == nw_ws_response_status_accept)
        #expect(nw_ws_response_get_selected_subprotocol(response) == nil)
        #expect(nw_content_context_copy_protocol_metadata(last, nw_protocol_copy_ip_definition()) != nil)
        #expect(nw_content_context_copy_protocol_metadata(last, nw_protocol_copy_tcp_definition()) == nil)
        let udp = nw_udp_create_metadata()
        #expect(nw_protocol_metadata_is_udp(udp) && !nw_protocol_metadata_is_tcp(udp))
        #expect(!nw_protocol_metadata_is_tls(udp) && !nw_protocol_metadata_is_framer_message(udp))
        #expect(nw_tcp_get_available_send_buffer(udp) == 0 && nw_tcp_get_available_receive_buffer(udp) == 0)
        #expect(nw_tcp_set_max_pacing_rate(udp, 1024) != 0)
    }
}
