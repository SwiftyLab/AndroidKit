// dropFirst, drop(while:) and tryDrop(while:): skip values at the start of the stream.

extension Publishers {
    /// A publisher that skips the first `count` upstream values and sends the rest.
    ///
    /// The subscriber's first request is passed upstream with `count` added, so the skipped values don't use up its
    /// demand.
    public struct Drop<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        /// How many values to skip.
        public let count: Int

        public init(upstream: Upstream, count: Int) {
            precondition(count >= 0, "dropFirst(_:) needs a count of at least 0")
            self.upstream = upstream
            self.count = count
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Inner(downstream: subscriber, count: count))
        }

        final class Inner<Downstream: Subscriber>: OperatorSubscription<Output, Failure, Downstream>
        where Downstream.Input == Output, Downstream.Failure == Failure {
            /// Guarded by `lock`.
            private var remaining: Int
            private var hasRequested = false

            init(downstream: Downstream, count: Int) {
                remaining = count
                super.init(downstream: downstream)
            }

            override var description: String { "Drop" }

            override func request(_ demand: Subscribers.Demand) {
                guard demand > 0 else { return }
                let total: Subscribers.Demand = lock.withLock {
                    guard !hasRequested else { return demand }
                    hasRequested = true
                    return demand + remaining
                }
                requestUpstream(total)
            }

            override func receiveUpstream(_ input: Output) -> Subscribers.Demand {
                let skip: Bool = lock.withLock {
                    guard remaining > 0 else { return false }
                    remaining -= 1
                    return true
                }
                // A skipped value was already paid for by the extra demand of the first request.
                return skip ? .none : downstream.receive(input)
            }

            override func receiveUpstream(completion: Subscribers.Completion<Failure>) {
                forward(completion)
            }
        }
    }

    /// A publisher that skips upstream values while `predicate` accepts them, then sends the first value it
    /// rejects and everything after it. Each skipped value is replaced by asking upstream for one more.
    public struct DropWhile<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let predicate: (Upstream.Output) -> Bool

        public init(upstream: Upstream, predicate: @escaping (Upstream.Output) -> Bool) {
            self.upstream = upstream
            self.predicate = predicate
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            var dropping = true
            let predicate = predicate
            upstream.subscribe(
                CompactMap<Upstream, Output>.Inner(downstream: subscriber, transform: { value in
                    if dropping, predicate(value) { return nil }
                    dropping = false
                    return value
                })
            )
        }
    }

    /// Like `DropWhile`, with a predicate that may throw. A thrown error cancels upstream and fails the stream.
    public struct TryDropWhile<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Error

        public let upstream: Upstream
        public let predicate: (Upstream.Output) throws -> Bool

        public init(upstream: Upstream, predicate: @escaping (Upstream.Output) throws -> Bool) {
            self.upstream = upstream
            self.predicate = predicate
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            var dropping = true
            let predicate = predicate
            upstream.subscribe(
                TryCompactMap<Upstream, Output>.Inner(downstream: subscriber, transform: { value in
                    if dropping, try predicate(value) { return nil }
                    dropping = false
                    return value
                })
            )
        }
    }
}

extension Publishers.Drop: Equatable where Upstream: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.upstream == rhs.upstream && lhs.count == rhs.count }
}

extension Publisher {
    /// Skips the first `count` values.
    public func dropFirst(_ count: Int = 1) -> Publishers.Drop<Self> {
        Publishers.Drop(upstream: self, count: count)
    }

    /// Skips values while `predicate` accepts them, then sends the rest.
    public func drop(while predicate: @escaping (Output) -> Bool) -> Publishers.DropWhile<Self> {
        Publishers.DropWhile(upstream: self, predicate: predicate)
    }

    /// Like `drop(while:)`, with a predicate that may throw; a thrown error fails the stream.
    public func tryDrop(while predicate: @escaping (Output) throws -> Bool) -> Publishers.TryDropWhile<Self> {
        Publishers.TryDropWhile(upstream: self, predicate: predicate)
    }
}
