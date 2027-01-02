// Publishers.SwitchToLatest and switchToLatest(): for a publisher of publishers, sends the values of only the most
// recent one.

extension Publishers {
    /// A publisher that, given a publisher of publishers, subscribes to each new inner publisher as it arrives,
    /// cancelling the previous one, and sends only the current inner publisher's values.
    ///
    /// Every value is requested from the upstream; the downstream's outstanding demand is passed to whichever inner
    /// publisher is current. The stream finishes once the upstream and the current inner publisher have both
    /// finished, and fails as soon as either fails.
    public struct SwitchToLatest<P: Publisher, Upstream: Publisher>: Publisher
    where Upstream.Output == P, P.Failure == Upstream.Failure {
        public typealias Output = P.Output
        public typealias Failure = P.Failure

        public let upstream: Upstream

        public init(upstream: Upstream) { self.upstream = upstream }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(SwitchToLatestSubscription<Upstream, S>(downstream: subscriber))
        }
    }
}

/// The upstream subscriber and downstream subscription of `switchToLatest`.
final class SwitchToLatestSubscription<Upstream: Publisher, Downstream: Subscriber>: DrainingSubscription<Downstream>,
    Subscriber
where
    Upstream.Output: Publisher, Upstream.Output.Failure == Upstream.Failure,
    Downstream.Input == Upstream.Output.Output, Downstream.Failure == Upstream.Failure
{
    typealias Input = Upstream.Output
    typealias Failure = Upstream.Failure
    typealias Inner = Upstream.Output

    private var upstream: Subscription?
    private var hasUpstreamSubscription = false
    private var upstreamFinished = false
    /// Identifies the current inner publisher; events from older ones are ignored.
    private var currentID = 0
    private var current: Subscription?
    private var currentSubscriber: InnerSubscriber<Inner.Output, Failure>?
    private var hasActiveInner = false
    /// Values from the current inner publisher waiting to be delivered (only while another thread is delivering).
    private var ready = FIFOBuffer<Inner.Output>()
    private var failure: Failure?

    override var description: String { "SwitchToLatest" }

    // MARK: Upstream

    func receive(subscription: Subscription) {
        lock.lock()
        guard !isTerminal, !hasUpstreamSubscription else {
            lock.unlock()
            subscription.cancel()
            return
        }
        hasUpstreamSubscription = true
        upstream = subscription
        lock.unlock()
        start()
        lock.withLock { self.upstream }?.request(.unlimited)
    }

    func receive(_ input: Inner) -> Subscribers.Demand {
        lock.lock()
        guard !isTerminal, !upstreamFinished else {
            lock.unlock()
            return .none
        }
        currentID += 1
        let id = currentID
        let previous = current
        let previousSubscriber = currentSubscriber
        current = nil
        hasActiveInner = true
        let subscriber = InnerSubscriber<Inner.Output, Failure>(
            description,
            receiveSubscription: { [self] in innerSubscribed($0, id: id) },
            receiveValue: { [self] in innerSent($0, id: id) },
            receiveCompletion: { [self] in innerCompleted($0, id: id) }
        )
        currentSubscriber = subscriber
        lock.unlock()

        previousSubscriber?.detach()
        previous?.cancel()
        input.subscribe(subscriber)
        return .none
    }

    func receive(completion: Subscribers.Completion<Failure>) {
        lock.lock()
        guard !isTerminal, !upstreamFinished else {
            lock.unlock()
            return
        }
        upstreamFinished = true
        upstream = nil
        if case .failure(let error) = completion, failure == nil { failure = error }
        lock.unlock()
        drain()
    }

    // MARK: Inner publishers

    private func innerSubscribed(_ subscription: Subscription, id: Int) {
        lock.lock()
        guard !isTerminal, id == currentID, hasActiveInner, current == nil else {
            lock.unlock()
            subscription.cancel()
            return
        }
        current = subscription
        // Values already waiting will use up part of the demand.
        let outstanding = demand.demand - ready.count
        lock.unlock()
        if outstanding > 0 { subscription.request(outstanding) }
    }

    private func innerSent(_ value: Inner.Output, id: Int) -> Subscribers.Demand {
        lock.lock()
        guard !isTerminal, id == currentID, hasActiveInner else {
            lock.unlock()
            return .none
        }
        ready.append(value)
        lock.unlock()
        drain()
        return .none
    }

    private func innerCompleted(_ completion: Subscribers.Completion<Failure>, id: Int) {
        lock.lock()
        guard !isTerminal, id == currentID, hasActiveInner else {
            lock.unlock()
            return
        }
        hasActiveInner = false
        current = nil
        currentSubscriber = nil
        if case .failure(let error) = completion, failure == nil { failure = error }
        lock.unlock()
        drain()
    }

    // MARK: DrainingSubscription

    override func nextAction() -> Action? {
        if let failure { return .completion(.failure(failure)) }
        if demand.canSend, let value = ready.popFirst() { return .value(value, tag: 0) }
        if upstreamFinished, !hasActiveInner, ready.isEmpty { return .completion(.finished) }
        return nil
    }

    override func takeUpstreams() -> [Subscription] {
        defer {
            upstream = nil
            current = nil
        }
        return [upstream, current].compactMap { $0 }
    }

    override func demandAdded(_ demand: Subscribers.Demand) {
        lock.withLock { isTerminal ? nil : current }?.request(demand)
    }

    override func didTerminate() {
        let subscriber: InnerSubscriber<Inner.Output, Failure>? = lock.withLock {
            ready.removeAll()
            defer { currentSubscriber = nil }
            return currentSubscriber
        }
        subscriber?.detach()
    }
}

extension Publisher where Output: Publisher, Output.Failure == Failure {
    /// For a publisher of publishers: sends the values of the most recent inner publisher, cancelling the previous
    /// one each time a new one arrives.
    public func switchToLatest() -> Publishers.SwitchToLatest<Output, Self> {
        Publishers.SwitchToLatest(upstream: self)
    }
}

extension Publisher where Output: Publisher, Failure == Never {
    /// `switchToLatest()` for a publisher that can't fail of publishers that can.
    public func switchToLatest() -> Publishers.SwitchToLatest<Output, Publishers.SetFailureType<Self, Output.Failure>> {
        Publishers.SwitchToLatest(upstream: Publishers.SetFailureType(upstream: self))
    }

    /// `switchToLatest()` where neither this publisher nor its inner publishers can fail.
    public func switchToLatest() -> Publishers.SwitchToLatest<Output, Self> where Output.Failure == Never {
        Publishers.SwitchToLatest(upstream: self)
    }
}

extension Publisher where Output: Publisher, Output.Failure == Never {
    /// `switchToLatest()` for a publisher that can fail of publishers that can't.
    public func switchToLatest()
        -> Publishers.SwitchToLatest<
            Publishers.SetFailureType<Output, Failure>, Publishers.Map<Self, Publishers.SetFailureType<Output, Failure>>
        >
    {
        Publishers.SwitchToLatest(upstream: Publishers.Map(upstream: self) { Publishers.SetFailureType(upstream: $0) })
    }
}
