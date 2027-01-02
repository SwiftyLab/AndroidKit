// removeDuplicates and tryRemoveDuplicates: drop a value when it repeats the one sent just before it.

extension Publishers {
    /// A publisher that drops each upstream value `predicate` judges a duplicate of the last value sent. The first
    /// value always passes. Dropped values are replaced by asking upstream for one more.
    public struct RemoveDuplicates<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        /// Returns true when the second value (the new one) duplicates the first (the last one sent).
        public let predicate: (Output, Output) -> Bool

        public init(upstream: Upstream, predicate: @escaping (Output, Output) -> Bool) {
            self.upstream = upstream
            self.predicate = predicate
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Inner(downstream: subscriber, predicate: predicate))
        }

        final class Inner<Downstream: Subscriber>: OperatorSubscription<Output, Failure, Downstream>
        where Downstream.Input == Output, Downstream.Failure == Failure {
            private let predicate: (Output, Output) -> Bool
            /// Only touched from upstream's serialized deliveries.
            private var last: Output?

            init(downstream: Downstream, predicate: @escaping (Output, Output) -> Bool) {
                self.predicate = predicate
                super.init(downstream: downstream)
            }

            override var description: String { "RemoveDuplicates" }

            override func receiveUpstream(_ input: Output) -> Subscribers.Demand {
                if let last, predicate(last, input) { return .max(1) }
                last = input
                return downstream.receive(input)
            }

            override func receiveUpstream(completion: Subscribers.Completion<Failure>) {
                forward(completion)
            }
        }
    }

    /// A publisher that drops each upstream value a throwing predicate judges a duplicate of the last value sent. A
    /// thrown error cancels upstream and fails the stream.
    public struct TryRemoveDuplicates<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Error

        public let upstream: Upstream
        public let predicate: (Output, Output) throws -> Bool

        public init(upstream: Upstream, predicate: @escaping (Output, Output) throws -> Bool) {
            self.upstream = upstream
            self.predicate = predicate
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Inner(downstream: subscriber, predicate: predicate))
        }

        final class Inner<Downstream: Subscriber>: OperatorSubscription<Output, Upstream.Failure, Downstream>
        where Downstream.Input == Output, Downstream.Failure == Error {
            private let predicate: (Output, Output) throws -> Bool
            private var last: Output?

            init(downstream: Downstream, predicate: @escaping (Output, Output) throws -> Bool) {
                self.predicate = predicate
                super.init(downstream: downstream)
            }

            override var description: String { "TryRemoveDuplicates" }

            override func receiveUpstream(_ input: Output) -> Subscribers.Demand {
                if let last {
                    do {
                        if try predicate(last, input) { return .max(1) }
                    } catch {
                        terminate(with: .failure(error))
                        return .none
                    }
                }
                last = input
                return downstream.receive(input)
            }

            override func receiveUpstream(completion: Subscribers.Completion<Upstream.Failure>) {
                downstream.receive(completion: completion.mapError { $0 })
            }
        }
    }
}

extension Publisher where Output: Equatable {
    /// Drops each value equal to the value sent just before it.
    public func removeDuplicates() -> Publishers.RemoveDuplicates<Self> {
        Publishers.RemoveDuplicates(upstream: self, predicate: ==)
    }
}

extension Publisher {
    /// Drops each value `predicate` judges a duplicate of the value sent just before it. The predicate gets the
    /// previous value first and the new value second.
    public func removeDuplicates(by predicate: @escaping (Output, Output) -> Bool) -> Publishers.RemoveDuplicates<Self> {
        Publishers.RemoveDuplicates(upstream: self, predicate: predicate)
    }

    /// Like `removeDuplicates(by:)`, with a predicate that may throw; a thrown error fails the stream.
    public func tryRemoveDuplicates(
        by predicate: @escaping (Output, Output) throws -> Bool
    ) -> Publishers.TryRemoveDuplicates<Self> {
        Publishers.TryRemoveDuplicates(upstream: self, predicate: predicate)
    }
}
