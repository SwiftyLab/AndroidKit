import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct OverflowNavigationJourneyTests {
        private final class SidebarDelegate: NSObject, UITabBarController.Sidebar.Delegate {}

        @Test func promotingAnOverflowTabReturnsItsEntireNavigationStack() throws {
            useTestFonts()
            let tabs = UITabBarController()
            let home = UIViewController()
            home.title = "Stations"
            let itinerary = UIViewController()
            itinerary.title = "Itinerary"
            let ticket = UIViewController()
            ticket.title = "Ticket"
            let history = UINavigationController(rootViewController: itinerary)
            history.pushViewController(ticket, animated: false)
            let others = (0..<8).map { number in
                let page = UIViewController()
                page.title = "Route \(number)"
                return page
            }
            tabs.viewControllers = [home] + others + [history]
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 840))
            window.isHidden = false
            window.rootViewController = tabs
            defer { window.isHidden = true }
            window.layoutIfNeeded()
            let more = tabs.moreNavigationController
            let overflowList = try #require(more.viewControllers.first)
            tabs.selectedViewController = more
            window.layoutIfNeeded()
            #expect(tabs.selectedViewController === more && tabs.selectedIndex == NSNotFound)
            #expect(overflowList.view.window === window)
            tabs.selectedViewController = history
            #expect(history.viewControllers.isEmpty)
            #expect(more.viewControllers == [overflowList, itinerary, ticket])
            #expect(more.navigationBar.topItem === ticket.navigationItem)
            tabs.selectedViewController = UIViewController()
            #expect(tabs.selectedViewController === history)
            let detail = UIViewController()
            detail.title = "Platform"
            more.pushViewController(detail, animated: false)
            tabs.setViewControllers([home, history], animated: false)
            window.layoutIfNeeded()
            #expect(tabs.selectedIndex == 1 && history.topViewController === detail)
            #expect(history.viewControllers == [itinerary, ticket, detail] && more.viewControllers == [overflowList])
            #expect(detail.navigationController === history && history.view.window === window)
            tabs.viewControllers = [home]
            #expect(history.parent == nil && tabs.selectedViewController === home)
            tabs.viewControllers = nil
            #expect(home.parent == nil && tabs.selectedViewController == nil && tabs.selectedIndex == NSNotFound)
        }

        @Test func sidebarPreferencesSurviveSwitchingBetweenCompactTabs() {
            useTestFonts()
            let departures = UITab(title: "Departures", image: nil, identifier: "departures")
            let alerts = UITab(title: "Alerts", image: nil, identifier: "alerts")
            let controller = UITabBarController(tabs: [departures, alerts])
            let observer = SidebarDelegate()
            let sidebar = controller.sidebar
            sidebar.delegate = observer
            var header = UIListContentConfiguration.header()
            header.text = "Local lines"
            var footer = UIListContentConfiguration.footer()
            footer.text = "Updated"
            sidebar.headerContentConfiguration = header
            sidebar.footerContentConfiguration = footer
            let status = UIView()
            sidebar.bottomBarView = status
            let actions = UIDeferredMenuElement { done in done([UIAction(title: "Refresh") { _ in }]) }
            sidebar.navigationOverflowItems = actions
            sidebar.preferredPlacement = .sidebar
            sidebar.preferredLayout = .tile
            controller.mode = .tabSidebar
            controller.customizationIdentifier = "mobile"
            controller.prominentTabIdentifier = alerts.identifier
            controller.tabBarMinimizeBehavior = .onScrollDown
            controller.compactTabIdentifiers = [departures.identifier, alerts.identifier]
            controller.selectedTab = alerts
            controller.mode = .tabBar
            #expect(controller.selectedTab === alerts && controller.sidebar === sidebar)
            #expect(!sidebar.isAvailable && sidebar.delegate === observer && sidebar.bottomBarView === status)
            #expect(sidebar.preferredLayout == .tile && sidebar.preferredPlacement == .sidebar)
            #expect(sidebar.navigationOverflowItems === actions && controller.prominentTabIdentifier == alerts.identifier)
            #expect((sidebar.headerContentConfiguration as? UIListContentConfiguration)?.text == header.text)
            #expect((sidebar.footerContentConfiguration as? UIListContentConfiguration)?.text == footer.text)
        }
    }
}
