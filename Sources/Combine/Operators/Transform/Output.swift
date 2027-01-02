// prefix(_:), output(at:), output(in:), prefix(while:) and tryPrefix(while:): keep part of the stream by position
// or by a condition, and finish early once past it.

extension Publishers {
    /// A publisher that sends only the upstream values whose positions (counting from 0) fall in `range`, and
    /// finishes, cancelling upstream, after the last of them. Values before the range are replaced by asking
    /// upstream for one more each.
    ///
    /// An empty range finishes as soon as the subscriber is attached.
    public struct Output<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        /// The positions of the values to send.
        public let range: CountableRange<Int>

        public init(upstream: Upstream, range: CountableRange<Int>) {
            precondition(range.lowerBound >= 0, "Positions start at 0")
            self.upstream = upstream
            self.range = range
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Inner(downstream: subscriber, range: range))
        }

        final class Inner<Downstream: Subscriber>: OperatorSubscription<Output, Failure, Downstream>
        where Downstream.Input == Output, Downstream.Failure == Failure {
            private let range: CountableRange<Int>
            /// The position of the next value. Only touched from upstream's serialized deliveries.
            private var position = 0

            init(downstream: Downstream, range: CountableRange<Int>) {
                self.range = range
                super.init(downstream: downstream)
            }

            override var description: String { "Output" }

            override func didSubscribe() {
                super.didSubscribe()
                if range.isEmpty { terminate(with: .finished) }
            }

            override func receiveUpstream(_ input: Output) -> Subscribers.Demand {
                let current = position
                position += 1
                if current < range.lowerBound { return .max(1) }
                guard current < range.upperBound else { return .none }
                let extra = downstream.receive(input)
                if current + 1 >= range.upperBound {
                    terminate(with: .finished)
                    return .none
                }
                return extra
            }

            override func receiveUpstream(completion: Subscribers.Completion<Failure>) {
                forward(completion)
            }
        }
    }

    /// A publisher that sends upstream values while `predicate` accepts them, and finishes, cancelling upstream, at
    /// the first value it rejects (which isn't sent).
    public struct PrefixWhile<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let predicate: (Upstream.Output) -> Bool

        public init(upstream: Upstream, predicate: @escaping (Upstream.Output) -> Bool) {
            self.upstream = upstream
            self.predicate = predicate
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Inner(downstream: subscriber, predicate: predicate))
        }

        final class Inner<Downstream: Subscriber>: OperatorSubscription<Output, Failure, Downstream>
        where Downstream.Input == Output, Downstream.Failure == Failure {
            private let predicate: (Output) -> Bool

            init(downstream: Downstream, predicate: @escaping (Output) -> Bool) {
                self.predicate = predicate
                super.init(downstream: downstream)
            }

            override var description: String { "PrefixWhile" }

            override func receiveUpstream(_ input: Output) -> Subscribers.Demand {
                guard predicate(input) else {
                    terminate(with: .finished)
                    return .none
                }
                return downstream.receive(input)
            }

            override func receiveUpstream(completion: Subscribers.Completion<Failure>) {
                forward(completion)
            }
        }
    }

    /// Like `PrefixWhile`, with a predicate that may throw. A thrown error cancels upstream and fails the stream.
    public struct TryPrefixWhile<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Error

        public let upstream: Upstream
        public let predicate: (Upstream.Output) throws -> Bool

        public init(upstream: Upstream, predicate: @escaping (Upstream.Output) throws -> Bool) {
            self.upstream = upstream
            self.predicate = predicate
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Inner(downstream: subscriber, predicate: predicate))
        }

        final class Inner<Downstream: Subscriber>: OperatorSubscription<Output, Upstream.Failure, Downstream>
        where Downstream.Input == Output, Downstream.Failure == Error {
            private let predicate: (Output) throws -> Bool

            init(downstream: Downstream, predicate: @escaping (Output) throws -> Bool) {
                self.predicate = predicate
                super.init(downstream: downstream)
            }

            override var description: String { "TryPrefixWhile" }

            override func receiveUpstream(_ input: Output) -> Subscribers.Demand {
                let keep: Bool
                do {
                    keep = try predicate(input)
                } catch {
                    terminate(with: .failure(error))
                    return .none
                }
                guard keep else {
                    terminate(with: .finished)
                    return .none
                }
                return downstream.receive(input)
            }

            override func receiveUpstream(completion: Subscribers.Completion<Upstream.Failure>) {
                downstream.receive(completion: completion.mapError { $0 })
            }
        }
    }
}

extension Publishers.Output: Equatable where Upstream: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.upstream == rhs.upstream && lhs.range == rhs.range }
}

extension Publisher {
    /// Sends at most the first `maxLength` values, then finishes.
    public func prefix(_ maxLength: Int) -> Publishers.Output<Self> {
        precondition(maxLength >= 0, "prefix(_:) needs a length of at least 0")
        return Publishers.Output(upstream: self, range: 0..<maxLength)
    }

    /// Sends only the value at position `index` (counting from 0), then finishes.
    public func output(at index: Int) -> Publishers.Output<Self> {
        Publishers.Output(upstream: self, range: index..<(index + 1))
    }

    /// Sends only the values at the positions in `range` (counting from 0), then finishes.
    public func output<R: RangeExpression>(in range: R) -> Publishers.Output<Self> where R.Bound == Int {
        Publishers.Output(upstream: self, range: range.relative(to: 0..<Int.max))
    }

    /// Sends values while `predicate` accepts them, and finishes at the first it rejects.
    public func prefix(while predicate: @escaping (Output) -> Bool) -> Publishers.PrefixWhile<Self> {
        Publishers.PrefixWhile(upstream: self, predicate: predicate)
    }

    /// Like `prefix(while:)`, with a predicate that may throw; a thrown error fails the stream.
    public func tryPrefix(while predicate: @escaping (Output) throws -> Bool) -> Publishers.TryPrefixWhile<Self> {
        Publishers.TryPrefixWhile(upstream: self, predicate: predicate)
    }
}
