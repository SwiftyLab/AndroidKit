import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import UIKitPlatform

// How `present(_:animated:completion:)` and `dismiss(animated:completion:)` work, as on iOS:
//
// - The presenter is the controller that defines the presentation context for the current-context styles,
//   else the root of the presenting controller's hierarchy (the window's root, or a presented controller).
// - A presentation controller (`UIPresentationController` or a subclass: a sheet, a popover, one for the
//   full-screen styles, an alert's, or one the transitioning delegate makes for `.custom`) owns a container
//   view over the window and lays the presented view out in it. It adapts first: a popover becomes a sheet
//   in compact widths unless its delegate says otherwise.
// - A transition context (`_TransitionContext`) runs the animator (the transitioning delegate's, or a
//   built-in one), optionally driven by an interaction controller, and is the controllers'
//   `transitionCoordinator` meanwhile. Appearance callbacks go to the presented controller, and to the
//   presenter when its view leaves the screen (`shouldRemovePresentersView`), as on iOS.

/// The presentation state a view controller keeps.
@MainActor final class _PresentationState {
    /// What this controller presents (strong, as on iOS), and what presented it.
    var presented: UIViewController?
    weak var presenting: UIViewController?
    /// The presentation controller made for `modalPresentationStyle` (kept across presentations, so a sheet's
    /// configuration made before presenting sticks), and the style it was made for.
    var controller: UIPresentationController?
    var controllerStyle: UIModalPresentationStyle?
    /// The controller running the current presentation, which differs from `controller` after adaptation.
    var active: UIPresentationController?
    /// The transition in flight that involves this controller.
    var transition: _TransitionContext?
    /// Work waiting for the transition in flight to end (a dismissal asked for during the presentation).
    var afterTransition: [() -> Void] = []
    /// Where the presenter's view was, while a presentation that removes it covers the screen.
    weak var removedViewSuperview: UIView?
    var removedViewIndex = 0

    var definesPresentationContext = false
    var providesPresentationContextTransitionStyle = false
    var isModalInPresentation = false
    var isModalInPopover = false
    var capturesStatusBarAppearance = false
}

extension UIViewController {
    // MARK: Presentation controllers

    /// The style a presentation uses before adaptation: `.automatic` is a page sheet, as on iOS 13 and later.
    var _resolvedPresentationStyle: UIModalPresentationStyle {
        if let alert = self as? UIAlertController { return alert._presentationStyle }
        switch modalPresentationStyle {
        case .automatic, .none: return .pageSheet
        default: return modalPresentationStyle
        }
    }

    /// The presentation controller for the current style, made on first use, as iOS makes one when
    /// `presentationController`, `sheetPresentationController` or `popoverPresentationController` is read.
    func _presentationControllerForCurrentStyle(presenting: UIViewController? = nil, source: UIViewController? = nil) -> UIPresentationController {
        let style = _resolvedPresentationStyle
        if let existing = _presentation.controller, _presentation.controllerStyle == style {
            if let presenting { existing._presenting = presenting }
            return existing
        }
        let made: UIPresentationController
        switch style {
        case .pageSheet, .formSheet:
            made = UISheetPresentationController(presentedViewController: self, presenting: presenting)
        case .popover:
            made = UIPopoverPresentationController(presentedViewController: self, presenting: presenting)
        case .custom:
            if let alert = self as? UIAlertController {
                made = _AlertPresentationController(presentedViewController: alert, presenting: presenting)
            } else if let source, let delegate = transitioningDelegate,
                      let custom = delegate.presentationController(forPresented: self, presenting: presenting, source: source) {
                // The delegate is asked at presentation time only; don't keep its controller for the next one.
                custom._style = .custom
                return custom
            } else {
                made = UIPresentationController(presentedViewController: self, presenting: presenting)
            }
        default:
            made = _FullScreenPresentationController(presentedViewController: self, presenting: presenting)
        }
        made._style = style
        made._holdsPresentedWeakly = true
        _presentation.controller = made
        _presentation.controllerStyle = style
        return made
    }

    /// The controller presented by this one or the nearest ancestor that presents.
    var _presentedByChain: UIViewController? {
        var vc: UIViewController? = self
        while let current = vc {
            if let presented = current._presentation.presented { return presented }
            vc = current.parent
        }
        return nil
    }

    /// The controller that presented this one or its nearest presented ancestor.
    var _presentingByChain: UIViewController? {
        var vc: UIViewController? = self
        while let current = vc {
            if let presenting = current._presentation.presenting { return presenting }
            vc = current.parent
        }
        return nil
    }

    /// This controller or the nearest ancestor that was presented.
    var _presentedAncestor: UIViewController? {
        var vc: UIViewController? = self
        while let current = vc {
            if current._presentation.presenting != nil { return current }
            vc = current.parent
        }
        return nil
    }

    /// The topmost ancestor (the window's root, or a presented controller).
    var _rootAncestor: UIViewController {
        var vc = self
        while let p = vc.parent { vc = p }
        return vc
    }

    /// What `presentationController` answers: the one presenting this controller or its presented ancestor
    /// (the original one, when it adapted), else the one this controller's style would use.
    var _currentPresentationController: UIPresentationController {
        let owner = _presentedAncestor ?? self
        if let active = owner._presentation.active { return active._adaptedFrom ?? active }
        return owner._presentationControllerForCurrentStyle()
    }

    var _activePresentationController: UIPresentationController? {
        _presentedAncestor.flatMap { $0._presentation.active }
    }

    /// The transition in flight for this controller or an ancestor.
    var _transitionCoordinator: _TransitionContext? {
        var vc: UIViewController? = self
        while let current = vc {
            if let t = current._presentation.transition, !t._isFinished { return t }
            vc = current.parent
        }
        return nil
    }

    // MARK: Presenting

    func _present(_ vc: UIViewController, animated: Bool, completion: (() -> Void)?) {
        guard vc !== self, vc._presentation.presenting == nil, vc.parent == nil else {
            Platforms.current?.log(.error, "UIKit: Application tried to present \(type(of: vc)) modally, but it's already presented or a child")
            return
        }
        // A presentation in flight finishes first (iOS logs and drops it; queuing is friendlier).
        if let busy = _rootAncestor._presentation.transition, !busy._isFinished {
            _rootAncestor._presentation.afterTransition.append { [weak self] in self?._present(vc, animated: animated, completion: completion) }
            return
        }
        var style = vc._resolvedPresentationStyle
        let presenter: UIViewController
        if style == .currentContext || style == .overCurrentContext {
            var context: UIViewController? = self
            while let c = context, !c.definesPresentationContext { context = c.parent }
            presenter = context ?? _rootAncestor
        } else {
            presenter = _rootAncestor
        }
        if let already = presenter._presentation.presented {
            Platforms.current?.log(.warning, "UIKit: Attempt to present \(type(of: vc)) on \(type(of: presenter)) which is already presenting \(type(of: already))")
            return
        }
        guard let window = presenter.viewIfLoaded?.window else {
            Platforms.current?.log(.warning, "UIKit: Attempt to present \(type(of: vc)) on \(type(of: presenter)) whose view is not in the window hierarchy")
            return
        }
        // The context's transition style wins when it asks to.
        var transitionStyle = vc.modalTransitionStyle
        if style == .currentContext || style == .overCurrentContext, presenter.providesPresentationContextTransitionStyle {
            transitionStyle = presenter.modalTransitionStyle
        }

        // The presentation controller, adapted to the environment.
        var shown = vc
        var pc = vc._presentationControllerForCurrentStyle(presenting: presenter, source: self)
        pc._presenting = presenter
        let traits = window.traitCollection
        if let popover = pc as? UIPopoverPresentationController { popover._prepareForPresentation() }
        var adaptedStyle: UIModalPresentationStyle?
        let adaptive = pc._adaptiveStyle(for: traits)
        if adaptive != .none, adaptive != .automatic, adaptive != style {
            adaptedStyle = adaptive
            if let replacement = pc.delegate.flatMap({ $0.presentationController(pc, viewControllerForAdaptivePresentationStyle: adaptive) }), replacement !== vc {
                shown = replacement
            }
            let adapted: UIPresentationController
            switch adaptive {
            case .pageSheet, .formSheet:
                let sheet = (pc as? UIPopoverPresentationController)?.adaptiveSheetPresentationController
                    ?? UISheetPresentationController(presentedViewController: shown, presenting: presenter)
                sheet._presented = shown
                sheet._presenting = presenter
                if sheet.delegate == nil { sheet._forwardDelegate = pc }
                adapted = sheet
            default:
                adapted = _FullScreenPresentationController(presentedViewController: shown, presenting: presenter)
                adapted._forwardDelegate = pc
            }
            adapted._style = adaptive
            adapted._adaptedFrom = pc
            pc.delegate.map { $0.presentationController(pc, prepare: adapted) }
            pc = adapted
            style = adaptive
        }
        pc._transitionStyle = transitionStyle

        // Link the controllers.
        presenter._presentation.presented = shown
        shown._presentation.presenting = presenter
        shown._presentation.active = pc
        if shown !== vc { vc._presentation.active = pc }
        shown._moving = .presented
        shown.loadViewIfNeeded()
        _TextInputSession.shared.presentationDidChange()

        let container = pc._installContainer(in: window)
        let custom = pc._usesCustomAnimator ? shown.transitioningDelegate : nil
        let animator: any UIViewControllerAnimatedTransitioning = (animated ? custom?.animationController(forPresented: shown, presenting: presenter, source: self) : nil)
            ?? pc._builtInAnimator(presenting: true)
        let interactor = animated ? custom?.interactionControllerForPresentation(using: animator) : nil
        let removesPresenter = pc.shouldRemovePresentersView
        let presenterView = presenter.viewIfLoaded
        let context = _TransitionContext(container: container, from: presenter, to: shown,
                                         fromView: removesPresenter ? presenterView : nil, toView: pc.presentedView,
                                         animated: animated, style: style, animator: animator, interactor: interactor)
        context._presentedViewController = pc
        context._presentedViewKey = .to
        context._initialFrames[ObjectIdentifier(shown)] = .zero
        context._finalFrames[ObjectIdentifier(shown)] = pc.frameOfPresentedViewInContainerView
        context._finalFrames[ObjectIdentifier(presenter)] = removesPresenter ? .zero : (presenterView.map { container.convert($0.bounds, from: $0) } ?? .zero)
        context._initialFrames[ObjectIdentifier(presenter)] = presenterView.map { container.convert($0.bounds, from: $0) } ?? .zero
        shown._presentation.transition = context
        presenter._presentation.transition = context

        // The presented view has its final size before `viewWillAppear(_:)` and the animator, as on iOS,
        // where an animator may only fade or move the view it's given.
        pc._sizePresentedView()
        if removesPresenter { presenter._beginAppearance(false, animated: animated) }
        shown._beginAppearance(true, animated: animated)
        if let adaptedStyle, let original = pc._adaptedFrom {
            original.delegate?.presentationController(original, willPresentWithAdaptiveStyle: adaptedStyle, transitionCoordinator: context)
        }
        pc.presentationTransitionWillBegin()
        // A wrapping view made just now (a custom controller's `presentedView`) too.
        pc._sizePresentedView()
        container.setNeedsLayout()
        container.layoutIfNeeded()

        context._onComplete = { [weak presenter] completed in
            guard let presenter else { return }
            shown._presentation.transition = nil
            presenter._presentation.transition = nil
            if completed {
                if removesPresenter, let view = presenterView, let superview = view.superview {
                    presenter._presentation.removedViewSuperview = superview
                    presenter._presentation.removedViewIndex = superview.subviews.firstIndex { $0 === view } ?? 0
                    view.removeFromSuperview()
                }
                shown._endAppearance(animated: animated)
                if removesPresenter { presenter._endAppearance(animated: animated) }
                pc.presentationTransitionDidEnd(true)
                pc._didPresent()
                UIAccessibility.post(notification: .screenChanged, argument: pc._accessibilityFocus)
            } else {
                shown._beginAppearance(false, animated: false)
                if removesPresenter { presenter._beginAppearance(true, animated: false) }
                pc.presentationTransitionDidEnd(false)
                pc._tearDownContainer()
                presenter._presentation.presented = nil
                shown._presentation.presenting = nil
                shown._presentation.active = nil
                _TextInputSession.shared.presentationDidChange()
                shown._endAppearance(animated: false)
                if removesPresenter { presenter._endAppearance(animated: false) }
            }
            completion?()
            presenter._runAfterTransition()
            shown._runAfterTransition()
        }
        context._start()
    }

    func _runAfterTransition() {
        let pending = _presentation.afterTransition
        _presentation.afterTransition = []
        for work in pending { work() }
    }

    // MARK: Dismissing

    func _dismiss(animated: Bool, completion: (() -> Void)?) {
        // Called on a presenter (or its child), it dismisses what it presented; on a presented controller
        // (or its child), that controller.
        let target: UIViewController
        if let presented = _presentedByChain {
            target = presented
        } else if let presented = _presentedAncestor {
            target = presented
        } else {
            completion?()
            return
        }
        target._dismissPresented(animated: animated, byUser: false, completion: completion)
    }

    /// Dismisses this presented controller and everything it presented.
    func _dismissPresented(animated: Bool, byUser: Bool, completion: (() -> Void)?) {
        if let t = _presentation.transition, !t._isFinished {
            // Wait for the transition in flight (a presentation still animating in).
            _presentation.afterTransition.append { [weak self] in
                self?._dismissPresented(animated: animated, byUser: byUser, completion: completion)
            }
            return
        }
        // Controllers above go too. As on iOS only the topmost one animates out, with its own transition, over
        // this controller's presenter; the ones between are simply removed.
        if let above = _presentation.presented {
            var top = above
            while let next = top._presentation.presented { top = next }
            if animated, let presenter = _presentation.presenting, let pc = _presentation.active,
               top._presentation.active?.containerView != nil, top._presentation.transition == nil {
                if pc.shouldRemovePresentersView { presenter._restoreRemovedView() }
                var between: UIViewController? = self
                while let vc = between, vc !== top {
                    vc._presentation.active?._hideForChainDismissal()
                    between = vc._presentation.presented
                }
                top._dismissPresented(animated: true, byUser: false) { [weak self] in
                    guard let self else { completion?(); return }
                    self._dismissPresented(animated: false, byUser: byUser, completion: completion)
                }
                return
            }
            above._dismissPresented(animated: false, byUser: false, completion: nil)
        }
        guard let presenter = _presentation.presenting, let pc = _presentation.active, let container = pc.containerView else {
            completion?()
            return
        }
        _moving = .dismissed
        let removesPresenter = pc.shouldRemovePresentersView
        // The presenter's view comes back under the container first.
        if removesPresenter { presenter._restoreRemovedView() }
        let custom = pc._usesCustomAnimator ? transitioningDelegate : nil
        let animator: any UIViewControllerAnimatedTransitioning = (animated ? custom?.animationController(forDismissed: self) : nil)
            ?? pc._builtInAnimator(presenting: false)
        let interactor = animated ? custom?.interactionControllerForDismissal(using: animator) : nil
        let presenterView = presenter.viewIfLoaded
        let context = _TransitionContext(container: container, from: self, to: presenter,
                                         fromView: pc.presentedView, toView: removesPresenter ? presenterView : nil,
                                         animated: animated, style: pc._style, animator: animator, interactor: interactor)
        context._presentedViewController = pc
        context._presentedViewKey = .from
        context._initialFrames[ObjectIdentifier(self)] = pc.presentedView?.frame ?? .zero
        context._finalFrames[ObjectIdentifier(self)] = .zero
        let presenterFrame = presenterView.map { container.convert($0.bounds, from: $0) } ?? .zero
        context._initialFrames[ObjectIdentifier(presenter)] = removesPresenter ? .zero : presenterFrame
        context._finalFrames[ObjectIdentifier(presenter)] = presenterFrame
        _presentation.transition = context
        presenter._presentation.transition = context
        if byUser { pc._delegate?.presentationControllerWillDismiss(pc._reportedController) }

        _beginAppearance(false, animated: animated)
        if removesPresenter { presenter._beginAppearance(true, animated: animated) }
        pc.dismissalTransitionWillBegin()
        context._onComplete = { [weak self, weak presenter] completed in
            guard let self, let presenter else { return }
            self._presentation.transition = nil
            presenter._presentation.transition = nil
            if completed {
                // An animator that put the presenter's view in the container (as a fade does) gives it back.
                if removesPresenter, let view = presenterView, let superview = presenter._presentation.removedViewSuperview,
                   view.superview !== superview {
                    let frame = view.superview.map { superview.convert(view.frame, from: $0) } ?? view.frame
                    superview.insertSubview(view, at: min(presenter._presentation.removedViewIndex, superview.subviews.count))
                    view.frame = (superview as? UIWindow).map { presenter === $0.rootViewController ? $0.bounds : frame } ?? frame
                }
                pc._willTearDown()
                pc._tearDownContainer()
                presenter._presentation.presented = nil
                self._presentation.presenting = nil
                self._presentation.active = nil
                self._endAppearance(animated: animated)
                if removesPresenter { presenter._endAppearance(animated: animated) }
                pc.dismissalTransitionDidEnd(true)
                if byUser { pc._delegate?.presentationControllerDidDismiss(pc._reportedController) }
                pc._didDismiss(byUser: byUser)
                UIAccessibility.post(notification: .screenChanged, argument: nil)
            } else {
                // An interactive dismissal the user let go of: everything stays.
                self._beginAppearance(true, animated: false)
                if removesPresenter { presenter._beginAppearance(false, animated: false) }
                pc.dismissalTransitionDidEnd(false)
                if removesPresenter, let view = presenterView {
                    view.removeFromSuperview()
                }
                self._endAppearance(animated: false)
                if removesPresenter { presenter._endAppearance(animated: false) }
                self._moving = .none
            }
            completion?()
            presenter._runAfterTransition()
            self._runAfterTransition()
        }
        context._start()
    }

    /// Puts this presenter's view back where it was before a full-screen presentation took it out of the
    /// window, under the presentation's container.
    func _restoreRemovedView() {
        guard let view = viewIfLoaded, view.superview == nil, let superview = _presentation.removedViewSuperview else { return }
        superview.insertSubview(view, at: min(_presentation.removedViewIndex, superview.subviews.count))
        if let window = superview as? UIWindow, self === window.rootViewController { view.frame = window.bounds }
        superview.layoutIfNeeded()
    }

    // MARK: The system back gesture

    /// The topmost presented controller in this controller's hierarchy: the end of its chain of presented
    /// controllers, or of one a visible descendant presents (a current-context presentation, which
    /// `presentedViewController` of the root doesn't report). Nil when nothing is presented.
    var _topmostPresentedInHierarchy: UIViewController? {
        if let presented = _presentation.presented { return presented._topmostPresentedInHierarchy ?? presented }
        if let nav = self as? UINavigationController { return nav.topViewController?._topmostPresentedInHierarchy }
        for child in children.reversed() where child.viewIfLoaded?.window != nil || child._presentation.presented != nil {
            if let found = child._topmostPresentedInHierarchy { return found }
        }
        return nil
    }

    /// What Android's back gesture (or key) does to the topmost presented controller: a navigation stack
    /// inside it pops first (returns false, so the back handler pops it); otherwise the presentation is
    /// dismissed as a swipe down dismisses a sheet: unless `isModalInPresentation` or the delegate's
    /// `presentationControllerShouldDismiss(_:)` refuses (the delegate then hears
    /// `presentationControllerDidAttemptToDismiss(_:)`). An alert performs its cancel action, if it has one.
    /// Returns whether back was used up.
    func _backDismissesPresentation() -> Bool {
        guard let presented = _presentedAncestor else { return false }
        // The same test the back handler then acts on: a stack on screen inside pops (or ends its search).
        if _AppHost._backPops(presented, dryRun: true) { return false }
        if let t = presented._presentation.transition, !t._isFinished { return true }
        guard let pc = presented._presentation.active else {
            if !presented.isModalInPresentation { presented.dismiss(animated: true) }
            return true
        }
        pc._handleBackGesture()
        return true
    }

    // MARK: Size transitions

    /// Asks the controllers in `window` about a size (and trait) change before it applies.
    static func _sizeTransitionWillBegin(in window: UIWindow, to size: CGSize, previousTraits: UITraitCollection?) -> _TransitionContext? {
        guard let root = window.rootViewController, window.bounds.size != size else { return nil }
        let coordinator = _TransitionContext(sizeTransitionIn: window)
        var chain: [UIViewController] = [root]
        while let next = chain.last?._presentation.presented { chain.append(next) }
        for vc in chain where vc._presentation.transition == nil { vc._presentation.transition = coordinator }
        let traits = UIScreen.main.traitCollection
        let classesChanged = previousTraits.map {
            $0.horizontalSizeClass != traits.horizontalSizeClass || $0.verticalSizeClass != traits.verticalSizeClass
        } ?? false
        if classesChanged {
            root.willTransition(to: traits, with: coordinator)
            for vc in chain.dropFirst() { vc._presentation.active?.willTransition(to: traits, with: coordinator) }
        }
        root.viewWillTransition(to: size, with: coordinator)
        for vc in chain.dropFirst() { vc._presentation.active?.viewWillTransition(to: size, with: coordinator) }
        coordinator._sizeChain = chain
        return coordinator
    }
}

extension _TransitionContext {
    /// The new size has applied: run the alongside animations (the rotation already happened on Android, so
    /// without animating) and then the completions.
    func _sizeTransitionDidApply() {
        for vc in _sizeChain { vc.viewIfLoaded?.window?.layoutIfNeeded() }
        UIView.performWithoutAnimation { self._runAlongsideAnimations() }
        let chain = _sizeChain
        DispatchQueue.main.async {
            self._finishSizeTransition()
            for vc in chain where vc._presentation.transition === self { vc._presentation.transition = nil }
            // Presentations and dismissals asked for meanwhile (from viewWillTransition(to:with:)) go now.
            for vc in chain { vc._runAfterTransition() }
        }
    }
}

/// The rotation hook `UIApplication` calls around a display change: asks the controllers of each window that
/// fills the screen, then (after the new size applies) completes the coordinators.
@MainActor enum _SizeTransitions {
    static func begin(windows: [UIWindow], previousTraits: UITraitCollection?) -> [_TransitionContext] {
        let size = UIScreen.main.bounds.size
        return windows.compactMap { UIViewController._sizeTransitionWillBegin(in: $0, to: size, previousTraits: previousTraits) }
    }

    static func end(_ coordinators: [_TransitionContext]) {
        for c in coordinators { c._sizeTransitionDidApply() }
    }
}

extension UIViewController {
    /// `preferredContentSize` changed: the presentation controller (a popover, a form sheet) resizes.
    func _preferredContentSizeDidChange() {
        if let pc = _presentation.active {
            pc.preferredContentSizeDidChange(forChildContentContainer: self)
        }
        parent?.preferredContentSizeDidChange(forChildContentContainer: self)
    }
}
