// CurrentValueSubject: a subject that holds a value and hands it to each new subscriber.

/// A subject with a current value. A new subscriber gets the current value as soon as it has demand, then every
/// value sent after that. Setting `value` sends it. A subscriber that runs out of demand gets the latest value
/// once it asks again, rather than every value it missed. After a completion, new subscribers get only the
/// completion, and new values are ignored.
public final class CurrentValueSubject<Output, Failure: Error>: Subject {
    private let lock = CombineLock()
    private var currentValue: Output
    private var list = ConduitList<Output, Failure>()
    private var upstreams: [Subscription] = []

    public init(_ value: Output) {
        currentValue = value
    }

    /// The current value. Setting it sends the new value to the subscribers (unless the subject has completed).
    public var value: Output {
        get { lock.withLock { currentValue } }
        set { send(newValue) }
    }

    public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
        // The conduit holds the subject until it's cancelled or finished, so a live subscription keeps it alive
        // and can still replay the current value when demand arrives later.
        let conduit = BroadcastConduit(
            subscriber,
            currentValue: { self.value },
            onCancel: { self.remove($0) }
        )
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
        let conduits: [BroadcastConduit<Output, Failure>]? = lock.withLock {
            guard list.isActive else { return nil }
            currentValue = value
            return list.conduits
        }
        for conduit in conduits ?? [] { conduit.offer(value) }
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
