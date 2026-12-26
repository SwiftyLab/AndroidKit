import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import UIKitPlatform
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

/// One view controller transition (a presentation, a dismissal, a custom navigation push or pop, or a size
/// change): the context the animator and the interaction controller work in, and the coordinator view
/// controllers see as `transitionCoordinator`.
@MainActor final class _TransitionContext: NSObject, UIViewControllerContextTransitioning, UIViewControllerTransitionCoordinator {
    let containerView: UIView
    private weak var _fromVC: UIViewController?
    private weak var _toVC: UIViewController?
    private let _fromView: UIView?
    private let _toView: UIView?
    let isAnimated: Bool
    let presentationStyle: UIModalPresentationStyle
    var targetTransform: CGAffineTransform = .identity
    let _animator: (any UIViewControllerAnimatedTransitioning)?
    let _interactor: (any UIViewControllerInteractiveTransitioning)?
    var _initialFrames: [ObjectIdentifier: CGRect] = [:]
    var _finalFrames: [ObjectIdentifier: CGRect] = [:]
    /// Called once, when the transition completes (true) or is cancelled (false).
    var _onComplete: ((Bool) -> Void)?
    /// The controllers a size transition told; cleared when it ends.
    var _sizeChain: [UIViewController] = []
    /// A rotation's coordinator rather than a presentation's.
    let _isSizeTransition: Bool
    /// For a presentation (the to side) or a dismissal (the from side): the presentation controller whose
    /// `presentedView` that side's view is. It's asked when the animator wants the view, as on iOS, so a
    /// custom controller can make a wrapping view in `presentationTransitionWillBegin()`.
    weak var _presentedViewController: UIPresentationController?
    var _presentedViewKey: UITransitionContextViewKey?

    private(set) var isInteractive = false
    private(set) var initiallyInteractive = false
    private(set) var transitionWasCancelled = false
    private(set) var percentComplete: CGFloat = 0
    private(set) var _isFinished = false
    private var _started = false
    /// The animator called `completeTransition` while the user was still driving: it's held until the
    /// interaction's own finishing (or cancelling) animation ends.
    private var _heldCompletion = false
    private var _interactionRunning = false
    private var _alongside: [(animation: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?, completion: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?)] = []
    private var _alongsideRan = 0
    private var _interactionHandlers: [(any UIViewControllerTransitionCoordinatorContext) -> Void] = []

    init(container: UIView, from: UIViewController?, to: UIViewController?, fromView: UIView?, toView: UIView?,
         animated: Bool, style: UIModalPresentationStyle,
         animator: (any UIViewControllerAnimatedTransitioning)?, interactor: (any UIViewControllerInteractiveTransitioning)?) {
        containerView = container
        _fromVC = from
        _toVC = to
        _fromView = fromView
        _toView = toView
        isAnimated = animated
        presentationStyle = style
        _animator = animator
        _interactor = interactor
        _isSizeTransition = false
        super.init()
    }

    /// A size transition (a rotation): no controllers come or go.
    init(sizeTransitionIn window: UIWindow) {
        containerView = window
        _fromView = nil
        _toView = nil
        isAnimated = false
        presentationStyle = .none
        _animator = nil
        _interactor = nil
        _isSizeTransition = true
        super.init()
    }

    // MARK: UIViewControllerContextTransitioning

    func viewController(forKey key: UITransitionContextViewControllerKey) -> UIViewController? {
        key == .from ? _fromVC : key == .to ? _toVC : nil
    }

    func view(forKey key: UITransitionContextViewKey) -> UIView? {
        if let pc = _presentedViewController, key == _presentedViewKey { return pc.presentedView }
        return key == .from ? _fromView : key == .to ? _toView : nil
    }

    func initialFrame(for vc: UIViewController) -> CGRect { _initialFrames[ObjectIdentifier(vc)] ?? .zero }
    func finalFrame(for vc: UIViewController) -> CGRect { _finalFrames[ObjectIdentifier(vc)] ?? .zero }

    func updateInteractiveTransition(_ percentComplete: CGFloat) {
        self.percentComplete = min(1, max(0, percentComplete))
    }

    func pauseInteractiveTransition() {
        guard !isInteractive else { return }
        isInteractive = true
        _notifyInteractionChange()
    }

    func finishInteractiveTransition() {
        guard isInteractive else { return }
        isInteractive = false
        transitionWasCancelled = false
        _notifyInteractionChange()
    }

    func cancelInteractiveTransition() {
        guard isInteractive else { return }
        isInteractive = false
        transitionWasCancelled = true
        _notifyInteractionChange()
    }

    func completeTransition(_ didComplete: Bool) {
        guard !_isFinished else { return }
        // An animator whose animation ran out while the user drives the transition (its completion fires
        // after its duration, whatever the interaction does) waits for the interaction's end.
        if _interactionRunning || isInteractive {
            _heldCompletion = true
            return
        }
        _finish(didComplete)
    }

    private func _finish(_ didComplete: Bool) {
        _isFinished = true
        _animator?.animationEnded(didComplete)
        for entry in _alongside { entry.completion?(self) }
        _alongside = []
        let done = _onComplete
        _onComplete = nil
        done?(didComplete)
    }

    // MARK: UIViewControllerTransitionCoordinatorContext

    var isCancelled: Bool { transitionWasCancelled }
    var isInterruptible: Bool { false }
    var completionVelocity: CGFloat { (_interactor.flatMap { i in _OptionalRequirement.probe { i.completionSpeed } }) ?? 1 }
    var completionCurve: UIView.AnimationCurve {
        (_interactor.flatMap { i in _OptionalRequirement.probe { i.completionCurve } }) ?? .easeInOut
    }
    var transitionDuration: TimeInterval { _animator?.transitionDuration(using: self) ?? 0 }

    // MARK: UIViewControllerTransitionCoordinator

    @discardableResult
    func animate(alongsideTransition animation: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?,
                 completion: ((any UIViewControllerTransitionCoordinatorContext) -> Void)? = nil) -> Bool {
        guard !_isFinished else { return false }
        _alongside.append((animation, completion))
        // Added once the transition runs: animate it over what's left.
        if _started, !isInteractive, !_interactionRunning, let animation {
            _alongsideRan = _alongside.count
            UIView.animate(withDuration: transitionDuration * Double(1 - percentComplete), delay: 0, options: [.curveEaseInOut],
                           animations: { animation(self) })
        }
        return true
    }

    @discardableResult
    func animateAlongsideTransition(in view: UIView?, animation: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?,
                                    completion: ((any UIViewControllerTransitionCoordinatorContext) -> Void)? = nil) -> Bool {
        animate(alongsideTransition: animation, completion: completion)
    }

    func notifyWhenInteractionChanges(_ handler: @escaping (any UIViewControllerTransitionCoordinatorContext) -> Void) {
        _interactionHandlers.append(handler)
    }

    func notifyWhenInteractionEnds(_ handler: @escaping (any UIViewControllerTransitionCoordinatorContext) -> Void) {
        _interactionHandlers.append(handler)
    }

    private func _notifyInteractionChange() {
        for h in _interactionHandlers { h(self) }
    }

    /// Runs the alongside animations not run yet, inside whatever animation block is open.
    func _runAlongsideAnimations() {
        while _alongsideRan < _alongside.count {
            let entry = _alongside[_alongsideRan]
            _alongsideRan += 1
            entry.animation?(self)
        }
    }

    /// A size transition ends: the completions run.
    func _finishSizeTransition() {
        guard !_isFinished else { return }
        _isFinished = true
        for entry in _alongside { entry.completion?(self) }
        _alongside = []
    }

    // MARK: Running

    /// Starts the transition: through the interaction controller when there is one that wants to start
    /// interactively, else by running the animator (and the alongside animations with it).
    func _start() {
        _started = true
        if let interactor = _interactor, _OptionalRequirement.probe({ interactor.wantsInteractiveStart }) ?? true {
            isInteractive = true
            initiallyInteractive = true
            interactor.startInteractiveTransition(self)
            return
        }
        _runAnimator()
    }

    /// Runs the animator, with the alongside animations in an animation block of the same length.
    func _runAnimator() {
        guard let animator = _animator else { completeTransition(true); return }
        let duration = animator.transitionDuration(using: self)
        if isAnimated, duration > 0 {
            UIView.animate(withDuration: duration, delay: 0, options: [.curveEaseInOut], animations: { self._runAlongsideAnimations() })
        } else {
            UIView.performWithoutAnimation { self._runAlongsideAnimations() }
        }
        animator.animateTransition(using: self)
    }

    /// For `UIPercentDrivenInteractiveTransition`: runs the animator while recording the animations it (and
    /// the alongside blocks) make, so the interaction can scrub them.
    func _runAnimatorRecording() -> [_ScrubbedAnimation] {
        _interactionRunning = true
        var recorded: [CAAnimation] = []
        let saved = CALayer._didAddImplicitAnimation
        CALayer._didAddImplicitAnimation = { anim in
            recorded.append(anim)
            saved?(anim)
        }
        _runAnimator()
        CALayer._didAddImplicitAnimation = saved
        return _ScrubbedAnimation.locate(recorded, in: [(containerView.window ?? containerView).layer])
    }

    /// The interaction's finishing or cancelling animation ended: a completion the animator asked for
    /// meanwhile goes through now.
    func _interactionRunDidEnd() {
        _interactionRunning = false
        if _heldCompletion {
            _heldCompletion = false
            _finish(!transitionWasCancelled)
        }
    }
}

extension UIViewControllerTransitionCoordinator {
    /// As iOS's Objective-C import allows: the alongside animation without a completion.
    @discardableResult
    public func animate(alongsideTransition animation: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?) -> Bool {
        animate(alongsideTransition: animation, completion: nil)
    }

    /// The animation in another view's hierarchy, without a completion.
    @discardableResult
    public func animateAlongsideTransition(
        in view: UIView?, animation: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?
    ) -> Bool {
        animateAlongsideTransition(in: view, animation: animation, completion: nil)
    }
}

/// An animation an interactive transition scrubs, with the layer and key it runs on.
@MainActor struct _ScrubbedAnimation {
    let animation: CAAnimation
    let layer: CALayer
    let key: String

    /// Finds the layers the animations were added to, in every window.
    static func locate(_ animations: [CAAnimation], in roots: [CALayer]) -> [_ScrubbedAnimation] {
        guard !animations.isEmpty else { return [] }
        var wanted = Set(animations.map(ObjectIdentifier.init))
        var found: [_ScrubbedAnimation] = []
        func visit(_ layer: CALayer) {
            for key in layer.animationKeys() ?? [] {
                guard let a = layer.animation(forKey: key), wanted.contains(ObjectIdentifier(a)) else { continue }
                wanted.remove(ObjectIdentifier(a))
                found.append(_ScrubbedAnimation(animation: a, layer: layer, key: key))
            }
            for s in layer.sublayers ?? [] { visit(s) }
        }
        var seen = Set<ObjectIdentifier>()
        for root in roots + (UIApplication._shared?.windows ?? []).map(\.layer) where seen.insert(ObjectIdentifier(root)).inserted {
            visit(root)
        }
        return found
    }

    /// Holds the animation at `fraction` of the way.
    func hold(at fraction: CGFloat, total: CFTimeInterval) {
        animation.speed = 0
        // Far in the future: a held animation never counts as started or finished.
        animation.beginTime = CACurrentMediaTime() + 1e7
        animation.timeOffset = min(animation.duration, max(0, CFTimeInterval(fraction) * total))
    }

    /// Ends the animation where it is (its start, for a cancelled transition, whose model values go back).
    func end(cancelled: Bool) {
        if cancelled, let from = (animation as? CABasicAnimation)?.fromValue { _ScrubbedAnimation.set(key, from, on: layer) }
        layer.removeAnimation(forKey: key)
    }

    /// Sets a layer's model value for an animatable key, through its view where it has one.
    static func set(_ key: String, _ value: Any, on layer: CALayer) {
        let view = layer.delegate as? UIView
        UIView.performWithoutAnimation {
            switch (key, value) {
            case ("position", let p as CGPoint): if let view { view.center = p } else { layer.position = p }
            case ("bounds", let r as CGRect): if let view { view.bounds = r } else { layer.bounds = r }
            case ("bounds.size", let s as CGSize):
                if let view { view.bounds.size = s } else { layer.bounds.size = s }
            case ("opacity", let o as Float): if let view { view.alpha = CGFloat(o) } else { layer.opacity = o }
            case ("transform", let t as CATransform3D): layer.transform = t
            case ("backgroundColor", let c as CGColor):
                if let view { view.backgroundColor = UIColor(cgColor: c) } else { layer.backgroundColor = c }
            case ("cornerRadius", let r as CGFloat): layer.cornerRadius = r
            case ("shadowOpacity", let o as Float): layer.shadowOpacity = o
            case ("borderWidth", let w as CGFloat): layer.borderWidth = w
            case ("zPosition", let z as CGFloat): layer.zPosition = z
            default: break
            }
        }
    }
}

// MARK: - UIPercentDrivenInteractiveTransition

/// Drives an animator's `UIView` animations from a gesture: `update(_:)` scrubs them, `finish()` and
/// `cancel()` run them on to the end or back to the start at `completionSpeed`, after which the
/// animator's `completeTransition` (which it calls from its animations' completion) goes through.
@preconcurrency @MainActor open class UIPercentDrivenInteractiveTransition: NSObject, UIViewControllerInteractiveTransitioning {
    open var completionSpeed: CGFloat = 1
    open var completionCurve: UIView.AnimationCurve = .easeInOut
    open var timingCurve: (any UITimingCurveProvider)?
    open var wantsInteractiveStart = true
    open private(set) var percentComplete: CGFloat = 0
    open var duration: CGFloat { CGFloat(_context?.transitionDuration ?? 0) }

    private weak var _context: _TransitionContext?
    private var _foreignContext: (any UIViewControllerContextTransitioning)?
    private var _animations: [_ScrubbedAnimation] = []
    private var _link: CADisplayLink?

    public override init() { super.init() }

    open func startInteractiveTransition(_ transitionContext: any UIViewControllerContextTransitioning) {
        guard let context = transitionContext as? _TransitionContext else {
            // Another context: nothing to scrub; let its animator run.
            _foreignContext = transitionContext
            return
        }
        _context = context
        _animations = context._runAnimatorRecording()
        _apply(percentComplete)
    }

    open func update(_ percentComplete: CGFloat) {
        self.percentComplete = min(1, max(0, percentComplete))
        _apply(self.percentComplete)
        _context?.updateInteractiveTransition(self.percentComplete)
        _foreignContext?.updateInteractiveTransition(self.percentComplete)
    }

    open func pause() {
        _link?.invalidate()
        _link = nil
        _context?.pauseInteractiveTransition()
        _apply(percentComplete)
    }

    open func finish() { _run(to: 1) }
    open func cancel() { _run(to: 0) }

    private func _apply(_ fraction: CGFloat) {
        let total = CFTimeInterval(duration)
        for a in _animations { a.hold(at: fraction, total: total) }
    }

    /// Runs the animations from where they are to the end (1) or the start (0).
    private func _run(to target: CGFloat) {
        let cancelled = target == 0
        if cancelled { _context?.cancelInteractiveTransition() } else { _context?.finishInteractiveTransition() }
        if let foreign = _foreignContext {
            if cancelled { foreign.cancelInteractiveTransition() } else { foreign.finishInteractiveTransition() }
            // The transition is over for this controller: don't keep its context (and its views) alive.
            _foreignContext = nil
        }
        guard _context != nil else { return }
        let total = max(0.0001, CGFloat(duration))
        let speed = max(0.01, completionSpeed)
        let curve = completionCurve
        let start = percentComplete
        let remaining = abs(target - start) * total / speed
        var startTime: CFTimeInterval?
        _link?.invalidate()
        let link = CADisplayLink { [weak self] link in
            MainActor.assumeIsolated {
                guard let self else { link.invalidate(); return }
                let now = link.timestamp
                if startTime == nil { startTime = now }
                let t = remaining > 0 ? min(1, CGFloat((now - startTime!) / remaining)) : 1
                let eased = Self._ease(t, curve)
                self.percentComplete = start + (target - start) * eased
                self._apply(self.percentComplete)
                if t >= 1 { self._end(cancelled: cancelled) }
            }
        }
        _link = link
        link.add(to: .main, forMode: .common)
    }

    private func _end(cancelled: Bool) {
        _link?.invalidate()
        _link = nil
        for a in _animations { a.end(cancelled: cancelled) }
        _animations = []
        let context = _context
        _context = nil
        context?._interactionRunDidEnd()
    }

    private static func _ease(_ t: CGFloat, _ curve: UIView.AnimationCurve) -> CGFloat {
        switch curve {
        case .linear: return t
        case .easeIn: return t * t
        case .easeOut: return 1 - (1 - t) * (1 - t)
        default: return t * t * (3 - 2 * t)
        }
    }

    // MARK: @generated stubs begin UIPercentDrivenInteractiveTransition
    // MARK: @generated stubs end
}
