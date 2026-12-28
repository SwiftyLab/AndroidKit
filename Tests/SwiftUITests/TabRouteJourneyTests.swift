import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct PagePreview: Identifiable {
    let id: Int
}

private struct ConditionalLibraryTabs: View {
    let selection: Binding<Int>
    let archived: Bool

    private var library: some TabContent<Int> {
        let label = LocalizedStringResource("Catalog")
        let name = "Catalog"
        let key: LocalizedStringKey = "Library"
        let tab = Tab<Int, Text, Text>(value: 0, role: .prominent) { Text("All books") } label: { Text("Books") }
        return tab.body.badge(LocalizedStringResource("New"))
            .accessibilityLabel(label).accessibilityHint(LocalizedStringResource("Browse"))
            .accessibilityValue(LocalizedStringResource("Updated"))
            .accessibilityInputLabels([Text(label)]).help(Text(name))
            .accessibilityInputLabels([key]).help(key)
            .accessibilityInputLabels([name]).help(label)
            .customizationBehavior(.disabled, for: .tabBar).tabPlacement(.automatic)
            .springLoadingBehavior(.enabled).defaultSectionExpansion(.automatic)
    }

    private var secondary: some TabContent<Int> {
        let title = archived ? "Archive" : "Reading"
        let preview = Tab("Queue", systemImage: "bookmark", value: 1)
            { Text("Reading queue") }
            .accessibilityLabel(title).accessibilityHint(String("Change shelf")).accessibilityValue(String("Two"))
            .help(title).customizationBehavior(.automatic, for: .sidebar)
            .contextMenu { Text("Details") }.swipeActions { Text("Pin") }
            .sectionActions { Text("Add") }.draggable(title).dropDestination(for: String.self) { _ in }
        return preview.popover(isPresented: .constant(false)) { Text("Actions") }
            .popover(item: Binding<PagePreview?>.constant(nil)) { item in Text("Page \(item.id)") }
    }

    var body: some View {
        TabView(selection: selection) {
            library
            if archived {
                Tab("Archive", systemImage: "books.vertical", value: 1) { Text("Older books") }
                    .tabPlacement(.sidebarOnly)
            } else {
                secondary
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .tabBarMinimizeBehavior(.onScrollUp)
        .defaultTabBarPlacement(.tabBar)
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct TabRouteJourneyTests {
    @Test(arguments: [true, false])
    func switchingTheConditionalTabUpdatesSelectionAndContent(archived: Bool) async throws {
        let selection = State(initialValue: 0)
        let host = Hosted(ConditionalLibraryTabs(selection: selection.projectedValue, archived: archived))
        await host.settle()
        let tabs = try #require(host.controller.children.compactMap { $0 as? UITabBarController }.first)
        let items = try #require(tabs.tabBar.items)
        try #require(items.count == 2)
        #expect(items.map(\.title) == ["Books", archived ? "Archive" : "Queue"])
        #expect(items[0].badgeValue == "New")
        #expect(items[0].accessibilityLabel == "Catalog" && items[0].accessibilityHint == "Browse")
        #expect(items[0].accessibilityValue == "Updated")
        if !archived {
            #expect(items[1].accessibilityLabel == "Reading" && items[1].accessibilityHint == "Change shelf")
            #expect(items[1].accessibilityValue == "Two")
        }
        let second = try #require(tabs.viewControllers?.last)
        tabs.selectedIndex = 1
        tabs.delegate?.tabBarController(tabs, didSelect: second)
        await host.settle()
        #expect(selection.wrappedValue == 1)
        #expect(host.texts.contains(archived ? "Older books" : "Reading queue"))
        #expect(second.presentedViewController == nil)
    }

    @Test func sectionsAndErasedContentKeepUnboundTabsInDeclarationOrder() async throws {
        let first = Tab { Text("Library") } label: { Text("Main") }
        let second = Tab(role: .prominent) { Text("Bookmarks") } label: { Text("Saved") }
        let section = TabSection("Shelves") {
            first
            second
        }
        let erased = TabContentBuilder<Never>.buildLimitedAvailability(section.body)
        let host = Hosted(TabView {
            erased.body.defaultSectionExpansion(.collapsed)
            Tab(role: .search) { Text("Lookup") }
        }.tabViewStyle(.automatic).tabBarMinimizeBehavior(.automatic))
        await host.settle()
        let tabs = try #require(host.controller.children.compactMap { $0 as? UITabBarController }.first)
        #expect(tabs.tabBar.items?.map(\.title) == ["Main", "Saved", "Search"])
        #expect(host.texts.contains("Library"))
        let searchLabel = Hosted(DefaultTabLabel(role: .search))
        #expect(searchLabel.texts.contains("Search"))
    }

    @Test func optionalTagsAndIndexStylesKeepTheSecondTabSelected() async throws {
        let namespace = Namespace().wrappedValue
        let selection = State<Int?>(initialValue: 2)
        let pages = TabView(selection: selection.projectedValue) {
            Text("Alpha").tabItem { Text("A") }.tag(1, includeOptional: true).badge(Text("First"))
                .matchedTransitionSource(id: 1, in: namespace) { $0 }
                .navigationTransition(.automatic).glassEffectTransition(.identity)
            Text("Beta").tabItem { Text("B") }.tag(2, includeOptional: true).badge("Next" as String?)
                .navigationTransition(.crossFade).glassEffectTransition(.matchedGeometry)
        }
        let host = Hosted(pages.glassEffectTransition(.materialize))
        await host.settle()
        let tabs = try #require(host.controller.children.compactMap { $0 as? UITabBarController }.first)
        #expect(tabs.selectedIndex == 1)
        #expect(tabs.tabBar.items?.map(\.badgeValue) == ["First", "Next"])
        let styles = [PageIndexViewStyle.page, .page(backgroundDisplayMode: .interactive)]
        for style in styles {
            let paged = Hosted(pages.tabViewStyle(.page).indexViewStyle(style), size: CGSize(width: 240, height: 140))
            await paged.settle()
            let scroll = try #require(paged.all(_PagingScrollView.self).first)
            #expect(scroll.contentSize.width == 480)
            #expect(scroll.contentOffset.x == 240)
        }
        let placements: Set<TabBarPlacement> = [.bottomBar, .topBar, .sidebar, .ornament, .pageIndicator]
        #expect(placements.count == 5)
    }

    @Test func resettingSavedSectionOrderPreservesIndependentVisibilitySettings() throws {
        let saved = Data("""
        {"sidebar":{"books":"visible"},"tabBar":{"books":"hidden"},
         "sectionOrders":{"library":["new","saved"],"queue":["first"],"archive":["old"]}}
        """.utf8)
        var data = try JSONDecoder().decode(TabViewCustomization.self, from: saved)
        #expect(data[section: "library"].tabOrder == ["new", "saved"])
        data[section: "library"].resetTabOrder()
        #expect(data[section: "library"].tabOrder == nil)
        data.resetSectionOrder(for: "queue")
        #expect(data[sectionID: "queue"] == nil && data[sectionID: "archive"] == ["old"])
        data.resetSectionOrder()
        #expect(data[sectionID: "archive"] == nil)
        #expect(data[tab: "books"].tabBarVisibility == .hidden)
        #expect(data[tab: "books"].sidebarVisibility == .visible)
        let encoded = try JSONEncoder().encode(data)
        #expect(try JSONDecoder().decode(TabViewCustomization.self, from: encoded) == data)
    }

    @Test func userColumnPreferencesCannotGrantDisabledResizing() {
        var behavior = TableColumnCustomizationBehavior()
        behavior.formUnion(.resize.union(.visibility))
        let replaced = behavior.update(with: .visibility)
        #expect(replaced == .visibility)
        behavior.formSymmetricDifference(.reorder)
        #expect(behavior == .all)
        behavior.formIntersection([.visibility, .reorder])
        #expect(!behavior.contains(.resize))
        #expect(behavior == [.visibility, .reorder])
    }
}
}
