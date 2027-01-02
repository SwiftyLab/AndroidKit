import Foundation

// The C API's group descriptors and connection groups, over `NWMulticastGroup` and `NWConnectionGroup`.

public typealias nw_connection_group_receive_handler_t = (dispatch_data_t?, nw_content_context_t, Bool) -> Void

/// A C connection group: the group and its queue.
final class NWCGroup: @unchecked Sendable {
    let group: NWConnectionGroup
    var queue: DispatchQueue?

    init(_ group: NWConnectionGroup) { self.group = group }
}

private func groupOf(_ object: nw_connection_group_t, _ function: String = #function) -> NWCGroup { nwUnwrap(object, function) }

private func multicastOf(_ object: nw_group_descriptor_t, _ function: String = #function) -> NWMulticastGroup { nwUnwrap(object, function) }

private func messageOf(_ context: nw_content_context_t) -> NWConnectionGroup.Message? {
    NWCContentContext.unwrap(context).received as? NWConnectionGroup.Message
}

@discardableResult public func nw_group_descriptor_create_multicast(_ multicast_group: nw_endpoint_t) -> nw_group_descriptor_t {
    NWCObject(NWMulticastGroup(group: NWEndpoint(nwObject: multicast_group)) as any NWGroupDescriptor)
}

/// Adds a multicast group; false for an endpoint that isn't one.
@discardableResult public func nw_group_descriptor_add_endpoint(_ descriptor: nw_group_descriptor_t, _ endpoint: nw_endpoint_t) -> Bool {
    (nwUnwrap(descriptor, as: (any NWGroupDescriptor).self) as? NWMulticastGroup)?.add(NWEndpoint(nwObject: endpoint)) ?? false
}

public func nw_group_descriptor_enumerate_endpoints(_ descriptor: nw_group_descriptor_t, _ enumerate_block: (nw_endpoint_t) -> Bool) {
    for member in nwUnwrap(descriptor, as: (any NWGroupDescriptor).self).members where !enumerate_block(member.nwObject) { break }
}

public func nw_multicast_group_descriptor_set_specific_source(_ multicast_descriptor: nw_group_descriptor_t, _ source: nw_endpoint_t) {
    multicastOf(multicast_descriptor).sourceFilter = NWEndpoint(nwObject: source)
}

public func nw_multicast_group_descriptor_set_disable_unicast_traffic(_ multicast_descriptor: nw_group_descriptor_t, _ disable_unicast_traffic: Bool) {
    multicastOf(multicast_descriptor).isUnicastDisabled = disable_unicast_traffic
}

@discardableResult public func nw_multicast_group_descriptor_get_disable_unicast_traffic(_ multicast_descriptor: nw_group_descriptor_t) -> Bool {
    multicastOf(multicast_descriptor).isUnicastDisabled
}

@discardableResult public func nw_connection_group_create(_ group_descriptor: nw_group_descriptor_t, _ parameters: nw_parameters_t) -> nw_connection_group_t {
    NWCObject(NWCGroup(NWConnectionGroup(with: nwUnwrap(group_descriptor, as: (any NWGroupDescriptor).self), using: nwUnwrap(parameters))))
}

@discardableResult public func nw_connection_group_copy_descriptor(_ group: nw_connection_group_t) -> nw_group_descriptor_t {
    NWCObject(groupOf(group).group.descriptor)
}

@discardableResult public func nw_connection_group_copy_parameters(_ group: nw_connection_group_t) -> nw_parameters_t {
    NWCObject(groupOf(group).group.parameters)
}

public func nw_connection_group_set_queue(_ group: nw_connection_group_t, _ queue: dispatch_queue_t) { groupOf(group).queue = queue }

public func nw_connection_group_start(_ group: nw_connection_group_t) {
    let box = groupOf(group)
    guard let queue = box.queue else { fatalError("nw_connection_group_start: call nw_connection_group_set_queue first") }
    box.group.start(queue: queue)
}

public func nw_connection_group_cancel(_ group: nw_connection_group_t) { groupOf(group).group.cancel() }

public func nw_connection_group_set_state_changed_handler(_ group: nw_connection_group_t, _ state_changed_handler: nw_connection_group_state_changed_handler_t?) {
    guard let state_changed_handler else {
        groupOf(group).group.stateUpdateHandler = nil
        return
    }
    let block = NWCBlock(state_changed_handler)
    groupOf(group).group.stateUpdateHandler = { state in
        switch state {
        case .setup: block.call(nw_connection_group_state_invalid, nil)
        case .waiting(let error): block.call(nw_connection_group_state_waiting, error.nwObject)
        case .ready: block.call(nw_connection_group_state_ready, nil)
        case .failed(let error): block.call(nw_connection_group_state_failed, error.nwObject)
        case .cancelled: block.call(nw_connection_group_state_cancelled, nil)
        }
    }
}

public func nw_connection_group_set_new_connection_handler(_ group: nw_connection_group_t, _ new_connection_handler: nw_connection_group_new_connection_handler_t?) {
    guard let new_connection_handler else {
        groupOf(group).group.newConnectionHandler = nil
        return
    }
    let block = NWCBlock(new_connection_handler)
    groupOf(group).group.newConnectionHandler = { block.call(NWCConnection.object($0)) }
}

public func nw_connection_group_set_receive_handler(_ group: nw_connection_group_t, _ maximum_message_size: UInt32, _ reject_oversized_messages: Bool,
                                                    _ receive_handler: nw_connection_group_receive_handler_t?) {
    let maximum = Int(maximum_message_size)
    guard let receive_handler else {
        groupOf(group).group.setReceiveHandler(maximumMessageSize: maximum, rejectOversizedMessages: reject_oversized_messages, handler: nil)
        return
    }
    let block = NWCBlock(receive_handler)
    groupOf(group).group.setReceiveHandler(maximumMessageSize: maximum, rejectOversizedMessages: reject_oversized_messages) { message, content, isComplete in
        block.call(content.map(NWCData.dispatchData), NWCContentContext.object(message), isComplete)
    }
}

public func nw_connection_group_send_message(_ group: nw_connection_group_t, _ content: dispatch_data_t?, _ endpoint: nw_endpoint_t?,
                                             _ context: nw_content_context_t, _ completion: @escaping nw_connection_group_send_completion_t) {
    let block = NWCBlock(completion)
    groupOf(group).group.send(content: content.map { Data($0) }, to: endpoint.map(NWEndpoint.init(nwObject:)),
                              message: NWConnectionGroup.Message(nw: context)) { error in block.call(error?.nwObject) }
}

public func nw_connection_group_reply(_ group: nw_connection_group_t, _ inbound_message: nw_content_context_t, _ outbound_message: nw_content_context_t,
                                      _ content: dispatch_data_t?) {
    guard let sender = messageOf(inbound_message)?.remoteEndpoint else { return }
    groupOf(group).group.send(content: content.map { Data($0) }, to: sender, message: NWConnectionGroup.Message(nw: outbound_message)) { _ in }
}

@discardableResult public func nw_connection_group_copy_remote_endpoint_for_message(_ group: nw_connection_group_t, _ context: nw_content_context_t) -> nw_endpoint_t? {
    messageOf(context)?.remoteEndpoint?.nwObject
}

@discardableResult public func nw_connection_group_copy_local_endpoint_for_message(_ group: nw_connection_group_t, _ context: nw_content_context_t) -> nw_endpoint_t? {
    messageOf(context)?.localEndpoint?.nwObject
}

@discardableResult public func nw_connection_group_copy_path_for_message(_ group: nw_connection_group_t, _ context: nw_content_context_t) -> nw_path_t? {
    (messageOf(context)?.path ?? groupOf(group).group.currentPath).map { NWCObject($0) }
}

@discardableResult public func nw_connection_group_copy_protocol_metadata(_ group: nw_connection_group_t, _ definition: nw_protocol_definition_t) -> nw_protocol_metadata_t? {
    groupOf(group).group.metadata(definition: nwUnwrap(definition)).map { NWCObject($0) }
}

@discardableResult public func nw_connection_group_copy_protocol_metadata_for_message(_ group: nw_connection_group_t, _ context: nw_content_context_t,
                                                                                      _ definition: nw_protocol_definition_t) -> nw_protocol_metadata_t? {
    let wanted: NWProtocolDefinition = nwUnwrap(definition)
    let found = messageOf(context)?.metadata(definition: wanted) ?? groupOf(group).group.metadata(definition: wanted)
    return found.map { NWCObject($0) }
}

@discardableResult public func nw_connection_group_extract_connection(_ group: nw_connection_group_t, _ endpoint: nw_endpoint_t?,
                                                                      _ protocol_options: nw_protocol_options_t?) -> nw_connection_t? {
    let box = groupOf(group)
    let made = box.group.extract(connectionTo: endpoint.map(NWEndpoint.init(nwObject:)), using: protocol_options.map { nwUnwrap($0) })
    return made.map { connection in
        let object = NWCConnection(connection)
        object.queue = box.queue
        return NWCObject(object)
    }
}

@discardableResult public func nw_connection_group_extract_connection_for_message(_ group: nw_connection_group_t, _ context: nw_content_context_t) -> nw_connection_t? {
    guard let sender = messageOf(context)?.remoteEndpoint else { return nil }
    return nw_connection_group_extract_connection(group, sender.nwObject, nil)
}

@discardableResult public func nw_connection_group_reinsert_extracted_connection(_ group: nw_connection_group_t, _ connection: nw_connection_t) -> Bool {
    groupOf(group).group.reinsert(connection: NWCConnection.unwrap(connection).connection)
}
