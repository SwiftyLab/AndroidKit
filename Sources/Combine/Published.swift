// @Published: a class property that publishes its changes and fires its object's objectWillChange.

/// A property wrapper for class properties that publishes each new value.
///
/// Setting the property first fires the enclosing `ObservableObject`'s default `objectWillChange`, then sends the
/// new value to the property's publisher (`$property`), and only then stores it: like iOS, subscribers run before
/// the property holds the new value. `didSet` observers run after. A new subscriber to `$property` gets the current
/// value first. Values aren't compared, so setting an equal value publishes again.
@propertyWrapper
public struct Published<Value> {
    let storage: PublishedStorage<Value>

    /// Makes the property with its initial value (`@Published var count = 0`).
    public init(wrappedValue: Value) {
        storage = PublishedStorage(wrappedValue)
    }

    /// Makes the property with its initial value.
    public init(initialValue: Value) {
        self.init(wrappedValue: initialValue)
    }

    /// The property's publisher. It sends the current value to each new subscriber, then every new value, never
    /// completing. Setting another property's publisher feeds that property's values into this one.
    public var projectedValue: Publisher {
        mutating get { Publisher(storage: storage) }
        set {
            // `assign(to: &$value)` writes the same publisher back after the inout access.
            guard newValue.storage !== storage else { return }
            storage.assign(from: newValue)
        }
    }

    @available(*, unavailable, message: "@Published can only wrap properties of classes")
    public var wrappedValue: Value {
        get { fatalError("@Published can only wrap properties of classes") }
        set { fatalError("@Published can only wrap properties of classes") }
    }

    /// The property as a class sees it.
    public static subscript<EnclosingSelf: AnyObject>(
        _enclosingInstance object: EnclosingSelf,
        wrapped wrappedKeyPath: ReferenceWritableKeyPath<EnclosingSelf, Value>,
        storage storageKeyPath: ReferenceWritableKeyPath<EnclosingSelf, Published<Value>>
    ) -> Value {
        get { object[keyPath: storageKeyPath].storage.value }
        set {
            let storage = object[keyPath: storageKeyPath].storage
            storage.set(newValue, enclosingInstance: object)
        }
    }

    /// The publisher of a `@Published` property.
    public struct Publisher: _PublisherProtocol {
        public typealias Output = Value
        public typealias Failure = Never

        let storage: PublishedStorage<Value>

        init(storage: PublishedStorage<Value>) { self.storage = storage }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Value, S.Failure == Never {
            storage.receive(subscriber: subscriber)
        }
    }
}

/// Lets the `ObservableObject` registry find a `@Published` property's storage by reflection.
protocol PublishedStorageProviding {
    var publishedStorage: PublishedStorageLinking { get }
}

/// The part of a property's storage the registry uses: handing it the object's will-change publisher.
protocol PublishedStorageLinking: AnyObject {
    func link(to publisher: ObservableObjectPublisher)
}

extension Published: PublishedStorageProviding {
    var publishedStorage: PublishedStorageLinking { storage }
}

/// The shared state of a `@Published` property: its value, its subscribers, the enclosing object's will-change
/// publisher once known, and the subscription of an `assign(to:)` feeding it.
final class PublishedStorage<Value>: PublishedStorageLinking {
    private let lock = CombineLock()
    private var currentValue: Value
    private var list = ConduitList<Value, Never>()
    private var objectWillChange: ObservableObjectPublisher?
    private var assignment: AnyCancellable?
    /// Serializes writes, so concurrent writers publish and store in the same order.
    private let writeLock = CombineRecursiveLock()

    init(_ value: Value) { currentValue = value }

    var value: Value { lock.withLock { currentValue } }

    func link(to publisher: ObservableObjectPublisher) {
        lock.withLock { objectWillChange = publisher }
    }

    /// A write through the property: fires the object's publisher, publishes, then stores.
    func set(_ newValue: Value, enclosingInstance object: AnyObject?) {
        writeLock.lock()
        defer { writeLock.unlock() }
        var publisher = lock.withLock { objectWillChange }
        if publisher == nil, let object, let found = ObservableObjectRegistry.shared.existingPublisher(for: object) {
            link(to: found)
            publisher = found
        }
        publisher?.send()
        let conduits = lock.withLock { list.conduits }
        for conduit in conduits { conduit.offer(newValue) }
        lock.withLock { currentValue = newValue }
    }

    func receive<S: Subscriber>(subscriber: S) where S.Input == Value, S.Failure == Never {
        let conduit = BroadcastConduit(
            subscriber,
            currentValue: { [weak self] in self?.value },
            onCancel: { [weak self] conduit in self?.lock.withLock { self?.list.remove(conduit) } }
        )
        lock.withLock { list.append(conduit) }
        conduit.attach()
    }

    /// Feeds every value of `upstream` into the property, replacing any earlier `assign(to:)`.
    func assign<P: Publisher>(from upstream: P) where P.Output == Value, P.Failure == Never {
        // Detach the previous feed before the new one can deliver.
        let previous = lock.withLock { () -> AnyCancellable? in
            defer { assignment = nil }
            return assignment
        }
        previous?.cancel()
        let sink = Subscribers.Sink<Value, Never>(receiveCompletion: { _ in }) { [weak self] value in
            self?.set(value, enclosingInstance: nil)
        }
        let cancellable = AnyCancellable(sink)
        lock.withLock { assignment = cancellable }
        upstream.subscribe(sink)
    }
}
