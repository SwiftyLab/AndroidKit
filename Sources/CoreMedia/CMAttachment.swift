// Attachments: key-value pairs that ride along with sample buffers and block buffers, each marked as one to
// propagate to buffers made from it or not. Pure Swift.
import Foundation

public typealias CMAttachmentBearer = CFTypeRef

/// Where a buffer keeps its attachments; shared by the `CMAttachmentBearerAttachments` values that refer to it.
final class _AttachmentStore: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: (value: Any, mode: CMAttachmentMode)] = [:]

    func get(_ key: String) -> (value: Any, mode: CMAttachmentMode)? { lock.withLock { values[key] } }
    func set(_ key: String, _ entry: (value: Any, mode: CMAttachmentMode)?) { lock.withLock { values[key] = entry } }
    func removeAll() { lock.withLock { values.removeAll() } }
    func all() -> [String: (value: Any, mode: CMAttachmentMode)] { lock.withLock { values } }
}

/// What can carry attachments in this module.
protocol _AttachmentBearing: AnyObject {
    var _attachmentStore: _AttachmentStore { get }
}

/// A type whose values carry attachments.
public protocol CMAttachmentBearerProtocol {
    var attachments: CMAttachmentBearerAttachments { get }
    func propagateAttachments<T>(to destination: T) where T: CMAttachmentBearerProtocol
}

/// A buffer's attachments. Changing them changes the buffer's.
public struct CMAttachmentBearerAttachments: @unchecked Sendable {
    let store: _AttachmentStore

    /// An attachment and whether it propagates.
    public enum Value: @unchecked Sendable {
        case shouldNotPropagate(Any)
        case shouldPropagate(Any)

        public var value: Any {
            switch self {
            case .shouldNotPropagate(let v), .shouldPropagate(let v): return v
            }
        }

        public var mode: CMAttachmentBearerAttachments.Mode {
            switch self {
            case .shouldNotPropagate: return .shouldNotPropagate
            case .shouldPropagate: return .shouldPropagate
            }
        }
    }

    public enum Mode: CMAttachmentMode, Sendable {
        case shouldNotPropagate = 0
        case shouldPropagate = 1
    }

    public subscript(key: String) -> CMAttachmentBearerAttachments.Value? {
        get {
            guard let e = store.get(key) else { return nil }
            return e.mode == kCMAttachmentMode_ShouldPropagate ? .shouldPropagate(e.value) : .shouldNotPropagate(e.value)
        }
        nonmutating set { store.set(key, newValue.map { ($0.value, $0.mode.rawValue) }) }
    }

    public subscript(key: CMSampleBuffer.AttachmentKey) -> CMAttachmentBearerAttachments.Value? {
        get { self[key.rawValue] }
        nonmutating set { self[key.rawValue] = newValue }
    }

    public func removeAll() { store.removeAll() }

    /// The attachments that stay with this buffer only.
    public var nonPropagated: [String: Any] {
        store.all().filter { $0.value.mode == kCMAttachmentMode_ShouldNotPropagate }.mapValues(\.value)
    }

    /// The attachments that buffers made from this one get too.
    public var propagated: [String: Any] {
        store.all().filter { $0.value.mode == kCMAttachmentMode_ShouldPropagate }.mapValues(\.value)
    }

    /// Adds the attachments, replacing those of the same keys.
    public func merge(_ attachments: [String: Any], mode: CMAttachmentBearerAttachments.Mode) {
        for (k, v) in attachments { store.set(k, (v, mode.rawValue)) }
    }
}

func _propagate(from source: _AttachmentStore, to destination: _AttachmentStore) {
    for (k, e) in source.all() where e.mode == kCMAttachmentMode_ShouldPropagate { destination.set(k, e) }
}

private func _store(_ target: CMAttachmentBearer) -> _AttachmentStore? { (target as? _AttachmentBearing)?._attachmentStore }

/// Attaches a value to a buffer, or removes the attachment when `value` is nil.
public func CMSetAttachment(_ target: CMAttachmentBearer, key: CFString, value: CFTypeRef?, attachmentMode: CMAttachmentMode) {
    _store(target)?.set(key, value.map { ($0, attachmentMode) })
}

public func CMGetAttachment(_ target: CMAttachmentBearer, key: CFString,
                            attachmentModeOut: UnsafeMutablePointer<CMAttachmentMode>?) -> CFTypeRef? {
    guard let e = _store(target)?.get(key) else { return nil }
    attachmentModeOut?.pointee = e.mode
    return e.value as AnyObject
}

public func CMRemoveAttachment(_ target: CMAttachmentBearer, key: CFString) { _store(target)?.set(key, nil) }

public func CMRemoveAllAttachments(_ target: CMAttachmentBearer) { _store(target)?.removeAll() }

/// The attachments of one mode, or nil when there are none.
public func CMCopyDictionaryOfAttachments(allocator: CFAllocator?, target: CMAttachmentBearer,
                                          attachmentMode: CMAttachmentMode) -> CFDictionary? {
    guard let all = _store(target)?.all() else { return nil }
    var out: [AnyHashable: Any] = [:]
    for (k, e) in all where e.mode == attachmentMode { out[k] = e.value }
    return out.isEmpty ? nil : out
}

public func CMSetAttachments(_ target: CMAttachmentBearer, attachments theAttachments: CFDictionary, attachmentMode: CMAttachmentMode) {
    guard let store = _store(target) else { return }
    for (k, v) in _stringKeyed(theAttachments) { store.set(k, (v, attachmentMode)) }
}

/// Copies the attachments that propagate.
public func CMPropagateAttachments(_ source: CMAttachmentBearer, destination: CMAttachmentBearer) {
    guard let from = _store(source), let to = _store(destination) else { return }
    _propagate(from: from, to: to)
}
