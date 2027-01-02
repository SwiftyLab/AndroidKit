import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// MARK: - Timing parameters

/// A cubic Bézier timing curve, built in or custom.
@preconcurrency @MainActor open class UICubicTimingParameters: NSObject, UITimingCurveProvider {
    private var _curve: UIView.AnimationCurve = .easeInOut
    private var _c1 = CGPoint(x: 0.42, y: 0)
    private var _c2 = CGPoint(x: 0.58, y: 1)
    private var _custom = false

    open var animationCurve: UIView.AnimationCurve { _curve }
    open var controlPoint1: CGPoint { _c1 }
    open var controlPoint2: CGPoint { _c2 }

    public override init() { super.init() }
    public init(animationCurve curve: UIView.AnimationCurve) {
        super.init()
        _curve = curve
        switch curve {
        case .easeIn: (_c1, _c2) = (CGPoint(x: 0.42, y: 0), CGPoint(x: 1, y: 1))
        case .easeOut: (_c1, _c2) = (CGPoint(x: 0, y: 0), CGPoint(x: 0.58, y: 1))
        case .linear: (_c1, _c2) = (CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 1))
        case .easeInOut: (_c1, _c2) = (CGPoint(x: 0.42, y: 0), CGPoint(x: 0.58, y: 1))
        }
    }
    public required init?(coder: NSCoder) { super.init() }
    public init(controlPoint1 point1: CGPoint, controlPoint2 point2: CGPoint) {
        super.init()
        _c1 = point1
        _c2 = point2
        _custom = true
    }

    open var cubicTimingParameters: UICubicTimingParameters? { self }
    open var springTimingParameters: UISpringTimingParameters? { nil }
    open var timingCurveType: UITimingCurveType { _custom ? .cubic : .builtin }
    /// Timing parameters are immutable, so a copy is the same object.
    nonisolated open func copy(with zone: NSZone? = nil) -> Any { self }

    var _function: CAMediaTimingFunction {
        CAMediaTimingFunction(controlPoints: Float(_c1.x), Float(_c1.y), Float(_c2.x), Float(_c2.y))
    }

    // MARK: @generated stubs begin UICubicTimingParameters
    // MARK: @generated stubs end UICubicTimingParameters
}

/// A spring timing curve: a damping ratio fitted to the animation's duration, iOS 17's duration and
/// bounce, or a physical mass, stiffness and damping (which set the duration themselves).
@preconcurrency @MainActor open class UISpringTimingParameters: NSObject, UITimingCurveProvider {
    enum Mode {
        case ratio(CGFloat)
        case physical(_SpringSolver)
    }
    var _mode: Mode = .ratio(1)
    private var _velocity: CGVector = .zero

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init() }
    public convenience init(dampingRatio ratio: CGFloat) {
        self.init(dampingRatio: ratio, initialVelocity: .zero)
    }
    public init(dampingRatio ratio: CGFloat, initialVelocity velocity: CGVector) {
        super.init()
        _mode = .ratio(ratio)
        _velocity = velocity
    }
    public convenience init(duration: TimeInterval, bounce: CGFloat) {
        self.init(duration: duration, bounce: bounce, initialVelocity: .zero)
    }
    public init(duration: TimeInterval, bounce: CGFloat, initialVelocity velocity: CGVector) {
        super.init()
        let (stiffness, damping) = _SpringSolver.parameters(duration: duration, bounce: bounce)
        _mode = .physical(_SpringSolver(mass: 1, stiffness: stiffness, damping: damping, initialVelocity: velocity.dx))
        _velocity = velocity
    }
    public init(mass: CGFloat, stiffness: CGFloat, damping: CGFloat, initialVelocity velocity: CGVector) {
        super.init()
        _mode = .physical(_SpringSolver(mass: mass, stiffness: stiffness, damping: damping, initialVelocity: velocity.dx))
        _velocity = velocity
    }

    open var initialVelocity: CGVector { _velocity }
    open var cubicTimingParameters: UICubicTimingParameters? { nil }
    open var springTimingParameters: UISpringTimingParameters? { self }
    open var timingCurveType: UITimingCurveType { .spring }
    nonisolated open func copy(with zone: NSZone? = nil) -> Any { self }

    /// The spring for an animation of `duration`, and how long it really takes.
    func _solver(duration: TimeInterval) -> (_SpringSolver, TimeInterval) {
        switch _mode {
        case .ratio(let ratio):
            return (_SpringSolver.fitting(duration: duration, dampingRatio: ratio, initialVelocity: _velocity.dx), duration)
        case .physical(let solver):
            return (solver, solver.settlingDuration)
        }
    }

    // MARK: @generated stubs begin UISpringTimingParameters
    // MARK: @generated stubs end UISpringTimingParameters
}

// MARK: - Property animator

/// Animates the changes its blocks make, with a curve or spring, under control: it can be paused, scrubbed
/// through `fractionComplete`, reversed, continued with new timing and stopped. Its animations follow the
/// progress it sets each frame (`CAAnimation._progressOverride`), from a display link while it runs.
@preconcurrency @MainActor open class UIViewPropertyAnimator: NSObject, UIViewImplicitlyAnimating, UIViewAnimating {
    private var _duration: TimeInterval = 0
    private var _delay: TimeInterval = 0
    private var _timing: any UITimingCurveProvider = UICubicTimingParameters()
    private var _pending: [(block: () -> Void, delayFactor: CGFloat)] = []
    private var _completions: [(UIViewAnimatingPosition) -> Void] = []
    private var _state: UIViewAnimatingState = .inactive
    private var _running = false
    private var _reversed = false

    private struct Entry {
        let layer: CALayer
        let key: String
        let anim: CAAnimation
        let old: Any?
        /// The overall progress at which this animation starts (animations added later or with a delay).
        let start: CGFloat
    }
    private var _entries: [Entry] = []
    private var _blockedViews: [UIView] = []

    /// Where the animation is in time (0…1) and its progress through the curve there.
    private var _fraction: CGFloat = 0
    private var _progress: CGFloat = 0
    /// The current leg: from (fraction, progress) towards `target`, over `seconds`, along `curve`.
    private struct Segment {
        var f0: CGFloat, p0: CGFloat, target: CGFloat
        var seconds: TimeInterval
        var curve: (Double) -> Double
        /// Whether the curve keeps moving after reaching the end (a spring settling): x runs past 1.
        var settles: Bool
    }
    private var _segment: Segment?
    private var _segmentTime: TimeInterval = 0
    var _link: CADisplayLink?
    private var _lastTick: CFTimeInterval?
    private var _startAt: CFTimeInterval?
    private var _touchedSinceSegment = false

    /// Animators that are running (or waiting out their delay) are kept alive by the system on iOS; here by
    /// this list. A paused or stopped animator belongs to whoever holds it, so an abandoned one (and the
    /// views its blocks capture) goes away.
    nonisolated(unsafe) private static var live: [UIViewPropertyAnimator] = []

    deinit {
        // Released while paused or stopped: its animations go, leaving the views at their final values.
        let entries = _entries.map { ($0.layer, $0.anim) }
        let blocked = _blockedViews
        guard !entries.isEmpty || !blocked.isEmpty else { return }
        for (layer, anim) in entries {
            anim._progressOverride = nil
            if let key = layer.animationKeys()?.first(where: { layer.animation(forKey: $0) === anim }) {
                layer.removeAnimation(forKey: key)
            }
        }
        guard !blocked.isEmpty else { return }
        let unblock: @Sendable () -> Void = {
            MainActor.assumeIsolated { for v in blocked { UIView._blockInteraction(v, -1) } }
        }
        if Thread.isMainThread { unblock() } else { DispatchQueue.main.async(execute: unblock) }
    }

    open var isInterruptible = true
    open var isManualHitTestingEnabled = false
    open var isUserInteractionEnabled = true
    open var pausesOnCompletion = false
    open var scrubsLinearly = true
    open var flushUpdates = false

    public override init() { super.init() }

    public init(duration: TimeInterval, timingParameters parameters: any UITimingCurveProvider) {
        super.init()
        _duration = duration
        _timing = parameters
    }

    public convenience init(duration: TimeInterval, curve: UIView.AnimationCurve, animations: (() -> Void)? = nil) {
        self.init(duration: duration, timingParameters: UICubicTimingParameters(animationCurve: curve))
        if let animations { addAnimations(animations) }
    }

    public convenience init(duration: TimeInterval, controlPoint1 point1: CGPoint, controlPoint2 point2: CGPoint, animations: (() -> Void)? = nil) {
        self.init(duration: duration, timingParameters: UICubicTimingParameters(controlPoint1: point1, controlPoint2: point2))
        if let animations { addAnimations(animations) }
    }

    public convenience init(duration: TimeInterval, dampingRatio ratio: CGFloat, animations: (() -> Void)? = nil) {
        self.init(duration: duration, timingParameters: UISpringTimingParameters(dampingRatio: ratio))
        if let animations { addAnimations(animations) }
    }

    /// Makes an animator with the options' curve and starts it after `delay`.
    @discardableResult open class func runningPropertyAnimator(withDuration duration: TimeInterval, delay: TimeInterval, options: UIView.AnimationOptions = [], animations: @escaping () -> Void, completion: ((UIViewAnimatingPosition) -> Void)? = nil) -> Self {
        let curve = UIView.AnimationCurve(rawValue: Int((options.rawValue >> 16) & 0xF)) ?? .easeInOut
        let animator = UIViewPropertyAnimator(duration: duration, timingParameters: UICubicTimingParameters(animationCurve: curve))
        animator.isUserInteractionEnabled = options.contains(.allowUserInteraction)
        animator.addAnimations(animations)
        if let completion { animator.addCompletion(completion) }
        animator.startAnimation(afterDelay: delay)
        // Subclasses get a plain animator: `Self` would need a required initializer.
        return unsafeDowncast(animator, to: self)
    }

    open var duration: TimeInterval { _duration }
    open var delay: TimeInterval { _delay }
    open var timingParameters: (any UITimingCurveProvider)? { _timing }
    open var state: UIViewAnimatingState { _state }
    open var isRunning: Bool { _state == .active && _running }

    open var isReversed: Bool {
        get { _reversed }
        set {
            guard newValue != _reversed else { return }
            _reversed = newValue
            if _state == .active {
                _segment = nil
                _touchedSinceSegment = true
            }
        }
    }

    open var fractionComplete: CGFloat {
        get { _fraction }
        set {
            guard _state != .stopped, !_running else { return }
            if _state == .inactive { _activate() }
            _fraction = min(max(newValue, 0), 1)
            _progress = scrubsLinearly ? _fraction : CGFloat(_curve().curve(Double(_fraction)))
            _segment = nil
            _touchedSinceSegment = true
            _apply()
        }
    }

    // MARK: Adding animations and completions

    open func addAnimations(_ animation: @escaping () -> Void) { addAnimations(animation, delayFactor: 0) }

    open func addAnimations(_ animation: @escaping () -> Void, delayFactor: CGFloat) {
        guard _state != .stopped else { return }
        let factor = min(max(delayFactor, 0), 1)
        if _state == .inactive {
            _pending.append((animation, factor))
        } else {
            // Runs now, over the rest of the animation (after the delay's share of it).
            _run(animation, start: _progress + factor * (1 - _progress))
            _apply()
        }
    }

    open func addCompletion(_ completion: @escaping (UIViewAnimatingPosition) -> Void) {
        _completions.append(completion)
    }

    // MARK: Control

    open func startAnimation() {
        guard _state != .stopped else { return }
        if _state == .inactive { _activate() }
        _running = true
        _startAt = nil
        _beginTicking()
    }

    open func startAnimation(afterDelay delay: TimeInterval) {
        guard _state != .stopped else { return }
        _delay = delay
        if _state == .inactive { _activate() }
        _running = true
        _startAt = CACurrentMediaTime() + delay
        _beginTicking()
    }

    open func pauseAnimation() {
        guard _state != .stopped else { return }
        if _state == .inactive { _activate() }
        guard isInterruptible || !_running else { return }
        _running = false
        // A paused animator needs no frames until it's started or continued again.
        _endTicking()
    }

    open func continueAnimation(withTimingParameters parameters: (any UITimingCurveProvider)?, durationFactor: CGFloat) {
        guard _state == .active else { return }
        if let parameters { _timing = parameters }
        let seconds = Double(durationFactor > 0 ? durationFactor : 1) * _duration * Double(abs(_target - _fraction))
        _segment = _makeSegment(seconds: seconds)
        _segmentTime = 0
        _touchedSinceSegment = false
        _running = true
        _beginTicking()
    }

    open func stopAnimation(_ withoutFinishing: Bool) {
        guard _state == .active else { return }
        _running = false
        _endTicking()
        if withoutFinishing {
            _settle(at: .current)
            _state = .inactive
        } else {
            _state = .stopped
        }
    }

    open func finishAnimation(at finalPosition: UIViewAnimatingPosition) {
        guard _state == .stopped else { return }
        _settle(at: finalPosition)
        _state = .inactive
        _callCompletions(finalPosition)
    }

    // MARK: Internals

    private var _target: CGFloat { _reversed ? 0 : 1 }

    /// The curve as a function of x (0…1 over the duration), and the duration it really takes.
    private func _curve() -> (curve: (Double) -> Double, seconds: TimeInterval, settles: Bool) {
        if let spring = _timing.springTimingParameters {
            let (solver, seconds) = spring._solver(duration: _duration)
            return ({ x in solver.progress(x * max(seconds, 1e-6)) }, seconds, true)
        }
        let function = (_timing.cubicTimingParameters ?? UICubicTimingParameters())._function
        return ({ x in Double(function.evaluate(CGFloat(x))) }, _duration, false)
    }

    private func _makeSegment(seconds: TimeInterval? = nil) -> Segment {
        let (curve, full, settles) = _curve()
        let span = abs(_target - _fraction)
        return Segment(f0: _fraction, p0: _progress, target: _target, seconds: seconds ?? full * Double(span),
                       curve: curve, settles: settles)
    }

    /// Runs the pending blocks: their changes become animations that follow this animator.
    private func _activate() {
        _state = .active
        let pending = _pending
        _pending = []
        for (block, factor) in pending { _run(block, start: factor) }
        _apply()
    }

    private func _run(_ block: () -> Void, start: CGFloat) {
        let context = _UIViewAnimationContext(duration: max(_duration, 0.001), delay: 0, options: [.allowUserInteraction])
        context.timing = nil
        context.driven = { [weak self] layer, key, anim, old in
            guard let self else { return }
            self._entries.append(Entry(layer: layer, key: key, anim: anim, old: old, start: start))
            if !self.isUserInteractionEnabled, let view = layer.delegate as? UIView {
                UIView._blockInteraction(view, +1)
                self._blockedViews.append(view)
            }
        }
        context.run(block)
    }

    /// Shows the current progress on every animation.
    private func _apply() {
        for e in _entries {
            let local: CGFloat
            if e.start <= 0 {
                local = _progress
            } else if e.start >= 1 {
                local = _progress >= 1 ? 1 : 0
            } else {
                local = max(0, (_progress - e.start) / (1 - e.start))
            }
            e.anim._progressOverride = local
        }
        CALayer._setNeedsFrame()
    }

    private func _beginTicking() {
        _lastTick = nil
        if !UIViewPropertyAnimator.live.contains(where: { $0 === self }) { UIViewPropertyAnimator.live.append(self) }
        guard _link == nil else { return }
        let link = CADisplayLink { [weak self] link in
            guard let self else { link.invalidate(); return }
            self._tick(link.timestamp)
        }
        link.add(to: .main, forMode: .common)
        _link = link
    }

    private func _endTicking() {
        _link?.invalidate()
        _link = nil
        _lastTick = nil
        UIViewPropertyAnimator.live.removeAll { $0 === self }
    }

    private func _tick(_ now: CFTimeInterval) {
        guard _state == .active, _running else { return }
        if let at = _startAt {
            guard now >= at else { return }
            _startAt = nil
            _lastTick = now
            return
        }
        let dt = _lastTick.map { min(max(now - $0, 0), 0.1) } ?? 0
        _lastTick = now
        if _segment == nil || _touchedSinceSegment {
            _segment = _makeSegment()
            _segmentTime = 0
            _touchedSinceSegment = false
        }
        guard var seg = _segment else { return }
        _segmentTime += dt
        let x = seg.seconds > 0 ? _segmentTime / seg.seconds : 1
        let done = x >= 1
        let xc = seg.settles ? x : min(x, 1)
        let eased = done ? 1 : CGFloat(seg.curve(xc))
        _fraction = seg.f0 + (seg.target - seg.f0) * CGFloat(min(x, 1))
        _progress = seg.p0 + (seg.target - seg.p0) * eased
        seg.seconds = max(seg.seconds, 0)
        _segment = seg
        _apply()
        if done { _reachedEnd(seg.target >= 1 ? .end : .start) }
    }

    private func _reachedEnd(_ position: UIViewAnimatingPosition) {
        _fraction = position == .end ? 1 : 0
        _progress = _fraction
        _apply()
        _running = false
        _endTicking()
        if pausesOnCompletion { return }
        _settle(at: position)
        _state = .inactive
        _callCompletions(position)
    }

    /// Ends the animations, leaving the model at `position`.
    private func _settle(at position: UIViewAnimatingPosition) {
        var values: [(CALayer, String, Any?)] = []
        switch position {
        case .current:
            for e in _entries { values.append((e.layer, e.key, e.layer.presentation()?.value(forKeyPath: e.key))) }
        case .start:
            for e in _entries.reversed() { values.append((e.layer, e.key, e.old)) }
        case .end:
            break
        }
        for e in _entries {
            e.anim._progressOverride = nil
            if let key = e.layer.animationKeys()?.first(where: { e.layer.animation(forKey: $0) === e.anim }) {
                e.layer.removeAnimation(forKey: key)
            }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        UIView.performWithoutAnimation {
            for (layer, key, value) in values { layer.setValue(value, forKeyPath: key) }
        }
        CATransaction.commit()
        _entries = []
        for v in _blockedViews { UIView._blockInteraction(v, -1) }
        _blockedViews = []
        _segment = nil
        _fraction = position == .end ? 1 : (position == .start ? 0 : _fraction)
        CALayer._setNeedsFrame()
    }

    private func _callCompletions(_ position: UIViewAnimatingPosition) {
        let completions = _completions
        _completions = []
        for c in completions { c(position) }
    }

    // MARK: @generated stubs begin UIViewPropertyAnimator
    // MARK: @generated stubs end UIViewPropertyAnimator
}
