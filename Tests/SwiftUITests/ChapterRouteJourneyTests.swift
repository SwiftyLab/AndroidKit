import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct ChapterLinks: View {
    let variant: Int
    @State private var selected: Int?
    @State private var active = false

    private var link: NavigationLink<Text, Text> {
        let title = String("Open")
        let key = LocalizedStringKey("Open")
        let page = Text("Chapter 4")
        switch variant {
        case 0: return NavigationLink(destination: page, tag: 4, selection: $selected) { Text(title) }
        case 1: return NavigationLink(tag: 4, selection: $selected, destination: { page }, label: { Text(title) })
        case 2: return NavigationLink(key, tag: 4, selection: $selected) { page }
        case 3: return NavigationLink(title, tag: 4, selection: $selected) { page }
        case 4: return NavigationLink(key, destination: page, tag: 4, selection: $selected)
        case 5: return NavigationLink(title, destination: page, tag: 4, selection: $selected)
        case 6: return NavigationLink(title, isActive: $active) { page }
        case 7: return NavigationLink(title, destination: page, isActive: $active)
        default: return NavigationLink(title, destination: page)
        }
    }

    var body: some View {
        NavigationStack {
            VStack {
                link
                Text(active || selected != nil ? "Reading" : "Closed")
            }
            .navigationTitle("Chapters")
        }
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct ChapterRouteJourneyTests {
    @Test(arguments: 0...8)
    func chapterLinkPushesAndResetsOnBack(variant: Int) async throws {
        let hosted = Hosted(ChapterLinks(variant: variant))
        await hosted.settle()
        let nav = try #require(hosted.controller.children.compactMap { $0 as? UINavigationController }.first)
        let root = try #require(nav.topViewController)
        #expect(hosted.texts.contains("Closed"))
        await hosted.tap(text: "Open")
        await hosted.finishTransitions()
        #expect(nav.viewControllers.count == 2)
        #expect(hosted.texts.contains("Chapter 4"))
        _ = nav.popViewController(animated: false)
        await hosted.finishTransitions()
        #expect(nav.topViewController === root)
        #expect(hosted.texts.contains("Closed"))
    }

    @Test func toolbarAndResourceLinksNavigateToTheRegisteredChapter() async throws {
        let transition = AnyNavigationTransition(CrossFadeNavigationTransition())
        let hosted = Hosted(NavigationStack {
            NavigationLink(LocalizedStringResource("Continue"), value: 7)
                .navigationDestination(for: Int.self) { value in Text("Page \(value)").navigationTransition(transition) }
                .toolbar {
                    ToolbarTitleMenu()
                    ToolbarItem(id: "previous", placement: .topBarLeading, showsByDefault: true) { Text("Previous") }
                    ToolbarItemGroup(placement: .topBarTrailing) { Text("Next") } label: { Text("Actions") }
                }
        })
        await hosted.settle()
        let nav = try #require(hosted.controller.children.compactMap { $0 as? UINavigationController }.first)
        let item = try #require(nav.topViewController?.navigationItem)
        #expect(item.leftBarButtonItems?.count == 1)
        #expect(item.rightBarButtonItems?.count == 1)
        #expect(item.titleView != nil)
        await hosted.tap(text: "Continue")
        await hosted.finishTransitions()
        #expect(hosted.texts.contains("Page 7"))
        #expect(nav.viewControllers.count == 2)
    }

    @Test func twoColumnCompactWindowOpensTheRequestedPage() async {
        for column in [NavigationSplitViewColumn.sidebar, .detail] {
            let split = NavigationSplitView(columnVisibility: .constant(.all), preferredCompactColumn: .constant(column)) {
                Text("Contents")
            } detail: { Text("Chapter 1") }
            let hosted = Hosted(split.environment(\.horizontalSizeClass, .compact))
            await hosted.settle()
            #expect((hosted.frame(of: "Contents") != nil) == (column == .sidebar))
            #expect((hosted.frame(of: "Chapter 1") != nil) == (column == .detail))
        }
    }

    @Test func spatialTapAndDragRecognizersUseTheRequestedCoordinateSpaces() async throws {
        let local = LocalCoordinateSpace()
        let global = GlobalCoordinateSpace()
        let primary = DragGesture(minimumDistance: 5, coordinateSpace: local)
        let secondary = DragGesture(minimumDistance: 8, coordinateSpace: global, inputKinds: .directTouch)
        let tap = SpatialTapGesture(count: 1, coordinateSpace: local, inputKinds: .directTouch)
        var taps: [CGPoint] = []
        let target = Text("Spot").frame(width: 120, height: 60)
            .gesture(AnyGesture(tap).onEnded { taps.append($0.location) })
        let hosted = Hosted(VStack {
            AnyView(erasing: target)
            Text("First").gesture(primary)
            Text("Second").gesture(secondary)
        })
        await hosted.settle()
        let recognizers = hosted.all(UIView.self).flatMap { $0.gestureRecognizers ?? [] }
        #expect(recognizers.compactMap { $0 as? UIPanGestureRecognizer }.count == 2)
        await hosted.tap(text: "Spot")
        let point = try #require(taps.first)
        #expect(abs(point.x - 60) < 2 && abs(point.y - 30) < 2)
    }

    @Test func accessibleRangesAndScrollPositionsPreserveTheirDestination() async {
        let name = String("Chapter")
        let range = name.startIndex..<name.endIndex
        let namespace = Namespace().wrappedValue
        var calls: [Int] = []
        let identified = AccessibilityRotorEntry(name, 4, in: namespace, textRange: range) { calls.append(4) }
        let options: [AccessibilityRotorEntry<Never>] = [
            AccessibilityRotorEntry(LocalizedStringResource("Chapter"), textRange: range) { calls.append(1) },
            AccessibilityRotorEntry(LocalizedStringKey("Chapter"), textRange: range) { calls.append(2) },
            AccessibilityRotorEntry(name, textRange: range) { calls.append(3) }
        ]
        #expect(identified.id == 4 && identified.namespace == namespace)
        #expect(options.allSatisfy { $0.textRange == range })
        #expect(calls.isEmpty)
        for entry in options { entry.prepare() }
        identified.prepare()
        #expect(calls == [1, 2, 3, 4])

        let edge = ScrollPosition(idType: Int.self, edge: .bottom)
        let x = ScrollPosition(idType: Int.self, x: 10)
        let y = ScrollPosition(idType: Int.self, y: 25)
        let point = ScrollPosition(idType: Int.self, point: CGPoint(x: 10, y: 25))
        #expect(edge.edge == .bottom && edge.point == nil)
        #expect(point.x == x.x && point.y == y.y)
        #expect(x.point == nil && y.point == nil)
        let host = Hosted(PhaseAnimator(["Ready"]) { phase in Text(phase) })
        await host.settle()
        #expect(host.texts.contains("Ready"))
    }
}
}
