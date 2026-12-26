// map, tryMap, map over key paths and replaceNil: operators that turn each value into another one.

extension Publishers {
    /// A publisher that passes each upstream value through a closure. Demand and completion pass through unchanged.
    public struct Map<Upstream: Publisher, Output>: Publisher {
        public typealias Failure = Upstream.Failure

        /// The publisher whose values are transformed.
        public let upstream: Upstream
        /// Turns an upstream value into the value sent downstream.
        public let transform: (Upstream.Output) -> Output

        public init(upstream: Upstream, transform: @escaping (Upstream.Output) -> Output) {
            self.upstream = upstream
            self.transform = transform
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Inner(downstream: subscriber, transform: transform))
        }

        final class Inner<Downstream: Subscriber>: OperatorSubscription<Upstream.Output, Upstream.Failure, Downstream>
        where Downstream.Input == Output, Downstream.Failure == Upstream.Failure {
            private let transform: (Upstream.Output) -> Output

            init(downstream: Downstream, transform: @escaping (Upstream.Output) -> Output) {
                self.transform = transform
                super.init(downstream: downstream)
            }

            override var description: String { "Map" }

            override func receiveUpstream(_ input: Upstream.Output) -> Subscribers.Demand {
                downstream.receive(transform(input))
            }

            override func receiveUpstream(completion: Subscribers.Completion<Upstream.Failure>) {
                forward(completion)
            }
        }
    }

    /// A publisher that passes each upstream value through a closure that may throw. A thrown error cancels upstream
    /// and fails the stream with that error.
    public struct TryMap<Upstream: Publisher, Output>: Publisher {
        public typealias Failure = Error

        public let upstream: Upstream
        public let transform: (Upstream.Output) throws -> Output

        public init(upstream: Upstream, transform: @escaping (Upstream.Output) throws -> Output) {
            self.upstream = upstream
            self.transform = transform
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Inner(downstream: subscriber, transform: transform))
        }

        final class Inner<Downstream: Subscriber>: OperatorSubscription<Upstream.Output, Upstream.Failure, Downstream>
        where Downstream.Input == Output, Downstream.Failure == Error {
            private let transform: (Upstream.Output) throws -> Output

            init(downstream: Downstream, transform: @escaping (Upstream.Output) throws -> Output) {
                self.transform = transform
                super.init(downstream: downstream)
            }

            override var description: String { "TryMap" }

            override func receiveUpstream(_ input: Upstream.Output) -> Subscribers.Demand {
                let output: Output
                do {
                    output = try transform(input)
                } catch {
                    terminate(with: .failure(error))
                    return .none
                }
                return downstream.receive(output)
            }

            override func receiveUpstream(completion: Subscribers.Completion<Upstream.Failure>) {
                downstream.receive(completion: completion.mapError { $0 })
            }
        }
    }

    /// A publisher that sends the value at one key path of each upstream value.
    public struct MapKeyPath<Upstream: Publisher, Output>: Publisher {
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let keyPath: KeyPath<Upstream.Output, Output>

        public init(upstream: Upstream, keyPath: KeyPath<Upstream.Output, Output>) {
            self.upstream = upstream
            self.keyPath = keyPath
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let keyPath = keyPath
            upstream.subscribe(Map<Upstream, Output>.Inner(downstream: subscriber, transform: { $0[keyPath: keyPath] }))
        }
    }

    /// A publisher that sends the values at two key paths of each upstream value, as a tuple.
    public struct MapKeyPath2<Upstream: Publisher, Output0, Output1>: Publisher {
        public typealias Output = (Output0, Output1)
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let keyPath0: KeyPath<Upstream.Output, Output0>
        public let keyPath1: KeyPath<Upstream.Output, Output1>

        public init(
            upstream: Upstream,
            keyPath0: KeyPath<Upstream.Output, Output0>,
            keyPath1: KeyPath<Upstream.Output, Output1>
        ) {
            self.upstream = upstream
            self.keyPath0 = keyPath0
            self.keyPath1 = keyPath1
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let (keyPath0, keyPath1) = (keyPath0, keyPath1)
            upstream.subscribe(
                Map<Upstream, Output>.Inner(downstream: subscriber, transform: { ($0[keyPath: keyPath0], $0[keyPath: keyPath1]) })
            )
        }
    }

    /// A publisher that sends the values at three key paths of each upstream value, as a tuple.
    public struct MapKeyPath3<Upstream: Publisher, Output0, Output1, Output2>: Publisher {
        public typealias Output = (Output0, Output1, Output2)
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let keyPath0: KeyPath<Upstream.Output, Output0>
        public let keyPath1: KeyPath<Upstream.Output, Output1>
        public let keyPath2: KeyPath<Upstream.Output, Output2>

        public init(
            upstream: Upstream,
            keyPath0: KeyPath<Upstream.Output, Output0>,
            keyPath1: KeyPath<Upstream.Output, Output1>,
            keyPath2: KeyPath<Upstream.Output, Output2>
        ) {
            self.upstream = upstream
            self.keyPath0 = keyPath0
            self.keyPath1 = keyPath1
            self.keyPath2 = keyPath2
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let (keyPath0, keyPath1, keyPath2) = (keyPath0, keyPath1, keyPath2)
            upstream.subscribe(
                Map<Upstream, Output>.Inner(
                    downstream: subscriber,
                    transform: { ($0[keyPath: keyPath0], $0[keyPath: keyPath1], $0[keyPath: keyPath2]) }
                )
            )
        }
    }
}

extension Publisher {
    /// Transforms each value with `transform`.
    public func map<T>(_ transform: @escaping (Output) -> T) -> Publishers.Map<Self, T> {
        Publishers.Map(upstream: self, transform: transform)
    }

    /// Transforms each value with a closure that may throw; a thrown error fails the stream.
    public func tryMap<T>(_ transform: @escaping (Output) throws -> T) -> Publishers.TryMap<Self, T> {
        Publishers.TryMap(upstream: self, transform: transform)
    }

    /// Sends the value at `keyPath` of each value.
    public func map<T>(_ keyPath: KeyPath<Output, T>) -> Publishers.MapKeyPath<Self, T> {
        Publishers.MapKeyPath(upstream: self, keyPath: keyPath)
    }

    /// Sends the values at two key paths of each value, as a tuple.
    public func map<T0, T1>(
        _ keyPath0: KeyPath<Output, T0>,
        _ keyPath1: KeyPath<Output, T1>
    ) -> Publishers.MapKeyPath2<Self, T0, T1> {
        Publishers.MapKeyPath2(upstream: self, keyPath0: keyPath0, keyPath1: keyPath1)
    }

    /// Sends the values at three key paths of each value, as a tuple.
    public func map<T0, T1, T2>(
        _ keyPath0: KeyPath<Output, T0>,
        _ keyPath1: KeyPath<Output, T1>,
        _ keyPath2: KeyPath<Output, T2>
    ) -> Publishers.MapKeyPath3<Self, T0, T1, T2> {
        Publishers.MapKeyPath3(upstream: self, keyPath0: keyPath0, keyPath1: keyPath1, keyPath2: keyPath2)
    }

    /// Replaces each nil value with `output`.
    public func replaceNil<T>(with output: T) -> Publishers.Map<Self, T> where Output == T? {
        Publishers.Map(upstream: self, transform: { $0 ?? output })
    }
}

extension Publishers.Map {
    /// One map that runs this map's transform and then `transform`.
    public func map<T>(_ transform: @escaping (Output) -> T) -> Publishers.Map<Upstream, T> {
        let first = self.transform
        return Publishers.Map(upstream: upstream, transform: { transform(first($0)) })
    }

    /// One throwing map that runs this map's transform and then `transform`.
    public func tryMap<T>(_ transform: @escaping (Output) throws -> T) -> Publishers.TryMap<Upstream, T> {
        let first = self.transform
        return Publishers.TryMap(upstream: upstream, transform: { try transform(first($0)) })
    }
}

extension Publishers.TryMap {
    /// One throwing map that runs this map's transform and then `transform`.
    public func map<T>(_ transform: @escaping (Output) -> T) -> Publishers.TryMap<Upstream, T> {
        let first = self.transform
        return Publishers.TryMap(upstream: upstream, transform: { transform(try first($0)) })
    }

    /// One throwing map that runs this map's transform and then `transform`.
    public func tryMap<T>(_ transform: @escaping (Output) throws -> T) -> Publishers.TryMap<Upstream, T> {
        let first = self.transform
        return Publishers.TryMap(upstream: upstream, transform: { try transform(try first($0)) })
    }
}
