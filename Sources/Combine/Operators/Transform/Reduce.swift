// reduce and tryReduce: fold the whole stream into one value, sent when upstream finishes.

extension Publishers {
    /// A publisher that folds every upstream value into one result, starting from `initial`, and sends it once
    /// upstream finishes. An empty stream sends `initial`. A failure is passed on and no result is sent.
    public struct Reduce<Upstream: Publisher, Output>: Publisher {
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let initial: Output
        public let nextPartialResult: (Output, Upstream.Output) -> Output

        public init(upstream: Upstream, initial: Output, nextPartialResult: @escaping (Output, Upstream.Output) -> Output) {
            self.upstream = upstream
            self.initial = initial
            self.nextPartialResult = nextPartialResult
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let nextPartialResult = nextPartialResult
            upstream.subscribe(
                ClosureReducer(
                    downstream: subscriber,
                    name: "Reduce",
                    initial: initial,
                    mapFailure: { $0 },
                    step: { partial, value in
                        partial = nextPartialResult(partial, value)
                        return .proceed
                    },
                    output: { $0 }
                )
            )
        }
    }

    /// A publisher that folds every upstream value into one result with a closure that may throw, and sends it once
    /// upstream finishes. A thrown error cancels upstream and fails the stream.
    public struct TryReduce<Upstream: Publisher, Output>: Publisher {
        public typealias Failure = Error

        public let upstream: Upstream
        public let initial: Output
        public let nextPartialResult: (Output, Upstream.Output) throws -> Output

        public init(
            upstream: Upstream,
            initial: Output,
            nextPartialResult: @escaping (Output, Upstream.Output) throws -> Output
        ) {
            self.upstream = upstream
            self.initial = initial
            self.nextPartialResult = nextPartialResult
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let nextPartialResult = nextPartialResult
            upstream.subscribe(
                ClosureReducer(
                    downstream: subscriber,
                    name: "TryReduce",
                    initial: initial,
                    mapFailure: { $0 },
                    step: { partial, value in
                        .attempt {
                            partial = try nextPartialResult(partial, value)
                            return .proceed
                        }
                    },
                    output: { $0 }
                )
            )
        }
    }
}

extension Publisher {
    /// Folds every value into one result, starting from `initialResult`, and sends it when the stream finishes.
    public func reduce<T>(_ initialResult: T, _ nextPartialResult: @escaping (T, Output) -> T) -> Publishers.Reduce<Self, T> {
        Publishers.Reduce(upstream: self, initial: initialResult, nextPartialResult: nextPartialResult)
    }

    /// Like `reduce(_:_:)`, with a closure that may throw; a thrown error fails the stream.
    public func tryReduce<T>(
        _ initialResult: T,
        _ nextPartialResult: @escaping (T, Output) throws -> T
    ) -> Publishers.TryReduce<Self, T> {
        Publishers.TryReduce(upstream: self, initial: initialResult, nextPartialResult: nextPartialResult)
    }
}
