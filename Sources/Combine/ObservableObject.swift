// ObservableObject and ObservableObjectPublisher: objects that announce they're about to change.

/// An object with a publisher that fires before the object changes.
///
/// Leave out `objectWillChange` to get an `ObservableObjectPublisher` that every `@Published` property of the
/// object (its superclasses' included) fires before its value changes. Classes without `@Published` properties get
/// one too, for sending by hand. A class that declares its own `objectWillChange` sends it itself: `@Published`
/// doesn't fire it.
public protocol ObservableObject: AnyObject {
    associatedtype ObjectWillChangePublisher: Publisher = ObservableObjectPublisher
    where ObjectWillChangePublisher.Failure == Never

    /// The publisher that fires before the object changes.
    var objectWillChange: ObjectWillChangePublisher { get }
}

extension ObservableObject where ObjectWillChangePublisher == ObservableObjectPublisher {
    /// The object's will-change publisher. The same publisher is returned each time while the object is alive.
    public var objectWillChange: ObservableObjectPublisher {
        ObservableObjectRegistry.shared.publisher(for: self)
    }
}

/// The publisher an `ObservableObject` has by default: it sends an empty value before the object changes, to
/// every subscriber with demand.
public final class ObservableObjectPublisher: Publisher {
    public typealias Output = Void
    public typealias Failure = Never

    private let subject = PassthroughSubject<Void, Never>()

    public init() {}

    public func receive<S: Subscriber>(subscriber: S) where S.Input == Void, S.Failure == Never {
        subject.receive(subscriber: subscriber)
    }

    /// Tells subscribers the object is about to change.
    public func send() { subject.send(()) }
}

/// The default `objectWillChange` publishers, one per live object. Swift on Android has no associated objects, so
/// they're kept in a table keyed by object identity, with a weak reference that tells a live entry from one left
/// by a deallocated object at the same address. Dead entries are swept as the table grows.
final class ObservableObjectRegistry: @unchecked Sendable {
    static let shared = ObservableObjectRegistry()

    private struct Entry {
        weak var object: AnyObject?
        let publisher: ObservableObjectPublisher
    }

    private let lock = CombineLock()
    private var entries: [ObjectIdentifier: Entry] = [:]
    private var sweepThreshold = 64

    /// The object's publisher, made (and handed to its `@Published` properties) the first time it's asked for.
    func publisher(for object: AnyObject) -> ObservableObjectPublisher {
        let id = ObjectIdentifier(object)
        lock.lock()
        if let entry = entries[id], entry.object === object {
            lock.unlock()
            return entry.publisher
        }
        let publisher = ObservableObjectPublisher()
        entries[id] = Entry(object: object, publisher: publisher)
        if entries.count >= sweepThreshold {
            entries = entries.filter { $0.value.object != nil }
            sweepThreshold = Swift.max(64, entries.count * 2)
        }
        lock.unlock()
        linkPublishedProperties(of: object, to: publisher)
        return publisher
    }

    /// The object's publisher if its default `objectWillChange` has been asked for.
    func existingPublisher(for object: AnyObject) -> ObservableObjectPublisher? {
        lock.withLock {
            guard let entry = entries[ObjectIdentifier(object)], entry.object === object else { return nil }
            return entry.publisher
        }
    }

    /// Hands the publisher to every `@Published` property of the object, walking up its superclasses, so values
    /// written without the property syntax (`assign(to: &$value)`) fire it too.
    private func linkPublishedProperties(of object: AnyObject, to publisher: ObservableObjectPublisher) {
        var mirror: Mirror? = Mirror(reflecting: object)
        while let current = mirror {
            for child in current.children {
                (child.value as? PublishedStorageProviding)?.publishedStorage.link(to: publisher)
            }
            mirror = current.superclassMirror
        }
    }
}
