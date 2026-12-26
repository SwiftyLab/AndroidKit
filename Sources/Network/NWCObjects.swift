#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation

// The objects of the nw_* C API: each wraps the Swift value or object it stands for (an `NWEndpoint`, an
// `NWConnection`, …), and the C functions work on that.

/// A C API object around a Swift value or object.
final class NWCObject: NSObject, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Any
    private var strings: [UnsafeMutablePointer<CChar>] = []
    private var named: [String: UnsafePointer<CChar>] = [:]
    private var isDisabled = false

    init(_ value: Any) { stored = value }

    deinit { for pointer in strings { free(pointer) } }

    var value: Any {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }

    /// Changes a value-typed payload in place.
    func mutate<T>(_ type: T.Type, _ body: (inout T) -> Void) {
        lock.withLock {
            guard var current = stored as? T else { return }
            body(&current)
            stored = current
        }
    }

    /// Set by `_nw_parameters_configure_protocol_disable`: the protocol is left out of the parameters.
    var disabled: Bool {
        get { lock.withLock { isDisabled } }
        set { lock.withLock { isDisabled = newValue } }
    }

    /// A C string that lives as long as the object, for the `get` functions that return one.
    func cString(_ key: String, _ text: String) -> UnsafePointer<CChar> {
        lock.withLock {
            if let old = named[key], String(cString: old) == text { return old }
            let made = strdup(text)!
            strings.append(made)
            named[key] = UnsafePointer(made)
            return UnsafePointer(made)
        }
    }

    override var description: String {
        let current = value
        if let described = current as? CustomDebugStringConvertible { return described.debugDescription }
        return String(describing: current)
    }

    override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? NWCObject else { return false }
        if other === self { return true }
        let (a, b) = (value, other.value)
        if let a = a as? NWEndpoint, let b = b as? NWEndpoint { return a == b }
        if let a = a as? NWProtocolDefinition, let b = b as? NWProtocolDefinition { return a == b }
        if let a = a as? NWPath, let b = b as? NWPath { return a == b }
        if let a = a as? NWInterface, let b = b as? NWInterface { return a == b }
        return false
    }

    override var hash: Int {
        let current = value
        if let endpoint = current as? NWEndpoint { return endpoint.hashValue }
        if let definition = current as? NWProtocolDefinition { return definition.name.hashValue }
        if let interface = current as? NWInterface { return interface.hashValue }
        return ObjectIdentifier(self).hashValue
    }
}

extension NWCObject: OS_nw_object, OS_nw_connection, OS_nw_connection_group, OS_nw_content_context,
    OS_nw_data_transfer_report, OS_nw_endpoint, OS_nw_error, OS_nw_establishment_report, OS_nw_framer,
    OS_nw_group_descriptor, OS_nw_interface, OS_nw_listener, OS_nw_parameters, OS_nw_path, OS_nw_path_monitor,
    OS_nw_privacy_context, OS_nw_protocol_definition, OS_nw_protocol_metadata, OS_nw_protocol_options,
    OS_nw_protocol_stack, OS_nw_proxy_config, OS_nw_relay_hop, OS_nw_resolution_report, OS_nw_resolver_config,
    OS_nw_ws_request, OS_nw_ws_response {}

/// The Swift value a C API object stands for; traps when it's another kind of object, as passing the wrong kind
/// of object does on iOS.
func nwUnwrap<Value>(_ object: AnyObject, as type: Value.Type = Value.self, _ function: String = #function) -> Value {
    guard let value = (object as? NWCObject)?.value as? Value else {
        fatalError("\(function): \(object) isn't an object of the expected type (\(Value.self))")
    }
    return value
}

/// The C API object itself, once it's known to hold a `Value`.
func nwBox<Value>(_ object: AnyObject, as type: Value.Type = Value.self, _ function: String = #function) -> NWCObject {
    guard let box = object as? NWCObject, box.value is Value else {
        fatalError("\(function): \(object) isn't an object of the expected type (\(Value.self))")
    }
    return box
}

/// A C callback kept in a `Sendable` closure: the C API's blocks aren't `Sendable`, and run on the queue given.
struct NWCBlock<Function>: @unchecked Sendable {
    let call: Function
    init(_ call: Function) { self.call = call }
}

extension NWEndpoint {
    /// The C API's object for the endpoint: the object itself for an opaque endpoint.
    var nwObject: nw_endpoint_t {
        if case .opaque(let object) = self { return object }
        return NWCObject(self)
    }

    /// The endpoint a C API object stands for.
    init(nwObject: nw_endpoint_t) {
        if let value = (nwObject as? NWCObject)?.value as? NWEndpoint { self = value } else { self = .opaque(nwObject) }
    }
}

extension NWError {
    var nwObject: nw_error_t { NWCObject(self) }
}

/// A C content context: the values of a `ContentContext`, which the C API sets one by one.
final class NWCContentContext: @unchecked Sendable {
    var identifier: String
    var expiration: UInt64 = 0
    var priority: Double = 0.5
    var isFinal = false
    var antecedent: NWCContentContext?
    var metadata: [NWProtocolMetadata] = []
    /// The context a receive came with, which a group's message carries its sender in.
    var received: NWConnection.ContentContext?

    init(identifier: String) { self.identifier = identifier }

    init(_ context: NWConnection.ContentContext) {
        identifier = context.identifier
        expiration = context.expirationMilliseconds
        priority = context.relativePriority
        isFinal = context.isFinal
        antecedent = context.antecedent.map(NWCContentContext.init)
        metadata = context.protocolMetadata
        received = context
    }

    var context: NWConnection.ContentContext {
        if let received, received.identifier == identifier, received.isFinal == isFinal,
           received.expirationMilliseconds == expiration, received.relativePriority == priority,
           received.protocolMetadata.count == metadata.count {
            return received
        }
        return NWConnection.ContentContext(identifier: identifier, expiration: expiration, priority: priority, isFinal: isFinal,
                                           antecedent: antecedent?.context, metadata: metadata)
    }

    static func unwrap(_ object: nw_content_context_t) -> NWCContentContext { nwUnwrap(object) }

    static func object(_ context: NWConnection.ContentContext) -> nw_content_context_t {
        NWCObject(NWCContentContext(context))
    }
}
