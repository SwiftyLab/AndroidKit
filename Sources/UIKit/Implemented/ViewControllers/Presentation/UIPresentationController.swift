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

/// Manages a presented view controller: the container view over the window, where the presented view goes
/// in it, and what happens around it during the transitions (dimming, the presenter's look). The base class
/// presents full screen, as iOS's does; `UISheetPresentationController`, `UIPopoverPresentationController`
/// and the built-in full-screen and alert controllers subclass it, and so can apps (with
/// `modalPresentationStyle = .custom` and a transitioning delegate that makes one).
@preconcurrency @MainActor open class UIPresentationController: NSObject, UITraitChangeObservable, UIAppearanceContainer, UITraitEnvironment, UIContentContainer, UIFocusEnvironment {
    /// The presented controller. A controller kept by the presented controller itself (the one made for its
    /// style, or a popover's adaptive sheet) holds it weakly, or neither would ever be freed; the presenter
    /// keeps the presented controller alive while it shows.
    var _presented: UIViewController {
        get { _presentedStrong ?? _presentedWeak! }
        set { if _holdsPresentedWeakly { _presentedWeak = newValue } else { _presentedStrong = newValue } }
    }
    private var _presentedStrong: UIViewController?
    private weak var _presentedWeak: UIViewController?
    var _holdsPresentedWeakly = false {
        didSet {
            guard _holdsPresentedWeakly != oldValue else { return }
            if _holdsPresentedWeakly, let vc = _presentedStrong { _presentedWeak = vc; _presentedStrong = nil }
            if !_holdsPresentedWeakly, let vc = _presentedWeak { _presentedStrong = vc }
        }
    }
    weak var _presenting: UIViewController?
    /// The style this controller presents with (after `.automatic` resolves, and after adaptation).
    var _style: UIModalPresentationStyle = .custom
    var _transitionStyle: UIModalTransitionStyle = .coverVertical
    /// The controller this one stands in for after adaptation (a popover shown as a sheet): the delegate and
    /// the callbacks belong to it.
    weak var _adaptedFrom: UIPresentationController?
    /// For an adaptive sheet without a delegate of its own: the controller whose delegate it reports to.
    weak var _forwardDelegate: UIPresentationController?
    var _container: _PresentationContainerView?
    private var _keyboardObserver: NSObjectProtocol?

    public init(presentedViewController: UIViewController, presenting presentingViewController: UIViewController?) {
        _presentedStrong = presentedViewController
        _presenting = presentingViewController
        super.init()
    }

    public override convenience init() {
        self.init(presentedViewController: UIViewController(), presenting: nil)
    }

    open var presentedViewController: UIViewController { _presented }
    open var presentingViewController: UIViewController { _presenting ?? _presented._presentation.presenting ?? _presented }
    open weak var delegate: (any UIAdaptivePresentationControllerDelegate)?

    open var containerView: UIView? { _container }
    open var presentedView: UIView? { presentedViewController.view }
    open var presentationStyle: UIModalPresentationStyle { _style }

    /// Full screen by default; subclasses return the presented view's frame.
    open var frameOfPresentedViewInContainerView: CGRect { containerView?.bounds ?? .zero }
    open var shouldPresentInFullscreen: Bool { true }
    /// Whether the presenter's view leaves the window once the presentation ends (only full-screen styles).
    open var shouldRemovePresentersView: Bool { false }

    open var overrideTraitCollection: UITraitCollection? { didSet { _TraitChanges.setNeedsUpdate() } }
    open var backgroundEffect: UIVisualEffect?

    /// The traits `traitCollectionDidChange(_:)` was last called with (or first seen).
    var _reportedTraits: UITraitCollection?

    /// Whether what's presented floats above its presenter (sheets, popovers): dark backgrounds are a step lighter.
    var _isElevated: Bool { false }

    /// The presenting controller's traits (as on iOS: a presentation inherits its presenter's, including its
    /// `overrideUserInterfaceStyle`), with `overrideTraitCollection` on top.
    open var traitCollection: UITraitCollection {
        let base = _presenting?.traitCollection ?? containerView?.traitCollection ?? UIScreen.main.traitCollection
        let level = _isElevated ? UITraitCollection(traitsFrom: [base, UITraitCollection(userInterfaceLevel: .elevated)]) : base
        let overridden = overrideTraitCollection.map { UITraitCollection(traitsFrom: [level, $0]) } ?? level
        return _traitState?.resolve(overridden, style: .unspecified) ?? overridden
    }
    open func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {}

    // MARK: Trait overrides and registrations

    /// `traitOverrides` and the trait change registrations, made on first use.
    var _traitState: _TraitState?
    var _madeTraitState: _TraitState {
        if let state = _traitState { return state }
        let state = _TraitState()
        _traitState = state
        return state
    }

    /// Traits the presented controller (and its views) inherit, on top of the presenter's and
    /// `overrideTraitCollection`.
    @preconcurrency @MainActor public var traitOverrides: UITraitOverrides {
        get { _traitState?.overrides ?? UITraitOverrides() }
        set {
            _madeTraitState.overrides = newValue
            _TraitChanges.setNeedsUpdate()
        }
    }

    @discardableResult @preconcurrency @MainActor public func registerForTraitChanges(_ traits: [UITrait], action: Selector) -> any UITraitChangeRegistration {
        _madeTraitState.register(traits) { [weak self] previous in (self as? SelectorPerforming)?.perform(action, with: previous) }
    }

    @discardableResult @preconcurrency @MainActor public func registerForTraitChanges<Self>(_ traits: [UITrait], handler: @escaping UIPresentationController.TraitChangeHandler<Self>) -> any UITraitChangeRegistration where Self : UITraitEnvironment {
        _madeTraitState.register(traits) { [weak self] previous in
            if let environment = self as? Self { handler(environment, previous) }
        }
    }

    @discardableResult @preconcurrency @MainActor public func registerForTraitChanges(_ traits: [UITrait], target: Any, action: Selector) -> any UITraitChangeRegistration {
        let target = target as AnyObject
        return _madeTraitState.register(traits) { [weak target] previous in (target as? SelectorPerforming)?.perform(action, with: previous) }
    }

    @preconcurrency @MainActor public func unregisterForTraitChanges(_ registration: any UITraitChangeRegistration) {
        _traitState?.unregister(registration)
    }

    // MARK: Adaptivity

    open var adaptivePresentationStyle: UIModalPresentationStyle { adaptivePresentationStyle(for: traitCollection) }

    /// The style to use in an environment: the base class doesn't adapt (`.none`); a popover becomes a sheet
    /// in compact widths.
    open func adaptivePresentationStyle(for traitCollection: UITraitCollection) -> UIModalPresentationStyle { .none }

    /// The style adaptation picks: the delegate's answer in a compact environment, else the controller's own.
    func _adaptiveStyle(for traits: UITraitCollection) -> UIModalPresentationStyle {
        let own = adaptivePresentationStyle(for: traits)
        let compact = traits.horizontalSizeClass == .compact || traits.verticalSizeClass == .compact
        guard compact, let delegate else { return own }
        if let answer = _OptionalRequirement.probe({ delegate.adaptivePresentationStyle(for: self, traitCollection: traits) }) { return answer }
        if let answer = _OptionalRequirement.probe({ delegate.adaptivePresentationStyle(for: self) }) { return answer }
        return own
    }

    // MARK: Transitions

    open func presentationTransitionWillBegin() {}
    open func presentationTransitionDidEnd(_ completed: Bool) {}
    open func dismissalTransitionWillBegin() {}
    open func dismissalTransitionDidEnd(_ completed: Bool) {}

    // MARK: Layout

    open func containerViewWillLayoutSubviews() {}
    open func containerViewDidLayoutSubviews() {}

    // MARK: UIContentContainer

    open var preferredContentSize: CGSize { presentedViewController.preferredContentSize }
    open func preferredContentSizeDidChange(forChildContentContainer container: any UIContentContainer) {
        containerView?.setNeedsLayout()
    }
    open func size(forChildContentContainer container: any UIContentContainer, withParentContainerSize parentSize: CGSize) -> CGSize {
        parentSize
    }
    open func systemLayoutFittingSizeDidChange(forChildContentContainer container: any UIContentContainer) {}
    open func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
        presentedViewController.viewWillTransition(to: size, with: coordinator)
    }
    open func willTransition(to newCollection: UITraitCollection, with coordinator: any UIViewControllerTransitionCoordinator) {
        presentedViewController.willTransition(to: newCollection, with: coordinator)
    }

    // MARK: Internals (built-in subclasses override these)

    /// The delegate the callbacks go to, and the controller they name.
    var _reportedController: UIPresentationController { _adaptedFrom ?? self }
    var _delegate: (any UIAdaptivePresentationControllerDelegate)? {
        delegate ?? _adaptedFrom?.delegate ?? _forwardDelegate?.delegate
    }

    /// Whether the presented controller's transitioning delegate may animate this presentation.
    var _usesCustomAnimator: Bool { true }

    /// What VoiceOver/TalkBack focuses once the presentation ends (nil: the first element).
    var _accessibilityFocus: Any? { nil }

    /// Makes the container view over the window (or over the presentation context).
    func _installContainer(in window: UIWindow) -> UIView {
        let container = _PresentationContainerView(frame: window.bounds)
        container._controller = self
        container.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        // VoiceOver and TalkBack read only what's presented.
        container.accessibilityViewIsModal = true
        window.addSubview(container)
        _container = container
        _keyboardObserver = NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?._keyboardDidChange() }
        }
        _containerDidInstall(container)
        return container
    }

    func _containerDidInstall(_ container: UIView) {}

    /// Called before the container goes, after a dismissal completed.
    func _willTearDown() {}

    func _tearDownContainer() {
        if let o = _keyboardObserver { NotificationCenter.default.removeObserver(o) }
        _keyboardObserver = nil
        presentedView?.removeFromSuperview()
        _container?.removeFromSuperview()
        _container = nil
    }

    func _didPresent() {}

    /// Gives the presented view its frame ahead of the transition. The built-in controllers lay their own
    /// views out; this covers the plain class and the subclasses apps write.
    func _sizePresentedView() {
        guard let container = _container, let view = presentedView, view.superview == nil || view.superview === container else { return }
        let frame = frameOfPresentedViewInContainerView
        guard !frame.isEmpty, view.frame != frame else { return }
        UIView.performWithoutAnimation { view.frame = frame }
    }

    /// A controller between the one being dismissed and the topmost one of a chain: it goes out of sight at
    /// once, and is torn down when the topmost one's animation ends.
    func _hideForChainDismissal() {
        _container?.isHidden = true
    }
    func _didDismiss(byUser: Bool) {}

    /// The keyboard moved: the built-in layouts keep their content above it.
    func _keyboardDidChange() {
        guard let container = _container else { return }
        UIView.animate(withDuration: _KeyboardFrames.animationDuration, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            container.setNeedsLayout()
            container.layoutIfNeeded()
        }
    }

    /// The built-in layout, run as the container lays out (between `containerViewWillLayoutSubviews` and
    /// `containerViewDidLayoutSubviews`). Subclasses that apps write lay out the presented view themselves,
    /// as on iOS; the plain class (a `.custom` presentation without a controller of its own) keeps it full
    /// screen.
    func _layoutContainer(_ container: _PresentationContainerView) {
        guard type(of: self) == UIPresentationController.self, let view = presentedView, view.superview === container else { return }
        if let t = _presented._presentation.transition, !t._isFinished, !t._isSizeTransition { return }
        view.frame = frameOfPresentedViewInContainerView
    }

    /// The view a touch at `point` (container coordinates) goes to when it lands outside the presented
    /// view: the container itself (which swallows it), or nil to let views below the container have it.
    func _hitOutside(_ point: CGPoint, in container: _PresentationContainerView) -> UIView? { container }

    /// Asks the presented controller (and its delegate) whether a user's gesture may dismiss it, and does,
    /// as a swipe down does to a sheet.
    func _userRequestedDismissal() {
        let reported = _reportedController
        if presentedViewController._isModalInPresentationIncludingChildren
            || _delegate.flatMap({ d in _OptionalRequirement.probe { d.presentationControllerShouldDismiss(reported) } }) == false {
            _delegate?.presentationControllerDidAttemptToDismiss(reported)
            return
        }
        presentedViewController._dismissPresented(animated: true, byUser: true, completion: nil)
    }

    func _handleBackGesture() { _userRequestedDismissal() }

    // MARK: Built-in transitions

    func _builtInAnimator(presenting: Bool) -> any UIViewControllerAnimatedTransitioning {
        _BuiltInAnimator(controller: self, presenting: presenting)
    }

    /// The built-in transition: its length, the state before, and the state the animation goes to.
    func _transitionDuration(presenting: Bool) -> TimeInterval {
        switch _transitionStyle {
        case .crossDissolve: return 0.3
        case .flipHorizontal: return 0.6
        default: return presenting ? 0.4 : 0.35
        }
    }

    /// The theme's timing for the transition, in place of `_transitionDuration`, for styles that have one.
    func _transitionMotion(presenting: Bool) -> UITheme.Animation? { nil }

    /// The theme that the transition follows.
    var _transitionTheme: UITheme { presentedViewController.traitCollection.theme }

    func _transitionWillAnimate(presenting: Bool, context: any UIViewControllerContextTransitioning) {
        guard let container = containerView, let view = presentedView else { return }
        if presenting {
            if view.superview !== container { container.addSubview(view) }
            UIView.performWithoutAnimation {
                view.frame = frameOfPresentedViewInContainerView
                view.layoutIfNeeded()
                switch _transitionStyle {
                case .crossDissolve: view.alpha = 0
                case .flipHorizontal: view.transform = CGAffineTransform(scaleX: 0.001, y: 1)
                default: view.frame = view.frame.offsetBy(dx: 0, dy: container.bounds.height - view.frame.minY)
                }
            }
        }
    }

    func _transitionAnimations(presenting: Bool, context: any UIViewControllerContextTransitioning) {
        guard let container = containerView, let view = presentedView else { return }
        switch (_transitionStyle, presenting) {
        case (.crossDissolve, true): view.alpha = 1
        case (.crossDissolve, false): view.alpha = 0
        case (.flipHorizontal, _):
            break // Two halves; see `_flip(presenting:context:)`.
        case (_, true): view.frame = frameOfPresentedViewInContainerView
        case (_, false): view.frame = view.frame.offsetBy(dx: 0, dy: container.bounds.height - view.frame.minY)
        }
    }

    /// The flip transition, as a squeeze: the outgoing view narrows to nothing, then the incoming one widens.
    /// (Android draws no 3D perspective here.)
    func _flip(presenting: Bool, context: any UIViewControllerContextTransitioning, duration: TimeInterval) {
        let outgoing = presenting ? presentingViewController.viewIfLoaded : presentedView
        let incoming = presenting ? presentedView : presentingViewController.viewIfLoaded
        UIView.performWithoutAnimation { incoming?.transform = CGAffineTransform(scaleX: 0.001, y: 1) }
        UIView.animate(withDuration: duration / 2, delay: 0, options: [.curveEaseIn], animations: {
            outgoing?.transform = CGAffineTransform(scaleX: 0.001, y: 1)
        }, completion: { _ in
            UIView.animate(withDuration: duration / 2, delay: 0, options: [.curveEaseOut], animations: {
                incoming?.transform = .identity
            }, completion: { _ in
                UIView.performWithoutAnimation { outgoing?.transform = .identity }
                if !presenting { self.presentedView?.alpha = 0 }
                context.completeTransition(!context.transitionWasCancelled)
            })
        })
    }

    /// The transition ended: put back anything the built-in animation changed temporarily.
    func _transitionDidEnd(presenting: Bool, completed: Bool) {
        if _transitionStyle == .flipHorizontal || _transitionStyle == .crossDissolve {
            UIView.performWithoutAnimation {
                presentedView?.transform = .identity
                if presenting == completed { presentedView?.alpha = 1 }
            }
        }
    }

    // MARK: Focus (Interaction/Focus): the presented view controller is where focus goes.

    @preconcurrency @MainActor public func contains(_ environment: any UIFocusEnvironment) -> Bool { _FocusEngine.environment(self, contains: environment) }
    open func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {}
    open var focusItemContainer: (any UIFocusItemContainer)? { containerView }
    open var parentFocusEnvironment: (any UIFocusEnvironment)? { presentingViewController }
    open var preferredFocusEnvironments: [any UIFocusEnvironment] { [presentedViewController] }
    open func setNeedsFocusUpdate() { _FocusEngine.setNeedsFocusUpdate(self) }
    open func shouldUpdateFocus(in context: UIFocusUpdateContext) -> Bool { true }
    open func updateFocusIfNeeded() { _FocusEngine.updateFocusIfNeeded(self) }

    // MARK: @generated stubs begin UIPresentationController
    // MARK: @generated stubs end
}

extension UIViewController {
    /// `isModalInPresentation` of this controller or a child showing in it (a navigation stack's top).
    var _isModalInPresentationIncludingChildren: Bool {
        if isModalInPresentation { return true }
        if let nav = self as? UINavigationController { return nav.topViewController?._isModalInPresentationIncludingChildren ?? false }
        return children.contains { $0.viewIfLoaded?.window != nil && $0._isModalInPresentationIncludingChildren }
    }
}

/// The built-in full-screen styles: `.fullScreen`, `.overFullScreen`, `.currentContext` and
/// `.overCurrentContext` (over the context controller's view only).
@MainActor final class _FullScreenPresentationController: UIPresentationController {
    override var shouldRemovePresentersView: Bool { _style == .fullScreen || _style == .currentContext }

    private var _isCurrentContext: Bool { _style == .currentContext || _style == .overCurrentContext }

    private static func _covers(_ frame: CGRect, _ bounds: CGRect) -> Bool {
        frame.minX <= bounds.minX + 0.5 && frame.minY <= bounds.minY + 0.5 && frame.maxX >= bounds.maxX - 0.5 && frame.maxY >= bounds.maxY - 0.5
    }

    override func _installContainer(in window: UIWindow) -> UIView {
        let container = super._installContainer(in: window)
        if _isCurrentContext {
            container.autoresizingMask = []
            container.clipsToBounds = true
            (container as? _PresentationContainerView)?._tracksContext = true
            container.frame = _contextFrame(in: window) ?? window.bounds
            // A context that covers part of the window leaves the rest to VoiceOver and TalkBack.
            container.accessibilityViewIsModal = Self._covers(container.frame, window.bounds)
        }
        return container
    }

    /// The presentation context's frame in the window.
    func _contextFrame(in window: UIWindow) -> CGRect? {
        guard let view = presentingViewController.viewIfLoaded, view.window === window || view.window == nil else { return nil }
        if view.superview == nil { return nil }
        return window.convert(view.bounds, from: view)
    }

    override func _layoutContainer(_ container: _PresentationContainerView) {
        if _isCurrentContext, let window = container.window, let frame = _contextFrame(in: window), frame != container.frame {
            container.frame = frame
            container.accessibilityViewIsModal = Self._covers(frame, window.bounds)
        }
        guard let view = presentedView, view.superview === container else { return }
        // Mid-transition the animation owns the frame.
        if let t = _presented._presentation.transition, !t._isFinished, !t._isSizeTransition { return }
        view.frame = frameOfPresentedViewInContainerView
    }
}

/// The container view a presentation controller owns: it lays out through the controller and keeps touches
/// from the views below.
final class _PresentationContainerView: UIView {
    weak var _controller: UIPresentationController?
    /// A current-context container follows its context's frame.
    var _tracksContext = false

    override func layoutSubviews() {
        _controller?.containerViewWillLayoutSubviews()
        super.layoutSubviews()
        if let c = _controller { c._layoutContainer(self) }
        _controller?.containerViewDidLayoutSubviews()
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, self.point(inside: point, with: event) else { return nil }
        if let hit = super.hitTest(point, with: event), hit !== self { return hit }
        guard let controller = _controller else { return self }
        // Nil lets the touch through to the views below (an undimmed sheet, a popover's passthrough views).
        return controller._hitOutside(point, in: self)
    }
}

/// The dimming layer under a presented view; it can report taps (outside a popover or an action sheet).
final class _DimmingView: UIView {
    var onTap: (() -> Void)?
    /// Whether a touch at a point (in the superview's coordinates) goes through to the views below.
    var passesThrough: ((CGPoint) -> Bool)?

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if let passes = passesThrough, let superview, passes(convert(point, to: superview)) { return nil }
        return super.hitTest(point, with: event)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(dynamicProvider: { $0.theme._control(\.scrim).color.resolved(with: $0) })
        alpha = 0
        let tap = UITapGestureRecognizer { [weak self] g in
            if g.state == .ended { self?.onTap?() }
        }
        tap.cancelsTouchesInView = false
        addGestureRecognizer(tap)
        isAccessibilityElement = false
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    /// What's below dims its tint while this is on screen (`UIView.tintAdjustmentMode`).
    override func didMoveToWindow() {
        super.didMoveToWindow()
        _TintDimming.dimmingViewMoved(self)
    }
}

/// Runs a presentation controller's built-in transition with `UIView` animations, so an interaction
/// controller (`UIPercentDrivenInteractiveTransition`) can drive it too.
@MainActor final class _BuiltInAnimator: NSObject, UIViewControllerAnimatedTransitioning {
    let controller: UIPresentationController
    let presenting: Bool

    init(controller: UIPresentationController, presenting: Bool) {
        self.controller = controller
        self.presenting = presenting
    }

    func transitionDuration(using transitionContext: (any UIViewControllerContextTransitioning)?) -> TimeInterval {
        guard transitionContext?.isAnimated ?? true else { return 0 }
        return controller._transitionMotion(presenting: presenting)?.duration ?? controller._transitionDuration(presenting: presenting)
    }

    func animateTransition(using transitionContext: any UIViewControllerContextTransitioning) {
        let c = controller, presenting = presenting
        c._transitionWillAnimate(presenting: presenting, context: transitionContext)
        let duration = transitionDuration(using: transitionContext)
        guard duration > 0 else {
            UIView.performWithoutAnimation { c._transitionAnimations(presenting: presenting, context: transitionContext) }
            transitionContext.completeTransition(true)
            return
        }
        if c._transitionStyle == .flipHorizontal, !(c is UISheetPresentationController), !(c is UIPopoverPresentationController),
           !(c is _AlertPresentationController) {
            c._flip(presenting: presenting, context: transitionContext, duration: duration)
            return
        }
        // The presenter may go away during the transition, for example when the app replaces the window's root. The
        // presented controller stays until the end, as its presentation controller needs it there.
        let presented = c._presented
        UIView._animate(c._transitionMotion(presenting: presenting) ?? .easeInOut(duration), animations: {
            c._transitionAnimations(presenting: presenting, context: transitionContext)
        }, completion: { _ in
            withExtendedLifetime(presented) { transitionContext.completeTransition(!transitionContext.transitionWasCancelled) }
        })
    }

    func animationEnded(_ transitionCompleted: Bool) {
        controller._transitionDidEnd(presenting: presenting, completed: transitionCompleted)
    }
}
