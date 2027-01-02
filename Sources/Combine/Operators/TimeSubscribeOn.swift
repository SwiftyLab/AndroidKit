// subscribe(on:options:): subscribes to a publisher, and sends it requests and cancellation, through a scheduler.

extension Publishers {
    /// A publisher that subscribes to its upstream on a scheduler, and passes downstream's requests and
    /// cancellation to the upstream on that scheduler too. Values and the completion aren't moved.
    public struct SubscribeOn<Upstream: Publisher, Context: Scheduler>: Publisher {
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
            let inner = Inner(downstream: subscriber, scheduler: scheduler, options: options)
            let upstream = upstream
            scheduler.schedule(options: options) {
                upstream.subscribe(inner)
            }
        }
    }
}

extension Publishers.SubscribeOn {
    private final class Inner<Downstream: Subscriber>: Subscriber, Subscription, CustomStringConvertible
    where Downstream.Input == Output, Downstream.Failure == Failure {
        private enum State {
            case awaitingSubscription
            case subscribed(Subscription)
            case terminal
        }

        private let lock = CombineLock()
        private var state = State.awaitingSubscription
        private let downstream: Downstream
        private let scheduler: Context
        private let options: Context.SchedulerOptions?

        init(downstream: Downstream, scheduler: Context, options: Context.SchedulerOptions?) {
            self.downstream = downstream
            self.scheduler = scheduler
            self.options = options
        }

        var description: String { "SubscribeOn" }

        func receive(subscription: Subscription) {
            lock.lock()
            guard case .awaitingSubscription = state else {
                lock.unlock()
                subscription.cancel()
                return
            }
            state = .subscribed(subscription)
            lock.unlock()
            downstream.receive(subscription: self)
        }

        func receive(_ input: Output) -> Subscribers.Demand {
            lock.lock()
            guard case .subscribed = state else {
                lock.unlock()
                return .none
            }
            lock.unlock()
            return downstream.receive(input)
        }

        func receive(completion: Subscribers.Completion<Failure>) {
            lock.lock()
            guard case .subscribed = state else {
                lock.unlock()
                return
            }
            state = .terminal
            lock.unlock()
            downstream.receive(completion: completion)
        }

        func request(_ demand: Subscribers.Demand) {
            guard demand > 0 else { return }
            let upstream: Subscription? = lock.withLock {
                if case .subscribed(let upstream) = state { return upstream }
                return nil
            }
            guard let upstream else { return }
            scheduler.schedule(options: options) { upstream.request(demand) }
        }

        func cancel() {
            let upstream: Subscription? = lock.withLock {
                defer { state = .terminal }
                if case .subscribed(let upstream) = state { return upstream }
                return nil
            }
            guard let upstream else { return }
            scheduler.schedule(options: options) { upstream.cancel() }
        }
    }
}

extension Publisher {
    /// Subscribes to this publisher on `scheduler`, and makes downstream's requests and cancellation there too.
    /// Values and the completion arrive wherever the upstream sends them; use `receive(on:)` to move those.
    public func subscribe<S: Scheduler>(
        on scheduler: S,
        options: S.SchedulerOptions? = nil
    ) -> Publishers.SubscribeOn<Self, S> {
        Publishers.SubscribeOn(upstream: self, scheduler: scheduler, options: options)
    }
}
