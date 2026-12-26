#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation

// The C API's connections, listeners, content contexts, errors and reports, over `NWConnection` and `NWListener`.

/// Dispatch data, as the C API passes content. Swift on Linux and Android has no `dispatch_data_t` of its own.
public typealias dispatch_data_t = DispatchData

public typealias nw_connection_receive_completion_t = (dispatch_data_t?, nw_content_context_t?, Bool, nw_error_t?) -> Void

/// A C connection: the connection and the queue `nw_connection_set_queue` gave it.
final class NWCConnection: @unchecked Sendable {
    let connection: NWConnection
    var queue: DispatchQueue?

    init(_ connection: NWConnection) { self.connection = connection }

    static func unwrap(_ object: nw_connection_t, _ function: String = #function) -> NWCConnection { nwUnwrap(object, function) }

    static func object(_ connection: NWConnection) -> nw_connection_t { NWCObject(NWCConnection(connection)) }
}

extension NWConnection.State {
    var nwState: (nw_connection_state_t, nw_error_t?) {
        switch self {
        case .setup: (nw_connection_state_invalid, nil)
        case .waiting(let error): (nw_connection_state_waiting, error.nwObject)
        case .preparing: (nw_connection_state_preparing, nil)
        case .ready: (nw_connection_state_ready, nil)
        case .failed(let error): (nw_connection_state_failed, error.nwObject)
        case .cancelled: (nw_connection_state_cancelled, nil)
        }
    }
}

@discardableResult public func nw_connection_create(_ endpoint: nw_endpoint_t, _ parameters: nw_parameters_t) -> nw_connection_t {
    NWCConnection.object(NWConnection(to: NWEndpoint(nwObject: endpoint), using: nwUnwrap(parameters)))
}

public func nw_connection_set_queue(_ connection: nw_connection_t, _ queue: dispatch_queue_t) {
    NWCConnection.unwrap(connection).queue = queue
}

public func nw_connection_start(_ connection: nw_connection_t) {
    let box = NWCConnection.unwrap(connection)
    guard let queue = box.queue else { fatalError("nw_connection_start: call nw_connection_set_queue first") }
    box.connection.start(queue: queue)
}

public func nw_connection_restart(_ connection: nw_connection_t) { NWCConnection.unwrap(connection).connection.restart() }
public func nw_connection_cancel(_ connection: nw_connection_t) { NWCConnection.unwrap(connection).connection.cancel() }
public func nw_connection_force_cancel(_ connection: nw_connection_t) { NWCConnection.unwrap(connection).connection.forceCancel() }

public func nw_connection_cancel_current_endpoint(_ connection: nw_connection_t) {
    NWCConnection.unwrap(connection).connection.cancelCurrentEndpoint()
}

public func nw_connection_batch(_ connection: nw_connection_t, _ batch_block: () -> Void) {
    NWCConnection.unwrap(connection).connection.batch(batch_block)
}

public func nw_connection_set_state_changed_handler(_ connection: nw_connection_t, _ handler: nw_connection_state_changed_handler_t?) {
    guard let handler else {
        NWCConnection.unwrap(connection).connection.stateUpdateHandler = nil
        return
    }
    let block = NWCBlock(handler)
    NWCConnection.unwrap(connection).connection.stateUpdateHandler = { state in
        let (value, error) = state.nwState
        block.call(value, error)
    }
}

public func nw_connection_set_viability_changed_handler(_ connection: nw_connection_t, _ handler: nw_connection_boolean_event_handler_t?) {
    guard let handler else {
        NWCConnection.unwrap(connection).connection.viabilityUpdateHandler = nil
        return
    }
    let block = NWCBlock(handler)
    NWCConnection.unwrap(connection).connection.viabilityUpdateHandler = { block.call($0) }
}

public func nw_connection_set_better_path_available_handler(_ connection: nw_connection_t, _ handler: nw_connection_boolean_event_handler_t?) {
    guard let handler else {
        NWCConnection.unwrap(connection).connection.betterPathUpdateHandler = nil
        return
    }
    let block = NWCBlock(handler)
    NWCConnection.unwrap(connection).connection.betterPathUpdateHandler = { block.call($0) }
}

public func nw_connection_set_path_changed_handler(_ connection: nw_connection_t, _ handler: nw_connection_path_event_handler_t?) {
    guard let handler else {
        NWCConnection.unwrap(connection).connection.pathUpdateHandler = nil
        return
    }
    let block = NWCBlock(handler)
    NWCConnection.unwrap(connection).connection.pathUpdateHandler = { block.call(NWCObject($0)) }
}

@discardableResult public func nw_connection_copy_endpoint(_ connection: nw_connection_t) -> nw_endpoint_t {
    NWCConnection.unwrap(connection).connection.endpoint.nwObject
}

@discardableResult public func nw_connection_copy_parameters(_ connection: nw_connection_t) -> nw_parameters_t {
    NWCObject(NWCConnection.unwrap(connection).connection.parameters)
}

@discardableResult public func nw_connection_copy_current_path(_ connection: nw_connection_t) -> nw_path_t? {
    NWCConnection.unwrap(connection).connection.currentPath.map { NWCObject($0) }
}

@discardableResult public func nw_connection_copy_description(_ connection: nw_connection_t) -> UnsafeMutablePointer<CChar> {
    strdup(NWCConnection.unwrap(connection).connection.debugDescription)!
}

@discardableResult public func nw_connection_copy_protocol_metadata(_ connection: nw_connection_t, _ definition: nw_protocol_definition_t) -> nw_protocol_metadata_t? {
    NWCConnection.unwrap(connection).connection.metadata(definition: nwUnwrap(definition)).map { NWCObject($0) }
}

@discardableResult public func nw_connection_get_maximum_datagram_size(_ connection: nw_connection_t) -> UInt32 {
    UInt32(clamping: NWCConnection.unwrap(connection).connection.maximumDatagramSize)
}

public func nw_connection_send(_ connection: nw_connection_t, _ content: dispatch_data_t?, _ context: nw_content_context_t, _ is_complete: Bool,
                               _ completion: @escaping nw_connection_send_completion_t) {
    let block = NWCBlock(completion)
    NWCConnection.unwrap(connection).connection.send(content: content.map { Data($0) }, contentContext: NWCContentContext.unwrap(context).context,
                                                     isComplete: is_complete, completion: .contentProcessed { error in block.call(error?.nwObject) })
}

// What the C headers' NW_CONNECTION_DEFAULT_MESSAGE_CONTEXT, NW_CONNECTION_FINAL_MESSAGE_CONTEXT,
// NW_CONNECTION_DEFAULT_STREAM_CONTEXT, NW_CONNECTION_SEND_IDEMPOTENT_CONTENT and NW_ALL_PATHS name.
nonisolated(unsafe) public let _nw_content_context_default_message: nw_content_context_t = NWCContentContext.object(.defaultMessage)
nonisolated(unsafe) public let _nw_content_context_final_send: nw_content_context_t = NWCContentContext.object(.finalMessage)
nonisolated(unsafe) public let _nw_content_context_default_stream: nw_content_context_t = NWCContentContext.object(.defaultStream)
nonisolated(unsafe) public let _nw_connection_send_idempotent_content: nw_connection_send_completion_t = { _ in }
public let _nw_data_transfer_report_all_paths: UInt32 = UInt32.max

public func nw_connection_receive(_ connection: nw_connection_t, _ minimum_incomplete_length: UInt32, _ maximum_length: UInt32,
                                  _ completion: @escaping nw_connection_receive_completion_t) {
    let block = NWCBlock(completion)
    NWCConnection.unwrap(connection).connection.receive(minimumIncompleteLength: Int(minimum_incomplete_length), maximumLength: Int(maximum_length)) {
        data, context, isComplete, error in
        block.call(data.map(NWCData.dispatchData), context.map(NWCContentContext.object), isComplete, error?.nwObject)
    }
}

public func nw_connection_receive_message(_ connection: nw_connection_t, _ completion: @escaping nw_connection_receive_completion_t) {
    let block = NWCBlock(completion)
    NWCConnection.unwrap(connection).connection.receiveMessage { data, context, isComplete, error in
        block.call(data.map(NWCData.dispatchData), context.map(NWCContentContext.object), isComplete, error?.nwObject)
    }
}

enum NWCData {
    static func dispatchData(_ data: Data) -> DispatchData { data.withUnsafeBytes { DispatchData(bytes: $0) } }
}

public func nw_connection_access_establishment_report(_ connection: nw_connection_t, _ queue: dispatch_queue_t,
                                                      _ access_block: @escaping nw_establishment_report_access_block_t) {
    let block = NWCBlock(access_block)
    NWCConnection.unwrap(connection).connection.requestEstablishmentReport(queue: queue) { report in block.call(report.map { NWCObject($0) }) }
}

/// A C data transfer report: collecting until `nw_data_transfer_report_collect`, then the report.
final class NWCDataTransferReport: @unchecked Sendable {
    let pending: NWConnection.PendingDataTransferReport
    var collected: NWConnection.DataTransferReport?

    init(_ pending: NWConnection.PendingDataTransferReport) { self.pending = pending }

    func path(_ index: UInt32) -> NWConnection.DataTransferReport.PathReport? {
        guard let collected else { return nil }
        if index == UInt32.max { return collected.aggregatePathReport }
        return Int(index) < collected.pathReports.count ? collected.pathReports[Int(index)] : nil
    }
}

@discardableResult public func nw_connection_create_new_data_transfer_report(_ connection: nw_connection_t) -> nw_data_transfer_report_t {
    NWCObject(NWCDataTransferReport(NWCConnection.unwrap(connection).connection.startDataTransferReport()))
}

public func nw_data_transfer_report_collect(_ report: nw_data_transfer_report_t, _ queue: dispatch_queue_t,
                                            _ collect_block: @escaping nw_data_transfer_report_collect_block_t) {
    let box = nwBox(report, as: NWCDataTransferReport.self)
    let state: NWCDataTransferReport = nwUnwrap(report)
    let block = NWCBlock(collect_block)
    state.pending.collect(queue: queue) { collected in
        state.collected = collected
        block.call(box)
    }
}

@discardableResult public func nw_data_transfer_report_get_state(_ report: nw_data_transfer_report_t) -> nw_data_transfer_report_state_t {
    nwUnwrap(report, as: NWCDataTransferReport.self).collected == nil ? nw_data_transfer_report_state_collecting : nw_data_transfer_report_state_collected
}

private func reportPath(_ report: nw_data_transfer_report_t, _ index: UInt32) -> NWConnection.DataTransferReport.PathReport? {
    nwUnwrap(report, as: NWCDataTransferReport.self).path(index)
}

@discardableResult public func nw_data_transfer_report_get_duration_milliseconds(_ report: nw_data_transfer_report_t) -> UInt64 {
    UInt64(max(0, (nwUnwrap(report, as: NWCDataTransferReport.self).collected?.duration ?? 0) * 1000))
}

@discardableResult public func nw_data_transfer_report_get_path_count(_ report: nw_data_transfer_report_t) -> UInt32 {
    UInt32(nwUnwrap(report, as: NWCDataTransferReport.self).collected?.pathReports.count ?? 0)
}

@discardableResult public func nw_data_transfer_report_copy_path_interface(_ report: nw_data_transfer_report_t, _ path_index: UInt32) -> nw_interface_t {
    NWCObject(reportPath(report, path_index)?.interface ?? NWInterface(type: .other, name: ""))
}

@discardableResult public func nw_data_transfer_report_get_path_radio_type(_ report: nw_data_transfer_report_t, _ path_index: UInt32) -> nw_interface_radio_type_t {
    nw_interface_radio_type_unknown
}

@discardableResult public func nw_data_transfer_report_get_received_application_byte_count(_ report: nw_data_transfer_report_t, _ path_index: UInt32) -> UInt64 {
    reportPath(report, path_index)?.receivedApplicationByteCount ?? 0
}

@discardableResult public func nw_data_transfer_report_get_received_ip_packet_count(_ report: nw_data_transfer_report_t, _ path_index: UInt32) -> UInt64 {
    reportPath(report, path_index)?.receivedIPPacketCount ?? 0
}

@discardableResult public func nw_data_transfer_report_get_received_transport_byte_count(_ report: nw_data_transfer_report_t, _ path_index: UInt32) -> UInt64 {
    reportPath(report, path_index)?.receivedTransportByteCount ?? 0
}

@discardableResult public func nw_data_transfer_report_get_received_transport_duplicate_byte_count(_ report: nw_data_transfer_report_t, _ path_index: UInt32) -> UInt64 {
    reportPath(report, path_index)?.receivedTransportDuplicateByteCount ?? 0
}

@discardableResult public func nw_data_transfer_report_get_received_transport_out_of_order_byte_count(_ report: nw_data_transfer_report_t, _ path_index: UInt32) -> UInt64 {
    reportPath(report, path_index)?.receivedTransportOutOfOrderByteCount ?? 0
}

@discardableResult public func nw_data_transfer_report_get_sent_application_byte_count(_ report: nw_data_transfer_report_t, _ path_index: UInt32) -> UInt64 {
    reportPath(report, path_index)?.sentApplicationByteCount ?? 0
}

@discardableResult public func nw_data_transfer_report_get_sent_ip_packet_count(_ report: nw_data_transfer_report_t, _ path_index: UInt32) -> UInt64 {
    reportPath(report, path_index)?.sentIPPacketCount ?? 0
}

@discardableResult public func nw_data_transfer_report_get_sent_transport_byte_count(_ report: nw_data_transfer_report_t, _ path_index: UInt32) -> UInt64 {
    reportPath(report, path_index)?.sentTransportByteCount ?? 0
}

@discardableResult public func nw_data_transfer_report_get_sent_transport_retransmitted_byte_count(_ report: nw_data_transfer_report_t, _ path_index: UInt32) -> UInt64 {
    reportPath(report, path_index)?.retransmittedTransportByteCount ?? 0
}

@discardableResult public func nw_data_transfer_report_get_transport_minimum_rtt_milliseconds(_ report: nw_data_transfer_report_t, _ path_index: UInt32) -> UInt64 {
    UInt64(max(0, (reportPath(report, path_index)?.transportMinimumRTT ?? 0) * 1000))
}

@discardableResult public func nw_data_transfer_report_get_transport_rtt_variance(_ report: nw_data_transfer_report_t, _ path_index: UInt32) -> UInt64 {
    UInt64(max(0, (reportPath(report, path_index)?.transportRTTVariance ?? 0) * 1000))
}

@discardableResult public func nw_data_transfer_report_get_transport_smoothed_rtt_milliseconds(_ report: nw_data_transfer_report_t, _ path_index: UInt32) -> UInt64 {
    UInt64(max(0, (reportPath(report, path_index)?.transportSmoothedRTT ?? 0) * 1000))
}

// MARK: Establishment reports

private func establishment(_ report: nw_establishment_report_t) -> NWConnection.EstablishmentReport { nwUnwrap(report) }

@discardableResult public func nw_establishment_report_get_duration_milliseconds(_ report: nw_establishment_report_t) -> UInt64 {
    UInt64(max(0, establishment(report).duration * 1000))
}

@discardableResult public func nw_establishment_report_get_attempt_started_after_milliseconds(_ report: nw_establishment_report_t) -> UInt64 {
    UInt64(max(0, establishment(report).attemptStartedAfterInterval * 1000))
}

@discardableResult public func nw_establishment_report_get_previous_attempt_count(_ report: nw_establishment_report_t) -> UInt32 {
    UInt32(clamping: establishment(report).previousAttemptCount)
}

@discardableResult public func nw_establishment_report_get_proxy_configured(_ report: nw_establishment_report_t) -> Bool { establishment(report).proxyConfigured }
@discardableResult public func nw_establishment_report_get_used_proxy(_ report: nw_establishment_report_t) -> Bool { establishment(report).usedProxy }

@discardableResult public func nw_establishment_report_copy_proxy_endpoint(_ report: nw_establishment_report_t) -> nw_endpoint_t? {
    establishment(report).proxyEndpoint?.nwObject
}

public func nw_establishment_report_enumerate_protocols(_ report: nw_establishment_report_t, _ enumerate_block: (nw_protocol_definition_t, UInt64, UInt64) -> Bool) {
    for handshake in establishment(report).handshakes {
        let keepGoing = enumerate_block(NWCObject(handshake.definition), UInt64(max(0, handshake.handshakeDuration * 1000)),
                                        UInt64(max(0, handshake.handshakeRTT * 1000)))
        if !keepGoing { break }
    }
}

extension NWConnection.EstablishmentReport.Resolution.Source {
    var nwSource: nw_report_resolution_source_t {
        switch self {
        case .query: nw_report_resolution_source_query
        case .cache: nw_report_resolution_source_cache
        case .expiredCache: nw_report_resolution_source_expired_cache
        }
    }
}

public func nw_establishment_report_enumerate_resolutions(_ report: nw_establishment_report_t,
                                                          _ enumerate_block: (nw_report_resolution_source_t, UInt64, UInt32, nw_endpoint_t, nw_endpoint_t) -> Bool) {
    for resolution in establishment(report).resolutions {
        let keepGoing = enumerate_block(resolution.source.nwSource, UInt64(max(0, resolution.duration * 1000)), UInt32(clamping: resolution.endpointCount),
                                        resolution.successfulEndpoint.nwObject, resolution.preferredEndpoint.nwObject)
        if !keepGoing { break }
    }
}

public func nw_establishment_report_enumerate_resolution_reports(_ report: nw_establishment_report_t, _ enumerate_block: (nw_resolution_report_t) -> Bool) {
    for resolution in establishment(report).resolutions {
        if !enumerate_block(NWCObject(resolution)) { break }
    }
}

private func resolution(_ report: nw_resolution_report_t) -> NWConnection.EstablishmentReport.Resolution { nwUnwrap(report) }

@discardableResult public func nw_resolution_report_get_source(_ resolution_report: nw_resolution_report_t) -> nw_report_resolution_source_t {
    resolution(resolution_report).source.nwSource
}

@discardableResult public func nw_resolution_report_get_milliseconds(_ resolution_report: nw_resolution_report_t) -> UInt64 {
    UInt64(max(0, resolution(resolution_report).duration * 1000))
}

@discardableResult public func nw_resolution_report_get_endpoint_count(_ resolution_report: nw_resolution_report_t) -> UInt32 {
    UInt32(clamping: resolution(resolution_report).endpointCount)
}

@discardableResult public func nw_resolution_report_copy_successful_endpoint(_ resolution_report: nw_resolution_report_t) -> nw_endpoint_t {
    resolution(resolution_report).successfulEndpoint.nwObject
}

@discardableResult public func nw_resolution_report_copy_preferred_endpoint(_ resolution_report: nw_resolution_report_t) -> nw_endpoint_t {
    resolution(resolution_report).preferredEndpoint.nwObject
}

@discardableResult public func nw_resolution_report_get_protocol(_ resolution_report: nw_resolution_report_t) -> nw_report_resolution_protocol_t {
    switch resolution(resolution_report).dnsProtocol {
    case .unknown: nw_report_resolution_protocol_unknown
    case .udp: nw_report_resolution_protocol_udp
    case .tcp: nw_report_resolution_protocol_tcp
    case .tls: nw_report_resolution_protocol_tls
    case .https: nw_report_resolution_protocol_https
    }
}

// MARK: Content contexts

@discardableResult public func nw_content_context_create(_ context_identifier: UnsafePointer<CChar>) -> nw_content_context_t {
    NWCObject(NWCContentContext(identifier: String(cString: context_identifier)))
}

@discardableResult public func nw_content_context_get_identifier(_ context: nw_content_context_t) -> UnsafePointer<CChar> {
    let box = nwBox(context, as: NWCContentContext.self)
    return box.cString("identifier", NWCContentContext.unwrap(context).identifier)
}

@discardableResult public func nw_content_context_get_is_final(_ context: nw_content_context_t) -> Bool { NWCContentContext.unwrap(context).isFinal }
public func nw_content_context_set_is_final(_ context: nw_content_context_t, _ is_final: Bool) { NWCContentContext.unwrap(context).isFinal = is_final }

@discardableResult public func nw_content_context_get_expiration_milliseconds(_ context: nw_content_context_t) -> UInt64 {
    NWCContentContext.unwrap(context).expiration
}

public func nw_content_context_set_expiration_milliseconds(_ context: nw_content_context_t, _ expiration_milliseconds: UInt64) {
    NWCContentContext.unwrap(context).expiration = expiration_milliseconds
}

@discardableResult public func nw_content_context_get_relative_priority(_ context: nw_content_context_t) -> Double { NWCContentContext.unwrap(context).priority }

public func nw_content_context_set_relative_priority(_ context: nw_content_context_t, _ relative_priority: Double) {
    NWCContentContext.unwrap(context).priority = relative_priority
}

public func nw_content_context_set_antecedent(_ context: nw_content_context_t, _ antecedent_context: nw_content_context_t?) {
    NWCContentContext.unwrap(context).antecedent = antecedent_context.map(NWCContentContext.unwrap)
}

@discardableResult public func nw_content_context_copy_antecedent(_ context: nw_content_context_t) -> nw_content_context_t? {
    NWCContentContext.unwrap(context).antecedent.map { NWCObject($0) }
}

public func nw_content_context_set_metadata_for_protocol(_ context: nw_content_context_t, _ protocol_metadata: nw_protocol_metadata_t) {
    let box = NWCContentContext.unwrap(context)
    let metadata: NWProtocolMetadata = nwUnwrap(protocol_metadata)
    box.metadata.removeAll { $0.definition == metadata.definition }
    box.metadata.append(metadata)
}

@discardableResult public func nw_content_context_copy_protocol_metadata(_ context: nw_content_context_t, _ protocol: nw_protocol_definition_t) -> nw_protocol_metadata_t? {
    let definition: NWProtocolDefinition = nwUnwrap(`protocol`)
    return NWCContentContext.unwrap(context).metadata.first { $0.definition == definition }.map { NWCObject($0) }
}

public func nw_content_context_foreach_protocol_metadata(_ context: nw_content_context_t,
                                                         _ foreach_block: @escaping (nw_protocol_definition_t, nw_protocol_metadata_t) -> Void) {
    for metadata in NWCContentContext.unwrap(context).metadata { foreach_block(NWCObject(metadata.definition), NWCObject(metadata)) }
}

// MARK: Errors

@discardableResult public func nw_error_get_error_domain(_ error: nw_error_t) -> nw_error_domain_t {
    switch nwUnwrap(error, as: NWError.self) {
    case .posix: nw_error_domain_posix
    case .dns: nw_error_domain_dns
    case .tls: nw_error_domain_tls
    case .wifiAware: nw_error_domain_wifi_aware
    }
}

@discardableResult public func nw_error_get_error_code(_ error: nw_error_t) -> Int32 {
    switch nwUnwrap(error, as: NWError.self) {
    case .posix(let code): code.rawValue
    case .dns(let code): code
    case .tls(let status): status
    case .wifiAware(let code): code
    }
}

// MARK: Listeners

/// A C listener: the listener and its queue.
final class NWCListener: @unchecked Sendable {
    let listener: NWListener
    var queue: DispatchQueue?

    init(_ listener: NWListener) { self.listener = listener }
}

private func listenerBox(_ object: nw_listener_t, _ function: String = #function) -> NWCListener { nwUnwrap(object, function) }

@discardableResult public func nw_listener_create(_ parameters: nw_parameters_t) -> nw_listener_t? {
    (try? NWListener(using: nwUnwrap(parameters))).map { NWCObject(NWCListener($0)) }
}

@discardableResult public func nw_listener_create_with_port(_ port: UnsafePointer<CChar>, _ parameters: nw_parameters_t) -> nw_listener_t? {
    guard let number = NWEndpoint.Port(String(cString: port)) else { return nil }
    return (try? NWListener(using: nwUnwrap(parameters), on: number)).map { NWCObject(NWCListener($0)) }
}

/// A listener for the connections multiplexed on `connection`, which only QUIC has: nil.
@discardableResult public func nw_listener_create_with_connection(_ connection: nw_connection_t, _ parameters: nw_parameters_t) -> nw_listener_t? { nil }

public func nw_listener_set_queue(_ listener: nw_listener_t, _ queue: dispatch_queue_t) { listenerBox(listener).queue = queue }

public func nw_listener_start(_ listener: nw_listener_t) {
    let box = listenerBox(listener)
    guard let queue = box.queue else { fatalError("nw_listener_start: call nw_listener_set_queue first") }
    box.listener.start(queue: queue)
}

public func nw_listener_cancel(_ listener: nw_listener_t) { listenerBox(listener).listener.cancel() }

@discardableResult public func nw_listener_get_port(_ listener: nw_listener_t) -> UInt16 { listenerBox(listener).listener.port?.rawValue ?? 0 }

@discardableResult public func nw_listener_get_new_connection_limit(_ listener: nw_listener_t) -> UInt32 {
    UInt32(clamping: listenerBox(listener).listener.newConnectionLimit)
}

public func nw_listener_set_new_connection_limit(_ listener: nw_listener_t, _ new_connection_limit: UInt32) {
    listenerBox(listener).listener.newConnectionLimit = Int(new_connection_limit)
}

public func nw_listener_set_state_changed_handler(_ listener: nw_listener_t, _ handler: nw_listener_state_changed_handler_t?) {
    guard let handler else {
        listenerBox(listener).listener.stateUpdateHandler = nil
        return
    }
    let block = NWCBlock(handler)
    listenerBox(listener).listener.stateUpdateHandler = { state in
        switch state {
        case .setup: block.call(nw_listener_state_invalid, nil)
        case .waiting(let error): block.call(nw_listener_state_waiting, error.nwObject)
        case .ready: block.call(nw_listener_state_ready, nil)
        case .failed(let error): block.call(nw_listener_state_failed, error.nwObject)
        case .cancelled: block.call(nw_listener_state_cancelled, nil)
        }
    }
}

public func nw_listener_set_new_connection_handler(_ listener: nw_listener_t, _ handler: nw_listener_new_connection_handler_t?) {
    guard let handler else {
        listenerBox(listener).listener.newConnectionHandler = nil
        return
    }
    let block = NWCBlock(handler)
    let box = listenerBox(listener)
    box.listener.newConnectionHandler = { [weak box] connection in
        let made = NWCConnection(connection)
        // The C API sets the queue itself before starting; the listener's is the natural default.
        made.queue = box?.queue
        block.call(NWCObject(made))
    }
}

/// Kept, like `NWListener.newConnectionGroupHandler`: only QUIC listeners make groups.
public func nw_listener_set_new_connection_group_handler(_ listener: nw_listener_t, _ handler: nw_listener_new_connection_group_handler_t?) {
    guard let handler else {
        listenerBox(listener).listener.newConnectionGroupHandler = nil
        return
    }
    let block = NWCBlock(handler)
    listenerBox(listener).listener.newConnectionGroupHandler = { block.call(NWCObject(NWCGroup($0))) }
}
