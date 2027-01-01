// Animation, Transaction and the animation modifiers. `withAnimation` and `animation(_:value:)` animate the update
// they cause with a UIKit animation along the animation's curve; the animations themselves also compute their curves
// (see Graphics/CustomAnimation.swift).
import Foundation
import UIKit

/// How a change animates: a timing curve or spring, with delays, speeds and repeats. AndroidKit's views apply
/// changes without animating them, but an animation computes its values over time (`animate(value:time:context:)`)
/// for code that drives its own frames, such as keyframe and phase animators.
public struct Animation: Equatable, Sendable {
    /// The animation's curve.
    public let base: any CustomAnimation

    public init<A>(_ base: A) where A: CustomAnimation {
        self.base = (base as? _AnimationBox)?.animation.base ?? base
    }

    /// How long the animation takes to be logically complete, for callers that wait for it.
    var duration: Double { _AnimationTiming.duration(of: base) }

    public static let `default` = Animation(_CurveAnimation(curve: .easeInOut, duration: 0.35))
    public static let linear = Animation(_CurveAnimation(curve: .linear, duration: 0.35))
    public static let easeIn = Animation(_CurveAnimation(curve: .easeIn, duration: 0.35))
    public static let easeOut = Animation(_CurveAnimation(curve: .easeOut, duration: 0.35))
    public static let easeInOut = Animation(_CurveAnimation(curve: .easeInOut, duration: 0.35))
    public static let spring = Animation.spring(response: 0.5, dampingFraction: 0.825)
    public static let smooth = Animation.smooth(duration: 0.5)
    public static let snappy = Animation.snappy(duration: 0.5)
    public static let bouncy = Animation.bouncy(duration: 0.5)
    public static let interactiveSpring = Animation.interactiveSpring(response: 0.15, dampingFraction: 0.86, blendDuration: 0.25)

    public static func linear(duration: Double) -> Animation { Animation(_CurveAnimation(curve: .linear, duration: duration)) }
    public static func easeIn(duration: Double) -> Animation { Animation(_CurveAnimation(curve: .easeIn, duration: duration)) }
    public static func easeOut(duration: Double) -> Animation { Animation(_CurveAnimation(curve: .easeOut, duration: duration)) }
    public static func easeInOut(duration: Double) -> Animation { Animation(_CurveAnimation(curve: .easeInOut, duration: duration)) }
    public static func spring(response: Double = 0.5, dampingFraction: Double = 0.825, blendDuration: Double = 0) -> Animation {
        Animation(_SpringAnimation(spring: Spring(response: response, dampingRatio: dampingFraction), initialVelocity: 0))
    }
    public static func spring(duration: Double = 0.5, bounce: Double = 0, blendDuration: Double = 0) -> Animation {
        Animation(_SpringAnimation(spring: Spring(duration: duration, bounce: bounce), initialVelocity: 0))
    }
    public static func spring(_ spring: Spring, blendDuration: TimeInterval = 0.0) -> Animation {
        Animation(_SpringAnimation(spring: spring, initialVelocity: 0))
    }
    public static func interactiveSpring(response: Double = 0.15, dampingFraction: Double = 0.86, blendDuration: TimeInterval = 0.25) -> Animation {
        Animation(_SpringAnimation(spring: Spring(response: response, dampingRatio: dampingFraction), initialVelocity: 0))
    }
    public static func interactiveSpring(duration: TimeInterval = 0.15, extraBounce: Double = 0.0, blendDuration: TimeInterval = 0.25) -> Animation {
        Animation(_SpringAnimation(spring: Spring(duration: duration, bounce: 0.15 + extraBounce), initialVelocity: 0))
    }
    public static func interpolatingSpring(stiffness: Double, damping: Double, initialVelocity: Double = 0) -> Animation {
        interpolatingSpring(mass: 1, stiffness: stiffness, damping: damping, initialVelocity: initialVelocity)
    }
    public static func interpolatingSpring(mass: Double = 1.0, stiffness: Double, damping: Double, initialVelocity: Double = 0.0) -> Animation {
        Animation(_SpringAnimation(spring: Spring(mass: mass, stiffness: stiffness, damping: damping, allowOverDamping: true),
                                   initialVelocity: initialVelocity))
    }
    public static func interpolatingSpring(_ spring: Spring, initialVelocity: Double = 0.0) -> Animation {
        Animation(_SpringAnimation(spring: spring, initialVelocity: initialVelocity))
    }
    public static func interpolatingSpring(duration: TimeInterval = 0.5, bounce: Double = 0.0, initialVelocity: Double = 0.0) -> Animation {
        Animation(_SpringAnimation(spring: Spring(duration: duration, bounce: bounce), initialVelocity: initialVelocity))
    }
    public static var interpolatingSpring: Animation { interpolatingSpring(duration: 0.5, bounce: 0) }
    public static func smooth(duration: Double = 0.5, extraBounce: Double = 0) -> Animation {
        Animation(_SpringAnimation(spring: Spring.smooth(duration: duration, extraBounce: extraBounce), initialVelocity: 0))
    }
    public static func snappy(duration: Double = 0.5, extraBounce: Double = 0) -> Animation {
        Animation(_SpringAnimation(spring: Spring.snappy(duration: duration, extraBounce: extraBounce), initialVelocity: 0))
    }
    public static func bouncy(duration: Double = 0.5, extraBounce: Double = 0) -> Animation {
        Animation(_SpringAnimation(spring: Spring.bouncy(duration: duration, extraBounce: extraBounce), initialVelocity: 0))
    }
    public static func timingCurve(_ p1x: Double, _ p1y: Double, _ p2x: Double, _ p2y: Double, duration: TimeInterval = 0.35) -> Animation {
        timingCurve(.bezier(startControlPoint: UnitPoint(x: p1x, y: p1y), endControlPoint: UnitPoint(x: p2x, y: p2y)), duration: duration)
    }
    public static func timingCurve(_ curve: UnitCurve, duration: TimeInterval) -> Animation { Animation(_CurveAnimation(curve: curve, duration: duration)) }

    public func delay(_ delay: Double) -> Animation { Animation(_DelayedAnimation(base: _AnimationBox(self), delay: delay)) }
    public func speed(_ speed: Double) -> Animation { Animation(_SpeedAnimation(base: _AnimationBox(self), speed: speed)) }
    public func repeatCount(_ repeatCount: Int, autoreverses: Bool = true) -> Animation {
        Animation(_RepeatedAnimation(base: _AnimationBox(self), count: repeatCount, autoreverses: autoreverses))
    }
    public func repeatForever(autoreverses: Bool = true) -> Animation {
        Animation(_RepeatedAnimation(base: _AnimationBox(self), count: nil, autoreverses: autoreverses))
    }

    public static func == (lhs: Animation, rhs: Animation) -> Bool { AnyHashable(lhs.base) == AnyHashable(rhs.base) }
}

/// The context of a state change: its animation, if any.
public struct Transaction {
    public var animation: Animation?
    public var disablesAnimations = false
    public var isContinuous = false
    /// Values set through `TransactionKey`s, by key type.
    var _values: [ObjectIdentifier: Any] = [:]

    public init() {}
    public init(animation: Animation?) { self.animation = animation }
}

/// Runs `body`, animating the changes its state changes make: views move and resize along `animation`'s curve, and
/// views that appear fade in.
@discardableResult
public func withAnimation<Result>(_ animation: Animation? = .default, _ body: () throws -> Result) rethrows -> Result {
    try _AnimationContext.with(animation, body)
}

/// Runs `body`, animating its changes, then `completion` once the animation is done.
@discardableResult
public func withAnimation<Result>(_ animation: Animation? = .default, completionCriteria: AnimationCompletionCriteria = .logicallyComplete,
                                  _ body: () throws -> Result, completion: @escaping () -> Void) rethrows -> Result {
    let result = try _AnimationContext.with(animation, body)
    nonisolated(unsafe) let completion = completion
    DispatchQueue.main.asyncAfter(deadline: .now() + max(animation?.duration ?? 0, 0)) { completion() }
    return result
}

/// Runs `body` in `transaction`: its animation animates the changes, unless the transaction disables animations.
@discardableResult
public func withTransaction<Result>(_ transaction: Transaction, _ body: () throws -> Result) rethrows -> Result {
    try _AnimationContext.with(transaction.disablesAnimations ? nil : transaction.animation, body)
}

/// The animation of the state changes being made now: what `withAnimation` gives the updates they cause. A task
/// local, so it follows the changes to the main thread (`Graph.onMain` carries it along when it dispatches).
enum _AnimationContext {
    /// Boxed, as `Animation` holds an existential.
    struct Box: @unchecked Sendable { let animation: Animation? }

    @TaskLocal static var box: Box?

    /// The animation of the innermost `withAnimation` running now; nil outside one, `.some(nil)` in `withAnimation(nil)`.
    static var current: Animation?? { box.map(\.animation) }

    static func with<Result>(_ animation: Animation?, _ body: () throws -> Result) rethrows -> Result {
        try $box.withValue(Box(animation: animation), operation: body)
    }

    /// Runs `body` with the animation `captured` was, for work dispatched from inside `withAnimation`.
    static func restoring(_ captured: Box?, _ body: () -> Void) {
        $box.withValue(captured, operation: body)
    }
}

/// Runs UIKit animations along SwiftUI animations' curves.
@MainActor enum _UIKitAnimation {
    /// Runs `changes` in a UIKit animation shaped like `animation`.
    static func perform(_ animation: Animation, _ changes: () -> Void) {
        let (delay, speed, base) = unwrap(animation.base)
        let options: UIView.AnimationOptions = [.allowUserInteraction]
        if let spring = base as? _SpringAnimation {
            let duration = spring.spring.settlingDuration(target: 1, initialVelocity: spring.initialVelocity, epsilon: 0.001) / speed
            UIView.animate(withDuration: duration, delay: delay, usingSpringWithDamping: CGFloat(min(spring.spring.dampingRatio, 1)),
                           initialSpringVelocity: CGFloat(spring.initialVelocity), options: options, animations: changes)
            return
        }
        var curve: UIView.AnimationOptions = .curveEaseInOut
        var duration = animation.duration
        if let timed = base as? _CurveAnimation {
            duration = timed.duration
            switch timed.curve {
            case .linear: curve = .curveLinear
            case .easeIn: curve = .curveEaseIn
            case .easeOut: curve = .curveEaseOut
            default: curve = .curveEaseInOut
            }
        }
        UIView.animate(withDuration: duration / speed, delay: delay, options: options.union(curve), animations: changes)
    }

    /// The delay, speed and curve under an animation's delays and speeds.
    private static func unwrap(_ base: any CustomAnimation) -> (TimeInterval, Double, any CustomAnimation) {
        var delay: TimeInterval = 0, speed = 1.0, base = base
        while true {
            if let delayed = base as? _DelayedAnimation { delay += delayed.delay / speed; base = delayed.base.animation.base; continue }
            if let faster = base as? _SpeedAnimation, faster.speed > 0 { speed *= faster.speed; base = faster.base.animation.base; continue }
            if let repeated = base as? _RepeatedAnimation { base = repeated.base.animation.base; continue }
            return (delay, speed, base)
        }
    }
}

/// When an animation's completion runs.
public struct AnimationCompletionCriteria: Hashable, Sendable {
    let rawValue: Int
    public static let logicallyComplete = AnimationCompletionCriteria(rawValue: 0)
    public static let removed = AnimationCompletionCriteria(rawValue: 1)
}

/// How a view appears and disappears, with its type hidden. AndroidKit shows and removes views at once, so only the
/// identity phase is ever on screen; `_apply(to:phase:)` renders the others.
public struct AnyTransition: @unchecked Sendable {
    let _render: @MainActor (AnyView, TransitionPhase) -> AnyView

    init(_render: @escaping @MainActor (AnyView, TransitionPhase) -> AnyView) { self._render = _render }

    @MainActor func _apply<V: View>(to content: V, phase: TransitionPhase) -> AnyView { _render(AnyView(content), phase) }

    public static let identity = AnyTransition(IdentityTransition())
    public static let opacity = AnyTransition(OpacityTransition())
    public static let scale = AnyTransition(ScaleTransition(0))
    public static let slide = AnyTransition(SlideTransition())
    public static func scale(scale: CGFloat, anchor: UnitPoint = .center) -> AnyTransition {
        AnyTransition(ScaleTransition(Double(scale), anchor: anchor))
    }
    public static func move(edge: Edge) -> AnyTransition { AnyTransition(MoveTransition(edge: edge)) }
    public static func push(from edge: Edge) -> AnyTransition { AnyTransition(PushTransition(edge: edge)) }
    public static func offset(x: CGFloat = 0, y: CGFloat = 0) -> AnyTransition {
        AnyTransition(OffsetTransition(CGSize(width: x, height: y)))
    }
    public static func asymmetric(insertion: AnyTransition, removal: AnyTransition) -> AnyTransition {
        AnyTransition(_render: { content, phase in
            switch phase {
            case .willAppear: return insertion._render(content, phase)
            case .identity: return content
            case .didDisappear: return removal._render(content, phase)
            }
        })
    }
    public func combined(with other: AnyTransition) -> AnyTransition {
        let first = self
        return AnyTransition(_render: { content, phase in other._render(first._render(content, phase), phase) })
    }
    public func animation(_ animation: Animation?) -> AnyTransition { self }
}

/// How a view's content changes. AndroidKit replaces it at once.
public struct ContentTransition: Equatable, Sendable {
    let kind: Int
    let detail: Double
    init(kind: Int = 0, detail: Double = 0) { self.kind = kind; self.detail = detail }
    public static let identity = ContentTransition(kind: 0)
    public static let opacity = ContentTransition(kind: 1)
    public static let interpolate = ContentTransition(kind: 2)
    public static func numericText(countsDown: Bool = false) -> ContentTransition {
        ContentTransition(kind: 3, detail: countsDown ? -1 : 1)
    }
    public static func numericText(value: Double) -> ContentTransition { ContentTransition(kind: 4, detail: value) }
}

extension View {
    /// Animates the changes an update makes when `value` changes in it: views move and resize along the animation's
    /// curve, and views that appear fade in.
    public func animation<V: Equatable>(_ animation: Animation?, value: V) -> some View {
        modifier(_ValueAnimationModifier(animation: animation, value: _AnimatedValue(value)))
    }

    /// Animates every change the updates of this view make (deprecated on iOS).
    public func animation(_ animation: Animation?) -> some View {
        modifier(_ValueAnimationModifier(animation: animation, value: nil))
    }

    /// Animates the changes the modifiers in `body` make, on iOS; AndroidKit applies them at once. `body` gets this
    /// view, to modify.
    public func animation<V: View>(
        _ animation: Animation?, @ViewBuilder body: (PlaceholderContentView<Self>) -> V
    ) -> some View {
        body(PlaceholderContentView(content: self))
    }

    /// How the view appears and disappears. In an animated change AndroidKit fades appearing views in, whatever the
    /// transition, and removes disappearing ones at once; otherwise they come and go at once, as on iOS.
    public func transition(_ t: AnyTransition) -> some View { self }

    public func contentTransition(_ transition: ContentTransition) -> some View { self }

    public func transaction(_ transform: @escaping (inout Transaction) -> Void) -> some View { self }
}

/// A value `animation(_:value:)` watches, compared with the one before.
struct _AnimatedValue {
    let value: any Equatable
    init(_ value: any Equatable) { self.value = value }

    func equals(_ other: _AnimatedValue?) -> Bool {
        guard let other else { return false }
        func same<T: Equatable>(_ a: T) -> Bool { (other.value as? T) == a }
        return same(value)
    }
}

struct _ValueAnimationModifier: ViewModifier, _PrimitiveModifier {
    let animation: Animation?
    /// nil: every update animates.
    let value: _AnimatedValue?
    typealias Body = Never
    func makeNode() -> ViewNode { ValueAnimationNode() }
}

/// Asks the host to animate the update it's in when the watched value changed.
@MainActor final class ValueAnimationNode: ModifierNode<_ValueAnimationModifier> {
    override var isTransparent: Bool { true }
    private var last: _AnimatedValue?
    private var updated = false

    override func willUpdateContent() {
        let changed: Bool
        if let value = modifier.value {
            changed = last != nil && !value.equals(last)
            last = value
        } else {
            changed = updated
        }
        updated = true
        if changed, let animation = modifier.animation { host?.animateNextLayout(animation) }
    }
}
