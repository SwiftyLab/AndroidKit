// first, first(where:), tryFirst(where:), last, last(where:) and tryLast(where:): send one value picked from the
// stream.

extension Publishers {
    /// A publisher that sends the first upstream value and finishes, cancelling upstream. An empty stream just
    /// finishes.
    public struct First<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream

        public init(upstream: Upstream) { self.upstream = upstream }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Publishers.picking(subscriber, name: "First", stopAtMatch: true, mapFailure: { $0 }) { _ in .success(true) })
        }
    }

    /// A publisher that sends the first upstream value `predicate` accepts and finishes, cancelling upstream. If
    /// upstream finishes first, it just finishes.
    public struct FirstWhere<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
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
                Publishers.picking(subscriber, name: "FirstWhere", stopAtMatch: true, mapFailure: { $0 }) { .success(predicate($0)) }
            )
        }
    }

    /// Like `FirstWhere`, with a predicate that may throw. A thrown error cancels upstream and fails the stream.
    public struct TryFirstWhere<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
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
                Publishers.picking(subscriber, name: "TryFirstWhere", stopAtMatch: true, mapFailure: { $0 }) { value in
                    Result { try predicate(value) }
                }
            )
        }
    }

    /// A publisher that sends the last upstream value once upstream finishes. An empty stream just finishes.
    public struct Last<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream

        public init(upstream: Upstream) { self.upstream = upstream }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Publishers.picking(subscriber, name: "Last", stopAtMatch: false, mapFailure: { $0 }) { _ in .success(true) })
        }
    }

    /// A publisher that sends, once upstream finishes, the last upstream value `predicate` accepted. If none was
    /// accepted, it just finishes.
    public struct LastWhere<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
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
                Publishers.picking(subscriber, name: "LastWhere", stopAtMatch: false, mapFailure: { $0 }) { .success(predicate($0)) }
            )
        }
    }

    /// Like `LastWhere`, with a predicate that may throw. A thrown error cancels upstream and fails the stream.
    public struct TryLastWhere<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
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
                Publishers.picking(subscriber, name: "TryLastWhere", stopAtMatch: false, mapFailure: { $0 }) { value in
                    Result { try predicate(value) }
                }
            )
        }
    }

    /// A reducer that keeps a value `isMatch` accepts: the first one (stopping upstream there) when `stopAtMatch`,
    /// otherwise the latest one seen before upstream finishes.
    fileprivate static func picking<UpstreamFailure: Error, Downstream: Subscriber>(
        _ downstream: Downstream,
        name: String,
        stopAtMatch: Bool,
        mapFailure: @escaping (UpstreamFailure) -> Downstream.Failure,
        isMatch: @escaping (Downstream.Input) -> Result<Bool, Downstream.Failure>
    ) -> ClosureReducer<Downstream.Input, UpstreamFailure, Downstream, Downstream.Input?> {
        ClosureReducer(
            downstream: downstream,
            name: name,
            initial: nil,
            mapFailure: mapFailure,
            step: { picked, value in
                switch isMatch(value) {
                case .success(false):
                    return .proceed
                case .success(true):
                    picked = value
                    return stopAtMatch ? .finish : .proceed
                case .failure(let error):
                    return .fail(error)
                }
            },
            output: { $0 }
        )
    }
}

extension Publishers.First: Equatable where Upstream: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.upstream == rhs.upstream }
}
extension Publishers.Last: Equatable where Upstream: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.upstream == rhs.upstream }
}

extension Publisher {
    /// Sends the first value and finishes.
    public func first() -> Publishers.First<Self> {
        Publishers.First(upstream: self)
    }

    /// Sends the first value `predicate` accepts and finishes.
    public func first(where predicate: @escaping (Output) -> Bool) -> Publishers.FirstWhere<Self> {
        Publishers.FirstWhere(upstream: self, predicate: predicate)
    }

    /// Like `first(where:)`, with a predicate that may throw; a thrown error fails the stream.
    public func tryFirst(where predicate: @escaping (Output) throws -> Bool) -> Publishers.TryFirstWhere<Self> {
        Publishers.TryFirstWhere(upstream: self, predicate: predicate)
    }

    /// Sends the last value once the stream finishes.
    public func last() -> Publishers.Last<Self> {
        Publishers.Last(upstream: self)
    }

    /// Sends the last value `predicate` accepted, once the stream finishes.
    public func last(where predicate: @escaping (Output) -> Bool) -> Publishers.LastWhere<Self> {
        Publishers.LastWhere(upstream: self, predicate: predicate)
    }

    /// Like `last(where:)`, with a predicate that may throw; a thrown error fails the stream.
    public func tryLast(where predicate: @escaping (Output) throws -> Bool) -> Publishers.TryLastWhere<Self> {
        Publishers.TryLastWhere(upstream: self, predicate: predicate)
    }
}
