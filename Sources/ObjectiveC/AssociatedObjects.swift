// `objc_setAssociatedObject` and friends, which the ObjC runtime provides on iOS: values attached to an object
// under a key. Here they live in a side table keyed by the object's identity. Each entry holds the object
// weakly, to tell when it's gone, and unowned, which keeps a Swift object's memory (not the object) from being
// reused while the entry lasts, so a dead object's values are never handed to a new one at the same address.
import Foundation

/// How an associated value is held. The raw values are the ObjC runtime's.
public enum objc_AssociationPolicy: UInt, Sendable {
    /// Not retained: a class instance is held weakly (and reads as nil once it's gone, where iOS would leave a
    /// dangling pointer); other values are kept as they are.
    case OBJC_ASSOCIATION_ASSIGN = 0
    case OBJC_ASSOCIATION_RETAIN_NONATOMIC = 1
    /// Copied with `NSCopying` when the value adopts it, retained otherwise.
    case OBJC_ASSOCIATION_COPY_NONATOMIC = 3
    case OBJC_ASSOCIATION_RETAIN = 769
    case OBJC_ASSOCIATION_COPY = 771
}

/// Attaches `value` to `object` under `key` (usually the address of a static variable), replacing what was
/// there; nil removes it. `object` must be a class instance: values attached to anything else are dropped, as
/// they would be on a copy.
///
/// As on iOS, an object's values can still be read and changed in its own `deinit`.
///
/// Differs from iOS: the values are released when the table next finds their object gone (on any later call
/// here), not at once when it deinitializes. All policies are atomic.
public func objc_setAssociatedObject(_ object: Any, _ key: UnsafeRawPointer, _ value: Any?, _ policy: objc_AssociationPolicy) {
    guard let owner = AssociatedObjects.owner(object) else { return }
    AssociatedObjects.shared.set(owner: owner, key: key, value: value.map { AssociatedObjects.Value($0, policy) })
}

/// The value attached to `object` under `key`, or nil.
public func objc_getAssociatedObject(_ object: Any, _ key: UnsafeRawPointer) -> Any? {
    guard let owner = AssociatedObjects.owner(object) else { return nil }
    return AssociatedObjects.shared.get(owner: owner, key: key)
}

/// Removes every value attached to `object`.
public func objc_removeAssociatedObjects(_ object: Any) {
    guard let owner = AssociatedObjects.owner(object) else { return }
    AssociatedObjects.shared.removeAll(owner: owner)
}

/// The side table behind the associated-object functions.
final class AssociatedObjects: @unchecked Sendable {
    static let shared = AssociatedObjects()

    struct Value {
        private let strong: Any?
        private weak var weak: AnyObject?
        private let isWeak: Bool

        init(_ value: Any, _ policy: objc_AssociationPolicy) {
            switch policy {
            case .OBJC_ASSOCIATION_ASSIGN where type(of: value) is AnyClass:
                strong = nil; weak = value as AnyObject; isWeak = true
            case .OBJC_ASSOCIATION_COPY, .OBJC_ASSOCIATION_COPY_NONATOMIC:
                strong = (value as? NSCopying)?.copy(with: nil) ?? value; isWeak = false
            default:
                strong = value; isWeak = false
            }
        }

        var value: Any? { isWeak ? weak : strong }
    }

    final class Entry {
        /// Reads nil once the object starts to deinitialize.
        weak var owner: AnyObject?
        /// Never read: it keeps the memory of a Swift object allocated (the object still deinitializes as
        /// usual), so no other object gets its address while this entry is in the table. ObjC objects on
        /// Apple platforms aren't kept this way; `entry(for:)` tells them apart through `owner`.
        private unowned(safe) let pin: AnyObject
        var values: [UnsafeRawPointer: Value] = [:]
        init(owner: AnyObject) {
            self.owner = owner
            pin = owner
        }
    }

    private let lock = NSLock()
    private var entries: [ObjectIdentifier: Entry] = [:]
    private var changesSincePrune = 0

    /// `object` as a class instance, or nil for a value (which would be boxed afresh each time).
    static func owner(_ object: Any) -> AnyObject? {
        guard type(of: object) is AnyClass else { return nil }
        return object as AnyObject
    }

    /// Whether `object` has started to deinitialize: a new weak reference to it reads nil.
    static func isDeinitializing(_ object: AnyObject) -> Bool {
        #if _runtime(_ObjC)
        // The ObjC runtime stops the app on a weak reference to a deallocating object (only Apple platforms
        // have it; this is for checking the package there).
        if object is NSObject { return false }
        #endif
        weak var probe: AnyObject?
        probe = object
        return probe == nil
    }

    /// The entry for `owner`. One whose object is gone and whose address `owner` now has is taken out and put
    /// in `discarded`, for the caller to release after unlocking (a value's deinit may use the table).
    private func entry(for owner: AnyObject, creating: Bool, discarded: inout Entry?) -> Entry? {
        let id = ObjectIdentifier(owner)
        if let entry = entries[id] {
            // In its own deinit, the object's weak references read nil; the entry is still its own, as the pin
            // keeps any other object from having had this address.
            if entry.owner === owner || (entry.owner == nil && Self.isDeinitializing(owner)) { return entry }
            entries[id] = nil
            discarded = entry
        }
        guard creating else { return nil }
        let entry = Entry(owner: owner)
        entries[id] = entry
        return entry
    }

    func set(owner: AnyObject, key: UnsafeRawPointer, value: Value?) {
        // Values are released after unlocking: a value's deinit may use the table.
        var released: Value?
        var discarded: Entry?
        lock.lock()
        if let entry = entry(for: owner, creating: value != nil, discarded: &discarded) {
            if let value { released = entry.values.updateValue(value, forKey: key) }
            else { released = entry.values.removeValue(forKey: key) }
            if entry.values.isEmpty { entries[ObjectIdentifier(owner)] = nil }
        }
        let dead = pruneIfDue()
        lock.unlock()
        withExtendedLifetime((released, discarded, dead)) {}
    }

    func get(owner: AnyObject, key: UnsafeRawPointer) -> Any? {
        var discarded: Entry?
        lock.lock()
        let value = entry(for: owner, creating: false, discarded: &discarded)?.values[key]
        lock.unlock()
        withExtendedLifetime(discarded) {}
        return value?.value
    }

    func removeAll(owner: AnyObject) {
        var discarded: Entry?
        lock.lock()
        let removed = entry(for: owner, creating: false, discarded: &discarded)
        if removed != nil { entries[ObjectIdentifier(owner)] = nil }
        let dead = pruneIfDue()
        lock.unlock()
        withExtendedLifetime((removed, discarded, dead)) {}
    }

    /// Every so many changes, drops the entries of objects that are gone, returning them to release unlocked.
    private func pruneIfDue() -> [Entry] {
        changesSincePrune += 1
        guard changesSincePrune >= max(64, entries.count) else { return [] }
        changesSincePrune = 0
        var dead: [Entry] = []
        for (id, entry) in entries where entry.owner == nil {
            dead.append(entry)
            entries[id] = nil
        }
        return dead
    }

    /// The number of objects with values, live or not yet pruned (for tests).
    var count: Int {
        lock.lock(); defer { lock.unlock() }
        return entries.count
    }

    /// Drops the entries of objects that are gone now (for tests).
    func prune() {
        lock.lock()
        let dead = entries.filter { $0.value.owner == nil }
        for id in dead.keys { entries[id] = nil }
        lock.unlock()
        withExtendedLifetime(dead) {}
    }
}
