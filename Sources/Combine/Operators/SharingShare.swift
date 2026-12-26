// Publishers.Share and share(): one upstream subscription shared by every subscriber, started by the first.

extension Publishers {
    /// A publisher that shares one subscription to the upstream among all its subscribers.
    ///
    /// The first subscriber connects it: the upstream is subscribed to and every value is requested, then sent to
    /// the subscribers through a `PassthroughSubject`, so a subscriber without demand at that moment misses the
    /// value. When the last subscriber cancels, the upstream subscription is cancelled too, and the next subscriber
    /// connects again. Once the upstream has completed, later subscribers get the completion straight away.
    /// It's a class: copies of a reference share the same subscription, and two shares are equal only if they're
    /// the same instance.
    public final class Share<Upstream: Publisher>: Publisher, Equatable {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream

        private let lock = CombineLock()
        private let subject = PassthroughSubject<Output, Failure>()
        private var connection: AnyCancellable?
        /// Whether the upstream is being (or has been) subscribed to for the current connection.
        private var isConnected = false
        /// Bumped on every disconnect, so a connection still being made notices it's no longer wanted.
        private var generation = 0
        private var subscriberCount = 0
        private var isComplete = false

        public init(upstream: Upstream) { self.upstream = upstream }

        public static func == (lhs: Share, rhs: Share) -> Bool { lhs === rhs }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let member = ShareMember(downstream: subscriber, parent: self)
            let connectGeneration: Int? = lock.withLock {
                subscriberCount += 1
                guard !isConnected, !isComplete else { return nil }
                isConnected = true
                return generation
            }
            subject.subscribe(member)
            guard let connectGeneration else { return }
            let made = upstream.subscribe(subject)
            let keep: Bool = lock.withLock {
                guard generation == connectGeneration, isConnected else { return false }
                connection = made
                return true
            }
            if !keep { made.cancel() }
        }

        /// A subscriber left (cancelled or completed).
        fileprivate func memberLeft(completed: Bool) {
            let toCancel: AnyCancellable? = lock.withLock {
                subscriberCount -= 1
                if completed { isComplete = true }
                guard subscriberCount == 0, isConnected, !isComplete else { return nil }
                isConnected = false
                generation += 1
                defer { connection = nil }
                return connection
            }
            toCancel?.cancel()
        }
    }
}

/// One subscriber of a `Share`: sits between the subject and the subscriber to tell the share when it leaves.
private final class ShareMember<Upstream: Publisher, Downstream: Subscriber>: Subscriber, Subscription,
    CustomStringConvertible
where Downstream.Input == Upstream.Output, Downstream.Failure == Upstream.Failure {
    typealias Input = Upstream.Output
    typealias Failure = Upstream.Failure

    private let lock = CombineLock()
    private let downstream: Downstream
    private var parent: Publishers.Share<Upstream>?
    private var subscription: Subscription?

    init(downstream: Downstream, parent: Publishers.Share<Upstream>) {
        self.downstream = downstream
        self.parent = parent
    }

    var description: String { "Share" }

    func receive(subscription: Subscription) {
        let accepted: Bool = lock.withLock {
            guard parent != nil, self.subscription == nil else { return false }
            self.subscription = subscription
            return true
        }
        guard accepted else {
            subscription.cancel()
            return
        }
        downstream.receive(subscription: self)
    }

    func receive(_ input: Input) -> Subscribers.Demand { downstream.receive(input) }

    func receive(completion: Subscribers.Completion<Failure>) {
        let parent: Publishers.Share<Upstream>? = lock.withLock {
            subscription = nil
            defer { self.parent = nil }
            return self.parent
        }
        guard let parent else { return }
        downstream.receive(completion: completion)
        parent.memberLeft(completed: true)
    }

    func request(_ demand: Subscribers.Demand) {
        lock.withLock { subscription }?.request(demand)
    }

    func cancel() {
        let (subscription, parent): (Subscription?, Publishers.Share<Upstream>?) = lock.withLock {
            defer {
                self.subscription = nil
                self.parent = nil
            }
            return (self.subscription, self.parent)
        }
        subscription?.cancel()
        parent?.memberLeft(completed: false)
    }
}

extension Publisher {
    /// Shares one subscription to this publisher among all subscribers, started by the first and stopped when the
    /// last one cancels.
    public func share() -> Publishers.Share<Self> { Publishers.Share(upstream: self) }
}
