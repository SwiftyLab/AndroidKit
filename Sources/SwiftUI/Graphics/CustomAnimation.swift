// Animations as curves over time: the CustomAnimation protocol and its context and state, the built-in curves
// and springs, unit curves, more spring math, vector arithmetic helpers, and geometry effects.
import CoreGraphics
import Foundation
import UIKit

// MARK: Custom animations

/// An animation's curve: the value it's reached at each time, from zero toward the whole change.
@preconcurrency
public protocol CustomAnimation: Hashable, Sendable {
    /// The part of `value` (the whole change) reached `time` seconds in, or nil once the animation is done.
    nonisolated func animate<V>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? where V: VectorArithmetic

    /// How fast the animation is moving at `time`, if it knows.
    nonisolated func velocity<V>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? where V: VectorArithmetic

    /// Whether this animation takes over from `previous`, which is still running, rather than adding to it.
    nonisolated func shouldMerge<V>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool
        where V: VectorArithmetic
}

extension CustomAnimation {
    public func velocity<V>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? where V: VectorArithmetic { nil }

    public func shouldMerge<V>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool
        where V: VectorArithmetic
    {
        false
    }
}

/// A key for a value an animation keeps between its steps.
public protocol AnimationStateKey {
    associatedtype Value
    static var defaultValue: Self.Value { get }
}

/// Values an animation keeps between its steps, by key.
public struct AnimationState<Value> where Value: VectorArithmetic {
    var storage: [ObjectIdentifier: Any] = [:]

    public init() {}

    public subscript<K>(key: K.Type) -> K.Value where K: AnimationStateKey {
        get { storage[ObjectIdentifier(key)] as? K.Value ?? K.defaultValue }
        set { storage[ObjectIdentifier(key)] = newValue }
    }
}

/// What an animation step has besides the value and time: its state, the environment, and whether the
/// animation has said it's logically complete.
public struct AnimationContext<Value> where Value: VectorArithmetic {
    public var state: AnimationState<Value>
    public var isLogicallyComplete: Bool
    public var environment: EnvironmentValues { storedEnvironment }
    let storedEnvironment: EnvironmentValues

    init(state: AnimationState<Value> = AnimationState(), isLogicallyComplete: Bool = false, environment: EnvironmentValues = EnvironmentValues()) {
        self.state = state
        self.isLogicallyComplete = isLogicallyComplete
        storedEnvironment = environment
    }

    /// The same context with another state, for animating another type of value.
    public func withState<T>(_ state: AnimationState<T>) -> AnimationContext<T> where T: VectorArithmetic {
        AnimationContext<T>(state: state, isLogicallyComplete: isLogicallyComplete, environment: storedEnvironment)
    }
}

extension Animation: Hashable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// The part of `value` reached at `time`, or nil once the animation is done.
    public func animate<V>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? where V: VectorArithmetic {
        base.animate(value: value, time: time, context: &context)
    }

    public func velocity<V>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? where V: VectorArithmetic {
        base.velocity(value: value, time: time, context: context)
    }

    public func shouldMerge<V>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool
        where V: VectorArithmetic
    {
        base.shouldMerge(previous: previous, value: value, time: time, context: &context)
    }

    /// The animation, saying it's logically complete after `duration` seconds (completions waiting for that run then).
    public func logicallyComplete(after duration: TimeInterval) -> Animation {
        Animation(_LogicallyCompleteAnimation(base: _AnimationBox(self), duration: duration))
    }

    public func hash(into hasher: inout Hasher) { hasher.combine(AnyHashable(base)) }

    public var description: String { String(describing: base) }
    public var debugDescription: String { "Animation(\(String(reflecting: base)))" }
    public var customMirror: Mirror { Mirror(self, children: ["base": base]) }
}

/// An animation as a custom animation, for the modifiers that wrap one.
struct _AnimationBox: CustomAnimation {
    let animation: Animation
    init(_ animation: Animation) { self.animation = animation }
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        animation.animate(value: value, time: time, context: &context)
    }
    func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? {
        animation.velocity(value: value, time: time, context: context)
    }
}

/// A timing curve over a duration.
struct _CurveAnimation: CustomAnimation {
    let curve: UnitCurve
    let duration: TimeInterval

    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        guard duration > 0, time < duration else { return nil }
        return value.scaled(by: curve.value(at: max(0, time) / duration))
    }

    func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? {
        guard duration > 0 else { return nil }
        return value.scaled(by: curve.velocity(at: min(max(0, time) / duration, 1)) / duration)
    }
}

/// A spring from zero to the change, with a start velocity as a fraction of it.
struct _SpringAnimation: CustomAnimation {
    let spring: Spring
    let initialVelocity: Double

    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        guard time < spring.settlingDuration(target: 1.0, initialVelocity: initialVelocity, epsilon: 0.001) else { return nil }
        return value.scaled(by: spring.value(target: 1.0, initialVelocity: initialVelocity, time: max(0, time)))
    }

    func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? {
        value.scaled(by: spring.velocity(target: 1.0, initialVelocity: initialVelocity, time: max(0, time)))
    }

    func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool {
        true
    }
}

struct _DelayedAnimation: CustomAnimation {
    let base: _AnimationBox
    let delay: TimeInterval
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        if time < delay { return .zero }
        return base.animate(value: value, time: time - delay, context: &context)
    }
}

struct _SpeedAnimation: CustomAnimation {
    let base: _AnimationBox
    let speed: Double
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        guard speed > 0 else { return .zero }
        return base.animate(value: value, time: time * speed, context: &context)
    }
}

struct _RepeatedAnimation: CustomAnimation {
    let base: _AnimationBox
    let count: Int?
    let autoreverses: Bool
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        let cycle = base.animation.duration
        guard cycle > 0 else { return nil }
        let index = Int((time / cycle).rounded(.down))
        if let count, index >= count { return nil }
        let local = time - Double(index) * cycle
        let reversed = autoreverses && index % 2 == 1
        var inner = context
        let reached = base.animate(value: value, time: reversed ? cycle - local : local, context: &inner) ?? (reversed ? .zero : value)
        return reached
    }
}

struct _LogicallyCompleteAnimation: CustomAnimation {
    let base: _AnimationBox
    let duration: TimeInterval
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        if time >= duration { context.isLogicallyComplete = true }
        return base.animate(value: value, time: time, context: &context)
    }
}

enum _AnimationTiming {
    /// How long `animation` runs (a repeating one, one cycle of it; a custom one, until it says it's done, up to a
    /// minute).
    static func duration(of animation: any CustomAnimation) -> TimeInterval {
        switch animation {
        case let curve as _CurveAnimation: return curve.duration
        case let spring as _SpringAnimation: return spring.spring.settlingDuration(target: 1.0, initialVelocity: spring.initialVelocity, epsilon: 0.001)
        case let delayed as _DelayedAnimation: return delayed.delay + delayed.base.animation.duration
        case let fast as _SpeedAnimation: return fast.speed > 0 ? fast.base.animation.duration / fast.speed : 0
        case let repeated as _RepeatedAnimation: return repeated.base.animation.duration * Double(repeated.count ?? 1)
        case let complete as _LogicallyCompleteAnimation: return complete.duration
        case let box as _AnimationBox: return box.animation.duration
        default:
            var context = AnimationContext<Double>()
            var time = 0.0
            while time < 60, animation.animate(value: 1.0, time: time, context: &context) != nil { time += 1.0 / 60 }
            return time
        }
    }
}

// MARK: Unit curves

/// A curve from (0, 0) to (1, 1): how far along a change is at each fraction of its time.
public struct UnitCurve: Hashable, Sendable {
    indirect enum Kind: Hashable, Sendable {
        case linear
        case bezier(Double, Double, Double, Double)
        case circularEaseIn, circularEaseOut, circularEaseInOut
        case inverse(Kind)
    }

    let kind: Kind

    public static let linear = UnitCurve(kind: .linear)
    public static let easeIn = UnitCurve(kind: .bezier(0.42, 0, 1, 1))
    public static let easeOut = UnitCurve(kind: .bezier(0, 0, 0.58, 1))
    public static let easeInOut = UnitCurve(kind: .bezier(0.42, 0, 0.58, 1))
    @available(*, deprecated, renamed: "easeInOut")
    public static let easeInEaseOut = UnitCurve.easeInOut
    public static let circularEaseIn = UnitCurve(kind: .circularEaseIn)
    public static let circularEaseOut = UnitCurve(kind: .circularEaseOut)
    public static let circularEaseInOut = UnitCurve(kind: .circularEaseInOut)

    /// A cubic Bézier curve with these control points (the ends are (0, 0) and (1, 1)).
    public static func bezier(startControlPoint: UnitPoint, endControlPoint: UnitPoint) -> UnitCurve {
        UnitCurve(kind: .bezier(Double(startControlPoint.x), Double(startControlPoint.y), Double(endControlPoint.x), Double(endControlPoint.y)))
    }

    /// The curve's value at `progress`, from 0 to 1.
    public func value(at progress: Double) -> Double { Self.value(kind, min(max(progress, 0), 1)) }

    /// The curve's slope at `progress`.
    public func velocity(at progress: Double) -> Double { Self.velocity(kind, min(max(progress, 0), 1)) }

    /// The curve with its axes swapped: for each value, the progress that reaches it.
    public var inverse: UnitCurve {
        switch kind {
        case .linear: return self
        case let .bezier(x1, y1, x2, y2): return UnitCurve(kind: .bezier(y1, x1, y2, x2))
        case .circularEaseIn: return .circularEaseOut
        case .circularEaseOut: return .circularEaseIn
        case .inverse(let base): return UnitCurve(kind: base)
        case .circularEaseInOut: return UnitCurve(kind: .inverse(kind))
        }
    }

    public static func == (a: UnitCurve, b: UnitCurve) -> Bool { a.kind == b.kind }
    public func hash(into hasher: inout Hasher) { hasher.combine(kind) }

    private static func value(_ kind: Kind, _ x: Double) -> Double {
        switch kind {
        case .linear: return x
        case let .bezier(x1, y1, x2, y2):
            let t = solveBezier(x, x1, x2)
            return bezier(t, y1, y2)
        case .circularEaseIn: return 1 - (1 - x * x).squareRoot()
        case .circularEaseOut: return (1 - (1 - x) * (1 - x)).squareRoot()
        case .circularEaseInOut:
            return x < 0.5 ? (1 - (1 - 4 * x * x).squareRoot()) / 2 : ((1 - pow(-2 * x + 2, 2)).squareRoot() + 1) / 2
        case .inverse(let base):
            // The progress whose value is x: the curves are increasing, so bisect.
            var lo = 0.0, hi = 1.0
            for _ in 0..<50 {
                let mid = (lo + hi) / 2
                if value(base, mid) < x { lo = mid } else { hi = mid }
            }
            return (lo + hi) / 2
        }
    }

    private static func velocity(_ kind: Kind, _ x: Double) -> Double {
        switch kind {
        case .linear: return 1
        case let .bezier(x1, y1, x2, y2):
            let t = solveBezier(x, x1, x2)
            let dx = derivative(t, x1, x2)
            return dx == 0 ? 0 : derivative(t, y1, y2) / dx
        default:
            let h = 1e-4, a = max(0, x - h), b = min(1, x + h)
            return (value(kind, b) - value(kind, a)) / (b - a)
        }
    }

    private static func bezier(_ t: Double, _ p1: Double, _ p2: Double) -> Double {
        let u = 1 - t
        return 3 * u * u * t * p1 + 3 * u * t * t * p2 + t * t * t
    }

    private static func derivative(_ t: Double, _ p1: Double, _ p2: Double) -> Double {
        let u = 1 - t
        return 3 * u * u * p1 + 6 * u * t * (p2 - p1) + 3 * t * t * (1 - p2)
    }

    /// The parameter where the curve's x is `x`: Newton's method, falling back to bisection.
    private static func solveBezier(_ x: Double, _ x1: Double, _ x2: Double) -> Double {
        var t = x
        for _ in 0..<8 {
            let error = bezier(t, x1, x2) - x
            if abs(error) < 1e-7 { return t }
            let d = derivative(t, x1, x2)
            if abs(d) < 1e-6 { break }
            t -= error / d
        }
        var lo = 0.0, hi = 1.0
        t = x
        for _ in 0..<60 {
            let value = bezier(t, x1, x2)
            if abs(value - x) < 1e-7 { break }
            if value < x { lo = t } else { hi = t }
            t = (lo + hi) / 2
        }
        return t
    }
}

// MARK: Springs

extension Spring {
    /// A spring with no bounce.
    public static var smooth: Spring { smooth() }
    public static func smooth(duration: TimeInterval = 0.5, extraBounce: Double = 0.0) -> Spring { Spring(duration: duration, bounce: extraBounce) }

    /// A spring with a little bounce.
    public static var snappy: Spring { snappy() }
    public static func snappy(duration: TimeInterval = 0.5, extraBounce: Double = 0.0) -> Spring {
        Spring(duration: duration, bounce: 0.15 + extraBounce)
    }

    /// A spring with a noticeable bounce.
    public static var bouncy: Spring { bouncy() }
    public static func bouncy(duration: TimeInterval = 0.5, extraBounce: Double = 0.0) -> Spring {
        Spring(duration: duration, bounce: 0.3 + extraBounce)
    }

    /// Moves `value` and `velocity` on by `deltaTime` toward `target`.
    public func update<V>(value: inout V, velocity: inout V, target: V, deltaTime: TimeInterval) where V: VectorArithmetic {
        let next = self.value(fromValue: value, toValue: target, initialVelocity: velocity, time: deltaTime)
        velocity = self.velocity(fromValue: value, toValue: target, initialVelocity: velocity, time: deltaTime)
        value = next
    }

    /// The force the spring puts on a mass at `position` moving at `velocity`, toward `target`.
    public func force<V>(target: V, position: V, velocity: V) -> V where V: VectorArithmetic {
        (target - position).scaled(by: stiffness) - velocity.scaled(by: damping)
    }

    /// The force for animatable values.
    public func force<V>(fromValue: V, toValue: V, position: V, velocity: V) -> V where V: Animatable {
        var result = fromValue
        result.animatableData = force(target: toValue.animatableData - fromValue.animatableData,
                                      position: position.animatableData - fromValue.animatableData, velocity: velocity.animatableData)
        return result
    }

    /// How long until the spring settles within `epsilon` of `toValue`, for animatable values.
    public func settlingDuration<V>(fromValue: V, toValue: V, initialVelocity: V, epsilon: Double) -> TimeInterval where V: Animatable {
        settlingDuration(target: toValue.animatableData - fromValue.animatableData, initialVelocity: initialVelocity.animatableData, epsilon: epsilon)
    }
}

// MARK: Vector arithmetic

extension VectorArithmetic {
    /// The value times `rhs`.
    public func scaled(by rhs: Double) -> Self {
        var copy = self
        copy.scale(by: rhs)
        return copy
    }

    /// Moves the value `amount` of the way to `other`.
    public mutating func interpolate(towards other: Self, amount: Double) {
        self = interpolated(towards: other, amount: amount)
    }

    /// The value `amount` of the way to `other`.
    public func interpolated(towards other: Self, amount: Double) -> Self { self + (other - self).scaled(by: amount) }
}

/// Several animatable values together.
public struct AnimatableValues<each Value>: VectorArithmetic where repeat each Value: VectorArithmetic {
    public var value: (repeat each Value)

    public init(_ value: repeat each Value) { self.value = (repeat each value) }

    public static var zero: AnimatableValues<repeat each Value> { AnimatableValues(repeat (each Value).zero) }

    public static func + (lhs: AnimatableValues<repeat each Value>, rhs: AnimatableValues<repeat each Value>) -> AnimatableValues<repeat each Value> {
        AnimatableValues(repeat (each lhs.value) + (each rhs.value))
    }

    public static func - (lhs: AnimatableValues<repeat each Value>, rhs: AnimatableValues<repeat each Value>) -> AnimatableValues<repeat each Value> {
        AnimatableValues(repeat (each lhs.value) - (each rhs.value))
    }

    public static func += (lhs: inout AnimatableValues<repeat each Value>, rhs: AnimatableValues<repeat each Value>) { lhs = lhs + rhs }

    public static func -= (lhs: inout AnimatableValues<repeat each Value>, rhs: AnimatableValues<repeat each Value>) { lhs = lhs - rhs }

    public mutating func scale(by rhs: Double) { value = (repeat (each value).scaled(by: rhs)) }

    public var magnitudeSquared: Double {
        var total = 0.0
        for element in repeat each value { total += element.magnitudeSquared }
        return total
    }

    public static func == (lhs: AnimatableValues<repeat each Value>, rhs: AnimatableValues<repeat each Value>) -> Bool {
        var equal = true
        func check<T: Equatable>(_ a: T, _ b: T) { if a != b { equal = false } }
        repeat check(each lhs.value, each rhs.value)
        return equal
    }
}

// MARK: Geometry effects

/// A modifier whose animatable data is its own: the older form of an animatable view modifier.
@available(*, deprecated, message: "use Animatable directly")
public protocol AnimatableModifier: Animatable, ViewModifier {}

/// A modifier that moves, scales or rotates the view it's applied to with a projection transform, without
/// changing its layout. AndroidKit applies the transform's affine part.
nonisolated public protocol GeometryEffect: Animatable, ViewModifier where Self.Body == Never {
    /// The transform for a view of `size`.
    func effectValue(size: CGSize) -> ProjectionTransform
}

extension GeometryEffect {
    /// The effect, applied after layout (AndroidKit's geometry effects never change layout).
    public func ignoredByLayout() -> _IgnoredByLayoutEffect<Self> { _IgnoredByLayoutEffect(base: self) }
}

/// A geometry effect that doesn't change its view's layout.
public struct _IgnoredByLayoutEffect<Base: GeometryEffect>: GeometryEffect {
    public var base: Base
    public typealias AnimatableData = Base.AnimatableData
    public var animatableData: Base.AnimatableData {
        get { base.animatableData }
        set { base.animatableData = newValue }
    }
    public func effectValue(size: CGSize) -> ProjectionTransform { base.effectValue(size: size) }
}

/// Applies a geometry effect's transform to the content's wrapper view.
@MainActor final class GeometryEffectNode: EffectNode<any GeometryEffect> {
    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        wrapper.transform = .identity
        super.placeContent(in: rect, proposal: proposal, container: container)
    }

    override func applyEffect(to view: _SwiftUIContainerView) {
        let size = view.bounds.size
        let effect = modifier.effectValue(size: size).affine
        // UIKit transforms a view about its center; the effect's transform is about its top leading corner.
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        view.transform = CGAffineTransform(translationX: center.x, y: center.y).concatenating(effect)
            .concatenating(CGAffineTransform(translationX: -center.x, y: -center.y))
    }
}
