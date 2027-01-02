// count(): send how many values the stream had, once it finishes.

extension Publishers {
    /// A publisher that counts the upstream values and sends the count when upstream finishes. A failure is passed
    /// on and no count is sent.
    public struct Count<Upstream: Publisher>: Publisher {
        public typealias Output = Int
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream

        public init(upstream: Upstream) { self.upstream = upstream }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(
                ClosureReducer(
                    downstream: subscriber,
                    name: "Count",
                    initial: 0,
                    mapFailure: { $0 },
                    step: { count, _ in
                        count += 1
                        return .proceed
                    },
                    output: { $0 }
                )
            )
        }
    }
}

extension Publishers.Count: Equatable where Upstream: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.upstream == rhs.upstream }
}

extension Publisher {
    /// Sends the number of values the stream had, when it finishes.
    public func count() -> Publishers.Count<Self> {
        Publishers.Count(upstream: self)
    }
}
