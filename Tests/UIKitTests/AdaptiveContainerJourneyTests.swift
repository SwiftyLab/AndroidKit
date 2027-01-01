import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
@MainActor @Suite struct AdaptiveContainerJourneyTests {
    private func mount(_ root: UIViewController, wide: Bool = false) -> UIWindow {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: wide ? 1200 : 400, height: 800))
        root.traitOverrides.horizontalSizeClass = wide ? .regular : .compact
        window.isHidden = false
        window.rootViewController = root
        window.layoutIfNeeded()
        return window
    }

    @Test func changingTheSplitBehaviorRepositionsTheColumnsAndMovesTheDisplayButton() throws {
        let split = UISplitViewController(style: .tripleColumn)
        let folders = UIViewController(), list = UIViewController(), document = UIViewController()
        split.viewControllers = [folders, document]
        split.setViewController(list, for: .supplementary)
        split.preferredPrimaryColumnWidthFraction = 0.25
        split.maximumPrimaryColumnWidth = 280
        split.preferredSupplementaryColumnWidth = 200
        split.minimumSupplementaryColumnWidth = 240
        split.preferredDisplayMode = .twoBesideSecondary
        split.showsSecondaryOnlyButton = true
        let window = mount(split, wide: true)
        defer { window.isHidden = true }
        let detail = try #require(document.navigationController)
        #expect(split.style == .tripleColumn && split.viewControllers.count == 3)
        #expect(split.primaryColumnWidth == 280 && split.supplementaryColumnWidth == 240)
        #expect(detail.view.frame.minX >= 520 && detail.view.frame.maxX == 1200)
        #expect(folders.navigationItem.leftBarButtonItem === split.displayModeButtonItem)
        #expect(split.childForStatusBarStyle === detail && split.childForStatusBarHidden === detail)
        split.preferredSplitBehavior = .displace
        window.layoutIfNeeded()
        #expect(split.displayMode == .twoDisplaceSecondary && detail.view.frame.width == 1200)
        #expect(detail.view.frame.minX >= 520)
        split.preferredSplitBehavior = .overlay
        window.layoutIfNeeded()
        #expect(split.displayMode == .twoOverSecondary && detail.view.frame == window.bounds)
        let fullScreen = try #require(document.navigationItem.leftBarButtonItem)
        fullScreen.primaryAction?._perform(sender: fullScreen)
        #expect(split.displayMode == .secondaryOnly && !split.isShowing(.primary))
        #expect(document.navigationItem.leftBarButtonItem === split.displayModeButtonItem)
        let toggle = split.displayModeButtonItem
        toggle.primaryAction?._perform(sender: toggle)
        #expect(split.displayMode == .oneOverSecondary && split.isShowing(.supplementary))
        #expect(list.navigationItem.leftBarButtonItem === toggle)
        toggle.primaryAction?._perform(sender: toggle)
        #expect(split.displayMode == .twoOverSecondary && split.isShowing(.primary))
        let replacement = UIViewController()
        split.showDetailViewController(replacement, sender: list)
        #expect(split.displayMode == .secondaryOnly && split.viewController(for: .secondary) === replacement)
        #expect(document.parent == nil && replacement.navigationController === detail)
        split.setViewController(nil, for: .supplementary)
        #expect(split.viewControllers.count == 2 && split.viewController(for: .supplementary) == nil)
    }

    @Test func splitDelegateCanHandleAShowAndChooseTheButtonsDestination() {
        final class Delegate: UISplitViewControllerDelegate {
            var handled: [UIViewController] = []
            func splitViewController(_ splitViewController: UISplitViewController, show vc: UIViewController, sender: Any?) -> Bool {
                guard sender != nil else { return false }
                handled.append(vc)
                return true
            }
            func targetDisplayModeForAction(in svc: UISplitViewController) -> UISplitViewController.DisplayMode { .secondaryOnly }
        }
        let delegate = Delegate()
        let split = UISplitViewController(style: .doubleColumn)
        split.delegate = delegate
        let root = UIViewController(), item = UIViewController()
        let nav = UINavigationController(rootViewController: root)
        split.viewControllers = [nav, UIViewController()]
        let window = mount(split, wide: true)
        defer { window.isHidden = true }
        split.show(item, sender: root)
        #expect(delegate.handled == [item] && nav.topViewController === root)
        split.show(item, sender: nil)
        #expect(nav.topViewController === item)
        let button = split.displayModeButtonItem
        button.primaryAction?._perform(sender: button)
        #expect(split.displayMode == .secondaryOnly)
        split.delegate = nil
        button.primaryAction?._perform(sender: button)
        #expect(split.isShowing(.primary))
        button.primaryAction?._perform(sender: button)
        #expect(!split.isShowing(.primary))
    }

    @Test func collapsedDetailStackIsTransferredThenReplacedAsAUnit() {
        let split = UISplitViewController(style: .doubleColumn)
        let root = UIViewController()
        let primary = UINavigationController(rootViewController: root)
        split.viewControllers = [primary, UIViewController()]
        let window = mount(split)
        defer { window.isHidden = true }
        #expect(split.isCollapsed && split.isShowing(.secondary))
        let detail = UINavigationController()
        let overview = UIViewController(), editor = UIViewController()
        detail.viewControllers = [overview, editor]
        split.showDetailViewController(detail, sender: root)
        #expect(detail.viewControllers.isEmpty && primary.viewControllers == [root, overview, editor])
        #expect(editor.navigationController === primary && split.isShowing(.secondary))
        let next = UIViewController()
        split.setViewController(next, for: .secondary)
        #expect(primary.viewControllers == [root, next] && overview.parent == nil && editor.parent == nil)
        split.hide(.secondary)
        #expect(primary.topViewController === root && split.isShowing(.primary))
    }

    @Test func classicSplitExpandsWithTheControllersChosenByItsDelegate() {
        final class Delegate: UISplitViewControllerDelegate {
            let inbox = UIViewController()
            let preview = UIViewController()
            func splitViewController(_ splitViewController: UISplitViewController, collapseSecondary secondaryViewController: UIViewController,
                                     onto primaryViewController: UIViewController) -> Bool { true }
            func primaryViewController(forExpanding splitViewController: UISplitViewController) -> UIViewController? { inbox }
            func splitViewController(_ splitViewController: UISplitViewController, separateSecondaryFrom primaryViewController: UIViewController) -> UIViewController? {
                primaryViewController === inbox ? preview : nil
            }
            func splitViewController(_ svc: UISplitViewController,
                                     displayModeForExpandingToProposedDisplayMode proposedDisplayMode: UISplitViewController.DisplayMode) -> UISplitViewController.DisplayMode {
                .oneBesideSecondary
            }
        }
        let split = UISplitViewController()
        let delegate = Delegate()
        split.delegate = delegate
        let first = UIViewController(), second = UIViewController()
        split.setViewController(first, for: .primary)
        split.setViewController(second, for: .secondary)
        let window = mount(split)
        defer { window.isHidden = true }
        #expect(split.isCollapsed && split.viewController(for: .primary) === first)
        split.traitOverrides.horizontalSizeClass = .regular
        split.preferredSplitBehavior = .tile
        _TraitChanges.updateAll(fallback: nil)
        split.view.setNeedsLayout()
        window.layoutIfNeeded()
        #expect(!split.isCollapsed && split.viewControllers == [delegate.inbox, delegate.preview])
        #expect(first.parent == nil && split.viewController(for: .secondary) === delegate.preview)
        split.showDetailViewController(second, sender: nil)
        #expect(split.viewController(for: .secondary) === second && second.parent === split)
    }

    @MainActor private final class Book: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        let pages = [UIViewController(), UIViewController(), UIViewController()]
        var turns: [Bool] = []
        func pageViewController(_ pageViewController: UIPageViewController, viewControllerBefore page: UIViewController) -> UIViewController? {
            guard let index = pages.firstIndex(of: page), index > 0 else { return nil }
            return pages[index - 1]
        }
        func pageViewController(_ pageViewController: UIPageViewController, viewControllerAfter page: UIViewController) -> UIViewController? {
            guard let index = pages.firstIndex(of: page), index + 1 < pages.count else { return nil }
            return pages[index + 1]
        }
        func pageViewController(_ pageViewController: UIPageViewController, spineLocationFor orientation: UIInterfaceOrientation) -> UIPageViewController.SpineLocation {
            orientation == .landscapeRight ? .mid : .min
        }
        func pageViewController(_ pageViewController: UIPageViewController, didFinishAnimating finished: Bool,
                                previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
            turns.append(finished && completed)
        }
        func presentationCount(for pageViewController: UIPageViewController) -> Int { pages.count }
        func presentationIndex(for pageViewController: UIPageViewController) -> Int { 0 }
    }

    @Test func edgeTapAndAdjustablePageControlDriveTheSameDataSource() throws {
        let book = Book()
        let pager = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .horizontal)
        pager.delegate = book
        pager.dataSource = book
        pager.setViewControllers([book.pages[0]], direction: .forward, animated: false)
        let window = mount(pager, wide: true)
        defer { window.isHidden = true }
        #expect(pager.spineLocation == .mid)
        let scroll = try #require(pager.view.subviews.compactMap { $0 as? UIScrollView }.first)
        let driver = ScrollTouchDriver(window: window)
        driver.tap(CGPoint(x: 1150, y: 380))
        driver.runFrames(scroll)
        #expect(pager.viewControllers?.first === book.pages[1] && book.turns == [true])
        let option = UIPageViewController.SpineLocation.max
        let reverse = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .vertical, options: [.spineLocation: option])
        reverse.delegate = book
        #expect(reverse.spineLocation == .max)

        let reader = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
        reader.dataSource = book
        reader.delegate = book
        reader.setViewControllers([UIViewController()], direction: .forward, animated: false)
        window.rootViewController = reader
        let secondBook = Book()
        reader.dataSource = secondBook
        reader.delegate = secondBook
        reader.setViewControllers([secondBook.pages[0]], direction: .forward, animated: false)
        window.layoutIfNeeded()
        let dots = try #require(reader.view.subviews.compactMap { $0 as? _PageDotsView }.first)
        let pages = try #require(reader.view.subviews.compactMap { $0 as? UIScrollView }.first)
        dots.accessibilityIncrement()
        driver.runFrames(pages)
        #expect(reader.viewControllers?.first === secondBook.pages[1])
        dots.accessibilityDecrement()
        driver.runFrames(pages)
        #expect(reader.viewControllers?.first === secondBook.pages[0] && secondBook.turns == [true, true])
    }

    @Test func replacingAPageWhileItTurnsCompletesBothRequestsInOrder() {
        let pager = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .vertical)
        let first = UIViewController(), second = UIViewController(), last = UIViewController()
        pager.setViewControllers([first], direction: .forward, animated: false)
        let window = mount(pager)
        defer { window.isHidden = true }
        var results: [Bool] = []
        // lint-allow: removed: an empty list ends the app, as on iOS (MisuseMatchesIOSTests checks it)
        pager.setViewControllers([first], direction: .forward, animated: true) { results.append($0) }
        pager.setViewControllers([second], direction: .forward, animated: true) { results.append($0) }
        pager.setViewControllers([last], direction: .forward, animated: false) { results.append($0) }
        #expect(results == [true, true, true])
        #expect(pager.viewControllers == [last] && last.view.window === window)
        #expect(first.parent == nil && second.parent == nil)
    }
}
}
