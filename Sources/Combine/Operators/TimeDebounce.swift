// debounce(for:scheduler:options:): publishes a value only once the upstream has been quiet for a while.

extension Publishers {
    /// A publisher that waits until no new value has arrived for `dueTime`, then publishes the latest one.
    ///
    /// It asks upstream for unlimited values and keeps downstream's demand separately: a value whose quiet period
    /// ends while downstream has no demand is dropped. Each value's deadline is `scheduler.now + dueTime`,
    /// scheduled through the scheduler's cancellable (repeating) `schedule` and cancelled as soon as it fires, when
    /// a newer value replaces it, or when the subscription ends. When upstream completes, a value still waiting
    /// is dropped and the completion is delivered through the scheduler.
    public struct Debounce<Upstream: Publisher, Context: Scheduler>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        /// How long the upstream must be quiet before the latest value is published.
        public let dueTime: Context.SchedulerTimeType.Stride
        public let scheduler: Context
        public let options: Context.SchedulerOptions?

        public init(
            upstream: Upstream,
            dueTime: Context.SchedulerTimeType.Stride,
            scheduler: Context,
            options: Context.SchedulerOptions?
        ) {
            self.upstream = upstream
            self.dueTime = dueTime
            self.scheduler = scheduler
            self.options = options
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Inner(downstream: subscriber, dueTime: dueTime, scheduler: scheduler, options: options))
        }
    }
}

extension Publishers.Debounce {
    private final class Inner<Downstream: Subscriber>: Subscriber, Subscription, CustomStringConvertible
    where Downstream.Input == Output, Downstream.Failure == Failure {
        private enum State {
            case awaitingSubscription
            case subscribed(Subscription)
            case completing
            case terminal
        }

        private let lock = CombineLock()
        private let deliveryLock = CombineRecursiveLock()
        private var state = State.awaitingSubscription
        private var demand = DemandCounter()
        /// Counts values, so a deadline that fires late for a replaced value does nothing.
        private var generation = 0
        private var pendingValue: Output?
        private var pendingDeadline: ScheduledOnce?

        private let downstream: Downstream
        private let dueTime: Context.SchedulerTimeType.Stride
        private let scheduler: Context
        private let options: Context.SchedulerOptions?

        init(downstream: Downstream, dueTime: Context.SchedulerTimeType.Stride, scheduler: Context, options: Context.SchedulerOptions?) {
            self.downstream = downstream
            self.dueTime = dueTime
            self.scheduler = scheduler
            self.options = options
        }

        var description: String { "Debounce" }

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
            lock.lock()
            guard case .subscribed = state else {
                lock.unlock()
                return .none
            }
            generation += 1
            let current = generation
            pendingValue = input
            let replaced = pendingDeadline
            pendingDeadline = nil
            lock.unlock()
            replaced?.cancel()

            let deadline = ScheduledOnce.schedule(
                on: scheduler,
                after: scheduler.now.advanced(by: dueTime),
                interval: dueTime,
                tolerance: scheduler.minimumTolerance,
                options: options
            ) { [weak self] in
                self?.deadlinePassed(for: current)
            }
            let keep: Bool = lock.withLock {
                guard case .subscribed = state, generation == current, pendingValue != nil else { return false }
                pendingDeadline = deadline
                return true
            }
            if !keep { deadline.cancel() }
            return .none
        }

        private func deadlinePassed(for valueGeneration: Int) {
            lock.lock()
            guard case .subscribed = state, generation == valueGeneration, let value = pendingValue else {
                lock.unlock()
                return
            }
            pendingValue = nil
            pendingDeadline = nil
            guard demand.consumeOne() else {
                lock.unlock()
                return
            }
            lock.unlock()
            deliveryLock.withLock {
                let more = downstream.receive(value)
                guard more > 0 else { return }
                lock.withLock { demand.add(more) }
            }
        }

        func receive(completion: Subscribers.Completion<Failure>) {
            lock.lock()
            guard case .subscribed = state else {
                lock.unlock()
                return
            }
            state = .completing
            let deadline = takePending()
            lock.unlock()
            deadline?.cancel()
            scheduler.schedule(options: options) {
                let isCompleting: Bool = self.lock.withLock {
                    guard case .completing = self.state else { return false }
                    self.state = .terminal
                    return true
                }
                guard isCompleting else { return }
                self.deliveryLock.withLock { self.downstream.receive(completion: completion) }
            }
        }

        func request(_ more: Subscribers.Demand) {
            guard more > 0 else { return }
            lock.withLock { demand.add(more) }
        }

        func cancel() {
            lock.lock()
            var upstream: Subscription?
            if case .subscribed(let subscription) = state { upstream = subscription }
            state = .terminal
            let deadline = takePending()
            lock.unlock()
            deadline?.cancel()
            upstream?.cancel()
        }

        /// Forgets the waiting value and returns its deadline to cancel. Call holding the lock.
        private func takePending() -> ScheduledOnce? {
            pendingValue = nil
            defer { pendingDeadline = nil }
            return pendingDeadline
        }
    }
}

extension Publisher {
    /// Publishes a value only once `dueTime` has passed without another value arriving, on `scheduler`:
    /// a burst of values becomes its last one, sent `dueTime` after the burst ends.
    public func debounce<S: Scheduler>(
        for dueTime: S.SchedulerTimeType.Stride,
        scheduler: S,
        options: S.SchedulerOptions? = nil
    ) -> Publishers.Debounce<Self, S> {
        Publishers.Debounce(upstream: self, dueTime: dueTime, scheduler: scheduler, options: options)
    }
}
