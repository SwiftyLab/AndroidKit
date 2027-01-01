import Foundation
import Testing
import UIKitPlatform
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
/// Regression tests for the back chain, navigation transitions, bars, scroll views, lists and accessibility.
@MainActor @Suite(.serialized) struct NavigationAndBarsRegressionTests {
    let platform = HeadlessPlatform()
    let app = UIApplication()

    private func install() {
        Platforms.current = platform
        useTestFonts()
        _MenuPresentation.dismissAll(animated: false)
        for p in _MenuPresentation.active { p.removeFromSuperview() }
        _MenuPresentation.active = []
    }

    private func window(_ root: UIViewController? = nil) -> UIWindow {
        let w = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        w.rootViewController = root
        w.isHidden = false
        w.layoutIfNeeded()
        return w
    }

    // MARK: The back chain

    /// Back in a presented navigation controller with an active search ends the search, as it does in the
    /// root window's stack, rather than dismissing the whole presentation.
    @Test func backEndsAPresentedSearchBeforeDismissing() async throws {
        install()
        let presenter = UIViewController()
        let w = window(presenter)
        let list = UIViewController()
        let search = UISearchController(searchResultsController: nil)
        list.navigationItem.searchController = search
        let nav = UINavigationController(rootViewController: list)
        nav.modalPresentationStyle = .fullScreen
        presenter.present(nav, animated: false)
        w.layoutIfNeeded()
        search.isActive = true
        #expect(search.isActive)
        #expect(_AppHost._handleBack(root: presenter))
        #expect(!search.isActive)
        try await Task.sleep(for: .milliseconds(600))
        #expect(presenter.presentedViewController === nav)
        // The next back dismisses it.
        #expect(_AppHost._handleBack(root: presenter))
        try await Task.sleep(for: .milliseconds(700))
        #expect(presenter.presentedViewController == nil)
        w.isHidden = true
    }

    /// A stack in a tab that isn't shown doesn't make back skip the presentation's dismissal checks: a modal
    /// presentation refuses, and its delegate hears the attempt.
    @Test func backRespectsAModalPresentationWithAHiddenStack() async throws {
        final class Delegate: NSObject, UIAdaptivePresentationControllerDelegate {
            var attempts = 0
            func presentationControllerShouldDismiss(_ presentationController: UIPresentationController) -> Bool { false }
            func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) { attempts += 1 }
        }
        install()
        let presenter = UIViewController()
        let w = window(presenter)
        let hidden = UINavigationController(rootViewController: UIViewController())
        hidden.pushViewController(UIViewController(), animated: false)
        let tabs = UITabBarController()
        tabs.viewControllers = [UIViewController(), hidden]
        tabs.selectedIndex = 0
        let delegate = Delegate()
        presenter.present(tabs, animated: false)
        tabs.presentationController?.delegate = delegate
        w.layoutIfNeeded()
        #expect(_AppHost._handleBack(root: presenter))
        try await Task.sleep(for: .milliseconds(600))
        #expect(presenter.presentedViewController === tabs)
        #expect(delegate.attempts == 1)
        #expect(hidden.viewControllers.count == 2)
        tabs.isModalInPresentation = true
        #expect(_AppHost._handleBack(root: presenter))
        try await Task.sleep(for: .milliseconds(600))
        #expect(presenter.presentedViewController === tabs)
        w.isHidden = true
    }
    private func advance(_ seconds: Double, from start: CFTimeInterval = CACurrentMediaTime()) {
        var t = start
        while t < start + seconds {
            t += 1.0 / 60
            CADisplayLink._tick(timestamp: t, duration: 1.0 / 60)
            CALayer._advanceAnimations(to: t)
        }
    }

    // MARK: Custom navigation transitions

    /// A fade for the navigation delegate, interactive when `interactive` is set.
    final class Fade: NSObject, UIViewControllerAnimatedTransitioning, UINavigationControllerDelegate {
        var interactive: UIPercentDrivenInteractiveTransition?
        var asked = 0
        func transitionDuration(using transitionContext: (any UIViewControllerContextTransitioning)?) -> TimeInterval { 0.2 }
        func animateTransition(using ctx: any UIViewControllerContextTransitioning) {
            let to = ctx.view(forKey: .to), from = ctx.view(forKey: .from)
            if let to { ctx.containerView.insertSubview(to, at: 0) }
            UIView.animate(withDuration: 0.2, animations: { from?.alpha = 0 },
                           completion: { _ in ctx.completeTransition(!ctx.transitionWasCancelled) })
        }
        func navigationController(_ navigationController: UINavigationController, animationControllerFor operation: UINavigationController.Operation,
                                  from fromVC: UIViewController, to toVC: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? {
            asked += 1
            return self
        }
        func navigationController(_ navigationController: UINavigationController,
                                  interactionControllerFor animationController: any UIViewControllerAnimatedTransitioning) -> (any UIViewControllerInteractiveTransitioning)? { interactive }
    }

    /// Cancelling an interactive pop to the root puts back every controller it took off, still children.
    @Test func aCancelledInteractivePopToRootRestoresTheWholeStack() async throws {
        install()
        let a = UIViewController(), b = UIViewController(), c = UIViewController()
        let nav = UINavigationController(rootViewController: a)
        nav.pushViewController(b, animated: false)
        nav.pushViewController(c, animated: false)
        let fade = Fade()
        fade.interactive = UIPercentDrivenInteractiveTransition()
        nav.delegate = fade
        let w = window(nav)
        nav.popToRootViewController(animated: true)
        fade.interactive?.update(0.3)
        fade.interactive?.cancel()
        // The percent-driven transition finishes going back on display-link frames.
        var t = CACurrentMediaTime()
        for _ in 0..<36 {
            t += 1.0 / 60
            CADisplayLink._tick(timestamp: t, duration: 1.0 / 60)
        }
        try await Task.sleep(for: .milliseconds(300))
        #expect(nav.viewControllers == [a, b, c])
        #expect(nav.children == [a, b, c])
        #expect(b.parent === nav && c.parent === nav)
        #expect(nav.topViewController === c)
        #expect(c.view.window != nil)
        w.isHidden = true
    }

    /// The edge swipe pops through the delegate's animation controller, as the back button does.
    @Test func theEdgeSwipeUsesTheDelegatesPopAnimation() async throws {
        install()
        let root = UIViewController(), next = UIViewController()
        let nav = UINavigationController(rootViewController: root)
        nav.pushViewController(next, animated: false)
        let fade = Fade()
        nav.delegate = fade
        let w = window(nav)
        let driver = ScrollTouchDriver(window: w)
        driver.drag(from: CGPoint(x: 8, y: 400), to: CGPoint(x: 150, y: 400), steps: 10, duration: 0.2)
        #expect(fade.asked >= 1)
        try await Task.sleep(for: .milliseconds(700))
        #expect(nav.viewControllers == [root])
        #expect(next.view.transform == .identity)
        w.isHidden = true
    }

    // MARK: Traits

    /// A presented controller inherits its presenter's style and the presentation's override, and the
    /// presentation controller hears trait changes.
    @Test func presentedControllersInheritThePresentationsTraits() async throws {
        install()
        let presenter = UIViewController()
        presenter.overrideUserInterfaceStyle = .dark
        let w = window(presenter)
        let shown = UIViewController()
        presenter.present(shown, animated: false)
        w.layoutIfNeeded()
        #expect(shown.traitCollection.userInterfaceStyle == .dark)
        #expect(shown.view.traitCollection.userInterfaceStyle == .dark)
        presenter.overrideUserInterfaceStyle = .unspecified
        let pc = try #require(shown.presentationController)
        pc.overrideTraitCollection = UITraitCollection(userInterfaceStyle: .dark)
        #expect(shown.traitCollection.userInterfaceStyle == .dark)
        pc.overrideTraitCollection = UITraitCollection(userInterfaceStyle: .light)
        #expect(shown.traitCollection.userInterfaceStyle == .light)
        shown.dismiss(animated: false)
        w.isHidden = true
    }

    // MARK: The status bar

    /// The status bar's content follows a live change of the interface style and the top controller's
    /// preference, and Android hears only changes.
    @Test func theStatusBarFollowsTheInterfaceStyle() {
        final class Bar: StatusBarService {
            var log: [Bool] = []
            func setStatusBarContent(light: Bool) { log.append(light) }
        }
        final class Screen: UIViewController {
            var style: UIStatusBarStyle = .default
            override var preferredStatusBarStyle: UIStatusBarStyle { style }
        }
        install()
        let savedApp = UIApplication._shared
        UIApplication._shared = app
        defer { UIApplication._shared = savedApp }
        let session = UISceneSession(role: .windowApplication, configuration: UISceneConfiguration(name: nil, sessionRole: .windowApplication))
        let scene = UIWindowScene(session: session, connectionOptions: UIScene.ConnectionOptions())
        app._scenes = [scene]
        defer { app._scenes = [] }
        let bar = Bar()
        _StatusBarContent._reset()
        StatusBarServices.override = bar
        defer { StatusBarServices.override = nil; _StatusBarContent._reset() }
        let screen = Screen()
        screen.overrideUserInterfaceStyle = .light
        let w = window(screen)
        w.windowScene = scene
        _StatusBarContent.update()
        #expect(bar.log == [false])
        screen.overrideUserInterfaceStyle = .dark
        _StatusBarContent.update()
        _StatusBarContent.update()
        #expect(bar.log == [false, true])
        screen.overrideUserInterfaceStyle = .light
        screen.style = .lightContent
        screen.setNeedsStatusBarAppearanceUpdate()
        #expect(bar.log == [false, true])
        screen.style = .darkContent
        screen.setNeedsStatusBarAppearanceUpdate()
        #expect(bar.log == [false, true, false])
        // A window without a scene counts too, with its own interface style.
        screen.style = .default
        screen.overrideUserInterfaceStyle = .unspecified
        w.windowScene = nil
        for scenes in [[scene], []] {
            app._scenes = scenes
            for style in [UIUserInterfaceStyle.dark, .light] {
                w.overrideUserInterfaceStyle = style
                _StatusBarContent.update()
                #expect(bar.log.last == (style == .dark))
            }
        }
        w.isHidden = true
    }

    // MARK: The bars' content scroll view

    /// A narrow sidebar scroll view at the top isn't the content the large title follows; an override
    /// returning nil turns tracking off.
    @Test func theNavigationBarTracksOnlyAWideContentScrollView() {
        final class Screen: UIViewController {
            let sidebar = UIScrollView(), table = UIScrollView()
            var none = false
            override func viewDidLoad() {
                super.viewDidLoad()
                sidebar.frame = CGRect(x: 0, y: 0, width: 120, height: 800)
                table.frame = CGRect(x: 120, y: 200, width: 280, height: 600)
                view.addSubview(sidebar)
                view.addSubview(table)
            }
            override func contentScrollView(for edge: NSDirectionalRectEdge) -> UIScrollView? {
                none ? nil : super.contentScrollView(for: edge)
            }
        }
        install()
        let screen = Screen()
        let nav = UINavigationController(rootViewController: screen)
        let w = window(nav)
        #expect(screen.contentScrollView(for: .top) == nil)
        #expect(nav._trackedScrollView(for: screen) == nil)
        screen.sidebar.frame.size.width = 400
        #expect(nav._trackedScrollView(for: screen) === screen.sidebar)
        screen.none = true
        #expect(nav._trackedScrollView(for: screen) == nil)
        w.isHidden = true
    }

    /// Pulling a large-title list with a refresh control down shows the spinner below the bar, rather than
    /// stretching the bar over it.
    @Test func aRefreshControlShowsBelowALargeTitleBar() {
        install()
        let list = UITableViewController(style: .plain)
        list.refreshControl = UIRefreshControl()
        list.navigationItem.largeTitleDisplayMode = .always
        list.title = "List"
        let nav = UINavigationController(rootViewController: list)
        nav.navigationBar.prefersLargeTitles = true
        let w = window(nav)
        let table = list.tableView!
        let rest = nav.navigationBar.frame.maxY
        table.contentOffset.y -= 60
        nav.view.setNeedsLayout()
        w.layoutIfNeeded()
        #expect(abs(nav.navigationBar.frame.maxY - rest) < 0.5)
        let spinner = try! #require(list.refreshControl)
        let f = spinner.convert(spinner.bounds, to: w)
        #expect(f.maxY > rest + 30)
        w.isHidden = true
    }

    // MARK: Buttons and bar button items

    /// A pop-up button's stray touch-up shows its menu without toggling the button's selection.
    @Test func aPopUpButtonDoesNotToggleItsSelection() {
        install()
        let w = window()
        let b = UIButton(type: .system)
        b.frame = CGRect(x: 20, y: 100, width: 120, height: 44)
        b.menu = UIMenu(children: [UIAction(title: "A") { _ in }, UIAction(title: "B") { _ in }])
        b.showsMenuAsPrimaryAction = true
        b.changesSelectionAsPrimaryAction = true
        w.addSubview(b)
        let touch = UITouch()
        b.touchesBegan([touch], with: nil)
        b.touchesEnded([touch], with: nil)
        #expect(!b.isSelected)
        #expect(_MenuPresentation.active.contains { !$0.isDismissing })
        _MenuPresentation.dismissAll(animated: false)
        w.isHidden = true
    }

    /// A configured pop-up button draws the chevrons after its title; a plain menu button doesn't.
    @Test func aConfiguredPopUpButtonShowsItsIndicator() {
        install()
        let w = window()
        var config = UIButton.Configuration.gray()
        config.title = "Size"
        let b = UIButton(configuration: config)
        b.menu = UIMenu(children: [UIAction(title: "Small") { _ in }, UIAction(title: "Large") { _ in }])
        b.showsMenuAsPrimaryAction = true
        b.changesSelectionAsPrimaryAction = true
        b.frame = CGRect(x: 20, y: 100, width: 160, height: 44)
        w.addSubview(b)
        w.layoutIfNeeded()
        let indicator = b._configIndicator
        #expect(indicator?.superview === b && indicator?.image != nil)
        if let indicator, let title = b.titleLabel {
            #expect(indicator.frame.minX >= title.frame.maxX)
        }
        b.changesSelectionAsPrimaryAction = false
        b.setNeedsUpdateConfiguration()
        w.layoutIfNeeded()
        #expect(b._configIndicator?.superview == nil)
        w.isHidden = true
    }

    /// Giving a menu-only bar button item an action after it's shown makes taps send the action.
    @Test func aBarButtonItemsNewActionReplacesItsMenuAsPrimary() throws {
        final class Target: NSObject, SelectorPerforming {
            var fired = 0
            func perform(_ selector: Selector, with sender: Any?) { if selector.name == "go" { fired += 1 } }
        }
        install()
        let root = UIViewController()
        let item = UIBarButtonItem(title: "Sort", menu: UIMenu(children: [UIAction(title: "Name") { _ in }]))
        root.navigationItem.rightBarButtonItem = item
        let nav = UINavigationController(rootViewController: root)
        let w = window(nav)
        let savedApp = UIApplication._shared
        UIApplication._shared = app
        defer { UIApplication._shared = savedApp }
        let target = Target()
        item.target = target
        item.action = "go"
        w.layoutIfNeeded()
        let frame = try #require(item.frame(in: w))
        ScrollTouchDriver(window: w).tap(CGPoint(x: frame.midX, y: frame.midY))
        #expect(target.fired == 1)
        #expect(!_MenuPresentation.active.contains { !$0.isDismissing })
        _MenuPresentation.dismissAll(animated: false)
        w.isHidden = true
    }

    // MARK: Search in the navigation bar

    /// A search controller's bar shows the navigation bar's background behind it, not its own.
    @Test func aSearchBarInTheNavigationBarHasNoBackgroundOfItsOwn() {
        install()
        let root = UIViewController()
        let search = UISearchController(searchResultsController: nil)
        root.navigationItem.searchController = search
        let nav = UINavigationController(rootViewController: root)
        let w = window(nav)
        #expect(search.searchBar.window != nil)
        #expect(search.searchBar.backgroundColor == nil)
        // On its own it keeps the default look.
        let standalone = UISearchBar()
        w.addSubview(standalone)
        #expect(standalone.backgroundColor != nil)
        w.isHidden = true
    }

    // MARK: Scroll views

    /// Content a fraction of a point wider than the bounds (Auto Layout's pixel rounding) shows no
    /// horizontal indicator.
    @Test func noHorizontalIndicatorForContentAsWideAsTheBounds() {
        install()
        let w = window()
        let sv = UIScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 600))
        sv.contentSize = CGSize(width: 400.3, height: 2000)
        w.addSubview(sv)
        w.layoutIfNeeded()
        sv.flashScrollIndicators()
        let shown = sv.subviews.compactMap { $0 as? _UIScrollViewScrollIndicator }.filter { !$0.isHidden }
        #expect(shown.count == 1)
        #expect(shown.first.map { $0.frame.height > $0.frame.width } == true)
        w.isHidden = true
    }

    // MARK: Lists

    /// Centered group paging shows its first group centered, with room to center the last one too.
    @Test func centeredGroupPagingCentersTheFirstGroup() throws {
        install()
        final class Source: NSObject, UICollectionViewDataSource {
            func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { 5 }
            func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
                collectionView.dequeueReusableCell(withReuseIdentifier: "c", for: indexPath)
            }
        }
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .fractionalHeight(1)))
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(0.8),
                                                                                           heightDimension: .absolute(100)), subitems: [item])
        let section = NSCollectionLayoutSection(group: group)
        section.orthogonalScrollingBehavior = .groupPagingCentered
        let layout = UICollectionViewCompositionalLayout(section: section)
        let w = window()
        let cv = UICollectionView(frame: w.bounds, collectionViewLayout: layout)
        cv.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "c")
        let source = Source()
        cv.dataSource = source
        w.addSubview(cv)
        w.layoutIfNeeded()
        let first = try #require(cv.cellForItem(at: IndexPath(item: 0, section: 0)))
        let f = first.convert(first.bounds, to: cv)
        #expect(abs(f.midX - cv.bounds.midX) < 1)
        w.isHidden = true
    }

    // MARK: Scrolling

    /// A drag whose first events arrive late (a slow frame piled them up) still moves the content with the
    /// finger, less only the few points it takes to recognize, rather than losing everything moved before.
    @Test func aLateStartingDragKeepsUpWithTheFinger() {
        install()
        let root = UIViewController()
        let w = window(root)
        let scroll = UIScrollView(frame: w.bounds)
        scroll.contentSize = CGSize(width: 400, height: 3000)
        root.view.addSubview(scroll)
        let d = ScrollTouchDriver(window: w)
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 200, y: 600))
        d.time += 0.25
        d.send(id, .moved, CGPoint(x: 200, y: 500))
        for y in stride(from: 480, through: 300, by: -20) {
            d.time += 0.016
            d.send(id, .moved, CGPoint(x: 200, y: CGFloat(y)))
        }
        d.time += 0.3
        d.send(id, .ended, CGPoint(x: 200, y: 300))
        #expect(abs(scroll.contentOffset.y - 290) < 1)
        w.isHidden = true
    }

    /// A vertical drag that starts inside the edge-swipe zone of a pushed screen scrolls it: the pop gesture
    /// fails on vertical motion and the scroll view takes over without losing the distance.
    @Test func aVerticalDragNearTheLeadingEdgeScrolls() {
        install()
        let nav = UINavigationController(rootViewController: UIViewController())
        let w = window(nav)
        let pushed = UIViewController()
        let scroll = UIScrollView()
        scroll.contentSize = CGSize(width: 400, height: 3000)
        pushed.view.addSubview(scroll)
        nav.pushViewController(pushed, animated: false)
        w.layoutIfNeeded()
        scroll.frame = pushed.view.bounds
        let start = scroll.contentOffset.y
        let d = ScrollTouchDriver(window: w)
        // Steps of 10 pt: the first already passes the pan's threshold.
        d.drag(from: CGPoint(x: 12, y: 600), to: CGPoint(x: 14, y: 300), steps: 30, duration: 0.6, pause: 0.3)
        #expect(nav.viewControllers.count == 2)
        #expect(abs(scroll.contentOffset.y - start - 290) < 2)
        w.isHidden = true
    }

    /// Content scrolled under the navigation bar keeps its size: the scroll view's adjusted inset already
    /// covers the bar, so the content's safe area (and so margins built on it) doesn't grow as it moves.
    @Test func scrolledContentKeepsItsMarginsUnderABar() {
        install()
        let pushed = UIViewController()
        let nav = UINavigationController(rootViewController: pushed)
        let w = window(nav)
        let scroll = UIScrollView(frame: pushed.view.bounds)
        scroll.alwaysBounceVertical = true
        let row = UIView()
        row.heightAnchor.constraint(equalToConstant: 40).isActive = true
        let card = UIStackView(arrangedSubviews: [row])
        card.isLayoutMarginsRelativeArrangement = true
        card.layoutMargins = UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 16)
        card.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(card)
        pushed.view.addSubview(scroll)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            card.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -2000),
            card.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor),
        ])
        w.layoutIfNeeded()
        w.layoutIfNeeded()
        #expect(scroll.adjustedContentInset.top > 0)
        let height = card.frame.height
        #expect(height == 64)
        scroll.contentOffset = CGPoint(x: 0, y: 40)
        w.layoutIfNeeded()
        #expect(card.safeAreaInsets.top == 0)
        #expect(card.frame.height == height)
        w.isHidden = true
    }

    /// A scroll view pinned below the safe area's top starts with its content right under the bar, as on iOS:
    /// nothing of the bar overlaps it, so it has no top inset and its offset is zero.
    @Test(arguments: [40.0, 2000.0])
    func aScrollViewBelowTheBarStartsAtItsTop(contentHeight: Double) {
        final class Pinned: UIViewController {
            let scroll = UIScrollView()
            var contentHeight: CGFloat = 0
            override func viewDidLoad() {
                super.viewDidLoad()
                scroll.translatesAutoresizingMaskIntoConstraints = false
                view.addSubview(scroll)
                let content = UIView()
                content.translatesAutoresizingMaskIntoConstraints = false
                scroll.addSubview(content)
                NSLayoutConstraint.activate([
                    scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
                    scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                    scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                    scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                    content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
                    content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
                    content.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor),
                    content.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor),
                    content.heightAnchor.constraint(equalToConstant: contentHeight),
                ])
            }
        }
        install()
        let root = UIViewController()
        let nav = UINavigationController(rootViewController: root)
        let w = window(nav)
        let pushed = Pinned()
        pushed.contentHeight = CGFloat(contentHeight)
        nav.pushViewController(pushed, animated: false)
        w.layoutIfNeeded()
        w.layoutIfNeeded()
        let barBottom = nav.navigationBar.convert(nav.navigationBar.bounds, to: w).maxY
        #expect(pushed.scroll.convert(pushed.scroll.bounds, to: w).minY - pushed.scroll.contentOffset.y == barBottom)
        #expect(pushed.scroll.adjustedContentInset.top == 0)
        #expect(pushed.scroll.contentOffset.y == 0)
        w.isHidden = true
    }

    // MARK: Accessibility

    /// A list cell with a disclosure chevron and a checkmark is one element that reads its text and is
    /// selected; an outline disclosure is a labeled button of its own.
    @Test func listCellsReadAsOneElementWithTheirAccessories() throws {
        install()
        let cell = UICollectionViewListCell(frame: CGRect(x: 0, y: 0, width: 400, height: 60))
        var content = cell.defaultContentConfiguration()
        content.text = "Sidebar"
        content.secondaryText = "An outline"
        cell.contentConfiguration = content
        cell.accessories = [.disclosureIndicator(), .checkmark()]
        let w = window()
        w.addSubview(cell)
        w.layoutIfNeeded()
        #expect(cell.isAccessibilityElement)
        #expect(cell.accessibilityLabel?.contains("Sidebar") == true)
        #expect(cell.accessibilityTraits.contains(.selected))
        let accessories = cell.subviews.flatMap { [$0] + $0.subviews }.compactMap { $0 as? _UICellAccessoryView }
        #expect(!accessories.isEmpty && accessories.allSatisfy { !$0.isAccessibilityElement })
        cell.accessories = [.outlineDisclosure()]
        w.layoutIfNeeded()
        let outline = try #require(cell.subviews.flatMap { [$0] + $0.subviews }.compactMap { $0 as? _UICellAccessoryView }.first)
        #expect(outline.isAccessibilityElement && outline.accessibilityLabel == "Expand")
        #expect(outline.accessibilityTraits.contains(.button))
        w.isHidden = true
    }

    /// A view with a context menu offers "Show Menu" among its actions (TalkBack has no long press), and
    /// so does a label that's the only element of a card with the interaction.
    @Test func contextMenusAreReachableAsACustomAction() throws {
        final class Menu: NSObject, UIContextMenuInteractionDelegate {
            func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
                UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in UIMenu(children: [UIAction(title: "Share") { _ in }]) }
            }
        }
        install()
        let w = window()
        let card = UIView(frame: CGRect(x: 20, y: 100, width: 200, height: 120))
        let label = UILabel(frame: CGRect(x: 10, y: 10, width: 180, height: 30))
        label.text = "Photo card"
        card.addSubview(label)
        let menu = Menu()
        card.addInteraction(UIContextMenuInteraction(delegate: menu))
        w.addSubview(card)
        w.layoutIfNeeded()
        let actions = _AccessibilityActions.customActions(of: label)
        #expect(actions.map(\.name) == ["Show Menu"])
        _AccessibilityActions.perform(.custom(0), on: label)
        #expect(_MenuPresentation.active.contains { !$0.isDismissing })
        _MenuPresentation.dismissAll(animated: false)
        // A plain label has none.
        let other = UILabel(frame: CGRect(x: 20, y: 300, width: 100, height: 30))
        other.text = "Plain"
        w.addSubview(other)
        #expect(_AccessibilityActions.customActions(of: other).isEmpty)
        w.isHidden = true
    }

    // MARK: Symbols

    /// moon.fill is a crescent: solid on its left, empty where the cutting circle bites out the upper right.
    @Test func moonFillIsACrescent() throws {
        let drawing = try #require(_Symbols.drawing(named: "moon.fill"))
        let (cg, _) = try #require(_Symbols.render(drawing, configuration: UIImage.SymbolConfiguration(pointSize: 20)))
        let px = cg.bitmap.pixels, w = cg.width, h = cg.height
        func alpha(_ gx: CGFloat, _ gy: CGFloat) -> UInt8 {
            let x = Int(gx / 24 * CGFloat(w)), y = Int(gy / 24 * CGFloat(h))
            return px[(y * w + x) * 4 + 3]
        }
        #expect(alpha(5, 12) > 200)      // the crescent's thick left side
        #expect(alpha(12, 19) > 200)     // its lower edge
        #expect(alpha(15, 9) < 30)       // the bite, inside the disc
        #expect(alpha(17, 12) < 30)
    }

    // MARK: Animations without frames

    /// While an animator is paused (the frameless fallback then stops polling for it), a new animation
    /// still ends on time without frames. (The fallback's own state isn't checked here: animations
    /// that other tests left running keep it awake.)
    @Test func aPausedAnimatorLeavesOtherAnimationsEndingWithoutFrames() async throws {
        install()
        let w = window()
        let v = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        w.addSubview(v)
        let animator = UIViewPropertyAnimator(duration: 0.3, curve: .linear) { v.alpha = 0 }
        animator.startAnimation()
        animator.pauseAnimation()
        try await Task.sleep(for: .milliseconds(400))
        // A new animation wakes it again, and ends on time.
        let other = UIView(frame: CGRect(x: 0, y: 60, width: 50, height: 50))
        w.addSubview(other)
        var done = false
        UIView.animate(withDuration: 0.1, animations: { other.alpha = 0.5 }) { _ in done = true }
        try await Task.sleep(for: .milliseconds(600))
        #expect(done)
        animator.stopAnimation(true)
        w.isHidden = true
    }

    // MARK: Touches during UIKit's own animations

    /// A sheet that's snapping to a detent still takes touches (iOS lets a settling sheet be caught), rather
    /// than passing them to the presenter below.
    @Test func aSheetTakesTouchesWhileItChangesDetent() throws {
        install()
        let presenter = UIViewController()
        let w = window(presenter)
        let sheetVC = UIViewController()
        let sheet = try #require(sheetVC.sheetPresentationController)
        sheet.detents = [.medium(), .large()]
        sheet.largestUndimmedDetentIdentifier = .medium
        presenter.present(sheetVC, animated: false)
        w.layoutIfNeeded()
        sheet.animateChanges { sheet.selectedDetentIdentifier = .large }
        let p = sheetVC.view.convert(CGPoint(x: sheetVC.view.bounds.midX, y: sheetVC.view.bounds.midY), to: w)
        let hit = try #require(w.hitTest(p, with: nil))
        #expect(hit.isDescendant(of: sheetVC.view))
        w.isHidden = true
    }

    /// Tapping a switch again while its knob still slides toggles it back.
    @Test func controlsTakeTouchesWhileTheyAnimate() {
        install()
        let w = window()
        let s = UISwitch(frame: CGRect(x: 20, y: 100, width: 51, height: 31))
        w.addSubview(s)
        w.layoutIfNeeded()
        s.setOn(true, animated: true)
        let knobs = s.subviews.filter { $0._isInteractionBlockedByAnimation }
        #expect(knobs.isEmpty)
        w.isHidden = true
    }

    /// The Animation demo's playground (which showed nothing on the device because the demo started it
    /// before the playground had a size): behaviors added empty, items dropped in later with a rotation.
    @Test func droppedItemsFallAndStayInsideTheBoundary() {
        let playground = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 260))
        let animator = UIDynamicAnimator(referenceView: playground)
        let gravity = UIGravityBehavior(items: [])
        let collision = UICollisionBehavior(items: [])
        collision.translatesReferenceBoundsIntoBoundary = true
        let bounce = UIDynamicItemBehavior(items: [])
        bounce.elasticity = 0.5
        bounce.friction = 0.3
        animator.addBehavior(gravity)
        animator.addBehavior(collision)
        animator.addBehavior(bounce)
        var items: [UIView] = []
        for i in 1...6 {
            let size = CGFloat([36, 44, 52][i % 3])
            let item = UIView(frame: CGRect(x: 0, y: 0, width: size, height: size))
            item.center = CGPoint(x: 30 + CGFloat((i * 53) % 260), y: 30)
            item.transform = CGAffineTransform(rotationAngle: CGFloat(i) * 0.4)
            playground.addSubview(item)
            gravity.addItem(item)
            collision.addItem(item)
            bounce.addItem(item)
            animator.updateItem(usingCurrentState: item)
            items.append(item)
        }
        // Driven by the display link, as on the device.
        advance(5)
        for item in items {
            #expect(item.center.x.isFinite && item.center.y.isFinite)
            #expect(playground.bounds.insetBy(dx: -2, dy: -2).contains(item.center))
            #expect(item.center.y > 150)
        }
        animator.removeAllBehaviors()
    }
}
}
