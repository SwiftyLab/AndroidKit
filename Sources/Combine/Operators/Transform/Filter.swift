// filter and tryFilter: pass on only the values a predicate accepts.

extension Publishers {
    /// A publisher that sends only the upstream values `isIncluded` returns true for. Each rejected value is replaced
    /// by asking upstream for one more.
    public struct Filter<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let isIncluded: (Upstream.Output) -> Bool

        public init(upstream: Upstream, isIncluded: @escaping (Upstream.Output) -> Bool) {
            self.upstream = upstream
            self.isIncluded = isIncluded
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let isIncluded = isIncluded
            upstream.subscribe(
                CompactMap<Upstream, Output>.Inner(downstream: subscriber, transform: { isIncluded($0) ? $0 : nil })
            )
        }
    }

    /// A publisher that sends only the upstream values a throwing predicate returns true for. A thrown error cancels
    /// upstream and fails the stream.
    public struct TryFilter<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Error

        public let upstream: Upstream
        public let isIncluded: (Upstream.Output) throws -> Bool

        public init(upstream: Upstream, isIncluded: @escaping (Upstream.Output) throws -> Bool) {
            self.upstream = upstream
            self.isIncluded = isIncluded
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let isIncluded = isIncluded
            upstream.subscribe(
                TryCompactMap<Upstream, Output>.Inner(downstream: subscriber, transform: { try isIncluded($0) ? $0 : nil })
            )
        }
    }
}

extension Publisher {
    /// Sends only the values `isIncluded` returns true for.
    public func filter(_ isIncluded: @escaping (Output) -> Bool) -> Publishers.Filter<Self> {
        Publishers.Filter(upstream: self, isIncluded: isIncluded)
    }

    /// Sends only the values a throwing predicate returns true for; a thrown error fails the stream.
    public func tryFilter(_ isIncluded: @escaping (Output) throws -> Bool) -> Publishers.TryFilter<Self> {
        Publishers.TryFilter(upstream: self, isIncluded: isIncluded)
    }
}

extension Publishers.Filter {
    /// One filter that keeps the values both this filter's predicate and `isIncluded` accept.
    public func filter(_ isIncluded: @escaping (Output) -> Bool) -> Publishers.Filter<Upstream> {
        let first = self.isIncluded
        return Publishers.Filter(upstream: upstream, isIncluded: { first($0) && isIncluded($0) })
    }

    /// One throwing filter that keeps the values both this filter's predicate and `isIncluded` accept.
    public func tryFilter(_ isIncluded: @escaping (Output) throws -> Bool) -> Publishers.TryFilter<Upstream> {
        let first = self.isIncluded
        return Publishers.TryFilter(upstream: upstream, isIncluded: { try first($0) && isIncluded($0) })
    }
}

extension Publishers.TryFilter {
    /// One throwing filter that keeps the values both this filter's predicate and `isIncluded` accept.
    public func filter(_ isIncluded: @escaping (Output) -> Bool) -> Publishers.TryFilter<Upstream> {
        let first = self.isIncluded
        return Publishers.TryFilter(upstream: upstream, isIncluded: { try first($0) && isIncluded($0) })
    }

    /// One throwing filter that keeps the values both this filter's predicate and `isIncluded` accept.
    public func tryFilter(_ isIncluded: @escaping (Output) throws -> Bool) -> Publishers.TryFilter<Upstream> {
        let first = self.isIncluded
        return Publishers.TryFilter(upstream: upstream, isIncluded: { try first($0) && isIncluded($0) })
    }
}
