// min and max, with or without a custom (possibly throwing) ordering: send the smallest or largest value once the
// stream finishes.

extension Publishers {
    /// A publisher that sends, when upstream finishes, the value that no other value is ordered after by
    /// `areInIncreasingOrder` (the first such value if several tie). An empty stream just finishes.
    ///
    /// `max(by:)` uses the ordering as given; `min(by:)` passes it with the arguments swapped.
    public struct Comparison<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let areInIncreasingOrder: (Upstream.Output, Upstream.Output) -> Bool

        public init(upstream: Upstream, areInIncreasingOrder: @escaping (Upstream.Output, Upstream.Output) -> Bool) {
            self.upstream = upstream
            self.areInIncreasingOrder = areInIncreasingOrder
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let areInIncreasingOrder = areInIncreasingOrder
            upstream.subscribe(
                ClosureReducer(
                    downstream: subscriber,
                    name: "Comparison",
                    initial: Output?.none,
                    mapFailure: { $0 },
                    step: { best, value in
                        if let current = best, !areInIncreasingOrder(current, value) { return .proceed }
                        best = value
                        return .proceed
                    },
                    output: { $0 }
                )
            )
        }
    }

    /// Like `Comparison`, with an ordering that may throw. A thrown error cancels upstream and fails the stream.
    public struct TryComparison<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Error

        public let upstream: Upstream
        public let areInIncreasingOrder: (Upstream.Output, Upstream.Output) throws -> Bool

        public init(
            upstream: Upstream,
            areInIncreasingOrder: @escaping (Upstream.Output, Upstream.Output) throws -> Bool
        ) {
            self.upstream = upstream
            self.areInIncreasingOrder = areInIncreasingOrder
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let areInIncreasingOrder = areInIncreasingOrder
            upstream.subscribe(
                ClosureReducer(
                    downstream: subscriber,
                    name: "TryComparison",
                    initial: Output?.none,
                    mapFailure: { $0 },
                    step: { best, value in
                        .attempt {
                            if let current = best, try !areInIncreasingOrder(current, value) { return .proceed }
                            best = value
                            return .proceed
                        }
                    },
                    output: { $0 }
                )
            )
        }
    }
}

extension Publisher where Output: Comparable {
    /// Sends the smallest value when the stream finishes.
    public func min() -> Publishers.Comparison<Self> {
        Publishers.Comparison(upstream: self, areInIncreasingOrder: { $0 > $1 })
    }

    /// Sends the largest value when the stream finishes.
    public func max() -> Publishers.Comparison<Self> {
        Publishers.Comparison(upstream: self, areInIncreasingOrder: { $0 < $1 })
    }
}

extension Publisher {
    /// Sends the smallest value by `areInIncreasingOrder` when the stream finishes.
    public func min(by areInIncreasingOrder: @escaping (Output, Output) -> Bool) -> Publishers.Comparison<Self> {
        Publishers.Comparison(upstream: self, areInIncreasingOrder: { areInIncreasingOrder($1, $0) })
    }

    /// Like `min(by:)`, with an ordering that may throw; a thrown error fails the stream.
    public func tryMin(by areInIncreasingOrder: @escaping (Output, Output) throws -> Bool) -> Publishers.TryComparison<Self> {
        Publishers.TryComparison(upstream: self, areInIncreasingOrder: { try areInIncreasingOrder($1, $0) })
    }

    /// Sends the largest value by `areInIncreasingOrder` when the stream finishes.
    public func max(by areInIncreasingOrder: @escaping (Output, Output) -> Bool) -> Publishers.Comparison<Self> {
        Publishers.Comparison(upstream: self, areInIncreasingOrder: areInIncreasingOrder)
    }

    /// Like `max(by:)`, with an ordering that may throw; a thrown error fails the stream.
    public func tryMax(by areInIncreasingOrder: @escaping (Output, Output) throws -> Bool) -> Publishers.TryComparison<Self> {
        Publishers.TryComparison(upstream: self, areInIncreasingOrder: areInIncreasingOrder)
    }
}
