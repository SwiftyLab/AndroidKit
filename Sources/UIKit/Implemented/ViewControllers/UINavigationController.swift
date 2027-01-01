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

/// A navigation stack, laid out as on iOS: the top controller's view fills the container, under a translucent
/// navigation bar (and toolbar), whose heights reach it as safe area insets. The bar's large title and search
/// bar collapse as the top controller's scroll view scrolls (see `_ScrollTracking`).
@preconcurrency @MainActor open class UINavigationController: UIViewController {
    public init(rootViewController: UIViewController) {
        _navigationBar = UINavigationBar(frame: .zero)
        _toolbar = UIToolbar(frame: .zero)
        super.init(nibName: nil, bundle: nil)
        _navigationSetup()
        setViewControllers([rootViewController], animated: false)
    }

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        _navigationBar = UINavigationBar(frame: .zero)
        _toolbar = UIToolbar(frame: .zero)
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        _navigationSetup()
    }

    public init(navigationBarClass: AnyClass?, toolbarClass: AnyClass?) {
        // Only `init(coder:)` is required, so it's the one a metatype can call; UIView's makes an empty view.
        if let cls = navigationBarClass as? UINavigationBar.Type, let bar = cls.init(coder: NSCoder()) {
            _navigationBar = bar
        } else {
            _navigationBar = UINavigationBar(frame: .zero)
        }
        if let cls = toolbarClass as? UIToolbar.Type, let bar = cls.init(coder: NSCoder()) {
            _toolbar = bar
        } else {
            _toolbar = UIToolbar(frame: .zero)
        }
        super.init(nibName: nil, bundle: nil)
        _navigationSetup()
    }

    public required init?(coder aDecoder: NSCoder) {
        _navigationBar = UINavigationBar(frame: .zero)
        _toolbar = UIToolbar(frame: .zero)
        super.init(coder: aDecoder)
        _navigationSetup()
    }

    public convenience init() { self.init(nibName: nil, bundle: nil) }

    private func _navigationSetup() {
        _navigationBar._controller = self
        _toolbar._controller = self
        _toolbar.isHidden = true
        _popRecognizer._controller = self
        _popRecognizer.delegate = _popDelegate
        _popDelegate.controller = self
        _barHideOnSwipe.isEnabled = false
        _barHideOnSwipe.cancelsTouchesInView = false
        _barHideOnSwipe.delegate = _simultaneous
        _barHideOnTap.isEnabled = false
        _barHideOnTap.cancelsTouchesInView = false
        _barHideOnTap.delegate = _simultaneous
    }

    open weak var delegate: (any UINavigationControllerDelegate)?

    private let _navigationBar: UINavigationBar
    private let _toolbar: UIToolbar
    open var navigationBar: UINavigationBar { _navigationBar }
    open var toolbar: UIToolbar! { _toolbar }

    /// How long showing or hiding the bars takes.
    public class var hideShowBarDuration: CGFloat { 0.2 }

    // MARK: Stack

    private var _stack: [UIViewController] = []
    /// The controller whose view the container shows: the top one, except while a transition gets there.
    private var _displayed: UIViewController?
    /// Controllers whose `didMove(toParent:)` or removal waits for the end of the transition showing them.
    private var _pendingDidMove: [UIViewController] = []
    private var _pendingRemoval: [UIViewController] = []
    /// The operation and animation of the latest change, for the transition that catches up with it.
    private var _nextOperation: UINavigationController.Operation = .push
    private var _nextAnimated = false
    private(set) var _transitioning = false
    /// The stack as it was before the changes the next transition shows, so a cancelled interactive
    /// transition can put all of it back (a pop to root takes several controllers off at once).
    private var _stackBeforeChange: [UIViewController]?
    private var _interactive: _InteractivePop?
    private var _barContainerBehavior: UIBarContainerBehavior = .automatic

    open var viewControllers: [UIViewController] {
        get { _stack }
        set { setViewControllers(newValue, animated: false) }
    }
    open var topViewController: UIViewController? { _stack.last }
    /// The controller presented over the stack, if any, else the top one.
    open var visibleViewController: UIViewController? {
        guard var presented = presentedViewController ?? topViewController?.presentedViewController else { return topViewController }
        while let next = presented.presentedViewController { presented = next }
        return presented
    }

    override var _appearanceChildren: [UIViewController] { _displayed.map { [$0] } ?? [] }

    open override func loadView() {
        let v = _NavigationContainerView(frame: UIScreen.main.bounds)
        v._controller = self
        v.addSubview(_navigationBar)
        v.addSubview(_toolbar)
        v.addGestureRecognizer(_popRecognizer)
        v.addGestureRecognizer(_barHideOnSwipe)
        v.addGestureRecognizer(_barHideOnTap)
        view = v
        _displayed = topViewController
        if let top = _displayed { v.insertSubview(top.view, belowSubview: _navigationBar) }
        _flushPendingContainment()
        _syncBars(animated: false)
    }

    open func setViewControllers(_ viewControllers: [UIViewController], animated: Bool) {
        _setViewControllers(viewControllers, animated: animated, allowingNavigationControllers: false)
    }

    /// Replaces the stack. A tab group's navigation controller holds a nested group's own one, which an app
    /// can't put in a stack.
    final func _setViewControllers(_ viewControllers: [UIViewController], animated: Bool, allowingNavigationControllers: Bool) {
        var unique: [UIViewController] = []
        for vc in viewControllers {
            precondition(!unique.contains(where: { $0 === vc }), "UIKit: a navigation stack can't hold \(vc) more than once")
            precondition(allowingNavigationControllers || !(vc is UINavigationController),
                         "UIKit: a navigation controller can't be pushed onto a navigation stack")
            unique.append(vc)
            Self._takeFromOtherStack(vc, into: self)
        }
        if _interactive != nil { _cancelInteractivePop(animated: false) }
        let oldTop = topViewController
        let newTop = unique.last
        if _stackBeforeChange == nil { _stackBeforeChange = _stack }
        // Popping back to a controller that was already in the stack animates as a pop.
        let isPop = newTop.map { t in _stack.contains { $0 === t } } ?? false
        for vc in _stack where !unique.contains(where: { $0 === vc }) {
            vc.willMove(toParent: nil)
            if vc === _displayed { vc._moving = .fromParent; _pendingRemoval.append(vc) } else { vc.removeFromParent() }
        }
        for vc in unique where vc.parent !== self {
            addChild(vc)
            _pendingDidMove.append(vc)
        }
        _stack = unique
        if let newTop, newTop !== oldTop, newTop !== _displayed, !isPop { newTop._moving = .toParent }
        _stackChanged(operation: isPop ? .pop : .push, animated: animated)
    }

    open func pushViewController(_ viewController: UIViewController, animated: Bool) {
        // As on iOS, pushing a controller that's already in the stack, or a navigation controller, ends the app.
        precondition(!_stack.contains(where: { $0 === viewController }),
                     "UIKit: \(viewController) is already in this navigation stack and can't be pushed again")
        precondition(!(viewController is UINavigationController), "UIKit: a navigation controller can't be pushed onto a navigation stack")
        Self._takeFromOtherStack(viewController, into: self)
        if _interactive != nil { _cancelInteractivePop(animated: false) }
        if _stackBeforeChange == nil { _stackBeforeChange = _stack }
        addChild(viewController)
        _pendingDidMove.append(viewController)
        _stack.append(viewController)
        viewController._moving = .toParent
        _stackChanged(operation: .push, animated: animated)
    }

    /// A controller another navigation controller holds leaves that stack, as it does on iOS when it's pushed here.
    private static func _takeFromOtherStack(_ viewController: UIViewController, into navigation: UINavigationController) {
        guard let other = viewController.parent as? UINavigationController, other !== navigation else { return }
        other._stack.removeAll { $0 === viewController }
        if other._displayed === viewController { other._displayed = nil }
    }

    @discardableResult
    open func popViewController(animated: Bool) -> UIViewController? {
        guard _stack.count > 1 else { return nil }
        if _interactive != nil { _cancelInteractivePop(animated: false) }
        if _stackBeforeChange == nil { _stackBeforeChange = _stack }
        let top = _stack.removeLast()
        _remove([top])
        _stackChanged(operation: .pop, animated: animated)
        return top
    }

    @discardableResult
    open func popToRootViewController(animated: Bool) -> [UIViewController]? {
        guard let root = _stack.first else { return nil }
        return popToViewController(root, animated: animated) ?? []
    }

    @discardableResult
    open func popToViewController(_ viewController: UIViewController, animated: Bool) -> [UIViewController]? {
        guard let i = _stack.firstIndex(where: { $0 === viewController }) else { return nil }
        guard i < _stack.count - 1 else { return [] }
        if _interactive != nil { _cancelInteractivePop(animated: false) }
        if _stackBeforeChange == nil { _stackBeforeChange = _stack }
        let removed = Array(_stack[(i + 1)...])
        _stack = Array(_stack[...i])
        _remove(removed)
        _stackChanged(operation: .pop, animated: animated)
        return removed
    }

    /// Takes controllers off the stack: the one on screen leaves with the transition, the others at once.
    private func _remove(_ controllers: [UIViewController]) {
        for vc in controllers {
            vc.willMove(toParent: nil)
            if vc === _displayed {
                vc._moving = .fromParent
                _pendingRemoval.append(vc)
            } else {
                _pendingDidMove.removeAll { $0 === vc }
                vc.removeFromParent()
            }
        }
    }

    open override func show(_ vc: UIViewController, sender: Any?) { pushViewController(vc, animated: true) }

    // As on iOS, the delegate hears about the top controller each time the stack itself appears: when it's
    // first shown, when its tab is selected, when a screen covering it is dismissed.

    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard !_transitioning, let top = _displayed else { return }
        _announcesDidShow = true
        delegate?.navigationController(self, willShow: top, animated: animated)
    }

    private var _announcesDidShow = false

    override func _endAppearance(animated: Bool = false) {
        super._endAppearance(animated: animated)
        // After the top controller's `viewDidAppear`.
        guard _announcesDidShow else { return }
        _announcesDidShow = false
        if _isVisible, !_transitioning, let top = _displayed { delegate?.navigationController(self, didShow: top, animated: animated) }
    }

    /// The stack changed: show its new top, now or once the running transition ends.
    private func _stackChanged(operation: UINavigationController.Operation, animated: Bool) {
        _nextOperation = operation
        _nextAnimated = animated
        guard isViewLoaded else {
            _stackBeforeChange = nil
            _displayed = topViewController
            _flushPendingContainment()
            _syncBars(animated: false)
            return
        }
        if !_transitioning { _catchUp() }
    }

    /// Moves the screen from what it shows to the top of the stack.
    private func _catchUp() {
        guard let to = topViewController, to !== _displayed else {
            _stackBeforeChange = nil
            if topViewController == nil, let from = _displayed {
                // The stack was emptied.
                if _isVisible { from._beginAppearance(false) }
                from.viewIfLoaded?.removeFromSuperview()
                if _isVisible { from._endAppearance() }
                _displayed = nil
            }
            _flushPendingContainment()
            _syncBars(animated: false)
            return
        }
        _transition(from: _displayed, to: to, operation: _nextOperation, animated: _nextAnimated)
    }

    private func _flushPendingContainment() {
        let moved = _pendingDidMove
        let removed = _pendingRemoval
        _pendingDidMove = []
        _pendingRemoval = []
        for vc in removed {
            // One still on screen (popped while its push ran) leaves with the transition that takes it away.
            if vc === _displayed { _pendingRemoval.append(vc); continue }
            vc.removeFromParent()
            vc._moving = .none
        }
        for vc in moved where vc.parent === self {
            vc.didMove(toParent: self)
            if vc !== _displayed || !_isVisible { vc._moving = .none }
        }
    }

    // MARK: Transitions

    /// Whether views slide: the controller is on screen and the user hasn't turned animations off.
    private var _canAnimate: Bool { _isVisible && viewIfLoaded?.window != nil && !UIAccessibility.isReduceMotionEnabled }

    /// Slides the incoming controller's view in from the right (push), or the outgoing one out (pop), with the
    /// bars changing alongside.
    private func _transition(from: UIViewController?, to: UIViewController, operation: UINavigationController.Operation, animated wantsAnimation: Bool) {
        let visible = _isVisible
        let animated = wantsAnimation && from != nil && _canAnimate
        let stackBefore = _stackBeforeChange
        _stackBeforeChange = nil
        _transitioning = true
        delegate?.navigationController(self, willShow: to, animated: animated)
        // The delegate's animation controller, if any, runs instead of the slide (Presentation/NavigationTransitions.swift).
        let animator = animated ? from.flatMap { delegate?.navigationController(self, animationControllerFor: operation, from: $0, to: to) } : nil
        // The incoming view loads before the outgoing controller hears it will disappear, as on iOS.
        let toView = to.view!
        if visible { from?._beginAppearance(false, animated: animated); to._beginAppearance(true, animated: animated) }
        let push = operation != .pop
        if push || from?.viewIfLoaded?.superview !== view {
            view.insertSubview(toView, belowSubview: _navigationBar)
        } else if let fromView = from?.viewIfLoaded {
            view.insertSubview(toView, belowSubview: fromView)
        }
        _displayed = to
        let barItems = _barItems(upTo: to)
        if animated, animator == nil {
            _navigationBar._beginTransition(to: barItems, push: push)
        } else {
            _navigationBar._setItems(barItems)
        }
        _updateToolbarItems(animated: animated)
        _updateBottomBarHiding(animated: animated)
        let finish = { [weak self] in
            guard let self else { return }
            if from !== self._displayed { from?.viewIfLoaded?.removeFromSuperview() }
            from?.viewIfLoaded?.transform = .identity
            toView.transform = .identity
            self._navigationBar._endTransition(completed: true)
            if visible { from?._endAppearance(animated: animated); to._endAppearance(animated: animated) }
            self._flushPendingContainment()
            self._transitioning = false
            self.delegate?.navigationController(self, didShow: to, animated: animated)
            if visible { UIAccessibility.post(notification: .screenChanged, argument: nil) }
            self._catchUp()
        }
        guard animated, let fromView = from?.viewIfLoaded else {
            UIView.performWithoutAnimation {
                view.setNeedsLayout()
                view.layoutIfNeeded()
            }
            finish()
            return
        }
        let width = view.bounds.width
        UIView.performWithoutAnimation {
            _holdBars = true
            view.setNeedsLayout()
            view.layoutIfNeeded()
            _holdBars = false
        }
        if let animator, let from, _runCustomTransition(animator, from: from, to: to, push: push, visible: visible, finish: finish, undo: { [weak self] in
            // An interactive transition was cancelled: the stack goes back to what it was.
            guard let self else { return }
            if let stackBefore, self._stackBeforeChange == nil {
                // Nothing changed it during the interaction: put back exactly the stack before the operation,
                // with the controllers taken off (or added) by it.
                let current = self._stack
                for vc in current where !stackBefore.contains(where: { $0 === vc }) {
                    self._pendingDidMove.removeAll { $0 === vc }
                    vc.willMove(toParent: nil)
                    vc.removeFromParent()
                    vc._moving = .none
                }
                for vc in stackBefore where !current.contains(where: { $0 === vc }) {
                    if let i = self._pendingRemoval.firstIndex(where: { $0 === vc }) {
                        self._pendingRemoval.remove(at: i)
                    } else if vc.parent !== self {
                        self.addChild(vc)
                    }
                    vc._moving = .none
                    vc.didMove(toParent: self)
                }
                self._stack = stackBefore
                self._orderChildren(stackBefore)
            } else if push {
                self._stack.removeAll { $0 === to }
                self._pendingDidMove.removeAll { $0 === to }
                to.willMove(toParent: nil)
                to.removeFromParent()
            } else if !self._stack.contains(where: { $0 === from }) {
                self._pendingRemoval.removeAll { $0 === from }
                self._stack.append(from)
            }
            self._displayed = from
            self._navigationBar._setItems(self._barItems(upTo: from))
            self._updateToolbarItems(animated: true)
            self._updateBottomBarHiding(animated: true)
            self._transitioning = false
            self._catchUp()
        }) { return }
        let motion = traitCollection.theme._motion(\.navigation)
        if motion.style == .shift { return _shift(from: fromView, to: toView, push: push, motion, finish: finish) }
        UIView.performWithoutAnimation {
            toView.transform = CGAffineTransform(translationX: push ? width : -width / 3, y: 0)
        }
        UIView._animate(motion.movement, options: .curveEaseInOut, animations: {
            toView.transform = .identity
            fromView.transform = CGAffineTransform(translationX: push ? -width / 3 : width, y: 0)
            self._navigationBar._updateTransition(progress: 1)
            self._layoutBars()
        }, completion: { _ in finish() })
    }

    /// Android's push and pop: both screens move a little the same way, and the upper one fades.
    private func _shift(from fromView: UIView, to toView: UIView, push: Bool, _ motion: UITheme.Motion.Navigation, finish: @escaping () -> Void) {
        let distance = motion.distance * (push ? 1 : -1) * (_isMirrored ? -1 : 1)
        let upper = push ? toView : fromView, lower = push ? fromView : toView, alpha = upper.alpha
        // The sides they move away from are filled with their backgrounds, where Android extends what's at their edges.
        func strip(_ page: UIView, dx: CGFloat) -> UIView {
            let strip = UIView()
            strip.backgroundColor = page.backgroundColor ?? .systemBackground
            strip.isUserInteractionEnabled = false
            strip.bounds = CGRect(x: 0, y: 0, width: abs(distance), height: page.bounds.height)
            strip.center = CGPoint(x: page.center.x + dx, y: page.center.y)
            view.insertSubview(strip, belowSubview: page)
            return strip
        }
        var toStrip = UIView(), fromStrip = UIView()
        UIView.performWithoutAnimation {
            let side: CGFloat = _isMirrored ? -1 : 1
            let upperStrip = strip(upper, dx: -side * (upper.bounds.width + motion.distance) / 2)
            let lowerStrip = strip(lower, dx: side * (lower.bounds.width + motion.distance) / 2)
            (toStrip, fromStrip) = push ? (upperStrip, lowerStrip) : (lowerStrip, upperStrip)
            for v in [toView, toStrip] {
                v.transform = CGAffineTransform(translationX: distance, y: 0)
                if push { v.alpha = 0 }
            }
        }
        UIView._animate([(motion.movement, {
            for v in [toView, toStrip] { v.transform = .identity }
            for v in [fromView, fromStrip] { v.transform = CGAffineTransform(translationX: -distance, y: 0) }
            self._navigationBar._updateTransition(progress: 1)
            self._layoutBars()
        }), (push ? motion.fadeIn : motion.fadeOut, {
            upper.alpha = push ? alpha : 0
            (push ? toStrip : fromStrip).alpha = push ? 1 : 0
        })], completion: {
            toStrip.removeFromSuperview()
            fromStrip.removeFromSuperview()
            UIView.performWithoutAnimation { upper.alpha = alpha }
            finish()
        })
    }

    /// Whether screens come from the left, and the swipe back is from the right edge: in right-to-left layouts of themes
    /// that move both screens. iOS's slide is the same in both directions.
    var _isMirrored: Bool {
        traitCollection.theme._motion(\.navigation).style == .shift && viewIfLoaded?.effectiveUserInterfaceLayoutDirection == .rightToLeft
    }

    /// The navigation items the bar shows with `vc` on top.
    private func _barItems(upTo vc: UIViewController) -> [UINavigationItem] {
        guard let i = _stack.firstIndex(where: { $0 === vc }) else { return _stack.map(\.navigationItem) }
        return _stack[...i].map(\.navigationItem)
    }

    /// Puts the bars in step with what's shown, without a transition.
    func _syncBars(animated: Bool) {
        if let displayed = _displayed {
            _navigationBar._setItems(_barItems(upTo: displayed))
        } else {
            _navigationBar._setItems([])
        }
        _updateToolbarItems(animated: animated)
        _updateBottomBarHiding(animated: animated)
        viewIfLoaded?.setNeedsLayout()
    }

    /// A controller's title changed. Its navigation item redraws itself; while a transition runs, resetting the
    /// bar's items would cut the bar's half of the transition short, so it's left to finish.
    func _updateBar() { if !_transitioning { _syncBars(animated: false) } }

    // MARK: Interactive pop

    private let _popRecognizer = _InteractivePopGestureRecognizer(target: nil, action: nil)
    private let _popDelegate = _InteractivePopDelegate()

    /// The edge swipe that pops the top controller, following the finger.
    open var interactivePopGestureRecognizer: UIGestureRecognizer? { _popRecognizer }

    /// iOS 26's swipe from anywhere in the content isn't offered: only the edge swipe pops.
    open var interactiveContentPopGestureRecognizer: UIGestureRecognizer? { nil }

    private struct _InteractivePop {
        var serial: Int
        var from: UIViewController
        var to: UIViewController
        var fromItems: [UINavigationItem]
        var fromGeometry: UINavigationBar._Geometry
        var toGeometry: UINavigationBar._Geometry
        /// 1 for a swipe to the right, -1 for one to the left.
        var direction: CGFloat
    }

    private var _interactiveSerial = 0

    /// Whether an edge swipe may start popping now.
    var _canBeginInteractivePop: Bool {
        _stack.count > 1 && !_transitioning && _interactive == nil && _displayed === topViewController && _isVisible
    }

    func _interactivePopChanged(_ recognizer: _InteractivePopGestureRecognizer) {
        let width = max(1, view.bounds.width)
        let direction: CGFloat = _isMirrored ? -1 : 1
        let tx = recognizer.translation(in: view).x * direction
        let progress = min(1, max(0, tx / width))
        switch recognizer.state {
        case .began:
            // With the delegate's own pop animation, the swipe pops through it (and its interaction
            // controller, if it gives one), as on iOS, rather than sliding the built-in way.
            if _canBeginInteractivePop, let from = topViewController,
               delegate?.navigationController(self, animationControllerFor: .pop, from: from, to: _stack[_stack.count - 2]) != nil {
                popViewController(animated: true)
                return
            }
            _beginInteractivePop()
            _setInteractiveProgress(progress)
        case .changed:
            _setInteractiveProgress(progress)
        case .ended:
            let v = recognizer.velocity(in: view).x * direction
            let finish = v > 300 || (progress > 0.5 && v > -300)
            if finish {
                _InteractivePopGestureRecognizer.lastPop = (CACurrentMediaTime(), view.window)
                _finishInteractivePop(from: progress, velocity: v)
            } else {
                _cancelInteractivePop(animated: true)
            }
        case .cancelled, .failed:
            _cancelInteractivePop(animated: true)
        default:
            break
        }
    }

    private func _beginInteractivePop() {
        guard _canBeginInteractivePop, let from = topViewController else { return }
        let to = _stack[_stack.count - 2]
        _transitioning = true
        from._moving = .fromParent
        let fromGeometry = _navigationBar._geometry ?? UINavigationBar._Geometry()
        delegate?.navigationController(self, willShow: to, animated: true)
        from._beginAppearance(false, animated: true)
        to._beginAppearance(true, animated: true)
        let toView = to.view!
        if let fromView = from.viewIfLoaded { view.insertSubview(toView, belowSubview: fromView) }
        let fromItems = _barItems(upTo: from)
        UIView.performWithoutAnimation {
            _layoutChild(to)
            _navigationBar._beginTransition(to: _barItems(upTo: to), push: false)
        }
        let toGeometry = _barGeometry(for: to)
        _interactiveSerial += 1
        _interactive = _InteractivePop(serial: _interactiveSerial, from: from, to: to, fromItems: fromItems, fromGeometry: fromGeometry, toGeometry: toGeometry,
                                       direction: _isMirrored ? -1 : 1)
        _addTransitionShadow(to: from.view)
    }

    private func _setInteractiveProgress(_ p: CGFloat) {
        guard let t = _interactive else { return }
        let width = view.bounds.width * t.direction
        UIView.performWithoutAnimation {
            t.from.view.transform = CGAffineTransform(translationX: width * p, y: 0)
            t.to.view.transform = CGAffineTransform(translationX: -width / 3 * (1 - p), y: 0)
            _navigationBar._updateTransition(progress: p)
            _applyBarGeometry(Self._lerp(t.fromGeometry, t.toGeometry, p))
        }
    }

    private func _finishInteractivePop(from p: CGFloat, velocity: CGFloat) {
        guard let t = _interactive else { return }
        let width = view.bounds.width
        let remaining = max(0.1, min(0.35, Double((1 - p) * width / max(abs(velocity), 800))))
        // From here it's a pop like any other: the stack changes now, and a change made while the views
        // finish sliding waits for the end, as during a push or pop (`_transitioning`).
        _interactive = nil
        _stack.removeAll { $0 === t.from }
        t.from.willMove(toParent: nil)
        _displayed = t.to
        UIView.animate(withDuration: remaining, delay: 0, options: [.curveEaseOut], animations: {
            t.from.view.transform = CGAffineTransform(translationX: width * t.direction, y: 0)
            t.to.view.transform = .identity
            self._navigationBar._updateTransition(progress: 1)
            self._applyBarGeometry(t.toGeometry)
        }, completion: { _ in
            self._removeTransitionShadow(from: t.from.view)
            t.from.view.removeFromSuperview()
            t.from.view.transform = .identity
            self._navigationBar._endTransition(completed: true)
            self._navigationBar._setItems(self._barItems(upTo: t.to))
            t.from._endAppearance(animated: true)
            t.to._endAppearance(animated: true)
            // Unless it was put back on the stack meanwhile.
            if !self._stack.contains(where: { $0 === t.from }) { t.from.removeFromParent() }
            t.from._moving = .none
            self._updateToolbarItems(animated: true)
            self._updateBottomBarHiding(animated: true)
            self._transitioning = false
            self.view.setNeedsLayout()
            self.delegate?.navigationController(self, didShow: t.to, animated: true)
            UIAccessibility.post(notification: .screenChanged, argument: nil)
            self._catchUp()
        })
    }

    /// Puts the screen back as it was before the swipe.
    private func _cancelInteractivePop(animated: Bool) {
        guard let t = _interactive else { return }
        let restore = {
            // Once: a stack change while the views slide back restores at once, before the animation ends.
            guard self._interactive?.serial == t.serial else { return }
            self._interactive = nil
            self._removeTransitionShadow(from: t.from.view)
            t.from.view.transform = .identity
            t.to.view.transform = .identity
            t.to.view.removeFromSuperview()
            self._navigationBar._endTransition(completed: false)
            self._navigationBar._restoreItems(t.fromItems)
            // The appearance calls reverse, as on iOS: the top controller appears again.
            t.from._beginAppearance(true, animated: animated)
            t.to._beginAppearance(false, animated: animated)
            t.from._endAppearance(animated: animated)
            t.to._endAppearance(animated: animated)
            t.from._moving = .none
            self._displayed = t.from
            self._transitioning = false
            self.view.setNeedsLayout()
            self._catchUp()
        }
        guard animated else { restore(); return }
        UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut], animations: {
            t.from.view.transform = .identity
            t.to.view.transform = CGAffineTransform(translationX: -self.view.bounds.width * t.direction / 3, y: 0)
            self._navigationBar._updateTransition(progress: 0)
            self._applyBarGeometry(t.fromGeometry)
        }, completion: { _ in restore() })
    }

    /// The soft shadow on the leading edge of the view sliding over the one below, as on iOS.
    private func _addTransitionShadow(to view: UIView) {
        view.layer.shadowColor = UIColor.black.cgColor
        view.layer.shadowOpacity = 0.15
        view.layer.shadowRadius = 8
        view.layer.shadowOffset = CGSize(width: _isMirrored ? 3 : -3, height: 0)
    }

    private func _removeTransitionShadow(from view: UIView) {
        view.layer.shadowOpacity = 0
    }

    private static func _lerp(_ a: UINavigationBar._Geometry, _ b: UINavigationBar._Geometry, _ t: CGFloat) -> UINavigationBar._Geometry {
        func l(_ x: CGFloat, _ y: CGFloat) -> CGFloat { x + (y - x) * t }
        var g = t < 0.5 ? a : b
        g.prompt = l(a.prompt, b.prompt)
        g.row = l(a.row, b.row)
        g.large = l(a.large, b.large)
        g.largeFull = t < 0.5 ? max(a.largeFull, b.largeFull) : b.largeFull
        g.search = l(a.search, b.search)
        return g
    }

    /// The system back (button or gesture): ends an active search, else pops. Returns false when there's
    /// nothing to pop, so Android handles back.
    /// Whether `_handleSystemBack()` would take the back gesture.
    var _takesSystemBack: Bool {
        topViewController?.navigationItem.searchController?.isActive == true || _interactive != nil || _transitioning
            || _stack.count > 1
    }

    func _handleSystemBack() -> Bool {
        if let search = topViewController?.navigationItem.searchController, search.isActive {
            // As the bar's Cancel button: the search bar's delegate hears it, and the text clears.
            search._cancelFromSystemBack()
            return true
        }
        // Android's back gesture claims the outer edge, so it can take over a touch that began an edge swipe
        // here: the swipe is cancelled and back follows. That back finishes the pop the swipe began, rather
        // than being lost while the screen slides back into place.
        if _interactive != nil {
            _finishInteractivePop(from: 0, velocity: 0)
            return true
        }
        if _transitioning { return true }
        guard _stack.count > 1 else { return false }
        // A hidden back button means the screen mustn't be left this way.
        if topViewController?.navigationItem.hidesBackButton == true { return true }
        if let action = topViewController?.navigationItem.backAction {
            action._perform(sender: self)
        } else {
            popViewController(animated: true)
        }
        return true
    }

    /// The bar's back button was tapped.
    func _popFromBackButton() {
        guard !_transitioning else { return }
        popViewController(animated: true)
    }

    // MARK: Bars

    open var isNavigationBarHidden = false {
        didSet { if isNavigationBarHidden != oldValue { _navigationBar.isHidden = false; viewIfLoaded?.setNeedsLayout() } }
    }

    open func setNavigationBarHidden(_ hidden: Bool, animated: Bool) {
        guard hidden != isNavigationBarHidden else { return }
        isNavigationBarHidden = hidden
        _animateBarChange(animated: animated)
    }

    open var isToolbarHidden: Bool = true {
        didSet { if isToolbarHidden != oldValue { _toolbar.isHidden = false; viewIfLoaded?.setNeedsLayout() } }
    }

    open func setToolbarHidden(_ hidden: Bool, animated: Bool) {
        guard hidden != isToolbarHidden else { return }
        isToolbarHidden = hidden
        _animateBarChange(animated: animated)
    }

    private func _animateBarChange(animated: Bool) {
        guard let view = viewIfLoaded else { return }
        if animated && view.window != nil && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: TimeInterval(Self.hideShowBarDuration), delay: 0, options: [.allowUserInteraction], animations: { view.layoutIfNeeded() },
                           completion: { _ in self._hideOffscreenBars() })
        } else {
            UIView.performWithoutAnimation { view.layoutIfNeeded() }
            _hideOffscreenBars()
        }
    }

    /// Bars that slid away are hidden once they're off screen.
    private func _hideOffscreenBars() {
        _navigationBar.isHidden = isNavigationBarHidden
        _toolbar.isHidden = _toolbarIsHidden
    }

    /// Whether the toolbar is hidden: as set, or because a controller in the stack hides bottom bars.
    private var _toolbarIsHidden: Bool { isToolbarHidden || _hidesBottomBars }

    /// Whether a controller in the stack (up to the one shown) asks for the bottom bars to hide.
    var _hidesBottomBars: Bool {
        guard let shown = _displayed, let i = _stack.firstIndex(where: { $0 === shown }) else { return false }
        return _stack[...i].contains { $0.hidesBottomBarWhenPushed }
    }

    private var _bottomBarsHidden = false

    /// Hides or shows the toolbar, and tells a container with its own bottom bar (a tab bar controller),
    /// when the shown controller's `hidesBottomBarWhenPushed` changes it.
    private func _updateBottomBarHiding(animated: Bool) {
        let hidden = _hidesBottomBars
        guard hidden != _bottomBarsHidden else { return }
        _bottomBarsHidden = hidden
        _toolbar.isHidden = false
        viewIfLoaded?.setNeedsLayout()
        var p = parent
        while let current = p {
            if let host = current as? _BottomBarHosting {
                host._navigationController(self, setsBottomBarHidden: hidden, animated: animated)
                break
            }
            p = current.parent
        }
    }

    private func _updateToolbarItems(animated: Bool) {
        let items = _displayed?.toolbarItems
        guard !((_toolbar.items ?? []).elementsEqual(items ?? [], by: ===)) else { return }
        _toolbar.setItems(items, animated: animated && _canAnimate && !_toolbar.isHidden && !isToolbarHidden)
    }

    /// A controller in the stack changed its toolbar items.
    func _toolbarItemsChanged(for vc: UIViewController, animated: Bool) {
        guard vc === _displayed else { return }
        _toolbar.setItems(vc.toolbarItems, animated: animated && _canAnimate)
    }

    // MARK: Hiding the bars

    private let _barHideOnSwipe = UIPanGestureRecognizer(target: nil, action: nil)
    private let _barHideOnTap = UITapGestureRecognizer(target: nil, action: nil)
    private let _simultaneous = _SimultaneousRecognition()
    private var _keyboardObserver: _KeyboardObserver?

    open var barHideOnSwipeGestureRecognizer: UIPanGestureRecognizer { _barHideOnSwipe }
    open var barHideOnTapGestureRecognizer: UITapGestureRecognizer { _barHideOnTap }

    /// Swiping the content up hides the bars, and down shows them.
    open var hidesBarsOnSwipe = false {
        didSet {
            _barHideOnSwipe.isEnabled = hidesBarsOnSwipe
            if !_barHideOnSwipeHooked { _barHideOnSwipeHooked = true; _barHideOnSwipe.addTarget { [weak self] g in self?._barSwipe(g) } }
        }
    }

    /// Tapping the content toggles the bars.
    open var hidesBarsOnTap = false {
        didSet {
            _barHideOnTap.isEnabled = hidesBarsOnTap
            if !_barHideOnTapHooked { _barHideOnTapHooked = true; _barHideOnTap.addTarget { [weak self] g in self?._barTap(g) } }
        }
    }
    private var _barHideOnTapHooked = false
    private var _barHideOnSwipeHooked = false

    open var hidesBarsWhenKeyboardAppears = false {
        didSet {
            guard hidesBarsWhenKeyboardAppears else { _keyboardObserver = nil; return }
            if _keyboardObserver == nil { _keyboardObserver = _KeyboardObserver { [weak self] in self?._keyboardWillShow() } }
        }
    }
    open var hidesBarsWhenVerticallyCompact = false {
        didSet { _applyVerticallyCompactHiding() }
    }

    private func _barSwipe(_ g: UIGestureRecognizer) {
        guard hidesBarsOnSwipe, let pan = g as? UIPanGestureRecognizer, pan.state == .changed || pan.state == .ended else { return }
        let t = pan.translation(in: view)
        guard abs(t.y) > 20, abs(t.y) > abs(t.x) else { return }
        _setBarsHidden(t.y < 0)
    }

    private func _barTap(_ g: UIGestureRecognizer) {
        guard hidesBarsOnTap, g.state == .ended else { return }
        _setBarsHidden(!isNavigationBarHidden)
    }

    /// Hides or shows the navigation bar, and the toolbar when the shown controller has items for it.
    private func _setBarsHidden(_ hidden: Bool) {
        guard hidden != isNavigationBarHidden else { return }
        isNavigationBarHidden = hidden
        if !(_displayed?.toolbarItems ?? []).isEmpty { isToolbarHidden = hidden }
        _animateBarChange(animated: true)
    }

    private func _keyboardWillShow() {
        guard hidesBarsWhenKeyboardAppears, viewIfLoaded?.window != nil else { return }
        _setBarsHidden(true)
    }

    private func _applyVerticallyCompactHiding() {
        guard hidesBarsWhenVerticallyCompact else { return }
        _setBarsHidden(traitCollection.verticalSizeClass == .compact)
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.verticalSizeClass != traitCollection.verticalSizeClass { _applyVerticallyCompactHiding() }
        viewIfLoaded?.setNeedsLayout()
    }

    // MARK: Search

    /// The search controller that hides the bar's title row while active.
    weak var _activeSearch: UISearchController? {
        didSet { if _activeSearch !== oldValue { viewIfLoaded?.setNeedsLayout() } }
    }

    // MARK: Layout

    /// The bar's geometry for `vc` on top, with its large title and search bar collapsed as far as its
    /// scroll view has scrolled.
    func _barGeometry(for vc: UIViewController?) -> UINavigationBar._Geometry {
        var g = UINavigationBar._Geometry()
        guard let vc, let view = viewIfLoaded else { return g }
        let items = _barItems(upTo: vc)
        let item = vc.navigationItem
        g.extendsUp = view.safeAreaInsets.top
        if let search = _activeSearch, search._navigationItem === item, search.hidesNavigationBarDuringPresentation {
            g.rowHidden = true
            g.searchFull = _navigationBar._searchHeight(for: item)
            g.search = g.searchFull
            g.row = _navigationBar._rowHeight
            return g
        }
        g.prompt = item.prompt != nil ? UINavigationBar._promptHeight : 0
        g.row = _navigationBar._rowHeight
        g.largeFull = _navigationBar._largeTitleAreaHeight(for: item, below: Array(items.dropLast()))
        g.searchFull = _navigationBar._searchHeight(for: item)
        let hidesSearch = item.hidesSearchBarWhenScrolling && _activeSearch?._navigationItem !== item
        // How far the content has scrolled from its rest (negative when pulled down); collapsing only
        // follows content that runs under the bar.
        var d: CGFloat = 0
        var refreshes = false
        if _extendsUnderTopBar(vc), let sv = _trackedScrollView(for: vc) {
            d = sv.contentOffset.y + sv.adjustedContentInset.top
            refreshes = sv.refreshControl != nil
        }
        let collapsible = g.largeFull + (hidesSearch ? g.searchFull : 0)
        let shown = collapsible - d
        if hidesSearch && g.searchFull > 0 {
            if g.largeFull > 0 {
                // The search bar collapses first, then the large title; pulling down stretches the large title.
                g.search = min(g.searchFull, max(0, shown - g.largeFull))
                g.large = max(0, shown - g.search)
            } else {
                g.search = min(g.searchFull, max(0, shown))
            }
        } else {
            g.search = g.searchFull
            g.large = g.largeFull > 0 ? max(0, shown) : 0
        }
        // With a refresh control, pulling down doesn't stretch the large title: the spinner shows in the gap
        // the pull opens below the bar, rather than under the grown bar.
        if refreshes { g.large = min(g.large, g.largeFull) }
        return g
    }

    /// The bar's height with everything expanded: what the content's safe area makes room for.
    private func _expandedBarHeight(_ g: UINavigationBar._Geometry) -> CGFloat {
        g.prompt + (g.rowHidden ? 0 : g.row) + g.largeFull + g.searchFull
    }

    /// Whether `vc`'s view runs under the navigation bar (it's translucent, or the controller extends under
    /// opaque bars too), rather than starting below it.
    private func _extendsUnderTopBar(_ vc: UIViewController) -> Bool {
        vc.edgesForExtendedLayout.contains(.top) && (_navigationBar.isTranslucent || vc.extendedLayoutIncludesOpaqueBars)
    }

    private func _extendsUnderBottomBar(_ vc: UIViewController) -> Bool {
        vc.edgesForExtendedLayout.contains(.bottom) && (_toolbar.isTranslucent || vc.extendedLayoutIncludesOpaqueBars)
    }

    /// The scroll view whose scrolling collapses the bar for `vc`: its `contentScrollView(for: .top)`, whose
    /// default (UIViewController+Containment.swift) finds the view itself or a wide scroll view at its top.
    func _trackedScrollView(for vc: UIViewController) -> UIScrollView? {
        vc.contentScrollView(for: .top)
    }

    /// The tracked scroll view is about to come to rest at `target`: as on iOS, a large title or search bar
    /// isn't left half collapsed, so the target moves to the nearer end of the part it would cut through.
    func _trackedScrollViewWillEndDragging(_ scrollView: UIScrollView, targetContentOffset target: inout CGPoint) {
        guard _interactive == nil, !isNavigationBarHidden, let vc = _displayed, _trackedScrollView(for: vc) === scrollView,
              _extendsUnderTopBar(vc) else { return }
        let g = _navigationBar._geometry ?? _barGeometry(for: vc)
        guard !g.rowHidden else { return }
        let hidesSearch = vc.navigationItem.hidesSearchBarWhenScrolling && _activeSearch?._navigationItem !== vc.navigationItem
        let search = hidesSearch ? g.searchFull : 0
        // The search bar collapses first, then the large title.
        let stops = [0, search, search + g.largeFull].reduce(into: [CGFloat]()) { if $1 > ($0.last ?? -1) { $0.append($1) } }
        guard stops.count > 1 else { return }
        let rest = -scrollView.adjustedContentInset.top
        let d = target.y - rest
        for (a, b) in zip(stops, stops.dropFirst()) where d > a + 0.5 && d < b - 0.5 {
            target.y = rest + (d < (a + b) / 2 ? a : b)
            return
        }
    }

    func _barNeedsLayout() { viewIfLoaded?.setNeedsLayout() }

    func _layoutContainer() {
        guard viewIfLoaded != nil else { return }
        if let displayed = _displayed { _layoutChild(displayed) }
        if let t = _interactive { _layoutChild(t.to) }
        // During a transition the bars move with it.
        if _interactive == nil && !_holdBars { _layoutBars() }
    }

    /// Set while a transition lays out the incoming view, so the bars keep their geometry until they animate.
    private var _holdBars = false

    /// Places `vc`'s view and gives it the safe area insets the bars cover.
    private func _layoutChild(_ vc: UIViewController) {
        guard let view = viewIfLoaded, let v = vc.viewIfLoaded, v.superview === view else { return }
        let bounds = view.bounds
        let safe = view.safeAreaInsets
        let barShown = !isNavigationBarHidden
        let toolbarShown = !_toolbarIsHidden
        let barHeight = barShown ? _expandedBarHeight(_barGeometry(for: vc)) : 0
        let toolbarHeight = toolbarShown ? _toolbar._rowHeight : 0
        let extendsTop = _extendsUnderTopBar(vc), extendsBottom = _extendsUnderBottomBar(vc)
        let top = barShown && !extendsTop ? safe.top + barHeight : 0
        let bottom = toolbarShown && !extendsBottom ? safe.bottom + toolbarHeight : 0
        let frame = CGRect(x: 0, y: top, width: bounds.width, height: max(0, bounds.height - top - bottom))
        // Through center and bounds: during a transition the views slide by their transforms, which a
        // layout pass (a rotation, a text size change) mustn't undo by moving their centers.
        if v._alUntransformedFrame != frame { v._alSetFrame(frame) }
        vc._setBarSafeAreaInsets(UIEdgeInsets(top: extendsTop ? barHeight : 0, left: 0, bottom: extendsBottom ? toolbarHeight : 0, right: 0))
    }

    /// Places the bars for the controller shown, collapsing the large title and search bar as its content
    /// has scrolled, and picks their scroll edge appearances.
    func _layoutBars() {
        guard let view = viewIfLoaded else { return }
        let g = _barGeometry(for: _displayed)
        _applyBarGeometry(g)
        let bounds = view.bounds
        let safe = view.safeAreaInsets
        let toolbarHeight = _toolbar._rowHeight
        _toolbar._extendsDown = safe.bottom
        if _toolbarIsHidden {
            _toolbar.frame = CGRect(x: 0, y: bounds.height, width: bounds.width, height: toolbarHeight)
            // Off screen: hide it, unless it's sliding away.
            if CALayer._implicitAnimation == nil { _toolbar.isHidden = true }
        } else {
            _toolbar.isHidden = false
            _toolbar.frame = CGRect(x: 0, y: bounds.height - safe.bottom - toolbarHeight, width: bounds.width, height: toolbarHeight)
        }
        topViewController?.navigationItem.searchController?._layoutOverlay(in: view, below: _navigationBar)
        // An active search's dimming and results belong to its controller's screen: a pushed screen hides them.
        for vc in _stack {
            guard let search = vc.navigationItem.searchController, search.isActive,
                  let overlay = search.viewIfLoaded, overlay.superview === view else { continue }
            overlay.isHidden = vc !== _displayed
        }
        _updateScrollEdges()
    }

    private func _applyBarGeometry(_ g: UINavigationBar._Geometry) {
        guard let view = viewIfLoaded else { return }
        let safe = view.safeAreaInsets
        _navigationBar._geometry = g
        if isNavigationBarHidden {
            _navigationBar.frame = CGRect(x: 0, y: -g.height, width: view.bounds.width, height: g.height)
            if CALayer._implicitAnimation == nil { _navigationBar.isHidden = true }
        } else {
            _navigationBar.isHidden = false
            _navigationBar.frame = CGRect(x: 0, y: safe.top, width: view.bounds.width, height: g.height)
        }
        _navigationBar.layoutIfNeeded()
    }

    /// The bars use their scroll edge appearances while the content's edge meets them.
    private func _updateScrollEdges() {
        guard let vc = _displayed else { return }
        if _extendsUnderTopBar(vc), let sv = _trackedScrollView(for: vc) {
            let g = _navigationBar._geometry ?? UINavigationBar._Geometry()
            let collapsedBy = sv.contentOffset.y + sv.adjustedContentInset.top
            // With a large title or search bar, the content's edge stays on the bar while they collapse.
            let collapsible = g.largeFull + (vc.navigationItem.hidesSearchBarWhenScrolling ? g.searchFull : 0)
            _navigationBar._atScrollEdge = collapsedBy <= collapsible + 0.5
        } else {
            _navigationBar._atScrollEdge = !_extendsUnderTopBar(vc) || _trackedScrollView(for: vc) == nil
        }
        if _extendsUnderBottomBar(vc), let sv = vc.contentScrollView(for: .bottom) ?? _trackedScrollView(for: vc) {
            let bottom = sv.contentOffset.y + sv.bounds.height - sv.adjustedContentInset.bottom
            _toolbar._atScrollEdge = bottom >= sv.contentSize.height - 0.5
        } else {
            _toolbar._atScrollEdge = true
        }
    }

    /// The tracked scroll view of the shown controller scrolled: collapse or expand the bar.
    func _trackedScrollViewDidScroll(_ scrollView: UIScrollView) {
        guard _interactive == nil, let vc = _displayed, _trackedScrollView(for: vc) === scrollView
                || vc.contentScrollView(for: .bottom) === scrollView else { return }
        UIView.performWithoutAnimation { _layoutBars() }
    }

    /// Whether the bars join a container shared with nearby bars or stay their own. Stored: AndroidKit's bars
    /// are always drawn by this controller alone.
    open var barContainerBehavior: UIBarContainerBehavior {
        get { _barContainerBehavior }
        set { _barContainerBehavior = newValue }
    }

    // MARK: @generated stubs begin UINavigationController
    // MARK: @generated stubs end
}

/// The navigation controller's own view: lays out the bars and the top controller's view.
final class _NavigationContainerView: UIView {
    weak var _controller: UINavigationController?
    override func layoutSubviews() { _controller?._layoutContainer() }
}

/// Lets a scroll view's scrolling reach the navigation controller whose bar collapses with it.
@MainActor enum _ScrollTracking {
    static func scrollViewDidScroll(_ scrollView: UIScrollView) {
        _navigationController(of: scrollView)?._trackedScrollViewDidScroll(scrollView)
    }

    /// Lets the bar snap a half-collapsed large title or search bar open or closed.
    static func scrollViewWillEndDragging(_ scrollView: UIScrollView, targetContentOffset target: inout CGPoint) {
        _navigationController(of: scrollView)?._trackedScrollViewWillEndDragging(scrollView, targetContentOffset: &target)
    }

    private static func _navigationController(of scrollView: UIScrollView) -> UINavigationController? {
        var v = scrollView.superview
        while let current = v {
            if let container = current as? _NavigationContainerView { return container._controller }
            v = current.superview
        }
        return nil
    }
}

/// A container with its own bottom bar (a tab bar controller) adopts this to hide it while a navigation
/// controller inside it shows a controller with `hidesBottomBarWhenPushed`.
@MainActor protocol _BottomBarHosting: AnyObject {
    func _navigationController(_ navigationController: UINavigationController, setsBottomBarHidden hidden: Bool, animated: Bool)
}

// MARK: - Gestures

/// The edge swipe that pops: a pan that starts near the leading edge and moves right.
final class _InteractivePopGestureRecognizer: UIPanGestureRecognizer {
    weak var _controller: UINavigationController?
    /// How far from the edge a swipe may start. Wider than iOS's, since Android's back gesture takes the
    /// outermost part of the edge when gesture navigation is on.
    static let edgeWidth: CGFloat = 44
    /// Whether it starts at the right edge and goes left.
    private var isMirrored = false

    /// When a swipe last popped, and in which window, until the next touch.
    static var lastPop: (time: CFTimeInterval, window: UIWindow?)?

    /// Whether the system's back is the same swipe that just popped here. When the system is slow to claim a swipe from the
    /// edge, the app sees the finger lift first, and back still follows.
    static func takesBack(in window: UIWindow?) -> Bool {
        defer { lastPop = nil }
        guard let lastPop, let window else { return false }
        // Only gesture navigation does this; Android's bar with buttons is 48 points high.
        return lastPop.window === window && window.safeAreaInsets.bottom < 40 && CACurrentMediaTime() - lastPop.time < 3
    }

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        maximumNumberOfTouches = 1
        addTarget { [weak self] g in
            guard let self, let controller = self._controller else { return }
            controller._interactivePopChanged(self)
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        guard state == .possible, let view, let touch = touches.first else { return }
        isMirrored = _controller?._isMirrored ?? false
        let x = touch.location(in: view).x
        let distance = isMirrored ? view.bounds.maxX - view.safeAreaInsets.right - x : x - view.safeAreaInsets.left
        if distance > Self.edgeWidth || !(_controller?._canBeginInteractivePop ?? false) { state = .failed }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        // Only a swipe away from the edge pops; one that goes another way first isn't this gesture. (Measured after
        // this event, so a first move past the threshold can't begin it whichever way it goes.)
        if state == .possible, _headsAway(translation(in: view), beyond: 6) == false { state = .failed }
    }

    override func _canBegin(translation: CGPoint) -> Bool {
        _headsAway(translation, beyond: 0) ?? true
    }

    /// Whether a swipe this far heads away from the edge, more than up or down; nil while it's within `beyond` points.
    private func _headsAway(_ t: CGPoint, beyond distance: CGFloat) -> Bool? {
        guard hypot(t.x, t.y) > distance else { return nil }
        return (isMirrored ? t.x < 0 : t.x > 0) && abs(t.y) <= abs(t.x)
    }

    /// Scroll views and other pans in the content wait for the edge swipe to fail.
    override func shouldBeRequiredToFail(by other: UIGestureRecognizer) -> Bool {
        other is UIPanGestureRecognizer && !(other is _InteractivePopGestureRecognizer)
    }
}

/// The edge swipe's default delegate: like iOS's, it doesn't pop when the back button is hidden or replaced.
final class _InteractivePopDelegate: NSObject, UIGestureRecognizerDelegate {
    weak var controller: UINavigationController?

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let item = controller?.topViewController?.navigationItem else { return false }
        if item.hidesBackButton { return false }
        if !item._leadingItems.isEmpty && !item.leftItemsSupplementBackButton { return false }
        return true
    }
}

/// Watches for the keyboard while it's alive: the observation ends with it (and so with its controller).
final class _KeyboardObserver {
    private let token: any NSObjectProtocol

    init(_ willShow: @escaping @MainActor () -> Void) {
        token = NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: nil) { _ in
            MainActor.assumeIsolated { willShow() }
        }
    }

    deinit { NotificationCenter.default.removeObserver(token) }
}

/// Recognizes alongside everything else (the bar hiding swipe and tap).
final class _SimultaneousRecognition: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}
