// The subscription behind receive(on:) and delay: it hands each value and the completion to a scheduler, which
// delivers them downstream later.

/// One subscriber's link through an operator that delivers values and the completion through a scheduler.
///
/// The subscription itself reaches downstream synchronously. Each value is passed to `enqueue` and, when the
/// scheduler runs it, delivered downstream; the demand downstream returns then goes upstream. Upstream is never
/// given demand from the value call itself. The completion is enqueued the same way, after the values already
/// enqueued. Once downstream cancels, values and a completion still waiting in the scheduler are dropped.
/// Deliveries to downstream are serialized, in case the scheduler runs closures concurrently.
final class ScheduledDeliverySubscription<Input, Failure: Error, Downstream: Subscriber>: Subscriber, Subscription,
    CustomStringConvertible
where Downstream.Input == Input, Downstream.Failure == Failure {
    private enum State {
        case awaitingSubscription
        case subscribed(Subscription)
        /// Upstream completed; the completion is waiting in the scheduler.
        case completing
        case terminal
    }

    private let lock = CombineLock()
    private let deliveryLock = CombineRecursiveLock()
    private var state = State.awaitingSubscription
    private let downstream: Downstream
    private let enqueue: (@escaping () -> Void) -> Void
    let description: String

    /// - Parameter enqueue: Hands a delivery to the scheduler (now, or after the operator's delay).
    init(downstream: Downstream, name: String, enqueue: @escaping (@escaping () -> Void) -> Void) {
        self.downstream = downstream
        self.enqueue = enqueue
        description = name
    }

    func receive(subscription: Subscription) {
        lock.lock()
        guard case .awaitingSubscription = state else {
            lock.unlock()
            subscription.cancel()
            return
        }
        state = .subscribed(subscription)
        lock.unlock()
        deliveryLock.withLock { downstream.receive(subscription: self) }
    }

    func receive(_ input: Input) -> Subscribers.Demand {
        lock.lock()
        guard case .subscribed = state else {
            lock.unlock()
            return .none
        }
        lock.unlock()
        enqueue { self.deliver(input) }
        return .none
    }

    func receive(completion: Subscribers.Completion<Failure>) {
        lock.lock()
        guard case .subscribed = state else {
            lock.unlock()
            return
        }
        state = .completing
        lock.unlock()
        enqueue { self.deliver(completion) }
    }

    func request(_ demand: Subscribers.Demand) {
        guard demand > 0 else { return }
        let upstream: Subscription? = lock.withLock {
            if case .subscribed(let upstream) = state { return upstream }
            return nil
        }
        upstream?.request(demand)
    }

    func cancel() {
        let upstream: Subscription? = lock.withLock {
            defer { state = .terminal }
            if case .subscribed(let upstream) = state { return upstream }
            return nil
        }
        upstream?.cancel()
    }

    private var isDelivering: Bool {
        lock.withLock {
            switch state {
            case .subscribed, .completing: return true
            case .awaitingSubscription, .terminal: return false
            }
        }
    }

    private func deliver(_ input: Input) {
        deliveryLock.lock()
        defer { deliveryLock.unlock() }
        guard isDelivering else { return }
        let more = downstream.receive(input)
        request(more)
    }

    private func deliver(_ completion: Subscribers.Completion<Failure>) {
        deliveryLock.lock()
        defer { deliveryLock.unlock() }
        let isCompleting: Bool = lock.withLock {
            guard case .completing = state else { return false }
            state = .terminal
            return true
        }
        guard isCompleting else { return }
        downstream.receive(completion: completion)
    }
}
