import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct AdaptiveSceneFallbackTests {
        private func mount(_ root: UIViewController, compact: Bool) -> UIWindow {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: compact ? 400 : 1200, height: 750))
            root.traitOverrides.horizontalSizeClass = compact ? .compact : .regular
            window.isHidden = false
            window.rootViewController = root
            window.layoutIfNeeded()
            return window
        }

        private func expand(_ split: UISplitViewController, in window: UIWindow) {
            split.traitOverrides.horizontalSizeClass = .regular
            split.preferredSplitBehavior = .tile
            _TraitChanges.updateAll(fallback: nil)
            split.view.setNeedsLayout()
            window.layoutIfNeeded()
        }

        @Test func emptyAndSingleColumnSplitsDoNotManufactureADetailController() {
            let split = UISplitViewController()
            split.preferredPrimaryColumnWidthFraction = 0.25
            #expect(split.primaryColumnWidth == UIScreen.main.bounds.width / 4)
            let screen = UIScreen.main.bounds
            let expected: UISplitViewController.DisplayMode = screen.width >= screen.height ? .oneBesideSecondary : .secondaryOnly
            #expect(split.displayMode == expected && !split.isViewLoaded)
            let window = mount(split, compact: true)
            defer { window.isHidden = true; window.rootViewController = nil }
            #expect(split.isCollapsed && split.childForStatusBarStyle == nil)
            let folder = UIViewController()
            split.viewControllers = [folder]
            window.layoutIfNeeded()
            #expect(split.childForStatusBarStyle === folder)
            #expect(folder.view.window === window)
            expand(split, in: window)
            #expect(!split.isCollapsed && split.viewControllers == [folder])
            #expect(split.viewController(for: .secondary) == nil)
        }

        @Test func aTripleSplitMovesItsLastAvailableColumnIntoAnEmptyPrimaryStack() {
            for withMiddle in [false, true] {
                let split = UISplitViewController(style: .tripleColumn)
                let primary = UINavigationController()
                let middle = UINavigationController(rootViewController: UIViewController())
                let original = middle.viewControllers
                split.setViewController(primary, for: .primary)
                if withMiddle { split.setViewController(middle, for: .supplementary) }
                let window = mount(split, compact: true)
                defer { window.isHidden = true; window.rootViewController = nil }
                #expect(split.isCollapsed && split.childForStatusBarStyle === primary)
                #expect(primary.viewControllers == (withMiddle ? original : []))
                if withMiddle { #expect(middle.viewControllers.isEmpty) }
                expand(split, in: window)
                #expect(!split.isCollapsed && primary.viewControllers.isEmpty)
                #expect(middle.viewControllers == original)
                #expect(split.viewController(for: .secondary) == nil)
            }
        }

        @Test func restoringTheSidebarFromFullscreenUsesTheDefaultTripleLayout() throws {
            let split = UISplitViewController(style: .tripleColumn)
            split.preferredDisplayMode = .twoBesideSecondary
            split.showsSecondaryOnlyButton = true
            let detail = UIViewController()
            split.viewControllers = [UIViewController(), detail]
            split.setViewController(UIViewController(), for: .supplementary)
            let window = mount(split, compact: false)
            defer { window.isHidden = true; window.rootViewController = nil }
            let fullScreen = try #require(detail.navigationItem.leftBarButtonItems?.first)
            #expect(fullScreen.accessibilityLabel == "Full Screen")
            let pan = try #require(split.view.gestureRecognizers?.compactMap { $0 as? UIPanGestureRecognizer }.first)
            #expect(!split._edgePanShouldBegin(pan))
            split.preferredDisplayMode = .secondaryOnly
            window.layoutIfNeeded()
            #expect(!split.isShowing(.primary) && !split.isShowing(.supplementary))
            UIView.performWithoutAnimation { fullScreen.primaryAction?._perform(sender: fullScreen) }
            #expect(split.displayMode == .twoBesideSecondary)
            #expect(split.isShowing(.primary) && split.isShowing(.supplementary))
            #expect(!split._edgePanShouldBegin(pan))
        }

        private final class Spine: NSObject, UIPageViewControllerDelegate {
            var seen: [UIInterfaceOrientation] = []
            func pageViewController(_ pageViewController: UIPageViewController,
                                    spineLocationFor orientation: UIInterfaceOrientation) -> UIPageViewController.SpineLocation {
                seen.append(orientation)
                return .mid
            }
        }

        @Test func pageOptionsAffectTheViewportButDoNotStretchThePage() throws {
            let book = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .horizontal)
            let spine = Spine()
            book.delegate = spine
            let screen = UIScreen.main.bounds
            #expect(book.spineLocation == .mid && !book.isViewLoaded)
            #expect(spine.seen == [screen.width > screen.height ? .landscapeRight : .portrait])
            let options: [(Any, CGFloat)] = [(Double(8), 8), (Int(13), 13), (Float(4), 4), ("invalid", 0)]
            for (option, expected) in options {
                let pager = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal,
                                                 options: [.interPageSpacing: option])
                let window = mount(pager, compact: true)
                defer { window.isHidden = true; window.rootViewController = nil }
                #expect(pager._appearanceChildren.isEmpty)
                let page = UIViewController()
                pager.setViewControllers([page], direction: .forward, animated: false)
                window.layoutIfNeeded()
                let viewport = try #require(page.view.superview as? UIScrollView)
                #expect(viewport.bounds.width == pager.view.bounds.width + expected)
                #expect(page.view.bounds.width == pager.view.bounds.width)
                #expect(pager._appearanceChildren == [page])
                let dots = try #require(pager.view.subviews.compactMap { $0 as? _PageDotsView }.first)
                dots.numberOfPages = 3
                dots.currentPage = 1
                dots.traitCollectionDidChange(UITraitCollection(userInterfaceStyle: .dark))
                #expect(dots.accessibilityValue == "Page 2 of 3" && dots.subviews.count == 3)
            }
        }

        @Test func replacingADetachedChildUsesTheParentViewAndForwardsCompletion() async {
            let parent = UIViewController()
            #expect(parent.automaticallyAdjustsScrollViewInsets)
            let dark = UITraitCollection(userInterfaceStyle: .dark)
            dark.performAsCurrent {
                #expect(parent.contentUnavailableConfigurationState.traitCollection.userInterfaceStyle == .dark)
            }
            #expect(!parent.isViewLoaded)
            let first = UIViewController(), second = UIViewController()
            parent.addChild(first)
            parent.addChild(second)
            let window = mount(parent, compact: true)
            defer { window.isHidden = true; window.rootViewController = nil }
            let constraint = parent.topLayoutGuide.heightAnchor.constraint(equalToConstant: 12)
            #expect(constraint.constant == 12 && !constraint.isActive)
            var events: [String] = []
            let completed = await withCheckedContinuation { continuation in
                parent.transition(from: first, to: second, duration: 0, options: [], animations: {
                    events.append("attach")
                    second.view.frame = parent.view.bounds
                }) { finished in
                    events.append("complete")
                    continuation.resume(returning: finished)
                }
                #expect(events == ["attach"])
            }
            #expect(completed)
            #expect(events == ["attach", "complete"])
            #expect(second.view.superview === parent.view && second.view.window === window)
            #expect(second.view.frame == parent.view.bounds && first.view.superview == nil)
        }
    }
}

extension SharedStateTests.AdaptiveSceneFallbackTests {
    private final class GestureStrip: UIScrollView, UIGestureRecognizerDelegate {
        let external = UITapGestureRecognizer()
        var callbacks: [String] = []

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            callbacks.append("touch")
            return touch.view === self
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            callbacks.append("together")
            return other === external
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
            callbacks.append("require")
            return other === external
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            callbacks.append("defer")
            return other !== external
        }
    }

    @Test func scrollViewForwardsExternalGestureQuestionsButKeepsItsPinchIndependent() throws {
        let strip = GestureStrip(frame: CGRect(x: 0, y: 0, width: 200, height: 90))
        strip.maximumZoomScale = 2
        strip.addGestureRecognizer(strip.external)
        let pan = strip.panGestureRecognizer
        let pinch = try #require(strip.pinchGestureRecognizer)
        let delegate = try #require(pan.delegate)
        strip.callbacks = []
        #expect(delegate.gestureRecognizer(pan, shouldRecognizeSimultaneouslyWith: pinch))
        #expect(strip.callbacks.isEmpty)
        let touch = UITouch()
        touch.view = strip
        #expect(pan._shouldReceive(touch))
        #expect(delegate.gestureRecognizer(pan, shouldRecognizeSimultaneouslyWith: strip.external))
        #expect(delegate.gestureRecognizer(pan, shouldRequireFailureOf: strip.external))
        #expect(!delegate.gestureRecognizer(pan, shouldBeRequiredToFailBy: strip.external))
        #expect(strip.callbacks == ["touch", "together", "require", "defer"])
        strip.alwaysBounceHorizontal = true
        #expect(strip._movesX)
        strip.bouncesHorizontally = false
        #expect(!strip._movesX && strip.bounces)
        strip.bouncesVertically = false
        #expect(!strip.bounces)
        strip.contentSize = CGSize(width: 420, height: 90)
        #expect(strip._movesX)
        strip.isScrollEnabled = false
        #expect(!strip._movesX && !pan.isEnabled)
    }
}
