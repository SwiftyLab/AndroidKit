import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct Detail: View {
    let name: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack {
            Text("Detail \(name)")
            Button("Close") { dismiss() }
        }
        .navigationTitle(name)
    }
}

private struct LinkHost: View {
    var body: some View {
        NavigationStack {
            VStack {
                NavigationLink("Open") { Detail(name: "one") }
                NavigationLink("Value", value: 7)
            }
            .navigationTitle("Home")
            .navigationDestination(for: Int.self) { number in Detail(name: "number \(number)") }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Edit") {} }
            }
        }
    }
}

@MainActor final class PathBox {
    var path: [String] = []
}

private struct PathHost: View {
    @State var path: [String] = []
    let box: PathBox
    var body: some View {
        let _ = (box.path = path)
        NavigationStack(path: $path) {
            Button("Push two") { path = ["a", "b"] }
                .navigationDestination(for: String.self) { Text("Screen \($0)") }
        }
    }
}

private struct SheetHost: View {
    @State var shown = false
    @State var dismissals = 0
    var body: some View {
        VStack {
            Button("Show") { shown = true }
            Text("Dismissed \(dismissals)")
        }
        .sheet(isPresented: $shown, onDismiss: { dismissals += 1 }) { Detail(name: "sheet") }
    }
}

private struct AlertHost: View {
    @State var shown = false
    @State var choice = "none"
    var body: some View {
        VStack {
            Button("Ask") { shown = true }
            Text("Chose \(choice)")
        }
        .alert("Delete?", isPresented: $shown) {
            Button("Delete", role: .destructive) { choice = "delete" }
            Button("Cancel", role: .cancel) { choice = "cancel" }
        } message: {
            Text("This can't be undone.")
        }
    }
}

private struct TabHost: View {
    @State var selection = "b"
    var body: some View {
        TabView(selection: $selection) {
            Text("First page").tabItem { Label("First", systemImage: "1.circle") }.tag("a")
            Text("Second page").tabItem { Label("Second", systemImage: "2.circle") }.tag("b").badge(3)
        }
    }
}

private struct PagedHost: View {
    @State var page = 0
    var body: some View {
        VStack {
            TabView(selection: $page) {
                ForEach(0..<3) { i in Text("Page \(i)").tag(i) }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 200)
            Text("On \(page)")
        }
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct NavigationTests {
    private func navigation(_ hosted: Hosted<some View>) throws -> UINavigationController {
        try #require(hosted.controller.children.compactMap { $0 as? UINavigationController }.first)
    }

    @Test func everyToolbarModifierAddsItsItems() async throws {
        let hosted = Hosted(NavigationStack {
            List { Text("Row") }
                .navigationTitle("Settings")
                .toolbarTitleMenu { Button("Sort") {} }
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Reset") {} } }
                .toolbarOverflowMenu { Button("Clear") {} }
        })
        await hosted.settle()
        let item = try navigation(hosted).viewControllers[0].navigationItem
        // The title menu, the button and the overflow menu each come from their own modifier: none replaces another.
        #expect(item.rightBarButtonItems?.count == 2)
        let titleView = try #require(item.titleView)
        // The title menu shows the title beside its chevron, not the chevron alone.
        #expect(titleView.bounds.width > 60)
    }

    @Test func linkPushesItsDestinationAndDismissPops() async throws {
        let hosted = Hosted(LinkHost())
        await hosted.settle()
        let navigation = try navigation(hosted)
        #expect(navigation.viewControllers.count == 1)
        #expect(navigation.viewControllers[0].navigationItem.title == "Home")
        #expect(navigation.viewControllers[0].navigationItem.rightBarButtonItems?.count == 1)
        await hosted.tap(text: "Open")
        #expect(navigation.viewControllers.count == 2)
        await hosted.finishTransitions()
        #expect(navigation.topViewController?.navigationItem.title == "one")
        #expect(hosted.texts.contains("Detail one"))
        await hosted.tap(text: "Close")
        await hosted.finishTransitions()
        #expect(navigation.viewControllers.count == 1)
    }

    @Test func valueLinkPushesTheRegisteredDestination() async throws {
        let hosted = Hosted(LinkHost())
        await hosted.settle()
        await hosted.tap(text: "Value")
        let navigation = try navigation(hosted)
        #expect(navigation.viewControllers.count == 2)
        navigation.topViewController?.view.layoutIfNeeded()
        await hosted.settle()
        #expect(hosted.texts.contains("Detail number 7"))
    }

    @Test func pathBindingPushesAndPopsScreens() async throws {
        let box = PathBox()
        let hosted = Hosted(PathHost(box: box))
        await hosted.settle()
        await hosted.tap(text: "Push two")
        await hosted.settle()
        let navigation = try navigation(hosted)
        #expect(navigation.viewControllers.count == 3)
        navigation.popViewController(animated: false)
        await hosted.finishTransitions()
        #expect(navigation.viewControllers.count == 2)
        #expect(box.path == ["a"])
    }

    @Test func sheetPresentsAndResetsItsBindingWhenDismissed() async throws {
        let hosted = Hosted(SheetHost())
        await hosted.tap(text: "Show")
        await hosted.settle()
        let presented = try #require(hosted.controller.presentedViewController)
        #expect(presented is UIHostingController<AnyView>)
        await hosted.finishTransitions()
        #expect(hosted.texts.contains("Detail sheet"))
        await hosted.tap(text: "Close")
        await hosted.finishTransitions()
        #expect(hosted.controller.presentedViewController == nil)
        #expect(hosted.texts.contains("Dismissed 1"))
    }

    @Test func alertShowsItsButtonsAndRunsTheChosenOne() async throws {
        let hosted = Hosted(AlertHost())
        await hosted.tap(text: "Ask")
        await hosted.settle()
        let alert = try #require(hosted.controller.presentedViewController as? UIAlertController)
        #expect(alert.title == "Delete?")
        #expect(alert.message == "This can't be undone.")
        #expect(alert.actions.map(\.title) == ["Delete", "Cancel"])
        #expect(alert.actions.map(\.style) == [.destructive, .cancel])
        alert._perform(alert.actions[0])
        await hosted.finishTransitions()
        #expect(hosted.texts.contains("Chose delete"))
        #expect(hosted.controller.presentedViewController == nil)
    }

    @Test func tabViewMakesTabsFromTabItems() async throws {
        let hosted = Hosted(TabHost())
        await hosted.settle()
        let tabs = try #require(hosted.controller.children.compactMap { $0 as? UITabBarController }.first)
        let items = (tabs.viewControllers ?? []).compactMap(\.tabBarItem)
        #expect(items.map(\.title) == ["First", "Second"])
        #expect(items[1].badgeValue == "3")
        #expect(tabs.selectedIndex == 1)
    }

    @Test func pagedTabViewLaysPagesSideBySideAndReportsThePage() async throws {
        let hosted = Hosted(PagedHost(), size: CGSize(width: 300, height: 600))
        await hosted.settle()
        let pager = try #require(hosted.all(_PagingScrollView.self).first)
        #expect(pager.contentSize.width == 900)
        pager.contentOffset = CGPoint(x: 600, y: 0)
        await hosted.settle()
        #expect(hosted.texts.contains("On 2"))
    }
}
}
