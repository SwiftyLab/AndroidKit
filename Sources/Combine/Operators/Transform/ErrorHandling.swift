// Operators that change how a stream fails: mapError, setFailureType, replaceError, replaceEmpty, catch,
// tryCatch, retry and assertNoFailure.

extension Publishers {
    /// A publisher that transforms upstream's failure with a closure. Values and demand pass through unchanged.
    public struct MapError<Upstream: Publisher, Failure: Error>: Publisher {
        public typealias Output = Upstream.Output

        public let upstream: Upstream
        public let transform: (Upstream.Failure) -> Failure

        public init(upstream: Upstream, transform: @escaping (Upstream.Failure) -> Failure) {
            self.upstream = upstream
            self.transform = transform
        }

        /// The same as `init(upstream:transform:)`, with the closure unlabelled.
        public init(upstream: Upstream, _ map: @escaping (Upstream.Failure) -> Failure) {
            self.init(upstream: upstream, transform: map)
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Inner(downstream: subscriber, transform: transform))
        }

        // Inside the subscription `Failure` names its upstream failure type, so the new one is spelled
        // `Downstream.Failure`.
        final class Inner<Downstream: Subscriber>: OperatorSubscription<Output, Upstream.Failure, Downstream>
        where Downstream.Input == Output {
            private let transform: (Upstream.Failure) -> Downstream.Failure

            init(downstream: Downstream, transform: @escaping (Upstream.Failure) -> Downstream.Failure) {
                self.transform = transform
                super.init(downstream: downstream)
            }

            override var description: String { "MapError" }

            override func receiveUpstream(_ input: Output) -> Subscribers.Demand { downstream.receive(input) }

            override func receiveUpstream(completion: Subscribers.Completion<Upstream.Failure>) {
                downstream.receive(completion: completion.mapError(transform))
            }
        }
    }

    /// A publisher that presents a publisher that can't fail as one with another failure type, so it can be
    /// combined with publishers that can.
    public struct SetFailureType<Upstream: Publisher, Failure: Error>: Publisher where Upstream.Failure == Never {
        public typealias Output = Upstream.Output

        public let upstream: Upstream

        public init(upstream: Upstream) { self.upstream = upstream }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            upstream.subscribe(Inner(downstream: subscriber))
        }

        /// The same publisher with a different failure type.
        public func setFailureType<E: Error>(to failure: E.Type) -> SetFailureType<Upstream, E> {
            SetFailureType<Upstream, E>(upstream: upstream)
        }

        final class Inner<Downstream: Subscriber>: OperatorSubscription<Output, Never, Downstream>
        where Downstream.Input == Output {
            override var description: String { "SetFailureType" }

            override func receiveUpstream(_ input: Output) -> Subscribers.Demand { downstream.receive(input) }

            override func receiveUpstream(completion: Subscribers.Completion<Never>) {
                downstream.receive(completion: completion.eraseNeverFailure())
            }
        }
    }

    /// A publisher that passes values through and ends a failed stream with `output` instead of the failure.
    public struct ReplaceError<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Never

        public let upstream: Upstream
        /// The value sent in place of a failure.
        public let output: Upstream.Output

        public init(upstream: Upstream, output: Output) {
            self.upstream = upstream
            self.output = output
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let output = output
            upstream.subscribe(
                FinalValueSubscription<Upstream.Failure, S>(downstream: subscriber, name: "ReplaceError") { completion, _ in
                    switch completion {
                    case .finished: return .complete(.finished)
                    case .failure: return .send(output)
                    }
                }
            )
        }
    }

    /// A publisher that passes values through and, if upstream finishes without sending any, sends `output` before
    /// finishing. A failure is passed on unchanged.
    public struct ReplaceEmpty<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        /// The value sent when the stream is empty.
        public let output: Upstream.Output

        public init(upstream: Upstream, output: Output) {
            self.upstream = upstream
            self.output = output
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let output = output
            upstream.subscribe(
                FinalValueSubscription<Upstream.Failure, S>(downstream: subscriber, name: "ReplaceEmpty") { completion, sawValue in
                    switch completion {
                    case .finished: return sawValue ? .complete(.finished) : .send(output)
                    case .failure(let error): return .complete(.failure(error))
                    }
                }
            )
        }
    }

    /// A publisher that, when upstream fails, carries on with the publisher `handler` returns for the error. The
    /// demand still outstanding is asked of the new publisher.
    public struct Catch<Upstream: Publisher, NewPublisher: Publisher>: Publisher
    where Upstream.Output == NewPublisher.Output {
        public typealias Output = Upstream.Output
        public typealias Failure = NewPublisher.Failure

        public let upstream: Upstream
        public let handler: (Upstream.Failure) -> NewPublisher

        public init(upstream: Upstream, handler: @escaping (Upstream.Failure) -> NewPublisher) {
            self.upstream = upstream
            self.handler = handler
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let chain = FallbackSubscription(downstream: subscriber, name: "Catch")
            let handler = handler
            chain.subscribe(to: upstream) { error in
                chain.subscribe(to: handler(error)) { chain.fail(.failure($0)) }
            }
        }
    }

    /// Like `Catch`, with a handler that may throw. A thrown error fails the stream; so does a failure of the
    /// replacement publisher.
    public struct TryCatch<Upstream: Publisher, NewPublisher: Publisher>: Publisher
    where Upstream.Output == NewPublisher.Output {
        public typealias Output = Upstream.Output
        public typealias Failure = Error

        public let upstream: Upstream
        public let handler: (Upstream.Failure) throws -> NewPublisher

        public init(upstream: Upstream, handler: @escaping (Upstream.Failure) throws -> NewPublisher) {
            self.upstream = upstream
            self.handler = handler
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let chain = FallbackSubscription(downstream: subscriber, name: "TryCatch")
            let handler = handler
            chain.subscribe(to: upstream) { error in
                let replacement: NewPublisher
                do {
                    replacement = try handler(error)
                } catch {
                    chain.fail(.failure(error))
                    return
                }
                chain.subscribe(to: replacement) { chain.fail(.failure($0)) }
            }
        }
    }

    /// A publisher that subscribes to upstream again when it fails, up to `retries` more times (without limit when
    /// nil), and passes on the failure once the attempts run out. The demand still outstanding carries over to
    /// each new attempt.
    ///
    /// A new attempt starts from inside the failing one, so a publisher that fails synchronously nests one call
    /// deeper per attempt; keep the number of attempts modest for such publishers.
    public struct Retry<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        /// How many times to subscribe again after a failure; nil for no limit.
        public let retries: Int?

        public init(upstream: Upstream, retries: Int?) {
            self.upstream = upstream
            self.retries = retries
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            Self.attempt(upstream, remaining: retries, chain: FallbackSubscription(downstream: subscriber, name: "Retry"))
        }

        private static func attempt<Downstream: Subscriber>(
            _ upstream: Upstream,
            remaining: Int?,
            chain: FallbackSubscription<Downstream>
        ) where Downstream.Input == Output, Downstream.Failure == Failure {
            chain.subscribe(to: upstream) { error in
                switch remaining {
                case nil:
                    attempt(upstream, remaining: nil, chain: chain)
                case let count? where count > 0:
                    attempt(upstream, remaining: count - 1, chain: chain)
                default:
                    chain.fail(.failure(error))
                }
            }
        }
    }

    /// A publisher that stops the process with a fatal error if upstream fails, for streams that must never fail.
    public struct AssertNoFailure<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Never

        public let upstream: Upstream
        /// Text put before the error in the fatal error's message.
        public let prefix: String
        public let file: StaticString
        public let line: UInt

        public init(upstream: Upstream, prefix: String, file: StaticString, line: UInt) {
            self.upstream = upstream
            self.prefix = prefix
            self.file = file
            self.line = line
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let (prefix, file, line) = (prefix, file, line)
            upstream.subscribe(
                MapError<Upstream, Never>.Inner(downstream: subscriber, transform: { error in
                    let label = prefix.isEmpty ? "" : "\(prefix): "
                    fatalError("\(label)Publisher failed although it was asserted not to: \(error)", file: file, line: line)
                })
            )
        }
    }
}

extension Publishers.SetFailureType: Equatable where Upstream: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.upstream == rhs.upstream }
}
extension Publishers.ReplaceError: Equatable where Upstream: Equatable, Upstream.Output: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.upstream == rhs.upstream && lhs.output == rhs.output }
}
extension Publishers.ReplaceEmpty: Equatable where Upstream: Equatable, Upstream.Output: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.upstream == rhs.upstream && lhs.output == rhs.output }
}
extension Publishers.Retry: Equatable where Upstream: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.upstream == rhs.upstream && lhs.retries == rhs.retries }
}

extension Publisher {
    /// Transforms the failure with `transform`.
    public func mapError<E: Error>(_ transform: @escaping (Failure) -> E) -> Publishers.MapError<Self, E> {
        Publishers.MapError(upstream: self, transform: transform)
    }

    /// Ends a failed stream with `output` instead of the failure.
    public func replaceError(with output: Output) -> Publishers.ReplaceError<Self> {
        Publishers.ReplaceError(upstream: self, output: output)
    }

    /// Sends `output` if the stream finishes without sending any value.
    public func replaceEmpty(with output: Output) -> Publishers.ReplaceEmpty<Self> {
        Publishers.ReplaceEmpty(upstream: self, output: output)
    }

    /// Carries on with the publisher `handler` returns when the stream fails.
    public func `catch`<P: Publisher>(_ handler: @escaping (Failure) -> P) -> Publishers.Catch<Self, P>
    where Output == P.Output {
        Publishers.Catch(upstream: self, handler: handler)
    }

    /// Like `catch(_:)`, with a handler that may throw; a thrown error fails the stream.
    public func tryCatch<P: Publisher>(_ handler: @escaping (Failure) throws -> P) -> Publishers.TryCatch<Self, P>
    where Output == P.Output {
        Publishers.TryCatch(upstream: self, handler: handler)
    }

    /// Subscribes again, up to `retries` more times, when the stream fails.
    public func retry(_ retries: Int) -> Publishers.Retry<Self> {
        Publishers.Retry(upstream: self, retries: retries)
    }

    /// Stops the process with a fatal error if the stream fails. `prefix` starts the error message.
    public func assertNoFailure(
        _ prefix: String = "",
        file: StaticString = #file,
        line: UInt = #line
    ) -> Publishers.AssertNoFailure<Self> {
        Publishers.AssertNoFailure(upstream: self, prefix: prefix, file: file, line: line)
    }
}

extension Publisher where Failure == Never {
    /// Presents this publisher, which can't fail, as one with the failure type `failureType`.
    public func setFailureType<E: Error>(to failureType: E.Type) -> Publishers.SetFailureType<Self, E> {
        Publishers.SetFailureType(upstream: self)
    }
}
