// The shared subscription behind catch, tryCatch and retry: one downstream subscription that moves from one
// upstream publisher to the next when the current one fails, carrying the outstanding demand across.

/// A downstream subscription fed by a series of upstream publishers ("legs"), one at a time.
///
/// Call `subscribe(to:onFailure:)` for the first leg. When a leg finishes, the subscriber finishes. When it fails,
/// `onFailure` runs (outside any lock) and either subscribes the next leg or ends the stream with `fail(_:)`. The
/// subscriber receives this object as its subscription once the first leg has subscribed; later legs are asked for
/// whatever demand is still outstanding when they subscribe.
final class FallbackSubscription<Downstream: Subscriber>: Subscription, CustomStringConvertible {
    let downstream: Downstream
    let description: String

    private let lock = CombineLock()
    private var demand = DemandCounter()
    private var current: Subscription?
    /// Identifies the live leg; events from earlier legs are ignored.
    private var generation = 0
    private var isTerminal = false
    private var sentSubscription = false

    init(downstream: Downstream, name: String) {
        self.downstream = downstream
        self.description = name
    }

    /// Subscribes the next leg. Does nothing once the stream has ended.
    func subscribe<P: Publisher>(to publisher: P, onFailure: @escaping (P.Failure) -> Void)
    where P.Output == Downstream.Input {
        let leg: Int? = lock.withLock {
            guard !isTerminal else { return nil }
            generation += 1
            current = nil
            return generation
        }
        guard let leg else { return }
        publisher.subscribe(Leg<P.Failure>(owner: self, generation: leg, onFailure: onFailure))
    }

    /// Ends the stream with `completion`, unless it has already ended.
    func fail(_ completion: Subscribers.Completion<Downstream.Failure>) {
        let proceed: Bool = lock.withLock {
            guard !isTerminal else { return false }
            isTerminal = true
            current = nil
            return true
        }
        if proceed { downstream.receive(completion: completion) }
    }

    // MARK: Subscription

    func request(_ more: Subscribers.Demand) {
        guard more > 0 else { return }
        let upstream: Subscription? = lock.withLock {
            guard !isTerminal else { return nil }
            demand.add(more)
            return current
        }
        upstream?.request(more)
    }

    func cancel() {
        let upstream: Subscription? = lock.withLock {
            isTerminal = true
            defer { current = nil }
            return current
        }
        upstream?.cancel()
    }

    // MARK: Leg events

    fileprivate func legSubscribed(_ leg: Int, _ subscription: Subscription) {
        lock.lock()
        guard !isTerminal, leg == generation, current == nil else {
            lock.unlock()
            subscription.cancel()
            return
        }
        current = subscription
        let isFirst = !sentSubscription
        sentSubscription = true
        let pending = demand.demand
        lock.unlock()
        if isFirst {
            downstream.receive(subscription: self)
        } else if pending > 0 {
            subscription.request(pending)
        }
    }

    fileprivate func legValue(_ leg: Int, _ value: Downstream.Input) -> Subscribers.Demand {
        let live: Bool = lock.withLock {
            guard !isTerminal, leg == generation else { return false }
            _ = demand.consumeOne()
            return true
        }
        guard live else { return .none }
        let extra = downstream.receive(value)
        lock.withLock {
            if !isTerminal { demand.add(extra) }
        }
        return extra
    }

    fileprivate func legFinished(_ leg: Int) {
        let proceed: Bool = lock.withLock {
            guard !isTerminal, leg == generation else { return false }
            isTerminal = true
            current = nil
            return true
        }
        if proceed { downstream.receive(completion: .finished) }
    }

    /// Returns whether the failure came from the live leg, which is then retired.
    fileprivate func legFailed(_ leg: Int) -> Bool {
        lock.withLock {
            guard !isTerminal, leg == generation else { return false }
            generation += 1
            current = nil
            return true
        }
    }

    /// The subscriber attached to one leg.
    private final class Leg<LegFailure: Error>: Subscriber, CustomStringConvertible {
        typealias Input = Downstream.Input
        typealias Failure = LegFailure

        private let owner: FallbackSubscription
        private let generation: Int
        private let onFailure: (LegFailure) -> Void

        init(owner: FallbackSubscription, generation: Int, onFailure: @escaping (LegFailure) -> Void) {
            self.owner = owner
            self.generation = generation
            self.onFailure = onFailure
        }

        var description: String { owner.description }

        func receive(subscription: Subscription) { owner.legSubscribed(generation, subscription) }

        func receive(_ input: Input) -> Subscribers.Demand { owner.legValue(generation, input) }

        func receive(completion: Subscribers.Completion<LegFailure>) {
            switch completion {
            case .finished:
                owner.legFinished(generation)
            case .failure(let error):
                if owner.legFailed(generation) { onFailure(error) }
            }
        }
    }
}
