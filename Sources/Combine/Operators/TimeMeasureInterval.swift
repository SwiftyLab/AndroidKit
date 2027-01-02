// measureInterval(using:options:): replaces each value with the time since the previous one.

extension Publishers {
    /// A publisher that sends, for each upstream value, the time on a scheduler's clock since the previous value
    /// (or, for the first, since the subscription began). Demand passes straight through.
    public struct MeasureInterval<Upstream: Publisher, Context: Scheduler>: Publisher {
        public typealias Output = Context.SchedulerTimeType.Stride
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let scheduler: Context

        public init(upstream: Upstream, scheduler: Context) {
            self.upstream = upstream
            self.scheduler = scheduler
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Inner(downstream: subscriber, scheduler: scheduler))
        }
    }
}

extension Publishers.MeasureInterval {
    private final class Inner<Downstream: Subscriber>: OperatorSubscription<Upstream.Output, Upstream.Failure, Downstream>
    where Downstream.Input == Output, Downstream.Failure == Failure {
        private let scheduler: Context
        private var last: Context.SchedulerTimeType?

        init(downstream: Downstream, scheduler: Context) {
            self.scheduler = scheduler
            super.init(downstream: downstream)
        }

        override var description: String { "MeasureInterval" }

        override func didSubscribe() {
            let now = scheduler.now
            lock.withLock { last = now }
            super.didSubscribe()
        }

        override func receiveUpstream(_ input: Upstream.Output) -> Subscribers.Demand {
            let now = scheduler.now
            let elapsed: Context.SchedulerTimeType.Stride = lock.withLock {
                defer { last = now }
                return (last ?? now).distance(to: now)
            }
            return downstream.receive(elapsed)
        }

        override func receiveUpstream(completion: Subscribers.Completion<Upstream.Failure>) {
            forward(completion)
        }
    }
}

extension Publisher {
    /// Replaces each value with the time since the previous one (the first, with the time since subscribing), as
    /// measured by `scheduler`'s clock. `options` is accepted for symmetry with iOS and not used.
    public func measureInterval<S: Scheduler>(
        using scheduler: S,
        options: S.SchedulerOptions? = nil
    ) -> Publishers.MeasureInterval<Self, S> {
        Publishers.MeasureInterval(upstream: self, scheduler: scheduler)
    }
}
