// Publishers.DropUntilOutput and Publishers.PrefixUntilOutput, drop(untilOutputFrom:) and
// prefix(untilOutputFrom:): let another publisher's first value open or close the stream.

extension Publishers {
    /// A publisher that ignores the upstream's values until a second publisher sends a value, and sends them from
    /// then on.
    ///
    /// The second publisher is subscribed to first, so a trigger that sends straight away lets all of the
    /// upstream's values through. Its failure fails the stream; if it finishes without sending, the upstream's
    /// values keep being dropped until the upstream completes.
    public struct DropUntilOutput<Upstream: Publisher, Other: Publisher>: Publisher
    where Upstream.Failure == Other.Failure {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let other: Other

        public init(upstream: Upstream, other: Other) {
            self.upstream = upstream
            self.other = other
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(UntilOutputSubscription<Upstream, Other, S>(downstream: subscriber, other: other, mode: .drop))
        }
    }

    /// A publisher that sends the upstream's values until a second publisher sends a value, and then finishes.
    ///
    /// The second publisher is subscribed to first, so a trigger that sends straight away finishes the stream
    /// before any upstream value. If it completes (either way) without sending, the upstream simply runs on.
    public struct PrefixUntilOutput<Upstream: Publisher, Other: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let other: Other

        public init(upstream: Upstream, other: Other) {
            self.upstream = upstream
            self.other = other
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(UntilOutputSubscription<Upstream, Other, S>(downstream: subscriber, other: other, mode: .prefix))
        }
    }
}

extension Publishers.DropUntilOutput: Equatable where Upstream: Equatable, Other: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.upstream == rhs.upstream && lhs.other == rhs.other }
}
extension Publishers.PrefixUntilOutput: Equatable where Upstream: Equatable, Other: Equatable {}

/// The subscription of `DropUntilOutput` and `PrefixUntilOutput`: the upstream subscriber and downstream
/// subscription, plus a subscriber watching the trigger publisher for one value.
final class UntilOutputSubscription<Upstream: Publisher, Other: Publisher, Downstream: Subscriber>:
    OperatorSubscription<Upstream.Output, Upstream.Failure, Downstream>
where Downstream.Input == Upstream.Output, Downstream.Failure == Upstream.Failure {
    enum Mode { case drop, prefix }

    private let mode: Mode
    private var other: Other?
    private var otherSubscription: Subscription?
    private var otherSubscriber: InnerSubscriber<Other.Output, Other.Failure>?
    /// Whether the trigger has sent its value.
    private var isTriggered = false
    /// Whether the downstream has its subscription, so a completion may be sent to it.
    private var isHandedDownstream = false
    /// A completion the trigger caused before the downstream had its subscription.
    private var deferredCompletion: Subscribers.Completion<Upstream.Failure>?

    init(downstream: Downstream, other: Other, mode: Mode) {
        self.mode = mode
        self.other = other
        super.init(downstream: downstream)
    }

    override var description: String { mode == .drop ? "DropUntilOutput" : "PrefixUntilOutput" }

    override func didSubscribe() {
        let subscriber = InnerSubscriber<Other.Output, Other.Failure>(
            description,
            receiveSubscription: { [self] in otherSubscribed($0) },
            receiveValue: { [self] _ in otherSentValue() },
            receiveCompletion: { [self] in otherCompleted($0) }
        )
        let other: Other? = lock.withLock {
            otherSubscriber = subscriber
            defer { self.other = nil }
            return self.other
        }
        other?.subscribe(subscriber)

        super.didSubscribe()
        let deferred: Subscribers.Completion<Upstream.Failure>? = lock.withLock {
            isHandedDownstream = true
            return deferredCompletion
        }
        if let deferred { terminate(with: deferred) }
    }

    override func request(_ demand: Subscribers.Demand) {
        // The trigger already ended the stream before the downstream had its subscription: ask for nothing, so a
        // synchronous upstream can't send or complete before that completion goes out.
        guard lock.withLock({ deferredCompletion == nil }) else { return }
        super.request(demand)
    }

    override func receiveUpstream(_ input: Upstream.Output) -> Subscribers.Demand {
        if mode == .drop, !lock.withLock({ isTriggered }) {
            // The downstream didn't get this value, so it still has the demand for one more.
            return .max(1)
        }
        return downstream.receive(input)
    }

    override func receiveUpstream(completion: Subscribers.Completion<Upstream.Failure>) {
        forward(completion)
    }

    override func didTerminate() {
        let (subscription, subscriber) = lock.withLock {
            defer {
                otherSubscription = nil
                otherSubscriber = nil
                other = nil
            }
            return (otherSubscription, otherSubscriber)
        }
        subscriber?.detach()
        subscription?.cancel()
    }

    // MARK: The trigger publisher

    private func otherSubscribed(_ subscription: Subscription) {
        let accepted: Bool = lock.withLock {
            guard otherSubscriber != nil, otherSubscription == nil, !isTriggered else { return false }
            otherSubscription = subscription
            return true
        }
        if accepted { subscription.request(.max(1)) } else { subscription.cancel() }
    }

    private func otherSentValue() -> Subscribers.Demand {
        let subscription: Subscription? = lock.withLock {
            guard !isTriggered else { return nil }
            isTriggered = true
            defer { otherSubscription = nil }
            return otherSubscription
        }
        subscription?.cancel()
        if mode == .prefix { end(with: .finished) }
        return .none
    }

    private func otherCompleted(_ completion: Subscribers.Completion<Other.Failure>) {
        lock.withLock { otherSubscription = nil }
        // Only drop(untilOutputFrom:) shares the trigger's failure type; prefix ignores the trigger ending.
        guard mode == .drop, case .failure(let error) = completion, let failure = error as? Upstream.Failure else {
            return
        }
        end(with: .failure(failure))
    }

    /// Ends the stream now, or as soon as the downstream has its subscription.
    private func end(with completion: Subscribers.Completion<Upstream.Failure>) {
        let now: Bool = lock.withLock {
            guard isHandedDownstream else {
                if deferredCompletion == nil { deferredCompletion = completion }
                return false
            }
            return true
        }
        if now { terminate(with: completion) }
    }
}

extension Publisher {
    /// Ignores this publisher's values until `publisher` sends one, then passes them on.
    public func drop<P: Publisher>(untilOutputFrom publisher: P) -> Publishers.DropUntilOutput<Self, P>
    where Failure == P.Failure {
        Publishers.DropUntilOutput(upstream: self, other: publisher)
    }

    /// Passes this publisher's values on until `publisher` sends one, then finishes.
    public func prefix<P: Publisher>(untilOutputFrom publisher: P) -> Publishers.PrefixUntilOutput<Self, P> {
        Publishers.PrefixUntilOutput(upstream: self, other: publisher)
    }
}
