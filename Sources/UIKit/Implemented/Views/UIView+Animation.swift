import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims

// UIView's animation API. A block runs with a context that QuartzCore asks, through
// `CALayer._implicitAnimation`, for the animation of each change to a view's layer. Position, bounds and
// transform animate additively, as on iOS: each change animates the difference from the old value to the
// new one down to zero on top of the model value, so a change during a running animation blends into it
// instead of jumping. The rest replace what's on screen.

/// One running animation block: `animate`, a keyframe block, a transition or a property animator's.
@MainActor final class _UIViewAnimationContext {
    var duration: TimeInterval
    var delay: TimeInterval
    var options: UIView.AnimationOptions
    var timing: CAMediaTimingFunction?
    var spring: _SpringSolver?
    var repeatCount: Float = 0
    var autoreverses = false
    /// Set inside `animateKeyframes`: changes are recorded and become keyframe animations at the end.
    var keyframes: _UIKeyframeRecorder?
    /// Set for a property animator: it gets each animation (layer, key, animation, old model value).
    var driven: ((CALayer, String, CAAnimation, Any?) -> Void)?
    /// The completion, called once every animation the block made has stopped.
    var completion: ((Bool) -> Void)?
    /// A block nested with `modifyAnimations`: its animations count towards this context's completion.
    var forwardTo: _UIViewAnimationContext?
    /// The old model value of the change being animated, for `driven`.
    private var pendingOld: Any?
    private var pending = 0
    private var allFinished = true
    private var blockDone = false
    private var called = false

    init(duration: TimeInterval, delay: TimeInterval, options: UIView.AnimationOptions) {
        self.duration = duration
        self.delay = delay
        self.options = options
        timing = _UIViewAnimationContext.timing(for: options)
        if options.contains(.repeat) { repeatCount = .infinity }
        autoreverses = options.contains(.autoreverse)
    }

    static func timing(for options: UIView.AnimationOptions) -> CAMediaTimingFunction {
        switch (options.rawValue >> 16) & 0xF {
        case 1: return CAMediaTimingFunction(name: .easeIn)
        case 2: return CAMediaTimingFunction(name: .easeOut)
        case 3: return CAMediaTimingFunction(name: .linear)
        default: return CAMediaTimingFunction(name: .easeInEaseOut)
        }
    }

    /// Takes what an enclosing block sets, unless the options override it (iOS's nesting rules).
    func inherit(from outer: _UIViewAnimationContext?) {
        guard let outer, outer.keyframes == nil, outer.driven == nil else { return }
        if !options.contains(.overrideInheritedDuration) { duration = outer.duration }
        if !options.contains(.overrideInheritedCurve), (options.rawValue >> 16) & 0xF == 0, spring == nil {
            timing = outer.timing
            spring = outer.spring
        }
        if !options.contains(.overrideInheritedOptions) {
            if outer.repeatCount > 0 && repeatCount == 0 { repeatCount = outer.repeatCount }
            if outer.autoreverses { autoreverses = true }
        }
    }

    // MARK: Running

    nonisolated(unsafe) static var stack: [_UIViewAnimationContext] = []
    nonisolated(unsafe) static var additiveCounter = 0

    /// Runs `block` with this context making the animations, then arms the completion.
    func run(_ block: () -> Void) {
        let savedImplicit = CALayer._implicitAnimation
        let savedAdded = CALayer._didAddImplicitLayerAnimation
        var implicit = _ImplicitAnimation(duration: duration, delay: delay)
        implicit.appliesTo = { $0.delegate is UIView }
        implicit.factory = { [unowned self] layer, key, old, presented, new in
            self.make(layer, key, old, presented, new)
        }
        CALayer._implicitAnimation = implicit
        CALayer._didAddImplicitLayerAnimation = { [unowned self] layer, anim in self.didAdd(layer, anim) }
        _UIViewAnimationContext.stack.append(self)
        block()
        if options.contains(.layoutSubviews) {
            // Changes made during layout animate with the rest.
            for window in UIApplication._shared?._windows ?? [] { window.layoutIfNeeded() }
        }
        _UIViewAnimationContext.stack.removeLast()
        CALayer._implicitAnimation = savedImplicit
        CALayer._didAddImplicitLayerAnimation = savedAdded
    }

    /// Call after the block (and anything added for it) is done: completes when the animations stop.
    func finishBlock() {
        blockDone = true
        guard pending == 0 else { return }
        called = true
        guard let completion else { return }
        // Nothing animated: iOS still calls the completion asynchronously.
        DispatchQueue.main.async { completion(true) }
    }

    /// Waits for `anim` (stored in a layer) before completing.
    func track(_ anim: CAAnimation, view: UIView?) {
        if let forwardTo { forwardTo.track(anim, view: view); return }
        pending += 1
        let blocks = view != nil && !options.contains(.allowUserInteraction) && driven == nil
        if blocks, let view { UIView._blockInteraction(view, +1) }
        // Weakly: the handler lives in the view's own layer, so holding the view would keep a view with a
        // repeating animation alive forever.
        weak var blockedView = blocks ? view : nil
        anim._stopHandlers.append { [self] finished in
            if let blockedView { UIView._blockInteraction(blockedView, -1) }
            if !finished { allFinished = false }
            pending -= 1
            if pending == 0, blockDone, !called {
                called = true
                completion?(allFinished)
            }
        }
    }

    private func didAdd(_ layer: CALayer, _ anim: CAAnimation) {
        if let driven {
            driven(layer, (anim as? CAPropertyAnimation)?.keyPath ?? "", anim, pendingOld)
            return
        }
        track(anim, view: layer.delegate as? UIView)
    }

    /// The animation for a change of `key` on a view's layer.
    func make(_ layer: CALayer, _ key: String, _ old: Any?, _ presented: Any?, _ new: Any?) -> (CAAnimation, String)? {
        if let keyframes {
            keyframes.record(layer, key, presented, new)
            return nil
        }
        let now = layer.convertTime(CACurrentMediaTime(), from: nil)
        let additive = UIView._additiveKeys.contains(key)
        let anim: CABasicAnimation
        if let spring {
            let s = CASpringAnimation(keyPath: key)
            s.mass = spring.mass; s.stiffness = spring.stiffness; s.damping = spring.damping
            s.initialVelocity = spring.initialVelocity
            s.allowsOverdamping = spring.allowsOverdamping
            anim = s
            anim.duration = driven != nil ? duration : spring.settlingDuration
        } else {
            anim = CABasicAnimation(keyPath: key)
            anim.timingFunction = driven != nil ? nil : timing
            anim.duration = duration
        }
        var animKey = key
        if additive, let delta = _CAValueMath.subtract(old, new) {
            guard _CAValueMath.distance(delta, _CAValueMath.zero(like: delta)) > 1e-9 || driven != nil else { return nil }
            anim.isAdditive = true
            anim.fromValue = delta
            anim.toValue = _CAValueMath.zero(like: delta)
            _UIViewAnimationContext.additiveCounter += 1
            animKey = "\(key)-\(_UIViewAnimationContext.additiveCounter)"
        } else {
            if driven == nil, _CAValueMath.distance(presented, new) == 0 { return nil }
            anim.fromValue = presented
            anim.toValue = new
        }
        anim.beginTime = now + delay
        anim.fillMode = .backwards
        anim.repeatCount = repeatCount
        anim.autoreverses = autoreverses
        switch options.rawValue & 0x0F00_0000 {
        case UIView.AnimationOptions.preferredFramesPerSecond30.rawValue: anim.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 30, preferred: 30)
        case UIView.AnimationOptions.preferredFramesPerSecond60.rawValue: anim.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
        default: break
        }
        if driven != nil {
            anim._progressOverride = 0
            anim.isRemovedOnCompletion = false
            anim.beginTime = now
        }
        pendingOld = old
        return (anim, animKey)
    }
}

/// Records the changes of an `animateKeyframes` block, by layer and key.
@MainActor final class _UIKeyframeRecorder {
    struct Track {
        let layer: CALayer
        let key: String
        let initial: Any?
        var frames: [(start: Double, duration: Double, value: Any?)] = []
    }
    var tracks: [Track] = []
    /// The keyframe being recorded: changes outside `addKeyframe` span the whole animation.
    var current: (start: Double, duration: Double) = (0, 1)

    func record(_ layer: CALayer, _ key: String, _ presented: Any?, _ new: Any?) {
        if let i = tracks.firstIndex(where: { $0.layer === layer && $0.key == key }) {
            tracks[i].frames.append((current.start, current.duration, new))
        } else {
            tracks.append(Track(layer: layer, key: key, initial: presented, frames: [(current.start, current.duration, new)]))
        }
    }

    /// Values and key times for a track: the property holds each value until its next keyframe starts.
    static func keyframes(_ track: Track) -> (values: [Any], times: [NSNumber]) {
        var values: [Any] = [track.initial as Any]
        var times: [Double] = [0]
        var last = track.initial
        let frames = track.frames.enumerated().sorted { ($0.element.start, $0.offset) < ($1.element.start, $1.offset) }.map(\.element)
        for f in frames {
            let s = min(max(f.start, times.last!), 1)
            let e = min(max(s + max(f.duration, 0), s), 1)
            if s > times.last! { values.append(last as Any); times.append(s) }
            values.append(f.value as Any); times.append(e)
            last = f.value
        }
        if times.last! < 1 { values.append(last as Any); times.append(1) }
        return (values, times.map { NSNumber(value: $0) })
    }
}

extension UIView {
    static let _additiveKeys: Set<String> = ["position", "bounds", "transform"]

    struct _InteractionBlock {
        weak var view: UIView?
        var count: Int
    }
    /// Views with animations in flight that block touches (no `.allowUserInteraction`), and how many. The view
    /// is held weakly and checked, so a new view at a dead one's address isn't blocked.
    nonisolated(unsafe) static var _interactionBlocks: [ObjectIdentifier: _InteractionBlock] = [:]

    static func _blockInteraction(_ view: UIView, _ delta: Int) {
        let id = ObjectIdentifier(view)
        let old = _interactionBlocks[id].flatMap { $0.view === view ? $0.count : nil } ?? 0
        let n = old + delta
        _interactionBlocks[id] = n > 0 ? _InteractionBlock(view: view, count: n) : nil
    }

    var _isInteractionBlockedByAnimation: Bool {
        guard let block = UIView._interactionBlocks[ObjectIdentifier(self)] else { return false }
        return block.view === self
    }

    nonisolated(unsafe) static var _animationsEnabled = true

    /// Runs `animations` in a new context and completes when its animations stop.
    static func _animate(_ context: _UIViewAnimationContext, _ animations: () -> Void, _ completion: ((Bool) -> Void)?) {
        guard _animationsEnabled else {
            performWithoutAnimation(animations)
            if let completion { DispatchQueue.main.async { completion(true) } }
            return
        }
        context.inherit(from: _UIViewAnimationContext.stack.last)
        // A duration of 0 (or less) makes the changes at once, delay or not, as on iOS.
        guard context.duration > 0 || context.driven != nil else {
            performWithoutAnimation(animations)
            if let completion { DispatchQueue.main.async { completion(true) } }
            return
        }
        context.completion = completion
        context.run(animations)
        context.finishBlock()
    }

    // MARK: Animate

    public class func animate(withDuration duration: TimeInterval, delay: TimeInterval, options: UIView.AnimationOptions = [],
                            animations: () -> Void, completion: ((Bool) -> Void)? = nil) {
        _animate(_UIViewAnimationContext(duration: duration, delay: delay, options: options), animations, completion)
    }

    public class func animate(withDuration duration: TimeInterval, animations: () -> Void, completion: ((Bool) -> Void)? = nil) {
        animate(withDuration: duration, delay: 0, options: [], animations: animations, completion: completion)
    }

    public class func animate(withDuration duration: TimeInterval, animations: () -> Void) {
        animate(withDuration: duration, delay: 0, options: [], animations: animations, completion: nil)
    }

    /// A spring that settles within `duration`, with `dampingRatio` (1: no bounce) and the initial velocity
    /// as a fraction of the distance per second.
    public class func animate(withDuration duration: TimeInterval, delay: TimeInterval, usingSpringWithDamping dampingRatio: CGFloat,
                            initialSpringVelocity velocity: CGFloat, options: UIView.AnimationOptions = [],
                            animations: () -> Void, completion: ((Bool) -> Void)? = nil) {
        let context = _UIViewAnimationContext(duration: duration, delay: delay, options: options.union(.overrideInheritedCurve))
        context.spring = _SpringSolver.fitting(duration: duration, dampingRatio: dampingRatio, initialVelocity: velocity)
        _animate(context, animations, completion)
    }

    /// iOS 17's spring: `duration` is the perceptual duration and `bounce` runs from -1 (overdamped) to 1.
    @preconcurrency @MainActor public class func animate(springDuration duration: TimeInterval = 0.5, bounce: CGFloat = 0.0, initialSpringVelocity: CGFloat = 0.0, delay: TimeInterval = 0.0, options: UIView.AnimationOptions = [], animations: () -> Void, completion: ((Bool) -> Void)? = nil) {
        let (stiffness, damping) = _SpringSolver.parameters(duration: duration, bounce: bounce)
        let solver = _SpringSolver(mass: 1, stiffness: stiffness, damping: damping, initialVelocity: initialSpringVelocity, allowsOverdamping: true)
        let context = _UIViewAnimationContext(duration: solver.settlingDuration, delay: delay,
                                              options: options.union([.overrideInheritedCurve, .overrideInheritedDuration]))
        context.spring = solver
        _animate(context, animations, completion)
    }

    /// Runs the block with animations off, as iOS does: changes apply at once, and animation blocks
    /// started inside it don't animate either (`areAnimationsEnabled` is false in it).
    public class func performWithoutAnimation(_ actionsWithoutAnimation: () -> Void) {
        let saved = CALayer._implicitAnimation
        let savedEnabled = _animationsEnabled
        CALayer._implicitAnimation = nil
        _animationsEnabled = false
        defer { CALayer._implicitAnimation = saved; _animationsEnabled = savedEnabled }
        actionsWithoutAnimation()
    }

    public class var areAnimationsEnabled: Bool { _animationsEnabled }
    public class func setAnimationsEnabled(_ enabled: Bool) { _animationsEnabled = enabled }

    /// The duration of the animation block being run, or 0 outside one.
    public class var inheritedAnimationDuration: TimeInterval {
        guard let c = _UIViewAnimationContext.stack.last, CALayer._implicitAnimation != nil else { return 0 }
        return c.duration
    }

    /// Inside an animation block, makes the changes in `animations` repeat `count` times (and reverse).
    public class func modifyAnimations(withRepeatCount count: CGFloat, autoreverses: Bool, animations: () -> Void) {
        guard let outer = _UIViewAnimationContext.stack.last, CALayer._implicitAnimation != nil else {
            animations()
            return
        }
        let context = _UIViewAnimationContext(duration: outer.duration, delay: outer.delay, options: outer.options.union(.overrideInheritedOptions))
        context.timing = outer.timing
        context.spring = outer.spring
        context.repeatCount = Float(count)
        context.autoreverses = autoreverses
        context.driven = outer.driven
        context.keyframes = outer.keyframes
        // The outer block's completion waits for these too.
        context.forwardTo = outer.forwardTo ?? outer
        context.run(animations)
    }

    // MARK: Keyframes

    public class func animateKeyframes(withDuration duration: TimeInterval, delay: TimeInterval, options: UIView.KeyframeAnimationOptions = [], animations: () -> Void, completion: (@Sendable (Bool) -> Void)? = nil) {
        let viewOptions = UIView.AnimationOptions(rawValue: options.rawValue & ~0x1C00)
        let context = _UIViewAnimationContext(duration: duration, delay: delay, options: viewOptions)
        let recorder = _UIKeyframeRecorder()
        guard _animationsEnabled else {
            performWithoutAnimation(animations)
            if let completion { DispatchQueue.main.async { completion(true) } }
            return
        }
        context.inherit(from: _UIViewAnimationContext.stack.last)
        guard context.duration > 0 else {
            performWithoutAnimation(animations)
            if let completion { DispatchQueue.main.async { completion(true) } }
            return
        }
        context.keyframes = recorder
        context.completion = completion.map { c in { c($0) } }
        context.run(animations)
        context.keyframes = nil
        let mode: CAAnimationCalculationMode
        switch options.rawValue & 0x1C00 {
        case UIView.KeyframeAnimationOptions.calculationModeDiscrete.rawValue: mode = .discrete
        case UIView.KeyframeAnimationOptions.calculationModePaced.rawValue: mode = .paced
        case UIView.KeyframeAnimationOptions.calculationModeCubic.rawValue: mode = .cubic
        case UIView.KeyframeAnimationOptions.calculationModeCubicPaced.rawValue: mode = .cubicPaced
        default: mode = .linear
        }
        for track in recorder.tracks {
            let now = track.layer.convertTime(CACurrentMediaTime(), from: nil)
            let (values, times) = _UIKeyframeRecorder.keyframes(track)
            let anim = CAKeyframeAnimation(keyPath: track.key)
            anim.values = values
            anim.keyTimes = times
            anim.calculationMode = mode
            anim.duration = context.duration
            anim.beginTime = now + context.delay
            anim.fillMode = .backwards
            anim.repeatCount = context.repeatCount
            anim.autoreverses = context.autoreverses
            // The options' curve (ease in and out by default, as on iOS) spans the whole animation; each
            // keyframe is linear within it. Pass `.curveLinear`'s bits for an even pace.
            anim.timingFunction = context.timing
            let key = "keyframes.\(track.key)"
            track.layer.add(anim, forKey: key)
            if let stored = track.layer.animation(forKey: key) { context.track(stored, view: track.layer.delegate as? UIView) }
        }
        context.finishBlock()
    }

    /// Inside `animateKeyframes`, makes the changes in `animations` a keyframe starting and lasting the given
    /// fractions of the whole animation.
    public class func addKeyframe(withRelativeStartTime frameStartTime: Double, relativeDuration frameDuration: Double, animations: () -> Void) {
        guard let recorder = _UIViewAnimationContext.stack.last?.keyframes else {
            animations()
            return
        }
        let saved = recorder.current
        recorder.current = (frameStartTime, frameDuration)
        animations()
        recorder.current = saved
    }

    // MARK: Transitions

    /// The CATransition for a transition option, or nil for none.
    static func _transition(for options: UIView.AnimationOptions, duration: TimeInterval) -> CATransition? {
        let t = CATransition()
        switch (options.rawValue >> 20) & 0xF {
        case 1: t.type = CATransitionType(rawValue: "flip"); t.subtype = .fromLeft
        case 2: t.type = CATransitionType(rawValue: "flip"); t.subtype = .fromRight
        case 3: t.type = CATransitionType(rawValue: "pageCurl")
        case 4: t.type = CATransitionType(rawValue: "pageUnCurl")
        case 5: t.type = .fade
        case 6: t.type = CATransitionType(rawValue: "flip"); t.subtype = .fromTop
        case 7: t.type = CATransitionType(rawValue: "flip"); t.subtype = .fromBottom
        default: return nil
        }
        t.duration = duration
        let curve = (options.rawValue >> 16) & 0xF
        t.timingFunction = curve == 0 ? CAMediaTimingFunction(name: .easeInEaseOut) : _UIViewAnimationContext.timing(for: options)
        return t
    }

    /// Animates `view` from what it showed to what it shows after `animations` with the transition in
    /// `options`: cross-dissolve, a 3D flip, and a curl (shown as a flip about the horizontal axis).
    public class func transition(with view: UIView, duration: TimeInterval, options: UIView.AnimationOptions = [],
                               animations: (() -> Void)?, completion: ((Bool) -> Void)? = nil) {
        let context = _UIViewAnimationContext(duration: duration, delay: 0, options: options.union(.overrideInheritedDuration))
        context.completion = completion
        if _animationsEnabled, duration > 0, let t = _transition(for: options, duration: duration) {
            view.layer.add(t, forKey: "transition")
            if let stored = view.layer.animation(forKey: "transition") { context.track(stored, view: view) }
        }
        if let animations {
            if options.contains(.allowAnimatedContent), _animationsEnabled, duration > 0 {
                context.run(animations)
            } else {
                performWithoutAnimation(animations)
            }
        }
        context.finishBlock()
    }

    /// Replaces `fromView` with `toView` in its superview (or hides one and shows the other with
    /// `.showHideTransitionViews`), animating the superview with the transition in `options`.
    public class func transition(from fromView: UIView, to toView: UIView, duration: TimeInterval, options: UIView.AnimationOptions = [], completion: ((Bool) -> Void)? = nil) {
        guard let container = fromView.superview else {
            completion?(true)
            return
        }
        transition(with: container, duration: duration, options: options, animations: {
            if options.contains(.showHideTransitionViews) {
                fromView.isHidden = true
                toView.isHidden = false
            } else {
                container.insertSubview(toView, aboveSubview: fromView)
                fromView.removeFromSuperview()
            }
        }, completion: completion)
    }

    /// `.delete`: fades and shrinks the views, then removes them from their superviews, alongside
    /// `parallelAnimations`.
    public class func perform(_ animation: UIView.SystemAnimation, on views: [UIView], options: UIView.AnimationOptions = [], animations parallelAnimations: (() -> Void)?, completion: ((Bool) -> Void)? = nil) {
        animate(withDuration: 0.3, delay: 0, options: options, animations: {
            for v in views {
                v.alpha = 0
                v.transform = v.transform.scaledBy(x: 0.8, y: 0.8)
            }
            parallelAnimations?()
        }, completion: { finished in
            for v in views {
                v.removeFromSuperview()
                v.alpha = 1
                v.transform = .identity
            }
            completion?(finished)
        })
    }

    // MARK: Legacy begin/commit

    final class _LegacyBlock {
        var id: String?
        var context: UnsafeMutableRawPointer?
        var duration: TimeInterval = 0.2
        var delay: TimeInterval = 0
        var curve: UIView.AnimationCurve = .easeInOut
        var repeatCount: Float = 0
        var autoreverses = false
        var start: Date?
        var delegate: AnyObject?
        var willStart: Selector?
        var didStop: Selector?
        var animations: [(CALayer, CAAnimation)] = []
        /// The transition, added when it's set so it starts from what the view showed then.
        var transition: CAAnimation?
        var savedImplicit: _ImplicitAnimation?
        var savedAdded: ((CALayer, CAAnimation) -> Void)?
    }
    nonisolated(unsafe) static var _legacy: [_LegacyBlock] = []

    public class func beginAnimations(_ animationID: String?, context: UnsafeMutableRawPointer?) {
        let block = _LegacyBlock()
        block.id = animationID
        block.context = context
        block.savedImplicit = CALayer._implicitAnimation
        block.savedAdded = CALayer._didAddImplicitLayerAnimation
        _legacy.append(block)
        guard _animationsEnabled else { return }
        // Changes animate with placeholder settings, fixed up at the commit when they're all known.
        var implicit = _ImplicitAnimation(duration: 0.2)
        implicit.appliesTo = { $0.delegate is UIView }
        CALayer._implicitAnimation = implicit
        CALayer._didAddImplicitLayerAnimation = { layer, anim in block.animations.append((layer, anim)) }
    }

    public class func commitAnimations() {
        guard let block = _legacy.popLast() else { return }
        CALayer._implicitAnimation = block.savedImplicit
        CALayer._didAddImplicitLayerAnimation = block.savedAdded
        let options = UIView.AnimationOptions(rawValue: UInt(block.curve.rawValue) << 16)
        let begin = CACurrentMediaTime() + block.delay + max(0, block.start.map { $0.timeIntervalSinceNow } ?? 0)
        let context = _UIViewAnimationContext(duration: block.duration, delay: block.delay, options: options.union(.allowUserInteraction))
        // A duration of 0 shows the changes at once (CAAnimation would read 0 as a quarter second).
        let duration = max(block.duration, 1e-4)
        if let t = block.transition {
            t.duration = duration
            t.beginTime = begin
            t.fillMode = .backwards
            context.track(t, view: nil)
        }
        for (_, anim) in block.animations {
            anim.duration = duration
            anim.beginTime = begin
            anim.repeatCount = block.repeatCount
            anim.autoreverses = block.autoreverses
            anim.timingFunction = _UIViewAnimationContext.timing(for: options)
            context.track(anim, view: nil)
        }
        CALayer._setNeedsFrame()
        let delegate = block.delegate as? SelectorPerforming
        if let sel = block.willStart { delegate?.perform(sel, with: block.id) }
        if let sel = block.didStop, let delegate {
            context.completion = { _ in delegate.perform(sel, with: block.id) }
        }
        context.finishBlock()
    }

    private static var _currentLegacy: _LegacyBlock? { _legacy.last }
    public class func setAnimationBeginsFromCurrentState(_ fromCurrentState: Bool) {}
    public class func setAnimationCurve(_ curve: UIView.AnimationCurve) { _currentLegacy?.curve = curve }
    public class func setAnimationDelay(_ delay: TimeInterval) { _currentLegacy?.delay = delay }
    /// The delegate gets the will-start and did-stop selectors; it must adopt `SelectorPerforming` on Android.
    public class func setAnimationDelegate(_ delegate: Any?) { _currentLegacy?.delegate = delegate as AnyObject? }
    public class func setAnimationDidStop(_ selector: Selector?) { _currentLegacy?.didStop = selector }
    public class func setAnimationDuration(_ duration: TimeInterval) { _currentLegacy?.duration = duration }
    public class func setAnimationRepeatAutoreverses(_ repeatAutoreverses: Bool) { _currentLegacy?.autoreverses = repeatAutoreverses }
    public class func setAnimationRepeatCount(_ repeatCount: Float) { _currentLegacy?.repeatCount = repeatCount }
    public class func setAnimationStart(_ startDate: Date) { _currentLegacy?.start = startDate }
    public class func setAnimationTransition(_ transition: UIView.AnimationTransition, for view: UIView, cache: Bool) {
        guard let block = _currentLegacy, _animationsEnabled,
              let t = _transition(for: UIView.AnimationOptions(rawValue: UInt(transition.rawValue) << 20), duration: block.duration)
        else { return }
        // Held until the commit sets its timing.
        t.beginTime = CACurrentMediaTime() + 3600
        t.fillMode = .backwards
        view.layer.add(t, forKey: "transition")
        block.transition = view.layer.animation(forKey: "transition")
    }
    public class func setAnimationWillStart(_ selector: Selector?) { _currentLegacy?.willStart = selector }

    // MARK: Anchor point

    /// The point of the bounds (in unit coordinates) that `center` and `transform` refer to.
    public var anchorPoint: CGPoint {
        get { layer.anchorPoint }
        set { layer.anchorPoint = newValue }
    }
}
