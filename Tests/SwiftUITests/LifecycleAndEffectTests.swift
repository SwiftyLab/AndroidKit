import Combine
import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

/// What views did, for tests that watch lifecycles.
@MainActor final class EventLog {
    var events: [String] = []
    var bodies: [String: Int] = [:]
    func body(_ name: String) { bodies[name, default: 0] += 1 }

    func waitForEvent(_ name: String) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !events.contains(name) && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        try #require(events.contains(name))
    }
}

private struct WatchedContent: View {
    let log: EventLog
    var body: some View {
        Text("Watched")
            .onDisappear { log.events.append("disappear") }
            .task {
                log.events.append("started")
                do {
                    try await Task.sleep(nanoseconds: 60_000_000_000)
                } catch {
                    log.events.append("cancelled")
                }
            }
    }
}

private struct WatchedSheetHost: View {
    let log: EventLog
    @State var shown = false
    var body: some View {
        Button("Present") { shown = true }
            .sheet(isPresented: $shown) { WatchedContent(log: log) }
    }
}

private struct Item: Identifiable, Equatable {
    let id: Int
}

private struct ItemContent: View {
    let item: Item
    @State var taps = 0
    var body: some View {
        Button("Item \(item.id) taps \(taps)") { taps += 1 }
    }
}

private struct ItemSheetHost: View {
    @Binding var item: Item?
    var body: some View {
        Color.clear.sheet(item: $item) { ItemContent(item: $0) }
    }
}

private struct SameValueHost: View {
    let log: EventLog
    @State var n = 0
    var body: some View {
        let _ = log.body("same")
        Button("Same \(n)") { n = 0 }
    }
}

final class Feed: ObservableObject {
    @Published var value = 3
}

private struct ReceivingHost: View {
    let log: EventLog
    let feed: Feed
    @State var seen = 0
    var body: some View {
        let _ = log.body("receiving")
        Text("Seen \(seen)").onReceive(feed.$value) { seen = $0 }
    }
}

private struct DuplicateHost: View {
    let items: [String]
    var body: some View {
        VStack {
            ForEach(items, id: \.self) { Text("Row \($0)") }
        }
    }
}

/// An equatable view whose body counts its runs.
private struct Leaf: View, Equatable {
    let title: String
    let log: EventLog
    static func == (a: Leaf, b: Leaf) -> Bool { a.title == b.title }
    var body: some View {
        let _ = log.body("leaf")
        Text(title)
    }
}

private struct StyledParent: View {
    let log: EventLog
    @State var tick = 0
    var body: some View {
        VStack {
            Text("Tick \(tick)").onTapGesture { tick += 1 }
            Leaf(title: "Leaf", log: log)
                .font(.headline)
                .foregroundStyle(.secondary)
                .buttonStyle(.plain)
        }
    }
}

private struct StyledButtons: View {
    @State var taps = 0
    var body: some View {
        VStack {
            Button("Plain \(taps)") { taps += 1 }.buttonStyle(.plain)
            Button("Borderless") { taps += 1 }.buttonStyle(.borderless)
            Button("Glass") { taps += 1 }.buttonStyle(.glass)
            Button("Bordered") { taps += 1 }.buttonStyle(.bordered)
            Button("Prominent") { taps += 1 }.buttonStyle(.borderedProminent)
        }
    }
}

/// Call shapes from iOS 17 and later that must type-check.
private struct NewerShapes: View {
    var body: some View {
        VStack {
            Circle().fill(.red).stroke(.blue, lineWidth: 2).frame(width: 20, height: 20)
            Capsule().fill(.green).strokeBorder(.black, lineWidth: 1).frame(width: 30, height: 10)
            Text("Go ") + Text(Image(systemName: "star"))
            Text("Glass").padding().glassEffect(.regular.tint(.blue).interactive(), in: .circle)
            Text("Plain glass").glassEffect()
            Color.red.clipShape(.rect(cornerRadius: 4)).frame(width: 10, height: 10)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .scrollEdgeEffectHidden(true, for: .bottom)
        .scenePadding(.horizontal)
    }
}

private struct ScrollEffectsHost: View {
    let log: EventLog
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Color.blue.frame(height: 100)
                    .visualEffect { effect, proxy in
                        effect.offset(y: proxy.frame(in: .scrollView).minY < 0 ? 0 : 7)
                    }
                ForEach(0..<10, id: \.self) { i in
                    Text("Cell \(i)").frame(height: 100)
                        .scrollTransition { effect, phase in effect.opacity(phase.isIdentity ? 1 : 0.25) }
                }
                Text("Bottom").frame(height: 100)
                    .onScrollVisibilityChange(threshold: 0.5) { log.events.append($0 ? "bottom shown" : "bottom hidden") }
            }
        }
        .onScrollTargetVisibilityChange(idType: Int.self, threshold: 0.5) { ids in log.events.append("ids \(ids)") }
    }
}

private struct PagingHost: View {
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { i in
                    Text("Page \(i)").containerRelativeFrame(.horizontal)
                }
            }
        }
        .frame(width: 240, height: 100)
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct LifecycleAndEffectTests {
    @Test func dismissingASheetTearsDownItsContent() async throws {
        let log = EventLog()
        let hosted = Hosted(WatchedSheetHost(log: log))
        await hosted.tap(text: "Present")
        await hosted.finishTransitions()
        let presented = try #require(hosted.controller.presentedViewController)
        #expect(hosted.texts.contains("Watched"))
        try await log.waitForEvent("started")
        presented.dismiss(animated: false)
        await hosted.finishTransitions()
        try await log.waitForEvent("cancelled")
        #expect(log.events.contains("disappear"))
        #expect(log.events.contains("cancelled"))
    }

    @Test func releasingAHostingControllerTearsDownItsContent() async throws {
        let log = EventLog()
        var hosted: Hosted<WatchedContent>? = Hosted(WatchedContent(log: log))
        await hosted?.settle()
        try await log.waitForEvent("started")
        hosted?.window.rootViewController = nil
        hosted = nil
        try await log.waitForEvent("cancelled")
        #expect(log.events.contains("disappear"))
        #expect(log.events.contains("cancelled"))
    }

    @Test func writingAnEqualStateValueDoesNotUpdateTheView() async throws {
        let log = EventLog()
        let hosted = Hosted(SameValueHost(log: log))
        await hosted.settle()
        let before = log.bodies["same", default: 0]
        await hosted.tap(text: "Same 0")
        await hosted.settle()
        #expect(log.bodies["same", default: 0] == before)
    }

    @Test func onReceiveOfAPublishedValueSettles() async throws {
        let log = EventLog()
        let feed = Feed()
        let hosted = Hosted(ReceivingHost(log: log, feed: feed))
        for _ in 0..<5 { await hosted.settle() }
        #expect(hosted.texts.contains("Seen 3"))
        let settled = log.bodies["receiving", default: 0]
        for _ in 0..<5 { await hosted.settle() }
        #expect(log.bodies["receiving", default: 0] == settled)
        feed.value = 9
        for _ in 0..<3 { await hosted.settle() }
        #expect(hosted.texts.contains("Seen 9"))
        #expect(log.bodies["receiving", default: 0] <= settled + 2)
    }

    @Test func forEachWithRepeatedIDsLeavesNoStaleViews() async throws {
        let hosted = Hosted(DuplicateHost(items: ["x", "x", "y"]))
        await hosted.settle()
        #expect(hosted.frames(of: "Row x").count == 2)
        hosted.controller.rootView = DuplicateHost(items: ["y"])
        await hosted.settle()
        #expect(hosted.frames(of: "Row x").isEmpty)
        #expect(hosted.frames(of: "Row y").count == 1)
    }

    @Test func viewsUnderEnvironmentModifiersSkipUnchangedBodies() async throws {
        let log = EventLog()
        let hosted = Hosted(StyledParent(log: log))
        await hosted.settle()
        let before = log.bodies["leaf", default: 0]
        #expect(before >= 1)
        await hosted.tap(text: "Tick 0")
        await hosted.settle()
        #expect(hosted.texts.contains("Tick 1"))
        #expect(log.bodies["leaf", default: 0] == before)
    }

    @Test func builtInButtonStylesResolveAndTrigger() async throws {
        let hosted = Hosted(StyledButtons())
        await hosted.settle()
        await hosted.tap(text: "Plain 0")
        #expect(hosted.texts.contains("Plain 1"))
        await hosted.tap(text: "Glass")
        #expect(hosted.texts.contains("Plain 2"))
        await hosted.tap(text: "Borderless")
        #expect(hosted.texts.contains("Plain 3"))
    }

    @Test func newerShapeAndTextCallShapesRender() async throws {
        let hosted = Hosted(NewerShapes())
        await hosted.settle()
        #expect(hosted.texts.contains("Go \u{FFFC}"))
        #expect(hosted.texts.contains("Glass"))
    }

    @Test func positionCentersTheViewOnThePoint() async throws {
        let hosted = Hosted(Color.red.frame(width: 20, height: 10).position(x: 50, y: 40).frame(width: 200, height: 100),
                            size: CGSize(width: 200, height: 100))
        await hosted.settle()
        let frames = hosted.shapeFrames().map(\.rounded)
        #expect(frames.contains(CGRect(x: 40, y: 35, width: 20, height: 10)))
    }

    @Test func containerRelativeFrameUsesTheScrollViewsSize() async throws {
        let hosted = Hosted(PagingHost(), size: CGSize(width: 400, height: 400))
        await hosted.settle()
        await hosted.settle()
        let scroll = try #require(hosted.all(_ScrollHostView.self).first)
        #expect(scroll.contentSize.width == 720)
        let first = try #require(hosted.frame(of: "Page 0"))
        let second = try #require(hosted.frame(of: "Page 1"))
        #expect((second.midX - first.midX).rounded() == 240)
    }

    @Test func scrollEffectsFollowTheScrollPosition() async throws {
        let log = EventLog()
        let hosted = Hosted(ScrollEffectsHost(log: log), size: CGSize(width: 300, height: 400))
        await hosted.settle()
        await hosted.settle()
        let scroll = try #require(hosted.all(_ScrollHostView.self).first)
        // Cells 0 to 2 are wholly visible; cell 3 is half visible, so its transition isn't at identity.
        let cell0 = try #require(hosted.label("Cell 0"))
        let cell3 = try #require(hosted.label("Cell 3"))
        func alpha(_ view: UIView) -> CGFloat {
            var a: CGFloat = 1, v: UIView? = view
            while let current = v { a *= current.alpha; v = current.superview }
            return a
        }
        #expect(alpha(cell0) == 1)
        #expect(alpha(cell3) < 1)
        #expect(log.events.contains("ids [0, 1, 2]"))
        #expect(!log.events.contains("bottom shown"))
        // The visual effect read the scroll view's frame: offset 7 while at the top.
        let effectWrappers = hosted.all(_SwiftUIContainerView.self).filter { $0.transform.ty == 7 }
        #expect(!effectWrappers.isEmpty)

        scroll.contentOffset = CGPoint(x: 0, y: scroll.contentSize.height - scroll.bounds.height)
        await hosted.settle()
        #expect(log.events.contains("bottom shown"))
        #expect(log.events.last { $0.hasPrefix("ids") } == "ids [7, 8, 9]")
        #expect(alpha(cell0) < 1)
    }

    @Test func sheetForANewItemStartsWithNewState() async throws {
        var item: Item? = nil
        let binding = Binding<Item?>(get: { item }, set: { item = $0 })
        let hosted = Hosted(ItemSheetHost(item: binding))
        await hosted.settle()
        item = Item(id: 1)
        hosted.controller.rootView = ItemSheetHost(item: binding)
        await hosted.settle()
        await hosted.finishTransitions()
        await hosted.tap(text: "Item 1 taps 0")
        await hosted.settle()
        // Headless runs have no layout pass for the presented view of their own.
        hosted.controller.presentedViewController?.view.layoutIfNeeded()
        #expect(hosted.texts.contains("Item 1 taps 1"))
        item = Item(id: 2)
        hosted.controller.rootView = ItemSheetHost(item: binding)
        await hosted.settle()
        await hosted.finishTransitions()
        await hosted.finishTransitions()
        hosted.controller.presentedViewController?.view.layoutIfNeeded()
        #expect(hosted.texts.contains("Item 2 taps 0"))
        #expect(!hosted.texts.contains("Item 1 taps 1"))
        #expect(item == Item(id: 2))
    }
}
}
