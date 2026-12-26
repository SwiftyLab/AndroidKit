import Foundation

// The C API's parameters, protocol stacks, options, metadata and definitions, over the Swift types.

extension NWInterface.InterfaceType {
    var nwType: nw_interface_type_t {
        switch self {
        case .other: nw_interface_type_other
        case .wifi: nw_interface_type_wifi
        case .cellular: nw_interface_type_cellular
        case .wiredEthernet: nw_interface_type_wired
        case .loopback: nw_interface_type_loopback
        }
    }

    init(nw: nw_interface_type_t) {
        switch nw {
        case nw_interface_type_wifi: self = .wifi
        case nw_interface_type_cellular: self = .cellular
        case nw_interface_type_wired: self = .wiredEthernet
        case nw_interface_type_loopback: self = .loopback
        default: self = .other
        }
    }
}

extension NWParameters.ServiceClass {
    var nwClass: nw_service_class_t {
        switch self {
        case .bestEffort: nw_service_class_best_effort
        case .background: nw_service_class_background
        case .interactiveVideo: nw_service_class_interactive_video
        case .interactiveVoice: nw_service_class_interactive_voice
        case .responsiveData: nw_service_class_responsive_data
        case .signaling: nw_service_class_signaling
        }
    }

    init(nw: nw_service_class_t) {
        switch nw {
        case nw_service_class_background: self = .background
        case nw_service_class_interactive_video: self = .interactiveVideo
        case nw_service_class_interactive_voice: self = .interactiveVoice
        case nw_service_class_responsive_data: self = .responsiveData
        case nw_service_class_signaling: self = .signaling
        default: self = .bestEffort
        }
    }
}

private func parametersOf(_ object: nw_parameters_t, _ function: String = #function) -> NWParameters { nwUnwrap(object, function) }

/// Runs a configure block on `options`; false when the block was `_nw_parameters_configure_protocol_disable`.
private func configured(_ block: nw_parameters_configure_protocol_block_t, _ options: NWProtocolOptions) -> Bool {
    let object = NWCObject(options)
    block(object)
    return !object.disabled
}

// What the C headers' NW_PARAMETERS_DEFAULT_CONFIGURATION and NW_PARAMETERS_DISABLE_PROTOCOL name.
nonisolated(unsafe) public let _nw_parameters_configure_protocol_default_configuration: nw_parameters_configure_protocol_block_t = { _ in }
nonisolated(unsafe) public let _nw_parameters_configure_protocol_disable: nw_parameters_configure_protocol_block_t = { options in
    (options as? NWCObject)?.disabled = true
}

@discardableResult public func nw_parameters_create() -> nw_parameters_t { NWCObject(NWParameters()) }

@discardableResult public func nw_parameters_create_secure_tcp(_ configure_tls: @escaping nw_parameters_configure_protocol_block_t,
                                                               _ configure_tcp: @escaping nw_parameters_configure_protocol_block_t) -> nw_parameters_t {
    let tcp = NWProtocolTCP.Options()
    _ = configured(configure_tcp, tcp)
    let tls = NWProtocolTLS.Options()
    guard configured(configure_tls, tls) else { return NWCObject(NWParameters(tls: nil, tcp: tcp)) }
    return NWCObject(NWParameters(tls: tls, tcp: tcp))
}

@discardableResult public func nw_parameters_create_secure_udp(_ configure_dtls: @escaping nw_parameters_configure_protocol_block_t,
                                                               _ configure_udp: @escaping nw_parameters_configure_protocol_block_t) -> nw_parameters_t {
    let udp = NWProtocolUDP.Options()
    _ = configured(configure_udp, udp)
    let dtls = NWProtocolTLS.Options()
    guard configured(configure_dtls, dtls) else { return NWCObject(NWParameters(dtls: nil, udp: udp)) }
    return NWCObject(NWParameters(dtls: dtls, udp: udp))
}

@discardableResult public func nw_parameters_copy(_ parameters: nw_parameters_t) -> nw_parameters_t { NWCObject(parametersOf(parameters).copy()) }

@discardableResult public func nw_parameters_copy_default_protocol_stack(_ parameters: nw_parameters_t) -> nw_protocol_stack_t {
    NWCObject(parametersOf(parameters).defaultProtocolStack)
}

public func nw_parameters_require_interface(_ parameters: nw_parameters_t, _ interface: nw_interface_t?) {
    parametersOf(parameters).requiredInterface = interface.map { nwUnwrap($0, as: NWInterface.self) }
}

@discardableResult public func nw_parameters_copy_required_interface(_ parameters: nw_parameters_t) -> nw_interface_t? {
    parametersOf(parameters).requiredInterface.map { NWCObject($0) }
}

public func nw_parameters_prohibit_interface(_ parameters: nw_parameters_t, _ interface: nw_interface_t) {
    let made = parametersOf(parameters)
    made.prohibitedInterfaces = (made.prohibitedInterfaces ?? []) + [nwUnwrap(interface, as: NWInterface.self)]
}

public func nw_parameters_clear_prohibited_interfaces(_ parameters: nw_parameters_t) { parametersOf(parameters).prohibitedInterfaces = nil }

public func nw_parameters_iterate_prohibited_interfaces(_ parameters: nw_parameters_t, _ iterate_block: (nw_interface_t) -> Bool) {
    for interface in parametersOf(parameters).prohibitedInterfaces ?? [] where !iterate_block(NWCObject(interface)) { break }
}

public func nw_parameters_set_required_interface_type(_ parameters: nw_parameters_t, _ interface_type: nw_interface_type_t) {
    parametersOf(parameters).requiredInterfaceType = NWInterface.InterfaceType(nw: interface_type)
}

@discardableResult public func nw_parameters_get_required_interface_type(_ parameters: nw_parameters_t) -> nw_interface_type_t {
    parametersOf(parameters).requiredInterfaceType.nwType
}

public func nw_parameters_prohibit_interface_type(_ parameters: nw_parameters_t, _ interface_type: nw_interface_type_t) {
    let made = parametersOf(parameters)
    made.prohibitedInterfaceTypes = (made.prohibitedInterfaceTypes ?? []) + [NWInterface.InterfaceType(nw: interface_type)]
}

public func nw_parameters_clear_prohibited_interface_types(_ parameters: nw_parameters_t) { parametersOf(parameters).prohibitedInterfaceTypes = nil }

public func nw_parameters_iterate_prohibited_interface_types(_ parameters: nw_parameters_t, _ iterate_block: (nw_interface_type_t) -> Bool) {
    for type in parametersOf(parameters).prohibitedInterfaceTypes ?? [] where !iterate_block(type.nwType) { break }
}

public func nw_parameters_set_prohibit_expensive(_ parameters: nw_parameters_t, _ prohibit_expensive: Bool) {
    parametersOf(parameters).prohibitExpensivePaths = prohibit_expensive
}

@discardableResult public func nw_parameters_get_prohibit_expensive(_ parameters: nw_parameters_t) -> Bool { parametersOf(parameters).prohibitExpensivePaths }

public func nw_parameters_set_prohibit_constrained(_ parameters: nw_parameters_t, _ prohibit_constrained: Bool) {
    parametersOf(parameters).prohibitConstrainedPaths = prohibit_constrained
}

@discardableResult public func nw_parameters_get_prohibit_constrained(_ parameters: nw_parameters_t) -> Bool { parametersOf(parameters).prohibitConstrainedPaths }

public func nw_parameters_set_allow_ultra_constrained(_ parameters: nw_parameters_t, _ allow_ultra_constrained: Bool) {
    parametersOf(parameters).allowUltraConstrainedPaths = allow_ultra_constrained
}

@discardableResult public func nw_parameters_get_allow_ultra_constrained(_ parameters: nw_parameters_t) -> Bool { parametersOf(parameters).allowUltraConstrainedPaths }

public func nw_parameters_set_reuse_local_address(_ parameters: nw_parameters_t, _ reuse_local_address: Bool) {
    parametersOf(parameters).allowLocalEndpointReuse = reuse_local_address
}

@discardableResult public func nw_parameters_get_reuse_local_address(_ parameters: nw_parameters_t) -> Bool { parametersOf(parameters).allowLocalEndpointReuse }

public func nw_parameters_set_local_endpoint(_ parameters: nw_parameters_t, _ local_endpoint: nw_endpoint_t?) {
    parametersOf(parameters).requiredLocalEndpoint = local_endpoint.map(NWEndpoint.init(nwObject:))
}

@discardableResult public func nw_parameters_copy_local_endpoint(_ parameters: nw_parameters_t) -> nw_endpoint_t? {
    parametersOf(parameters).requiredLocalEndpoint?.nwObject
}

public func nw_parameters_set_local_only(_ parameters: nw_parameters_t, _ local_only: Bool) { parametersOf(parameters).acceptLocalOnly = local_only }
@discardableResult public func nw_parameters_get_local_only(_ parameters: nw_parameters_t) -> Bool { parametersOf(parameters).acceptLocalOnly }

public func nw_parameters_set_prefer_no_proxy(_ parameters: nw_parameters_t, _ prefer_no_proxy: Bool) { parametersOf(parameters).preferNoProxies = prefer_no_proxy }
@discardableResult public func nw_parameters_get_prefer_no_proxy(_ parameters: nw_parameters_t) -> Bool { parametersOf(parameters).preferNoProxies }

public func nw_parameters_set_include_peer_to_peer(_ parameters: nw_parameters_t, _ include_peer_to_peer: Bool) {
    parametersOf(parameters).includePeerToPeer = include_peer_to_peer
}

@discardableResult public func nw_parameters_get_include_peer_to_peer(_ parameters: nw_parameters_t) -> Bool { parametersOf(parameters).includePeerToPeer }

public func nw_parameters_set_fast_open_enabled(_ parameters: nw_parameters_t, _ fast_open_enabled: Bool) { parametersOf(parameters).allowFastOpen = fast_open_enabled }
@discardableResult public func nw_parameters_get_fast_open_enabled(_ parameters: nw_parameters_t) -> Bool { parametersOf(parameters).allowFastOpen }

public func nw_parameters_set_requires_dnssec_validation(_ parameters: nw_parameters_t, _ requires_dnssec_validation: Bool) {
    parametersOf(parameters).requiresDNSSECValidation = requires_dnssec_validation
}

@discardableResult public func nw_parameters_requires_dnssec_validation(_ parameters: nw_parameters_t) -> Bool { parametersOf(parameters).requiresDNSSECValidation }

public func nw_parameters_set_service_class(_ parameters: nw_parameters_t, _ service_class: nw_service_class_t) {
    parametersOf(parameters).serviceClass = NWParameters.ServiceClass(nw: service_class)
}

@discardableResult public func nw_parameters_get_service_class(_ parameters: nw_parameters_t) -> nw_service_class_t { parametersOf(parameters).serviceClass.nwClass }

public func nw_parameters_set_multipath_service(_ parameters: nw_parameters_t, _ multipath_service: nw_multipath_service_t) {
    parametersOf(parameters).multipathServiceType = switch multipath_service {
    case nw_multipath_service_handover: .handover
    case nw_multipath_service_interactive: .interactive
    case nw_multipath_service_aggregate: .aggregate
    default: .disabled
    }
}

@discardableResult public func nw_parameters_get_multipath_service(_ parameters: nw_parameters_t) -> nw_multipath_service_t {
    switch parametersOf(parameters).multipathServiceType {
    case .disabled: nw_multipath_service_disabled
    case .handover: nw_multipath_service_handover
    case .interactive: nw_multipath_service_interactive
    case .aggregate: nw_multipath_service_aggregate
    }
}

public func nw_parameters_set_expired_dns_behavior(_ parameters: nw_parameters_t, _ expired_dns_behavior: nw_parameters_expired_dns_behavior_t) {
    parametersOf(parameters).expiredDNSBehavior = switch expired_dns_behavior {
    case nw_parameters_expired_dns_behavior_allow: .allow
    case nw_parameters_expired_dns_behavior_prohibit: .prohibit
    case nw_parameters_expired_dns_behavior_persistent: .persistent
    default: .systemDefault
    }
}

@discardableResult public func nw_parameters_get_expired_dns_behavior(_ parameters: nw_parameters_t) -> nw_parameters_expired_dns_behavior_t {
    switch parametersOf(parameters).expiredDNSBehavior {
    case .systemDefault: nw_parameters_expired_dns_behavior_default
    case .allow: nw_parameters_expired_dns_behavior_allow
    case .prohibit: nw_parameters_expired_dns_behavior_prohibit
    case .persistent: nw_parameters_expired_dns_behavior_persistent
    }
}

public func nw_parameters_set_attribution(_ parameters: nw_parameters_t, _ attribution: nw_parameters_attribution_t) {
    parametersOf(parameters).attribution = attribution == .user ? .user : .developer
}

@discardableResult public func nw_parameters_get_attribution(_ parameters: nw_parameters_t) -> nw_parameters_attribution_t {
    parametersOf(parameters).attribution == .user ? .user : .developer
}

public func nw_parameters_set_privacy_context(_ parameters: nw_parameters_t, _ privacy_context: nw_privacy_context_t) {
    parametersOf(parameters).setPrivacyContext(nwUnwrap(privacy_context))
}

// MARK: Protocol stacks

private func stackOf(_ object: nw_protocol_stack_t, _ function: String = #function) -> NWParameters.ProtocolStack { nwUnwrap(object, function) }

public func nw_protocol_stack_prepend_application_protocol(_ stack: nw_protocol_stack_t, _ protocol: nw_protocol_options_t) {
    stackOf(stack).applicationProtocols.insert(nwUnwrap(`protocol`), at: 0)
}

public func nw_protocol_stack_clear_application_protocols(_ stack: nw_protocol_stack_t) { stackOf(stack).applicationProtocols = [] }

public func nw_protocol_stack_iterate_application_protocols(_ stack: nw_protocol_stack_t, _ iterate_block: (nw_protocol_options_t) -> Void) {
    for options in stackOf(stack).applicationProtocols { iterate_block(NWCObject(options)) }
}

@discardableResult public func nw_protocol_stack_copy_transport_protocol(_ stack: nw_protocol_stack_t) -> nw_protocol_options_t? {
    stackOf(stack).transportProtocol.map { NWCObject($0) }
}

public func nw_protocol_stack_set_transport_protocol(_ stack: nw_protocol_stack_t, _ protocol: nw_protocol_options_t) {
    stackOf(stack).transportProtocol = nwUnwrap(`protocol`)
}

@discardableResult public func nw_protocol_stack_copy_internet_protocol(_ stack: nw_protocol_stack_t) -> nw_protocol_options_t? {
    stackOf(stack).internetProtocol.map { NWCObject($0) }
}

// MARK: Definitions, options and metadata

@discardableResult public func nw_protocol_copy_ip_definition() -> nw_protocol_definition_t { NWCObject(NWProtocolIP.definition) }
@discardableResult public func nw_protocol_copy_tcp_definition() -> nw_protocol_definition_t { NWCObject(NWProtocolTCP.definition) }
@discardableResult public func nw_protocol_copy_udp_definition() -> nw_protocol_definition_t { NWCObject(NWProtocolUDP.definition) }
@discardableResult public func nw_protocol_copy_tls_definition() -> nw_protocol_definition_t { NWCObject(NWProtocolTLS.definition) }
@discardableResult public func nw_protocol_copy_ws_definition() -> nw_protocol_definition_t { NWCObject(NWProtocolWebSocket.definition) }

@discardableResult public func nw_protocol_definition_is_equal(_ definition1: nw_protocol_definition_t, _ definition2: nw_protocol_definition_t) -> Bool {
    nwUnwrap(definition1, as: NWProtocolDefinition.self) == nwUnwrap(definition2, as: NWProtocolDefinition.self)
}

@discardableResult public func nw_protocol_options_copy_definition(_ options: nw_protocol_options_t) -> nw_protocol_definition_t {
    NWCObject(nwUnwrap(options, as: NWProtocolOptions.self).definition)
}

@discardableResult public func nw_protocol_metadata_copy_definition(_ metadata: nw_protocol_metadata_t) -> nw_protocol_definition_t {
    NWCObject(nwUnwrap(metadata, as: NWProtocolMetadata.self).definition)
}

private func metadataOf(_ object: nw_protocol_metadata_t) -> NWProtocolMetadata { nwUnwrap(object) }

@discardableResult public func nw_protocol_metadata_is_ip(_ metadata: nw_protocol_metadata_t) -> Bool { metadataOf(metadata) is NWProtocolIP.Metadata }
@discardableResult public func nw_protocol_metadata_is_tcp(_ metadata: nw_protocol_metadata_t) -> Bool { metadataOf(metadata) is NWProtocolTCP.Metadata }
@discardableResult public func nw_protocol_metadata_is_udp(_ metadata: nw_protocol_metadata_t) -> Bool { metadataOf(metadata) is NWProtocolUDP.Metadata }
@discardableResult public func nw_protocol_metadata_is_tls(_ metadata: nw_protocol_metadata_t) -> Bool { metadataOf(metadata) is NWProtocolTLS.Metadata }
@discardableResult public func nw_protocol_metadata_is_ws(_ metadata: nw_protocol_metadata_t) -> Bool { metadataOf(metadata) is NWProtocolWebSocket.Metadata }

@discardableResult public func nw_protocol_metadata_is_framer_message(_ metadata: nw_protocol_metadata_t) -> Bool {
    metadataOf(metadata) is NWProtocolFramer.Message
}

/// False: Android has no QUIC.
@discardableResult public func nw_protocol_options_is_quic(_ options: nw_protocol_options_t) -> Bool { false }

// MARK: TCP

private func tcpOptions(_ object: nw_protocol_options_t, _ function: String = #function) -> NWProtocolTCP.Options {
    guard let options = nwUnwrap(object, as: NWProtocolOptions.self, function) as? NWProtocolTCP.Options else {
        fatalError("\(function): not TCP options")
    }
    return options
}

@discardableResult public func nw_tcp_create_options() -> nw_protocol_options_t { NWCObject(NWProtocolTCP.Options()) }

public func nw_tcp_options_set_no_delay(_ options: nw_protocol_options_t, _ no_delay: Bool) { tcpOptions(options).noDelay = no_delay }
public func nw_tcp_options_set_no_push(_ options: nw_protocol_options_t, _ no_push: Bool) { tcpOptions(options).noPush = no_push }
public func nw_tcp_options_set_no_options(_ options: nw_protocol_options_t, _ no_options: Bool) { tcpOptions(options).noOptions = no_options }
public func nw_tcp_options_set_enable_keepalive(_ options: nw_protocol_options_t, _ enable_keepalive: Bool) { tcpOptions(options).enableKeepalive = enable_keepalive }
public func nw_tcp_options_set_keepalive_count(_ options: nw_protocol_options_t, _ keepalive_count: UInt32) { tcpOptions(options).keepaliveCount = Int(keepalive_count) }
public func nw_tcp_options_set_keepalive_idle_time(_ options: nw_protocol_options_t, _ keepalive_idle_time: UInt32) { tcpOptions(options).keepaliveIdle = Int(keepalive_idle_time) }
public func nw_tcp_options_set_keepalive_interval(_ options: nw_protocol_options_t, _ keepalive_interval: UInt32) { tcpOptions(options).keepaliveInterval = Int(keepalive_interval) }
public func nw_tcp_options_set_maximum_segment_size(_ options: nw_protocol_options_t, _ maximum_segment_size: UInt32) { tcpOptions(options).maximumSegmentSize = Int(maximum_segment_size) }
public func nw_tcp_options_set_connection_timeout(_ options: nw_protocol_options_t, _ connection_timeout: UInt32) { tcpOptions(options).connectionTimeout = Int(connection_timeout) }
public func nw_tcp_options_set_persist_timeout(_ options: nw_protocol_options_t, _ persist_timeout: UInt32) { tcpOptions(options).persistTimeout = Int(persist_timeout) }

public func nw_tcp_options_set_retransmit_connection_drop_time(_ options: nw_protocol_options_t, _ retransmit_connection_drop_time: UInt32) {
    tcpOptions(options).connectionDropTime = Int(retransmit_connection_drop_time)
}

public func nw_tcp_options_set_retransmit_fin_drop(_ options: nw_protocol_options_t, _ retransmit_fin_drop: Bool) { tcpOptions(options).retransmitFinDrop = retransmit_fin_drop }

public func nw_tcp_options_set_disable_ack_stretching(_ options: nw_protocol_options_t, _ disable_ack_stretching: Bool) {
    tcpOptions(options).disableAckStretching = disable_ack_stretching
}

public func nw_tcp_options_set_enable_fast_open(_ options: nw_protocol_options_t, _ enable_fast_open: Bool) { tcpOptions(options).enableFastOpen = enable_fast_open }
public func nw_tcp_options_set_disable_ecn(_ options: nw_protocol_options_t, _ disable_ecn: Bool) { tcpOptions(options).disableECN = disable_ecn }

/// Kept: Android connections are single-path TCP.
public func nw_tcp_options_set_multipath_force_version(_ options: nw_protocol_options_t, _ multipath_force_version: nw_multipath_version_t) {
    _ = tcpOptions(options)
}

private func tcpMetadata(_ object: nw_protocol_metadata_t, _ function: String = #function) -> NWProtocolTCP.Metadata? {
    nwUnwrap(object, as: NWProtocolMetadata.self, function) as? NWProtocolTCP.Metadata
}

@discardableResult public func nw_tcp_get_available_receive_buffer(_ metadata: nw_protocol_metadata_t) -> UInt32 {
    tcpMetadata(metadata)?.availableReceiveBuffer ?? 0
}

@discardableResult public func nw_tcp_get_available_send_buffer(_ metadata: nw_protocol_metadata_t) -> UInt32 {
    tcpMetadata(metadata)?.availableSendBuffer ?? 0
}

/// Sets `SO_MAX_PACING_RATE`; 0, or `EINVAL` for metadata that isn't TCP's.
@discardableResult public func nw_tcp_set_max_pacing_rate(_ metadata: nw_protocol_metadata_t, _ max_pacing_rate: UInt64) -> Int32 {
    guard let tcp = tcpMetadata(metadata) else { return EINVAL }
    tcp.setMaximumPacingRateBytesPerSecond(max_pacing_rate == 0 ? nil : max_pacing_rate)
    return 0
}

// MARK: UDP

@discardableResult public func nw_udp_create_options() -> nw_protocol_options_t { NWCObject(NWProtocolUDP.Options()) }

public func nw_udp_options_set_prefer_no_checksum(_ options: nw_protocol_options_t, _ prefer_no_checksum: Bool) {
    (nwUnwrap(options, as: NWProtocolOptions.self) as? NWProtocolUDP.Options)?.preferNoChecksum = prefer_no_checksum
}

@discardableResult public func nw_udp_create_metadata() -> nw_protocol_metadata_t { NWCObject(NWProtocolUDP.Metadata()) }

// MARK: TLS

@discardableResult public func nw_tls_create_options() -> nw_protocol_options_t { NWCObject(NWProtocolTLS.Options()) }

// MARK: IP

private func ipOptions(_ object: nw_protocol_options_t, _ function: String = #function) -> NWProtocolIP.Options? {
    nwUnwrap(object, as: NWProtocolOptions.self, function) as? NWProtocolIP.Options
}

public func nw_ip_options_set_version(_ options: nw_protocol_options_t, _ version: nw_ip_version_t) {
    ipOptions(options)?.version = version == nw_ip_version_4 ? .v4 : version == nw_ip_version_6 ? .v6 : .any
}

public func nw_ip_options_set_hop_limit(_ options: nw_protocol_options_t, _ hop_limit: UInt8) { ipOptions(options)?.hopLimit = hop_limit }
public func nw_ip_options_set_use_minimum_mtu(_ options: nw_protocol_options_t, _ use_minimum_mtu: Bool) { ipOptions(options)?.useMinimumMTU = use_minimum_mtu }

public func nw_ip_options_set_disable_fragmentation(_ options: nw_protocol_options_t, _ disable_fragmentation: Bool) {
    ipOptions(options)?.disableFragmentation = disable_fragmentation
}

public func nw_ip_options_set_calculate_receive_time(_ options: nw_protocol_options_t, _ calculate_receive_time: Bool) {
    ipOptions(options)?.shouldCalculateReceiveTime = calculate_receive_time
}

public func nw_ip_options_set_disable_multicast_loopback(_ options: nw_protocol_options_t, _ disable_multicast_loopback: Bool) {
    ipOptions(options)?.disableMulticastLoopback = disable_multicast_loopback
}

public func nw_ip_options_set_local_address_preference(_ options: nw_protocol_options_t, _ preference: nw_ip_local_address_preference_t) {
    ipOptions(options)?.localAddressPreference = preference == nw_ip_local_address_preference_temporary ? .temporary
        : preference == nw_ip_local_address_preference_stable ? .stable : .default
}

private func ipMetadata(_ object: nw_protocol_metadata_t, _ function: String = #function) -> NWProtocolIP.Metadata? {
    nwUnwrap(object, as: NWProtocolMetadata.self, function) as? NWProtocolIP.Metadata
}

@discardableResult public func nw_ip_create_metadata() -> nw_protocol_metadata_t { NWCObject(NWProtocolIP.Metadata()) }

public func nw_ip_metadata_set_ecn_flag(_ metadata: nw_protocol_metadata_t, _ ecn_flag: nw_ip_ecn_flag_t) {
    ipMetadata(metadata)?.ecn = switch ecn_flag {
    case nw_ip_ecn_flag_ect_0: .ect0
    case nw_ip_ecn_flag_ect_1: .ect1
    case nw_ip_ecn_flag_ce: .ce
    default: .nonECT
    }
}

@discardableResult public func nw_ip_metadata_get_ecn_flag(_ metadata: nw_protocol_metadata_t) -> nw_ip_ecn_flag_t {
    switch ipMetadata(metadata)?.ecn ?? .nonECT {
    case .nonECT: nw_ip_ecn_flag_non_ect
    case .ect0: nw_ip_ecn_flag_ect_0
    case .ect1: nw_ip_ecn_flag_ect_1
    case .ce: nw_ip_ecn_flag_ce
    }
}

public func nw_ip_metadata_set_service_class(_ metadata: nw_protocol_metadata_t, _ service_class: nw_service_class_t) {
    ipMetadata(metadata)?.serviceClass = NWParameters.ServiceClass(nw: service_class)
}

@discardableResult public func nw_ip_metadata_get_service_class(_ metadata: nw_protocol_metadata_t) -> nw_service_class_t {
    (ipMetadata(metadata)?.serviceClass ?? .bestEffort).nwClass
}

@discardableResult public func nw_ip_metadata_get_receive_time(_ metadata: nw_protocol_metadata_t) -> UInt64 { ipMetadata(metadata)?.receiveTime ?? 0 }

// MARK: WebSocket

private func wsOptions(_ object: nw_protocol_options_t, _ function: String = #function) -> NWProtocolWebSocket.Options? {
    nwUnwrap(object, as: NWProtocolOptions.self, function) as? NWProtocolWebSocket.Options
}

private func wsMetadata(_ object: nw_protocol_metadata_t, _ function: String = #function) -> NWProtocolWebSocket.Metadata? {
    nwUnwrap(object, as: NWProtocolMetadata.self, function) as? NWProtocolWebSocket.Metadata
}

@discardableResult public func nw_ws_create_options(_ version: nw_ws_version_t) -> nw_protocol_options_t {
    NWCObject(NWProtocolWebSocket.Options(.version13))
}

public func nw_ws_options_add_additional_header(_ options: nw_protocol_options_t, _ name: UnsafePointer<CChar>, _ value: UnsafePointer<CChar>) {
    wsOptions(options)?.additionalHeaders.append((String(cString: name), String(cString: value)))
}

public func nw_ws_options_add_subprotocol(_ options: nw_protocol_options_t, _ subprotocol: UnsafePointer<CChar>) {
    wsOptions(options)?.subprotocols.append(String(cString: subprotocol))
}

public func nw_ws_options_set_auto_reply_ping(_ options: nw_protocol_options_t, _ auto_reply_ping: Bool) { wsOptions(options)?.autoReplyPing = auto_reply_ping }

public func nw_ws_options_set_maximum_message_size(_ options: nw_protocol_options_t, _ maximum_message_size: Int) {
    wsOptions(options)?.maximumMessageSize = maximum_message_size
}

public func nw_ws_options_set_skip_handshake(_ options: nw_protocol_options_t, _ skip_handshake: Bool) { wsOptions(options)?.skipHandshake = skip_handshake }

/// A client's opening request, for a listener's `nw_ws_options_set_client_request_handler`.
struct NWCWebSocketRequest {
    var subprotocols: [String]
    var headers: [(name: String, value: String)]
}

/// A server's answer to a request.
struct NWCWebSocketResponse {
    var status: NWProtocolWebSocket.Response.Status?
    var subprotocol: String?
    var headers: [(name: String, value: String)] = []
}

public func nw_ws_options_set_client_request_handler(_ options: nw_protocol_options_t, _ client_queue: dispatch_queue_t,
                                                     _ handler: @escaping nw_ws_client_request_handler_t) {
    let block = NWCBlock(handler)
    wsOptions(options)?.setClientRequestHandler(client_queue) { subprotocols, headers in
        let answer: NWCWebSocketResponse = nwUnwrap(block.call(NWCObject(NWCWebSocketRequest(subprotocols: subprotocols, headers: headers))))
        return NWProtocolWebSocket.Response(status: answer.status ?? .reject, subprotocol: answer.subprotocol,
                                            additionalHeaders: answer.headers.isEmpty ? nil : answer.headers)
    }
}

@discardableResult public func nw_ws_request_enumerate_subprotocols(_ request: nw_ws_request_t, _ enumerator: (UnsafePointer<CChar>) -> Bool) -> Bool {
    let subprotocols = nwUnwrap(request, as: NWCWebSocketRequest.self).subprotocols
    for subprotocol in subprotocols {
        if !subprotocol.withCString(enumerator) { break }
    }
    return !subprotocols.isEmpty
}

@discardableResult public func nw_ws_request_enumerate_additional_headers(_ request: nw_ws_request_t,
                                                                          _ enumerator: (UnsafePointer<CChar>, UnsafePointer<CChar>) -> Bool) -> Bool {
    let headers = nwUnwrap(request, as: NWCWebSocketRequest.self).headers
    for header in headers {
        if !header.name.withCString({ name in header.value.withCString { enumerator(name, $0) } }) { break }
    }
    return !headers.isEmpty
}

@discardableResult public func nw_ws_response_create(_ status: nw_ws_response_status_t, _ selected_subprotocol: UnsafePointer<CChar>?) -> nw_ws_response_t {
    let made: NWProtocolWebSocket.Response.Status? = status == nw_ws_response_status_accept ? .accept : status == nw_ws_response_status_reject ? .reject : nil
    return NWCObject(NWCWebSocketResponse(status: made, subprotocol: selected_subprotocol.map { String(cString: $0) }))
}

public func nw_ws_response_add_additional_header(_ response: nw_ws_response_t, _ name: UnsafePointer<CChar>, _ value: UnsafePointer<CChar>) {
    nwBox(response, as: NWCWebSocketResponse.self).mutate(NWCWebSocketResponse.self) { $0.headers.append((String(cString: name), String(cString: value))) }
}

@discardableResult public func nw_ws_response_get_status(_ response: nw_ws_response_t?) -> nw_ws_response_status_t {
    guard let response else { return nw_ws_response_status_invalid }
    switch nwUnwrap(response, as: NWCWebSocketResponse.self).status {
    case .accept: return nw_ws_response_status_accept
    case .reject: return nw_ws_response_status_reject
    case nil: return nw_ws_response_status_invalid
    }
}

@discardableResult public func nw_ws_response_get_selected_subprotocol(_ response: nw_ws_response_t) -> UnsafePointer<CChar>? {
    let box = nwBox(response, as: NWCWebSocketResponse.self)
    return nwUnwrap(response, as: NWCWebSocketResponse.self).subprotocol.map { box.cString("subprotocol", $0) }
}

@discardableResult public func nw_ws_response_enumerate_additional_headers(_ response: nw_ws_response_t,
                                                                           _ enumerator: (UnsafePointer<CChar>, UnsafePointer<CChar>) -> Bool) -> Bool {
    let headers = nwUnwrap(response, as: NWCWebSocketResponse.self).headers
    for header in headers {
        if !header.name.withCString({ name in header.value.withCString { enumerator(name, $0) } }) { break }
    }
    return !headers.isEmpty
}

@discardableResult public func nw_ws_create_metadata(_ opcode: nw_ws_opcode_t) -> nw_protocol_metadata_t {
    let code = NWProtocolWebSocket.Opcode(rawValue: UInt8(clamping: max(opcode.rawValue, 0))) ?? .binary
    return NWCObject(NWProtocolWebSocket.Metadata(opcode: code))
}

@discardableResult public func nw_ws_metadata_get_opcode(_ metadata: nw_protocol_metadata_t) -> nw_ws_opcode_t {
    guard let ws = wsMetadata(metadata) else { return nw_ws_opcode_invalid }
    return nw_ws_opcode_t(Int32(ws.opcode.rawValue))
}

public func nw_ws_metadata_set_close_code(_ metadata: nw_protocol_metadata_t, _ close_code: nw_ws_close_code_t) {
    if let code = try? NWProtocolWebSocket.CloseCode(rawValue: UInt16(clamping: close_code.rawValue)) { wsMetadata(metadata)?.closeCode = code }
}

@discardableResult public func nw_ws_metadata_get_close_code(_ metadata: nw_protocol_metadata_t) -> nw_ws_close_code_t {
    nw_ws_close_code_t(UInt32(wsMetadata(metadata)?.closeCode.rawValue ?? 1000))
}

public func nw_ws_metadata_set_pong_handler(_ metadata: nw_protocol_metadata_t, _ client_queue: dispatch_queue_t, _ pong_handler: @escaping nw_ws_pong_handler_t) {
    let block = NWCBlock(pong_handler)
    wsMetadata(metadata)?.setPongHandler(client_queue) { error in block.call(error?.nwObject) }
}

@discardableResult public func nw_ws_metadata_copy_server_response(_ metadata: nw_protocol_metadata_t) -> nw_ws_response_t {
    let ws = wsMetadata(metadata)
    return NWCObject(NWCWebSocketResponse(status: .accept, subprotocol: ws?.selectedSubprotocol,
                                          headers: (ws?.additionalServerHeaders ?? []).map { (name: $0.0, value: $0.1) }))
}
