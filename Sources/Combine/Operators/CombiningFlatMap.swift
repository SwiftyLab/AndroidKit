// Publishers.FlatMap and flatMap(maxPublishers:_:): turns each value into a publisher and merges what those
// publishers send.

extension Publishers {
    /// A publisher that maps each upstream value to a new publisher and sends the values of all those publishers,
    /// interleaved as they arrive.
    ///
    /// At most `maxPublishers` inner publishers are active at once: that many values are requested from upstream at
    /// the start, and one more each time an inner publisher finishes. Each inner publisher is asked for one value
    /// at a time, which waits until the downstream has demand for it. The stream finishes when the upstream and
    /// every inner publisher have finished, and fails as soon as any of them fails.
    public struct FlatMap<NewPublisher: Publisher, Upstream: Publisher>: Publisher
    where NewPublisher.Failure == Upstream.Failure {
        public typealias Output = NewPublisher.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let maxPublishers: Subscribers.Demand
        public let transform: (Upstream.Output) -> NewPublisher

        public init(
            upstream: Upstream,
            maxPublishers: Subscribers.Demand,
            transform: @escaping (Upstream.Output) -> NewPublisher
        ) {
            self.upstream = upstream
            self.maxPublishers = maxPublishers
            self.transform = transform
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(
                FlatMapSubscription<Upstream, NewPublisher, S>(
                    downstream: subscriber,
                    maxPublishers: maxPublishers,
                    transform: transform
                )
            )
        }
    }
}

/// The upstream subscriber and downstream subscription of `flatMap`.
final class FlatMapSubscription<Upstream: Publisher, NewPublisher: Publisher, Downstream: Subscriber>:
    DrainingSubscription<Downstream>, Subscriber
where
    NewPublisher.Failure == Upstream.Failure, Downstream.Input == NewPublisher.Output,
    Downstream.Failure == Upstream.Failure
{
    typealias Input = Upstream.Output
    typealias Failure = Upstream.Failure

    /// An inner publisher's state: its subscription once it has arrived.
    private struct Inner {
        var subscription: Subscription?
    }

    private let maxPublishers: Subscribers.Demand
    private var transform: ((Upstream.Output) -> NewPublisher)?
    private var upstream: Subscription?
    private var hasUpstreamSubscription = false
    private var upstreamFinished = false
    private var inners: [Int: Inner] = [:]
    private var nextInnerID = 0
    /// Values received from inner publishers and not yet delivered, with the id of the inner that sent each.
    private var ready = FIFOBuffer<(id: Int, value: NewPublisher.Output)>()
    private var failure: Failure?

    init(
        downstream: Downstream,
        maxPublishers: Subscribers.Demand,
        transform: @escaping (Upstream.Output) -> NewPublisher
    ) {
        self.maxPublishers = maxPublishers
        self.transform = transform
        super.init(downstream: downstream)
    }

    override var description: String { "FlatMap" }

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
        if maxPublishers > 0, let upstream = lock.withLock({ self.upstream }) { upstream.request(maxPublishers) }
    }

    func receive(_ input: Upstream.Output) -> Subscribers.Demand {
        lock.lock()
        guard !isTerminal, !upstreamFinished, let transform else {
            lock.unlock()
            return .none
        }
        let id = nextInnerID
        nextInnerID += 1
        inners[id] = Inner()
        lock.unlock()

        let publisher = transform(input)
        publisher.subscribe(
            InnerSubscriber<NewPublisher.Output, Failure>(
                description,
                receiveSubscription: { [self] in innerSubscribed($0, id: id) },
                receiveValue: { [self] in innerSent($0, id: id) },
                receiveCompletion: { [self] in innerCompleted($0, id: id) }
            )
        )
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
        guard !isTerminal, let inner = inners[id], inner.subscription == nil else {
            lock.unlock()
            subscription.cancel()
            return
        }
        inners[id]?.subscription = subscription
        lock.unlock()
        subscription.request(.max(1))
    }

    private func innerSent(_ value: NewPublisher.Output, id: Int) -> Subscribers.Demand {
        lock.lock()
        guard !isTerminal, inners[id] != nil else {
            lock.unlock()
            return .none
        }
        ready.append((id, value))
        lock.unlock()
        drain()
        return .none
    }

    private func innerCompleted(_ completion: Subscribers.Completion<Failure>, id: Int) {
        lock.lock()
        guard !isTerminal, inners.removeValue(forKey: id) != nil else {
            lock.unlock()
            return
        }
        if case .failure(let error) = completion, failure == nil { failure = error }
        let replacement: Subscription? = (failure == nil && maxPublishers != .unlimited) ? upstream : nil
        lock.unlock()
        replacement?.request(.max(1))
        drain()
    }

    // MARK: DrainingSubscription

    override func nextAction() -> Action? {
        if let failure { return .completion(.failure(failure)) }
        if demand.canSend, let next = ready.popFirst() { return .value(next.value, tag: next.id) }
        if upstreamFinished, inners.isEmpty, ready.isEmpty { return .completion(.finished) }
        return nil
    }

    override func takeUpstreams() -> [Subscription] {
        var all = inners.values.compactMap(\.subscription)
        if let upstream { all.append(upstream) }
        upstream = nil
        inners = [:]
        return all
    }

    override func didDeliver(tag id: Int) {
        // Ask the inner publisher that sent the value for its next one.
        let subscription: Subscription? = lock.withLock { isTerminal ? nil : inners[id]?.subscription }
        subscription?.request(.max(1))
    }

    override func didTerminate() {
        lock.withLock {
            transform = nil
            ready.removeAll()
        }
    }
}

extension Publisher {
    /// Maps each value to a publisher and sends the values of all those publishers as they arrive, with at most
    /// `maxPublishers` of them active at once.
    public func flatMap<T, P: Publisher>(
        maxPublishers: Subscribers.Demand = .unlimited,
        _ transform: @escaping (Output) -> P
    ) -> Publishers.FlatMap<P, Self> where T == P.Output, P.Failure == Failure {
        Publishers.FlatMap(upstream: self, maxPublishers: maxPublishers, transform: transform)
    }
}

extension Publisher where Failure == Never {
    /// `flatMap(maxPublishers:_:)` for a publisher that can't fail, mapping to publishers that can.
    public func flatMap<P: Publisher>(
        maxPublishers: Subscribers.Demand = .unlimited,
        _ transform: @escaping (Output) -> P
    ) -> Publishers.FlatMap<P, Publishers.SetFailureType<Self, P.Failure>> {
        Publishers.FlatMap(
            upstream: Publishers.SetFailureType(upstream: self),
            maxPublishers: maxPublishers,
            transform: transform
        )
    }

    /// `flatMap(maxPublishers:_:)` where neither this publisher nor the mapped ones can fail.
    public func flatMap<P: Publisher>(
        maxPublishers: Subscribers.Demand = .unlimited,
        _ transform: @escaping (Output) -> P
    ) -> Publishers.FlatMap<P, Self> where P.Failure == Never {
        Publishers.FlatMap(upstream: self, maxPublishers: maxPublishers, transform: transform)
    }
}

extension Publisher {
    /// `flatMap(maxPublishers:_:)` mapping to publishers that can't fail, while this one can.
    public func flatMap<P: Publisher>(
        maxPublishers: Subscribers.Demand = .unlimited,
        _ transform: @escaping (Output) -> P
    ) -> Publishers.FlatMap<Publishers.SetFailureType<P, Failure>, Self> where P.Failure == Never {
        Publishers.FlatMap(upstream: self, maxPublishers: maxPublishers) {
            Publishers.SetFailureType(upstream: transform($0))
        }
    }
}
