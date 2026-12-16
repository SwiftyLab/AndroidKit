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

// Child view controller containment: the state and helpers behind the containment members of
// `UIViewController` (appearance forwarding when a child's view enters or leaves a window, trait overrides,
// the safe area containers and `additionalSafeAreaInsets` add, action targets, tab bar items, content scroll
// views), shared by the container view controllers.

/// What a view controller keeps for containment, made on first use.
@MainActor final class _ViewControllerContainment {
    /// The insets a container adds to this child's safe area (a tab bar's height), on top of
    /// `additionalSafeAreaInsets`.
    var containerSafeAreaInsets: UIEdgeInsets = .zero
    var tabBarItem: UITabBarItem?
    weak var tab: UITab?
    var contentScrollViews: [UInt: _WeakScrollView] = [:]
    /// The view left a window outside any transition: the disappearance began in `willMove(toWindow:)`.
    var disappearingWithView = false
    /// A navigation controller a split view controller made to wrap a column's controller.
    var splitWrapper = false

    /// Set once anything adds to a safe area, so views skip the walk through their ancestors until then.
    static var extraSafeAreaInUse = false
}

struct _WeakScrollView {
    weak var view: UIScrollView?
}

extension UIViewController {
    /// The nearest ancestor (through parents, then the presenting controller) of a type.
    func _ancestor<T: UIViewController>(_ type: T.Type) -> T? {
        var p = parent
        while let current = p {
            if let match = current as? T { return match }
            p = current.parent
        }
        return nil
    }

    // MARK: Safe area

    /// What this controller adds to its view's safe area: `additionalSafeAreaInsets`, the bars of the
    /// navigation controller it's in (UIViewController+Navigation.swift) and its container's insets (a tab bar).
    var _extraSafeAreaInsets: UIEdgeInsets {
        let a = additionalSafeAreaInsets, b = _navigationState.barSafeAreaInsets
        let c = _containmentStorage?.containerSafeAreaInsets ?? .zero
        return UIEdgeInsets(top: a.top + b.top + c.top, left: a.left + b.left + c.left,
                            bottom: a.bottom + b.bottom + c.bottom, right: a.right + b.right + c.right)
    }

    /// Sets the insets a container adds to this child's safe area.
    func _setContainerSafeAreaInsets(_ insets: UIEdgeInsets) {
        guard insets != (_containmentStorage?.containerSafeAreaInsets ?? .zero) else { return }
        _containment.containerSafeAreaInsets = insets
        _extraSafeAreaDidChange()
    }

    /// Lays out the view's subtree again, so every view in it re-reads its safe area.
    func _extraSafeAreaDidChange() {
        if _extraSafeAreaInsets != .zero { _ViewControllerContainment.extraSafeAreaInUse = true }
        guard let view = viewIfLoaded else { return }
        func mark(_ v: UIView) {
            v.setNeedsLayout()
            for s in v.subviews { mark(s) }
        }
        mark(view)
        view.superview?.setNeedsLayout()
    }

    // MARK: Traits

    func _setOverrideTraits(_ collection: UITraitCollection?, forChild child: UIViewController) {
        guard child.parent === self || collection == nil else {
            Platforms.current?.log(.error, "UIKit: setOverrideTraitCollection(_:forChild:) needs a child of the view controller")
            return
        }
        // Clearing an override that isn't there changes nothing (containers clear them freely).
        if collection == nil, child._traitState?.childOverride == nil { return }
        // The child's traits resolve with it (UITraits.swift); the rest of the tree hears at the next frame.
        child._madeTraitState.childOverride = collection
        _TraitChanges.setNeedsUpdate()
        // The child's views hear about the change, as on iOS.
        if let view = child.viewIfLoaded, view.window != nil {
            func report(_ v: UIView) {
                v._reportTraits(v.traitCollection)
                for s in v.subviews { report(s) }
            }
            report(view)
            // Containers lay out by their size class (a split view controller collapses in a compact width).
            view.setNeedsLayout()
        }
    }

    // MARK: Showing

    /// iOS returns the nearest controller that overrides the action's method. Without the ObjC runtime that's
    /// known for UIKit's containers: navigation and split view controllers show, split view controllers show
    /// details. Anything else is looked up in the parents and presenters.
    func _targetViewController(forAction action: Selector, sender: Any?) -> UIViewController? {
        let show = action.name == "showViewController:sender:" || action.name == "show:sender:"
        let detail = action.name == "showDetailViewController:sender:"
        var current: UIViewController? = self
        while let vc = current {
            if show, vc is UINavigationController || vc is UISplitViewController { return vc }
            if detail, vc is UISplitViewController { return vc }
            if !show, !detail, vc.canPerformAction(action, withSender: sender) { return vc }
            // Showing stays within the presented hierarchy: a presented controller without a navigation
            // controller presents what it shows, rather than pushing it behind itself onto its presenter's stack.
            if (show || detail), vc.parent == nil { return nil }
            current = vc.parent ?? vc.presentingViewController
        }
        return nil
    }

    // MARK: Tab bar items

    func _defaultTabBarItem() -> UITabBarItem {
        if let item = _containmentStorage?.tabBarItem { return item }
        // A navigation controller shows its root's item until it's given its own, as on iOS (setting the root's
        // title or tab bar item changes the tab).
        if let nav = self as? UINavigationController, let root = nav.viewControllers.first { return root.tabBarItem }
        let item = UITabBarItem(title: title, image: nil, tag: 0)
        _containment.tabBarItem = item
        return item
    }

    func _tabBarItemDidChange() {
        tabBarController?._refreshTabBarItems()
    }

    // MARK: Split view collapsing

    /// UIViewController's default does nothing; a navigation controller pushes the secondary (or its stack).
    func _defaultCollapseSecondary(_ secondary: UIViewController) {
        guard let nav = self as? UINavigationController else { return }
        var added: [UIViewController]
        if let secondaryNav = secondary as? UINavigationController {
            added = secondaryNav.viewControllers
            secondaryNav.setViewControllers([], animated: false)
        } else {
            added = [secondary]
        }
        added.removeAll { vc in nav.viewControllers.contains { $0 === vc } }
        nav.setViewControllers(nav.viewControllers + added, animated: false)
    }

    /// UIViewController's default returns nil; a navigation controller pops its top controller and returns it.
    func _defaultSeparateSecondary() -> UIViewController? {
        guard let nav = self as? UINavigationController, nav.viewControllers.count > 1, let top = nav.viewControllers.last else { return nil }
        nav.setViewControllers(Array(nav.viewControllers.dropLast()), animated: false)
        return top
    }

    // MARK: Content scroll views

    func _setContentScrollView(_ scrollView: UIScrollView?, for edge: NSDirectionalRectEdge) {
        for single in [NSDirectionalRectEdge.top, .leading, .bottom, .trailing] where edge.contains(single) {
            _containment.contentScrollViews[single.rawValue] = scrollView.map { _WeakScrollView(view: $0) }
        }
        // The bars that follow it (a navigation bar's large title, a tab bar's scroll edge look) look again.
        parent?.viewIfLoaded?.setNeedsLayout()
    }

    /// The scroll view set for the edge, else the one iOS finds: the view itself, or a direct subview along
    /// that edge at least half the view's width (a narrow sidebar isn't the content). Containers answer for
    /// the child they show. The navigation bar and the tab bar follow only what this returns, so an
    /// override returning nil turns their scroll-edge tracking off.
    func _contentScrollView(for edge: NSDirectionalRectEdge) -> UIScrollView? {
        // Several edges ask for the first one set (`.top` before `.bottom`, as `setContentScrollView(_:)` sets both).
        for single in [NSDirectionalRectEdge.top, .leading, .bottom, .trailing] where edge.contains(single) {
            if let stored = _containmentStorage?.contentScrollViews[single.rawValue] { return stored.view }
        }
        if let nav = self as? UINavigationController { return nav.topViewController?.contentScrollView(for: edge) }
        guard let view = viewIfLoaded else { return nil }
        if let scrollView = view as? UIScrollView { return scrollView }
        for case let scrollView as UIScrollView in view.subviews where !scrollView.isHidden {
            let f = scrollView.frame
            if edge == .top || edge == .bottom, f.width < view.bounds.width / 2 { continue }
            switch edge {
            case .top: if f.minY <= 1 { return scrollView }
            case .bottom: if f.maxY >= view.bounds.height - 1 { return scrollView }
            default: return scrollView
            }
        }
        return nil
    }

    // MARK: Appearance as the view enters and leaves a window

    /// Whether this controller's appearance follows its view in and out of windows: it isn't in a transition,
    /// and it has no parent, or a visible parent that forwards appearance and isn't in one either.
    private var _appearanceFollowsView: Bool {
        guard _appearanceInProgress == nil else { return false }
        if let parent {
            return parent._isVisible && parent._appearanceInProgress == nil && parent.shouldAutomaticallyForwardAppearanceMethods
        }
        // Presented controllers and windows' roots get their calls from the presentation and the window.
        return presentingViewController == nil
    }

    /// The view is leaving its window (`UIView.willMove(toWindow:)`).
    func _viewWillMove(toWindow newWindow: UIWindow?) {
        guard newWindow == nil, _isVisible, _appearanceFollowsView, !(viewIfLoaded is UIWindow) else { return }
        guard viewIfLoaded?.window?.rootViewController !== self else { return }
        _containment.disappearingWithView = true
        _beginAppearance(false)
    }

    /// `transition(from:to:duration:options:animations:completion:)`: swaps two children's views in the
    /// first one's superview, with their appearance calls, while `animations` run.
    func _transition(from: UIViewController, to: UIViewController, duration: TimeInterval, options: UIView.AnimationOptions,
                     animations: (() -> Void)?, completion: ((Bool) -> Void)?) {
        precondition(from.parent === self && to.parent === self,
                     "Children view controllers \(from) and \(to) must have a common parent view controller")
        let container = from.view.superview ?? view!
        let onScreen = view.window != nil && _isVisible && shouldAutomaticallyForwardAppearanceMethods
        let animated = duration > 0
        if onScreen {
            from.beginAppearanceTransition(false, animated: animated)
            to.beginAppearanceTransition(true, animated: animated)
        }
        let finish: (Bool) -> Void = { finished in
            from.view.removeFromSuperview()
            if onScreen {
                from.endAppearanceTransition()
                to.endAppearanceTransition()
            }
            completion?(finished)
        }
        // Bits 20-22 pick a built-in transition (`.transitionCrossDissolve`, flips, curls); all cross-fade here.
        if (options.rawValue >> 20) & 0x7 != 0 {
            to.view.alpha = 0
            container.insertSubview(to.view, aboveSubview: from.view)
            UIView.animate(withDuration: duration, delay: 0, options: options, animations: {
                to.view.alpha = 1
                from.view.alpha = 0
                animations?()
            }, completion: { finished in
                from.view.alpha = 1
                finish(finished)
            })
        } else {
            container.insertSubview(to.view, aboveSubview: from.view)
            UIView.animate(withDuration: duration, delay: 0, options: options, animations: { animations?() }, completion: finish)
        }
    }

    /// The view entered or left a window (`UIView.didMoveToWindow()`).
    func _viewDidMoveToWindow() {
        if let storage = _containmentStorage, storage.disappearingWithView {
            storage.disappearingWithView = false
            _endAppearance()
            return
        }
        guard let window = viewIfLoaded?.window, !window.isHidden, !_isVisible, _appearanceFollowsView,
              window.rootViewController !== self else { return }
        _beginAppearance(true)
        _endAppearance()
    }
}

/// Hooks containers use to hear about their descendants.
@MainActor enum _ContainerHooks {
    /// Bars that change their look when the content scrolls to their edge (a tab bar's scroll edge appearance).
    nonisolated(unsafe) static var scrollEdgeObservers: [ObjectIdentifier: () -> Void] = [:]

    /// A scroll view's offset or content size changed.
    static func scrollViewDidChange(_ scrollView: UIScrollView) {
        guard !scrollEdgeObservers.isEmpty else { return }
        for observer in Array(scrollEdgeObservers.values) { observer() }
    }
}
