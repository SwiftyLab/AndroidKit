// Publishers.Merge through Merge8 and MergeMany, and merge(with:): one stream of the values of several publishers
// of the same type, in the order they arrive.

/// The subscription shared by every merge publisher. Demand the downstream grants is forwarded to every upstream,
/// so between them they may send more than the downstream asked for; the surplus waits in a buffer until the
/// downstream wants it.
final class MergeSubscription<Downstream: Subscriber>: MultiUpstreamSubscription<Downstream.Input, Downstream> {
    private var buffer = FIFOBuffer<Downstream.Input>()

    override var description: String { "Merge" }

    /// Subscribes `downstream`, then attaches one child per entry of `attachers` (each subscribes its upstream).
    static func start(
        _ downstream: Downstream,
        _ attachers: [(InnerSubscriber<Downstream.Input, Downstream.Failure>) -> Void]
    ) {
        let subscription = MergeSubscription(downstream: downstream, count: attachers.count)
        subscription.start()
        for (index, attach) in attachers.enumerated() { attach(subscription.child(at: index) { $0 }) }
    }

    override func record(_ value: Downstream.Input, at index: Int) { buffer.append(value) }

    override func nextOutput() -> Downstream.Input? { buffer.popFirst() }

    override var isExhausted: Bool { buffer.isEmpty && finished.allSatisfy { $0 } }

    override func didTerminate() {
        lock.withLock { buffer.removeAll() }
    }
}

extension Publishers {

    /// A publisher that merges the values of two publishers with the same output and failure types. It finishes once
    /// all of them have finished and fails as soon as any of them fails.
    public struct Merge<A: Publisher, B: Publisher>: Publisher where B.Failure == A.Failure, B.Output == A.Output {
        public typealias Output = A.Output
        public typealias Failure = A.Failure

        public let a: A
        public let b: B

        public init(_ a: A, _ b: B) {
            self.a = a
            self.b = b
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            MergeSubscription.start(subscriber, [{ a.subscribe($0) }, { b.subscribe($0) }])
        }

        /// This merge with one more publisher.
        public func merge<P: Publisher>(with other: P) -> Merge3<A, B, P>
        where P.Failure == Failure, P.Output == Output {
            Merge3(a, b, other)
        }
    }

    /// A publisher that merges the values of three publishers with the same output and failure types. It finishes once
    /// all of them have finished and fails as soon as any of them fails.
    public struct Merge3<A: Publisher, B: Publisher, C: Publisher>: Publisher where B.Failure == A.Failure, B.Output == A.Output, C.Failure == A.Failure, C.Output == A.Output {
        public typealias Output = A.Output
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
            MergeSubscription.start(subscriber, [{ a.subscribe($0) }, { b.subscribe($0) }, { c.subscribe($0) }])
        }

        /// This merge with one more publisher.
        public func merge<P: Publisher>(with other: P) -> Merge4<A, B, C, P>
        where P.Failure == Failure, P.Output == Output {
            Merge4(a, b, c, other)
        }
    }

    /// A publisher that merges the values of four publishers with the same output and failure types. It finishes once
    /// all of them have finished and fails as soon as any of them fails.
    public struct Merge4<A: Publisher, B: Publisher, C: Publisher, D: Publisher>: Publisher where B.Failure == A.Failure, B.Output == A.Output, C.Failure == A.Failure, C.Output == A.Output, D.Failure == A.Failure, D.Output == A.Output {
        public typealias Output = A.Output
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
            MergeSubscription.start(subscriber, [{ a.subscribe($0) }, { b.subscribe($0) }, { c.subscribe($0) }, { d.subscribe($0) }])
        }

        /// This merge with one more publisher.
        public func merge<P: Publisher>(with other: P) -> Merge5<A, B, C, D, P>
        where P.Failure == Failure, P.Output == Output {
            Merge5(a, b, c, d, other)
        }
    }

    /// A publisher that merges the values of five publishers with the same output and failure types. It finishes once
    /// all of them have finished and fails as soon as any of them fails.
    public struct Merge5<A: Publisher, B: Publisher, C: Publisher, D: Publisher, E: Publisher>: Publisher where B.Failure == A.Failure, B.Output == A.Output, C.Failure == A.Failure, C.Output == A.Output, D.Failure == A.Failure, D.Output == A.Output, E.Failure == A.Failure, E.Output == A.Output {
        public typealias Output = A.Output
        public typealias Failure = A.Failure

        public let a: A
        public let b: B
        public let c: C
        public let d: D
        public let e: E

        public init(_ a: A, _ b: B, _ c: C, _ d: D, _ e: E) {
            self.a = a
            self.b = b
            self.c = c
            self.d = d
            self.e = e
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            MergeSubscription.start(subscriber, [{ a.subscribe($0) }, { b.subscribe($0) }, { c.subscribe($0) }, { d.subscribe($0) }, { e.subscribe($0) }])
        }

        /// This merge with one more publisher.
        public func merge<P: Publisher>(with other: P) -> Merge6<A, B, C, D, E, P>
        where P.Failure == Failure, P.Output == Output {
            Merge6(a, b, c, d, e, other)
        }
    }

    /// A publisher that merges the values of six publishers with the same output and failure types. It finishes once
    /// all of them have finished and fails as soon as any of them fails.
    public struct Merge6<A: Publisher, B: Publisher, C: Publisher, D: Publisher, E: Publisher, F: Publisher>: Publisher where B.Failure == A.Failure, B.Output == A.Output, C.Failure == A.Failure, C.Output == A.Output, D.Failure == A.Failure, D.Output == A.Output, E.Failure == A.Failure, E.Output == A.Output, F.Failure == A.Failure, F.Output == A.Output {
        public typealias Output = A.Output
        public typealias Failure = A.Failure

        public let a: A
        public let b: B
        public let c: C
        public let d: D
        public let e: E
        public let f: F

        public init(_ a: A, _ b: B, _ c: C, _ d: D, _ e: E, _ f: F) {
            self.a = a
            self.b = b
            self.c = c
            self.d = d
            self.e = e
            self.f = f
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            MergeSubscription.start(subscriber, [{ a.subscribe($0) }, { b.subscribe($0) }, { c.subscribe($0) }, { d.subscribe($0) }, { e.subscribe($0) }, { f.subscribe($0) }])
        }

        /// This merge with one more publisher.
        public func merge<P: Publisher>(with other: P) -> Merge7<A, B, C, D, E, F, P>
        where P.Failure == Failure, P.Output == Output {
            Merge7(a, b, c, d, e, f, other)
        }
    }

    /// A publisher that merges the values of seven publishers with the same output and failure types. It finishes once
    /// all of them have finished and fails as soon as any of them fails.
    public struct Merge7<A: Publisher, B: Publisher, C: Publisher, D: Publisher, E: Publisher, F: Publisher, G: Publisher>: Publisher where B.Failure == A.Failure, B.Output == A.Output, C.Failure == A.Failure, C.Output == A.Output, D.Failure == A.Failure, D.Output == A.Output, E.Failure == A.Failure, E.Output == A.Output, F.Failure == A.Failure, F.Output == A.Output, G.Failure == A.Failure, G.Output == A.Output {
        public typealias Output = A.Output
        public typealias Failure = A.Failure

        public let a: A
        public let b: B
        public let c: C
        public let d: D
        public let e: E
        public let f: F
        public let g: G

        public init(_ a: A, _ b: B, _ c: C, _ d: D, _ e: E, _ f: F, _ g: G) {
            self.a = a
            self.b = b
            self.c = c
            self.d = d
            self.e = e
            self.f = f
            self.g = g
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            MergeSubscription.start(subscriber, [{ a.subscribe($0) }, { b.subscribe($0) }, { c.subscribe($0) }, { d.subscribe($0) }, { e.subscribe($0) }, { f.subscribe($0) }, { g.subscribe($0) }])
        }

        /// This merge with one more publisher.
        public func merge<P: Publisher>(with other: P) -> Merge8<A, B, C, D, E, F, G, P>
        where P.Failure == Failure, P.Output == Output {
            Merge8(a, b, c, d, e, f, g, other)
        }
    }

    /// A publisher that merges the values of eight publishers with the same output and failure types. It finishes once
    /// all of them have finished and fails as soon as any of them fails.
    public struct Merge8<A: Publisher, B: Publisher, C: Publisher, D: Publisher, E: Publisher, F: Publisher, G: Publisher, H: Publisher>: Publisher where B.Failure == A.Failure, B.Output == A.Output, C.Failure == A.Failure, C.Output == A.Output, D.Failure == A.Failure, D.Output == A.Output, E.Failure == A.Failure, E.Output == A.Output, F.Failure == A.Failure, F.Output == A.Output, G.Failure == A.Failure, G.Output == A.Output, H.Failure == A.Failure, H.Output == A.Output {
        public typealias Output = A.Output
        public typealias Failure = A.Failure

        public let a: A
        public let b: B
        public let c: C
        public let d: D
        public let e: E
        public let f: F
        public let g: G
        public let h: H

        public init(_ a: A, _ b: B, _ c: C, _ d: D, _ e: E, _ f: F, _ g: G, _ h: H) {
            self.a = a
            self.b = b
            self.c = c
            self.d = d
            self.e = e
            self.f = f
            self.g = g
            self.h = h
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            MergeSubscription.start(subscriber, [{ a.subscribe($0) }, { b.subscribe($0) }, { c.subscribe($0) }, { d.subscribe($0) }, { e.subscribe($0) }, { f.subscribe($0) }, { g.subscribe($0) }, { h.subscribe($0) }])
        }
    }

    /// A publisher that merges the values of any number of publishers of the same type. It finishes once all of them
    /// have finished (straight away if there are none) and fails as soon as any of them fails.
    public struct MergeMany<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let publishers: [Upstream]

        public init(_ upstream: Upstream...) { publishers = upstream }

        public init<S: Swift.Sequence>(_ upstream: S) where S.Element == Upstream { publishers = Array(upstream) }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            MergeSubscription.start(subscriber, publishers.map { publisher in { publisher.subscribe($0) } })
        }

        /// This merge with one more publisher.
        public func merge(with other: Upstream) -> MergeMany { MergeMany(publishers + [other]) }
    }
}

extension Publishers.Merge: Equatable where A: Equatable, B: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.a == rhs.a && lhs.b == rhs.b }
}
extension Publishers.Merge3: Equatable where A: Equatable, B: Equatable, C: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.a == rhs.a && lhs.b == rhs.b && lhs.c == rhs.c }
}
extension Publishers.Merge4: Equatable where A: Equatable, B: Equatable, C: Equatable, D: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.a == rhs.a && lhs.b == rhs.b && lhs.c == rhs.c && lhs.d == rhs.d }
}
extension Publishers.Merge5: Equatable where A: Equatable, B: Equatable, C: Equatable, D: Equatable, E: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.a == rhs.a && lhs.b == rhs.b && lhs.c == rhs.c && lhs.d == rhs.d && lhs.e == rhs.e }
}
extension Publishers.Merge6: Equatable where A: Equatable, B: Equatable, C: Equatable, D: Equatable, E: Equatable, F: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.a == rhs.a && lhs.b == rhs.b && lhs.c == rhs.c && lhs.d == rhs.d && lhs.e == rhs.e && lhs.f == rhs.f }
}
extension Publishers.Merge7: Equatable where A: Equatable, B: Equatable, C: Equatable, D: Equatable, E: Equatable, F: Equatable, G: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.a == rhs.a && lhs.b == rhs.b && lhs.c == rhs.c && lhs.d == rhs.d && lhs.e == rhs.e && lhs.f == rhs.f && lhs.g == rhs.g }
}
extension Publishers.Merge8: Equatable where A: Equatable, B: Equatable, C: Equatable, D: Equatable, E: Equatable, F: Equatable, G: Equatable, H: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.a == rhs.a && lhs.b == rhs.b && lhs.c == rhs.c && lhs.d == rhs.d && lhs.e == rhs.e && lhs.f == rhs.f && lhs.g == rhs.g && lhs.h == rhs.h }
}
extension Publishers.MergeMany: Equatable where Upstream: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.publishers == rhs.publishers }
}

extension Publisher {
    /// Merges this publisher's values with those of another publisher of the same type, as they arrive.
    public func merge<B: Publisher>(with b: B) -> Publishers.Merge<Self, B>
    where B.Failure == Failure, B.Output == Output {
        Publishers.Merge(self, b)
    }

    /// Merges this publisher's values with those of 2 other publishers of the same type, as they arrive.
    public func merge<B: Publisher, C: Publisher>(with b: B, _ c: C) -> Publishers.Merge3<Self, B, C>
    where B.Failure == Failure, B.Output == Output, C.Failure == Failure, C.Output == Output {
        Publishers.Merge3(self, b, c)
    }

    /// Merges this publisher's values with those of 3 other publishers of the same type, as they arrive.
    public func merge<B: Publisher, C: Publisher, D: Publisher>(with b: B, _ c: C, _ d: D) -> Publishers.Merge4<Self, B, C, D>
    where B.Failure == Failure, B.Output == Output, C.Failure == Failure, C.Output == Output, D.Failure == Failure, D.Output == Output {
        Publishers.Merge4(self, b, c, d)
    }

    /// Merges this publisher's values with those of 4 other publishers of the same type, as they arrive.
    public func merge<B: Publisher, C: Publisher, D: Publisher, E: Publisher>(with b: B, _ c: C, _ d: D, _ e: E) -> Publishers.Merge5<Self, B, C, D, E>
    where B.Failure == Failure, B.Output == Output, C.Failure == Failure, C.Output == Output, D.Failure == Failure, D.Output == Output, E.Failure == Failure, E.Output == Output {
        Publishers.Merge5(self, b, c, d, e)
    }

    /// Merges this publisher's values with those of 5 other publishers of the same type, as they arrive.
    public func merge<B: Publisher, C: Publisher, D: Publisher, E: Publisher, F: Publisher>(with b: B, _ c: C, _ d: D, _ e: E, _ f: F) -> Publishers.Merge6<Self, B, C, D, E, F>
    where B.Failure == Failure, B.Output == Output, C.Failure == Failure, C.Output == Output, D.Failure == Failure, D.Output == Output, E.Failure == Failure, E.Output == Output, F.Failure == Failure, F.Output == Output {
        Publishers.Merge6(self, b, c, d, e, f)
    }

    /// Merges this publisher's values with those of 6 other publishers of the same type, as they arrive.
    public func merge<B: Publisher, C: Publisher, D: Publisher, E: Publisher, F: Publisher, G: Publisher>(with b: B, _ c: C, _ d: D, _ e: E, _ f: F, _ g: G) -> Publishers.Merge7<Self, B, C, D, E, F, G>
    where B.Failure == Failure, B.Output == Output, C.Failure == Failure, C.Output == Output, D.Failure == Failure, D.Output == Output, E.Failure == Failure, E.Output == Output, F.Failure == Failure, F.Output == Output, G.Failure == Failure, G.Output == Output {
        Publishers.Merge7(self, b, c, d, e, f, g)
    }

    /// Merges this publisher's values with those of 7 other publishers of the same type, as they arrive.
    public func merge<B: Publisher, C: Publisher, D: Publisher, E: Publisher, F: Publisher, G: Publisher, H: Publisher>(with b: B, _ c: C, _ d: D, _ e: E, _ f: F, _ g: G, _ h: H) -> Publishers.Merge8<Self, B, C, D, E, F, G, H>
    where B.Failure == Failure, B.Output == Output, C.Failure == Failure, C.Output == Output, D.Failure == Failure, D.Output == Output, E.Failure == Failure, E.Output == Output, F.Failure == Failure, F.Output == Output, G.Failure == Failure, G.Output == Output, H.Failure == Failure, H.Output == Output {
        Publishers.Merge8(self, b, c, d, e, f, g, h)
    }
}

// The longer merge(with:...) calls on a merge, which give one wider merge rather than a merge of merges.

extension Publishers.Merge {
    /// One merge of these publishers and 2 more.
    public func merge<Z, Y>(with z: Z, _ y: Y) -> Publishers.Merge4<A, B, Z, Y>
    where Z: Publisher, Y: Publisher, Z.Failure == Failure, Z.Output == Output, Y.Failure == Failure, Y.Output == Output {
        Publishers.Merge4(a, b, z, y)
    }

    /// One merge of these publishers and 3 more.
    public func merge<Z, Y, X>(with z: Z, _ y: Y, _ x: X) -> Publishers.Merge5<A, B, Z, Y, X>
    where Z: Publisher, Y: Publisher, X: Publisher, Z.Failure == Failure, Z.Output == Output, Y.Failure == Failure, Y.Output == Output, X.Failure == Failure, X.Output == Output {
        Publishers.Merge5(a, b, z, y, x)
    }

    /// One merge of these publishers and 4 more.
    public func merge<Z, Y, X, W>(with z: Z, _ y: Y, _ x: X, _ w: W) -> Publishers.Merge6<A, B, Z, Y, X, W>
    where Z: Publisher, Y: Publisher, X: Publisher, W: Publisher, Z.Failure == Failure, Z.Output == Output, Y.Failure == Failure, Y.Output == Output, X.Failure == Failure, X.Output == Output, W.Failure == Failure, W.Output == Output {
        Publishers.Merge6(a, b, z, y, x, w)
    }

    /// One merge of these publishers and 5 more.
    public func merge<Z, Y, X, W, V>(with z: Z, _ y: Y, _ x: X, _ w: W, _ v: V) -> Publishers.Merge7<A, B, Z, Y, X, W, V>
    where Z: Publisher, Y: Publisher, X: Publisher, W: Publisher, V: Publisher, Z.Failure == Failure, Z.Output == Output, Y.Failure == Failure, Y.Output == Output, X.Failure == Failure, X.Output == Output, W.Failure == Failure, W.Output == Output, V.Failure == Failure, V.Output == Output {
        Publishers.Merge7(a, b, z, y, x, w, v)
    }

    /// One merge of these publishers and 6 more.
    public func merge<Z, Y, X, W, V, U>(with z: Z, _ y: Y, _ x: X, _ w: W, _ v: V, _ u: U) -> Publishers.Merge8<A, B, Z, Y, X, W, V, U>
    where Z: Publisher, Y: Publisher, X: Publisher, W: Publisher, V: Publisher, U: Publisher, Z.Failure == Failure, Z.Output == Output, Y.Failure == Failure, Y.Output == Output, X.Failure == Failure, X.Output == Output, W.Failure == Failure, W.Output == Output, V.Failure == Failure, V.Output == Output, U.Failure == Failure, U.Output == Output {
        Publishers.Merge8(a, b, z, y, x, w, v, u)
    }
}

extension Publishers.Merge3 {
    /// One merge of these publishers and 2 more.
    public func merge<Z, Y>(with z: Z, _ y: Y) -> Publishers.Merge5<A, B, C, Z, Y>
    where Z: Publisher, Y: Publisher, Z.Failure == Failure, Z.Output == Output, Y.Failure == Failure, Y.Output == Output {
        Publishers.Merge5(a, b, c, z, y)
    }

    /// One merge of these publishers and 3 more.
    public func merge<Z, Y, X>(with z: Z, _ y: Y, _ x: X) -> Publishers.Merge6<A, B, C, Z, Y, X>
    where Z: Publisher, Y: Publisher, X: Publisher, Z.Failure == Failure, Z.Output == Output, Y.Failure == Failure, Y.Output == Output, X.Failure == Failure, X.Output == Output {
        Publishers.Merge6(a, b, c, z, y, x)
    }

    /// One merge of these publishers and 4 more.
    public func merge<Z, Y, X, W>(with z: Z, _ y: Y, _ x: X, _ w: W) -> Publishers.Merge7<A, B, C, Z, Y, X, W>
    where Z: Publisher, Y: Publisher, X: Publisher, W: Publisher, Z.Failure == Failure, Z.Output == Output, Y.Failure == Failure, Y.Output == Output, X.Failure == Failure, X.Output == Output, W.Failure == Failure, W.Output == Output {
        Publishers.Merge7(a, b, c, z, y, x, w)
    }

    /// One merge of these publishers and 5 more.
    public func merge<Z, Y, X, W, V>(with z: Z, _ y: Y, _ x: X, _ w: W, _ v: V) -> Publishers.Merge8<A, B, C, Z, Y, X, W, V>
    where Z: Publisher, Y: Publisher, X: Publisher, W: Publisher, V: Publisher, Z.Failure == Failure, Z.Output == Output, Y.Failure == Failure, Y.Output == Output, X.Failure == Failure, X.Output == Output, W.Failure == Failure, W.Output == Output, V.Failure == Failure, V.Output == Output {
        Publishers.Merge8(a, b, c, z, y, x, w, v)
    }
}

extension Publishers.Merge4 {
    /// One merge of these publishers and 2 more.
    public func merge<Z, Y>(with z: Z, _ y: Y) -> Publishers.Merge6<A, B, C, D, Z, Y>
    where Z: Publisher, Y: Publisher, Z.Failure == Failure, Z.Output == Output, Y.Failure == Failure, Y.Output == Output {
        Publishers.Merge6(a, b, c, d, z, y)
    }

    /// One merge of these publishers and 3 more.
    public func merge<Z, Y, X>(with z: Z, _ y: Y, _ x: X) -> Publishers.Merge7<A, B, C, D, Z, Y, X>
    where Z: Publisher, Y: Publisher, X: Publisher, Z.Failure == Failure, Z.Output == Output, Y.Failure == Failure, Y.Output == Output, X.Failure == Failure, X.Output == Output {
        Publishers.Merge7(a, b, c, d, z, y, x)
    }

    /// One merge of these publishers and 4 more.
    public func merge<Z, Y, X, W>(with z: Z, _ y: Y, _ x: X, _ w: W) -> Publishers.Merge8<A, B, C, D, Z, Y, X, W>
    where Z: Publisher, Y: Publisher, X: Publisher, W: Publisher, Z.Failure == Failure, Z.Output == Output, Y.Failure == Failure, Y.Output == Output, X.Failure == Failure, X.Output == Output, W.Failure == Failure, W.Output == Output {
        Publishers.Merge8(a, b, c, d, z, y, x, w)
    }
}

extension Publishers.Merge5 {
    /// One merge of these publishers and 2 more.
    public func merge<Z, Y>(with z: Z, _ y: Y) -> Publishers.Merge7<A, B, C, D, E, Z, Y>
    where Z: Publisher, Y: Publisher, Z.Failure == Failure, Z.Output == Output, Y.Failure == Failure, Y.Output == Output {
        Publishers.Merge7(a, b, c, d, e, z, y)
    }

    /// One merge of these publishers and 3 more.
    public func merge<Z, Y, X>(with z: Z, _ y: Y, _ x: X) -> Publishers.Merge8<A, B, C, D, E, Z, Y, X>
    where Z: Publisher, Y: Publisher, X: Publisher, Z.Failure == Failure, Z.Output == Output, Y.Failure == Failure, Y.Output == Output, X.Failure == Failure, X.Output == Output {
        Publishers.Merge8(a, b, c, d, e, z, y, x)
    }
}

extension Publishers.Merge6 {
    /// One merge of these publishers and 2 more.
    public func merge<Z, Y>(with z: Z, _ y: Y) -> Publishers.Merge8<A, B, C, D, E, F, Z, Y>
    where Z: Publisher, Y: Publisher, Z.Failure == Failure, Z.Output == Output, Y.Failure == Failure, Y.Output == Output {
        Publishers.Merge8(a, b, c, d, e, f, z, y)
    }
}

extension Publisher {
    /// Merges this publisher's values with those of another publisher of the very same type, as they arrive.
    public func merge(with other: Self) -> Publishers.MergeMany<Self> { Publishers.MergeMany(self, other) }
}
