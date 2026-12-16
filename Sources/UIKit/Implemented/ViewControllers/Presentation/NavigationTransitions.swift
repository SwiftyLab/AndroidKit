import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import UIKitPlatform

/// Holds a custom navigation transition's views, below the navigation bar, while the delegate's animator runs.
final class _NavigationTransitionView: UIView {}

extension UINavigationController {
    /// Runs a push or pop through the delegate's animation controller (from
    /// `navigationController(_:animationControllerFor:from:to:)`) and its interaction controller. Returns false
    /// when it can't (a view isn't loaded), for the built-in slide.
    ///
    /// `finish` completes the operation as the built-in transition does; `undo` puts the stack back when an
    /// interactive transition is cancelled.
    func _runCustomTransition(_ animator: any UIViewControllerAnimatedTransitioning, from: UIViewController, to: UIViewController,
                              push: Bool, visible: Bool, finish: @escaping () -> Void, undo: @escaping () -> Void) -> Bool {
        let interactor = delegate?.navigationController(self, interactionControllerFor: animator)
        guard let fromView = from.viewIfLoaded, let toView = to.viewIfLoaded else { return false }

        let container = _NavigationTransitionView(frame: view.bounds)
        container.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.insertSubview(container, at: 0)
        let fromFrame = fromView.frame
        let toFrame = toView.frame
        // As on iOS the from view is in the container and the animator adds the to view; it starts out of
        // the hierarchy so an animator that only inserts it (below the from view, for a pop) gets it right.
        container.addSubview(fromView)
        toView.removeFromSuperview()
        UIView.performWithoutAnimation {
            fromView.transform = .identity
            toView.transform = .identity
            toView.frame = toFrame
        }

        let context = _TransitionContext(container: container, from: from, to: to, fromView: fromView, toView: toView,
                                         animated: true, style: .none, animator: animator, interactor: interactor)
        context._initialFrames[ObjectIdentifier(from)] = fromFrame
        context._finalFrames[ObjectIdentifier(to)] = toFrame
        from._presentation.transition = context
        to._presentation.transition = context
        context._onComplete = { [weak self] completed in
            guard let self else { return }
            for vc in [from, to] where vc._presentation.transition === context { vc._presentation.transition = nil }
            let kept = completed ? toView : fromView
            let gone = completed ? fromView : toView
            gone.removeFromSuperview()
            UIView.performWithoutAnimation {
                kept.transform = .identity
                kept.alpha = 1
                self.view.insertSubview(kept, belowSubview: self.navigationBar)
            }
            container.removeFromSuperview()
            if completed {
                finish()
                return
            }
            // Cancelled: the appearance calls go back, then the stack (which may start a transition queued
            // meanwhile, so it comes last).
            if visible {
                to._beginAppearance(false, animated: true)
                from._beginAppearance(true, animated: true)
                to._endAppearance(animated: true)
                from._endAppearance(animated: true)
            }
            to._moving = .none
            from._moving = .none
            self.view.setNeedsLayout()
            undo()
        }
        context._start()
        return true
    }
}
