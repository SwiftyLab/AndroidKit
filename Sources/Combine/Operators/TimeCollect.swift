// collect(_:options:): gathers values into arrays by time, or by time or count.

extension Publishers {
    /// How `collect(_:options:)` cuts the stream into arrays.
    public enum TimeGroupingStrategy<Context: Scheduler> {
        /// An array of the values that arrived in each interval, on the scheduler.
        case byTime(Context, Context.SchedulerTimeType.Stride)
        /// As `byTime`, but an array is also sent as soon as it holds `count` values.
        case byTimeOrCount(Context, Context.SchedulerTimeType.Stride, Int)
    }

    /// A publisher that sends arrays of upstream values gathered over intervals of a scheduler's time.
    ///
    /// An interval with no values sends nothing. An interval that ends while downstream has no demand keeps its
    /// values and adds the next interval's to them. When upstream finishes, the values left over are sent as one
    /// last array (if downstream has demand); a failure drops them.
    public struct CollectByTime<Upstream: Publisher, Context: Scheduler>: Publisher {
        public typealias Output = [Upstream.Output]
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let strategy: Publishers.TimeGroupingStrategy<Context>
        public let options: Context.SchedulerOptions?

        public init(upstream: Upstream, strategy: Publishers.TimeGroupingStrategy<Context>, options: Context.SchedulerOptions?) {
            self.upstream = upstream
            self.strategy = strategy
            self.options = options
        }

        public func receive<S: Subscriber>(subscriber: S) where Upstream.Failure == S.Failure, S.Input == [Upstream.Output] {
            upstream.subscribe(CollectByTimeInner(downstream: subscriber, strategy: strategy, options: options))
        }
    }
}

private final class CollectByTimeInner<Input, Context: Scheduler, Downstream: Subscriber>: Subscriber, Subscription,
    CustomStringConvertible
where Downstream.Input == [Input] {
    typealias Failure = Downstream.Failure

    private enum State {
        case awaitingSubscription
        case subscribed(Subscription)
        case terminal
    }

    private let lock = CombineLock()
    private let deliveryLock = CombineRecursiveLock()
    private let downstream: Downstream
    private let scheduler: Context
    private let interval: Context.SchedulerTimeType.Stride
    private let count: Int?
    private let options: Context.SchedulerOptions?
    // Guarded by `lock`.
    private var state = State.awaitingSubscription
    private var buffer: [Input] = []
    private var demand = DemandCounter()
    private var timer: Cancellable?

    init(downstream: Downstream, strategy: Publishers.TimeGroupingStrategy<Context>, options: Context.SchedulerOptions?) {
        self.downstream = downstream
        switch strategy {
        case .byTime(let scheduler, let interval):
            self.scheduler = scheduler
            self.interval = interval
            count = nil
        case .byTimeOrCount(let scheduler, let interval, let count):
            self.scheduler = scheduler
            self.interval = interval
            self.count = Swift.max(count, 1)
        }
        self.options = options
    }

    var description: String { "CollectByTime" }

    func receive(subscription: Subscription) {
        lock.lock()
        guard case .awaitingSubscription = state else {
            lock.unlock()
            subscription.cancel()
            return
        }
        state = .subscribed(subscription)
        lock.unlock()
        let timer = scheduler.schedule(
            after: scheduler.now.advanced(by: interval),
            interval: interval,
            tolerance: scheduler.minimumTolerance,
            options: options
        ) { [weak self] in
            self?.tick()
        }
        let keep: Bool = lock.withLock {
            guard case .subscribed = state else { return false }
            self.timer = timer
            return true
        }
        if !keep { timer.cancel() }
        deliveryLock.withLock { downstream.receive(subscription: self) }
        // By count, upstream is asked for as many values as the arrays downstream wants; by time, for all of them.
        if count == nil { subscription.request(.unlimited) }
    }

    func receive(_ input: Input) -> Subscribers.Demand {
        lock.lock()
        guard case .subscribed = state else {
            lock.unlock()
            return .none
        }
        buffer.append(input)
        guard let count, buffer.count >= count, demand.consumeOne() else {
            lock.unlock()
            return .none
        }
        let full = buffer
        buffer = []
        lock.unlock()
        let more = deliveryLock.withLock { downstream.receive(full) }
        if more > 0 { lock.withLock { demand.add(more) } }
        return more * count
    }

    func receive(completion: Subscribers.Completion<Failure>) {
        lock.lock()
        guard case .subscribed = state else {
            lock.unlock()
            return
        }
        state = .terminal
        let rest = buffer
        buffer = []
        let sendRest = !rest.isEmpty && demand.consumeOne()
        let timer = self.timer
        self.timer = nil
        lock.unlock()
        timer?.cancel()
        deliveryLock.withLock {
            if case .finished = completion, sendRest { _ = downstream.receive(rest) }
            downstream.receive(completion: completion)
        }
    }

    func request(_ more: Subscribers.Demand) {
        guard more > 0 else { return }
        let upstream: Subscription? = lock.withLock {
            demand.add(more)
            if case .subscribed(let subscription) = state { return subscription }
            return nil
        }
        if let count { upstream?.request(more * count) }
    }

    func cancel() {
        let (upstream, timer): (Subscription?, Cancellable?) = lock.withLock {
            var upstream: Subscription?
            if case .subscribed(let subscription) = state { upstream = subscription }
            state = .terminal
            buffer = []
            defer { self.timer = nil }
            return (upstream, self.timer)
        }
        timer?.cancel()
        upstream?.cancel()
    }

    /// An interval ended: sends what it gathered if downstream wants an array.
    private func tick() {
        lock.lock()
        guard case .subscribed(let upstream) = state, !buffer.isEmpty, demand.consumeOne() else {
            lock.unlock()
            return
        }
        let values = buffer
        buffer = []
        lock.unlock()
        let more = deliveryLock.withLock { downstream.receive(values) }
        if more > 0 {
            lock.withLock { demand.add(more) }
            if let count { upstream.request(more * count) }
        }
        // The array replaces a count's worth of values that were requested but not all delivered.
        if let count, values.count < count { upstream.request(.max(count - values.count)) }
    }
}

extension Publisher {
    /// Sends arrays of the values that arrive in each interval of a scheduler, or, by time or count, as soon as an
    /// array is full.
    public func collect<S: Scheduler>(
        _ strategy: Publishers.TimeGroupingStrategy<S>,
        options: S.SchedulerOptions? = nil
    ) -> Publishers.CollectByTime<Self, S> {
        Publishers.CollectByTime(upstream: self, strategy: strategy, options: options)
    }
}
