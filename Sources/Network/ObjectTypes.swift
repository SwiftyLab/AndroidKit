import Foundation

// The object types of the nw_* C API, which Swift sees as protocols. Network's Swift API uses `nw_endpoint_t` for
// `NWEndpoint.opaque`; nothing in AndroidKit makes these objects.

public protocol OS_nw_advertise_descriptor: NSObjectProtocol {}
public typealias nw_advertise_descriptor_t = any OS_nw_advertise_descriptor

public protocol OS_nw_browse_descriptor: NSObjectProtocol {}
public typealias nw_browse_descriptor_t = any OS_nw_browse_descriptor

public protocol OS_nw_browse_result: NSObjectProtocol {}
public typealias nw_browse_result_t = any OS_nw_browse_result

public protocol OS_nw_browser: NSObjectProtocol {}
public typealias nw_browser_t = any OS_nw_browser

public protocol OS_nw_connection: NSObjectProtocol {}
public typealias nw_connection_t = any OS_nw_connection

public protocol OS_nw_connection_group: NSObjectProtocol {}
public typealias nw_connection_group_t = any OS_nw_connection_group

public protocol OS_nw_content_context: NSObjectProtocol {}
public typealias nw_content_context_t = any OS_nw_content_context

public protocol OS_nw_data_transfer_report: NSObjectProtocol {}
public typealias nw_data_transfer_report_t = any OS_nw_data_transfer_report

public protocol OS_nw_endpoint: NSObjectProtocol, Sendable {}
public typealias nw_endpoint_t = any OS_nw_endpoint

public protocol OS_nw_error: NSObjectProtocol {}
public typealias nw_error_t = any OS_nw_error

public protocol OS_nw_establishment_report: NSObjectProtocol {}
public typealias nw_establishment_report_t = any OS_nw_establishment_report

@available(Android, unavailable, message: "Not available on Android: apps cannot send raw Ethernet frames")
public protocol OS_nw_ethernet_channel: NSObjectProtocol {}
@available(Android, unavailable, message: "Not available on Android: apps cannot send raw Ethernet frames")
public typealias nw_ethernet_channel_t = any OS_nw_ethernet_channel

public protocol OS_nw_framer: NSObjectProtocol {}
public typealias nw_framer_t = any OS_nw_framer

public protocol OS_nw_group_descriptor: NSObjectProtocol {}
public typealias nw_group_descriptor_t = any OS_nw_group_descriptor

public protocol OS_nw_interface: NSObjectProtocol {}
public typealias nw_interface_t = any OS_nw_interface

public protocol OS_nw_listener: NSObjectProtocol {}
public typealias nw_listener_t = any OS_nw_listener

public protocol OS_nw_object: NSObjectProtocol {}
public typealias nw_object_t = any OS_nw_object

public protocol OS_nw_parameters: NSObjectProtocol {}
public typealias nw_parameters_t = any OS_nw_parameters

public protocol OS_nw_path: NSObjectProtocol {}
public typealias nw_path_t = any OS_nw_path

public protocol OS_nw_path_monitor: NSObjectProtocol {}
public typealias nw_path_monitor_t = any OS_nw_path_monitor

public protocol OS_nw_privacy_context: NSObjectProtocol {}
public typealias nw_privacy_context_t = any OS_nw_privacy_context

public protocol OS_nw_protocol_definition: NSObjectProtocol {}
public typealias nw_protocol_definition_t = any OS_nw_protocol_definition

public protocol OS_nw_protocol_metadata: NSObjectProtocol {}
public typealias nw_protocol_metadata_t = any OS_nw_protocol_metadata

public protocol OS_nw_protocol_options: NSObjectProtocol {}
public typealias nw_protocol_options_t = any OS_nw_protocol_options

public protocol OS_nw_protocol_stack: NSObjectProtocol {}
public typealias nw_protocol_stack_t = any OS_nw_protocol_stack

public protocol OS_nw_proxy_config: NSObjectProtocol {}
public typealias nw_proxy_config_t = any OS_nw_proxy_config

public protocol OS_nw_relay_hop: NSObjectProtocol {}
public typealias nw_relay_hop_t = any OS_nw_relay_hop

public protocol OS_nw_resolution_report: NSObjectProtocol {}
public typealias nw_resolution_report_t = any OS_nw_resolution_report

public protocol OS_nw_resolver_config: NSObjectProtocol {}
public typealias nw_resolver_config_t = any OS_nw_resolver_config

public protocol OS_nw_txt_record: NSObjectProtocol {}
public typealias nw_txt_record_t = any OS_nw_txt_record

public protocol OS_nw_ws_request: NSObjectProtocol {}
public typealias nw_ws_request_t = any OS_nw_ws_request

public protocol OS_nw_ws_response: NSObjectProtocol {}
public typealias nw_ws_response_t = any OS_nw_ws_response

