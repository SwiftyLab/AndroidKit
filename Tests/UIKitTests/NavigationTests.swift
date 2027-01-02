import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

@MainActor private final class Tracked: UIViewController {
    var log: [String] = []
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); log.append("willAppear") }
    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); log.append("didAppear") }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); log.append("willDisappear") }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); log.append("didDisappear") }
}

@MainActor private final class NavDelegate: NSObject, UINavigationControllerDelegate {
    var log: [String] = []
    func navigationController(_ navigationController: UINavigationController, willShow viewController: UIViewController, animated: Bool) {
        log.append("willShow \(viewController.title ?? "")")
    }
    func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) {
        log.append("didShow \(viewController.title ?? "")")
    }
}

@MainActor private final class ListController: UIViewController {
    let scrollView = UIScrollView()
    override func loadView() {
        scrollView.contentSize = CGSize(width: 400, height: 3000)
        view = scrollView
    }
}

@MainActor private final class Updater: NSObject, UISearchResultsUpdating, UISearchControllerDelegate {
    var texts: [String] = []
    var events: [String] = []
    func updateSearchResults(for searchController: UISearchController) { texts.append(searchController.searchBar.text ?? "") }
    func willPresentSearchController(_ searchController: UISearchController) { events.append("willPresent") }
    func willDismissSearchController(_ searchController: UISearchController) { events.append("willDismiss") }
}

@MainActor private final class TabHost: UIViewController, _BottomBarHosting {
    var hidden: [Bool] = []
    func _navigationController(_ navigationController: UINavigationController, setsBottomBarHidden hidden: Bool, animated: Bool) {
        self.hidden.append(hidden)
    }
}

@MainActor private final class CancelWatcher: NSObject, UISearchBarDelegate {
    var cancels = 0
    func searchBarCancelButtonClicked(_ searchBar: UISearchBar) { cancels += 1 }
}

@MainActor private final class TopAttached: NSObject, UINavigationBarDelegate {
    func position(for bar: any UIBarPositioning) -> UIBarPosition { .topAttached }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct NavigationTests {
    private func window() -> UIWindow {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        return window
    }

    private func titled(_ title: String) -> UIViewController {
        let vc = UIViewController()
        vc.title = title
        return vc
    }

    private func settle() async throws { try await Task.sleep(nanoseconds: 600_000_000) }

    // MARK: Stack

    @Test func pushAndPopManageContainmentAndAppearance() async throws {
        let w = window()
        let root = Tracked(), next = Tracked()
        let nav = UINavigationController(rootViewController: root)
        w.rootViewController = nav
        w.layoutIfNeeded()
        root.log.removeAll()
        nav.pushViewController(next, animated: false)
        #expect(nav.viewControllers == [root, next])
        #expect(nav.topViewController === next)
        #expect(next.parent === nav)
        #expect(next.navigationController === nav)
        #expect(root.log == ["willDisappear", "didDisappear"])
        #expect(next.log == ["willAppear", "didAppear"])
        #expect(root.view.superview == nil)
        let popped = nav.popViewController(animated: false)
        #expect(popped === next)
        #expect(next.parent == nil)
        #expect(nav.viewControllers == [root])
        #expect(nav.popViewController(animated: false) == nil)
    }

    @Test func aPushedViewLoadsBeforeTheTopControllerHearsItWillDisappear() {
        final class Noting: UIViewController {
            var note: (String) -> Void = { _ in }
            override func viewDidLoad() { super.viewDidLoad(); note("\(title ?? "").load") }
            override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); note("\(title ?? "").willDisappear") }
        }
        let w = window()
        defer { w.isHidden = true }
        var events: [String] = []
        let first = Noting(), second = Noting()
        first.title = "first"
        second.title = "second"
        first.note = { events.append($0) }
        second.note = { events.append($0) }
        let nav = UINavigationController(rootViewController: first)
        w.rootViewController = nav
        w.layoutIfNeeded()
        events.removeAll()
        nav.pushViewController(second, animated: false)
        // As on iOS, the incoming view loads first: the outgoing controller can read it in viewWillDisappear.
        #expect(events == ["second.load", "first.willDisappear"])
    }

    @Test func popToRootAndPopToReturnWhatTheyRemove() {
        let w = window()
        let a = titled("A"), b = titled("B"), c = titled("C"), d = titled("D")
        let nav = UINavigationController(rootViewController: a)
        w.rootViewController = nav
        nav.setViewControllers([a, b, c, d], animated: false)
        #expect(nav.popToViewController(b, animated: false) == [c, d])
        #expect(nav.viewControllers == [a, b])
        #expect(nav.popToRootViewController(animated: false) == [b])
        #expect(nav.popToRootViewController(animated: false) == [])
    }

    @Test func theDelegateHearsWillShowAndDidShow() async throws {
        let w = window()
        let delegate = NavDelegate()
        let nav = UINavigationController(rootViewController: titled("Root"))
        nav.delegate = delegate
        w.rootViewController = nav
        w.layoutIfNeeded()
        // The stack appearing shows its root, as on iOS.
        #expect(delegate.log == ["willShow Root", "didShow Root"])
        delegate.log.removeAll()
        nav.pushViewController(titled("Detail"), animated: true)
        #expect(delegate.log == ["willShow Detail"])
        try await settle()
        #expect(delegate.log == ["willShow Detail", "didShow Detail"])
    }

    @Test func setViewControllersAnimatedReplacesTheStack() async throws {
        let w = window()
        let a = titled("A"), b = titled("B"), c = titled("C")
        let nav = UINavigationController(rootViewController: a)
        w.rootViewController = nav
        w.layoutIfNeeded()
        nav.setViewControllers([c, b], animated: true)
        #expect(nav.viewControllers == [c, b])
        try await settle()
        #expect(a.parent == nil)
        #expect(b.view.superview === nav.view)
        #expect(nav.navigationBar.items?.map(\.title) == ["C", "B"])
    }

    // MARK: Bar

    @Test func theBarFollowsTheStackAndTheBackTitleFallsBack() {
        let w = window()
        let root = titled("Inbox"), detail = titled("Message")
        let nav = UINavigationController(rootViewController: root)
        w.rootViewController = nav
        nav.pushViewController(detail, animated: false)
        w.layoutIfNeeded()
        #expect(nav.navigationBar.topItem === detail.navigationItem)
        #expect(nav.navigationBar.backItem === root.navigationItem)
        let back = nav.navigationBar._content?.backButton
        #expect(back?._title == "Inbox")
        // An explicit back button title wins.
        root.navigationItem.backButtonTitle = "Mail"
        w.layoutIfNeeded()
        #expect(nav.navigationBar._content?.backButton?._title == "Mail")
        // The minimal display mode, set on the back item as on iOS, shows only the chevron.
        root.navigationItem.backButtonDisplayMode = .minimal
        w.layoutIfNeeded()
        #expect(nav.navigationBar._content?.backButton?._title == nil)
        // A long title falls back to "Back".
        root.navigationItem.backButtonDisplayMode = .default
        root.navigationItem.backButtonTitle = String(repeating: "Very long title ", count: 8)
        w.layoutIfNeeded()
        #expect(nav.navigationBar._content?.backButton?._title == "Back")
    }

    @Test func theSafeAreaMakesRoomForTheBarsAndAdditionalInsets() {
        let w = window()
        let root = UIViewController()
        root.additionalSafeAreaInsets = UIEdgeInsets(top: 10, left: 0, bottom: 0, right: 0)
        root.toolbarItems = [UIBarButtonItem(barButtonSystemItem: .add, target: nil, action: nil)]
        let nav = UINavigationController(rootViewController: root)
        nav.isToolbarHidden = false
        w.rootViewController = nav
        w.layoutIfNeeded()
        let top = w.safeAreaInsets.top
        #expect(root.view.frame == nav.view.bounds)
        #expect(root.view.safeAreaInsets.top == top + 44 + 10)
        #expect(root.view.safeAreaInsets.bottom == w.safeAreaInsets.bottom + 44)
        nav.setNavigationBarHidden(true, animated: false)
        w.layoutIfNeeded()
        #expect(root.view.safeAreaInsets.top == top + 10)
        #expect(nav.navigationBar.isHidden)
    }

    @Test func largeTitlesCollapseAsTheListScrolls() {
        let w = window()
        let list = ListController()
        list.title = "Large"
        let nav = UINavigationController(rootViewController: list)
        nav.navigationBar.prefersLargeTitles = true
        w.rootViewController = nav
        w.layoutIfNeeded()
        let top = w.safeAreaInsets.top
        #expect(abs(nav.navigationBar.frame.height - (44 + 52)) < 0.01)
        #expect(list.scrollView.adjustedContentInset.top == top + 96)
        #expect(list.scrollView.contentOffset.y == -(top + 96))
        #expect(nav.navigationBar._atScrollEdge)
        list.scrollView.contentOffset.y += 30
        #expect(abs(nav.navigationBar.frame.height - (44 + 22)) < 0.01)
        list.scrollView.contentOffset.y += 300
        #expect(abs(nav.navigationBar.frame.height - (44)) < 0.01)
        #expect(!nav.navigationBar._atScrollEdge)
        // Pulling down past the top stretches the large title.
        list.scrollView.contentOffset.y = -(top + 96) - 40
        #expect(abs(nav.navigationBar.frame.height - (96 + 40)) < 0.01)
        // A pushed screen with .never keeps a small title.
        let next = ListController()
        next.navigationItem.largeTitleDisplayMode = .never
        nav.pushViewController(next, animated: false)
        w.layoutIfNeeded()
        #expect(abs(nav.navigationBar.frame.height - (44)) < 0.01)
    }

    @Test func scrollEdgeAppearanceSwitchesWithScrolling() {
        let w = window()
        let list = ListController()
        let nav = UINavigationController(rootViewController: list)
        let edge = UINavigationBarAppearance()
        edge.configureWithOpaqueBackground()
        edge.backgroundColor = .red
        nav.navigationBar.scrollEdgeAppearance = edge
        w.rootViewController = nav
        w.layoutIfNeeded()
        #expect(nav.navigationBar._resolvedAppearance().backgroundColor == .red)
        list.scrollView.contentOffset.y += 100
        #expect(nav.navigationBar._resolvedAppearance().backgroundColor != .red)
        // Appearances are copied when set.
        edge.backgroundColor = .blue
        #expect(nav.navigationBar.scrollEdgeAppearance?.backgroundColor == .red)
    }

    @Test func anItemsAppearanceRestylesTheBarWhenSet() {
        let w = window()
        let list = ListController()
        let nav = UINavigationController(rootViewController: list)
        w.rootViewController = nav
        w.layoutIfNeeded()
        let tinted = UINavigationBarAppearance()
        tinted.configureWithOpaqueBackground()
        tinted.backgroundColor = .red
        tinted.titleTextAttributes = [.foregroundColor: UIColor.white]
        list.navigationItem.standardAppearance = tinted
        list.navigationItem.scrollEdgeAppearance = tinted
        #expect(nav.navigationBar._appliedAppearance?.backgroundColor == .red)
        #expect(nav.navigationBar._appliedAppearance?.titleTextAttributes[.foregroundColor] as? UIColor == .white)
        list.navigationItem.standardAppearance = nil
        list.navigationItem.scrollEdgeAppearance = nil
        #expect(nav.navigationBar._appliedAppearance?.backgroundColor != .red)
    }

    @Test func appearanceCopiesKeepEveryField() {
        let a = UINavigationBarAppearance()
        a.configureWithOpaqueBackground()
        a.backgroundColor = .green
        a.shadowColor = .clear
        a.titleTextAttributes = [.foregroundColor: UIColor.red]
        a.buttonAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor.orange]
        let b: UINavigationBarAppearance = a.copy()
        #expect(b !== a)
        #expect(b.backgroundColor == .green)
        #expect(b.shadowColor == .clear)
        #expect(b.titleTextAttributes[.foregroundColor] as? UIColor == .red)
        #expect(b.buttonAppearance.normal.titleTextAttributes[.foregroundColor] as? UIColor == .orange)
        #expect(b.buttonAppearance !== a.buttonAppearance)
        let transparent = UINavigationBarAppearance()
        transparent.configureWithTransparentBackground()
        #expect(transparent.backgroundColor == nil || transparent.backgroundColor == .clear)
        #expect(transparent.shadowColor == nil || transparent.shadowColor == .clear)
    }

    @Test func nsCopyingGivesTheSameClass() {
        let a = UIToolbarAppearance()
        a.backgroundColor = .yellow
        let b = (a as NSObject).copy() as? UIToolbarAppearance
        #expect(b?.backgroundColor == .yellow)
    }

    @Test func legacyBarPropertiesWriteTheStandardAppearance() {
        let bar = UINavigationBar(frame: CGRect(x: 0, y: 0, width: 400, height: 44))
        bar.barTintColor = .purple
        bar.titleTextAttributes = [.foregroundColor: UIColor.white]
        #expect(bar.standardAppearance.backgroundColor == .purple)
        #expect(bar.standardAppearance.titleTextAttributes[.foregroundColor] as? UIColor == .white)
        bar.isTranslucent = false
        #expect(!bar.isTranslucent)
    }

    @Test func aStandaloneBarPushesAndPopsItems() {
        let bar = UINavigationBar(frame: CGRect(x: 0, y: 0, width: 400, height: 44))
        let a = UINavigationItem(title: "A"), b = UINavigationItem(title: "B")
        bar.pushItem(a, animated: false)
        bar.pushItem(b, animated: false)
        #expect(bar.topItem === b)
        #expect(bar.backItem === a)
        #expect(bar.popItem(animated: false) === b)
        #expect(bar.items?.count == 1)
    }

    // MARK: Bar button items

    @Test func barButtonItemsFireTheirActions() {
        var fired = 0
        let item = UIBarButtonItem(title: "Go", primaryAction: UIAction { _ in fired += 1 })
        let view = item._makeView() as? UIButton
        #expect(view != nil)
        view?.sendActions(for: .touchUpInside)
        #expect(fired == 1)
        item.isEnabled = false
        let disabled = item._makeView() as? UIButton
        #expect(disabled?.isEnabled == false)
        #expect(UIBarButtonItem(barButtonSystemItem: .done, target: nil, action: nil).style == .done)
        #expect((UIBarButtonItem(barButtonSystemItem: .add, target: nil, action: nil)._makeView() as? UIButton)?.currentImage != nil)
        #expect(UIBarButtonItem.fixedSpace(20).width == 20)
    }

    @Test func aCustomViewIsTheItemsView() {
        let custom = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 30))
        let item = UIBarButtonItem(customView: custom)
        #expect(item._makeView() === custom)
    }

    @Test func groupsOwnTheirItems() {
        let a = UIBarButtonItem(title: "A"), b = UIBarButtonItem(title: "B")
        let group = UIBarButtonItemGroup.fixedGroup(items: [a, b])
        #expect(group.barButtonItems == [a, b])
        #expect(a.buttonGroup === group)
        let item = UINavigationItem(title: "T")
        item.trailingItemGroups = [group]
        // Like rightBarButtonItems, trailing-most first.
        #expect(item._trailingItems == [b, a])
    }

    @Test func theRightItemsAreLaidOutFromTheTrailingMargin() {
        let w = window()
        let root = titled("Root")
        let add = UIBarButtonItem(barButtonSystemItem: .add, target: nil, action: nil)
        root.navigationItem.rightBarButtonItem = add
        let nav = UINavigationController(rootViewController: root)
        w.rootViewController = nav
        w.layoutIfNeeded()
        let view = add._view
        #expect(view != nil)
        if let view {
            let frame = view.convert(view.bounds, to: nav.navigationBar)
            #expect(frame.maxX <= 400 - 16 + 10)
            #expect(frame.maxX > 300)
        }
    }

    @Test func editButtonItemTogglesEditing() {
        let vc = UIViewController()
        let item = vc.editButtonItem
        #expect(item === vc.editButtonItem)
        #expect(item.title == "Edit")
        (item._makeView() as? UIButton)?.sendActions(for: .touchUpInside)
        #expect(vc.isEditing)
        #expect(item.title == "Done")
        vc.setEditing(false, animated: false)
        #expect(item.title == "Edit")
    }

    // MARK: Toolbar

    @Test func toolbarItemsFollowTheTopController() throws {
        let w = window()
        let root = UIViewController(), next = UIViewController()
        let share = UIBarButtonItem(barButtonSystemItem: .action, target: nil, action: nil)
        let trash = UIBarButtonItem(barButtonSystemItem: .trash, target: nil, action: nil)
        root.toolbarItems = [share, .flexibleSpace(), trash]
        let nav = UINavigationController(rootViewController: root)
        nav.setToolbarHidden(false, animated: false)
        w.rootViewController = nav
        w.layoutIfNeeded()
        #expect(nav.toolbar.items == root.toolbarItems)
        #expect(nav.toolbar.frame.maxY == 800 - w.safeAreaInsets.bottom)
        // The flexible space pushes the trash to the trailing edge.
        let s = try #require(share._view), t = try #require(trash._view)
        #expect(s.frame.minX < 40)
        #expect(t.frame.maxX > 340)
        nav.pushViewController(next, animated: false)
        #expect(nav.toolbar.items ?? [] == [])
    }

    @Test func aStandaloneToolbarSpreadsFlexibleSpace() throws {
        let bar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 400, height: 44))
        let a = UIBarButtonItem(title: "A"), b = UIBarButtonItem(title: "B")
        bar.items = [.flexibleSpace(), a, .flexibleSpace(), b, .flexibleSpace()]
        bar.layoutIfNeeded()
        let av = try #require(a._view), bv = try #require(b._view)
        #expect(abs((av.center.x - 0) - (400 - bv.center.x)) < 60)
        #expect(av.center.x < bv.center.x)
        #expect(bar.sizeThatFits(CGSize(width: 400, height: 100)).height == 44)
    }

    @Test func hidesBottomBarWhenPushedTellsTheHost() {
        let w = window()
        let host = TabHost()
        let root = UIViewController(), next = UIViewController()
        next.hidesBottomBarWhenPushed = true
        let nav = UINavigationController(rootViewController: root)
        host.addChild(nav)
        host.view.addSubview(nav.view)
        nav.didMove(toParent: host)
        w.rootViewController = host
        w.layoutIfNeeded()
        nav.pushViewController(next, animated: false)
        #expect(host.hidden.last == true)
        nav.popViewController(animated: false)
        #expect(host.hidden.last == false)
    }

    // MARK: Back

    @Test func systemBackPopsThenLetsAndroidHandleIt() async throws {
        let w = window()
        let root = UIViewController(), next = UIViewController()
        let nav = UINavigationController(rootViewController: root)
        w.rootViewController = nav
        nav.pushViewController(next, animated: false)
        w.layoutIfNeeded()
        #expect(nav._handleSystemBack())
        try await settle()
        #expect(nav.viewControllers == [root])
        #expect(!nav._handleSystemBack())
    }

    @Test func systemBackRunsTheBackActionAndRespectsAHiddenBackButton() {
        let w = window()
        let root = UIViewController(), next = UIViewController()
        var ran = false
        next.navigationItem.backAction = UIAction { _ in ran = true }
        let nav = UINavigationController(rootViewController: root)
        w.rootViewController = nav
        nav.pushViewController(next, animated: false)
        #expect(nav._handleSystemBack())
        #expect(ran)
        #expect(nav.viewControllers.count == 2)
        next.navigationItem.backAction = nil
        next.navigationItem.hidesBackButton = true
        #expect(nav._handleSystemBack())
        #expect(nav.viewControllers.count == 2)
    }

    @Test func anEdgeSwipePopsInteractively() async throws {
        let w = window()
        let root = UIViewController(), next = UIViewController()
        next.view.backgroundColor = .white
        let nav = UINavigationController(rootViewController: root)
        w.rootViewController = nav
        nav.pushViewController(next, animated: false)
        w.layoutIfNeeded()
        let driver = ScrollTouchDriver(window: w)
        let id = driver.drag(from: CGPoint(x: 8, y: 400), to: CGPoint(x: 150, y: 400), steps: 10, duration: 0.2, lift: false)
        #expect(next.view.transform.tx > 50)
        #expect(root.view.superview === nav.view)
        // Sliding by a transform doesn't change the safe area, so the content below doesn't shift.
        #expect(root.view.safeAreaInsets.left == 0)
        #expect(next.view.safeAreaInsets.left == 0)
        driver.time += 0.5
        driver.send(id, .moved, CGPoint(x: 150, y: 400))
        driver.time += 0.05
        driver.send(id, .ended, CGPoint(x: 150, y: 400))
        try await settle()
        // Let go slowly before halfway: the pop is cancelled.
        #expect(nav.viewControllers == [root, next])
        #expect(next.view.transform == .identity)
        driver.drag(from: CGPoint(x: 8, y: 400), to: CGPoint(x: 320, y: 400), steps: 10, duration: 0.2)
        try await settle()
        #expect(nav.viewControllers == [root])
    }

    // MARK: Search

    @Test func aSearchControllerActivatesAndUpdatesItsResults() async throws {
        let w = window()
        let list = ListController()
        let search = UISearchController(searchResultsController: nil)
        let updater = Updater()
        search.searchResultsUpdater = updater
        search.delegate = updater
        list.navigationItem.searchController = search
        list.navigationItem.hidesSearchBarWhenScrolling = false
        let nav = UINavigationController(rootViewController: list)
        w.rootViewController = nav
        w.layoutIfNeeded()
        #expect(search.searchBar.superview != nil)
        #expect(abs(nav.navigationBar.frame.height - (44 + 52)) < 0.01)
        #expect(!search.isActive)
        _ = search.searchBar.searchTextField.becomeFirstResponder()
        #expect(search.isActive)
        #expect(updater.events == ["willPresent"])
        #expect(search.searchBar.showsCancelButton)
        search.searchBar.searchTextField.insertText("ab")
        #expect(updater.texts.last == "ab")
        try await settle()
        // The title row hides while searching.
        #expect(abs(nav.navigationBar.frame.height - (52)) < 0.01)
        #expect(search.view.superview === nav.view)
        #expect(nav._handleSystemBack())
        #expect(!search.isActive)
        #expect(updater.events.last == "willDismiss")
        try await settle()
        #expect(abs(nav.navigationBar.frame.height - (44 + 52)) < 0.01)
        #expect(search.view.superview == nil)
    }

    @Test func cancelClearsTheSearch() {
        let w = window()
        let list = ListController()
        let search = UISearchController(searchResultsController: UIViewController())
        let updater = Updater()
        search.searchResultsUpdater = updater
        list.navigationItem.searchController = search
        let nav = UINavigationController(rootViewController: list)
        w.rootViewController = nav
        w.layoutIfNeeded()
        search.isActive = true
        search.searchBar.searchTextField.insertText("x")
        #expect(search.showsSearchResultsController)
        // The bar's own Cancel button, as a tap sends it.
        let cancel = search.searchBar.subviews.compactMap { $0 as? UIButton }.first { $0.title(for: .normal) == "Cancel" }
        #expect(cancel != nil)
        cancel?.sendActions(for: .touchUpInside)
        #expect(!search.isActive)
        #expect(search.searchBar.text == "")
        #expect(updater.texts.last == "")
        #expect(!search.showsSearchResultsController)
    }

    @Test func aTapOnASearchResultSelectsIt() async throws {
        final class Results: UITableViewController, UISearchResultsUpdating {
            var rows: [String] = []
            var selected: [Int] = []
            func updateSearchResults(for searchController: UISearchController) {
                rows = (searchController.searchBar.text ?? "").isEmpty ? [] : (0..<8).map { "Result \($0)" }
                if isViewLoaded { tableView.reloadData() }
            }
            override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count }
            override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
                let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
                cell.textLabel?.text = rows[indexPath.row]
                return cell
            }
            override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) { selected.append(indexPath.row) }
        }
        let w = window()
        let home = UIViewController()
        let results = Results(style: .plain)
        let search = UISearchController(searchResultsController: results)
        search.searchResultsUpdater = results
        home.navigationItem.searchController = search
        home.navigationItem.hidesSearchBarWhenScrolling = false
        home.definesPresentationContext = true
        let nav = UINavigationController(rootViewController: home)
        w.rootViewController = nav
        w.layoutIfNeeded()
        _ = search.searchBar.searchTextField.becomeFirstResponder()
        search.searchBar.searchTextField.insertText("x")
        try await settle()
        w.layoutIfNeeded()
        let row = results.tableView.rectForRow(at: IndexPath(row: 2, section: 0))
        let point = results.tableView.convert(CGPoint(x: row.midX, y: row.midY), to: w)
        let hit = w.hitTest(point, with: nil)
        #expect(hit?.isDescendant(of: results.tableView) == true, "hit \(String(describing: hit))")
        ScrollTouchDriver(window: w).tap(point)
        #expect(results.selected == [2])
        search.isActive = false
    }

    // MARK: Regressions

    @Test func appearanceCopyKeepsItsTypeWithoutAnAnnotation() {
        let a = UINavigationBarAppearance()
        a.titleTextAttributes = [.foregroundColor: UIColor.red]
        let b = a.copy()
        #expect(b !== a)
        #expect(b.titleTextAttributes[.foregroundColor] as? UIColor == .red)
        let t = UIToolbarAppearance().copy()
        #expect(t.buttonAppearance !== UIToolbarAppearance().buttonAppearance)
    }

    @Test func aPlainNavigationItemHasNoTitle() {
        #expect(UINavigationItem().title == nil)
        #expect(UIViewController().navigationItem.title == nil)
    }

    @Test func aHalfCollapsedLargeTitleSnaps() {
        let w = window()
        let list = ListController()
        list.title = "Large"
        let nav = UINavigationController(rootViewController: list)
        nav.navigationBar.prefersLargeTitles = true
        w.rootViewController = nav
        w.layoutIfNeeded()
        let rest = -list.scrollView.adjustedContentInset.top
        var target = CGPoint(x: 0, y: rest + 20)
        nav._trackedScrollViewWillEndDragging(list.scrollView, targetContentOffset: &target)
        #expect(target.y == rest)
        target.y = rest + 30
        nav._trackedScrollViewWillEndDragging(list.scrollView, targetContentOffset: &target)
        #expect(target.y == rest + 52)
        // Past the large title, the content rests where it was flung.
        target.y = rest + 200
        nav._trackedScrollViewWillEndDragging(list.scrollView, targetContentOffset: &target)
        #expect(target.y == rest + 200)
    }

    @Test func aTitleChangeDuringAPushKeepsTheBarsTransition() async throws {
        let w = window()
        let root = titled("Root"), next = titled("Next")
        let nav = UINavigationController(rootViewController: root)
        w.rootViewController = nav
        w.layoutIfNeeded()
        nav.pushViewController(next, animated: true)
        next.title = "Renamed"
        try await settle()
        #expect(nav.navigationBar.topItem === next.navigationItem)
        #expect(nav.navigationBar._content?.titleLabel.text == "Renamed")
    }

    @Test func systemBackPopsTheFrontmostVisibleStack() {
        let w = window()
        // A container showing one of two navigation controllers, like a tab bar controller.
        let container = UIViewController()
        let shownRoot = UIViewController(), shownTop = UIViewController()
        let hiddenRoot = UIViewController(), hiddenTop = UIViewController()
        let shown = UINavigationController(rootViewController: shownRoot)
        let hidden = UINavigationController(rootViewController: hiddenRoot)
        hidden.pushViewController(hiddenTop, animated: false)
        container.addChild(hidden); hidden.didMove(toParent: container)
        container.addChild(shown); shown.didMove(toParent: container)
        w.rootViewController = container
        container.view.addSubview(shown.view)
        w.layoutIfNeeded()
        // Only the hidden tab has something to pop: back leaves it alone.
        #expect(!_AppHost._handleBack(root: container))
        #expect(hidden.viewControllers.count == 2)
        shown.pushViewController(shownTop, animated: false)
        #expect(_AppHost._handleBack(root: container))
        #expect(shown.viewControllers.count == 1)
        #expect(hidden.viewControllers.count == 2)
    }

    @Test func aPushedScreenHidesAnActiveSearchsOverlay() {
        let w = window()
        let list = ListController()
        let search = UISearchController(searchResultsController: UIViewController())
        list.navigationItem.searchController = search
        let nav = UINavigationController(rootViewController: list)
        w.rootViewController = nav
        w.layoutIfNeeded()
        search.isActive = true
        w.layoutIfNeeded()
        #expect(search.view.superview === nav.view && !search.view.isHidden)
        nav.pushViewController(UIViewController(), animated: false)
        w.layoutIfNeeded()
        #expect(search.view.isHidden)
        nav.popViewController(animated: false)
        w.layoutIfNeeded()
        #expect(!search.view.isHidden)
        #expect(search.isActive)
    }

    // MARK: Stack changes during a transition

    @Test func aPopDuringAnAnimatedPushRemovesTheController() async throws {
        let w = window()
        let root = Tracked(), next = Tracked()
        let nav = UINavigationController(rootViewController: root)
        w.rootViewController = nav
        w.layoutIfNeeded()
        nav.pushViewController(next, animated: true)
        #expect(nav.popViewController(animated: true) === next)
        try await settle()
        try await settle()
        #expect(nav.viewControllers == [root])
        #expect(next.parent == nil)
        #expect(!nav.children.contains(next))
        #expect(next.view.superview == nil)
        #expect(root.view.superview === nav.view)
        #expect(next.log == ["willAppear", "didAppear", "willDisappear", "didDisappear"])
    }

    @Test func aPushWhileAnEdgeSwipeFinishesKeepsTheStack() async throws {
        let w = window()
        let root = Tracked(), next = Tracked(), third = Tracked()
        let nav = UINavigationController(rootViewController: root)
        w.rootViewController = nav
        nav.pushViewController(next, animated: false)
        w.layoutIfNeeded()
        next.log.removeAll()
        let driver = ScrollTouchDriver(window: w)
        // Let go past halfway: the pop finishes with an animation, and a push arrives while it runs.
        driver.drag(from: CGPoint(x: 8, y: 400), to: CGPoint(x: 320, y: 400), steps: 10, duration: 0.2)
        nav.pushViewController(third, animated: false)
        try await settle()
        try await settle()
        #expect(nav.viewControllers == [root, third])
        #expect(next.parent == nil)
        #expect(next.view.superview == nil)
        #expect(third.view.superview === nav.view)
        #expect(root.view.superview == nil)
        #expect(nav.navigationBar.topItem === third.navigationItem)
        #expect(next.log == ["willDisappear", "didDisappear"])
    }

    @Test func aPushWhileAnEdgeSwipeCancelsKeepsTheStack() async throws {
        let w = window()
        let root = Tracked(), next = Tracked(), third = Tracked()
        let nav = UINavigationController(rootViewController: root)
        w.rootViewController = nav
        nav.pushViewController(next, animated: false)
        w.layoutIfNeeded()
        next.log.removeAll()
        let driver = ScrollTouchDriver(window: w)
        // Let go slowly before halfway: the pop cancels with an animation, and a push arrives while it runs.
        let id = driver.drag(from: CGPoint(x: 8, y: 400), to: CGPoint(x: 120, y: 400), steps: 10, duration: 0.2, lift: false)
        driver.time += 0.5
        driver.send(id, .moved, CGPoint(x: 120, y: 400))
        driver.time += 0.05
        driver.send(id, .ended, CGPoint(x: 120, y: 400))
        nav.pushViewController(third, animated: false)
        try await settle()
        try await settle()
        #expect(nav.viewControllers == [root, next, third])
        #expect(third.view.superview === nav.view)
        #expect(next.view.superview == nil)
        #expect(root.view.superview == nil)
        #expect(nav.navigationBar.topItem === third.navigationItem)
        // The swipe's disappearance is undone once, then the push hides the screen once.
        #expect(next.log == ["willDisappear", "willAppear", "didAppear", "willDisappear", "didDisappear"])
        #expect(third.log == ["willAppear", "didAppear"])
    }

    @Test func systemBackFinishesAnEdgeSwipeItTookOver() async throws {
        let w = window()
        let root = Tracked(), next = Tracked()
        let nav = UINavigationController(rootViewController: root)
        w.rootViewController = nav
        nav.pushViewController(next, animated: false)
        w.layoutIfNeeded()
        next.log.removeAll()
        root.log.removeAll()
        let driver = ScrollTouchDriver(window: w)
        // Android's back gesture takes the touch (it's cancelled here), then delivers back.
        let id = driver.drag(from: CGPoint(x: 8, y: 400), to: CGPoint(x: 60, y: 400), steps: 5, duration: 0.05, lift: false)
        #expect(next.view.transform.tx > 0)
        driver.send(id, .cancelled, CGPoint(x: 60, y: 400))
        #expect(nav._handleSystemBack())
        try await settle()
        try await settle()
        #expect(nav.viewControllers == [root])
        #expect(next.parent == nil)
        #expect(next.view.superview == nil)
        #expect(root.view.superview === nav.view && root.view.transform == .identity)
        #expect(next.log == ["willDisappear", "didDisappear"])
        #expect(root.log == ["willAppear", "didAppear"])
        // And nothing is left to pop: Android gets the next back.
        #expect(!nav._handleSystemBack())
    }

    // MARK: Items changing in place

    @Test func enablingAnItemUpdatesItsButtonInPlace() {
        let w = window()
        let root = titled("Root")
        let item = UIBarButtonItem(title: "Save", style: .plain, target: nil, action: nil)
        root.navigationItem.rightBarButtonItem = item
        let nav = UINavigationController(rootViewController: root)
        w.rootViewController = nav
        w.layoutIfNeeded()
        let button = item._view as? UIButton
        let content = nav.navigationBar._content
        #expect(button?.isEnabled == true)
        item.isEnabled = false
        #expect(button?.isEnabled == false)
        // The bar's views aren't rebuilt for it (an app may do this on every keystroke).
        #expect(item._view === button)
        #expect(nav.navigationBar._content === content)
        item.isEnabled = false
        item.title = "Save"
        #expect(nav.navigationBar._content === content)
        item.title = "Store"
        w.layoutIfNeeded()
        #expect((item._view as? UIButton)?.currentAttributedTitle?.string == "Store")
        #expect((item._view as? UIButton)?.isEnabled == false)
    }

    @Test func anAnimatedItemChangeDoesNotRemoveViewsPutBackSince() async throws {
        let w = window()
        let root = titled("Root")
        let custom = UIView(frame: CGRect(x: 0, y: 0, width: 30, height: 30))
        let item = UIBarButtonItem(customView: custom)
        root.navigationItem.rightBarButtonItem = item
        let nav = UINavigationController(rootViewController: root)
        w.rootViewController = nav
        w.layoutIfNeeded()
        #expect(custom.superview === nav.navigationBar)
        root.navigationItem.setRightBarButton(nil, animated: true)
        root.navigationItem.rightBarButtonItem = item
        try await settle()
        #expect(custom.superview === nav.navigationBar)
        #expect(custom.alpha == 1)
    }

    // MARK: Right to left

    @Test func aRightToLeftBarMirrorsItsItems() {
        let w = window()
        let root = titled("Root"), next = titled("Next")
        let item = UIBarButtonItem(title: "Save", style: .plain, target: nil, action: nil)
        next.navigationItem.rightBarButtonItem = item
        let nav = UINavigationController(rootViewController: root)
        w.rootViewController = nav
        nav.pushViewController(next, animated: false)
        w.layoutIfNeeded()
        let bar = nav.navigationBar
        let ltrBack = try! #require(bar._content?.backButton).frame
        let ltrItem = try! #require(item._view).frame
        #expect(ltrBack.minX < 20 && ltrItem.maxX > 370)
        bar.semanticContentAttribute = .forceRightToLeft
        w.layoutIfNeeded()
        let back = try! #require(bar._content?.backButton)
        let rtlItem = try! #require(item._view).frame
        #expect(back.frame.maxX == 400 - ltrBack.minX)
        #expect(rtlItem.minX == 400 - ltrItem.maxX)
        // The chevron points the other way, at the trailing (right) end of the button.
        #expect(back._isMirrored)
    }

    @Test func aRightToLeftBarPutsTheLargeTitleOnTheRight() {
        let w = window()
        let root = titled("Fruits")
        let nav = UINavigationController(rootViewController: root)
        nav.navigationBar.prefersLargeTitles = true
        w.rootViewController = nav
        w.layoutIfNeeded()
        let label = try! #require(nav.navigationBar._content?.largeTitleLabel)
        let ltr = label.frame
        // Framed to its text, from the leading margin.
        #expect(ltr.minX == 20 && ltr.width < 200 && ltr.width > 40)
        nav.navigationBar.semanticContentAttribute = .forceRightToLeft
        w.layoutIfNeeded()
        let rtl = try! #require(nav.navigationBar._content?.largeTitleLabel).frame
        #expect(rtl.maxX == 380 && rtl.width == ltr.width)
    }

    @Test func aTitleAndItsSubtitleAreCenteredOverEachOther() {
        let w = window()
        let root = titled("A")
        root.navigationItem.subtitle = "A much longer subtitle"
        let nav = UINavigationController(rootViewController: root)
        w.rootViewController = nav
        w.layoutIfNeeded()
        let content = try! #require(nav.navigationBar._content)
        let title = content.titleLabel.frame, subtitle = try! #require(content.subtitleLabel).frame
        #expect(title.width < subtitle.width)
        #expect(abs(title.midX - 200) <= 0.5)
        #expect(abs(subtitle.midX - 200) <= 0.5)
    }

    // MARK: More regressions

    @Test func aHiddenBarItemComesBackWhenShown() {
        let w = window()
        let root = titled("Root")
        let item = UIBarButtonItem(title: "Edit", style: .plain, target: nil, action: nil)
        item.isHidden = true
        root.navigationItem.rightBarButtonItem = item
        let tool = UIBarButtonItem(title: "Tool", style: .plain, target: nil, action: nil)
        tool.isHidden = true
        root.toolbarItems = [tool]
        let nav = UINavigationController(rootViewController: root)
        nav.isToolbarHidden = false
        w.rootViewController = nav
        w.layoutIfNeeded()
        #expect(item._view?.superview == nil)
        #expect(tool._view?.superview == nil)
        item.isHidden = false
        tool.isHidden = false
        w.layoutIfNeeded()
        #expect(item._view?.superview === nav.navigationBar)
        #expect(tool._view?.superview === nav.toolbar)
        item.isHidden = true
        tool.isHidden = true
        #expect(item._view?.superview == nil)
        #expect(tool._view?.superview == nil)
    }

    @Test func systemBackCancelsASearchLikeTheCancelButton() {
        let w = window()
        let list = ListController()
        let search = UISearchController(searchResultsController: nil)
        let updater = Updater()
        let watcher = CancelWatcher()
        search.searchResultsUpdater = updater
        search.searchBar.delegate = watcher
        list.navigationItem.searchController = search
        let nav = UINavigationController(rootViewController: list)
        w.rootViewController = nav
        w.layoutIfNeeded()
        search.isActive = true
        search.searchBar.searchTextField.insertText("ap")
        #expect(nav._handleSystemBack())
        #expect(!search.isActive)
        #expect(search.searchBar.text == "")
        #expect(updater.texts.last == "")
        #expect(watcher.cancels == 1)
    }

    @Test func changingTheBarsOwnAppearanceInPlaceRestylesIt() {
        let w = window()
        let list = ListController()
        list.title = "List"
        let nav = UINavigationController(rootViewController: list)
        w.rootViewController = nav
        w.layoutIfNeeded()
        list.scrollView.contentOffset.y += 200
        w.layoutIfNeeded()
        #expect(!nav.navigationBar._atScrollEdge)
        // As on iOS, the object the getter returns is the bar's: changing it restyles the bar.
        nav.navigationBar.standardAppearance.backgroundColor = .red
        nav.navigationBar.standardAppearance.titleTextAttributes = [.foregroundColor: UIColor.green]
        w.layoutIfNeeded()
        #expect(nav.navigationBar._appliedAppearance?.backgroundColor == .red)
        #expect(nav.navigationBar._content?.titleLabel.attributedText?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor == .green)
        // A button appearance nested inside it, too.
        list.navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Save", style: .plain, target: nil, action: nil)
        w.layoutIfNeeded()
        nav.navigationBar.standardAppearance.buttonAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor.orange]
        w.layoutIfNeeded()
        let button = list.navigationItem.rightBarButtonItem?._view as? UIButton
        #expect(button?.attributedTitle(for: .normal)?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor == .orange)
        // And an item's own copy.
        let tinted = UINavigationBarAppearance()
        tinted.configureWithOpaqueBackground()
        list.navigationItem.standardAppearance = tinted
        list.navigationItem.standardAppearance?.backgroundColor = .blue
        w.layoutIfNeeded()
        #expect(nav.navigationBar._appliedAppearance?.backgroundColor == .blue)
        // The original passed in stays separate.
        tinted.backgroundColor = .yellow
        w.layoutIfNeeded()
        #expect(nav.navigationBar._appliedAppearance?.backgroundColor == .blue)
    }

    @Test func changingTheToolbarsOwnAppearanceInPlaceRestylesIt() {
        let bar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 400, height: 44))
        bar.scrollEdgeAppearance = UIToolbarAppearance()
        bar.scrollEdgeAppearance?.backgroundColor = .purple
        bar.layoutIfNeeded()
        #expect(bar._resolvedAppearance().backgroundColor == .purple)
        #expect(bar._background.subviews.first?.backgroundColor == .purple)
    }

    @Test func anItemChangeDuringAPushKeepsTheOutgoingTitleFading() async throws {
        let w = window()
        let root = titled("Root"), next = titled("Next")
        let nav = UINavigationController(rootViewController: root)
        w.rootViewController = nav
        w.layoutIfNeeded()
        let before = try #require(nav.navigationBar._content)
        nav.pushViewController(next, animated: true)
        next.navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Save", style: .plain, target: nil, action: nil)
        // The root's title is still in the bar, fading out with the transition.
        #expect(before.titleLabel.superview === nav.navigationBar)
        try await settle()
        #expect(before.titleLabel.superview == nil)
        #expect(nav.navigationBar._content?.titleLabel.text == "Next")
    }

    @Test func talkBackSkipsTheContentAnActiveSearchCovers() {
        let w = window()
        let list = ListController()
        let search = UISearchController(searchResultsController: UIViewController())
        search.obscuresBackgroundDuringPresentation = false
        list.navigationItem.searchController = search
        let nav = UINavigationController(rootViewController: list)
        w.rootViewController = nav
        w.layoutIfNeeded()
        search.isActive = true
        // Nothing covers the list until results show.
        #expect(!list.view.accessibilityElementsHidden)
        search.searchBar.searchTextField.insertText("a")
        #expect(list.view.accessibilityElementsHidden)
        search._cancel()
        #expect(!list.view.accessibilityElementsHidden)
    }

    @Test func aStandaloneTopAttachedBarReachesUpBehindTheStatusBar() {
        let delegate = TopAttached()
        let bar = UINavigationBar(frame: CGRect(x: 0, y: 40, width: 400, height: 44))
        bar.delegate = delegate
        bar.items = [UINavigationItem(title: "Sheet")]
        bar.layoutIfNeeded()
        #expect(bar._background.frame.minY == -40)
        #expect(bar._background.frame.height == 84)
    }
}
}
