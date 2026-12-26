// scan and tryScan: send a running result, updated with each value.

extension Publishers {
    /// A publisher that folds each upstream value into a running result and sends the result each time.
    public struct Scan<Upstream: Publisher, Output>: Publisher {
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let initialResult: Output
        public let nextPartialResult: (Output, Upstream.Output) -> Output

        public init(upstream: Upstream, initialResult: Output, nextPartialResult: @escaping (Output, Upstream.Output) -> Output) {
            self.upstream = upstream
            self.initialResult = initialResult
            self.nextPartialResult = nextPartialResult
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            // Each subscriber starts from the initial result.
            var accumulated = initialResult
            let nextPartialResult = nextPartialResult
            upstream.subscribe(
                Map<Upstream, Output>.Inner(downstream: subscriber, transform: { value in
                    accumulated = nextPartialResult(accumulated, value)
                    return accumulated
                })
            )
        }
    }

    /// A publisher that folds each upstream value into a running result with a closure that may throw, and sends the
    /// result each time. A thrown error cancels upstream and fails the stream.
    public struct TryScan<Upstream: Publisher, Output>: Publisher {
        public typealias Failure = Error

        public let upstream: Upstream
        public let initialResult: Output
        public let nextPartialResult: (Output, Upstream.Output) throws -> Output

        public init(
            upstream: Upstream,
            initialResult: Output,
            nextPartialResult: @escaping (Output, Upstream.Output) throws -> Output
        ) {
            self.upstream = upstream
            self.initialResult = initialResult
            self.nextPartialResult = nextPartialResult
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            var accumulated = initialResult
            let nextPartialResult = nextPartialResult
            upstream.subscribe(
                TryMap<Upstream, Output>.Inner(downstream: subscriber, transform: { value in
                    accumulated = try nextPartialResult(accumulated, value)
                    return accumulated
                })
            )
        }
    }
}

extension Publisher {
    /// Sends a running result: `nextPartialResult` combines the previous result (starting at `initialResult`) with
    /// each value.
    public func scan<T>(_ initialResult: T, _ nextPartialResult: @escaping (T, Output) -> T) -> Publishers.Scan<Self, T> {
        Publishers.Scan(upstream: self, initialResult: initialResult, nextPartialResult: nextPartialResult)
    }

    /// Like `scan(_:_:)`, with a closure that may throw; a thrown error fails the stream.
    public func tryScan<T>(
        _ initialResult: T,
        _ nextPartialResult: @escaping (T, Output) throws -> T
    ) -> Publishers.TryScan<Self, T> {
        Publishers.TryScan(upstream: self, initialResult: initialResult, nextPartialResult: nextPartialResult)
    }
}
