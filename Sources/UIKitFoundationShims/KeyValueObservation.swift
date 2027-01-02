// Key-value observing by key path for the classes that report their own changes precisely (AVFoundation's player
// and item), on the observation types in KeyValueObserving.swift. There's no Objective-C runtime, so nothing is
// observable automatically: a class adopts it by keeping a `_KeyValueObservers` and calling `willChange` and
// `didChange` around a property's change.
import Foundation

/// The observations of one object's properties, for a class that reports its changes.
public final class _KeyValueObservers<Root: AnyObject>: @unchecked Sendable {
    private final class Registration {
        let keyPath: AnyKeyPath
        let options: NSKeyValueObservingOptions
        /// Reads the value now, keeps it, and calls the handler with the one kept before.
        let fire: (Root, Bool) -> Void
        init(keyPath: AnyKeyPath, options: NSKeyValueObservingOptions, fire: @escaping (Root, Bool) -> Void) {
            self.keyPath = keyPath
            self.options = options
            self.fire = fire
        }
    }

    private let lock = NSLock()
    private var registrations: [Int: Registration] = [:]
    private var nextID = 0

    public init() {}

    /// Observes `keyPath` of `root`; the handler runs on the thread that reports the change.
    public func observe<Value>(_ root: Root, _ keyPath: KeyPath<Root, Value>, options: NSKeyValueObservingOptions,
                               changeHandler: @escaping (Root, NSKeyValueObservedChange<Value>) -> Void) -> NSKeyValueObservation {
        var last: Value? = root[keyPath: keyPath]
        let registration = Registration(keyPath: keyPath, options: options) { root, prior in
            let value = root[keyPath: keyPath]
            if prior {
                changeHandler(root, NSKeyValueObservedChange(newValue: nil, oldValue: options.contains(.old) ? value : nil, isPrior: true))
                return
            }
            let old = last
            last = value
            changeHandler(root, NSKeyValueObservedChange(newValue: options.contains(.new) ? value : nil,
                                                         oldValue: options.contains(.old) ? old : nil))
        }
        lock.lock()
        let id = nextID
        nextID += 1
        registrations[id] = registration
        lock.unlock()
        let made = NSKeyValueObservation(_invalidate: { [weak self] in
            guard let self else { return }
            self.lock.lock()
            self.registrations[id] = nil
            self.lock.unlock()
        })
        if options.contains(.initial) {
            changeHandler(root, NSKeyValueObservedChange(newValue: options.contains(.new) ? last : nil, oldValue: nil))
        }
        return made
    }

    private func matching(_ keyPath: AnyKeyPath) -> [Registration] {
        lock.lock(); defer { lock.unlock() }
        return registrations.sorted { $0.key < $1.key }.map(\.value).filter { $0.keyPath == keyPath }
    }

    /// Before a change: tells the observations that asked for `.prior`.
    public func willChange(_ root: Root, _ keyPath: AnyKeyPath) {
        for r in matching(keyPath) where r.options.contains(.prior) { r.fire(root, true) }
    }

    /// After a change: tells every observation of the key path.
    public func didChange(_ root: Root, _ keyPath: AnyKeyPath) {
        for r in matching(keyPath) { r.fire(root, false) }
    }

    public var isEmpty: Bool {
        lock.lock(); defer { lock.unlock() }
        return registrations.isEmpty
    }
}
