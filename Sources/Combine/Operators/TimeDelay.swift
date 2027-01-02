// delay(for:tolerance:scheduler:options:): shifts a publisher's values and completion later in time.

extension Publishers {
    /// A publisher that delivers each upstream value, and the completion, a fixed time after it arrives, on a
    /// scheduler. The subscription isn't delayed.
    public struct Delay<Upstream: Publisher, Context: Scheduler>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        /// How long each value and the completion are held back.
        public let interval: Context.SchedulerTimeType.Stride
        public let tolerance: Context.SchedulerTimeType.Stride
        public let scheduler: Context
        public let options: Context.SchedulerOptions?

        public init(
            upstream: Upstream,
            interval: Context.SchedulerTimeType.Stride,
            tolerance: Context.SchedulerTimeType.Stride,
            scheduler: Context,
            options: Context.SchedulerOptions? = nil
        ) {
            self.upstream = upstream
            self.interval = interval
            self.tolerance = tolerance
            self.scheduler = scheduler
            self.options = options
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let scheduler = scheduler
            let interval = interval
            let tolerance = tolerance
            let options = options
            upstream.subscribe(
                ScheduledDeliverySubscription(downstream: subscriber, name: "Delay") { delivery in
                    scheduler.schedule(
                        after: scheduler.now.advanced(by: interval),
                        tolerance: tolerance,
                        options: options,
                        delivery
                    )
                }
            )
        }
    }
}

extension Publisher {
    /// Delivers each value, and the completion (finished or failed), `interval` after it arrives, on
    /// `scheduler`. `tolerance` defaults to the scheduler's minimum tolerance.
    public func delay<S: Scheduler>(
        for interval: S.SchedulerTimeType.Stride,
        tolerance: S.SchedulerTimeType.Stride? = nil,
        scheduler: S,
        options: S.SchedulerOptions? = nil
    ) -> Publishers.Delay<Self, S> {
        Publishers.Delay(
            upstream: self,
            interval: interval,
            tolerance: tolerance ?? scheduler.minimumTolerance,
            scheduler: scheduler,
            options: options
        )
    }
}
