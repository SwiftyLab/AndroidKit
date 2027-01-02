// Publishers.MakeConnectable and makeConnectable(): a publisher that waits for connect() before subscribing upstream.

extension Publishers {
    /// A connectable publisher that subscribes to the upstream only when `connect()` is called, and shares that one
    /// subscription with all its subscribers through a `PassthroughSubject`. Copies of the struct share the same
    /// subject and connection.
    public struct MakeConnectable<Upstream: Publisher>: ConnectablePublisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        private let inner: Multicast<Upstream, PassthroughSubject<Upstream.Output, Upstream.Failure>>

        public init(upstream: Upstream) {
            inner = Multicast(upstream: upstream) { PassthroughSubject() }
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            inner.receive(subscriber: subscriber)
        }

        public func connect() -> Cancellable { inner.connect() }
    }
}

extension Publisher where Failure == Never {
    /// This publisher made connectable: it starts only when `connect()` is called.
    public func makeConnectable() -> Publishers.MakeConnectable<Self> {
        Publishers.MakeConnectable(upstream: self)
    }
}
