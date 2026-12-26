// The shared subscription behind replaceEmpty and replaceError: pass values through, and possibly end the stream
// with one extra value of the operator's own.

/// How a `FinalValueSubscription` ends once upstream completes.
enum FinalValueEnding<Output, Failure: Error> {
    /// Send this completion.
    case complete(Subscribers.Completion<Failure>)
    /// Send this value (once there is demand for it), then `.finished`.
    case send(Output)
}

/// Forwards values and demand unchanged, tracking the outstanding demand, so that when upstream completes it can send
/// one more value as soon as the subscriber allows it.
final class FinalValueSubscription<UpstreamFailure: Error, Downstream: Subscriber>: Subscriber, Subscription,
    CustomStringConvertible
{
    typealias Input = Downstream.Input
    typealias Failure = UpstreamFailure
    typealias Ending = FinalValueEnding<Downstream.Input, Downstream.Failure>

    private enum State {
        case awaitingSubscription
        case subscribed(Subscription)
        /// Upstream has completed; the ending is being decided outside the lock.
        case completing
        case awaitingDemand(Downstream.Input)
        case done
    }

    private let downstream: Downstream
    private let ending: (Subscribers.Completion<UpstreamFailure>, _ sawValue: Bool) -> Ending
    let description: String

    private let lock = CombineLock()
    private var state = State.awaitingSubscription
    private var demand = DemandCounter()
    private var sawValue = false

    /// `ending` decides, from upstream's completion and whether any value came through, how the stream ends.
    init(
        downstream: Downstream,
        name: String,
        ending: @escaping (Subscribers.Completion<UpstreamFailure>, _ sawValue: Bool) -> Ending
    ) {
        self.downstream = downstream
        self.description = name
        self.ending = ending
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
        downstream.receive(subscription: self)
    }

    func receive(_ input: Input) -> Subscribers.Demand {
        let live: Bool = lock.withLock {
            guard case .subscribed = state else { return false }
            sawValue = true
            _ = demand.consumeOne()
            return true
        }
        guard live else { return .none }
        let extra = downstream.receive(input)
        lock.withLock { demand.add(extra) }
        return extra
    }

    func receive(completion: Subscribers.Completion<UpstreamFailure>) {
        let seen: Bool? = lock.withLock {
            guard case .subscribed = state else { return nil }
            state = .completing
            return sawValue
        }
        guard let seen else { return }
        switch ending(completion, seen) {
        case .complete(let completion):
            let live: Bool = lock.withLock {
                guard case .completing = state else { return false }
                state = .done
                return true
            }
            if live { downstream.receive(completion: completion) }
        case .send(let value):
            let sendNow: Bool = lock.withLock {
                guard case .completing = state else { return false }
                guard demand.canSend else {
                    state = .awaitingDemand(value)
                    return false
                }
                state = .done
                return true
            }
            guard sendNow else { return }
            _ = downstream.receive(value)
            downstream.receive(completion: .finished)
        }
    }

    func request(_ more: Subscribers.Demand) {
        guard more > 0 else { return }
        lock.lock()
        demand.add(more)
        switch state {
        case .subscribed(let upstream):
            lock.unlock()
            upstream.request(more)
        case .awaitingDemand(let value):
            state = .done
            lock.unlock()
            _ = downstream.receive(value)
            downstream.receive(completion: .finished)
        case .awaitingSubscription, .completing, .done:
            lock.unlock()
        }
    }

    func cancel() {
        let upstream: Subscription? = lock.withLock {
            defer { state = .done }
            if case .subscribed(let subscription) = state { return subscription }
            return nil
        }
        upstream?.cancel()
    }
}
