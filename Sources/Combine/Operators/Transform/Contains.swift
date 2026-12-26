// contains, contains(where:), tryContains(where:) and allSatisfy, tryAllSatisfy: answer a yes-or-no question
// about the stream with one Bool, stopping upstream as soon as the answer is known.

extension Publishers {
    /// A publisher that sends true and cancels upstream as soon as upstream sends `output`, or false when upstream
    /// finishes without it.
    public struct Contains<Upstream: Publisher>: Publisher where Upstream.Output: Equatable {
        public typealias Output = Bool
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        /// The value looked for.
        public let output: Upstream.Output

        public init(upstream: Upstream, output: Upstream.Output) {
            self.upstream = upstream
            self.output = output
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let output = output
            upstream.subscribe(
                Publishers.searching(subscriber, name: "Contains", answerWhenFound: true, mapFailure: { $0 }) {
                    .success($0 == output)
                }
            )
        }
    }

    /// A publisher that sends true and cancels upstream as soon as `predicate` accepts a value, or false when
    /// upstream finishes first.
    public struct ContainsWhere<Upstream: Publisher>: Publisher {
        public typealias Output = Bool
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let predicate: (Upstream.Output) -> Bool

        public init(upstream: Upstream, predicate: @escaping (Upstream.Output) -> Bool) {
            self.upstream = upstream
            self.predicate = predicate
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let predicate = predicate
            upstream.subscribe(
                Publishers.searching(subscriber, name: "ContainsWhere", answerWhenFound: true, mapFailure: { $0 }) {
                    .success(predicate($0))
                }
            )
        }
    }

    /// Like `ContainsWhere`, with a predicate that may throw. A thrown error cancels upstream and fails the stream.
    public struct TryContainsWhere<Upstream: Publisher>: Publisher {
        public typealias Output = Bool
        public typealias Failure = Error

        public let upstream: Upstream
        public let predicate: (Upstream.Output) throws -> Bool

        public init(upstream: Upstream, predicate: @escaping (Upstream.Output) throws -> Bool) {
            self.upstream = upstream
            self.predicate = predicate
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let predicate = predicate
            upstream.subscribe(
                Publishers.searching(subscriber, name: "TryContainsWhere", answerWhenFound: true, mapFailure: { $0 }) {
                    value in Result { try predicate(value) }
                }
            )
        }
    }

    /// A publisher that sends false and cancels upstream as soon as `predicate` rejects a value, or true when
    /// upstream finishes first (so true for an empty stream).
    public struct AllSatisfy<Upstream: Publisher>: Publisher {
        public typealias Output = Bool
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let predicate: (Upstream.Output) -> Bool

        public init(upstream: Upstream, predicate: @escaping (Upstream.Output) -> Bool) {
            self.upstream = upstream
            self.predicate = predicate
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let predicate = predicate
            upstream.subscribe(
                Publishers.searching(subscriber, name: "AllSatisfy", answerWhenFound: false, mapFailure: { $0 }) {
                    .success(!predicate($0))
                }
            )
        }
    }

    /// Like `AllSatisfy`, with a predicate that may throw. A thrown error cancels upstream and fails the stream.
    public struct TryAllSatisfy<Upstream: Publisher>: Publisher {
        public typealias Output = Bool
        public typealias Failure = Error

        public let upstream: Upstream
        public let predicate: (Upstream.Output) throws -> Bool

        public init(upstream: Upstream, predicate: @escaping (Upstream.Output) throws -> Bool) {
            self.upstream = upstream
            self.predicate = predicate
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let predicate = predicate
            upstream.subscribe(
                Publishers.searching(subscriber, name: "TryAllSatisfy", answerWhenFound: false, mapFailure: { $0 }) {
                    value in Result { try !predicate(value) }
                }
            )
        }
    }

    /// A reducer that looks for the first value `isMatch` accepts: on a match it stops with `answerWhenFound`,
    /// and if upstream finishes first it sends the opposite.
    fileprivate static func searching<Input, UpstreamFailure: Error, Downstream: Subscriber>(
        _ downstream: Downstream,
        name: String,
        answerWhenFound: Bool,
        mapFailure: @escaping (UpstreamFailure) -> Downstream.Failure,
        isMatch: @escaping (Input) -> Result<Bool, Downstream.Failure>
    ) -> ClosureReducer<Input, UpstreamFailure, Downstream, Bool> where Downstream.Input == Bool {
        ClosureReducer(
            downstream: downstream,
            name: name,
            initial: !answerWhenFound,
            mapFailure: mapFailure,
            step: { answer, value in
                switch isMatch(value) {
                case .success(false):
                    return .proceed
                case .success(true):
                    answer = answerWhenFound
                    return .finish
                case .failure(let error):
                    return .fail(error)
                }
            },
            output: { $0 }
        )
    }
}

extension Publishers.Contains: Equatable where Upstream: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.upstream == rhs.upstream && lhs.output == rhs.output }
}

extension Publisher where Output: Equatable {
    /// Sends whether the stream contains `output`, stopping as soon as it appears.
    public func contains(_ output: Output) -> Publishers.Contains<Self> {
        Publishers.Contains(upstream: self, output: output)
    }
}

extension Publisher {
    /// Sends whether any value satisfies `predicate`, stopping at the first that does.
    public func contains(where predicate: @escaping (Output) -> Bool) -> Publishers.ContainsWhere<Self> {
        Publishers.ContainsWhere(upstream: self, predicate: predicate)
    }

    /// Like `contains(where:)`, with a predicate that may throw; a thrown error fails the stream.
    public func tryContains(where predicate: @escaping (Output) throws -> Bool) -> Publishers.TryContainsWhere<Self> {
        Publishers.TryContainsWhere(upstream: self, predicate: predicate)
    }

    /// Sends whether every value satisfies `predicate`, stopping at the first that doesn't.
    public func allSatisfy(_ predicate: @escaping (Output) -> Bool) -> Publishers.AllSatisfy<Self> {
        Publishers.AllSatisfy(upstream: self, predicate: predicate)
    }

    /// Like `allSatisfy(_:)`, with a predicate that may throw; a thrown error fails the stream.
    public func tryAllSatisfy(_ predicate: @escaping (Output) throws -> Bool) -> Publishers.TryAllSatisfy<Self> {
        Publishers.TryAllSatisfy(upstream: self, predicate: predicate)
    }
}
