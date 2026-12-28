import Foundation
import Testing
@testable import UIKit

/// Drive a stack as a child of a tab bar, with the actual window, gesture recognizers and containment callbacks.
extension SharedStateTests {
@MainActor @Suite struct ControllerJourneyTests {
    private func mount(_ root: UIViewController, width: CGFloat = 400, height: CGFloat = 800) -> UIWindow {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: height))
        window.rootViewController = root
        window.isHidden = false
        window.layoutIfNeeded()
        return window
    }

    @Test func compactTabOrderAndSelectionSurviveBatchUpdates() throws {
        final class Delegate: NSObject, UITabBarControllerDelegate {
            var hidden: [String] = []
            var attempted: [String] = []
            func tabBarController(_ tabBarController: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
                attempted.append(tab.identifier)
                return tab.identifier != "locked"
            }
            func tabBarController(_ tabBarController: UITabBarController, visibilityDidChangeFor tabs: [UITab]) {
                hidden += tabs.map(\.identifier)
            }
        }

        let tabs = UITabBarController()
        tabs.traitOverrides.horizontalSizeClass = .compact
        let delegate = Delegate()
        tabs.delegate = delegate
        let library = UITab(title: "Library", image: nil, identifier: "library")
        let locked = UITab(title: "Locked", image: nil, identifier: "locked")
        let news = UITab(title: "News", image: nil, identifier: "news")
        tabs.tabs = [library, locked, news]
        let window = mount(tabs)
        defer { window.isHidden = true }
        tabs.performBatchUpdates {
            tabs.compactTabIdentifiers = ["news", "library", "missing", "locked"]
            tabs.setProminentTabIdentifier("news", animated: false)
            #expect(tabs.tabBar.items?.first?.title == "Library")
        }
        window.layoutIfNeeded()
        #expect(tabs.tabs.first === library && tabs.selectedTab === library)
        #expect(tabs.selectedIndex == 1 && tabs.prominentTabIdentifier == "news")
        #expect(tabs.tabBar.items?.map(\.title) == ["News", "Library", "Locked"])
        let newsFrame = try #require(news.frame(in: window))
        let lockedFrame = try #require(locked.frame(in: window))
        #expect(news.hasVisiblePlacement && newsFrame.maxX < lockedFrame.minX)
        news.title = "Latest"
        news.badgeValue = "4"
        news.accessibilityIdentifier = "headlines"
        let item = try #require(tabs.tabBar.items?.first)
        #expect(item.title == "Latest" && item.badgeValue == "4" && item.accessibilityIdentifier == "headlines")
        let driver = ScrollTouchDriver(window: window)
        driver.tap(CGPoint(x: lockedFrame.midX, y: lockedFrame.midY))
        #expect(delegate.attempted == ["locked"] && tabs.selectedTab === library)
        #expect(tabs.tabBar.selectedItem === tabs.tabBar.items?[1])
        driver.tap(CGPoint(x: newsFrame.midX, y: newsFrame.midY))
        #expect(delegate.attempted == ["locked", "news"] && tabs.selectedTab === news)
        news.isHidden = true
        #expect(!news.hasVisiblePlacement)
        #expect(delegate.hidden == ["news"] && tabs.selectedTab === library)
        tabs.selectedTab = news
        #expect(tabs.selectedTab === library)
        tabs.tabs = []
        #expect(tabs.selectedViewController == nil && tabs.selectedIndex == NSNotFound)
        #expect(library.tabBarController == nil && library.viewController?.parent == nil)
    }

    @Test func tabGroupRoutesToTheRequestedChildAndReplacesItsStack() throws {
        let drafts = UITab(title: "Drafts", image: nil, identifier: "drafts")
        let sent = UITab(title: "Sent", image: nil, identifier: "sent")
        let group = UITabGroup(title: "Mail", image: nil, identifier: "mail", children: [drafts, sent])
        group.displayOrderIdentifiers = ["sent"]
        let tabs = UITabBarController(tabs: [UITab(title: "Start", image: nil, identifier: "start"), group])
        let window = mount(tabs)
        defer { window.isHidden = true }
        let stack = try #require(group.managingNavigationController)
        #expect(group.displayOrder.map(\.identifier) == ["sent", "drafts"])
        #expect(stack.topViewController === sent.viewController)
        #expect(tabs.tab(forIdentifier: "drafts") === drafts && tabs.tab(forIdentifier: "unknown") == nil)
        tabs.selectedTab = drafts
        #expect(tabs.selectedTab === drafts && group.selectedChild === drafts)
        #expect(drafts.managingTabGroup === group && !drafts.hasVisiblePlacement)
        #expect(stack.topViewController === drafts.viewController && stack.view.window === window)
        #expect(tabs.childForStatusBarStyle === stack && tabs.childForStatusBarHidden === stack)
        group.defaultChildIdentifier = "sent"
        drafts.isHidden = true
        #expect(group.selectedChild == nil && stack.topViewController === sent.viewController)
        drafts.isHidden = false
        tabs.selectedTab = drafts
        group.children = [sent]
        #expect(drafts.parent == nil && drafts.viewController?.parent == nil)
        #expect(stack.topViewController === sent.viewController)
        #expect(group.selectedChild == nil && tabs.selectedTab === group)
    }

    @Test func tabBarAccessoryAndScrollViewTrackTheSelectedController() throws {
        let first = UIViewController(), second = UIViewController()
        let tabs = UITabBarController()
        tabs.viewControllers = [first, second]
        let window = mount(tabs)
        defer { window.isHidden = true }
        let scroll = UIScrollView(frame: first.view.bounds)
        first.view.addSubview(scroll)
        first.setContentScrollView(scroll, for: .bottom)
        #expect(tabs.contentScrollView(for: .bottom) === scroll)
        let override = UIScrollView()
        tabs.setContentScrollView(override, for: .bottom)
        #expect(tabs.contentScrollView(for: .bottom) === override)
        tabs.setContentScrollView(nil, for: .bottom)
        let guide = tabs.contentLayoutGuide
        let inset = first.view.safeAreaInsets.bottom
        let player = UILabel()
        player.text = "Playing"
        tabs.setBottomAccessory(UITabAccessory(contentView: player), animated: true)
        window.layoutIfNeeded()
        #expect(tabs.contentLayoutGuide === guide && guide.owningView === tabs.view)
        #expect(guide.layoutFrame.maxY == tabs.tabBar.frame.minY)
        #expect(player.window === window && player.bounds.height > 0)
        #expect(player.convert(player.bounds, to: tabs.view).maxY < tabs.tabBar.frame.minY)
        #expect(first.view.safeAreaInsets.bottom >= inset + player.bounds.height)
        tabs.selectedIndex = 1
        #expect(tabs.contentScrollView(for: .bottom) == nil)
        tabs.setBottomAccessory(nil, animated: false)
        #expect(player.superview == nil)
        tabs.isTabBarHidden = true
        window.layoutIfNeeded()
        #expect(tabs.isTabBarHidden && guide.layoutFrame == tabs.view.bounds)
        #expect(second.view.safeAreaInsets.bottom == 0)
    }

    @Test func choosingAnOverflowRowAsksTheDelegateAndReturnsThroughMore() throws {
        final class Delegate: NSObject, UITabBarControllerDelegate {
            var allowed = false
            var chosen: [UIViewController] = []
            func tabBarController(_ tabBarController: UITabBarController, shouldSelect viewController: UIViewController) -> Bool {
                allowed
            }
            func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
                chosen.append(viewController)
            }
        }

        let tabs = UITabBarController()
        let controllers = (0..<7).map { index in
            let controller = UIViewController()
            controller.title = "Folder \(index)"
            return controller
        }
        tabs.viewControllers = controllers
        let window = mount(tabs)
        defer { window.isHidden = true }
        let more = tabs.moreNavigationController
        tabs.selectedViewController = more
        window.layoutIfNeeded()
        let table = try #require(more.topViewController?.view as? UITableView)
        let path = IndexPath(row: 1, section: 0)
        let cell = try #require(table.cellForRow(at: path))
        #expect(cell.textLabel?.text == "Folder 5")
        let center = cell.convert(CGPoint(x: 60, y: cell.bounds.midY), to: window)
        let driver = ScrollTouchDriver(window: window)
        let delegate = Delegate()
        tabs.delegate = delegate
        driver.tap(center)
        #expect(delegate.chosen.isEmpty && more.viewControllers.count == 1)
        delegate.allowed = true
        driver.tap(center)
        #expect(delegate.chosen == [controllers[5]])
        #expect(more.topViewController === controllers[5] && tabs.selectedIndex == 5)
        let moreItem = try #require(tabs.tabBar.items?.last)
        tabs.tabBar(tabs.tabBar, didSelect: moreItem)
        #expect(tabs.selectedViewController === more && more.viewControllers.count == 1)
    }

    @Test func centeredTabItemsMoveWithLayoutDirectionAndFallBackToFill() throws {
        let host = UIViewController()
        let window = mount(host, width: 900, height: 420)
        defer { window.isHidden = true }
        let bar = UITabBar(frame: CGRect(x: 0, y: 300, width: 900, height: 60))
        bar.traitOverrides.horizontalSizeClass = .regular
        bar.isTranslucent = false
        bar.itemPositioning = .centered
        bar.itemWidth = 100
        bar.itemSpacing = 20
        let types: [UITabBarItem.SystemItem] = [.recents, .search, .contacts, .bookmarks, .downloads, .mostViewed]
        let items = types.enumerated().map { UITabBarItem(tabBarSystemItem: $0.element, tag: $0.offset) }
        let first = items[0]
        #expect(first.frame(in: bar) == nil)
        host.view.addSubview(bar)
        bar.setItems(items, animated: true)
        bar.selectedItem = first
        bar.selectionIndicatorImage = items[1].image
        bar.layoutIfNeeded()
        #expect(items.allSatisfy { $0.image != nil && $0.frame(in: bar) != nil })
        let leading = try #require(first.frame(in: bar))
        let second = try #require(items[1].frame(in: bar))
        #expect(leading.width == 100 && second.minX - leading.maxX == 20)
        #expect(bar.intrinsicContentSize.height == bar.sizeThatFits(bar.bounds.size).height)
        bar.semanticContentAttribute = .forceRightToLeft
        bar.setNeedsLayout()
        bar.layoutIfNeeded()
        #expect(first.frame(in: bar)?.maxX == bar.bounds.width - leading.minX)
        bar.traitOverrides.verticalSizeClass = .compact
        first.landscapeImagePhone = items[2].image
        first.landscapeImagePhoneInsets = UIEdgeInsets(top: 2, left: 1, bottom: 2, right: 1)
        first.largeContentSizeImageInsets = first.landscapeImagePhoneInsets
        bar.itemWidth = 200
        bar.layoutIfNeeded()
        #expect(first.largeContentSizeImageInsets.left == 1)
        #expect(first.frame(in: bar)?.width == bar.bounds.width / CGFloat(items.count))
        bar.itemWidth = 0
        bar.layoutIfNeeded()
        let fitted = try #require(first.frame(in: bar))
        #expect(fitted.width > 0)
    }
}
}
