// buffer(size:prefetch:whenFull:): holds upstream values until the subscriber asks for them.

extension Publishers {
    /// When a buffer asks upstream for values.
    public enum PrefetchStrategy: Equatable, Hashable, Sendable {
        /// Asks for `size` values when subscribed, and one more each time a buffered value goes downstream.
        case keepFull
        /// Asks for every value when subscribed and keeps up to `size` of them until downstream wants them.
        case byRequest

        public static func == (a: Publishers.PrefetchStrategy, b: Publishers.PrefetchStrategy) -> Bool {
            switch (a, b) {
            case (.keepFull, .keepFull), (.byRequest, .byRequest): return true
            default: return false
            }
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(self == .keepFull ? 0 : 1)
        }
    }

    /// What a full buffer does with one more value.
    public enum BufferingStrategy<Failure: Error> {
        /// Drops the value that just arrived.
        case dropNewest
        /// Drops the oldest buffered value to make room.
        case dropOldest
        /// Fails with the closure's error once the values already buffered have been delivered.
        case customError(() -> Failure)
    }

    /// A publisher that keeps up to `size` upstream values until downstream has demand for them.
    public struct Buffer<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        /// The most values the buffer holds.
        public let size: Int
        public let prefetch: Publishers.PrefetchStrategy
        public let whenFull: Publishers.BufferingStrategy<Publishers.Buffer<Upstream>.Failure>

        public init(
            upstream: Upstream,
            size: Int,
            prefetch: Publishers.PrefetchStrategy,
            whenFull: Publishers.BufferingStrategy<Publishers.Buffer<Upstream>.Failure>
        ) {
            self.upstream = upstream
            self.size = size
            self.prefetch = prefetch
            self.whenFull = whenFull
        }

        public func receive<S: Subscriber>(subscriber: S) where Upstream.Failure == S.Failure, Upstream.Output == S.Input {
            upstream.subscribe(Inner(downstream: subscriber, size: Swift.max(size, 0), prefetch: prefetch, whenFull: whenFull))
        }

        final class Inner<Downstream: Subscriber>: OperatorSubscription<Upstream.Output, Failure, Downstream>
        where Downstream.Input == Output, Downstream.Failure == Failure {
            private let size: Int
            private let prefetch: Publishers.PrefetchStrategy
            private let whenFull: Publishers.BufferingStrategy<Failure>
            // Guarded by `lock`.
            private var buffer: [Output] = []
            private var demand = DemandCounter()
            private var completion: Subscribers.Completion<Failure>?
            private var completed = false
            private var draining = false

            init(downstream: Downstream, size: Int, prefetch: Publishers.PrefetchStrategy, whenFull: Publishers.BufferingStrategy<Failure>) {
                self.size = size
                self.prefetch = prefetch
                self.whenFull = whenFull
                super.init(downstream: downstream)
            }

            override var description: String { "Buffer" }

            override func didSubscribe() {
                downstream.receive(subscription: self)
                switch prefetch {
                case .keepFull: requestUpstream(.max(size))
                case .byRequest: requestUpstream(.unlimited)
                }
            }

            override func request(_ more: Subscribers.Demand) {
                guard more > 0 else { return }
                lock.withLock { demand.add(more) }
                drain()
            }

            override func receiveUpstream(_ input: Output) -> Subscribers.Demand {
                var failure: Failure?
                lock.withLock {
                    guard completion == nil else { return }
                    if buffer.count < size {
                        buffer.append(input)
                        return
                    }
                    switch whenFull {
                    case .dropNewest:
                        break
                    case .dropOldest:
                        if !buffer.isEmpty { buffer.removeFirst() }
                        if size > 0 { buffer.append(input) }
                    case .customError(let makeError):
                        let error = makeError()
                        completion = .failure(error)
                        failure = error
                    }
                }
                if failure != nil {
                    // Stops upstream; what's buffered still goes downstream before the failure.
                    cancel()
                }
                drain()
                return .none
            }

            override func receiveUpstream(completion: Subscribers.Completion<Failure>) {
                lock.withLock {
                    if self.completion == nil { self.completion = completion }
                    // A failure from upstream drops what's buffered, as other operators do.
                    if case .failure = completion { buffer.removeAll() }
                }
                drain()
            }

            override func didTerminate() {
                // Cancelled from downstream: nothing more is delivered.
                lock.withLock {
                    if completion == nil {
                        buffer.removeAll()
                        completed = true
                    }
                }
            }

            /// Sends buffered values while there's demand, then the completion once the buffer is empty.
            private func drain() {
                lock.lock()
                guard !draining else {
                    lock.unlock()
                    return
                }
                draining = true
                while true {
                    if !completed, !buffer.isEmpty, demand.consumeOne() {
                        let value = buffer.removeFirst()
                        lock.unlock()
                        let more = downstream.receive(value)
                        if prefetch == .keepFull { requestUpstream(.max(1)) }
                        lock.lock()
                        demand.add(more)
                        continue
                    }
                    if !completed, buffer.isEmpty, let completion {
                        completed = true
                        draining = false
                        lock.unlock()
                        downstream.receive(completion: completion)
                        return
                    }
                    draining = false
                    lock.unlock()
                    return
                }
            }
        }
    }
}

extension Publisher {
    /// Keeps up to `size` values for a subscriber that asks for them more slowly than they arrive.
    public func buffer(
        size: Int,
        prefetch: Publishers.PrefetchStrategy,
        whenFull: Publishers.BufferingStrategy<Self.Failure>
    ) -> Publishers.Buffer<Self> {
        Publishers.Buffer(upstream: self, size: size, prefetch: prefetch, whenFull: whenFull)
    }
}
