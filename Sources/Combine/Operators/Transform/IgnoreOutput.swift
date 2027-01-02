// ignoreOutput(): keep only the completion.

extension Publishers {
    /// A publisher that drops every upstream value and passes on only the completion. It asks upstream for
    /// everything as soon as it subscribes, so the subscriber's own requests make no difference.
    public struct IgnoreOutput<Upstream: Publisher>: Publisher {
        public typealias Output = Never
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream

        public init(upstream: Upstream) { self.upstream = upstream }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Inner(downstream: subscriber))
        }

        final class Inner<Downstream: Subscriber>: OperatorSubscription<Upstream.Output, Failure, Downstream>
        where Downstream.Input == Never, Downstream.Failure == Failure {
            override var description: String { "IgnoreOutput" }

            override func didSubscribe() {
                super.didSubscribe()
                requestUpstream(.unlimited)
            }

            override func request(_ demand: Subscribers.Demand) {}

            override func receiveUpstream(_ input: Upstream.Output) -> Subscribers.Demand { .none }

            override func receiveUpstream(completion: Subscribers.Completion<Failure>) {
                forward(completion)
            }
        }
    }
}

extension Publishers.IgnoreOutput: Equatable where Upstream: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.upstream == rhs.upstream }
}

extension Publisher {
    /// Drops every value and passes on only the completion.
    public func ignoreOutput() -> Publishers.IgnoreOutput<Self> {
        Publishers.IgnoreOutput(upstream: self)
    }
}
