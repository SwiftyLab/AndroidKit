// PassthroughSubject: a subject that broadcasts values to its current subscribers and keeps none.

/// A subject that sends each value to the subscribers it has at that moment. A subscriber with no demand left
/// misses the value; nothing is buffered. After a completion, new subscribers get the completion straight away.
public final class PassthroughSubject<Output, Failure: Error>: Subject {
    private let lock = CombineLock()
    private var list = ConduitList<Output, Failure>()
    private var upstreams: [Subscription] = []

    public init() {}

    public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
        // The conduit holds the subject until it's cancelled or finished, so a live subscription keeps it alive.
        let conduit = BroadcastConduit(subscriber) { self.remove($0) }
        var completion: Subscribers.Completion<Failure>?
        conduit.attach {
            lock.withLock {
                completion = list.completion
                if completion == nil { list.append(conduit) }
            }
            return completion == nil
        }
        if let completion { subscriber.receiveImmediateCompletion(completion) }
    }

    public func send(_ value: Output) {
        let conduits: [BroadcastConduit<Output, Failure>] = lock.withLock { list.isActive ? list.conduits : [] }
        for conduit in conduits { conduit.offer(value) }
    }

    public func send(completion: Subscribers.Completion<Failure>) {
        let finished: [BroadcastConduit<Output, Failure>]? = lock.withLock {
            defer { upstreams = [] }
            return list.complete(completion)
        }
        for conduit in finished ?? [] { conduit.finish(completion) }
    }

    /// Requests every value from the upstream feeding this subject, and keeps the subscription until completion.
    public func send(subscription: Subscription) {
        let accepted: Bool = lock.withLock {
            guard list.isActive else { return false }
            upstreams.append(subscription)
            return true
        }
        if accepted { subscription.request(.unlimited) } else { subscription.cancel() }
    }

    private func remove(_ conduit: BroadcastConduit<Output, Failure>) {
        lock.withLock { list.remove(conduit) }
    }
}
