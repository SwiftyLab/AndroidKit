// Publishers.Zip, Zip3 and Zip4, and zip(_:): tuples made of the first value of each publisher, then the second of
// each, and so on.

/// The subscription of the zip publishers. Each upstream's values queue up (type-erased, as they differ) until every
/// upstream has one, and then the oldest of each are sent together. Demand is forwarded to every upstream. The
/// stream finishes as soon as an upstream has finished and its queue is empty, as no further tuple can be made.
final class ZipSubscription<Downstream: Subscriber>: MultiUpstreamSubscription<Any, Downstream> {
    private var queues: [FIFOBuffer<Any>]
    private let combine: ([Any]) -> Downstream.Input

    private init(downstream: Downstream, count: Int, combine: @escaping ([Any]) -> Downstream.Input) {
        queues = Array(repeating: FIFOBuffer(), count: count)
        self.combine = combine
        super.init(downstream: downstream, count: count)
    }

    override var description: String { "Zip" }

    /// Subscribes `downstream`, then lets `attach` subscribe each upstream to the subscription.
    static func start(
        _ downstream: Downstream,
        count: Int,
        combine: @escaping ([Any]) -> Downstream.Input,
        attach: (MultiUpstreamSubscription<Any, Downstream>) -> Void
    ) {
        let subscription = ZipSubscription(downstream: downstream, count: count, combine: combine)
        subscription.start()
        attach(subscription)
    }

    override func record(_ value: Any, at index: Int) { queues[index].append(value) }

    override func nextOutput() -> Downstream.Input? {
        guard queues.allSatisfy({ !$0.isEmpty }) else { return nil }
        var values: [Any] = []
        values.reserveCapacity(queues.count)
        for index in queues.indices { values.append(queues[index].popFirst()!) }
        return combine(values)
    }

    override var isExhausted: Bool {
        for (index, done) in finished.enumerated() where done && queues[index].isEmpty { return true }
        return false
    }

    override func didTerminate() {
        lock.withLock { queues = queues.map { _ in FIFOBuffer() } }
    }
}

extension Publishers {

    /// A publisher that pairs up the values of two publishers in order: the first of each, then the second of each,
    /// and so on. It finishes when any of them has finished and its values are used up, and fails as soon as any
    /// of them fails.
    public struct Zip<A: Publisher, B: Publisher>: Publisher where B.Failure == A.Failure {
        public typealias Output = (A.Output, B.Output)
        public typealias Failure = A.Failure

        public let a: A
        public let b: B

        public init(_ a: A, _ b: B) {
            self.a = a
            self.b = b
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            ZipSubscription.start(subscriber, count: 2, combine: { ($0[0] as! A.Output, $0[1] as! B.Output) }) { parent in
                a.subscribe(parent.child(at: 0) { (value: A.Output) -> Any in value })
                b.subscribe(parent.child(at: 1) { (value: B.Output) -> Any in value })
            }
        }
    }

    /// A publisher that pairs up the values of three publishers in order: the first of each, then the second of each,
    /// and so on. It finishes when any of them has finished and its values are used up, and fails as soon as any
    /// of them fails.
    public struct Zip3<A: Publisher, B: Publisher, C: Publisher>: Publisher where B.Failure == A.Failure, C.Failure == A.Failure {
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
            ZipSubscription.start(subscriber, count: 3, combine: { ($0[0] as! A.Output, $0[1] as! B.Output, $0[2] as! C.Output) }) { parent in
                a.subscribe(parent.child(at: 0) { (value: A.Output) -> Any in value })
                b.subscribe(parent.child(at: 1) { (value: B.Output) -> Any in value })
                c.subscribe(parent.child(at: 2) { (value: C.Output) -> Any in value })
            }
        }
    }

    /// A publisher that pairs up the values of four publishers in order: the first of each, then the second of each,
    /// and so on. It finishes when any of them has finished and its values are used up, and fails as soon as any
    /// of them fails.
    public struct Zip4<A: Publisher, B: Publisher, C: Publisher, D: Publisher>: Publisher where B.Failure == A.Failure, C.Failure == A.Failure, D.Failure == A.Failure {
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
            ZipSubscription.start(subscriber, count: 4, combine: { ($0[0] as! A.Output, $0[1] as! B.Output, $0[2] as! C.Output, $0[3] as! D.Output) }) { parent in
                a.subscribe(parent.child(at: 0) { (value: A.Output) -> Any in value })
                b.subscribe(parent.child(at: 1) { (value: B.Output) -> Any in value })
                c.subscribe(parent.child(at: 2) { (value: C.Output) -> Any in value })
                d.subscribe(parent.child(at: 3) { (value: D.Output) -> Any in value })
            }
        }
    }
}

extension Publishers.Zip: Equatable where A: Equatable, B: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.a == rhs.a && lhs.b == rhs.b }
}
extension Publishers.Zip3: Equatable where A: Equatable, B: Equatable, C: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.a == rhs.a && lhs.b == rhs.b && lhs.c == rhs.c }
}
extension Publishers.Zip4: Equatable where A: Equatable, B: Equatable, C: Equatable, D: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.a == rhs.a && lhs.b == rhs.b && lhs.c == rhs.c && lhs.d == rhs.d }
}

extension Publisher {
    /// Zips this publisher with another, sending a tuple of the first value of each, then the
    /// second of each, and so on.
    public func zip<P: Publisher>(_ p: P) -> Publishers.Zip<Self, P>
    where Failure == P.Failure {
        Publishers.Zip(self, p)
    }

    /// Like `zip(_:)`, but sends `transform`'s result instead of the tuple.
    public func zip<P: Publisher, T>(
        _ p: P,
        _ transform: @escaping (Output, P.Output) -> T
    ) -> Publishers.Map<Publishers.Zip<Self, P>, T> where Failure == P.Failure {
        Publishers.Map(upstream: Publishers.Zip(self, p)) { transform($0.0, $0.1) }
    }

    /// Zips this publisher with 2 others, sending a tuple of the first value of each, then the
    /// second of each, and so on.
    public func zip<P: Publisher, Q: Publisher>(_ p: P, _ q: Q) -> Publishers.Zip3<Self, P, Q>
    where Failure == P.Failure, Failure == Q.Failure {
        Publishers.Zip3(self, p, q)
    }

    /// Like `zip(_:, _:)`, but sends `transform`'s result instead of the tuple.
    public func zip<P: Publisher, Q: Publisher, T>(
        _ p: P, _ q: Q,
        _ transform: @escaping (Output, P.Output, Q.Output) -> T
    ) -> Publishers.Map<Publishers.Zip3<Self, P, Q>, T> where Failure == P.Failure, Failure == Q.Failure {
        Publishers.Map(upstream: Publishers.Zip3(self, p, q)) { transform($0.0, $0.1, $0.2) }
    }

    /// Zips this publisher with 3 others, sending a tuple of the first value of each, then the
    /// second of each, and so on.
    public func zip<P: Publisher, Q: Publisher, R: Publisher>(_ p: P, _ q: Q, _ r: R) -> Publishers.Zip4<Self, P, Q, R>
    where Failure == P.Failure, Failure == Q.Failure, Failure == R.Failure {
        Publishers.Zip4(self, p, q, r)
    }

    /// Like `zip(_:, _:, _:)`, but sends `transform`'s result instead of the tuple.
    public func zip<P: Publisher, Q: Publisher, R: Publisher, T>(
        _ p: P, _ q: Q, _ r: R,
        _ transform: @escaping (Output, P.Output, Q.Output, R.Output) -> T
    ) -> Publishers.Map<Publishers.Zip4<Self, P, Q, R>, T> where Failure == P.Failure, Failure == Q.Failure, Failure == R.Failure {
        Publishers.Map(upstream: Publishers.Zip4(self, p, q, r)) { transform($0.0, $0.1, $0.2, $0.3) }
    }
}
