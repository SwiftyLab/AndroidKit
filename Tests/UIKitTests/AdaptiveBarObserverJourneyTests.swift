import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct AdaptiveBarObserverJourneyTests {
        private final class Delegate: NSObject, UIToolbarDelegate, UITableViewDelegate {}

        private func host(_ root: UIViewController, wide: Bool = false) -> UIWindow {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: wide ? 1200 : 400, height: 800))
            root.traitOverrides.horizontalSizeClass = wide ? .regular : .compact
            window.isHidden = false
            window.rootViewController = root
            window.layoutIfNeeded()
            return window
        }

        @Test func replacingGroupsUpdatesTheVisibleNavigationItemAndToolbarOrder() {
            let root = UIViewController()
            let navigation = UINavigationController(rootViewController: root)
            let window = host(navigation)
            defer { window.isHidden = true }
            let item = root.navigationItem
            func button(_ label: String) -> UIBarButtonItem {
                UIBarButtonItem(title: label, style: .plain, target: nil, action: nil)
            }
            let all = button("All"), next = button("Next"), previous = button("Previous")
            let recent = button("Recent"), detail = button("Details")
            let group = UIBarButtonItemGroup.fixedGroup(items: [all])
            item.leadingItemGroups = [group]
            item.centerItemGroups = [.fixedGroup(items: [detail])]
            item.pinnedTrailingGroup = .fixedGroup(items: [previous, next])
            #expect(item._leadingItems == [all] && item._trailingItems == [next, previous])
            group.barButtonItems = [recent]
            #expect(all.buttonGroup == nil && recent.buttonGroup === group)
            #expect(item._leadingItems == [recent] && item.centerItemGroups.first?.barButtonItems == [detail])
            recent.menu = UIMenu(title: "History", children: [UIAction(title: "Clear") { _ in }])
            recent.possibleTitles = ["Recent", "Earlier"]
            recent.isSelected = true
            recent.hidesSharedBackground = true
            recent.sharesBackground = false
            recent.isPaddingRemoved = true
            recent.landscapeImagePhoneInsets = UIEdgeInsets(top: 2, left: 4, bottom: 2, right: 4)
            recent.accessibilityLanguage = "en"
            window.layoutIfNeeded()
            #expect(navigation.navigationBar.topItem === item)
            #expect(recent.menu?.children.count == 1 && recent.possibleTitles?.contains("Recent") == true)
            #expect(recent.isSelected && recent.hidesSharedBackground && !recent.sharesBackground && recent.isPaddingRemoved)
            #expect(recent.landscapeImagePhoneInsets.left == 4 && recent.accessibilityLanguage == "en")
            let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 380, height: 48))
            let observer = Delegate()
            toolbar.delegate = observer
            let left = UIButton(), right = UIButton()
            left.frame.size = CGSize(width: 50, height: 30)
            right.frame.size = left.frame.size
            toolbar.items = [UIBarButtonItem(customView: left), .flexibleSpace(), UIBarButtonItem(customView: right)]
            toolbar.semanticContentAttribute = .forceLeftToRight
            toolbar.layoutIfNeeded()
            #expect(left.frame.midX < right.frame.midX)
            toolbar.semanticContentAttribute = .forceRightToLeft
            toolbar.layoutIfNeeded()
            #expect(toolbar.delegate === observer && left.frame.midX > right.frame.midX)
        }

        @Test func searchBarEnabledStateFlowsToTheTextFieldAndResultsTable() {
            let root = UIViewController()
            let search = UISearchBar(frame: CGRect(x: 0, y: 0, width: 320, height: 48))
            let results = UISearchDisplayController(searchBar: search, contentsController: root)
            let delegate = Delegate()
            let list = results.searchResultsTableView
            results.searchResultsDelegate = delegate
            root.navigationItem.preferredSearchBarPlacement = .stacked
            search.barStyle = .black
            search.isTranslucent = false
            search.showsSearchResultsButton = true
            search.isSearchResultsButtonSelected = true
            search.isEnabled = false
            search.layoutIfNeeded()
            #expect(!search.searchTextField.isEnabled && list.delegate === delegate)
            #expect(search.isSearchResultsButtonSelected && search.showsSearchResultsButton)
            #expect(search.barStyle == .black && !search.isTranslucent)
            search.isEnabled = true
            #expect(search.searchTextField.isEnabled && root.navigationItem.preferredSearchBarPlacement == .stacked)
        }

        @Test func visibleTabsReflectLateChangesToBadgeAndEnabledState() throws {
            let feed = UITab(title: "Feed", image: nil, identifier: "feed")
            let inbox = UITab(title: "Inbox", image: nil, identifier: "messages")
            let tabs = UITabBarController(tabs: [feed, inbox])
            let window = host(tabs)
            defer { window.isHidden = true }
            let marker = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).image { _ in }
            inbox.selectedImage = marker
            inbox.subtitle = "Unread"
            inbox.isEnabled = false
            inbox.badgeValue = "3"
            let displayed = try #require(tabs.tabBar.items?.last)
            #expect(!displayed.isEnabled && displayed.selectedImage === marker && displayed.badgeValue == "3")
            let style = UITabBarAppearance()
            let selected = style.stackedLayoutAppearance.selected
            selected.titleTextAttributes = [.kern: 2]
            selected.titlePositionAdjustment = UIOffset(horizontal: 1, vertical: 3)
            selected.badgeBackgroundColor = .blue
            selected.badgeTextAttributes = [.kern: 1]
            selected.badgePositionAdjustment = UIOffset(horizontal: 3, vertical: 1)
            selected.badgeTitlePositionAdjustment = UIOffset(horizontal: 2, vertical: 0)
            tabs.tabBar.standardAppearance = style
            inbox.isEnabled = true
            tabs.selectedTab = inbox
            window.layoutIfNeeded()
            let current = tabs.tabBar.standardAppearance.stackedLayoutAppearance.selected
            #expect(displayed.isEnabled && tabs.selectedTab === inbox && inbox.subtitle == "Unread")
            #expect(current.titlePositionAdjustment.vertical == 3 && current.titleTextAttributes[.kern] as? Int == 2)
            #expect(current.badgeBackgroundColor == .blue && current.badgeTextAttributes[.kern] as? Int == 1)
            #expect(current.badgePositionAdjustment.horizontal == 3 && current.badgeTitlePositionAdjustment.horizontal == 2)
        }

        @Test func updatingColumnLimitsResizesATripleColumnContainer() throws {
            let split = UISplitViewController(style: .tripleColumn)
            let routes = UIViewController(), stops = UIViewController(), details = UIViewController()
            split.viewControllers = [routes, details]
            split.setViewController(stops, for: .supplementary)
            split.preferredDisplayMode = .twoBesideSecondary
            let window = host(split, wide: true)
            defer { window.isHidden = true }
            split.minimumPrimaryColumnWidth = 180
            split.preferredPrimaryColumnWidth = 220
            split.preferredSupplementaryColumnWidthFraction = 0.3
            split.maximumSupplementaryColumnWidth = 270
            split.minimumSecondaryColumnWidth = 350
            split.primaryEdge = .trailing
            split.displayModeButtonVisibility = .never
            details.edgesForExtendedLayout = [.bottom]
            details.extendedLayoutIncludesOpaqueBars = true
            window.layoutIfNeeded()
            #expect(split.primaryColumnWidth == 220 && split.supplementaryColumnWidth == 270)
            #expect(details.edgesForExtendedLayout == [.bottom] && details.extendedLayoutIncludesOpaqueBars)
            #expect(split.displayModeButtonVisibility == .never && split.primaryEdge == .trailing)
            let detail = try #require(details.navigationController)
            #expect(detail.view.frame.width >= 350)
            let popover = UIPopoverPresentationController(presentedViewController: stops, presenting: routes)
            let anchor = UIButton()
            routes.view.addSubview(anchor)
            popover.sourceItem = anchor
            #expect(popover.sourceItem === anchor)
            let sheet = UISheetPresentationController(presentedViewController: UIViewController(), presenting: routes)
            sheet.prefersEdgeAttachedInCompactHeight = true
            sheet.widthFollowsPreferredContentSizeWhenEdgeAttached = true
            sheet.prefersPageSizing = false
            #expect(sheet.prefersEdgeAttachedInCompactHeight && sheet.widthFollowsPreferredContentSizeWhenEdgeAttached)
            #expect(!sheet.prefersPageSizing)
        }
    }
}
