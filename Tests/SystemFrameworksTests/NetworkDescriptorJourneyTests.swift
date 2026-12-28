#if canImport(Android)
import Android
#endif
import Dispatch
import Foundation
@testable import Network
import Testing

@Suite struct NetworkDescriptorJourneyTests {
    @Test func multicastDescriptorFiltersMembersAndTracksExtractedPeersBeforeJoining() throws {
        let descriptor = nw_group_descriptor_create_multicast(nw_endpoint_create_host("239.10.1.1", "7400"))
        let second = nw_endpoint_create_host("239.10.1.2", "7401")
        let local = nw_endpoint_create_host("127.0.0.1", "7402")
        #expect(nw_group_descriptor_add_endpoint(descriptor, second))
        #expect(nw_group_descriptor_add_endpoint(descriptor, second))
        #expect(!nw_group_descriptor_add_endpoint(descriptor, local))
        nw_multicast_group_descriptor_set_specific_source(descriptor, local)
        nw_multicast_group_descriptor_set_disable_unicast_traffic(descriptor, true)
        let settings = nw_parameters_create_secure_udp(_nw_parameters_configure_protocol_disable,
                                                       _nw_parameters_configure_protocol_default_configuration)
        nw_parameters_set_local_only(settings, true)
        let group = nw_connection_group_create(descriptor, settings)
        defer { nw_connection_group_cancel(group) }
        let copy = nw_connection_group_copy_descriptor(group)
        #expect(nw_multicast_group_descriptor_get_disable_unicast_traffic(copy))
        #expect(nw_parameters_get_local_only(nw_connection_group_copy_parameters(group)))
        var members = [UInt16]()
        nw_group_descriptor_enumerate_endpoints(copy) { endpoint in
            members.append(nw_endpoint_get_port(endpoint))
            return true
        }
        #expect(members == [7400, 7401])
        let extracted = try #require(nw_connection_group_extract_connection(group, local, nil))
        #expect(nw_endpoint_get_port(nw_connection_copy_endpoint(extracted)) == 7402)
        #expect(nw_parameters_get_reuse_local_address(nw_connection_copy_parameters(extracted)))
        #expect(nw_connection_group_reinsert_extracted_connection(group, extracted))
        #expect(!nw_connection_group_reinsert_extracted_connection(group, extracted))
        let outbound = nw_content_context_create("local draft")
        #expect(nw_connection_group_copy_remote_endpoint_for_message(group, outbound) == nil)
        #expect(nw_connection_group_copy_local_endpoint_for_message(group, outbound) == nil)
        #expect(nw_connection_group_copy_path_for_message(group, outbound) == nil)
        #expect(nw_connection_group_extract_connection_for_message(group, outbound) == nil)
        let udp = nw_protocol_copy_udp_definition()
        #expect(nw_connection_group_copy_protocol_metadata(group, udp) != nil)
        #expect(nw_connection_group_copy_protocol_metadata_for_message(group, outbound, udp) != nil)
        nw_connection_group_reply(group, outbound, outbound, nil)
        let failures = Inbox<Int32>()
        nw_connection_group_send_message(group, nil, local, outbound) { error in
            if let error { failures.put(nw_error_get_error_code(error)) }
        }
        #expect(failures.wait() == POSIXErrorCode.ENOTCONN.rawValue)
    }

    @Test func aServiceNameCannotBeJoinedAsAMulticastAddress() {
        let service = nw_endpoint_create_bonjour_service("Schedule", "_schedule._udp", "local.")
        let descriptor = nw_group_descriptor_create_multicast(service)
        let parameters = nw_parameters_create_secure_udp(_nw_parameters_configure_protocol_disable,
                                                         _nw_parameters_configure_protocol_default_configuration)
        let group = nw_connection_group_create(descriptor, parameters)
        defer { nw_connection_group_cancel(group) }
        nw_connection_group_set_queue(group, DispatchQueue(label: "test.network.invalid.group"))
        let events = Inbox<Int32>()
        nw_connection_group_set_state_changed_handler(group) { state, failure in
            if state == nw_connection_group_state_failed, let failure {
                events.put(nw_error_get_error_code(failure))
            }
        }
        nw_connection_group_set_receive_handler(group, 128, true) { _, _, _ in events.put(-1) }
        nw_connection_group_set_new_connection_handler(group) { _ in events.put(-2) }
        nw_connection_group_start(group)
        #expect(events.wait() == POSIXErrorCode.EINVAL.rawValue)
        nw_connection_group_set_receive_handler(group, 0, false, nil)
        nw_connection_group_set_new_connection_handler(group, nil)
    }

    @Test func advertisementAndBrowseResultsPreserveTXTRecordsWithoutPublishing() throws {
        let descriptor = try #require(nw_advertise_descriptor_create_bonjour_service("Schedule", "_schedule._tcp", nil))
        nw_advertise_descriptor_set_no_auto_rename(descriptor, true)
        #expect(nw_advertise_descriptor_get_no_auto_rename(descriptor))
        let initial = NWTXTRecord(["version": "1", "color": "blue"])
        initial.data.withUnsafeBytes { bytes in
            nw_advertise_descriptor_set_txt_record(descriptor, bytes.baseAddress, bytes.count)
        }
        let saved = try #require(nw_advertise_descriptor_copy_txt_record_object(descriptor))
        #expect(nw_txt_record_get_key_count(saved) == 2)
        #expect(nw_txt_record_find_key(saved, "") == nw_txt_record_find_key_invalid)
        let endpoint = NWEndpoint.service(name: "Schedule", type: "_schedule._tcp", domain: "local.", interface: nil)
        func result(_ text: NWTXTRecord) -> nw_browse_result_t {
            let value = NWBrowser.Result(endpoint: endpoint, metadata: .bonjour(text))
            return NWCObject(NWCBrowseResult(result: value))
        }
        let old = result(initial)
        let new = result(NWTXTRecord(["version": "2", "color": "green"]))
        #expect(nw_txt_record_is_equal(saved, nw_browse_result_copy_txt_record_object(old)))
        #expect(nw_endpoint_copy_txt_record(nw_browse_result_copy_endpoint(old)) == nil)
        var count = 0
        nw_browse_result_enumerate_interfaces(old) { _ in count += 1; return true }
        #expect(count == nw_browse_result_get_interfaces_count(old))
        #expect(nw_browse_result_get_changes(nil, nil) == nw_browse_result_change_t(nw_browse_result_change_invalid))
        #expect(nw_browse_result_get_changes(old, old) == nw_browse_result_change_t(nw_browse_result_change_identical))
        let flags = Int(nw_browse_result_get_changes(old, new))
        #expect(flags == nw_browse_result_change_txt_record_changed)
        #expect(flags & (nw_browse_result_change_interface_added | nw_browse_result_change_interface_removed) == 0)
        let update = nw_browse_result_copy_txt_record_object(new)
        nw_advertise_descriptor_set_txt_record_object(descriptor, update)
        #expect(nw_txt_record_is_equal(update, nw_advertise_descriptor_copy_txt_record_object(descriptor)))
        let tcp = nw_parameters_create_secure_tcp(_nw_parameters_configure_protocol_disable,
                                                  _nw_parameters_configure_protocol_default_configuration)
        let listener = try #require(nw_listener_create(tcp))
        nw_listener_set_advertise_descriptor(listener, descriptor)
        nw_listener_set_advertised_endpoint_changed_handler(listener, nil)
        nw_listener_set_advertise_descriptor(listener, nil)
        nw_listener_cancel(listener)
    }

    @Test func browserKeepsTheRequestedApplicationServiceAndLocalScope() throws {
        let parameters = nw_parameters_create()
        nw_parameters_set_local_only(parameters, true)
        let descriptor = nw_browse_descriptor_create_application_service("schedule")
        let browser = nw_browser_create(descriptor, parameters)
        defer { nw_browser_cancel(browser) }
        let copy = nw_browser_copy_browse_descriptor(browser)
        let name = try #require(nw_browse_descriptor_get_application_service_name(copy))
        #expect(String(cString: name) == "schedule")
        #expect(nw_parameters_get_local_only(nw_browser_copy_parameters(browser)))
        #expect(nw_browser_state_failed != nw_browser_state_waiting && nw_browser_state_invalid != nw_browser_state_failed)
    }
}

extension NetworkDescriptorJourneyTests {
    @Test func groupMessagesPreserveTheSenderAndPassTheirPeerBackThroughTheCHandler() throws {
        let descriptor = nw_group_descriptor_create_multicast(nw_endpoint_create_host("239.10.1.1", "7400"))
        let parameters = nw_parameters_create_secure_udp(_nw_parameters_configure_protocol_disable,
                                                         _nw_parameters_configure_protocol_default_configuration)
        let handle = nw_connection_group_create(descriptor, parameters)
        defer { nw_connection_group_cancel(handle) }
        let box: NWCGroup = nwUnwrap(handle)
        let message = NWConnectionGroup.Message(identifier: "event", metadata: [NWProtocolUDP.Metadata()])
        message.group = box.group
        message.sender = .hostPort(host: "127.0.0.1", port: 7510)
        message.receiver = .hostPort(host: "239.10.1.1", port: 7400)
        let inbound = NWCContentContext.object(message)
        let copy = NWConnectionGroup.Message(nw: inbound)
        #expect(copy.remoteEndpoint == message.sender && copy.localEndpoint == message.receiver)
        let local = try #require(nw_connection_group_copy_local_endpoint_for_message(handle, inbound))
        let peer = try #require(nw_connection_group_copy_remote_endpoint_for_message(handle, inbound))
        #expect(nw_endpoint_get_port(local) == 7400 && nw_endpoint_get_port(peer) == 7510)
        let connection = try #require(nw_connection_group_extract_connection_for_message(handle, inbound))
        let ports = Inbox<UInt16>()
        nw_connection_group_set_new_connection_handler(handle) { incoming in
            ports.put(nw_endpoint_get_port(nw_connection_copy_endpoint(incoming)))
        }
        let deliver = try #require(box.group.newConnectionHandler)
        deliver(NWCConnection.unwrap(connection).connection)
        #expect(ports.wait() == 7510)
        #expect(nw_connection_group_reinsert_extracted_connection(handle, connection))
        let configured = try #require(nw_connection_group_extract_connection(handle, peer, nw_udp_create_options()))
        let settings: NWParameters = nwUnwrap(nw_connection_copy_parameters(configured))
        #expect(settings.defaultProtocolStack.applicationProtocols.first is NWProtocolUDP.Options)
        #expect(nw_connection_group_reinsert_extracted_connection(handle, configured))

        // No socket is joined. A payload for this peer should fail once without leaving the process.
        let payload = NWCData.dispatchData(Data([3, 2, 1]))
        let response = nw_content_context_create("acknowledgement")
        nw_connection_group_reply(handle, inbound, response, payload)
        let failures = Inbox<Int32>()
        nw_connection_group_send_message(handle, payload, peer, response) { error in
            failures.put(error.map(nw_error_get_error_code) ?? 0)
        }
        #expect(failures.wait() == POSIXErrorCode.ENOTCONN.rawValue)
    }
}
