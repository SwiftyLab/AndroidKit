// compactMap and tryCompactMap: transform each value and drop the ones that become nil.

extension Publishers {
    /// A publisher that transforms each upstream value and sends only the non-nil results. Each dropped value is
    /// replaced by asking upstream for one more, so the subscriber's demand is still met.
    public struct CompactMap<Upstream: Publisher, Output>: Publisher {
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let transform: (Upstream.Output) -> Output?

        public init(upstream: Upstream, transform: @escaping (Upstream.Output) -> Output?) {
            self.upstream = upstream
            self.transform = transform
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Inner(downstream: subscriber, transform: transform))
        }

        final class Inner<Downstream: Subscriber>: OperatorSubscription<Upstream.Output, Upstream.Failure, Downstream>
        where Downstream.Input == Output, Downstream.Failure == Upstream.Failure {
            private let transform: (Upstream.Output) -> Output?

            init(downstream: Downstream, transform: @escaping (Upstream.Output) -> Output?) {
                self.transform = transform
                super.init(downstream: downstream)
            }

            override var description: String { "CompactMap" }

            override func receiveUpstream(_ input: Upstream.Output) -> Subscribers.Demand {
                guard let output = transform(input) else { return .max(1) }
                return downstream.receive(output)
            }

            override func receiveUpstream(completion: Subscribers.Completion<Upstream.Failure>) {
                forward(completion)
            }
        }
    }

    /// A publisher that transforms each upstream value with a closure that may throw and sends only the non-nil
    /// results. A thrown error cancels upstream and fails the stream.
    public struct TryCompactMap<Upstream: Publisher, Output>: Publisher {
        public typealias Failure = Error

        public let upstream: Upstream
        public let transform: (Upstream.Output) throws -> Output?

        public init(upstream: Upstream, transform: @escaping (Upstream.Output) throws -> Output?) {
            self.upstream = upstream
            self.transform = transform
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Inner(downstream: subscriber, transform: transform))
        }

        final class Inner<Downstream: Subscriber>: OperatorSubscription<Upstream.Output, Upstream.Failure, Downstream>
        where Downstream.Input == Output, Downstream.Failure == Error {
            private let transform: (Upstream.Output) throws -> Output?

            init(downstream: Downstream, transform: @escaping (Upstream.Output) throws -> Output?) {
                self.transform = transform
                super.init(downstream: downstream)
            }

            override var description: String { "TryCompactMap" }

            override func receiveUpstream(_ input: Upstream.Output) -> Subscribers.Demand {
                let output: Output?
                do {
                    output = try transform(input)
                } catch {
                    terminate(with: .failure(error))
                    return .none
                }
                guard let output else { return .max(1) }
                return downstream.receive(output)
            }

            override func receiveUpstream(completion: Subscribers.Completion<Upstream.Failure>) {
                downstream.receive(completion: completion.mapError { $0 })
            }
        }
    }
}

extension Publisher {
    /// Transforms each value and sends only the results that aren't nil.
    public func compactMap<T>(_ transform: @escaping (Output) -> T?) -> Publishers.CompactMap<Self, T> {
        Publishers.CompactMap(upstream: self, transform: transform)
    }

    /// Transforms each value with a closure that may throw and sends only the results that aren't nil.
    public func tryCompactMap<T>(_ transform: @escaping (Output) throws -> T?) -> Publishers.TryCompactMap<Self, T> {
        Publishers.TryCompactMap(upstream: self, transform: transform)
    }
}

extension Publishers.CompactMap {
    /// One compact map that runs this one's transform and then `transform`.
    public func compactMap<T>(_ transform: @escaping (Output) -> T?) -> Publishers.CompactMap<Upstream, T> {
        let first = self.transform
        return Publishers.CompactMap(upstream: upstream, transform: { first($0).flatMap(transform) })
    }

    /// One compact map that runs this one's transform and then `transform` on the values it keeps.
    public func map<T>(_ transform: @escaping (Output) -> T) -> Publishers.CompactMap<Upstream, T> {
        let first = self.transform
        return Publishers.CompactMap(upstream: upstream, transform: { first($0).map(transform) })
    }
}

extension Publishers.TryCompactMap {
    /// One throwing compact map that runs this one's transform and then `transform`.
    public func compactMap<T>(_ transform: @escaping (Output) throws -> T?) -> Publishers.TryCompactMap<Upstream, T> {
        let first = self.transform
        return Publishers.TryCompactMap(upstream: upstream, transform: { try first($0).flatMap(transform) })
    }
}
