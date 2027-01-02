import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct FolderLinks: View {
    @State private var active = false
    let variant: Int

    var body: some View {
        let key = LocalizedStringKey("Browse")
        NavigationView {
            VStack {
                if variant == 0 {
                    NavigationLink(isActive: $active, destination: { Text("Folder") }, label: { Text("Browse") })
                } else if variant == 1 {
                    NavigationLink(key, isActive: $active) { Text("Folder") }
                } else {
                    NavigationLink(key, destination: Text("Folder"), isActive: $active)
                }
                Text(active ? "Open" : "Closed")
            }
        }.navigationViewStyle(DoubleColumnNavigationViewStyle())
    }
}

private struct FileToolbar: View {
    @Namespace var edits
    @State private var expanded = false

    private func item<T: ToolbarContent>(_ value: T) -> some ToolbarContent {
        value.matchedTransitionSource(id: "filter", in: edits)
    }

    var body: some View {
        NavigationStack {
            Button("More tools") { expanded.toggle() }
                .navigationTitle(Binding.constant("Files"))
                .navigationBarBackButtonHidden()
                .navigationBarHidden(false)
                .toolbar(.visible, for: .navigationBar)
                .toolbarVisibility(.visible, for: .statusBar)
                .toolbarBackground(Color.gray, for: .navigationBar)
                .toolbarBackgroundVisibility(.visible, for: .navigationBar)
                .toolbar(id: "files") {
                    item(ToolbarItem(placement: .topBarLeading) { Text("Filter") })
                    for action in ["Copy", "Move"] {
                        ToolbarItem(id: action, placement: .topBarTrailing) { Text(action) }
                            .matchedTransitionSource(id: action, in: edits)
                            .customizationBehavior(.default)
                    }
                    if expanded {
                        ToolbarItem(id: "archive", placement: .topBarTrailing) { Text("Archive") }
                            .customizationBehavior(.disabled)
                            .defaultCustomization()
                    }
                }
        }
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct ToolbarNavigationJourneyTests {
    @Test func liveToolbarPreservesFixedItemsAcrossBuilderUpdates() async throws {
        let hosted = Hosted(FileToolbar())
        await hosted.settle()
        let nav = try #require(hosted.controller.children.compactMap { $0 as? UINavigationController }.first)
        let item = try #require(nav.topViewController?.navigationItem)
        #expect(item.title == "Files")
        #expect(item.hidesBackButton && !nav.isNavigationBarHidden)
        #expect(item.leftBarButtonItems?.count == 1)
        #expect(item.rightBarButtonItems?.count == 2)
        await hosted.tap(text: "More tools")
        await hosted.settle()
        #expect(item.rightBarButtonItems?.count == 3)
        #expect(item.leftBarButtonItems?.count == 1)
    }

    @Test func horizontalToolbarKeepsThePrimaryActionsAndGroupContent() async throws {
        let group = LabeledToolbarItemGroupContent(content: Text("Actions"), label: Text("Overflow"))
        let tools = group.toolbar(removing: nil)
            .toolbarContainerBehavior(.local)
            .toolbarMinimizationBehavior(.automatic, for: .bottomBar)
            .toolbarMinimizationRestoration(.atScrollEdge, for: .bottomBar)
            .toolbarMinimizationSafeAreaAdjustment(.enabled, for: .bottomBar)
            .toolbarVerticalBehavior(.disabled)
            .toolbarVerticalCompressionBehavior(.prefersToolbarItems)
            .contentToolbar(for: .tabViewSidebar) { Text("Side") }
            .contentToolbar(for: .tabViewSidebar) { ToolbarItem { Text("Sidebar item") } }
        let hosted = Hosted(NavigationStack {
            tools.toolbar { Button("Edit") {} }
        })
        await hosted.settle()
        let nav = try #require(hosted.controller.children.compactMap { $0 as? UINavigationController }.first)
        #expect(nav.topViewController?.navigationItem.rightBarButtonItems?.count == 1)
        #expect(hosted.texts.contains("Actions"))
        #expect(!hosted.texts.contains("Overflow"))
        #expect(EnvironmentValues().toolbarVerticalEdge == nil)
        let slot = ToolbarContentBuilder.buildExpression(ToolbarItem { Text("Extra") })
        let available = ToolbarContentBuilder.buildLimitedAvailability(slot)
        #expect(available.items.count == 1)
    }

    @Test func compatibleTitlesAndItemsReachNavigationController() async throws {
        let page = Text("Index")
        let key = LocalizedStringKey("Heading")
        let value = String("Heading")
        let pages = [
            AnyView(page.navigationBarTitle(Text("Heading")).navigationBarItems(leading: Text("Left"))),
            AnyView(page.navigationBarTitle(key).navigationBarItems(trailing: Text("Right"))),
            AnyView(page.navigationBarTitle(value).navigationBarItems(leading: Text("Left"), trailing: Text("Right"))),
            AnyView(page.navigationBarTitle(Text("Heading"), displayMode: .inline)),
            AnyView(page.navigationBarTitle(key, displayMode: .inline)),
            AnyView(page.navigationBarTitle(value, displayMode: .inline))
        ]
        for (index, content) in pages.enumerated() {
            let hosted = Hosted(NavigationView { content }.navigationViewStyle(.columns))
            await hosted.settle()
            let nav = try #require(hosted.controller.children.compactMap { $0 as? UINavigationController }.first)
            let item = try #require(nav.topViewController?.navigationItem)
            #expect(item.title == "Heading")
            if index == 0 || index == 2 { #expect(item.leftBarButtonItems?.count == 1) }
            if index == 1 || index == 2 { #expect(item.rightBarButtonItems?.count == 1) }
            if index >= 3 { #expect(item.largeTitleDisplayMode == .never) }
        }
    }

    @Test func legacyLinkLabelsPushAndPopMatchingDestinations() async throws {
        for variant in 0..<3 {
            let hosted = Hosted(FolderLinks(variant: variant))
            await hosted.settle()
            let nav = try #require(hosted.controller.children.compactMap { $0 as? UINavigationController }.first)
            await hosted.tap(text: "Browse")
            await hosted.finishTransitions()
            #expect(nav.viewControllers.count == 2)
            #expect(hosted.texts.contains("Folder"))
            _ = nav.popViewController(animated: false)
            await hosted.finishTransitions()
            #expect(hosted.texts.contains("Closed") && nav.viewControllers.count == 1)
        }
    }

    @Test func splitStylesKeepThePreferredCompactPage() async {
        let columns: Set<NavigationSplitViewColumn> = [.sidebar, .content, .detail]
        #expect(columns.count == 3)
        let automatic = NavigationSplitView { Text("Library") } content: {
            Text("Books")
        } detail: { Text("Chapter") }
        let wide = Hosted(automatic.environment(\.horizontalSizeClass, .regular), size: CGSize(width: 1024, height: 768))
        await wide.settle()
        #expect(wide.controller.children.compactMap { $0 as? UINavigationController }.count == 3)
        let split = NavigationSplitView(preferredCompactColumn: .constant(.content)) {
            Text("Library")
        } content: { Text("Books") } detail: { Text("Chapter") }
        let configuration = NavigationSplitViewStyleConfiguration(content: AnyView(split))
        let styles = [
            AnyView(AutomaticNavigationSplitViewStyle().makeBody(configuration: configuration)),
            AnyView(BalancedNavigationSplitViewStyle().makeBody(configuration: configuration)),
            AnyView(ProminentDetailNavigationSplitViewStyle().makeBody(configuration: configuration))
        ]
        for style in styles {
            let hosted = Hosted(style.environment(\.horizontalSizeClass, .compact))
            await hosted.settle()
            #expect(hosted.frame(of: "Books") != nil)
            #expect(hosted.frame(of: "Library") == nil && hosted.frame(of: "Chapter") == nil)
        }
    }
}
}
