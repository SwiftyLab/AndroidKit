import CoreGraphics
import Foundation
import UIKitFoundationShims

public struct CAMediaTimingFillMode: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let forwards = Self(rawValue: "forwards")
    public static let backwards = Self(rawValue: "backwards")
    public static let both = Self(rawValue: "both")
    public static let removed = Self(rawValue: "removed")
}

public protocol CAMediaTiming {
    var beginTime: CFTimeInterval { get set }
    var duration: CFTimeInterval { get set }
    var speed: Float { get set }
    var timeOffset: CFTimeInterval { get set }
    var repeatCount: Float { get set }
    var repeatDuration: CFTimeInterval { get set }
    var autoreverses: Bool { get set }
    var fillMode: CAMediaTimingFillMode { get set }
}

public struct CAMediaTimingFunctionName: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let linear = Self(rawValue: "linear")
    public static let easeIn = Self(rawValue: "easeIn")
    public static let easeOut = Self(rawValue: "easeOut")
    public static let easeInEaseOut = Self(rawValue: "easeInEaseOut")
    public static let `default` = Self(rawValue: "default")
}

/// A cubic Bézier timing curve from (0,0) to (1,1).
open class CAMediaTimingFunction: NSObject, @unchecked Sendable {
    public let c1: CGPoint, c2: CGPoint

    public init(controlPoints c1x: Float, _ c1y: Float, _ c2x: Float, _ c2y: Float) {
        c1 = CGPoint(x: CGFloat(c1x), y: CGFloat(c1y)); c2 = CGPoint(x: CGFloat(c2x), y: CGFloat(c2y))
        super.init()
    }
    public convenience init(name: CAMediaTimingFunctionName) {
        switch name {
        case .linear: self.init(controlPoints: 0, 0, 1, 1)
        case .easeIn: self.init(controlPoints: 0.42, 0, 1, 1)
        case .easeOut: self.init(controlPoints: 0, 0, 0.58, 1)
        case .easeInEaseOut: self.init(controlPoints: 0.42, 0, 0.58, 1)
        default: self.init(controlPoints: 0.25, 0.1, 0.25, 1)
        }
    }

    /// The curves this one is made of, each with where it starts and ends, when it's more than one.
    private var segments: [(from: CGPoint, to: CGPoint, curve: CAMediaTimingFunction)] = []

    /// Curves joined one after the other, as Android's path interpolators have them: two control points, the point where the
    /// next curve starts, its two control points, and so on. Four numbers are one curve.
    public static func _path(_ p: [CGFloat]) -> CAMediaTimingFunction {
        guard p.count > 4 else { return CAMediaTimingFunction(controlPoints: Float(p[0]), Float(p[1]), Float(p[2]), Float(p[3])) }
        let path = CAMediaTimingFunction(controlPoints: 0.2, 0, 0, 1)
        var from = CGPoint.zero
        for i in stride(from: 0, to: p.count, by: 6) {
            let to = i + 5 < p.count ? CGPoint(x: p[i + 4], y: p[i + 5]) : CGPoint(x: 1, y: 1)
            let width = to.x - from.x, height = to.y - from.y
            func y(_ y: CGFloat) -> Float { height == 0 ? 0 : Float((y - from.y) / height) }
            path.segments.append((from, to, CAMediaTimingFunction(controlPoints: Float((p[i] - from.x) / width), y(p[i + 1]), Float((p[i + 2] - from.x) / width), y(p[i + 3]))))
            from = to
        }
        return path
    }

    var _isLinear: Bool { c1.x == c1.y && c2.x == c2.y }

    /// The curve's y for x = `t`: Newton's method on the x polynomial, falling back to bisection.
    public func evaluate(_ t: CGFloat) -> CGFloat {
        if _isLinear { return t }
        if t <= 0 || t >= 1 { return t <= 0 ? 0 : 1 }
        if let (from, to, curve) = segments.first(where: { t <= $0.to.x }) {
            return from.y + (to.y - from.y) * curve.evaluate((t - from.x) / (to.x - from.x))
        }
        // Polynomial coefficients of x(s) and y(s).
        let cx = 3 * c1.x, bx = 3 * (c2.x - c1.x) - cx, ax = 1 - cx - bx
        let cy = 3 * c1.y, by = 3 * (c2.y - c1.y) - cy, ay = 1 - cy - by
        func x(_ s: CGFloat) -> CGFloat { ((ax * s + bx) * s + cx) * s }
        func dx(_ s: CGFloat) -> CGFloat { (3 * ax * s + 2 * bx) * s + cx }
        var s = t
        var solved = false
        for _ in 0..<8 {
            let err = x(s) - t
            if abs(err) < 1e-7 { solved = true; break }
            let d = dx(s)
            if abs(d) < 1e-6 { break }
            s -= err / d
        }
        if !solved || s < 0 || s > 1 {
            var lo: CGFloat = 0, hi: CGFloat = 1
            s = t
            for _ in 0..<40 {
                let v = x(s)
                if abs(v - t) < 1e-7 { break }
                if v < t { lo = s } else { hi = s }
                s = (lo + hi) / 2
            }
        }
        return ((ay * s + by) * s + cy) * s
    }

    public func getControlPoint(at idx: Int, values ptr: UnsafeMutablePointer<Float>) {
        let p: CGPoint = idx == 0 ? .zero : idx == 1 ? c1 : idx == 2 ? c2 : CGPoint(x: 1, y: 1)
        ptr[0] = Float(p.x); ptr[1] = Float(p.y)
    }
}

/// Animation delegate callbacks. Both are optional on iOS; here they have empty defaults.
public protocol CAAnimationDelegate: AnyObject {
    func animationDidStart(_ anim: CAAnimation)
    func animationDidStop(_ anim: CAAnimation, finished flag: Bool)
}
extension CAAnimationDelegate {
    public func animationDidStart(_ anim: CAAnimation) {}
    public func animationDidStop(_ anim: CAAnimation, finished flag: Bool) {}
}

open class CAAnimation: NSObject, CAMediaTiming, CAAction, @unchecked Sendable {
    open var timingFunction: CAMediaTimingFunction?
    /// Strong, as on iOS (an animation retains its delegate).
    open var delegate: (any CAAnimationDelegate)?
    open var isRemovedOnCompletion = true
    open var beginTime: CFTimeInterval = 0
    open var duration: CFTimeInterval = 0
    open var speed: Float = 1
    open var timeOffset: CFTimeInterval = 0
    open var repeatCount: Float = 0
    open var repeatDuration: CFTimeInterval = 0
    open var autoreverses = false
    open var fillMode: CAMediaTimingFillMode = .removed
    open var preferredFrameRateRange = CAFrameRateRange.default
    open var isEnabled = true
    /// Whether the layer has sent `animationDidStart`.
    var _started = false
    /// Whether the animation has ended (finished, or been removed) and told its delegate.
    var _stopped = false
    /// Values set through `setValue(_:forKey:)`, which iOS code uses to tag animations.
    var _values: [String: Any] = [:]
    /// Called once when the animation stops, after the delegate, with whether it finished.
    public var _stopHandlers: [(Bool) -> Void] = []
    /// When set, the animation shows this progress (0…1 through its curve, past either end for springs)
    /// instead of following the clock, and never finishes by itself: `UIViewPropertyAnimator` drives its
    /// animations this way.
    public var _progressOverride: CGFloat?

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init() }
    open class func defaultValue(forKey key: String) -> Any? {
        switch key {
        case "isRemovedOnCompletion", "removedOnCompletion": return true
        case "speed": return Float(1)
        default: return nil
        }
    }
    open func shouldArchiveValue(forKey key: String) -> Bool { true }
    open func run(forKey event: String, object anObject: Any, arguments dict: [AnyHashable: Any]?) {
        (anObject as? CALayer)?.add(self, forKey: event)
    }

    /// Key-value storage, as Core Animation's objects accept any key.
    open func value(forKey key: String) -> Any? {
        switch key {
        case "duration": return duration
        case "beginTime": return beginTime
        case "speed": return speed
        case "timeOffset": return timeOffset
        case "repeatCount": return repeatCount
        case "autoreverses": return autoreverses
        default: return _values[key] ?? Self.defaultValue(forKey: key)
        }
    }
    open func setValue(_ value: Any?, forKey key: String) {
        switch key {
        case "duration": duration = _cgScalar(value).map(Double.init) ?? duration
        case "beginTime": beginTime = _cgScalar(value).map(Double.init) ?? beginTime
        case "speed": speed = _cgScalar(value).map(Float.init) ?? speed
        case "timeOffset": timeOffset = _cgScalar(value).map(Double.init) ?? timeOffset
        case "repeatCount": repeatCount = _cgScalar(value).map(Float.init) ?? repeatCount
        case "autoreverses": autoreverses = (value as? Bool) ?? autoreverses
        default: _values[key] = value
        }
    }

    /// Stops the animation once: tells the delegate, then the stop handlers.
    func _stop(finished: Bool) {
        guard !_stopped else { return }
        _stopped = true
        delegate?.animationDidStop(self, finished: finished)
        let handlers = _stopHandlers
        _stopHandlers = []
        for h in handlers { h(finished) }
    }

    /// A copy, the layer's own, as iOS copies animations on `add(_:forKey:)`.
    open override func copy() -> Any { _copy() }
    open override func mutableCopy() -> Any { _copy() }
}

open class CAPropertyAnimation: CAAnimation, @unchecked Sendable {
    open var keyPath: String?
    open var isAdditive = false
    open var isCumulative = false
    open var valueFunction: CAValueFunction?
    public convenience init(keyPath path: String?) { self.init(); keyPath = path }
}

open class CABasicAnimation: CAPropertyAnimation, @unchecked Sendable {
    open var fromValue: Any?
    open var toValue: Any?
    open var byValue: Any?
}

/// A damped spring from the start value to the end value, `mass`, `stiffness` and `damping` in Core
/// Animation's units and `initialVelocity` in units of the whole distance per second. It follows the clock
/// for `duration` seconds (set it to `settlingDuration` to let it come to rest), ignoring `timingFunction`.
open class CASpringAnimation: CABasicAnimation, @unchecked Sendable {
    open var mass: CGFloat = 1
    open var stiffness: CGFloat = 100
    open var damping: CGFloat = 10
    open var initialVelocity: CGFloat = 0
    open var allowsOverdamping = false

    /// The time the spring takes to come to rest (within 0.1% of the distance), from its parameters.
    open var settlingDuration: CFTimeInterval {
        _SpringSolver(mass: mass, stiffness: stiffness, damping: damping, initialVelocity: initialVelocity,
                      allowsOverdamping: allowsOverdamping).settlingDuration
    }

    /// The spring's perceptual duration (iOS 17's `perceptualDuration`).
    open var perceptualDuration: CFTimeInterval {
        2 * Double.pi / Double(max((stiffness / max(mass, 1e-6)).squareRoot(), 1e-6))
    }

    /// How much the spring overshoots: 0 for none (critically damped), up to 1 for no damping.
    open var bounce: CGFloat {
        let critical = 2 * (stiffness * mass).squareRoot()
        let zeta = damping / max(critical, 1e-9)
        return zeta <= 1 ? 1 - zeta : 1 / zeta - 1
    }

    public required init?(coder: NSCoder) { super.init(coder: coder) }
    public override init() { super.init() }

    /// A spring that takes about `perceptualDuration` to get there and overshoots by `bounce` (−1…1), as in
    /// iOS 17; `duration` becomes its settling duration.
    public convenience init(perceptualDuration: CFTimeInterval, bounce: CGFloat) {
        self.init()
        let p = _SpringSolver.parameters(duration: perceptualDuration, bounce: bounce)
        mass = 1; stiffness = p.stiffness; damping = p.damping
        allowsOverdamping = bounce < 0
        duration = settlingDuration
    }
}

/// A damped harmonic oscillator, as `CASpringAnimation` and UIKit's springs move: progress 0 at time 0,
/// settling at 1.
public struct _SpringSolver: Sendable {
    public var mass: CGFloat, stiffness: CGFloat, damping: CGFloat, initialVelocity: CGFloat
    public var allowsOverdamping: Bool

    public init(mass: CGFloat, stiffness: CGFloat, damping: CGFloat, initialVelocity: CGFloat, allowsOverdamping: Bool = true) {
        self.mass = max(mass, 1e-6); self.stiffness = max(stiffness, 1e-6); self.damping = max(damping, 0)
        self.initialVelocity = initialVelocity; self.allowsOverdamping = allowsOverdamping
    }

    /// Stiffness and damping (for a mass of 1) of iOS 17's `duration`/`bounce` springs.
    public static func parameters(duration: Double, bounce: CGFloat) -> (stiffness: CGFloat, damping: CGFloat) {
        let d = max(duration, 0.01)
        let stiffness = CGFloat(pow(2 * Double.pi / d, 2))
        let damping = bounce >= 0 ? CGFloat(4 * Double.pi * Double(1 - bounce) / d)
                                  : CGFloat(4 * Double.pi / (d * Double(1 + bounce)))
        return (stiffness, damping)
    }

    /// The spring that UIKit's `usingSpringWithDamping:` and `UISpringTimingParameters(dampingRatio:)` use for
    /// an animation of `duration`: the given damping ratio, stiff enough to settle at the end of the duration.
    public static func fitting(duration: Double, dampingRatio: CGFloat, initialVelocity: CGFloat) -> _SpringSolver {
        let zeta = max(dampingRatio, 0.01)
        // Settling time scales as 1/ω: measure it at ω = 1, then pick ω so it equals the duration.
        let unit = _SpringSolver(mass: 1, stiffness: 1, damping: 2 * zeta, initialVelocity: 0).settlingDuration
        let omega = unit / max(duration, 0.01)
        return _SpringSolver(mass: 1, stiffness: CGFloat(omega * omega), damping: 2 * zeta * CGFloat(omega),
                             initialVelocity: initialVelocity)
    }

    var omega: Double { Double((stiffness / mass).squareRoot()) }
    var zeta: Double {
        let z = Double(damping / (2 * (stiffness * mass).squareRoot()))
        return allowsOverdamping ? z : min(z, 1)
    }

    /// Progress at `t` seconds (overshooting past 1 for an underdamped spring).
    public func progress(_ t: Double) -> Double {
        guard t > 0 else { return 0 }
        let w0 = omega, z = zeta, v0 = Double(initialVelocity)
        // Displacement from the target y = x - 1: y(0) = -1, y'(0) = v0.
        let y: Double
        if z < 0.9999 {
            let wd = w0 * (1 - z * z).squareRoot()
            let a = -1.0, b = (v0 + z * w0 * a) / wd
            y = exp(-z * w0 * t) * (a * cos(wd * t) + b * sin(wd * t))
        } else if z <= 1.0001 {
            // Critically damped: y = (a + b t) e^{-ω t}, y'(0) = b - ω a = v0.
            let a = -1.0, b = v0 + w0 * a
            y = (a + b * t) * exp(-w0 * t)
        } else {
            let s = w0 * (z * z - 1).squareRoot()
            let r1 = -z * w0 + s, r2 = -z * w0 - s
            // y = c1 e^{r1 t} + c2 e^{r2 t}, c1 + c2 = -1, r1 c1 + r2 c2 = v0.
            let c2 = (v0 + r1) / (r2 - r1)
            let c1 = -1 - c2
            y = c1 * exp(r1 * t) + c2 * exp(r2 * t)
        }
        return 1 + y
    }

    /// The first time after which the spring stays within 0.1% of the distance.
    public var settlingDuration: Double {
        let w0 = omega, z = max(zeta, 1e-3)
        // An upper bound from the envelope, then walk back to the last time it was outside the band.
        var limit = 10.0 / (z * w0) + 1
        if z >= 1 { limit = 40 / w0 + 1 }
        limit = min(limit, 60)
        let steps = 2000
        let dt = limit / Double(steps)
        var last = 0.0
        for i in 0...steps {
            let t = Double(i) * dt
            if abs(progress(t) - 1) > 0.001 { last = t }
        }
        return min(last + dt, limit)
    }
}

public struct CAAnimationCalculationMode: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let linear = Self(rawValue: "linear")
    public static let discrete = Self(rawValue: "discrete")
    public static let paced = Self(rawValue: "paced")
    public static let cubic = Self(rawValue: "cubic")
    public static let cubicPaced = Self(rawValue: "cubicPaced")
}

public struct CAAnimationRotationMode: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let rotateAuto = Self(rawValue: "auto")
    public static let rotateAutoReverse = Self(rawValue: "autoReverse")
}

open class CAKeyframeAnimation: CAPropertyAnimation, @unchecked Sendable {
    open var values: [Any]?
    open var path: CGPath?
    open var keyTimes: [NSNumber]?
    open var timingFunctions: [CAMediaTimingFunction]?
    open var calculationMode: CAAnimationCalculationMode = .linear
    open var tensionValues: [NSNumber]?
    open var continuityValues: [NSNumber]?
    open var biasValues: [NSNumber]?
    open var rotationMode: CAAnimationRotationMode?
    /// The flattened `path`, kept between frames (flattening it every frame would be the animation's main cost).
    var _samplerCache: (path: CGPath, sampler: _PathSampler)?
}

open class CAAnimationGroup: CAAnimation, @unchecked Sendable {
    open var animations: [CAAnimation]?
}

public struct CATransitionType: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let fade = Self(rawValue: "fade")
    public static let moveIn = Self(rawValue: "moveIn")
    public static let push = Self(rawValue: "push")
    public static let reveal = Self(rawValue: "reveal")
}

public struct CATransitionSubtype: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let fromRight = Self(rawValue: "fromRight")
    public static let fromLeft = Self(rawValue: "fromLeft")
    public static let fromTop = Self(rawValue: "fromTop")
    public static let fromBottom = Self(rawValue: "fromBottom")
}

/// Animates between what the layer showed before and what it shows now. Besides the public types, it takes
/// `"flip"` and `"cube"` (the private types iOS also accepts, `oglFlip` / `cube`) and `"pageCurl"` /
/// `"pageUnCurl"`, which flip here, with the subtypes as directions.
open class CATransition: CAAnimation, @unchecked Sendable {
    open var type: CATransitionType = .fade
    open var subtype: CATransitionSubtype?
    open var startProgress: Float = 0
    open var endProgress: Float = 1
    open var filter: Any?
    /// The layer as it was last drawn, captured when the transition is added.
    var _before: Any?
}

public struct CAValueFunctionName: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let rotateX = Self(rawValue: "rotateX")
    public static let rotateY = Self(rawValue: "rotateY")
    public static let rotateZ = Self(rawValue: "rotateZ")
    public static let scale = Self(rawValue: "scale")
    public static let scaleX = Self(rawValue: "scaleX")
    public static let scaleY = Self(rawValue: "scaleY")
    public static let scaleZ = Self(rawValue: "scaleZ")
    public static let translate = Self(rawValue: "translate")
    public static let translateX = Self(rawValue: "translateX")
    public static let translateY = Self(rawValue: "translateY")
    public static let translateZ = Self(rawValue: "translateZ")
}

/// Turns an animation's numbers into a transform (`rotateZ`, `scale`, `translateX`, …).
open class CAValueFunction: NSObject, @unchecked Sendable {
    public let name: CAValueFunctionName
    public init?(name: CAValueFunctionName) { self.name = name; super.init() }

    func _transform(_ value: Any?) -> CATransform3D? {
        let v = _vector(value) ?? []
        func n(_ i: Int, _ d: CGFloat) -> CGFloat { i < v.count ? CGFloat(v[i]) : d }
        switch name {
        case .rotateX: return CATransform3DMakeRotation(n(0, 0), 1, 0, 0)
        case .rotateY: return CATransform3DMakeRotation(n(0, 0), 0, 1, 0)
        case .rotateZ: return CATransform3DMakeRotation(n(0, 0), 0, 0, 1)
        case .scale: return v.count >= 3 ? CATransform3DMakeScale(n(0, 1), n(1, 1), n(2, 1)) : CATransform3DMakeScale(n(0, 1), n(0, 1), n(0, 1))
        case .scaleX: return CATransform3DMakeScale(n(0, 1), 1, 1)
        case .scaleY: return CATransform3DMakeScale(1, n(0, 1), 1)
        case .scaleZ: return CATransform3DMakeScale(1, 1, n(0, 1))
        case .translate: return CATransform3DMakeTranslation(n(0, 0), n(1, 0), n(2, 0))
        case .translateX: return CATransform3DMakeTranslation(n(0, 0), 0, 0)
        case .translateY: return CATransform3DMakeTranslation(0, n(0, 0), 0)
        case .translateZ: return CATransform3DMakeTranslation(0, 0, n(0, 0))
        default: return nil
        }
    }
}

public struct CAFrameRateRange: Hashable, Sendable {
    public var minimum: Float
    public var maximum: Float
    public var preferred: Float?
    public init(minimum: Float, maximum: Float, preferred: Float?) {
        self.minimum = minimum; self.maximum = maximum; self.preferred = preferred
    }
    public init(minimum: Float, maximum: Float) { self.init(minimum: minimum, maximum: maximum, preferred: nil) }
    public static let `default` = CAFrameRateRange(minimum: 0, maximum: 0, preferred: 0)
    public func isEqual(to range: CAFrameRateRange) -> Bool { self == range }
}

/// Batches layer changes and sets how implicit animations run. Changes apply at once; `flush()` runs the
/// display pass the frame loop relies on. Outside `begin()`/`commit()` settings go to an implicit
/// transaction that ends with the current turn of the main queue, as iOS's ends with the run loop's.
/// A completion block runs once every animation added during its transaction has stopped (or after the
/// next frame if there were none).
open class CATransaction: NSObject, @unchecked Sendable {
    final class Level {
        var values: [String: Any] = [:]
        var animations: [CAAnimation] = []
    }
    nonisolated(unsafe) static var levels: [Level] = []
    nonisolated(unsafe) static var implicitLevel: Level?
    nonisolated(unsafe) static var completions: [() -> Void] = []
    static var depth: Int { levels.count }

    open class func begin() { levels.append(Level()) }
    open class func commit() {
        guard let level = levels.popLast() else { return }
        finish(level)
        CALayer.markDirty()
    }
    private static func finish(_ level: Level) {
        guard let block = level.values["completion"] as? () -> Void else { return }
        let pending = level.animations.filter { !$0._stopped }
        if pending.isEmpty { completions.append(block); return }
        var remaining = pending.count
        for anim in pending {
            anim._stopHandlers.append { _ in
                remaining -= 1
                if remaining == 0 { block() }
            }
        }
    }
    /// Lays out and redraws what's pending. The frame loop calls this before compositing.
    open class func flush() {
        CALayer.displayPending()
    }
    /// Runs completion blocks queued by committed transactions; the frame loop calls this after drawing.
    public static func _runCompletions() {
        let blocks = completions
        completions = []
        for b in blocks { b() }
    }
    /// Notes an animation added to a layer, for the completion blocks of the open transactions.
    static func _noteAdded(_ anim: CAAnimation) {
        for level in levels { level.animations.append(anim) }
        implicitLevel?.animations.append(anim)
    }
    open class func lock() {}
    open class func unlock() {}
    open class func animationDuration() -> CFTimeInterval { _cgScalar(value(forKey: "animationDuration")).map(Double.init) ?? 0.25 }
    open class func setAnimationDuration(_ d: CFTimeInterval) { setValue(d, forKey: "animationDuration") }
    open class func animationTimingFunction() -> CAMediaTimingFunction? { value(forKey: "animationTimingFunction") as? CAMediaTimingFunction }
    open class func setAnimationTimingFunction(_ f: CAMediaTimingFunction?) { setValue(f, forKey: "animationTimingFunction") }
    open class func disableActions() -> Bool { (value(forKey: "disableActions") as? Bool) ?? false }
    open class func setDisableActions(_ flag: Bool) { setValue(flag, forKey: "disableActions") }
    open class func completionBlock() -> (() -> Void)? { value(forKey: "completion") as? () -> Void }
    open class func setCompletionBlock(_ block: (() -> Void)?) { setValue(block, forKey: "completion") }
    /// The innermost value: nested transactions inherit their outer ones' settings, as on iOS.
    open class func value(forKey key: String) -> Any? {
        for level in levels.reversed() { if let v = level.values[key] { return v } }
        return implicitLevel?.values[key]
    }
    open class func setValue(_ anObject: Any?, forKey key: String) {
        if let level = levels.last {
            level.values[key] = anObject
            return
        }
        if implicitLevel == nil {
            let level = Level()
            implicitLevel = level
            // The implicit transaction ends with this turn of the main queue.
            DispatchQueue.main.async {
                guard implicitLevel === level else { return }
                implicitLevel = nil
                finish(level)
                CALayer.markDirty()
            }
        }
        implicitLevel?.values[key] = anObject
    }
}

/// Calls its target every frame. The platform layer drives `_tick(timestamp:)` from the vsync callback.
/// As on iOS, the link keeps its target until it's invalidated.
open class CADisplayLink: NSObject, @unchecked Sendable {
    private var target: AnyObject?
    private let selector: Selector?
    private let handler: ((CADisplayLink) -> Void)?
    open private(set) var timestamp: CFTimeInterval = 0
    open private(set) var targetTimestamp: CFTimeInterval = 0
    open private(set) var duration: CFTimeInterval = 1.0 / 60
    open var isPaused = false { didSet { if !isPaused { CALayer.markDirty() } } }
    /// Frames per second the link fires at, at most the display's rate (0: every frame).
    open var preferredFramesPerSecond = 0
    /// The rate the link prefers: it fires at `preferred` (else `maximum`) frames per second when that's
    /// below the display's rate, skipping vsyncs in between.
    open var preferredFrameRateRange = CAFrameRateRange.default
    open var frameInterval = 1
    private var lastFired: CFTimeInterval?

    public init(target: Any, selector sel: Selector) {
        self.target = target as AnyObject
        selector = sel
        handler = nil
        super.init()
    }

    /// Android addition: a display link calling a closure, as `#selector` needs the ObjC runtime.
    public init(handler: @escaping (CADisplayLink) -> Void) {
        selector = nil
        self.handler = handler
        super.init()
    }

    nonisolated(unsafe) static var active: [CADisplayLink] = []
    open func add(to runloop: RunLoop, forMode mode: RunLoop.Mode) {
        if !Self.active.contains(where: { $0 === self }) { Self.active.append(self) }
        CALayer.markDirty()
    }
    open func remove(from runloop: RunLoop, forMode mode: RunLoop.Mode) { invalidate() }
    open func invalidate() {
        Self.active.removeAll { $0 === self }
        target = nil
    }

    /// True if any display link wants frames (the platform keeps vsync callbacks coming).
    public static var _wantsFrames: Bool { active.contains { !$0.isPaused } }

    /// The interval between firings the link asks for, or 0 for every vsync.
    var _interval: CFTimeInterval {
        let range = preferredFrameRateRange
        if let fps = range.preferred, fps > 0 { return 1 / Double(fps) }
        if range.maximum > 0 { return 1 / Double(range.maximum) }
        if preferredFramesPerSecond > 0 { return 1 / Double(preferredFramesPerSecond) }
        if frameInterval > 1 { return Double(frameInterval) / 60 }
        return 0
    }

    /// Fires active display links; called once per vsync with the frame time in seconds.
    public static func _tick(timestamp: CFTimeInterval, duration: CFTimeInterval) {
        for link in active where !link.isPaused {
            // Frames drawn outside the vsync callback (when Android asks for the window to be redrawn) can be later
            // than a vsync still on its way: a link's time never stands still or goes back.
            if let last = link.lastFired, timestamp <= last { continue }
            let interval = link._interval
            // Skip this vsync if firing would come too early for the link's rate (half a frame's slack).
            if interval > duration * 1.5, let last = link.lastFired, timestamp - last < interval - duration / 2 { continue }
            let step = interval > duration * 1.5 ? (duration * (interval / duration).rounded()) : duration
            link.lastFired = timestamp
            link.timestamp = timestamp
            link.duration = step
            link.targetTimestamp = timestamp + step
            if let handler = link.handler {
                handler(link)
            } else if let selector = link.selector, let target = link.target as? SelectorPerforming {
                target.perform(selector, with: link)
            }
        }
    }
}
