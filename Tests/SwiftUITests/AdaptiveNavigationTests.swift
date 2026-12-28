import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct WorkshopTabs: View {
    @State var current = 1
    @State var locked = true

    var body: some View {
        TabView(selection: $current) {
            Tab("Draft", image: "draft", value: 0) { Text("Draft page") }
                .defaultVisibility(.hidden, for: .tabBar)
            Tab(value: 1) {
                Button("Unlock") { locked = false }
            } label: {
                Text("Places")
            }
            .badge(locked ? "New" as String : "Ready")
            .accessibilityLabel("Locations")
            .accessibilityHint("Select a location")
            .accessibilityValue("Nearby")
            .accessibilityIdentifier("places")
            .defaultVisibility(.hidden, for: .sidebar)
            TabSection("Schedule") {
                Tab("Guests", systemImage: "person", value: 2, role: nil) { Text("Guest page") }
                    .disabled(locked)
                    .badge(locked ? 0 : 3)
                    .customizationID("guests")
                    .customizationBehavior(.reorderable, for: .tabBar)
                    .tabPlacement(.pinned)
                Tab(value: 3, role: .search) { Text("Search page") }
            }
            .defaultSectionExpansion(.expanded)
        }
        .defaultAdaptableTabBarPlacement(.tabBar)
        .tabBarMinimizeBehavior(.onScrollDown)
    }
}

private struct WorkshopToolbar: View {
    @State var editing = false
    @Namespace var namespace

    var body: some View {
        NavigationStack {
            VStack {
                Button("Toggle editing") { editing.toggle() }
                NavigationLink("Receipt") {
                    Text("Total").navigationTransition(.zoom(sourceID: "ticket", in: namespace))
                }
                .isDetailLink(false)
                .matchedTransitionSource(id: "ticket", in: namespace)
            }
            .navigationTitle("Session")
            .navigationSubtitle("Morning")
            .toolbarTitleDisplayMode(.inline)
            .toolbarRole(.editor)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Text("Back") }
                ToolbarItem(placement: .title) { Text("Time") }
                if editing {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Text("Save")
                        Text("Revert")
                    }
                } else {
                    ToolbarItem(placement: .primaryAction) { Text("Edit") }
                }
                ToolbarItem(id: "archive", placement: .secondaryAction) { Text("Archive") }
                    .defaultCustomization(.hidden, options: .alwaysAvailable)
                ToolbarItem(placement: .keyboard) { Text("Keyboard") }
                ToolbarItem(placement: .bottomBar) { Text("Count") }
            }
        }
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct AdaptiveNavigationTests {
    @Test func changingATabUpdatesBadgeAndEnabledStateWithoutLosingSelection() async throws {
        let hosted = Hosted(WorkshopTabs())
        await hosted.settle()
        let tabs = try #require(hosted.controller.children.compactMap { $0 as? UITabBarController }.first)
        let items = try #require(tabs.tabBar.items)
        try #require(items.count == 3)
        #expect(items.map(\.title) == ["Places", "Guests", "Search"])
        #expect(items[0].badgeValue == "New")
        #expect(items[0].accessibilityLabel == "Locations")
        #expect(items[0].accessibilityHint == "Select a location")
        #expect(items[0].accessibilityValue == "Nearby")
        #expect(items[0].accessibilityIdentifier == "places")
        #expect(items[1].badgeValue == nil && !items[1].isEnabled)
        await hosted.tap(text: "Unlock")
        await hosted.settle()
        #expect(tabs.selectedIndex == 0)
        #expect(tabs.tabBar.items?.first?.badgeValue == "Ready")
        let guest = try #require(tabs.viewControllers?[1])
        #expect(guest.tabBarItem.badgeValue == "3" && guest.tabBarItem.isEnabled)
        tabs.selectedIndex = 1
        tabs.delegate?.tabBarController(tabs, didSelect: guest)
        await hosted.settle()
        #expect(hosted.texts.contains("Guest page"))
    }

    @Test func conditionalToolbarGroupsReplaceOnlyTheirItems() async throws {
        let hosted = Hosted(WorkshopToolbar())
        await hosted.settle()
        let nav = try #require(hosted.controller.children.compactMap { $0 as? UINavigationController }.first)
        let root = try #require(nav.topViewController)
        let item = root.navigationItem
        #expect(item.title == "Session")
        #expect(item.largeTitleDisplayMode == .never)
        #expect(item.titleView != nil)
        #expect(item.leftBarButtonItems?.count == 1 && item.rightBarButtonItems?.count == 1)
        #expect(root.toolbarItems?.count == 1)
        await hosted.tap(text: "Toggle editing")
        await hosted.settle()
        #expect(item.rightBarButtonItems?.count == 2)
        #expect(item.leftBarButtonItems?.count == 1)
        await hosted.tap(text: "Toggle editing")
        await hosted.settle()
        #expect(item.rightBarButtonItems?.count == 1)
        await hosted.tap(text: "Receipt")
        await hosted.finishTransitions()
        #expect(nav.viewControllers.count == 2)
        #expect(hosted.frame(of: "Total") != nil)
        _ = nav.popViewController(animated: false)
        await hosted.settle()
        #expect(nav.topViewController === root)
    }

    @Test(arguments: [NavigationSplitViewVisibility.automatic, .all, .doubleColumn, .detailOnly])
    func regularSplitRestoresTheVisibleColumns(_ visibility: NavigationSplitViewVisibility) async throws {
        let saved = try JSONEncoder().encode(visibility)
        let restored = try JSONDecoder().decode(NavigationSplitViewVisibility.self, from: saved)
        #expect(restored == visibility)
        let hosted = Hosted(NavigationSplitView(columnVisibility: .constant(restored)) {
            Text("Studios").navigationSplitViewColumnWidth(230)
        } content: {
            Text("Sessions").navigationSplitViewColumnWidth(min: 200, ideal: 260, max: 300)
        } detail: {
            Text("Details")
        }.navigationSplitViewStyle(.balanced).environment(\.horizontalSizeClass, .regular),
        size: CGSize(width: 1080, height: 750))
        await hosted.settle()
        let expected = visibility == .detailOnly ? ["Details"] :
            visibility == .doubleColumn ? ["Studios", "Details"] : ["Studios", "Sessions", "Details"]
        let centers = try expected.map { title in try #require(hosted.frame(of: title)).midX }
        #expect(centers == centers.sorted())
        let stacks = hosted.controller.children.compactMap { $0 as? UINavigationController }
        #expect(stacks.count == expected.count)
    }

    @Test(arguments: [NavigationSplitViewColumn.sidebar, .content, .detail])
    func compactSplitStartsAtThePreferredColumn(_ column: NavigationSplitViewColumn) async throws {
        let hosted = Hosted(NavigationSplitView(columnVisibility: .constant(.all), preferredCompactColumn: .constant(column)) {
            Text("Studios")
        } content: {
            Text("Sessions")
        } detail: {
            Text("Details")
        }.navigationSplitViewStyle(.prominentDetail).environment(\.horizontalSizeClass, .compact))
        await hosted.settle()
        let visible = ["Studios", "Sessions", "Details"].filter { hosted.frame(of: $0) != nil }
        #expect(visible == [column == .sidebar ? "Studios" : column == .content ? "Sessions" : "Details"])
    }

    @Test func twoColumnCompactSplitUsesTheDetailOrFallsBackToTheSidebar() async {
        let detail = Hosted(NavigationSplitView(columnVisibility: .constant(.detailOnly)) {
            Text("Index")
        } detail: {
            Text("Receipt")
        }.navigationSplitViewStyle(.automatic).environment(\.horizontalSizeClass, .compact))
        await detail.settle()
        #expect(detail.frame(of: "Receipt") != nil && detail.frame(of: "Index") == nil)

        let missing = Hosted(NavigationSplitView(preferredCompactColumn: .constant(.content)) {
            Text("Index")
        } detail: {
            Text("Receipt")
        }.environment(\.horizontalSizeClass, .compact))
        await missing.settle()
        #expect(missing.frame(of: "Index") != nil && missing.frame(of: "Receipt") == nil)
    }
}
}

private struct EditorRoutes: View {
    @State private var current: Int?
    @State private var detail = false

    var body: some View {
        NavigationStack {
            VStack {
                Button("Select") { current = 1 }
                Button("Show") { detail = true }
                Text(current == nil && !detail ? "Reset" : "Editing")
            }
            .navigationDestination(item: $current) { number in
                VStack {
                    Text("Page \(number)")
                    Button("Next") { current = number + 1 }
                    Button("Done") { current = nil }
                }
            }
            .navigationDestination(isPresented: $detail) {
                Text("Overview")
            }
        }
    }
}

private struct FileRoutes: View {
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            VStack {
                Text(path.isEmpty ? "Home" : "Away")
                NavigationLink("Browse" as String, value: "Files")
            }
            .navigationDestination(for: String.self) { name in
                Button("Open \(name)") { path.append(5) }
            }
            .navigationDestination(for: Int.self) { number in
                VStack {
                    Button("Switch \(number)") {
                        path = NavigationPath(["Files"])
                        path.append(7)
                    }
                    Button("Home \(path.count)") { path.removeLast(2) }
                }
            }
        }
    }
}

private struct LegacyLinks: View {
    @State private var active = false

    var body: some View {
        NavigationView {
            VStack {
                NavigationLink(destination: Button("Return") { active = false }, isActive: $active) {
                    Text("Open")
                }
                Text(active ? "Active" : "Inactive")
                NavigationLink("Help", destination: Text("Guidance"))
                NavigationLink("About" as String) { Text("Version") }
            }
        }.navigationViewStyle(.stack)
    }
}

extension SwiftUISharedStateTests.AdaptiveNavigationTests {
    @Test func changingAnItemRefreshesTheSameScreenAndClearingItPops() async throws {
        let hosted = Hosted(EditorRoutes())
        await hosted.settle()
        let nav = try #require(hosted.controller.children.compactMap { $0 as? UINavigationController }.first)
        await hosted.tap(text: "Select")
        await hosted.finishTransitions()
        let page = try #require(nav.topViewController)
        #expect(nav.viewControllers.count == 2 && hosted.texts.contains("Page 1"))
        await hosted.tap(text: "Next")
        await hosted.settle()
        #expect(nav.topViewController === page && hosted.texts.contains("Page 2"))
        await hosted.tap(text: "Done")
        // Dismissal is scheduled after layout of the presenting host, now outside the window.
        nav.viewControllers.first?.view.layoutIfNeeded()
        await hosted.finishTransitions()
        #expect(nav.viewControllers.count == 1 && hosted.texts.contains("Reset"))
        await hosted.tap(text: "Show")
        await hosted.finishTransitions()
        #expect(hosted.texts.contains("Overview"))
        _ = nav.popViewController(animated: false)
        await hosted.finishTransitions()
        #expect(nav.viewControllers.count == 1 && hosted.texts.contains("Reset"))
    }

    @Test func replacingAPathOnlyReplacesTheChangedScreens() async throws {
        let hosted = Hosted(FileRoutes())
        await hosted.settle()
        let nav = try #require(hosted.controller.children.compactMap { $0 as? UINavigationController }.first)
        await hosted.tap(text: "Browse")
        await hosted.finishTransitions()
        let files = try #require(nav.topViewController)
        await hosted.tap(text: "Open Files")
        await hosted.finishTransitions()
        let original = try #require(nav.topViewController)
        #expect(nav.viewControllers.count == 3)
        await hosted.tap(text: "Switch 5")
        await hosted.finishTransitions()
        try #require(nav.viewControllers.count == 3)
        #expect(nav.viewControllers[1] === files && nav.topViewController !== original)
        #expect(hosted.texts.contains("Switch 7"))
        await hosted.tap(text: "Home 2")
        await hosted.finishTransitions()
        #expect(nav.viewControllers.count == 1 && hosted.texts.contains("Home"))
    }

    @Test func legacyLinksCanPopByBindingOrBackNavigation() async throws {
        let hosted = Hosted(LegacyLinks().navigationViewStyle(.automatic))
        await hosted.settle()
        let nav = try #require(hosted.controller.children.compactMap { $0 as? UINavigationController }.first)
        await hosted.tap(text: "Open")
        await hosted.finishTransitions()
        await hosted.tap(text: "Return")
        nav.viewControllers.first?.view.layoutIfNeeded()
        await hosted.finishTransitions()
        #expect(nav.viewControllers.count == 1 && hosted.texts.contains("Inactive"))
        for (link, destination) in [("Open", "Return"), ("Help", "Guidance"), ("About", "Version")] {
            await hosted.tap(text: link)
            await hosted.finishTransitions()
            #expect(nav.viewControllers.count == 2 && hosted.texts.contains(destination))
            _ = nav.popViewController(animated: false)
            await hosted.finishTransitions()
            #expect(nav.viewControllers.count == 1 && hosted.texts.contains("Inactive"))
        }
    }
}
