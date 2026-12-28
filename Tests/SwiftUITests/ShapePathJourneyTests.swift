import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct ShapePathJourneyTests {
    @Test func matchingCornerGroupsInterpolateToSameOutline() {
        let corner = Edge.Corner.Style.fixed(8)
        let shapes: [ConcentricRectangle] = [
            .rect(topLeadingCorner: corner, topTrailingCorner: corner, bottomLeadingCorner: corner, bottomTrailingCorner: corner),
            .rect(uniformTopCorners: corner, uniformBottomCorners: corner),
            .rect(uniformTopCorners: corner, bottomLeadingCorner: corner, bottomTrailingCorner: corner),
            .rect(uniformBottomCorners: corner, topLeadingCorner: corner, topTrailingCorner: corner),
            .rect(uniformLeadingCorners: corner, uniformTrailingCorners: corner),
            .rect(uniformLeadingCorners: corner, topTrailingCorner: corner, bottomTrailingCorner: corner),
            .rect(uniformTrailingCorners: corner, topLeadingCorner: corner, bottomLeadingCorner: corner)
        ]
        let rect = CGRect(x: 1, y: 2, width: 88, height: 44)
        let reference = ConcentricRectangle(corners: .fixed(4))
        for var shape in shapes {
            let initial = shape.animatableData
            var delta = ConcentricRectangle.AnimatableData.zero - initial
            delta.scale(by: 0.5)
            shape.animatableData = initial + delta
            #expect(shape.animatableData.magnitudeSquared == 64)
            #expect(shape.path(in: rect) == reference.path(in: rect))
        }
        var rounded = RoundedRectangle(cornerRadius: 8)
        rounded.animatableData.scale(by: 0.5)
        #expect(rounded.cornerSize == CGSize(width: 4, height: 4))
    }

    @Test func insetsAndPathBatchesRetainTheirCoordinates() {
        let rect = CGRect(x: 0, y: 0, width: 50, height: 30)
        let inner = rect.insetBy(dx: 3, dy: 3)
        #expect(Ellipse().inset(by: 3).path(in: rect).boundingRect == inner)
        #expect(ContainerRelativeShape().inset(by: 3).path(in: rect).boundingRect == inner)
        #expect(Circle().inset(by: 3).path(in: rect).boundingRect == CGRect(x: 13, y: 3, width: 24, height: 24))
        let uneven = UnevenRoundedRectangle(topLeadingRadius: 8, bottomTrailingRadius: 10)
        // The curved corners use trigonometric tangent points.
        let outline = uneven.inset(by: 3).path(in: rect).boundingRect
        #expect(abs(outline.minX - inner.minX) < 1e-8)
        #expect(abs(outline.minY - inner.minY) < 1e-8)
        #expect(abs(outline.maxX - inner.maxX) < 1e-8)
        #expect(abs(outline.maxY - inner.maxY) < 1e-8)

        var batches = Path()
        batches.addRects([rect, inner], transform: .init(translationX: 10, y: 10))
        let before = batches
        batches.addLines([.zero, CGPoint(x: 5, y: 5), CGPoint(x: 10, y: 10)])
        #expect(before.boundingRect == rect.offsetBy(dx: 10, dy: 10))
        #expect(batches.boundingRect == CGRect(x: 0, y: 0, width: 60, height: 40))
    }

    @Test func shapeOverloadsMountDrawingLayersWithExplicitLineWidths() {
        let shape = Rectangle()
        let line = StrokeStyle(lineWidth: 4)
        func fill<V: View>(_ make: (Color, FillStyle) -> V) -> V { make(.orange, FillStyle()) }
        func stroke<V: View>(_ make: (Color, StrokeStyle) -> V) -> V { make(.blue, line) }
        func outline<V: View>(_ make: (Color, CGFloat) -> V) -> V { make(.blue, 4) }
        func border<V: View>(_ make: (StrokeStyle, Bool) -> V) -> V { make(line, true) }
        func inner<V: View>(_ make: (CGFloat, Bool) -> V) -> V { make(4, false) }
        let tiles = [
            AnyView(shape.fill(style: FillStyle())),
            AnyView(fill(shape.fill(_:style:))),
            AnyView(stroke(shape.stroke(_:style:))),
            AnyView(outline(shape.stroke(_:lineWidth:))),
            AnyView(border(shape.strokeBorder(style:antialiased:))),
            AnyView(inner(shape.strokeBorder(lineWidth:antialiased:))),
            AnyView(shape.strokeBorder(Color.blue, style: line, antialiased: true)),
            AnyView(shape.strokeBorder(Color.orange, lineWidth: 4, antialiased: false))
        ]
        let hosted = Hosted(VStack {
            ForEach(tiles.indices, id: \.self) { index in
                tiles[index].frame(width: 40, height: 30)
            }
        })
        let layers = hosted.all(_ShapeHostView.self).compactMap(\.shapeLayer)
        #expect(layers.count == tiles.count)
        let strokes = layers.filter { $0.strokeColor != nil }
        #expect(strokes.count == 6)
        #expect(strokes.allSatisfy { $0.lineWidth == 4 })
    }
}
}
