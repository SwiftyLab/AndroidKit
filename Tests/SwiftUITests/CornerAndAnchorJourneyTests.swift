import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct PointsPreference: PreferenceKey {
    static let defaultValue: [CGPoint] = []
    static func reduce(value: inout [CGPoint], nextValue: () -> [CGPoint]) { value += nextValue() }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct CornerAndAnchorJourneyTests {
    @Test func anchorsResolveInWindowCoordinatesAfterLayout() async throws {
        let sources: [Anchor<CGPoint>.Source] = [
            .topLeading, .top, .topTrailing, .leading, .center, .trailing,
            .bottomLeading, .bottom, .bottomTrailing, .point(CGPoint(x: 6, y: 8))
        ]
        var reported: [CGPoint] = []
        let hosted = Hosted(Color.blue.frame(width: 80, height: 50)
            .anchorPreference(key: PointsPreference.self, value: Anchor<[CGPoint]>.Source(sources)) { $0.value }
            .onPreferenceChange(PointsPreference.self) { reported = $0 })
        await hosted.settle()
        let rect = try #require(hosted.shapeFrames().first)
        let expected = [rect.minY, rect.midY, rect.maxY].flatMap { y in
            [rect.minX, rect.midX, rect.maxX].map { x in CGPoint(x: x, y: y) }
        }
        #expect(reported == expected + [CGPoint(x: rect.minX + 6, y: rect.minY + 8)])
        let inset = CGRect(x: 4, y: 3, width: 10, height: 8)
        #expect(Anchor<CGRect>.Source.rect(inset).resolve(rect) == inset.offsetBy(dx: rect.minX, dy: rect.minY))
        let optional: Anchor<CGPoint>.Source? = .center
        let missing: Anchor<CGPoint>.Source? = nil
        #expect(Anchor<CGPoint?>.Source(optional).resolve(rect) == CGPoint(x: rect.midX, y: rect.midY))
        #expect(Anchor<CGPoint?>.Source(missing).resolve(rect) == nil)
        let group = Set([Anchor(value: 5), Anchor(value: 5), Anchor(value: 8)])
        #expect(group.count == 2)
    }

    @Test func animatedCornersRespectCornerOrderAndStyle() throws {
        let size = CGSize(width: 80, height: 40)
        let capsule = Capsule()
        #expect(capsule.corners(in: nil) == nil)
        #expect(capsule.corners(in: size) == .fixed(20))
        #expect(Rectangle().corners(in: size) == .fixed(0))
        #expect(RoundedRectangle(cornerRadius: 8).inset(by: 3).corners(in: size) == .fixed(5))

        let uneven = UnevenRoundedRectangle(topLeadingRadius: 2, bottomLeadingRadius: 6,
                                             bottomTrailingRadius: 8, topTrailingRadius: 4)
        let target = try #require(uneven.corners(in: size))
        #expect(target == RoundedRectangularShapeCorners(topLeading: 2, topTrailing: 4, bottomLeading: 6, bottomTrailing: 8))
        var delta = target.animatableData - .zero
        #expect(delta.magnitudeSquared == 120)
        delta.scale(by: 0.5)
        var halfway = RoundedRectangularShapeCorners.fixed(0)
        halfway.animatableData = .zero + delta
        #expect(halfway.animatableData == delta)
        #expect(Edge.Corner.allCases.map { halfway[$0] } == [1, 2, 3, 4])
        #expect(Set([halfway, target, halfway]).count == 2)

        var concentric = RoundedRectangularShapeCorners.concentric
        concentric.animatableData = RoundedRectangularShapeCorners.fixed(5).animatableData
        #expect(concentric == .concentric(minimum: 5))
        var radius: Edge.Corner.Style = 7.5
        var change = radius.animatableData - Edge.Corner.Style.fixed(1.5).animatableData
        change.scale(by: 0.5)
        radius.animatableData = .zero + change
        #expect(radius.animatableData == change)
        #expect(change.magnitudeSquared == 9)
        #expect(radius == .fixed(3))
    }

    @Test func selectiveCornerInsetsBecomeMeasuredLayoutPadding() throws {
        let corners = RectangleCornerInsets(topLeading: CGSize(width: 2, height: 8),
                                            topTrailing: CGSize(width: 4, height: 5),
                                            bottomLeading: CGSize(width: 6, height: 9),
                                            bottomTrailing: CGSize(width: 10, height: 12))
        let initial = EdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4)
        var padding = EdgeInsets()
        padding.animatableData = initial.inset(by: corners, edges: [.top, .leading]).animatableData
        #expect(padding == EdgeInsets(top: 9, leading: 8, bottom: 3, trailing: 4))
        #expect(initial.inset(by: corners) == EdgeInsets(top: 9, leading: 8, bottom: 15, trailing: 14))
        #expect(Set([corners, RectangleCornerInsets(), corners]).count == 2)
        let hosted = Hosted(Color.red.frame(width: 40, height: 20).padding(padding).background(Color.blue))
        let frames = hosted.shapeFrames().sorted { $0.width < $1.width }
        try #require(frames.count == 2)
        #expect(frames[1].size == CGSize(width: 52, height: 32))
        #expect(frames[0].minX - frames[1].minX == 8)
        #expect(frames[0].minY - frames[1].minY == 9)
        let selected = Edge.Corner.Set.top.union(.leading)
        #expect(Edge.Corner.Set.all.subtracting(selected) == Edge.Corner.Set(Edge.Corner.bottomTrailing))
        #expect(HorizontalEdge.Set(.leading).union(HorizontalEdge.Set(.trailing)) == .all)
    }

    @Test func decodedAnimationParametersRecreateTheOriginalPath() throws {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        let original = UnitPoint(x: 0.25, y: 0.75)
        let angle = Angle.degrees(30)
        var pivot = UnitPoint.center
        var turn = Angle.zero
        pivot.animatableData = try decoder.decode(UnitPoint.self, from: encoder.encode(original)).animatableData
        turn.animatableData = try decoder.decode(Angle.self, from: encoder.encode(angle)).animatableData
        #expect(pivot == original)
        #expect(turn == angle)
        let shape = Rectangle().rotation(turn, anchor: pivot)
        let hosted = Hosted(shape.fill(Color.green).frame(width: 60, height: 32))
        let layer = try #require(hosted.all(_ShapeHostView.self).first?.shapeLayer)
        let drawn = try #require(layer.path)
        let expected = Rectangle().rotation(angle, anchor: original)
        #expect(Path(drawn) == expected.path(in: CGRect(x: 0, y: 0, width: 60, height: 32)))
    }
}
}
