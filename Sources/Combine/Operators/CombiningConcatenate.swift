// Publishers.Concatenate, append(_:) and prepend(_:): all of one publisher's values, then all of another's.

extension Publishers {
    /// A publisher that sends every value of `prefix` and, once it finishes, every value of `suffix`. The suffix is
    /// subscribed to only after the prefix finishes, and receives whatever demand the downstream has left. A failure
    /// of either ends the stream.
    public struct Concatenate<Prefix: Publisher, Suffix: Publisher>: Publisher
    where Prefix.Failure == Suffix.Failure, Prefix.Output == Suffix.Output {
        public typealias Output = Suffix.Output
        public typealias Failure = Suffix.Failure

        public let prefix: Prefix
        public let suffix: Suffix

        public init(prefix: Prefix, suffix: Suffix) {
            self.prefix = prefix
            self.suffix = suffix
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            ConcatenateSubscription(downstream: subscriber, suffix: suffix).start(prefix)
        }
    }
}

extension Publishers.Concatenate: Equatable where Prefix: Equatable, Suffix: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.prefix == rhs.prefix && lhs.suffix == rhs.suffix }
}

/// The subscription of `Concatenate`. Events from the prefix and the suffix never overlap (the suffix starts after
/// the prefix finished), so they're delivered directly.
final class ConcatenateSubscription<Suffix: Publisher, Downstream: Subscriber>: Subscription, CustomStringConvertible
where Downstream.Input == Suffix.Output, Downstream.Failure == Suffix.Failure {
    private enum Phase { case prefix, suffix }

    private let lock = CombineLock()
    private let downstream: Downstream
    private var suffix: Suffix?
    private var phase = Phase.prefix
    private var current: Subscription?
    /// Demand granted by the downstream and not yet used, handed to the suffix when it subscribes.
    private var demand = DemandCounter()
    private var hasSentSubscription = false
    private var isTerminal = false

    init(downstream: Downstream, suffix: Suffix) {
        self.downstream = downstream
        self.suffix = suffix
    }

    var description: String { "Concatenate" }

    func start<Prefix: Publisher>(_ prefix: Prefix) where Prefix.Output == Suffix.Output, Prefix.Failure == Suffix.Failure {
        prefix.subscribe(makeSubscriber(for: .prefix))
    }

    private func makeSubscriber(for phase: Phase) -> InnerSubscriber<Suffix.Output, Suffix.Failure> {
        InnerSubscriber(
            description,
            receiveSubscription: { [self] in received($0, in: phase) },
            receiveValue: { [self] in received($0, in: phase) },
            receiveCompletion: { [self] in received($0, in: phase) }
        )
    }

    private func received(_ subscription: Subscription, in phase: Phase) {
        lock.lock()
        guard !isTerminal, self.phase == phase, current == nil else {
            lock.unlock()
            subscription.cancel()
            return
        }
        current = subscription
        let sendSubscription = !hasSentSubscription
        hasSentSubscription = true
        let pending = demand.demand
        lock.unlock()
        if sendSubscription {
            downstream.receive(subscription: self)
        } else if pending > 0 {
            subscription.request(pending)
        }
    }

    private func received(_ value: Suffix.Output, in phase: Phase) -> Subscribers.Demand {
        lock.lock()
        guard !isTerminal, self.phase == phase else {
            lock.unlock()
            return .none
        }
        _ = demand.consumeOne()
        lock.unlock()
        let extra = downstream.receive(value)
        guard extra > 0 else { return .none }
        return lock.withLock {
            guard !isTerminal else { return .none }
            demand.add(extra)
            return extra
        }
    }

    private func received(_ completion: Subscribers.Completion<Suffix.Failure>, in phase: Phase) {
        lock.lock()
        guard !isTerminal, self.phase == phase else {
            lock.unlock()
            return
        }
        current = nil
        if phase == .prefix, case .finished = completion, let suffix {
            self.phase = .suffix
            self.suffix = nil
            lock.unlock()
            suffix.subscribe(makeSubscriber(for: .suffix))
            return
        }
        isTerminal = true
        suffix = nil
        lock.unlock()
        downstream.receive(completion: completion)
    }

    func request(_ more: Subscribers.Demand) {
        guard more > 0 else { return }
        let subscription: Subscription? = lock.withLock {
            guard !isTerminal else { return nil }
            demand.add(more)
            return current
        }
        subscription?.request(more)
    }

    func cancel() {
        let subscription: Subscription? = lock.withLock {
            guard !isTerminal else { return nil }
            isTerminal = true
            suffix = nil
            defer { current = nil }
            return current
        }
        subscription?.cancel()
    }
}

extension Publisher {
    /// Sends `elements` first, then this publisher's values.
    public func prepend(_ elements: Output...) -> Publishers.Concatenate<Publishers.Sequence<[Output], Failure>, Self> {
        prepend(elements)
    }

    /// Sends the elements of a sequence first, then this publisher's values.
    public func prepend<S: Sequence>(_ elements: S) -> Publishers.Concatenate<Publishers.Sequence<S, Failure>, Self>
    where S.Element == Output {
        Publishers.Concatenate(prefix: Publishers.Sequence(sequence: elements), suffix: self)
    }

    /// Sends another publisher's values first and, once it finishes, this publisher's.
    public func prepend<P: Publisher>(_ publisher: P) -> Publishers.Concatenate<P, Self>
    where P.Failure == Failure, P.Output == Output {
        Publishers.Concatenate(prefix: publisher, suffix: self)
    }

    /// Sends this publisher's values, then `elements` once it finishes.
    public func append(_ elements: Output...) -> Publishers.Concatenate<Self, Publishers.Sequence<[Output], Failure>> {
        append(elements)
    }

    /// Sends this publisher's values, then the elements of a sequence once it finishes.
    public func append<S: Sequence>(_ elements: S) -> Publishers.Concatenate<Self, Publishers.Sequence<S, Failure>>
    where S.Element == Output {
        Publishers.Concatenate(prefix: self, suffix: Publishers.Sequence(sequence: elements))
    }

    /// Sends this publisher's values and, once it finishes, another publisher's.
    public func append<P: Publisher>(_ publisher: P) -> Publishers.Concatenate<Self, P>
    where P.Failure == Failure, P.Output == Output {
        Publishers.Concatenate(prefix: self, suffix: publisher)
    }
}
