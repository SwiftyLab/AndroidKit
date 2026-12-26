// Subscribers.Assign, assign(to:on:) and assign(to:): write each value to a property.

extension Subscribers {
    /// A subscriber that requests every value and writes each one to a key path of an object. It holds the object
    /// strongly until it completes or is cancelled.
    public final class Assign<Root, Input>: Subscriber, Cancellable, CustomStringConvertible {
        public typealias Failure = Never

        private let lock = CombineLock()
        private var root: Root?
        private var upstream: Subscription?
        private var isTerminal = false

        /// The object values are written to, or nil once the subscriber has completed or been cancelled.
        public var object: Root? { lock.withLock { root } }

        public let keyPath: ReferenceWritableKeyPath<Root, Input>

        public init(object: Root, keyPath: ReferenceWritableKeyPath<Root, Input>) {
            root = object
            self.keyPath = keyPath
        }

        public var description: String { root.map { "Assign \(type(of: $0))" } ?? "Assign \(Root.self)" }

        public func receive(subscription: Subscription) {
            lock.lock()
            guard !isTerminal, upstream == nil else {
                lock.unlock()
                subscription.cancel()
                return
            }
            upstream = subscription
            lock.unlock()
            subscription.request(.unlimited)
        }

        public func receive(_ value: Input) -> Subscribers.Demand {
            let target: Root? = lock.withLock { isTerminal || upstream == nil ? nil : root }
            target?[keyPath: keyPath] = value
            return .none
        }

        public func receive(completion: Subscribers.Completion<Never>) {
            _ = terminate()
        }

        public func cancel() {
            terminate().subscription?.cancel()
        }

        /// Ends the subscriber, returning what it held so the object is released outside the lock.
        private func terminate() -> (subscription: Subscription?, object: Root?) {
            lock.withLock {
                guard !isTerminal else { return (nil, nil) }
                isTerminal = true
                defer { upstream = nil; root = nil }
                return (upstream, root)
            }
        }
    }
}

extension Publisher where Failure == Never {
    /// Writes every value to a key path of an object, which is held strongly until the publisher completes or the
    /// returned cancellable is cancelled or deallocated.
    public func assign<Root>(to keyPath: ReferenceWritableKeyPath<Root, Output>, on object: Root) -> AnyCancellable {
        let subscriber = Subscribers.Assign(object: object, keyPath: keyPath)
        subscribe(subscriber)
        return AnyCancellable(subscriber)
    }

    /// Republishes every value through a `@Published` property (`assign(to: &$value)`), which fires the enclosing
    /// object's `objectWillChange` like any other change. The subscription lasts as long as the property; assigning
    /// another publisher to the same property replaces it.
    public func assign(to published: inout Published<Output>.Publisher) {
        published.storage.assign(from: self)
    }
}
