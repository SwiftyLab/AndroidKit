// Key-value observing: `observe(\.keyPath, options:changeHandler:)` and `addObserver(_:forKeyPath:options:context:)`.
// iOS makes every `@objc dynamic` property observable by swapping the object's class at run time; Android has no
// such runtime, so an object announces its own changes (`didChangeValue(forKey:)`, or `KeyValueObservers.didChange`
// with the values), and observers registered on it hear of them. UIKit announces `UIScrollView`'s `contentOffset`
// and `contentSize`.
import Foundation

/// What a change notification carries, and whether one is sent at once on registering.
public struct NSKeyValueObservingOptions: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }

    /// Include the new value.
    public static let new = NSKeyValueObservingOptions(rawValue: 0x01)
    /// Include the value before the change.
    public static let old = NSKeyValueObservingOptions(rawValue: 0x02)
    /// Send a notification on registering, with the current value as the new one.
    public static let initial = NSKeyValueObservingOptions(rawValue: 0x04)
    /// Differs from iOS: accepted but ignored; no notification is sent before a change.
    public static let prior = NSKeyValueObservingOptions(rawValue: 0x08)
}

/// The kind of change. Only `setting` is sent here: collection mutations aren't observed.
public enum NSKeyValueChange: UInt, Sendable {
    case setting = 1
    case insertion = 2
    case removal = 3
    case replacement = 4
}

/// The keys of the change dictionary `observeValue(forKeyPath:of:change:context:)` gets.
public struct NSKeyValueChangeKey: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }

    /// The `NSKeyValueChange` raw value, as a `UInt`.
    public static let kindKey = NSKeyValueChangeKey("kind")
    /// The new value, as the property's own type (iOS boxes structures in `NSValue`; `as? CGSize` works on both).
    public static let newKey = NSKeyValueChangeKey("new")
    public static let oldKey = NSKeyValueChangeKey("old")
    public static let indexesKey = NSKeyValueChangeKey("indexes")
    public static let notificationIsPriorKey = NSKeyValueChangeKey("notificationIsPrior")
}

/// A change to an observed key path, for `observe(_:options:changeHandler:)`'s handler.
public struct NSKeyValueObservedChange<Value> {
    public typealias Kind = NSKeyValueChange
    public let kind: Kind
    /// The new value, when the options include `.new` (or `.initial`, for the first notification).
    public let newValue: Value?
    /// The value before the change, when the options include `.old`.
    public let oldValue: Value?
    /// Always nil: collection mutations aren't observed.
    public let indexes: IndexSet?
    /// Always false: `.prior` notifications aren't sent.
    public let isPrior: Bool

    /// A change, for classes that report their own (AVFoundation's).
    public init(kind: Kind = .setting, newValue: Value?, oldValue: Value?, indexes: IndexSet? = nil, isPrior: Bool = false) {
        self.kind = kind
        self.newValue = newValue
        self.oldValue = oldValue
        self.indexes = indexes
        self.isPrior = isPrior
    }
}

/// An observer of a key path, which `observe(_:options:changeHandler:)` returns. Keep it: the observation stops
/// when it's invalidated or released.
public final class NSKeyValueObservation: NSObject, @unchecked Sendable {
    fileprivate let lock = NSLock()
    fileprivate var notify: ((_ object: AnyObject) -> Void)?

    fileprivate var onInvalidate: (() -> Void)?

    fileprivate init(notify: @escaping (_ object: AnyObject) -> Void) {
        self.notify = notify
    }

    /// An observation kept by a class that tracks its own observers (`_KeyValueObservers`): `_invalidate` runs
    /// once, when it's invalidated or released.
    public init(_invalidate: @escaping () -> Void) {
        notify = { _ in }
        onInvalidate = _invalidate
    }

    /// Stops the observation; the handler isn't called again.
    public func invalidate() {
        lock.lock()
        notify = nil
        let ended = onInvalidate
        onInvalidate = nil
        lock.unlock()
        KeyValueObservers.shared.remove(self)
        ended?()
    }

    fileprivate var isValid: Bool {
        lock.lock(); defer { lock.unlock() }
        return notify != nil
    }

    fileprivate func fire(_ object: AnyObject) {
        lock.lock()
        let notify = self.notify
        lock.unlock()
        notify?(object)
    }

    deinit { invalidate() }
}

/// Gets `addObserver(_:forKeyPath:options:context:)` notifications, standing in for the method every NSObject can
/// override on iOS. `UIResponder` adopts it, so view and view controller subclasses override
/// `observeValue(forKeyPath:of:change:context:)` as on iOS; other observers adopt it themselves.
public protocol KeyValueObserving: AnyObject {
    func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?)
}

/// The observers of every object that has some, and the change announcements that reach them.
public final class KeyValueObservers: @unchecked Sendable {
    static let shared = KeyValueObservers()

    /// A string key path's observer.
    struct KeyObserver {
        weak var observer: AnyObject?
        let keyPath: String
        let options: NSKeyValueObservingOptions
        let context: UnsafeMutableRawPointer?
    }

    /// An `observe(_:options:changeHandler:)` observation, held weakly: releasing it ends it, as on iOS.
    struct WeakObservation {
        weak var observation: NSKeyValueObservation?
    }

    /// The observers of one object, which is held weakly to tell a live object's entry from a dead one's.
    struct Entry {
        weak var object: AnyObject?
        var observations: [WeakObservation] = []
        var keyObservers: [KeyObserver] = []
        var isEmpty: Bool { observations.isEmpty && keyObservers.isEmpty }
    }

    private let lock = NSLock()
    private var entries: [ObjectIdentifier: Entry] = [:]

    /// The values `willChangeValue(forKey:)` read, by object and key, for the old values of the change it announces.
    private struct PendingKey: Hashable {
        let object: ObjectIdentifier
        let key: String
    }
    private var pending: [PendingKey: Any?] = [:]

    /// Whether a string key path observer of `object` for `key` wants the value before the change (`.old` or `.prior`).
    static func wantsOldValue(_ object: AnyObject, key: String) -> Bool {
        guard let entry = shared.entry(for: object) else { return false }
        return entry.keyObservers.contains { $0.keyPath == key && !$0.options.isDisjoint(with: [.old, .prior]) }
    }

    /// `key` of `object` is about to change from `old`: the observers that asked for `.prior` are told now, and `old`
    /// is kept for the change `didChangeValue(forKey:)` announces.
    static func willChange(_ object: AnyObject, key: String, from old: Any?) {
        guard let entry = shared.entry(for: object) else { return }
        shared.lock.withLock { shared.pending[PendingKey(object: ObjectIdentifier(object), key: key)] = .some(old) }
        for registration in entry.keyObservers where registration.keyPath == key && registration.options.contains(.prior) {
            guard let observer = registration.observer as? KeyValueObserving else { continue }
            var change: [NSKeyValueChangeKey: Any] = [.kindKey: NSKeyValueChange.setting.rawValue, .notificationIsPriorKey: true]
            if registration.options.contains(.old), let old { change[.oldKey] = old }
            observer.observeValue(forKeyPath: key, of: object, change: change, context: registration.context)
        }
    }

    /// The value `willChange` kept for `key` of `object`, once.
    static func takeOldValue(_ object: AnyObject, key: String) -> Any? {
        shared.lock.withLock { shared.pending.removeValue(forKey: PendingKey(object: ObjectIdentifier(object), key: key)) ?? nil }
    }

    /// Tells `object`'s observers that `key` changed from `old` to `new`, on this thread. For code that knows the
    /// values; `didChangeValue(forKey:)` reads the new one with `value(forKey:)` instead.
    ///
    /// `observe(_:options:changeHandler:)` observations re-read their key path on every announcement for the
    /// object and are told only when its value differs (for `Equatable` values; others on every announcement).
    /// `addObserver(_:forKeyPath:...)` observers are told when their key path is `key`.
    public static func didChange(_ object: AnyObject, key: String, from old: Any?, to new: Any?) {
        shared.announce(object, key: key, old: old, new: new)
    }

    /// Whether `object` has observers: announcing is cheap when it hasn't, but this lets code skip reading values.
    public static func hasObservers(_ object: AnyObject) -> Bool {
        shared.entry(for: object) != nil
    }

    private func entry(for object: AnyObject) -> Entry? {
        lock.lock(); defer { lock.unlock() }
        guard let entry = entries[ObjectIdentifier(object)] else { return nil }
        guard entry.object === object else {
            // A dead object's entry at a reused address.
            entries[ObjectIdentifier(object)] = nil
            return nil
        }
        return entry
    }

    private func update(_ object: AnyObject, _ change: (inout Entry) -> Void) {
        lock.lock(); defer { lock.unlock() }
        let id = ObjectIdentifier(object)
        var entry = entries[id].flatMap { $0.object === object ? $0 : nil } ?? Entry(object: object)
        change(&entry)
        entry.keyObservers.removeAll { $0.observer == nil }
        entry.observations.removeAll { $0.observation == nil }
        entries[id] = entry.isEmpty ? nil : entry
        // Drop the entries of objects that have gone.
        if entries.count > 64 { entries = entries.filter { $0.value.object != nil } }
    }

    func add(_ observation: NSKeyValueObservation, to object: AnyObject) {
        update(object) { $0.observations.append(WeakObservation(observation: observation)) }
    }

    func remove(_ observation: NSKeyValueObservation) {
        lock.lock(); defer { lock.unlock() }
        for (id, var entry) in entries where entry.observations.contains(where: { $0.observation === observation || $0.observation == nil }) {
            entry.observations.removeAll { $0.observation === observation || $0.observation == nil }
            entries[id] = entry.isEmpty ? nil : entry
        }
    }

    func add(_ observer: KeyObserver, to object: AnyObject) {
        update(object) { $0.keyObservers.append(observer) }
    }

    func remove(_ observer: AnyObject, from object: AnyObject, keyPath: String, context: UnsafeMutableRawPointer??) {
        update(object) { entry in
            // iOS removes the most recent matching registration.
            if let index = entry.keyObservers.lastIndex(where: {
                $0.observer === observer && $0.keyPath == keyPath && (context == nil || $0.context == context!)
            }) {
                entry.keyObservers.remove(at: index)
            }
        }
    }

    private func announce(_ object: AnyObject, key: String, old: Any?, new: Any?) {
        guard let entry = entry(for: object) else { return }
        for observation in entry.observations.compactMap(\.observation) where observation.isValid {
            observation.fire(object)
        }
        for registration in entry.keyObservers where registration.keyPath == key {
            guard let observer = registration.observer as? KeyValueObserving else { continue }
            var change: [NSKeyValueChangeKey: Any] = [.kindKey: NSKeyValueChange.setting.rawValue]
            if registration.options.contains(.new), let new { change[.newKey] = new }
            if registration.options.contains(.old), let old { change[.oldKey] = old }
            observer.observeValue(forKeyPath: key, of: object, change: change, context: registration.context)
        }
    }
}

/// Whether two values are equal, when they're `Equatable`; nil when that can't be told.
private func equalValues(_ lhs: Any, _ rhs: Any) -> Bool? {
    guard let lhs = lhs as? any Equatable else { return nil }
    return lhs.isEqual(toAny: rhs)
}

extension Equatable {
    fileprivate func isEqual(toAny other: Any) -> Bool {
        guard let other = other as? Self else { return false }
        return self == other
    }
}

/// The protocol through which `NSObject` gets `observe(_:options:changeHandler:)`, as on iOS, so the handler is
/// passed the object as its own type.
public protocol _KeyValueCodingAndObserving {}

extension NSObject: _KeyValueCodingAndObserving {}

extension _KeyValueCodingAndObserving where Self: AnyObject {
    /// Calls `changeHandler` when the value at `keyPath` changes.
    ///
    /// Differs from iOS: the object has to announce changes (see `KeyValueObservers`); UIKit announces only
    /// `UIScrollView`'s `contentOffset` and `contentSize`. On each announcement for the object the key path is read
    /// again, and the handler is called when the value differs from the last one seen (for values that aren't
    /// `Equatable`, every time). It's called on the thread that announced. `.prior` isn't sent: the key path's name
    /// isn't known to match it with `willChangeValue(forKey:)`.
    public func observe<Value>(
        _ keyPath: KeyPath<Self, Value>,
        options: NSKeyValueObservingOptions = [],
        changeHandler: @escaping (Self, NSKeyValueObservedChange<Value>) -> Void
    ) -> NSKeyValueObservation {
        let lock = NSLock()
        var last = self[keyPath: keyPath]
        let observation = NSKeyValueObservation { object in
            guard let object = object as? Self else { return }
            let new = object[keyPath: keyPath]
            lock.lock()
            let old = last
            let changed = equalValues(old, new).map { !$0 } ?? true
            if changed { last = new }
            lock.unlock()
            guard changed else { return }
            changeHandler(object, NSKeyValueObservedChange(
                kind: .setting, newValue: options.contains(.new) ? new : nil, oldValue: options.contains(.old) ? old : nil,
                indexes: nil, isPrior: false
            ))
        }
        KeyValueObservers.shared.add(observation, to: self)
        if options.contains(.initial) {
            changeHandler(self, NSKeyValueObservedChange(
                kind: .setting, newValue: options.contains(.new) ? last : nil, oldValue: nil, indexes: nil, isPrior: false
            ))
        }
        return observation
    }
}

extension NSObject {
    /// Registers `observer` for changes to `keyPath`, which its `observeValue(forKeyPath:of:change:context:)` hears
    /// of. The observer isn't retained.
    ///
    /// Differs from iOS: the observer must adopt `KeyValueObserving` (every `UIResponder` does) to be told; the
    /// object must announce its changes (see `KeyValueObservers`); a dotted key path is matched as one key, not
    /// followed; and `.prior` is sent by `willChangeValue(forKey:)` only. `.initial` reads the value with
    /// `value(forKey:)`.
    public func addObserver(_ observer: NSObject, forKeyPath keyPath: String, options: NSKeyValueObservingOptions = [], context: UnsafeMutableRawPointer?) {
        KeyValueObservers.shared.add(
            KeyValueObservers.KeyObserver(observer: observer, keyPath: keyPath, options: options, context: context), to: self
        )
        if options.contains(.initial), let observer = observer as? KeyValueObserving {
            var change: [NSKeyValueChangeKey: Any] = [.kindKey: NSKeyValueChange.setting.rawValue]
            if options.contains(.new), let value = value(forKeyPath: keyPath) { change[.newKey] = value }
            observer.observeValue(forKeyPath: keyPath, of: self, change: change, context: context)
        }
    }

    /// Removes `observer`'s most recent registration for `keyPath` with `context`.
    public func removeObserver(_ observer: NSObject, forKeyPath keyPath: String, context: UnsafeMutableRawPointer?) {
        KeyValueObservers.shared.remove(observer, from: self, keyPath: keyPath, context: .some(context))
    }

    /// Removes `observer`'s most recent registration for `keyPath`. Differs from iOS: removing one that isn't
    /// registered does nothing (iOS raises an exception).
    public func removeObserver(_ observer: NSObject, forKeyPath keyPath: String) {
        KeyValueObservers.shared.remove(observer, from: self, keyPath: keyPath, context: nil)
    }

    /// Announces that `key` is about to change: observers registered for it with `.prior` are told now (with the
    /// value `value(forKey:)` reads as the old one, for `.old`), and that value is the old one of the change
    /// `didChangeValue(forKey:)` announces.
    ///
    /// Disfavored, as is `didChangeValue(forKey:)`: Android's Foundation declares the pair on `Operation` too, for
    /// its queues, and an `Operation` subclass's calls go to those (they were ambiguous).
    @_disfavoredOverload
    public func willChangeValue(forKey key: String) {
        guard KeyValueObservers.wantsOldValue(self, key: key) else { return }
        KeyValueObservers.willChange(self, key: key, from: value(forKey: key))
    }

    /// Announces that `key` changed: observers of this object are told, with the value `value(forKey:)` reads as
    /// the new one, and the one `willChangeValue(forKey:)` read as the old one.
    @_disfavoredOverload
    public func didChangeValue(forKey key: String) {
        guard KeyValueObservers.hasObservers(self) else { return }
        KeyValueObservers.didChange(self, key: key, from: KeyValueObservers.takeOldValue(self, key: key), to: value(forKey: key))
    }
}
