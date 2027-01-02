// timeout(_:scheduler:options:customError:): ends a publisher that goes quiet for too long.

extension Publishers {
    /// A publisher that ends the stream if its upstream sends nothing for `interval`: it cancels the upstream and
    /// finishes, or fails with `customError()` when one is given.
    ///
    /// The clock starts when the upstream subscription arrives, starts again at downstream's first request, and
    /// again at each value. Values and the upstream's completion are delivered through the scheduler; the demand
    /// downstream returns for a value then goes upstream.
    public struct Timeout<Upstream: Publisher, Context: Scheduler>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        /// The longest the upstream may stay quiet.
        public let interval: Context.SchedulerTimeType.Stride
        public let scheduler: Context
        public let options: Context.SchedulerOptions?
        /// Makes the error to fail with on timeout; nil finishes normally instead.
        public let customError: (() -> Upstream.Failure)?

        public init(
            upstream: Upstream,
            interval: Context.SchedulerTimeType.Stride,
            scheduler: Context,
            options: Context.SchedulerOptions?,
            customError: (() -> Upstream.Failure)?
        ) {
            self.upstream = upstream
            self.interval = interval
            self.scheduler = scheduler
            self.options = options
            self.customError = customError
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Inner(downstream: subscriber, publisher: self))
        }
    }
}

extension Publishers.Timeout {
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
        private var generation = 0
        private var deadline: ScheduledOnce?
        private var hasRequested = false

        private let downstream: Downstream
        private let interval: Context.SchedulerTimeType.Stride
        private let scheduler: Context
        private let options: Context.SchedulerOptions?
        private let customError: (() -> Upstream.Failure)?

        init(downstream: Downstream, publisher: Publishers.Timeout<Upstream, Context>) {
            self.downstream = downstream
            interval = publisher.interval
            scheduler = publisher.scheduler
            options = publisher.options
            customError = publisher.customError
        }

        var description: String { "Timeout" }

        func receive(subscription: Subscription) {
            lock.lock()
            guard case .awaitingSubscription = state else {
                lock.unlock()
                subscription.cancel()
                return
            }
            state = .subscribed(subscription)
            lock.unlock()
            // Start the clock only once downstream has its subscription: a scheduler that runs work at once
            // would otherwise time out and complete before the subscription arrives.
            deliveryLock.withLock { downstream.receive(subscription: self) }
            restartClock()
        }

        func receive(_ input: Output) -> Subscribers.Demand {
            guard isSubscribed else { return .none }
            restartClock()
            scheduler.schedule(options: options) {
                self.deliveryLock.lock()
                defer { self.deliveryLock.unlock() }
                guard self.isDelivering else { return }
                let more = self.downstream.receive(input)
                self.requestUpstream(more)
            }
            return .none
        }

        func receive(completion: Subscribers.Completion<Failure>) {
            lock.lock()
            guard case .subscribed = state else {
                lock.unlock()
                return
            }
            state = .completing
            let deadline = takeDeadline()
            lock.unlock()
            deadline?.cancel()
            scheduler.schedule(options: options) {
                self.deliveryLock.lock()
                defer { self.deliveryLock.unlock() }
                let isCompleting: Bool = self.lock.withLock {
                    guard case .completing = self.state else { return false }
                    self.state = .terminal
                    return true
                }
                guard isCompleting else { return }
                self.downstream.receive(completion: completion)
            }
        }

        func request(_ demand: Subscribers.Demand) {
            guard demand > 0 else { return }
            let isFirst: Bool = lock.withLock {
                defer { hasRequested = true }
                return !hasRequested
            }
            if isFirst { restartClock() }
            requestUpstream(demand)
        }

        func cancel() {
            lock.lock()
            var upstream: Subscription?
            if case .subscribed(let subscription) = state { upstream = subscription }
            state = .terminal
            let deadline = takeDeadline()
            lock.unlock()
            deadline?.cancel()
            upstream?.cancel()
        }

        // MARK: Helpers

        private var isSubscribed: Bool {
            lock.withLock {
                if case .subscribed = state { return true }
                return false
            }
        }

        private var isDelivering: Bool {
            lock.withLock {
                switch state {
                case .subscribed, .completing: return true
                case .awaitingSubscription, .terminal: return false
                }
            }
        }

        private func requestUpstream(_ demand: Subscribers.Demand) {
            guard demand > 0 else { return }
            let upstream: Subscription? = lock.withLock {
                if case .subscribed(let upstream) = state { return upstream }
                return nil
            }
            upstream?.request(demand)
        }

        /// Forgets the running deadline and returns it to cancel. Call holding the lock.
        private func takeDeadline() -> ScheduledOnce? {
            generation += 1
            defer { deadline = nil }
            return deadline
        }

        private func restartClock() {
            let (current, previous): (Int, ScheduledOnce?) = lock.withLock {
                let previous = takeDeadline()
                return (generation, previous)
            }
            previous?.cancel()
            let next = ScheduledOnce.schedule(
                on: scheduler,
                after: scheduler.now.advanced(by: interval),
                interval: interval,
                tolerance: scheduler.minimumTolerance,
                options: options
            ) { [weak self] in
                self?.timedOut(generation: current)
            }
            let keep: Bool = lock.withLock {
                guard case .subscribed = state, generation == current else { return false }
                deadline = next
                return true
            }
            if !keep { next.cancel() }
        }

        private func timedOut(generation expected: Int) {
            lock.lock()
            guard case .subscribed(let upstream) = state, generation == expected else {
                lock.unlock()
                return
            }
            state = .terminal
            let deadline = takeDeadline()
            lock.unlock()
            deadline?.cancel()
            upstream.cancel()
            let completion: Subscribers.Completion<Failure> = customError.map { .failure($0()) } ?? .finished
            deliveryLock.withLock { downstream.receive(completion: completion) }
        }
    }
}

extension Publisher {
    /// Ends the stream if no value arrives for `interval`, measured on `scheduler`: the upstream is cancelled and
    /// the stream finishes, or fails with `customError()` if given. Values are delivered through `scheduler`.
    public func timeout<S: Scheduler>(
        _ interval: S.SchedulerTimeType.Stride,
        scheduler: S,
        options: S.SchedulerOptions? = nil,
        customError: (() -> Failure)? = nil
    ) -> Publishers.Timeout<Self, S> {
        Publishers.Timeout(
            upstream: self,
            interval: interval,
            scheduler: scheduler,
            options: options,
            customError: customError
        )
    }
}
