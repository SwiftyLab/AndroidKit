#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation

// The C API's framers, over `NWProtocolFramer`: a definition's start handler sets the instance's handlers.

private func framerOf(_ object: nw_framer_t, _ function: String = #function) -> NWProtocolFramer.Instance { nwUnwrap(object, function) }

private func messageOf(_ object: nw_framer_message_t, _ function: String = #function) -> NWProtocolFramer.Message { nwUnwrap(object, function) }

@discardableResult public func nw_framer_create_definition(_ identifier: UnsafePointer<CChar>, _ flags: UInt32,
                                                           _ start_handler: @escaping nw_framer_start_handler_t) -> nw_protocol_definition_t {
    let start = NWCBlock(start_handler)
    let definition = NWProtocolFramer.Definition(label: String(cString: identifier)) { instance in
        start.call(instance.object) == nw_framer_start_result_ready ? .ready : .willMarkReady
    }
    return NWCObject(definition)
}

@discardableResult public func nw_framer_create_options(_ framer_definition: nw_protocol_definition_t) -> nw_protocol_options_t {
    NWCObject(NWProtocolFramer.Options(definition: nwUnwrap(framer_definition)))
}

public func nw_framer_set_input_handler(_ framer: nw_framer_t, _ input_handler: @escaping nw_framer_input_handler_t) {
    let block = NWCBlock(input_handler)
    framerOf(framer).handlers.input = { block.call($0.object) }
}

public func nw_framer_set_output_handler(_ framer: nw_framer_t, _ output_handler: @escaping nw_framer_output_handler_t) {
    let block = NWCBlock(output_handler)
    framerOf(framer).handlers.output = { block.call($0.object, NWCObject($1), $2, $3) }
}

public func nw_framer_set_wakeup_handler(_ framer: nw_framer_t, _ wakeup_handler: @escaping nw_framer_wakeup_handler_t) {
    let block = NWCBlock(wakeup_handler)
    framerOf(framer).handlers.wakeup = { block.call($0.object) }
}

public func nw_framer_set_stop_handler(_ framer: nw_framer_t, _ stop_handler: @escaping nw_framer_stop_handler_t) {
    let block = NWCBlock(stop_handler)
    framerOf(framer).handlers.stop = { block.call($0.object) }
}

public func nw_framer_set_cleanup_handler(_ framer: nw_framer_t, _ cleanup_handler: @escaping nw_framer_cleanup_handler_t) {
    let block = NWCBlock(cleanup_handler)
    framerOf(framer).handlers.cleanup = { block.call($0.object) }
}

public func nw_framer_mark_ready(_ framer: nw_framer_t) { framerOf(framer).markReady() }

/// Fails the connection with the POSIX error `error_code`; 0 closes it without an error of its own.
public func nw_framer_mark_failed_with_error(_ framer: nw_framer_t, _ error_code: Int32) {
    framerOf(framer).markFailed(error: error_code == 0 ? nil : .posix(POSIXErrorCode(rawValue: error_code) ?? .EIO))
}

/// False: AndroidKit runs only the stack the parameters set up.
@discardableResult public func nw_framer_prepend_application_protocol(_ framer: nw_framer_t, _ protocol_options: nw_protocol_options_t) -> Bool { false }

public func nw_framer_pass_through_input(_ framer: nw_framer_t) { framerOf(framer).passThroughInput() }
public func nw_framer_pass_through_output(_ framer: nw_framer_t) { framerOf(framer).passThroughOutput() }

public func nw_framer_schedule_wakeup(_ framer: nw_framer_t, _ milliseconds: UInt64) {
    framerOf(framer).scheduleWakeup(wakeupTime: milliseconds == NW_FRAMER_WAKEUP_TIME_FOREVER ? .forever : .milliseconds(milliseconds))
}

public func nw_framer_async(_ framer: nw_framer_t, _ async_block: @escaping nw_framer_block_t) { framerOf(framer).async(execute: async_block) }

@discardableResult public func nw_framer_copy_remote_endpoint(_ framer: nw_framer_t) -> nw_endpoint_t {
    (framerOf(framer).remote ?? .hostPort(host: .ipv4(.any), port: .any)).nwObject
}

@discardableResult public func nw_framer_copy_local_endpoint(_ framer: nw_framer_t) -> nw_endpoint_t {
    (framerOf(framer).local ?? .hostPort(host: .ipv4(.any), port: .any)).nwObject
}

@discardableResult public func nw_framer_copy_parameters(_ framer: nw_framer_t) -> nw_parameters_t {
    NWCObject(framerOf(framer).parameters ?? NWParameters())
}

@discardableResult public func nw_framer_copy_options(_ framer: nw_framer_t) -> nw_protocol_options_t { NWCObject(framerOf(framer).options) }

/// A Swift parse closure for a C one.
private func rawParse(_ parse: @escaping (UnsafeMutablePointer<UInt8>?, Int, Bool) -> Int) -> (UnsafeMutableRawBufferPointer?, Bool) -> Int {
    { buffer, complete in parse(buffer?.baseAddress?.assumingMemoryBound(to: UInt8.self), buffer?.count ?? 0, complete) }
}

@discardableResult public func nw_framer_parse_input(_ framer: nw_framer_t, _ minimum_incomplete_length: Int, _ maximum_length: Int,
                                                     _ temp_buffer: UnsafeMutablePointer<UInt8>?,
                                                     _ parse: (UnsafeMutablePointer<UInt8>?, Int, Bool) -> Int) -> Bool {
    withoutActuallyEscaping(parse) { parse in
        framerOf(framer).parseInput(minimumIncompleteLength: minimum_incomplete_length, maximumLength: maximum_length, parse: rawParse(parse))
    }
}

@discardableResult public func nw_framer_parse_output(_ framer: nw_framer_t, _ minimum_incomplete_length: Int, _ maximum_length: Int,
                                                      _ temp_buffer: UnsafeMutablePointer<UInt8>?,
                                                      _ parse: (UnsafeMutablePointer<UInt8>?, Int, Bool) -> Int) -> Bool {
    withoutActuallyEscaping(parse) { parse in
        framerOf(framer).parseOutput(minimumIncompleteLength: minimum_incomplete_length, maximumLength: maximum_length, parse: rawParse(parse))
    }
}

public func nw_framer_deliver_input(_ framer: nw_framer_t, _ input_buffer: UnsafePointer<UInt8>, _ input_length: Int,
                                    _ message: nw_framer_message_t, _ is_complete: Bool) {
    framerOf(framer).deliverInput(data: Data(bytes: input_buffer, count: input_length), message: messageOf(message), isComplete: is_complete)
}

@discardableResult public func nw_framer_deliver_input_no_copy(_ framer: nw_framer_t, _ input_length: Int, _ message: nw_framer_message_t,
                                                               _ is_complete: Bool) -> Bool {
    framerOf(framer).deliverInputNoCopy(length: input_length, message: messageOf(message), isComplete: is_complete)
}

public func nw_framer_write_output(_ framer: nw_framer_t, _ output_buffer: UnsafePointer<UInt8>, _ output_length: Int) {
    framerOf(framer).writeOutput(data: Data(bytes: output_buffer, count: output_length))
}

public func nw_framer_write_output_data(_ framer: nw_framer_t, _ output_data: dispatch_data_t) {
    framerOf(framer).writeOutput(data: Data(output_data))
}

@discardableResult public func nw_framer_write_output_no_copy(_ framer: nw_framer_t, _ output_length: Int) -> Bool {
    (try? framerOf(framer).writeOutputNoCopy(length: output_length)) != nil
}

// MARK: Messages and options

@discardableResult public func nw_framer_message_create(_ framer: nw_framer_t) -> nw_framer_message_t {
    NWCObject(NWProtocolFramer.Message(instance: framerOf(framer)))
}

@discardableResult public func nw_framer_protocol_create_message(_ definition: nw_protocol_definition_t) -> nw_framer_message_t {
    NWCObject(NWProtocolFramer.Message(definition: nwUnwrap(definition)))
}

public func nw_framer_message_set_value(_ message: nw_framer_message_t, _ key: UnsafePointer<CChar>, _ value: UnsafeMutableRawPointer?,
                                        _ dispose_value: nw_framer_message_dispose_value_t?) {
    messageOf(message).setRaw(String(cString: key), value, dispose: dispose_value)
}

@discardableResult public func nw_framer_message_access_value(_ message: nw_framer_message_t, _ key: UnsafePointer<CChar>,
                                                              _ access_value: (UnsafeRawPointer?) -> Bool) -> Bool {
    let value = messageOf(message)[String(cString: key)] as? UnsafeMutableRawPointer
    return access_value(value.map { UnsafeRawPointer($0) })
}

public func nw_framer_message_set_object_value(_ message: nw_framer_message_t, _ key: UnsafePointer<CChar>, _ value: Any?) {
    messageOf(message)[String(cString: key)] = value
}

@discardableResult public func nw_framer_message_copy_object_value(_ message: nw_framer_message_t, _ key: UnsafePointer<CChar>) -> Any? {
    messageOf(message)[String(cString: key)]
}

private func framerOptionsOf(_ object: nw_protocol_options_t, _ function: String = #function) -> NWProtocolFramer.Options { nwUnwrap(object, function) }

public func nw_framer_options_set_object_value(_ options: nw_protocol_options_t, _ key: UnsafePointer<CChar>, _ value: Any?) {
    framerOptionsOf(options)[String(cString: key)] = value
}

@discardableResult public func nw_framer_options_copy_object_value(_ options: nw_protocol_options_t, _ key: UnsafePointer<CChar>) -> Any? {
    framerOptionsOf(options)[String(cString: key)]
}
