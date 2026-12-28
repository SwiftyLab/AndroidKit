import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct GuideRow: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: 100, height: 50)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { Issue.record("Missing layout children"); return }
        let first = subviews[0], second = subviews[1]
        #expect(first != second)
        let dimensions = first.dimensions(in: .unspecified)
        #expect(dimensions == second.dimensions(in: .unspecified))
        #expect(dimensions[explicit: HorizontalAlignment.leading] == 4)
        #expect(dimensions[explicit: VerticalAlignment.top] == 6)
        let horizontal = explicitAlignment(of: HorizontalAlignment.leading, in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
        let vertical = explicitAlignment(of: VerticalAlignment.top, in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
        #expect(horizontal == nil && vertical == nil)
        let preferred = spacing(subviews: subviews, cache: &cache)
        let gap = preferred.distance(to: second.spacing, along: .horizontal)
        let left = CGPoint(x: bounds.minX, y: bounds.minY)
        let right = CGPoint(x: bounds.minX + dimensions.width + gap, y: bounds.minY)
        let rtl = subviews.layoutDirection == .rightToLeft
        first.place(at: rtl ? right : left, proposal: .unspecified)
        second.place(at: rtl ? left : right, proposal: .unspecified)
    }
}

private struct OptionalCount: PreferenceKey {
    typealias Value = Int?
    static func reduce(value: inout Int?, nextValue: () -> Int?) { value = (value ?? 0) + (nextValue() ?? 0) }
}

private struct EdgeBounds: PreferenceKey {
    static let defaultValue = CGRect.zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) { value = nextValue() }
}

private struct ChangingWidth: View {
    @State private var expanded = false
    var changed: (CGFloat, CGFloat) -> Void
    var body: some View {
        VStack {
            Button("Resize") { expanded.toggle() }
            Color.orange.frame(width: expanded ? 120 : 60, height: 20)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: changed)
        }
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct GeometryChangesJourneyTests {
    @Test func explicitGuidesReachCustomLayoutInBothDirections() throws {
        var layout = GuideRow()
        var data = layout.animatableData + EmptyAnimatableData.zero
        data.scale(by: 0.5)
        layout.animatableData = data - .zero
        #expect(layout.animatableData.magnitudeSquared == 0)
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            let hosted = Hosted(layout {
                Color.red.frame(width: 20, height: 10)
                    .alignmentGuide(HorizontalAlignment.leading) { _ in 4 }
                    .alignmentGuide(VerticalAlignment.top) { _ in 6 }
                Color.blue.frame(width: 20, height: 10)
            }.environment(\.layoutDirection, direction))
            let frames = hosted.shapeFrames()
            try #require(frames.count == 2)
            #expect((frames[0].minX < frames[1].minX) == (direction == .leftToRight))
            #expect(frames[0].size == frames[1].size)
        }
    }

    @Test func vectorAndAngleChangesPreserveEndpointValues() {
        let start = AnimatablePair<Float, Float>(3, 4)
        var delta = start - .zero
        delta.scale(by: 0.5)
        #expect(delta.magnitudeSquared == 6.25)
        #expect(delta + delta == start)
        var rotation = Angle.zero
        rotation.degrees = 90
        #expect(rotation.radians == .pi / 2 && rotation < .degrees(180))
        #expect(UnitPoint() == .topLeading)
        #expect(Alignment.topLeading.vertical == .top)
    }

    @Test func geometryReportsOldAndNewWidthsAndScrollOrigins() async throws {
        var widths: [(CGFloat, CGFloat)] = []
        let hosted = Hosted(ChangingWidth { widths.append(($0, $1)) })
        await hosted.settle()
        #expect(widths.first?.0 == 60 && widths.first?.1 == 60)
        await hosted.tap(text: "Resize")
        await hosted.settle()
        #expect(widths.last?.0 == 60 && widths.last?.1 == 120)

        var changes: [(CGRect, CGRect)] = []
        let list = Hosted(ScrollView {
            Color.gray.frame(width: 100, height: 1500)
        }.onScrollGeometryChange(for: CGRect.self, of: { $0.bounds }) { changes.append(($0, $1)) })
        await list.settle()
        let view = try #require(list.all(UIScrollView.self).first)
        let previous = view.contentOffset
        view.contentOffset = CGPoint(x: previous.x, y: previous.y + 100)
        await list.settle()
        let change = try #require(changes.last)
        #expect(change.0.origin == previous)
        #expect(change.1 == CGRect(origin: view.contentOffset, size: view.bounds.size))
        #expect(change.1.origin.y - change.0.origin.y == 100)
    }

    @Test func namedSpaceProvidesBoundsAndAnchorCoordinates() async {
        let space = NamedCoordinateSpace.named("Panel")
        var proxy: GeometryProxy?
        let hosted = Hosted(GeometryReader { geometry in
            let _ = { proxy = geometry }()
            Color.red
        }.frame(width: 120, height: 70).coordinateSpace(space))
        await hosted.settle()
        #expect(proxy?.bounds(of: space)?.size == CGSize(width: 120, height: 70))
        #expect(proxy?.containerCornerInsets == RectangleCornerInsets())
        #expect(proxy?.reservedRegions(kind: .occlusion, options: .includeInactive).isEmpty == true)
        let region = ReservedRegion(id: .init(value: 1), kind: .occlusion, frame: .zero, margins: EdgeInsets(), isActive: true)
        #expect(Set([region, region]).count == 1)
        let anchor = Anchor(value: CGPoint(x: 32, y: 16))
        #expect(proxy?[anchor] == CGPoint(x: 32, y: 16))
    }

    @Test func overlayAndBackgroundReadTransformedChildPreferences() async {
        #expect(OptionalCount.defaultValue == nil)
        let content = HStack {
            Text("One").preference(key: OptionalCount.self, value: 1)
            Text("Two").preference(key: OptionalCount.self, value: 2)
        }.transformPreference(OptionalCount.self) { $0 = ($0 ?? 0) * 2 }
        let hosted = Hosted(content
            .overlayPreferenceValue(OptionalCount.self, alignment: .leading) { Text("Front \($0 ?? 0)") }
            .backgroundPreferenceValue(OptionalCount.self, alignment: .trailing) { Text("Back \($0 ?? 0)") })
        await hosted.settle()
        #expect(hosted.texts.contains("Front 6") && hosted.texts.contains("Back 6"))
        var scheme = PreferredColorSchemeKey.defaultValue
        PreferredColorSchemeKey.reduce(value: &scheme) { .dark }
        PreferredColorSchemeKey.reduce(value: &scheme) { .light }
        #expect(scheme == .dark)
        var result = CGRect.zero
        let anchored = Hosted(Color.red.frame(width: 30, height: 20)
            .transformAnchorPreference(key: EdgeBounds.self, value: Anchor<CGRect>.Source.bounds) { $0 = $1.value }
            .onPreferenceChange(EdgeBounds.self) { result = $0 })
        await anchored.settle()
        #expect(result.size == CGSize(width: 30, height: 20))
    }

    @Test func safeAreaInsetsPlaceBarsOnEitherSideOfContent() async throws {
        let hosted = Hosted(Text("Document")
            .safeAreaPadding(2)
            .safeAreaPadding(.horizontal, 4)
            .safeAreaPadding(EdgeInsets(top: 2, leading: 3, bottom: 4, trailing: 5))
            .safeAreaInset(edge: .leading, alignment: .center, spacing: 4) { Text("Before") }
            .safeAreaBar(edge: .trailing, alignment: .center, spacing: 6) { Text("After") }
            .edgesIgnoringSafeArea(.horizontal))
        await hosted.settle()
        let first = try #require(hosted.frame(of: "Before"))
        let center = try #require(hosted.frame(of: "Document"))
        let last = try #require(hosted.frame(of: "After"))
        #expect(first.maxX < center.minX && center.maxX < last.minX)
    }

    @Test func relativeFramesAndRatioFollowAvailableWidth() async {
        let hosted = Hosted(VStack {
            Color.green.containerRelativeFrame(.horizontal, count: 4, span: 2, spacing: 8).frame(height: 20)
            Color.red.containerRelativeFrame(.horizontal) { length, _ in length / 4 }.frame(height: 20)
            Color.blue.aspectRatio(CGSize(width: 2, height: 1), contentMode: .fit).frame(width: 80, height: 80)
            Color.orange.scaledToFill().frame(width: 30, height: 30).frame()
        })
        await hosted.settle()
        let frames = hosted.shapeFrames()
        #expect(frames.map(\.width).sorted() == [30, 80, 100, 196])
        #expect(frames.contains { $0.size == CGSize(width: 80, height: 40) })
    }
}
}
