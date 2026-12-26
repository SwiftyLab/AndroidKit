// handleEvents and breakpoint: run closures as events pass through, without changing the stream.

extension Publishers {
    /// A publisher that calls the given closures as events pass through it, then passes each event on unchanged.
    ///
    /// Each closure runs before the event goes on: `receiveSubscription` before the subscriber gets its
    /// subscription, `receiveRequest` before a request goes upstream (and for demand a subscriber returns from a
    /// value), `receiveCancel` before upstream is cancelled.
    public struct HandleEvents<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public var receiveSubscription: ((Subscription) -> Void)?
        public var receiveOutput: ((Upstream.Output) -> Void)?
        public var receiveCompletion: ((Subscribers.Completion<Upstream.Failure>) -> Void)?
        public var receiveCancel: (() -> Void)?
        public var receiveRequest: ((Subscribers.Demand) -> Void)?

        public init(
            upstream: Upstream,
            receiveSubscription: ((Subscription) -> Void)? = nil,
            receiveOutput: ((Upstream.Output) -> Void)? = nil,
            receiveCompletion: ((Subscribers.Completion<Upstream.Failure>) -> Void)? = nil,
            receiveCancel: (() -> Void)? = nil,
            receiveRequest: ((Subscribers.Demand) -> Void)? = nil
        ) {
            self.upstream = upstream
            self.receiveSubscription = receiveSubscription
            self.receiveOutput = receiveOutput
            self.receiveCompletion = receiveCompletion
            self.receiveCancel = receiveCancel
            self.receiveRequest = receiveRequest
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(
                EventTap(
                    downstream: subscriber,
                    name: "HandleEvents",
                    hooks: EventTap.Hooks(
                        subscription: receiveSubscription,
                        output: receiveOutput,
                        completion: receiveCompletion,
                        cancel: receiveCancel,
                        request: receiveRequest.map { request in { demand, _ in request(demand) } }
                    )
                )
            )
        }
    }

    /// A publisher that checks each event with the given closures and passes it on unchanged.
    ///
    /// Differs from iOS: on iOS a closure returning true stops the process in the debugger. Here the closures run
    /// but nothing stops, as Android apps usually run without a debugger attached and a trap would end the app.
    /// Put a debugger breakpoint inside the closure instead.
    public struct Breakpoint<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let receiveSubscription: ((Subscription) -> Bool)?
        public let receiveOutput: ((Upstream.Output) -> Bool)?
        public let receiveCompletion: ((Subscribers.Completion<Upstream.Failure>) -> Bool)?

        public init(
            upstream: Upstream,
            receiveSubscription: ((Subscription) -> Bool)? = nil,
            receiveOutput: ((Upstream.Output) -> Bool)? = nil,
            receiveCompletion: ((Subscribers.Completion<Upstream.Failure>) -> Bool)? = nil
        ) {
            self.upstream = upstream
            self.receiveSubscription = receiveSubscription
            self.receiveOutput = receiveOutput
            self.receiveCompletion = receiveCompletion
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let (subscription, output, completion) = (receiveSubscription, receiveOutput, receiveCompletion)
            upstream.subscribe(
                EventTap(
                    downstream: subscriber,
                    name: "Breakpoint",
                    hooks: EventTap.Hooks(
                        subscription: subscription.map { check in { if check($0) { Self.stop() } } },
                        output: output.map { check in { if check($0) { Self.stop() } } },
                        completion: completion.map { check in { if check($0) { Self.stop() } } }
                    )
                )
            )
        }

        /// Where iOS would stop in the debugger. Deliberately does nothing; see the type's notes.
        private static func stop() {}
    }
}

/// Watches the events of one subscription for handleEvents, print and breakpoint, calling a hook for each one
/// before passing it on. Hooks run outside the lock.
final class EventTap<Downstream: Subscriber>: Subscriber, Subscription, CustomStringConvertible {
    typealias Input = Downstream.Input
    typealias Failure = Downstream.Failure

    struct Hooks {
        var subscription: ((Subscription) -> Void)?
        var output: ((Input) -> Void)?
        var completion: ((Subscribers.Completion<Failure>) -> Void)?
        var cancel: (() -> Void)?
        /// Called with each request; the flag is true for demand returned from `receive(_:)`.
        var request: ((Subscribers.Demand, _ synchronous: Bool) -> Void)?

        init(
            subscription: ((Subscription) -> Void)? = nil,
            output: ((Input) -> Void)? = nil,
            completion: ((Subscribers.Completion<Failure>) -> Void)? = nil,
            cancel: (() -> Void)? = nil,
            request: ((Subscribers.Demand, _ synchronous: Bool) -> Void)? = nil
        ) {
            self.subscription = subscription
            self.output = output
            self.completion = completion
            self.cancel = cancel
            self.request = request
        }
    }

    private enum State {
        case awaitingSubscription
        case subscribed(Subscription)
        case done
    }

    private let downstream: Downstream
    let description: String
    private let lock = CombineLock()
    private var state = State.awaitingSubscription
    private var hooks: Hooks

    init(downstream: Downstream, name: String, hooks: Hooks) {
        self.downstream = downstream
        self.description = name
        self.hooks = hooks
    }

    private var currentHooks: Hooks? {
        lock.withLock {
            if case .done = state { return nil }
            return hooks
        }
    }

    func receive(subscription: Subscription) {
        lock.lock()
        guard case .awaitingSubscription = state else {
            lock.unlock()
            subscription.cancel()
            return
        }
        state = .subscribed(subscription)
        let hook = hooks.subscription
        lock.unlock()
        hook?(subscription)
        downstream.receive(subscription: self)
    }

    func receive(_ input: Input) -> Subscribers.Demand {
        guard let hooks = currentHooks else { return .none }
        hooks.output?(input)
        let extra = downstream.receive(input)
        if extra > 0 { hooks.request?(extra, true) }
        return extra
    }

    func receive(completion: Subscribers.Completion<Failure>) {
        let hook: ((Subscribers.Completion<Failure>) -> Void)?? = lock.withLock {
            guard case .subscribed = state else { return nil }
            state = .done
            defer { hooks = Hooks() }
            return .some(hooks.completion)
        }
        guard let hook else { return }
        hook?(completion)
        downstream.receive(completion: completion)
    }

    func request(_ demand: Subscribers.Demand) {
        let taken: (Subscription, ((Subscribers.Demand, Bool) -> Void)?)? = lock.withLock {
            guard case .subscribed(let upstream) = state else { return nil }
            return (upstream, hooks.request)
        }
        guard let (upstream, hook) = taken else { return }
        hook?(demand, false)
        upstream.request(demand)
    }

    func cancel() {
        let taken: (Subscription, (() -> Void)?)? = lock.withLock {
            guard case .subscribed(let upstream) = state else {
                state = .done
                return nil
            }
            state = .done
            defer { hooks = Hooks() }
            return (upstream, hooks.cancel)
        }
        guard let (upstream, hook) = taken else { return }
        hook?()
        upstream.cancel()
    }
}

extension Publisher {
    /// Calls the given closures as events pass through, without changing the stream. Useful for side effects and
    /// for watching a stream while debugging.
    public func handleEvents(
        receiveSubscription: ((Subscription) -> Void)? = nil,
        receiveOutput: ((Output) -> Void)? = nil,
        receiveCompletion: ((Subscribers.Completion<Failure>) -> Void)? = nil,
        receiveCancel: (() -> Void)? = nil,
        receiveRequest: ((Subscribers.Demand) -> Void)? = nil
    ) -> Publishers.HandleEvents<Self> {
        Publishers.HandleEvents(
            upstream: self,
            receiveSubscription: receiveSubscription,
            receiveOutput: receiveOutput,
            receiveCompletion: receiveCompletion,
            receiveCancel: receiveCancel,
            receiveRequest: receiveRequest
        )
    }

    /// Checks events with the given closures. Differs from iOS: nothing stops when a closure returns true (see
    /// `Publishers.Breakpoint`).
    public func breakpoint(
        receiveSubscription: ((Subscription) -> Bool)? = nil,
        receiveOutput: ((Output) -> Bool)? = nil,
        receiveCompletion: ((Subscribers.Completion<Failure>) -> Bool)? = nil
    ) -> Publishers.Breakpoint<Self> {
        Publishers.Breakpoint(
            upstream: self,
            receiveSubscription: receiveSubscription,
            receiveOutput: receiveOutput,
            receiveCompletion: receiveCompletion
        )
    }

    /// `breakpoint` for failures only. Differs from iOS in the same way.
    public func breakpointOnError() -> Publishers.Breakpoint<Self> {
        breakpoint(receiveCompletion: { completion in
            if case .failure = completion { return true }
            return false
        })
    }
}
