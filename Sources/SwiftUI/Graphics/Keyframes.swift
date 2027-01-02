// Keyframes: tracks of timed segments that a `KeyframeTimeline` samples, and the `KeyframeAnimator` and
// `PhaseAnimator` views that play them.
//
// AndroidKit views don't interpolate between updates, so the animator views re-render their content on every
// frame of an animation timeline instead, each time with the sampled value.
//
// Values are interpolated through their `animatableData` (or directly, for `VectorArithmetic` values like
// `Double` and `CGFloat`); a value that is neither jumps from keyframe to keyframe.

import Foundation
import CoreGraphics

// MARK: - Segments

/// One timed step of a keyframe track, as the timeline evaluates it.
public struct _KeyframeSegment<Value> {
    enum Kind {
        case move
        case linear(UnitCurve)
        case cubic(start: Value?, end: Value?)
        case spring(Spring, start: Value?)
    }
    let kind: Kind
    let to: Value
    let duration: TimeInterval
}

// MARK: - Track content

/// Keyframes for one value: a sequence of segments the value moves through.
public protocol KeyframeTrackContent<Value> {
    associatedtype Value = Self.Body.Value
    associatedtype Body: KeyframeTrackContent

    @KeyframeTrackContentBuilder<Self.Value> var body: Self.Body { get }

    /// The segments, in order. Composite content gets this from `body`.
    func _keyframeSegments() -> [_KeyframeSegment<Value>]
}

extension KeyframeTrackContent where Body.Value == Value {
    public func _keyframeSegments() -> [_KeyframeSegment<Value>] { body._keyframeSegments() }
}

/// Moves to a value along a timing curve.
public struct LinearKeyframe<Value>: KeyframeTrackContent {
    public typealias Body = LinearKeyframe<Value>
    let segment: _KeyframeSegment<Value>

    public init(_ to: Value, duration: TimeInterval, timingCurve: UnitCurve = .linear) {
        segment = _KeyframeSegment(kind: .linear(timingCurve), to: to, duration: max(duration, 0))
    }

    public var body: LinearKeyframe<Value> { self }
    public func _keyframeSegments() -> [_KeyframeSegment<Value>] { [segment] }
}

/// Moves to a value on a cubic curve, with optional velocities at its ends.
public struct CubicKeyframe<Value>: KeyframeTrackContent {
    public typealias Body = CubicKeyframe<Value>
    let segment: _KeyframeSegment<Value>

    public init(_ to: Value, duration: TimeInterval, startVelocity: Value? = nil, endVelocity: Value? = nil) {
        segment = _KeyframeSegment(kind: .cubic(start: startVelocity, end: endVelocity), to: to, duration: max(duration, 0))
    }

    public var body: CubicKeyframe<Value> { self }
    public func _keyframeSegments() -> [_KeyframeSegment<Value>] { [segment] }
}

/// Jumps to a value at once.
public struct MoveKeyframe<Value>: KeyframeTrackContent {
    public typealias Body = MoveKeyframe<Value>
    let segment: _KeyframeSegment<Value>

    public init(_ to: Value) { segment = _KeyframeSegment(kind: .move, to: to, duration: 0) }

    public var body: MoveKeyframe<Value> { self }
    public func _keyframeSegments() -> [_KeyframeSegment<Value>] { [segment] }
}

/// Moves to a value on a spring; without a duration it takes the spring's own.
public struct SpringKeyframe<Value>: KeyframeTrackContent {
    public typealias Body = SpringKeyframe<Value>
    let segment: _KeyframeSegment<Value>

    public init(_ to: Value, duration: TimeInterval? = nil, spring: Spring = Spring(), startVelocity: Value? = nil) {
        segment = _KeyframeSegment(kind: .spring(spring, start: startVelocity), to: to,
                                   duration: max(duration ?? spring.settlingDuration, 0))
    }

    public var body: SpringKeyframe<Value> { self }
    public func _keyframeSegments() -> [_KeyframeSegment<Value>] { [segment] }
}

/// Segments one after another (a builder's block).
public struct _KeyframeSequence<Value>: KeyframeTrackContent {
    public typealias Body = _KeyframeSequence<Value>
    let segments: [_KeyframeSegment<Value>]
    public var body: _KeyframeSequence<Value> { self }
    public func _keyframeSegments() -> [_KeyframeSegment<Value>] { segments }
}

/// Builds the content of a keyframe track from keyframes.
@resultBuilder
public struct KeyframeTrackContentBuilder<Value> {
    /// One branch of an `if`/`else` in a track.
    public struct Conditional<ConditionalValue, First: KeyframeTrackContent, Second: KeyframeTrackContent>: KeyframeTrackContent
    where ConditionalValue == First.Value, First.Value == Second.Value {
        public typealias Value = ConditionalValue
        public typealias Body = Conditional<ConditionalValue, First, Second>
        enum Storage {
            case first(First)
            case second(Second)
        }
        let storage: Storage

        public var body: Body { self }

        public func _keyframeSegments() -> [_KeyframeSegment<ConditionalValue>] {
            switch storage {
            case .first(let first): return first._keyframeSegments()
            case .second(let second): return second._keyframeSegments()
            }
        }
    }

    public static func buildExpression<K: KeyframeTrackContent>(_ expression: K) -> K where Value == K.Value { expression }

    public static func buildBlock() -> some KeyframeTrackContent<Value> { _KeyframeSequence<Value>(segments: []) }

    public static func buildPartialBlock<K: KeyframeTrackContent>(first: K) -> K where Value == K.Value { first }

    public static func buildPartialBlock(accumulated: some KeyframeTrackContent<Value>,
                                         next: some KeyframeTrackContent<Value>) -> some KeyframeTrackContent<Value> {
        _KeyframeSequence<Value>(segments: accumulated._keyframeSegments() + next._keyframeSegments())
    }

    public static func buildArray(_ components: [some KeyframeTrackContent<Value>]) -> some KeyframeTrackContent<Value> {
        _KeyframeSequence<Value>(segments: components.flatMap { $0._keyframeSegments() })
    }

    public static func buildEither<First, Second>(first component: First) -> Conditional<Value, First, Second>
    where Value == First.Value, First: KeyframeTrackContent, Second: KeyframeTrackContent, First.Value == Second.Value {
        Conditional(storage: .first(component))
    }

    public static func buildEither<First, Second>(second component: Second) -> Conditional<Value, First, Second>
    where Value == First.Value, First: KeyframeTrackContent, Second: KeyframeTrackContent, First.Value == Second.Value {
        Conditional(storage: .second(component))
    }
}

// MARK: - Keyframes

/// A track ready to sample: how long it runs and how it writes its property into a root value.
public struct _ResolvedKeyframeTrack<Root> {
    let duration: TimeInterval
    let apply: (inout Root, TimeInterval) -> Void
}

/// Keyframes for a whole value: one or more tracks, each moving one of its properties.
public protocol Keyframes<Value> {
    associatedtype Value = Self.Body.Value
    associatedtype Body: Keyframes

    @KeyframesBuilder<Self.Value> var body: Self.Body { get }

    /// The tracks. Composite keyframes get this from `body`.
    func _resolvedTracks() -> [_ResolvedKeyframeTrack<Value>]
}

extension Keyframes where Body.Value == Value {
    public func _resolvedTracks() -> [_ResolvedKeyframeTrack<Value>] { body._resolvedTracks() }
}

extension Keyframes where Body == Never {
    /// Primitive keyframes have no body.
    public var body: Never { fatalError("\(Self.self) has no body") }
}

extension Never: Keyframes {
    // `Value` is `Never`, from `Never`'s gesture conformance.
    public func _resolvedTracks() -> [_ResolvedKeyframeTrack<Never>] { [] }
}

/// Keyframes for one property (at `keyPath`) of a root value.
public struct KeyframeTrack<Root, Value, Content: KeyframeTrackContent>: Keyframes where Content.Value == Value {
    public typealias Body = Never
    let keyPath: WritableKeyPath<Root, Value>
    let content: Content

    public init(_ keyPath: WritableKeyPath<Root, Value>, @KeyframeTrackContentBuilder<Value> content: () -> Content) {
        self.keyPath = keyPath
        self.content = content()
    }

    /// This track as tracks of `Root`, the value the timeline animates.
    func _rootTrack() -> _ResolvedKeyframeTrack<Root> {
        let segments = content._keyframeSegments()
        let keyPath = keyPath
        return _ResolvedKeyframeTrack(duration: segments.reduce(0) { $0 + $1.duration }) { root, time in
            root[keyPath: keyPath] = _KeyframeMath.evaluate(segments, from: root[keyPath: keyPath], at: time)
        }
    }

    public func _resolvedTracks() -> [_ResolvedKeyframeTrack<Value>] {
        // As `Keyframes`, a track's value is its property's; only a track of the whole value maps one to one.
        guard let selfPath = keyPath as? WritableKeyPath<Value, Value> else { return [] }
        let segments = content._keyframeSegments()
        return [_ResolvedKeyframeTrack(duration: segments.reduce(0) { $0 + $1.duration }) { value, time in
            value[keyPath: selfPath] = _KeyframeMath.evaluate(segments, from: value[keyPath: selfPath], at: time)
        }]
    }
}

extension KeyframeTrack where Root == Value {
    public init(@KeyframeTrackContentBuilder<Root> content: () -> Content) {
        self.init(\Root.self, content: content)
    }
}

/// Tracks of a root value, collected by `KeyframesBuilder`.
public struct _KeyframeTracks<Value>: Keyframes {
    public typealias Body = Never
    let tracks: [_ResolvedKeyframeTrack<Value>]
    public func _resolvedTracks() -> [_ResolvedKeyframeTrack<Value>] { tracks }
}

/// Builds the keyframes of a whole value from tracks (or from keyframes, for a single track of the whole value).
@resultBuilder
public struct KeyframesBuilder<Value> {
    // Disfavored so that a track of the whole value, `KeyframeTrack { … }`, which also matches the overload below,
    // isn't ambiguous.
    @_disfavoredOverload
    public static func buildExpression<Content: Keyframes>(_ expression: Content) -> Content where Value == Content.Value {
        expression
    }

    /// A track of one property of the animated value: `KeyframeTrack(\.scale) { … }` finds its root here.
    public static func buildExpression<TrackValue, Content>(_ expression: KeyframeTrack<Value, TrackValue, Content>)
        -> _KeyframeTracks<Value>
    {
        _KeyframeTracks(tracks: [expression._rootTrack()])
    }

    public static func buildExpression<K: KeyframeTrackContent>(_ expression: K) -> K where Value == K.Value { expression }

    public static func buildBlock() -> some Keyframes<Value> { _KeyframeTracks<Value>(tracks: []) }

    public static func buildPartialBlock<Content: Keyframes>(first: Content) -> Content where Value == Content.Value { first }

    public static func buildPartialBlock<K: KeyframeTrackContent>(first: K) -> K where Value == K.Value { first }

    public static func buildPartialBlock(accumulated: some Keyframes<Value>, next: some Keyframes<Value>) -> some Keyframes<Value> {
        _KeyframeTracks(tracks: accumulated._resolvedTracks() + next._resolvedTracks())
    }

    public static func buildPartialBlock(accumulated: some KeyframeTrackContent<Value>,
                                         next: some KeyframeTrackContent<Value>) -> some KeyframeTrackContent<Value> {
        _KeyframeSequence<Value>(segments: accumulated._keyframeSegments() + next._keyframeSegments())
    }

    public static func buildArray(_ components: [some KeyframeTrackContent<Value>]) -> some KeyframeTrackContent<Value> {
        _KeyframeSequence<Value>(segments: components.flatMap { $0._keyframeSegments() })
    }

    public static func buildEither<First, Second>(first component: First)
        -> KeyframeTrackContentBuilder<Value>.Conditional<Value, First, Second>
    where Value == First.Value, First: KeyframeTrackContent, Second: KeyframeTrackContent, First.Value == Second.Value {
        KeyframeTrackContentBuilder<Value>.Conditional(storage: .first(component))
    }

    public static func buildEither<First, Second>(second component: Second)
        -> KeyframeTrackContentBuilder<Value>.Conditional<Value, First, Second>
    where Value == First.Value, First: KeyframeTrackContent, Second: KeyframeTrackContent, First.Value == Second.Value {
        KeyframeTrackContentBuilder<Value>.Conditional(storage: .second(component))
    }

    public static func buildFinalResult<Content: Keyframes>(_ component: Content) -> Content where Value == Content.Value {
        component
    }

    public static func buildFinalResult<Content: KeyframeTrackContent>(_ component: Content) -> KeyframeTrack<Value, Value, Content>
    where Value == Content.Value {
        KeyframeTrack(\Value.self) { component }
    }
}

// MARK: - Timeline

/// Keyframes sampled at any time: the value they give after `time` seconds, from `initialValue`.
public struct KeyframeTimeline<Value> {
    let initialValue: Value
    let tracks: [_ResolvedKeyframeTrack<Value>]

    public init(initialValue: Value, @KeyframesBuilder<Value> content: () -> some Keyframes<Value>) {
        self.initialValue = initialValue
        tracks = content()._resolvedTracks()
    }

    init(initialValue: Value, keyframes: some Keyframes<Value>) {
        self.initialValue = initialValue
        tracks = keyframes._resolvedTracks()
    }

    /// How long the longest track runs.
    public var duration: TimeInterval { tracks.map(\.duration).max() ?? 0 }

    /// The value `time` seconds in (clamped to the timeline).
    public func value(time: Double) -> Value {
        var value = initialValue
        for track in tracks { track.apply(&value, min(max(time, 0), track.duration)) }
        return value
    }

    /// The value at `progress` (0 to 1) of the way through.
    public func value(progress: Double) -> Value { value(time: min(max(progress, 0), 1) * duration) }
}

enum _KeyframeMath {
    /// `value` as a vector, through its animatable data or itself.
    static func vector<V>(_ value: V) -> (any VectorArithmetic)? {
        if let animatable = value as? any Animatable { return animatable.animatableData }
        return value as? any VectorArithmetic
    }

    /// `template` with its vector replaced by `vector`.
    static func value<V>(_ vector: any VectorArithmetic, like template: V) -> V {
        if let animatable = template as? any Animatable {
            func set<A: Animatable>(_ a: A) -> A {
                var a = a
                if let data = vector as? A.AnimatableData { a.animatableData = data }
                return a
            }
            return (set(animatable) as? V) ?? template
        }
        return (vector as? V) ?? template
    }

    /// The value of a track of `segments` starting at `start`, `time` seconds in.
    static func evaluate<V>(_ segments: [_KeyframeSegment<V>], from start: V, at time: TimeInterval) -> V {
        guard let vector = vector(start) else {
            // Not interpolatable: hold each keyframe's value from its start.
            var elapsed = 0.0, current = start
            for segment in segments where time >= elapsed {
                current = segment.to
                elapsed += segment.duration
            }
            return current
        }
        return value(evaluateVector(segments, start: vector, at: time), like: start)
    }

    private static func evaluateVector<V>(_ segments: [_KeyframeSegment<V>], start: any VectorArithmetic,
                                          at time: TimeInterval) -> any VectorArithmetic {
        func open<T: VectorArithmetic>(_ start: T) -> any VectorArithmetic { evaluateTyped(segments, start: start, at: time) }
        return open(start)
    }

    private static func evaluateTyped<T: VectorArithmetic, V>(_ segments: [_KeyframeSegment<V>], start: T,
                                                             at time: TimeInterval) -> T {
        func vec(_ v: V?) -> T? { v.flatMap { vector($0) as? T } }
        var from = start
        var velocity = T.zero
        var elapsed = 0.0
        for (index, segment) in segments.enumerated() {
            let to = vec(segment.to) ?? from
            let end = elapsed + segment.duration
            let isLast = index == segments.count - 1
            if time < end || isLast {
                let t = min(max(time - elapsed, 0), segment.duration)
                return sample(segment, from: from, to: to, velocity: velocity, at: t, vec: vec)
            }
            velocity = endVelocity(segment, from: from, to: to, velocity: velocity, vec: vec)
            from = to
            elapsed = end
        }
        return from
    }

    private static func sample<T: VectorArithmetic, V>(_ segment: _KeyframeSegment<V>, from: T, to: T, velocity: T,
                                                      at t: TimeInterval, vec: (V?) -> T?) -> T {
        let d = segment.duration
        switch segment.kind {
        case .move:
            return to
        case .linear(let curve):
            let p = d > 0 ? curve.value(at: t / d) : 1
            return from.interpolated(towards: to, amount: p)
        case let .cubic(startVelocity, endVelocity):
            guard d > 0 else { return to }
            let s = t / d
            let average = (to - from).scaled(by: 1 / d)
            let m0 = (vec(startVelocity) ?? average).scaled(by: d)
            let m1 = (vec(endVelocity) ?? average).scaled(by: d)
            let s2 = s * s, s3 = s2 * s
            let h00 = 2 * s3 - 3 * s2 + 1, h10 = s3 - 2 * s2 + s, h01 = -2 * s3 + 3 * s2, h11 = s3 - s2
            return from.scaled(by: h00) + m0.scaled(by: h10) + to.scaled(by: h01) + m1.scaled(by: h11)
        case let .spring(spring, startVelocity):
            return spring.value(fromValue: from, toValue: to, initialVelocity: vec(startVelocity) ?? velocity, time: t)
        }
    }

    private static func endVelocity<T: VectorArithmetic, V>(_ segment: _KeyframeSegment<V>, from: T, to: T, velocity: T,
                                                           vec: (V?) -> T?) -> T {
        let d = segment.duration
        switch segment.kind {
        case .move: return .zero
        case .linear(let curve):
            return d > 0 ? (to - from).scaled(by: curve.velocity(at: 1) / d) : .zero
        case let .cubic(_, endVelocity):
            return vec(endVelocity) ?? (d > 0 ? (to - from).scaled(by: 1 / d) : .zero)
        case let .spring(spring, startVelocity):
            return spring.velocity(fromValue: from, toValue: to, initialVelocity: vec(startVelocity) ?? velocity, time: d)
        }
    }
}

// MARK: - Animator views

/// Wraps any equatable value for comparison.
struct _AnyEquatable: Equatable {
    let base: Any
    let isEqual: (Any) -> Bool
    init<T: Equatable>(_ value: T) {
        base = value
        isEqual = { ($0 as? T) == value }
    }
    static func == (lhs: _AnyEquatable, rhs: _AnyEquatable) -> Bool { lhs.isEqual(rhs.base) }
}

/// Plays keyframes, rendering `content` with the value at each frame.
///
/// Repeating animators loop for as long as they're shown; triggered ones play once each time the trigger changes and
/// show `initialValue` otherwise.
nonisolated public struct KeyframeAnimator<Value, KeyframePath: Keyframes, Content: View>: View where Value == KeyframePath.Value {
    let initialValue: Value
    let repeating: Bool
    let trigger: _AnyEquatable?
    let content: (Value) -> Content
    let keyframes: (Value) -> KeyframePath
    @State private var start: Date?

    nonisolated public init(initialValue: Value, repeating: Bool = true, @ViewBuilder content: @escaping (Value) -> Content,
                            @KeyframesBuilder<Value> keyframes: @escaping (Value) -> KeyframePath) {
        self.initialValue = initialValue
        self.repeating = repeating
        trigger = nil
        self.content = content
        self.keyframes = keyframes
    }

    nonisolated public init(initialValue: Value, trigger: some Equatable, @ViewBuilder content: @escaping (Value) -> Content,
                            @KeyframesBuilder<Value> keyframes: @escaping (Value) -> KeyframePath) {
        self.initialValue = initialValue
        repeating = false
        self.trigger = _AnyEquatable(trigger)
        self.content = content
        self.keyframes = keyframes
    }

    @MainActor public var body: some View {
        let timeline = KeyframeTimeline(initialValue: initialValue, keyframes: keyframes(initialValue))
        let running = repeating || start != nil
        return TimelineView(.animation(paused: !running)) { context in
            content(frameValue(timeline, at: context.date))
        }
        .onAppear { if repeating { start = Date() } }
        .onChange(of: trigger) { _, _ in start = Date() }
    }

    @MainActor private func frameValue(_ timeline: KeyframeTimeline<Value>, at date: Date) -> Value {
        guard let start else { return repeating ? timeline.value(time: 0) : initialValue }
        let elapsed = date.timeIntervalSince(start)
        if repeating {
            let duration = timeline.duration
            return timeline.value(time: duration > 0 ? elapsed.truncatingRemainder(dividingBy: duration) : 0)
        }
        if elapsed >= timeline.duration {
            DispatchQueue.main.async { self.start = nil }
            return initialValue
        }
        return timeline.value(time: elapsed)
    }
}

/// Steps through `phases`, rendering `content` with each one for the length of its animation.
///
/// Without a trigger the phases loop for as long as the view is shown; with one they play once, back to the first,
/// each time it changes. AndroidKit switches the content at each phase instead of interpolating.
nonisolated public struct PhaseAnimator<Phase: Equatable, Content: View>: View {
    let phases: [Phase]
    let trigger: _AnyEquatable?
    let content: (Phase) -> Content
    let animation: (Phase) -> Animation?
    nonisolated public init(_ phases: some Sequence<Phase>, @ViewBuilder content: @escaping (Phase) -> Content,
                            animation: @escaping (Phase) -> Animation? = { _ in .default }) {
        self.phases = Array(phases)
        trigger = nil
        self.content = content
        self.animation = animation
    }

    nonisolated public init(_ phases: some Sequence<Phase>, trigger: some Equatable,
                            @ViewBuilder content: @escaping (Phase) -> Content,
                            animation: @escaping (Phase) -> Animation? = { _ in .default }) {
        self.phases = Array(phases)
        self.trigger = _AnyEquatable(trigger)
        self.content = content
        self.animation = animation
    }

    nonisolated public var body: some View {
        _PhaseAnimatorBody(animator: self)
    }

    struct _PhaseAnimatorBody: View {
        let animator: PhaseAnimator
        @State private var index = 0
        @State private var generation = 0

        var body: some View {
            Group {
                if animator.phases.isEmpty {
                    EmptyView()
                } else {
                    animator.content(animator.phases[min(index, animator.phases.count - 1)])
                }
            }
            .task(id: generation) { await play() }
            .onChange(of: animator.trigger) { _, _ in generation += 1 }
        }

        @MainActor private func play() async {
            let count = animator.phases.count
            guard count > 1 else { return }
            let loops = animator.trigger == nil
            if !loops && generation == 0 { return }
            repeat {
                for step in 1...count {
                    let next = step % count
                    let wait = animator.animation(animator.phases[next])?.duration ?? 0
                    try? await Task.sleep(nanoseconds: UInt64(max(wait, 1.0 / 60) * 1_000_000_000))
                    if Task.isCancelled { return }
                    index = next
                }
            } while loops && !Task.isCancelled
        }
    }
}
