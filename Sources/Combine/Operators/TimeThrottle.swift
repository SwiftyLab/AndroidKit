// throttle(for:scheduler:latest:): publishes at most one value per interval.

extension Publishers {
    /// A publisher that sends at most one value per `interval`: the first value straight away (on the scheduler),
    /// then, for each later window, either the first or the latest value that arrived in it.
    ///
    /// It asks upstream for unlimited values and keeps downstream's demand separately. A value that would open a
    /// window while downstream has no demand is dropped. Windows are measured from the last value actually sent.
    /// When upstream completes, a value already waiting for its window is still sent, followed by the completion.
    public struct Throttle<Upstream: Publisher, Context: Scheduler>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        /// The shortest time between two values sent downstream.
        public let interval: Context.SchedulerTimeType.Stride
        public let scheduler: Context
        /// Whether a window publishes its latest value (true) or its first (false).
        public let latest: Bool

        public init(upstream: Upstream, interval: Context.SchedulerTimeType.Stride, scheduler: Context, latest: Bool) {
            self.upstream = upstream
            self.interval = interval
            self.scheduler = scheduler
            self.latest = latest
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Inner(downstream: subscriber, interval: interval, scheduler: scheduler, latest: latest))
        }
    }
}

extension Publishers.Throttle {
    private final class Inner<Downstream: Subscriber>: Subscriber, Subscription, CustomStringConvertible
    where Downstream.Input == Output, Downstream.Failure == Failure {
        private enum State {
            case awaitingSubscription
            case subscribed(Subscription)
            /// Upstream completed; the completion is waiting to go out.
            case completing(Subscribers.Completion<Failure>)
            case terminal
        }

        private let lock = CombineLock()
        private let deliveryLock = CombineRecursiveLock()
        private var state = State.awaitingSubscription
        private var demand = DemandCounter()
        private var pendingValue: Output?
        /// Whether an emission (of a value, the completion or both) is waiting in the scheduler.
        private var isEmissionScheduled = false
        private var lastEmission: Context.SchedulerTimeType?

        private let downstream: Downstream
        private let interval: Context.SchedulerTimeType.Stride
        private let scheduler: Context
        private let latest: Bool

        init(downstream: Downstream, interval: Context.SchedulerTimeType.Stride, scheduler: Context, latest: Bool) {
            self.downstream = downstream
            self.interval = interval
            self.scheduler = scheduler
            self.latest = latest
        }

        var description: String { "Throttle" }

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
            subscription.request(.unlimited)
        }

        func receive(_ input: Output) -> Subscribers.Demand {
            let now = scheduler.now
            lock.lock()
            guard case .subscribed = state else {
                lock.unlock()
                return .none
            }
            if isEmissionScheduled {
                // The window's emission already holds one demand; only which value it sends can change.
                if latest { pendingValue = input }
                lock.unlock()
                return .none
            }
            guard demand.consumeOne() else {
                lock.unlock()
                return .none
            }
            pendingValue = input
            isEmissionScheduled = true
            let windowEnd = lastEmission.map { $0.advanced(by: interval) }
            lock.unlock()

            if let windowEnd, now < windowEnd {
                scheduler.schedule(after: windowEnd, tolerance: scheduler.minimumTolerance, options: nil) {
                    self.emit()
                }
            } else {
                scheduler.schedule(options: nil) { self.emit() }
            }
            return .none
        }

        func receive(completion: Subscribers.Completion<Failure>) {
            lock.lock()
            guard case .subscribed = state else {
                lock.unlock()
                return
            }
            state = .completing(completion)
            let alreadyScheduled = isEmissionScheduled
            isEmissionScheduled = true
            lock.unlock()
            // A waiting value goes out first, with the completion right after it.
            if !alreadyScheduled {
                scheduler.schedule(options: nil) { self.emit() }
            }
        }

        private func emit() {
            let now = scheduler.now
            deliveryLock.lock()
            defer { deliveryLock.unlock() }
            lock.lock()
            var completion: Subscribers.Completion<Failure>?
            switch state {
            case .subscribed:
                break
            case .completing(let pending):
                completion = pending
                state = .terminal
            case .awaitingSubscription, .terminal:
                lock.unlock()
                return
            }
            let value = pendingValue
            pendingValue = nil
            isEmissionScheduled = false
            if value != nil { lastEmission = now }
            lock.unlock()

            if let value {
                let more = downstream.receive(value)
                if more > 0 { lock.withLock { demand.add(more) } }
            }
            if let completion {
                downstream.receive(completion: completion)
            }
        }

        func request(_ more: Subscribers.Demand) {
            guard more > 0 else { return }
            lock.withLock { demand.add(more) }
        }

        func cancel() {
            let upstream: Subscription? = lock.withLock {
                defer {
                    state = .terminal
                    pendingValue = nil
                }
                if case .subscribed(let upstream) = state { return upstream }
                return nil
            }
            upstream?.cancel()
        }
    }
}

extension Publisher {
    /// Publishes at most one value every `interval`, on `scheduler`. The first value goes out straight away; after
    /// that, each window publishes its latest value if `latest` is true, or its first otherwise.
    public func throttle<S: Scheduler>(
        for interval: S.SchedulerTimeType.Stride,
        scheduler: S,
        latest: Bool
    ) -> Publishers.Throttle<Self, S> {
        Publishers.Throttle(upstream: self, interval: interval, scheduler: scheduler, latest: latest)
    }
}
