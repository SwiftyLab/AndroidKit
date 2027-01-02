// receive(on:options:): delivers a publisher's values and completion through a scheduler.

extension Publishers {
    /// A publisher that delivers its upstream's values and completion downstream through a scheduler, for example
    /// to move them onto the main queue. The subscription and requests aren't scheduled.
    public struct ReceiveOn<Upstream: Publisher, Context: Scheduler>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let scheduler: Context
        public let options: Context.SchedulerOptions?

        public init(upstream: Upstream, scheduler: Context, options: Context.SchedulerOptions?) {
            self.upstream = upstream
            self.scheduler = scheduler
            self.options = options
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let scheduler = scheduler
            let options = options
            upstream.subscribe(
                ScheduledDeliverySubscription(downstream: subscriber, name: "ReceiveOn") { delivery in
                    scheduler.schedule(options: options, delivery)
                }
            )
        }
    }
}

extension Publisher {
    /// Delivers values and the completion through `scheduler`, so downstream runs where the scheduler runs its
    /// work. Downstream's demand still reaches upstream directly.
    public func receive<S: Scheduler>(
        on scheduler: S,
        options: S.SchedulerOptions? = nil
    ) -> Publishers.ReceiveOn<Self, S> {
        Publishers.ReceiveOn(upstream: self, scheduler: scheduler, options: options)
    }
}
