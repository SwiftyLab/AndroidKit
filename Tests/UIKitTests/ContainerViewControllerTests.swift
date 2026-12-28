import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

/// Records a view controller's appearance calls, with a shared log for ordering across controllers.
@MainActor private class Logged: UIViewController {
    let name: String
    let log: Log
    init(_ name: String, _ log: Log) {
        self.name = name
        self.log = log
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func viewWillAppear(_ animated: Bool) { log.append("\(name).willAppear") }
    override func viewDidAppear(_ animated: Bool) { log.append("\(name).didAppear") }
    override func viewWillDisappear(_ animated: Bool) { log.append("\(name).willDisappear") }
    override func viewDidDisappear(_ animated: Bool) { log.append("\(name).didDisappear") }
    override func willMove(toParent parent: UIViewController?) { log.append("\(name).willMove(\(parent == nil ? "nil" : "parent"))") }
    override func didMove(toParent parent: UIViewController?) { log.append("\(name).didMove(\(parent == nil ? "nil" : "parent"))") }
}

@MainActor private final class Log {
    var entries: [String] = []
    func append(_ s: String) { entries.append(s) }
    func take() -> [String] { defer { entries = [] }; return entries }
}

@MainActor private final class ManualForwarding: UIViewController {
    override var shouldAutomaticallyForwardAppearanceMethods: Bool { false }
}

@MainActor private final class SizeWatcher: UIViewController {
    var changes = 0
    override func preferredContentSizeDidChange(forChildContentContainer container: any UIContentContainer) { changes += 1 }
}

/// A parent that gives its only child a regular width, standing in for a tablet.
@MainActor private final class Wide: UIViewController {
    let child: UIViewController
    init(_ child: UIViewController, sizeClass: UIUserInterfaceSizeClass = .regular) {
        self.child = child
        super.init(nibName: nil, bundle: nil)
        addChild(child)
        setOverrideTraitCollection(UITraitCollection(horizontalSizeClass: sizeClass), forChild: child)
        child.didMove(toParent: self)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        child.view.frame = view.bounds
        child.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(child.view)
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct ContainerViewControllerTests {
    private func window(width: CGFloat = 400, height: CGFloat = 800) -> UIWindow {
        useTestFonts()
        let w = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: height))
        w.isHidden = false
        return w
    }

    // MARK: Containment

    @Test func transitionSwapsChildViews() async throws {
        let w = window(), log = Log()
        let parent = UIViewController()
        w.rootViewController = parent
        let a = Logged("a", log), b = Logged("b", log)
        for child in [a, b] { parent.addChild(child); child.didMove(toParent: parent) }
        parent.view.addSubview(a.view)
        _ = log.take()
        var finished: Bool?
        parent.transition(from: a, to: b, duration: 0, options: .transitionCrossDissolve, animations: nil) { finished = $0 }
        #expect(b.view.superview === parent.view && log.entries == ["a.willDisappear", "b.willAppear"])
        try await Task.sleep(for: .milliseconds(50))
        #expect(finished == true)
        #expect(a.view.superview == nil && b.view.superview === parent.view)
        #expect(a.view.alpha == 1 && b.view.alpha == 1)
        #expect(log.take() == ["a.willDisappear", "b.willAppear", "a.didDisappear", "b.didAppear"])
        w.isHidden = true
    }

    @Test func addingAChildToAVisibleParentMakesItAppear() {
        let w = window(), log = Log()
        let parent = UIViewController()
        w.rootViewController = parent
        let child = Logged("child", log)
        parent.addChild(child)
        parent.view.addSubview(child.view)
        child.didMove(toParent: parent)
        #expect(log.take() == ["child.willMove(parent)", "child.willAppear", "child.didAppear", "child.didMove(parent)"])
        child.willMove(toParent: nil)
        child.view.removeFromSuperview()
        child.removeFromParent()
        #expect(log.take() == ["child.willMove(nil)", "child.willDisappear", "child.didDisappear", "child.didMove(nil)"])
        w.isHidden = true
    }

    @Test func childrenOfAHiddenParentAppearWithIt() {
        let w = window(), log = Log()
        let parent = Logged("parent", log)
        let child = Logged("child", log)
        parent.addChild(child)
        parent.view.addSubview(child.view)
        child.didMove(toParent: parent)
        _ = log.take()
        w.rootViewController = parent
        #expect(log.take() == ["parent.willAppear", "child.willAppear", "parent.didAppear", "child.didAppear"])
        w.isHidden = true
        #expect(log.take() == ["parent.willDisappear", "child.willDisappear", "parent.didDisappear", "child.didDisappear"])
    }

    @Test func manualForwardingUsesAppearanceTransitions() {
        let w = window(), log = Log()
        let parent = ManualForwarding()
        let child = Logged("child", log)
        parent.addChild(child)
        parent.view.addSubview(child.view)
        child.didMove(toParent: parent)
        w.rootViewController = parent
        #expect(log.entries.filter { $0.contains("ppear") }.isEmpty)
        child.beginAppearanceTransition(true, animated: false)
        child.endAppearanceTransition()
        #expect(log.take().filter { $0.contains("ppear") } == ["child.willAppear", "child.didAppear"])
        w.isHidden = true
    }

    @Test func additionalSafeAreaInsetsReachSubviews() {
        let w = window()
        let vc = UIViewController()
        w.rootViewController = vc
        let inner = UIView(frame: vc.view.bounds)
        vc.view.addSubview(inner)
        vc.additionalSafeAreaInsets = UIEdgeInsets(top: 10, left: 0, bottom: 20, right: 0)
        w.layoutIfNeeded()
        #expect(vc.view.safeAreaInsets == UIEdgeInsets(top: 10, left: 0, bottom: 20, right: 0))
        #expect(inner.safeAreaInsets == UIEdgeInsets(top: 10, left: 0, bottom: 20, right: 0))
        inner.frame = CGRect(x: 0, y: 5, width: 400, height: 780)
        #expect(inner.safeAreaInsets == UIEdgeInsets(top: 5, left: 0, bottom: 5, right: 0))
        vc.additionalSafeAreaInsets = .zero
        #expect(vc.view.safeAreaInsets == .zero)
        w.isHidden = true
    }

    @Test func overrideTraitsReachTheChild() {
        let w = window()
        let child = UIViewController()
        let wide = Wide(child)
        w.rootViewController = wide
        w.layoutIfNeeded()
        #expect(wide.traitCollection.horizontalSizeClass == .compact)
        #expect(child.traitCollection.horizontalSizeClass == .regular)
        #expect(wide.overrideTraitCollection(forChild: child)?.horizontalSizeClass == .regular)
        let sub = UIView()
        child.view.addSubview(sub)
        #expect(sub.traitCollection.horizontalSizeClass == .regular)
        w.isHidden = true
    }

    @Test func preferredContentSizeTellsTheParent() {
        let parent = SizeWatcher(), child = UIViewController()
        parent.addChild(child)
        child.preferredContentSize = CGSize(width: 100, height: 200)
        #expect(parent.changes == 1)
        child.preferredContentSize = CGSize(width: 100, height: 200)
        #expect(parent.changes == 1)
    }

    @Test func showTargetsTheNearestContainer() {
        let w = window()
        let root = UIViewController()
        let nav = UINavigationController(rootViewController: root)
        w.rootViewController = nav
        #expect(root.targetViewController(forAction: "showViewController:sender:", sender: nil) === nav)
        #expect(root.targetViewController(forAction: "showDetailViewController:sender:", sender: nil) == nil)
        let next = UIViewController()
        root.show(next, sender: nil)
        #expect(nav.topViewController === next)
        let detail = UIViewController()
        next.showDetailViewController(detail, sender: nil)
        #expect(nav.topViewController === detail)
        w.isHidden = true
    }

    // MARK: Tab bar controller

    private func tabs(_ log: Log, count: Int = 3) -> [Logged] {
        (0..<count).map { i in
            let vc = Logged("tab\(i)", log)
            vc.tabBarItem = UITabBarItem(title: "Tab \(i)", image: nil, tag: i)
            return vc
        }
    }

    @Test func tabBarControllerShowsTheSelectedTab() {
        let w = window(), log = Log()
        let tbc = UITabBarController()
        let vcs = tabs(log)
        tbc.viewControllers = vcs
        w.rootViewController = tbc
        w.layoutIfNeeded()
        #expect(tbc.selectedIndex == 0)
        #expect(tbc.selectedViewController === vcs[0])
        #expect(tbc.tabBar.items?.map(\.title) == ["Tab 0", "Tab 1", "Tab 2"])
        #expect(tbc.tabBar.selectedItem === vcs[0].tabBarItem)
        #expect(vcs[0].view.superview === tbc.view)
        #expect(vcs[1].viewIfLoaded?.superview == nil)
        // The bar sits along the bottom, 49 points tall; the tab's view covers the window and has the bar in
        // its safe area.
        #expect(tbc.tabBar.frame == CGRect(x: 0, y: 751, width: 400, height: 49))
        #expect(vcs[0].view.frame == w.bounds)
        #expect(vcs[0].view.safeAreaInsets.bottom == 49)
        #expect(log.take().filter { $0.contains("ppear") } == ["tab0.willAppear", "tab0.didAppear"])

        tbc.selectedIndex = 2
        w.layoutIfNeeded()
        #expect(tbc.selectedViewController === vcs[2])
        #expect(tbc.tabBar.selectedItem === vcs[2].tabBarItem)
        #expect(vcs[0].viewIfLoaded?.superview == nil)
        #expect(log.take().filter { $0.contains("ppear") }
                == ["tab0.willDisappear", "tab2.willAppear", "tab0.didDisappear", "tab2.didAppear"])
        #expect(vcs[0].view.safeAreaInsets.bottom == 0)
        #expect(vcs.allSatisfy { $0.tabBarController === tbc })
        w.isHidden = true
    }

    @Test func tappingATabAsksAndTellsTheDelegate() {
        final class Delegate: NSObject, UITabBarControllerDelegate {
            var calls: [String] = []
            var allow = true
            func tabBarController(_ tabBarController: UITabBarController, shouldSelect viewController: UIViewController) -> Bool {
                calls.append("should \(viewController.tabBarItem.tag)")
                return allow
            }
            func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
                calls.append("did \(viewController.tabBarItem.tag)")
            }
        }
        let w = window(), log = Log()
        let tbc = UITabBarController()
        let delegate = Delegate()
        tbc.delegate = delegate
        tbc.viewControllers = tabs(log)
        w.rootViewController = tbc
        w.layoutIfNeeded()
        let driver = ScrollTouchDriver(window: w)
        // The middle tab's button.
        driver.tap(CGPoint(x: 200, y: 770))
        #expect(delegate.calls == ["should 1", "did 1"])
        #expect(tbc.selectedIndex == 1)
        delegate.calls = []
        delegate.allow = false
        driver.tap(CGPoint(x: 350, y: 770))
        #expect(delegate.calls == ["should 2"])
        #expect(tbc.selectedIndex == 1)
        #expect(tbc.tabBar.selectedItem?.tag == 1)
        w.isHidden = true
    }

    @Test func moreThanFiveTabsAddMore() {
        let w = window(), log = Log()
        let tbc = UITabBarController()
        let vcs = tabs(log, count: 7)
        tbc.viewControllers = vcs
        w.rootViewController = tbc
        w.layoutIfNeeded()
        #expect(tbc.tabBar.items?.count == 5)
        #expect(tbc.tabBar.items?.last?.title == "More")
        tbc.selectedIndex = 5
        w.layoutIfNeeded()
        #expect(tbc.selectedViewController === vcs[5])
        #expect(tbc.selectedIndex == 5)
        #expect(tbc.moreNavigationController.topViewController === vcs[5])
        #expect(tbc.moreNavigationController.view.superview === tbc.view)
        #expect(tbc.tabBar.selectedItem === tbc.tabBar.items?.last)
        tbc.selectedViewController = tbc.moreNavigationController
        #expect(tbc.selectedIndex == NSNotFound)
        #expect(tbc.moreNavigationController.viewControllers.count == 1)
        w.isHidden = true
    }

    @Test func titlesAndBadgesReachTheBar() {
        let w = window()
        let tbc = UITabBarController()
        let a = UIViewController(), b = UIViewController()
        a.title = "First"
        b.tabBarItem = UITabBarItem(tabBarSystemItem: .favorites, tag: 7)
        tbc.viewControllers = [UINavigationController(rootViewController: a), b]
        w.rootViewController = tbc
        w.layoutIfNeeded()
        #expect(tbc.tabBar.items?.map(\.title) == ["First", "Favorites"])
        #expect(tbc.tabBar.items?[1].image != nil)
        a.title = "Renamed"
        #expect(tbc.tabBar.items?[0].title == "Renamed")
        b.tabBarItem.badgeValue = "3"
        b.tabBarItem.title = "Can't change"
        #expect(b.tabBarItem.title == "Favorites")
        let button = tbc.tabBar.subviews.compactMap { $0 as? _TabBarButton }[1]
        #expect(button.accessibilityValue == "3")
        #expect(button.accessibilityLabel == "Favorites")
        #expect(button.accessibilityTraits.contains(.button))
        w.isHidden = true
    }

    @Test func hidesBottomBarWhenPushedAndTabBarHidden() {
        let w = window()
        let tbc = UITabBarController()
        let root = UIViewController()
        let nav = UINavigationController(rootViewController: root)
        tbc.viewControllers = [nav, UIViewController()]
        w.rootViewController = tbc
        w.layoutIfNeeded()
        #expect(!tbc.tabBar.isHidden)
        #expect(root.view.safeAreaInsets.bottom == 49)
        let pushed = UIViewController()
        pushed.hidesBottomBarWhenPushed = true
        nav.pushViewController(pushed, animated: false)
        w.layoutIfNeeded()
        #expect(tbc.tabBar.isHidden)
        #expect(pushed.view.safeAreaInsets.bottom == 0)
        nav.popViewController(animated: false)
        w.layoutIfNeeded()
        #expect(!tbc.tabBar.isHidden)
        tbc.isTabBarHidden = true
        w.layoutIfNeeded()
        #expect(tbc.tabBar.isHidden)
        #expect(root.view.safeAreaInsets.bottom == 0)
        w.isHidden = true
    }

    @Test func reselectingANavigationTabPopsToRoot() {
        let w = window()
        let tbc = UITabBarController()
        let root = UIViewController()
        let nav = UINavigationController(rootViewController: root)
        tbc.viewControllers = [nav, UIViewController()]
        w.rootViewController = tbc
        w.layoutIfNeeded()
        nav.pushViewController(UIViewController(), animated: false)
        let driver = ScrollTouchDriver(window: w)
        driver.tap(CGPoint(x: 100, y: 770))
        #expect(nav.viewControllers.count == 1)
        w.isHidden = true
    }

    @Test func scrollEdgeAppearanceFollowsTheContent() {
        let w = window()
        let tbc = UITabBarController()
        let vc = UIViewController()
        let scroll = UIScrollView()
        vc.view.addSubview(scroll)
        tbc.viewControllers = [vc]
        w.rootViewController = tbc
        scroll.frame = vc.view.bounds
        scroll.contentSize = CGSize(width: 400, height: 2000)
        w.layoutIfNeeded()
        #expect(vc.contentScrollView(for: .bottom) === scroll)
        #expect(!tbc.tabBar._atScrollEdge)
        scroll.contentOffset = CGPoint(x: 0, y: 2000 + scroll.adjustedContentInset.bottom - 800)
        #expect(tbc.tabBar._atScrollEdge)
        w.isHidden = true
    }

    @Test func tabsAPI() {
        final class Delegate: NSObject, UITabBarControllerDelegate {
            var selections: [(String, String?)] = []
            func tabBarController(_ tabBarController: UITabBarController, didSelectTab selectedTab: UITab, previousTab: UITab?) {
                selections.append((selectedTab.identifier, previousTab?.identifier))
            }
        }
        let w = window()
        var made: [String] = []
        let tabs = ["a", "b", "c"].map { id in
            UITab(title: id.uppercased(), image: nil, identifier: id) { tab in
                made.append(tab.identifier)
                return UIViewController()
            }
        }
        let tbc = UITabBarController(tabs: tabs)
        let delegate = Delegate()
        tbc.delegate = delegate
        w.rootViewController = tbc
        w.layoutIfNeeded()
        #expect(tbc.tabBar.items?.map(\.title) == ["A", "B", "C"])
        #expect(tbc.selectedTab === tabs[0])
        #expect(tabs[0].viewController?.tab === tabs[0])
        #expect(tbc.tab(forIdentifier: "c") === tabs[2])
        tabs[1].badgeValue = "1"
        #expect(tbc.tabBar.items?[1].badgeValue == "1")
        ScrollTouchDriver(window: w).tap(CGPoint(x: 350, y: 770))
        #expect(tbc.selectedTab === tabs[2])
        #expect(delegate.selections.first?.0 == "c" && delegate.selections.first?.1 == "a")
        tabs[1].isHidden = true
        #expect(tbc.tabBar.items?.map(\.title) == ["A", "C"])
        #expect(tbc.selectedTab === tabs[2])
        tbc.selectedTab = tabs[0]
        #expect(tbc.selectedIndex == 0)
        #expect(Set(made) == ["a", "b", "c"])
        w.isHidden = true
    }

    // MARK: Page view controller

    @MainActor private final class Pages: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        let pages: [UIViewController]
        var calls: [String] = []
        init(_ count: Int) { pages = (0..<count).map { i in let vc = UIViewController(); vc.title = "\(i)"; return vc } }
        func index(_ vc: UIViewController) -> Int { pages.firstIndex { $0 === vc }! }
        func pageViewController(_ pageViewController: UIPageViewController, viewControllerBefore viewController: UIViewController) -> UIViewController? {
            let i = index(viewController)
            return i > 0 ? pages[i - 1] : nil
        }
        func pageViewController(_ pageViewController: UIPageViewController, viewControllerAfter viewController: UIViewController) -> UIViewController? {
            let i = index(viewController)
            return i + 1 < pages.count ? pages[i + 1] : nil
        }
        func presentationCount(for pageViewController: UIPageViewController) -> Int { pages.count }
        func presentationIndex(for pageViewController: UIPageViewController) -> Int {
            pageViewController.viewControllers?.first.map(index) ?? 0
        }
        func pageViewController(_ pageViewController: UIPageViewController, willTransitionTo pendingViewControllers: [UIViewController]) {
            calls.append("will \(pendingViewControllers.map { index($0) })")
        }
        func pageViewController(_ pageViewController: UIPageViewController, didFinishAnimating finished: Bool,
                                previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
            calls.append("did \(previousViewControllers.map { index($0) }) \(completed)")
        }
    }

    @Test func pageViewControllerSwipesBetweenPages() {
        let w = window()
        let model = Pages(3)
        let pvc = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal, options: [.interPageSpacing: 10])
        pvc.dataSource = model
        pvc.delegate = model
        var completed: Bool?
        pvc.setViewControllers([model.pages[0]], direction: .forward, animated: false) { completed = $0 }
        #expect(completed == true)
        w.rootViewController = pvc
        w.layoutIfNeeded()
        #expect(pvc.viewControllers?.first === model.pages[0])
        #expect(model.pages[0].parent === pvc)
        #expect(pvc.gestureRecognizers.isEmpty)
        let scroll = pvc.view.subviews.compactMap { $0 as? UIScrollView }.first!
        // Pages are the view's width apart plus the spacing; page dots take a strip at the bottom.
        #expect(scroll.frame.width == 410)
        let pageHeight: CGFloat = 800 - 37
        #expect(model.pages[0].view.frame.height == pageHeight)
        let dots = pvc.view.subviews.first { $0 is _PageDotsView }!
        #expect(!dots.isHidden)
        #expect(dots.accessibilityValue == "Page 1 of 3")

        let driver = ScrollTouchDriver(window: w)
        driver.drag(from: CGPoint(x: 300, y: 300), to: CGPoint(x: 100, y: 300), steps: 10, duration: 0.1)
        driver.runFrames(scroll)
        #expect(pvc.viewControllers?.first === model.pages[1])
        #expect(model.calls == ["will [1]", "did [0] true"])
        #expect(model.pages[0].parent == nil)
        #expect(model.pages[1].view.superview === scroll)
        #expect(dots.accessibilityValue == "Page 2 of 3")
        #expect(scroll.contentOffset.x == 410)

        // A small drag back springs back without turning.
        model.calls = []
        driver.drag(from: CGPoint(x: 100, y: 300), to: CGPoint(x: 130, y: 300), steps: 10, duration: 0.5, pause: 0.2)
        driver.runFrames(scroll)
        #expect(pvc.viewControllers?.first === model.pages[1])
        #expect(model.calls == ["will [0]", "did [1] false"])
        w.isHidden = true
    }

    @Test func pageViewControllerSetsPagesInCode() {
        let w = window()
        let model = Pages(3)
        let pvc = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .vertical)
        pvc.dataSource = model
        pvc.setViewControllers([model.pages[2]], direction: .reverse, animated: false)
        w.rootViewController = pvc
        w.layoutIfNeeded()
        #expect(pvc.spineLocation == .min)
        #expect(pvc.gestureRecognizers.count == 2)
        let dots = pvc.view.subviews.first { $0 is _PageDotsView }!
        #expect(dots.isHidden)
        var finished: Bool?
        pvc.setViewControllers([model.pages[0]], direction: .reverse, animated: true) { finished = $0 }
        let scroll = pvc.view.subviews.compactMap { $0 as? UIScrollView }.first!
        ScrollTouchDriver(window: w).runFrames(scroll)
        #expect(finished == true)
        #expect(pvc.viewControllers?.first === model.pages[0])
        #expect(model.pages[2].parent == nil)
        #expect(model.calls.isEmpty)
        w.isHidden = true
    }

    // MARK: Split view controller

    private func split(_ style: UISplitViewController.Style = .doubleColumn) -> (UISplitViewController, UIViewController, UIViewController) {
        let svc = UISplitViewController(style: style)
        let primary = UIViewController(), secondary = UIViewController()
        primary.title = "Primary"
        secondary.title = "Secondary"
        svc.setViewController(primary, for: .primary)
        svc.setViewController(secondary, for: .secondary)
        return (svc, primary, secondary)
    }

    @Test func splitViewCollapsesOnAPhone() {
        final class Delegate: UISplitViewControllerDelegate {
            var collapsed = 0
            var proposed: [UISplitViewController.Column] = []
            func splitViewControllerDidCollapse(_ svc: UISplitViewController) { collapsed += 1 }
            func splitViewController(_ svc: UISplitViewController, topColumnForCollapsingToProposedTopColumn proposedTopColumn: UISplitViewController.Column) -> UISplitViewController.Column {
                proposed.append(proposedTopColumn)
                return .primary
            }
        }
        let w = window()
        let (svc, primary, secondary) = split()
        let delegate = Delegate()
        svc.delegate = delegate
        w.rootViewController = svc
        w.layoutIfNeeded()
        #expect(svc.isCollapsed)
        #expect(delegate.collapsed == 1)
        // iOS proposes the secondary column even at launch; the delegate keeps the primary on top.
        #expect(delegate.proposed == [.secondary])
        let nav = primary.navigationController!
        #expect(svc.viewController(for: .primary) === primary)
        #expect(nav.viewControllers == [primary])
        #expect(nav.view.frame == w.bounds)
        #expect(primary.splitViewController === svc)
        #expect(svc.isShowing(.primary))
        svc.show(.secondary)
        #expect(nav.viewControllers == [primary, secondary])
        #expect(svc.isShowing(.secondary))
        let detail = UIViewController()
        primary.showDetailViewController(detail, sender: nil)
        #expect(nav.viewControllers == [primary, detail])
        w.isHidden = true
    }

    @Test func splitViewTilesColumnsWhenWide() {
        final class Delegate: UISplitViewControllerDelegate {
            var calls: [String] = []
            func splitViewController(_ svc: UISplitViewController, willChangeTo displayMode: UISplitViewController.DisplayMode) {
                calls.append("mode \(displayMode.rawValue)")
            }
            func splitViewController(_ svc: UISplitViewController, topColumnForCollapsingToProposedTopColumn proposedTopColumn: UISplitViewController.Column) -> UISplitViewController.Column {
                calls.append("top \(proposedTopColumn.rawValue)")
                return proposedTopColumn
            }
        }
        let w = window(width: 1000, height: 700)
        let (svc, primary, secondary) = split()
        let delegate = Delegate()
        svc.delegate = delegate
        let wide = Wide(svc)
        w.rootViewController = wide
        w.layoutIfNeeded()
        #expect(!svc.isCollapsed)
        #expect(svc.displayMode == .oneBesideSecondary)
        #expect(svc.splitBehavior == .tile)
        let primaryNav = primary.navigationController!, secondaryNav = secondary.navigationController!
        #expect(primaryNav.view.frame.width == 320)
        #expect(secondaryNav.view.frame.minX > 320)
        #expect(secondaryNav.view.frame.maxX == 1000)
        #expect(primary.traitCollection.horizontalSizeClass == .compact)
        #expect(secondary.traitCollection.horizontalSizeClass == .regular)
        // The display mode button shows on the primary column.
        #expect(primary.navigationItem.leftBarButtonItems?.first === svc.displayModeButtonItem)

        svc.hide(.primary)
        w.layoutIfNeeded()
        #expect(svc.displayMode == .secondaryOnly)
        #expect(!svc.isShowing(.primary))
        #expect(delegate.calls.contains("mode \(UISplitViewController.DisplayMode.secondaryOnly.rawValue)"))
        #expect(secondary.navigationItem.leftBarButtonItems?.first === svc.displayModeButtonItem)

        let detail = UIViewController()
        primary.showDetailViewController(detail, sender: nil)
        #expect(svc.viewController(for: .secondary) === detail)
        #expect(detail.navigationController === secondaryNav)

        // Going compact collapses with the secondary on top.
        svc.show(.primary)
        // The new size class alone lays the split view controller out again.
        wide.setOverrideTraitCollection(UITraitCollection(horizontalSizeClass: .compact), forChild: svc)
        w.layoutIfNeeded()
        #expect(svc.isCollapsed)
        #expect(delegate.calls.contains("top \(UISplitViewController.Column.secondary.rawValue)"))
        #expect(primaryNav.viewControllers == [primary, detail])
        // And back.
        wide.setOverrideTraitCollection(UITraitCollection(horizontalSizeClass: .regular), forChild: svc)
        svc.view.setNeedsLayout()
        w.layoutIfNeeded()
        #expect(!svc.isCollapsed)
        #expect(primaryNav.viewControllers == [primary])
        #expect(secondaryNav.viewControllers == [detail])
        w.isHidden = true
    }

    @Test func classicSplitViewCollapsesThroughTheDelegate() {
        final class Delegate: UISplitViewControllerDelegate {
            func splitViewController(_ splitViewController: UISplitViewController, collapseSecondary secondaryViewController: UIViewController,
                                     onto primaryViewController: UIViewController) -> Bool { true }
        }
        let w = window()
        let primary = UINavigationController(rootViewController: UIViewController())
        let secondary = UIViewController()
        let svc = UISplitViewController()
        svc.viewControllers = [primary, secondary]
        let delegate = Delegate()
        svc.delegate = delegate
        w.rootViewController = svc
        w.layoutIfNeeded()
        #expect(svc.isCollapsed)
        #expect(svc.viewControllers == [primary])
        #expect(primary.viewControllers.count == 1)
        w.isHidden = true

        // Without the delegate, the navigation controller pushes the secondary.
        let w2 = window()
        let svc2 = UISplitViewController()
        let primary2 = UINavigationController(rootViewController: UIViewController())
        svc2.viewControllers = [primary2, UIViewController()]
        w2.rootViewController = svc2
        w2.layoutIfNeeded()
        #expect(primary2.viewControllers.count == 2)
        w2.isHidden = true
    }

    @Test func tripleColumnSplitShowsThreeColumns() {
        let w = window(width: 1200, height: 800)
        let svc = UISplitViewController(style: .tripleColumn)
        let p = UIViewController(), s = UIViewController(), d = UIViewController()
        svc.setViewController(p, for: .primary)
        svc.setViewController(s, for: .supplementary)
        svc.setViewController(d, for: .secondary)
        w.rootViewController = Wide(svc)
        w.layoutIfNeeded()
        #expect(svc.displayMode == .twoBesideSecondary)
        #expect(svc.isShowing(.supplementary))
        #expect(s.navigationController!.view.frame.minX > 320)
        svc.hide(.primary)
        w.layoutIfNeeded()
        #expect(svc.displayMode == .oneBesideSecondary)
        #expect(!svc.isShowing(.primary))
        #expect(svc.isShowing(.supplementary))
        w.isHidden = true
    }

    /// A data source whose index never follows swipes, as many apps write it.
    @MainActor private final class FixedIndexPages: NSObject, UIPageViewControllerDataSource {
        let pages: [UIViewController]
        init(_ pages: [UIViewController]) { self.pages = pages }
        func pageViewController(_ pageViewController: UIPageViewController, viewControllerBefore viewController: UIViewController) -> UIViewController? {
            let i = pages.firstIndex { $0 === viewController }!
            return i > 0 ? pages[i - 1] : nil
        }
        func pageViewController(_ pageViewController: UIPageViewController, viewControllerAfter viewController: UIViewController) -> UIViewController? {
            let i = pages.firstIndex { $0 === viewController }!
            return i + 1 < pages.count ? pages[i + 1] : nil
        }
        func presentationCount(for pageViewController: UIPageViewController) -> Int { pages.count }
        func presentationIndex(for pageViewController: UIPageViewController) -> Int { 0 }
    }

    @Test func swipedPageAppearsWhenItSettles() {
        let w = window(), log = Log()
        let pages = [Logged("p0", log), Logged("p1", log)]
        let model = FixedIndexPages(pages)
        let pvc = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
        pvc.dataSource = model
        pvc.setViewControllers([pages[0]], direction: .forward, animated: false)
        w.rootViewController = pvc
        w.layoutIfNeeded()
        _ = log.take()
        let scroll = pvc.view.subviews.compactMap { $0 as? UIScrollView }.first!
        let driver = ScrollTouchDriver(window: w)
        driver.drag(from: CGPoint(x: 300, y: 300), to: CGPoint(x: 100, y: 300), steps: 10, duration: 0.1)
        driver.runFrames(scroll)
        #expect(pvc.viewControllers?.first === pages[1])
        let entries = log.take().filter { !$0.contains("Move") }
        // viewDidAppear only once the page has settled, after it began appearing; each call once.
        #expect(entries.filter { $0 == "p1.willAppear" }.count == 1)
        #expect(entries.filter { $0 == "p1.didAppear" }.count == 1)
        #expect(entries.firstIndex(of: "p1.willAppear")! < entries.firstIndex(of: "p0.didDisappear")!)
        #expect(entries.firstIndex(of: "p0.didDisappear")! < entries.firstIndex(of: "p1.didAppear")!)
        // The dots follow the swipe even though the data source's index doesn't.
        let dots = pvc.view.subviews.first { $0 is _PageDotsView }!
        #expect(dots.accessibilityValue == "Page 2 of 2")
        w.isHidden = true
    }

    @Test func presentedControllerPresentsWhatItShows() {
        let w = window()
        let root = UIViewController()
        let nav = UINavigationController(rootViewController: root)
        w.rootViewController = nav
        w.layoutIfNeeded()
        let modal = UIViewController()
        root.present(modal, animated: false)
        #expect(modal.targetViewController(forAction: "showViewController:sender:", sender: nil) == nil)
        let next = UIViewController()
        modal.show(next, sender: nil)
        // Not pushed behind the modal onto the presenter's stack.
        #expect(nav.viewControllers.count == 1)
        #expect(modal.presentedViewController === next)
        w.isHidden = true
    }

    // MARK: More regressions

    @Test func containersAreReleased() {
        weak var tabs: UITabBarController?
        weak var pages: UIPageViewController?
        weak var splitRef: UISplitViewController?
        weak var child: UIViewController?
        do {
            let w = window()
            let tbc = UITabBarController()
            let nav = UINavigationController(rootViewController: UIViewController())
            tbc.viewControllers = (0..<7).map { i in i == 5 ? nav : UIViewController() }
            w.rootViewController = tbc
            w.layoutIfNeeded()
            tbc.selectedIndex = 5
            tbc.selectedIndex = 1
            tabs = tbc
            child = nav
            w.isHidden = true
            w.rootViewController = nil
        }
        do {
            let w = window()
            let model = Pages(3)
            let pvc = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
            pvc.dataSource = model
            pvc.setViewControllers([model.pages[0]], direction: .forward, animated: false)
            w.rootViewController = pvc
            w.layoutIfNeeded()
            let scroll = pvc.view.subviews.compactMap { $0 as? UIScrollView }.first!
            let driver = ScrollTouchDriver(window: w)
            driver.drag(from: CGPoint(x: 300, y: 300), to: CGPoint(x: 100, y: 300), steps: 10, duration: 0.1)
            driver.runFrames(scroll)
            pages = pvc
            w.isHidden = true
            w.rootViewController = nil
        }
        do {
            let w = window(width: 1000, height: 700)
            let (svc, _, _) = split()
            let wide = Wide(svc)
            w.rootViewController = wide
            w.layoutIfNeeded()
            // Not animated: a running animation keeps the controller until it ends.
            svc.preferredDisplayMode = .secondaryOnly
            _ = svc.displayModeButtonItem
            w.layoutIfNeeded()
            splitRef = svc
            w.isHidden = true
            w.rootViewController = nil
        }
        #expect(tabs == nil)
        #expect(child == nil)
        #expect(pages == nil)
        #expect(splitRef == nil)
    }

    @Test func tabBarMirrorsRightToLeft() {
        let w = window(), log = Log()
        let tbc = UITabBarController()
        let vcs = tabs(log)
        tbc.viewControllers = vcs
        tbc.tabBar.semanticContentAttribute = .forceRightToLeft
        w.rootViewController = tbc
        w.layoutIfNeeded()
        let buttons = tbc.tabBar.subviews.compactMap { $0 as? _TabBarButton }
        #expect(buttons.count == 3)
        // The first tab is on the right.
        #expect(buttons[0].frame.minX > buttons[1].frame.minX && buttons[1].frame.minX > buttons[2].frame.minX)
        #expect(buttons[0].frame.maxX == 400)
        ScrollTouchDriver(window: w).tap(CGPoint(x: 50, y: 770))
        #expect(tbc.selectedIndex == 2)
        w.isHidden = true
    }

    @Test func barAppearancesAreCopied() {
        let a = UITabBarAppearance()
        a.configureWithOpaqueBackground()
        a.backgroundColor = .red
        let bar1 = UITabBar(frame: CGRect(x: 0, y: 0, width: 300, height: 49))
        let bar2 = UITabBar(frame: CGRect(x: 0, y: 0, width: 300, height: 49))
        bar1.standardAppearance = a
        bar1.scrollEdgeAppearance = a
        bar2.standardAppearance = a
        #expect(bar1.standardAppearance !== a && bar2.standardAppearance !== a && bar1.scrollEdgeAppearance !== a)
        func background(_ bar: UITabBar) -> UIColor? { bar.subviews.first?.backgroundColor }
        // A bar on its own shows its standard appearance.
        #expect(background(bar1) == UIColor.red && background(bar2) == UIColor.red)
        // Changing the original afterwards changes neither bar; changing a bar's copy changes that bar.
        a.backgroundColor = .green
        #expect(background(bar1) == UIColor.red && background(bar2) == UIColor.red)
        bar1.standardAppearance.backgroundColor = .blue
        #expect(background(bar1) == UIColor.blue && background(bar2) == UIColor.red)
        // The selected item's own appearance takes over the background.
        let item = UITabBarItem(title: "A", image: nil, tag: 0), other = UITabBarItem(title: "B", image: nil, tag: 1)
        bar2.items = [item, other]
        bar2.selectedItem = other
        let own = UITabBarAppearance()
        own.configureWithOpaqueBackground()
        own.backgroundColor = .yellow
        item.standardAppearance = own
        #expect(background(bar2) == UIColor.red)
        bar2.selectedItem = item
        #expect(background(bar2) == UIColor.yellow)
        item.standardAppearance = nil
        #expect(background(bar2) == UIColor.red)
    }

    @Test func removingATabShowingInMoreReturnsItsStack() {
        let w = window(), log = Log()
        let tbc = UITabBarController()
        var vcs: [UIViewController] = tabs(log, count: 7)
        let root = UIViewController(), pushed = UIViewController()
        let nav = UINavigationController(rootViewController: root)
        nav.pushViewController(pushed, animated: false)
        vcs[5] = nav
        tbc.viewControllers = vcs
        w.rootViewController = tbc
        w.layoutIfNeeded()
        tbc.selectedIndex = 5
        w.layoutIfNeeded()
        // The More stack shows the navigation controller's screens.
        #expect(tbc.moreNavigationController.viewControllers.suffix(2) == [root, pushed])
        #expect(nav.viewControllers.isEmpty)
        // Fewer tabs: the navigation controller is a bar tab again, with its own stack.
        tbc.viewControllers = [vcs[0], nav]
        w.layoutIfNeeded()
        #expect(nav.viewControllers == [root, pushed])
        #expect(tbc.selectedViewController === nav)
        #expect(nav.view.superview === tbc.view)
        #expect(root.navigationController === nav)
        w.isHidden = true
    }

    @Test func pagesAreChildrenBeforeTheViewLoads() {
        let model = Pages(3)
        let pvc = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
        pvc.dataSource = model
        pvc.setViewControllers([model.pages[1]], direction: .forward, animated: false)
        #expect(!pvc.isViewLoaded)
        #expect(model.pages[1].parent === pvc)
        #expect(pvc.children == [model.pages[1]])
        pvc.setViewControllers([model.pages[2]], direction: .forward, animated: false)
        #expect(model.pages[1].parent == nil && pvc.children == [model.pages[2]])
    }

    @Test func tappingThePageDotsTurnsThePage() {
        let w = window()
        let model = Pages(3)
        let pvc = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
        pvc.dataSource = model
        pvc.delegate = model
        pvc.setViewControllers([model.pages[0]], direction: .forward, animated: false)
        w.rootViewController = pvc
        w.layoutIfNeeded()
        let scroll = pvc.view.subviews.compactMap { $0 as? UIScrollView }.first!
        let driver = ScrollTouchDriver(window: w)
        driver.tap(CGPoint(x: 300, y: 780))
        driver.runFrames(scroll)
        #expect(pvc.viewControllers?.first === model.pages[1])
        #expect(model.calls == ["will [1]", "did [0] true"])
        driver.tap(CGPoint(x: 100, y: 780))
        driver.runFrames(scroll)
        #expect(pvc.viewControllers?.first === model.pages[0])
        w.isHidden = true
    }

    @Test func adjustingAnIdlePageOffsetDoesNotStartATurn() throws {
        let w = window()
        defer { w.isHidden = true }
        let model = Pages(3)
        let pvc = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
        pvc.dataSource = model
        pvc.delegate = model
        pvc.setViewControllers([model.pages[0]], direction: .forward, animated: false)
        w.rootViewController = pvc
        w.layoutIfNeeded()
        let scroll = try #require(pvc.view.subviews.compactMap { $0 as? UIScrollView }.first)
        let origin = scroll.contentOffset
        scroll.contentOffset.x += 1
        scroll.contentOffset = origin
        #expect(model.pages[1].parent == nil)
        #expect(model.calls.isEmpty)
        let driver = ScrollTouchDriver(window: w)
        driver.drag(from: CGPoint(x: 300, y: 300), to: CGPoint(x: 80, y: 300), steps: 10, duration: 0.1)
        driver.runFrames(scroll)
        #expect(model.calls == ["will [1]", "did [0] true"])
    }

    @Test func pagesRunRightToLeft() {
        let w = window()
        let model = Pages(3)
        let pvc = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
        pvc.dataSource = model
        pvc.delegate = model
        pvc.view.semanticContentAttribute = .forceRightToLeft
        pvc.setViewControllers([model.pages[0]], direction: .forward, animated: false)
        w.rootViewController = pvc
        w.layoutIfNeeded()
        let scroll = pvc.view.subviews.compactMap { $0 as? UIScrollView }.first!
        let driver = ScrollTouchDriver(window: w)
        // The next page is on the left: a swipe to the right brings it in.
        driver.drag(from: CGPoint(x: 100, y: 300), to: CGPoint(x: 300, y: 300), steps: 10, duration: 0.1)
        driver.runFrames(scroll)
        #expect(pvc.viewControllers?.first === model.pages[1])
        #expect(model.calls == ["will [1]", "did [0] true"])
        #expect(model.pages[1].view.convert(model.pages[1].view.bounds, to: pvc.view).minX == 0)
        // And a swipe to the left goes back.
        driver.drag(from: CGPoint(x: 300, y: 300), to: CGPoint(x: 100, y: 300), steps: 10, duration: 0.1)
        driver.runFrames(scroll)
        #expect(pvc.viewControllers?.first === model.pages[0])
        // An animated turn in code lands on its page too.
        var finished: Bool?
        pvc.setViewControllers([model.pages[2]], direction: .forward, animated: true) { finished = $0 }
        driver.runFrames(scroll)
        #expect(finished == true && pvc.viewControllers?.first === model.pages[2])
        #expect(model.pages[2].view.convert(model.pages[2].view.bounds, to: pvc.view).minX == 0)
        w.isHidden = true
    }

    @Test func splitViewStartsCollapsedOnItsSecondary() {
        let w = window()
        let (svc, primary, secondary) = split()
        w.rootViewController = svc
        w.layoutIfNeeded()
        // As on iOS: without a delegate saying otherwise, a split view controller that starts out collapsed
        // shows its secondary column, on the primary's stack.
        #expect(svc.isCollapsed)
        #expect(primary.navigationController?.viewControllers == [primary, secondary])
        #expect(svc.isShowing(.secondary))
        w.isHidden = true

        // With nothing in the secondary column, the primary shows.
        let w2 = window()
        let svc2 = UISplitViewController(style: .doubleColumn)
        let only = UIViewController()
        svc2.setViewController(only, for: .primary)
        w2.rootViewController = svc2
        w2.layoutIfNeeded()
        #expect(only.navigationController?.viewControllers == [only])
        w2.isHidden = true
    }

    @Test func splitViewPrimaryLeadsRightToLeft() {
        let w = window(width: 1000, height: 700)
        let (svc, primary, secondary) = split()
        svc.view.semanticContentAttribute = .forceRightToLeft
        w.rootViewController = Wide(svc)
        w.layoutIfNeeded()
        #expect(!svc.isCollapsed)
        #expect(primary.navigationController!.view.frame == CGRect(x: 680, y: 0, width: 320, height: 700))
        #expect(secondary.navigationController!.view.frame.minX == 0)
        w.isHidden = true
    }

    @Test func endAppearanceTransitionKeepsTheAnimatedFlag() {
        final class Flags: UIViewController {
            var did: [Bool] = []
            override func viewDidAppear(_ animated: Bool) { did.append(animated) }
            override func viewDidDisappear(_ animated: Bool) { did.append(animated) }
        }
        let w = window()
        let parent = ManualForwarding()
        let child = Flags()
        parent.addChild(child)
        parent.view.addSubview(child.view)
        child.didMove(toParent: parent)
        w.rootViewController = parent
        child.beginAppearanceTransition(true, animated: true)
        child.endAppearanceTransition()
        child.beginAppearanceTransition(false, animated: false)
        child.endAppearanceTransition()
        #expect(child.did == [true, false])
        w.isHidden = true
    }

    @Test func animatedPushHidesAndPopShowsTheTabBar() async throws {
        let w = window()
        let tbc = UITabBarController()
        let root = UIViewController()
        let nav = UINavigationController(rootViewController: root)
        tbc.viewControllers = [nav, UIViewController()]
        w.rootViewController = tbc
        w.layoutIfNeeded()
        let pushed = UIViewController()
        pushed.hidesBottomBarWhenPushed = true
        nav.pushViewController(pushed, animated: true)
        w.layoutIfNeeded()
        #expect(pushed.view.safeAreaInsets.bottom == 0)
        try await Task.sleep(for: .milliseconds(600))
        w.layoutIfNeeded()
        #expect(tbc.tabBar.isHidden)
        nav.popViewController(animated: true)
        w.layoutIfNeeded()
        #expect(!tbc.tabBar.isHidden)
        #expect(root.view.safeAreaInsets.bottom == 49)
        try await Task.sleep(for: .milliseconds(600))
        w.layoutIfNeeded()
        #expect(!tbc.tabBar.isHidden)
        #expect(tbc.tabBar.frame == CGRect(x: 0, y: 751, width: 400, height: 49))
        w.isHidden = true
    }

    @Test func aTabBarTheAppHidesStaysHidden() {
        let w = window()
        let tbc = UITabBarController()
        let vc = UIViewController()
        tbc.viewControllers = [vc, UIViewController()]
        w.rootViewController = tbc
        w.layoutIfNeeded()
        #expect(vc.view.safeAreaInsets.bottom == 49)
        // The old way to hide the bar: later layouts leave it hidden, and the content gets its space.
        tbc.tabBar.isHidden = true
        w.layoutIfNeeded()
        tbc.view.setNeedsLayout()
        w.layoutIfNeeded()
        #expect(tbc.tabBar.isHidden)
        #expect(vc.view.safeAreaInsets.bottom == 0)
        tbc.tabBar.isHidden = false
        w.layoutIfNeeded()
        #expect(vc.view.safeAreaInsets.bottom == 49)
        #expect(tbc.tabBar.frame == CGRect(x: 0, y: 751, width: 400, height: 49))

        // Showing the bar with an animation ends on screen: its frame is the final one at once.
        tbc.setTabBarHidden(true, animated: false)
        w.layoutIfNeeded()
        #expect(tbc.tabBar.isHidden)
        tbc.setTabBarHidden(false, animated: true)
        #expect(!tbc.tabBar.isHidden)
        #expect(tbc.tabBar.frame == CGRect(x: 0, y: 751, width: 400, height: 49))
        #expect(vc.view.safeAreaInsets.bottom == 49)
        w.isHidden = true
    }

    @Test func tabBarItemImagesAndInsets() {
        let w = window()
        let image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { _ in }
        let compact = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 12)).image { _ in }
        let item = UITabBarItem(title: nil, image: image, tag: 0)
        // UIBarItem's stubs for these don't stop the app on a tab bar item.
        item.landscapeImagePhone = compact
        item.largeContentSizeImage = image
        #expect(item.landscapeImagePhone === compact && item.largeContentSizeImage === image)
        let bar = UITabBar(frame: CGRect(x: 0, y: 0, width: 400, height: 49))
        w.addSubview(bar)
        bar.items = [item]
        bar.layoutIfNeeded()
        let button = bar.subviews.compactMap { $0 as? _TabBarButton }[0]
        let before = button.imageView.frame
        // The stacked layout shows the regular image (the renderer rounds its size to whole pixels).
        #expect(abs(before.width - 20) < 0.5 && abs(before.height - 20) < 0.5)
        #expect(button.imageView.image?.size == image.size)
        // Image-only tabs move their image down with insets.
        item.imageInsets = UIEdgeInsets(top: 6, left: 0, bottom: -6, right: 0)
        bar.layoutIfNeeded()
        #expect(button.imageView.frame == before.offsetBy(dx: 0, dy: 6))
        w.isHidden = true
    }
}
}
