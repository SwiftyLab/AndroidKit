// autoconnect(): connects a connectable publisher when the first subscriber arrives.

extension Publishers {
    /// A publisher that connects its connectable upstream as soon as something subscribes, and cancels the
    /// connection once every subscriber has cancelled or received a completion. A later subscriber connects again.
    public final class Autoconnect<Upstream: ConnectablePublisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public final let upstream: Upstream

        private let lock = CombineLock()
        private var connection: Cancellable?
        private var isConnecting = false
        private var subscriberCount = 0

        public init(upstream: Upstream) {
            self.upstream = upstream
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let shouldConnect: Bool = lock.withLock {
                subscriberCount += 1
                guard connection == nil, !isConnecting else { return false }
                isConnecting = true
                return true
            }
            upstream.subscribe(Inner(downstream: subscriber, parent: self))
            guard shouldConnect else { return }
            let newConnection = upstream.connect()
            let unused: Bool = lock.withLock {
                isConnecting = false
                guard subscriberCount > 0 else { return true }
                connection = newConnection
                return false
            }
            if unused { newConnection.cancel() }
        }

        /// One subscriber is done; the last one out disconnects.
        fileprivate func subscriberEnded() {
            let toCancel: Cancellable? = lock.withLock {
                subscriberCount -= 1
                guard subscriberCount == 0 else { return nil }
                defer { connection = nil }
                return connection
            }
            toCancel?.cancel()
        }
    }
}

extension Publishers.Autoconnect {
    private final class Inner<Downstream: Subscriber>: OperatorSubscription<Output, Failure, Downstream>
    where Downstream.Input == Output, Downstream.Failure == Failure {
        private let parent: Publishers.Autoconnect<Upstream>

        init(downstream: Downstream, parent: Publishers.Autoconnect<Upstream>) {
            self.parent = parent
            super.init(downstream: downstream)
        }

        override var description: String { "Autoconnect" }

        override func receiveUpstream(_ input: Output) -> Subscribers.Demand {
            downstream.receive(input)
        }

        override func receiveUpstream(completion: Subscribers.Completion<Failure>) {
            forward(completion)
        }

        override func didTerminate() {
            parent.subscriberEnded()
        }
    }
}

extension ConnectablePublisher {
    /// Connects automatically when the first subscriber arrives, and disconnects when the last one leaves.
    public func autoconnect() -> Publishers.Autoconnect<Self> {
        Publishers.Autoconnect(upstream: self)
    }
}
