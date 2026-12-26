// collect() and collect(_:): gather values into arrays, either all of them or a fixed number at a time.

extension Publishers {
    /// A publisher that gathers every upstream value into one array, sent when upstream finishes. An empty stream
    /// sends an empty array. A failure is passed on and the gathered values are dropped.
    public struct Collect<Upstream: Publisher>: Publisher {
        public typealias Output = [Upstream.Output]
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream

        public init(upstream: Upstream) { self.upstream = upstream }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(
                ClosureReducer(
                    downstream: subscriber,
                    name: "Collect",
                    initial: [Upstream.Output](),
                    mapFailure: { $0 },
                    step: { values, value in
                        values.append(value)
                        return .proceed
                    },
                    output: { $0 }
                )
            )
        }
    }

    /// A publisher that sends upstream values in arrays of `count`. When upstream finishes, any values left over
    /// are sent as one shorter array first. A failure is passed on and the values left over are dropped.
    ///
    /// Each array the subscriber asks for is requested from upstream as `count` values.
    public struct CollectByCount<Upstream: Publisher>: Publisher {
        public typealias Output = [Upstream.Output]
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        /// The number of values in each full array.
        public let count: Int

        public init(upstream: Upstream, count: Int) {
            precondition(count > 0, "collect(_:) needs a count of at least 1")
            self.upstream = upstream
            self.count = count
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Inner(downstream: subscriber, count: count))
        }

        final class Inner<Downstream: Subscriber>: OperatorSubscription<Upstream.Output, Failure, Downstream>
        where Downstream.Input == Output, Downstream.Failure == Failure {
            private let count: Int
            /// Guarded by `lock`, as `didTerminate` may release it from another thread.
            private var buffer: [Upstream.Output] = []

            init(downstream: Downstream, count: Int) {
                self.count = count
                super.init(downstream: downstream)
            }

            override var description: String { "CollectByCount" }

            override func request(_ demand: Subscribers.Demand) {
                requestUpstream(demand * count)
            }

            override func receiveUpstream(_ input: Upstream.Output) -> Subscribers.Demand {
                let full: [Upstream.Output]? = lock.withLock {
                    buffer.append(input)
                    guard buffer.count >= count else { return nil }
                    defer { buffer.removeAll(keepingCapacity: true) }
                    return buffer
                }
                guard let full else { return .none }
                return downstream.receive(full) * count
            }

            override func receiveUpstream(completion: Subscribers.Completion<Failure>) {
                if case .finished = completion {
                    let rest: [Upstream.Output] = lock.withLock {
                        defer { buffer = [] }
                        return buffer
                    }
                    if !rest.isEmpty { _ = downstream.receive(rest) }
                }
                forward(completion)
            }

            override func didTerminate() {
                lock.withLock { buffer = [] }
            }
        }
    }
}

extension Publishers.Collect: Equatable where Upstream: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.upstream == rhs.upstream }
}
extension Publishers.CollectByCount: Equatable where Upstream: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.upstream == rhs.upstream && lhs.count == rhs.count }
}

extension Publisher {
    /// Gathers every value into one array, sent when the stream finishes.
    ///
    /// The array grows without limit; use `collect(_:)` for long or endless streams.
    public func collect() -> Publishers.Collect<Self> {
        Publishers.Collect(upstream: self)
    }

    /// Sends values in arrays of `count`, plus one shorter array of any left over when the stream finishes.
    public func collect(_ count: Int) -> Publishers.CollectByCount<Self> {
        Publishers.CollectByCount(upstream: self, count: count)
    }
}
