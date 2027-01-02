import Foundation
import QuartzCore
import Testing
@testable import UIKit

@MainActor private final class PausedNavigationDelegate: NSObject, UINavigationControllerDelegate, UIViewControllerAnimatedTransitioning {
    var pending: (any UIViewControllerContextTransitioning)?
    var outcomes: [Bool] = []

    func navigationController(_ navigationController: UINavigationController,
                              animationControllerFor operation: UINavigationController.Operation,
                              from fromVC: UIViewController, to toVC: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? {
        self
    }

    func transitionDuration(using context: (any UIViewControllerContextTransitioning)?) -> TimeInterval { 1 }
    func animateTransition(using context: any UIViewControllerContextTransitioning) { pending = context }
    func animationEnded(_ transitionCompleted: Bool) { outcomes.append(transitionCompleted) }
}

private struct UnknownArrangement: UIArrangementViewController.Arrangement {
    var defaultViewProperties: Int { 0 }
    mutating func setViewProperties(_ properties: Int, for placement: UIArrangementViewController.ViewPlacement) {}
}

extension SharedStateTests {
    @MainActor @Suite struct ContainerRecoveryViewEdgeTests {
        private func mount(_ controller: UIViewController, width: CGFloat = 390) -> UIWindow {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: 760))
            window.isHidden = false
            window.rootViewController = controller
            window.layoutIfNeeded()
            return window
        }

        @Test func cancellingAPushWhileANewerDestinationWaitsKeepsOnlyTheNewDestination() throws {
            let root = UIViewController()
            let first = UIViewController()
            let second = UIViewController()
            let navigation = UINavigationController(rootViewController: root)
            let window = mount(navigation)
            defer { window.isHidden = true }
            let animator = PausedNavigationDelegate()
            navigation.delegate = animator
            navigation.pushViewController(first, animated: true)
            let pending = try #require(animator.pending)
            #expect(pending.viewController(forKey: .from) === root)
            #expect(pending.viewController(forKey: .to) === first)
            navigation.pushViewController(second, animated: false)
            #expect(navigation.viewControllers == [root, first, second])
            pending.completeTransition(false)
            animator.pending = nil
            #expect(animator.outcomes == [false])
            #expect(navigation.viewControllers == [root, second])
            #expect(first.parent == nil && first.view.superview == nil)
            #expect(navigation.children == [root, second])
            #expect(second.view.window === window)
            #expect(navigation.navigationBar.topItem === second.navigationItem)
            #expect(navigation.navigationBar.backItem === root.navigationItem)
        }

        @Test func cancellingAPopAfterChangingTheStackRestoresTheOutgoingController() throws {
            let root = UIViewController(), detail = UIViewController(), intermediate = UIViewController()
            let navigation = UINavigationController(rootViewController: root)
            navigation.pushViewController(detail, animated: false)
            let window = mount(navigation)
            defer { window.isHidden = true }
            let animator = PausedNavigationDelegate()
            navigation.delegate = animator
            #expect(navigation.popViewController(animated: true) === detail)
            let pending = try #require(animator.pending)
            navigation.pushViewController(intermediate, animated: false)
            pending.completeTransition(false)
            animator.pending = nil
            #expect(navigation.viewControllers == [root, intermediate, detail])
            #expect(navigation.visibleViewController === detail && detail.view.window === window)
            #expect(detail.parent === navigation)
            #expect(navigation.navigationBar.backItem === intermediate.navigationItem)
            #expect(navigation.popViewController(animated: false) === detail)
            #expect(navigation.visibleViewController === intermediate && intermediate.view.window === window)
        }

        @Test func replacingTheBackButtonChangesWhetherAnEdgeSwipeMayBegin() throws {
            let root = UIViewController(), page = UIViewController()
            let navigation = UINavigationController(rootViewController: root)
            navigation.pushViewController(page, animated: false)
            let window = mount(navigation)
            defer { window.isHidden = true }
            let edge = try #require(navigation.interactivePopGestureRecognizer)
            let delegate = try #require(edge.delegate)
            #expect(delegate.gestureRecognizerShouldBegin(edge))
            let close = UIBarButtonItem(barButtonSystemItem: .close, target: nil, action: nil)
            page.navigationItem.leftBarButtonItem = close
            #expect(!delegate.gestureRecognizerShouldBegin(edge))
            page.navigationItem.leftItemsSupplementBackButton = true
            #expect(delegate.gestureRecognizerShouldBegin(edge))
            page.navigationItem.hidesBackButton = true
            #expect(!delegate.gestureRecognizerShouldBegin(edge))
        }

        @Test func nestedTabGroupsRestoreTheirDefaultAndReleaseDescendantsOnRemoval() throws {
            let books = UITab(title: "Books", image: nil, identifier: "books")
            let albums = UITab(title: "Albums", image: nil, identifier: "albums")
            let media = UITabGroup(title: "Media", image: nil, identifier: "media", children: [books, albums])
            let library = UITabGroup(title: "Library", image: nil, identifier: "library", children: [media])
            let settings = UITab(title: "Settings", image: nil, identifier: "settings")
            #expect(books.managingTabGroup === library)
            #expect(media.displayOrderIdentifiers == ["books", "albums"])
            media.defaultChildIdentifier = "albums"
            let tabs = UITabBarController(tabs: [library, settings])
            let window = mount(tabs)
            defer { window.isHidden = true }
            #expect(books.managingTabGroup === media)
            #expect(library.hasVisiblePlacement && !albums.hasVisiblePlacement)
            let nav = try #require(media.managingNavigationController)
            #expect(nav.topViewController === albums.viewController)
            media.selectedChild = books
            #expect(nav.topViewController === books.viewController)
            media.selectedChild = settings
            #expect(media.selectedChild === books)
            media.selectedChild = nil
            #expect(nav.topViewController === albums.viewController)
            tabs.setTabs([settings], animated: false)
            #expect(tabs.selectedTab === settings)
            #expect(library.tabBarController == nil && media.tabBarController == nil)
            #expect(books.tabBarController == nil && albums.tabBarController == nil)
            #expect(settings.hasVisiblePlacement && !library.hasVisiblePlacement)
        }

        @Test func opaqueBarsReserveSpaceUntilTheChildRequestsAnExtendedLayout() {
            let tabs = UITabBarController()
            let page = UIViewController()
            tabs.selectedViewController = page
            #expect(tabs.selectedViewController == nil)
            tabs.viewControllers = [page]
            tabs.tabBar.isTranslucent = false
            page.edgesForExtendedLayout = .all
            page.extendedLayoutIncludesOpaqueBars = false
            let window = mount(tabs)
            defer { window.isHidden = true }
            tabs.view.setNeedsLayout()
            tabs.view.layoutIfNeeded()
            #expect(page.view.frame.maxY == tabs.tabBar.frame.minY)
            #expect(page.view.frame.height < tabs.view.bounds.height)
            page.extendedLayoutIncludesOpaqueBars = true
            tabs.view.setNeedsLayout()
            tabs.view.layoutIfNeeded()
            #expect(page.view.frame == tabs.view.bounds)
            #expect(page.view.safeAreaInsets.bottom > 0)
            tabs.setViewControllers([], animated: false)
            #expect(page.parent == nil && page.view.window == nil)
            #expect(tabs.selectedIndex == NSNotFound)
        }

        @Test func intrinsicSplitLimitsPassTheExtraSpaceToTheOtherPane() {
            let panels = UIArrangementViewController()
            let sidebar = UIViewController()
            let content = UIViewController()
            sidebar.preferredContentSize = CGSize(width: 180, height: 120)
            panels.setViewController(sidebar, for: .primary)
            panels.setViewController(content, for: .secondary)
            panels.updateArrangement(UnknownArrangement())
            let window = mount(panels, width: 800)
            defer { window.isHidden = true }
            #expect(sidebar.view.frame.width == 400 && content.view.frame.width == 400)
            var split = UISplitArrangement().axes(.horizontal)
            var bounds = split.defaultViewProperties
            bounds.width.minimum = .intrinsic
            bounds.width.maximum = .intrinsic
            split.setViewProperties(bounds, for: .primary)
            panels.updateArrangement(split, animated: true)
            #expect(sidebar.view.frame.width == 180)
            #expect(content.view.frame.minX == 180 && content.view.frame.width == 620)
            let end = CACurrentMediaTime() + 1
            CALayer._advanceAnimations(to: end)
            CATransaction._runCompletions()
            panels.setViewController(nil, for: .primary, animated: false)
            #expect(sidebar.parent == nil && sidebar.view.window == nil)
            #expect(content.view.frame == panels.view.bounds)
        }
    }
}
