// Publishers.CombineLatest, CombineLatest3 and CombineLatest4, and combineLatest(_:): the latest value of each of
// several publishers, sent as a tuple whenever any of them sends.

/// The subscription of the combineLatest publishers. It keeps the latest value of each upstream (type-erased, as
/// they differ) and, once every upstream has sent at least one, sends a new combination after each value. If values
/// arrive while the downstream has no demand, only the most recent combination is kept and sent when demand comes.
/// Demand is forwarded to every upstream.
final class CombineLatestSubscription<Downstream: Subscriber>: MultiUpstreamSubscription<Any, Downstream> {
    private var latest: [Any?]
    private var hasUnsent = false
    private let combine: ([Any]) -> Downstream.Input

    private init(downstream: Downstream, count: Int, combine: @escaping ([Any]) -> Downstream.Input) {
        latest = Array(repeating: nil, count: count)
        self.combine = combine
        super.init(downstream: downstream, count: count)
    }

    override var description: String { "CombineLatest" }

    /// Subscribes `downstream`, then lets `attach` subscribe each upstream to the subscription.
    static func start(
        _ downstream: Downstream,
        count: Int,
        combine: @escaping ([Any]) -> Downstream.Input,
        attach: (MultiUpstreamSubscription<Any, Downstream>) -> Void
    ) {
        let subscription = CombineLatestSubscription(downstream: downstream, count: count, combine: combine)
        subscription.start()
        attach(subscription)
    }

    override func record(_ value: Any, at index: Int) {
        latest[index] = value
        hasUnsent = true
    }

    override func nextOutput() -> Downstream.Input? {
        guard hasUnsent else { return nil }
        let values = latest.compactMap { $0 }
        guard values.count == latest.count else { return nil }
        hasUnsent = false
        return combine(values)
    }

    override var isExhausted: Bool {
        // An upstream that finished without a value means no combination can ever be made.
        for (index, done) in finished.enumerated() where done && latest[index] == nil { return true }
        return !hasUnsent && finished.allSatisfy { $0 }
    }

    override func didTerminate() {
        lock.withLock { latest = latest.map { _ in nil } }
    }
}

extension Publishers {

    /// A publisher that sends a tuple of the latest values of two publishers each time one of them sends, once all
    /// have sent at least one. It finishes when all have finished (or when one finishes without ever sending), and
    /// fails as soon as any of them fails.
    public struct CombineLatest<A: Publisher, B: Publisher>: Publisher where B.Failure == A.Failure {
        public typealias Output = (A.Output, B.Output)
        public typealias Failure = A.Failure

        public let a: A
        public let b: B

        public init(_ a: A, _ b: B) {
            self.a = a
            self.b = b
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            CombineLatestSubscription.start(subscriber, count: 2, combine: { ($0[0] as! A.Output, $0[1] as! B.Output) }) { parent in
                a.subscribe(parent.child(at: 0) { (value: A.Output) -> Any in value })
                b.subscribe(parent.child(at: 1) { (value: B.Output) -> Any in value })
            }
        }
    }

    /// A publisher that sends a tuple of the latest values of three publishers each time one of them sends, once all
    /// have sent at least one. It finishes when all have finished (or when one finishes without ever sending), and
    /// fails as soon as any of them fails.
    public struct CombineLatest3<A: Publisher, B: Publisher, C: Publisher>: Publisher where B.Failure == A.Failure, C.Failure == A.Failure {
        public typealias Output = (A.Output, B.Output, C.Output)
        public typealias Failure = A.Failure

        public let a: A
        public let b: B
        public let c: C

        public init(_ a: A, _ b: B, _ c: C) {
            self.a = a
            self.b = b
            self.c = c
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            CombineLatestSubscription.start(subscriber, count: 3, combine: { ($0[0] as! A.Output, $0[1] as! B.Output, $0[2] as! C.Output) }) { parent in
                a.subscribe(parent.child(at: 0) { (value: A.Output) -> Any in value })
                b.subscribe(parent.child(at: 1) { (value: B.Output) -> Any in value })
                c.subscribe(parent.child(at: 2) { (value: C.Output) -> Any in value })
            }
        }
    }

    /// A publisher that sends a tuple of the latest values of four publishers each time one of them sends, once all
    /// have sent at least one. It finishes when all have finished (or when one finishes without ever sending), and
    /// fails as soon as any of them fails.
    public struct CombineLatest4<A: Publisher, B: Publisher, C: Publisher, D: Publisher>: Publisher where B.Failure == A.Failure, C.Failure == A.Failure, D.Failure == A.Failure {
        public typealias Output = (A.Output, B.Output, C.Output, D.Output)
        public typealias Failure = A.Failure

        public let a: A
        public let b: B
        public let c: C
        public let d: D

        public init(_ a: A, _ b: B, _ c: C, _ d: D) {
            self.a = a
            self.b = b
            self.c = c
            self.d = d
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            CombineLatestSubscription.start(subscriber, count: 4, combine: { ($0[0] as! A.Output, $0[1] as! B.Output, $0[2] as! C.Output, $0[3] as! D.Output) }) { parent in
                a.subscribe(parent.child(at: 0) { (value: A.Output) -> Any in value })
                b.subscribe(parent.child(at: 1) { (value: B.Output) -> Any in value })
                c.subscribe(parent.child(at: 2) { (value: C.Output) -> Any in value })
                d.subscribe(parent.child(at: 3) { (value: D.Output) -> Any in value })
            }
        }
    }
}

extension Publishers.CombineLatest: Equatable where A: Equatable, B: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.a == rhs.a && lhs.b == rhs.b }
}
extension Publishers.CombineLatest3: Equatable where A: Equatable, B: Equatable, C: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.a == rhs.a && lhs.b == rhs.b && lhs.c == rhs.c }
}
extension Publishers.CombineLatest4: Equatable where A: Equatable, B: Equatable, C: Equatable, D: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.a == rhs.a && lhs.b == rhs.b && lhs.c == rhs.c && lhs.d == rhs.d }
}

extension Publisher {
    /// Combines this publisher with another, sending a tuple of the latest values each time
    /// any of them sends, once all have sent.
    public func combineLatest<P: Publisher>(_ p: P) -> Publishers.CombineLatest<Self, P>
    where Failure == P.Failure {
        Publishers.CombineLatest(self, p)
    }

    /// Like `combineLatest(_:)`, but sends `transform`'s result instead of the tuple.
    public func combineLatest<P: Publisher, T>(
        _ p: P,
        _ transform: @escaping (Output, P.Output) -> T
    ) -> Publishers.Map<Publishers.CombineLatest<Self, P>, T> where Failure == P.Failure {
        Publishers.Map(upstream: Publishers.CombineLatest(self, p)) { transform($0.0, $0.1) }
    }

    /// Combines this publisher with 2 others, sending a tuple of the latest values each time
    /// any of them sends, once all have sent.
    public func combineLatest<P: Publisher, Q: Publisher>(_ p: P, _ q: Q) -> Publishers.CombineLatest3<Self, P, Q>
    where Failure == P.Failure, Failure == Q.Failure {
        Publishers.CombineLatest3(self, p, q)
    }

    /// Like `combineLatest(_:, _:)`, but sends `transform`'s result instead of the tuple.
    public func combineLatest<P: Publisher, Q: Publisher, T>(
        _ p: P, _ q: Q,
        _ transform: @escaping (Output, P.Output, Q.Output) -> T
    ) -> Publishers.Map<Publishers.CombineLatest3<Self, P, Q>, T> where Failure == P.Failure, Failure == Q.Failure {
        Publishers.Map(upstream: Publishers.CombineLatest3(self, p, q)) { transform($0.0, $0.1, $0.2) }
    }

    /// Combines this publisher with 3 others, sending a tuple of the latest values each time
    /// any of them sends, once all have sent.
    public func combineLatest<P: Publisher, Q: Publisher, R: Publisher>(_ p: P, _ q: Q, _ r: R) -> Publishers.CombineLatest4<Self, P, Q, R>
    where Failure == P.Failure, Failure == Q.Failure, Failure == R.Failure {
        Publishers.CombineLatest4(self, p, q, r)
    }

    /// Like `combineLatest(_:, _:, _:)`, but sends `transform`'s result instead of the tuple.
    public func combineLatest<P: Publisher, Q: Publisher, R: Publisher, T>(
        _ p: P, _ q: Q, _ r: R,
        _ transform: @escaping (Output, P.Output, Q.Output, R.Output) -> T
    ) -> Publishers.Map<Publishers.CombineLatest4<Self, P, Q, R>, T> where Failure == P.Failure, Failure == Q.Failure, Failure == R.Failure {
        Publishers.Map(upstream: Publishers.CombineLatest4(self, p, q, r)) { transform($0.0, $0.1, $0.2, $0.3) }
    }
}
