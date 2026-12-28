// lint-allow: description: Path's description is the string form Path(_:) parses.
import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct ShapeCompositionJourneyTests {
    private let bounds = CGRect(x: 0, y: 0, width: 80, height: 40)

    private func checkShape<S: Shape>(_ shape: S, role: ShapeRole = .fill, box: CGRect) throws {
        #expect(S.role == role)
        #expect(shape.layoutDirectionBehavior == .mirrors)
        let hosted = Hosted(shape.fill(Color.red).frame(width: bounds.width, height: bounds.height))
        let layer = try #require(hosted.all(_ShapeHostView.self).first?.shapeLayer)
        let path = try #require(layer.path)
        #expect(abs(path.boundingBox.minX - box.minX) < 0.001)
        #expect(abs(path.boundingBox.minY - box.minY) < 0.001)
        #expect(abs(path.boundingBox.width - box.width) < 0.001)
        #expect(abs(path.boundingBox.height - box.height) < 0.001)
    }

    @Test func animatingComposedShapesChangesTheMountedPaths() throws {
        let target: OffsetShape<Rectangle> = Rectangle().offset(x: 5, y: 7)
        var moved: OffsetShape<Rectangle> = Rectangle().offset(CGSize.zero)
        moved.animatableData = target.animatableData
        let point = Rectangle().offset(CGPoint(x: 5, y: 7))
        #expect(point.offset == moved.offset)
        try checkShape(moved, box: bounds.offsetBy(dx: 5, dy: 7))
        try checkShape(moved.inset(by: 2), box: CGRect(x: 7, y: 9, width: 76, height: 36))

        var scale = Rectangle().scale(1)
        scale.animatableData = Rectangle().scale(x: 0.5, y: 0.25, anchor: .bottomTrailing).animatableData
        try checkShape(scale, box: CGRect(x: 40, y: 30, width: 40, height: 10))

        var rotation = Rectangle().rotation(.zero, anchor: .topLeading)
        rotation.animatableData = Rectangle().rotation(.degrees(90)).animatableData
        try checkShape(rotation, box: CGRect(x: 20, y: -20, width: 40, height: 80))
        try checkShape(rotation.inset(by: 3), box: CGRect(x: 23, y: -17, width: 34, height: 74))

        var composed = moved.transform(CGAffineTransform(translationX: 8, y: 2))
        let updated = Rectangle().offset(CGPoint(x: 2, y: 3)).transform(.identity)
        composed.animatableData = updated.animatableData
        try checkShape(composed, box: bounds.offsetBy(dx: 10, dy: 5))
        try checkShape(Rectangle().size(width: 20, height: 14, anchor: .bottomTrailing),
                       box: CGRect(x: 60, y: 26, width: 20, height: 14))
    }

    @Test func foregroundAndInsetStrokesAreSeparateLayers() throws {
        let edge = StrokeStyle(lineWidth: 4)
        let row = Rectangle().fill(Color.yellow)
            .fill(Color.blue)
            .stroke(Color.red, style: edge)
            .strokeBorder(Color.white, lineWidth: 8)
        let hosted = Hosted(row.frame(width: 80, height: 40))
        let layers = hosted.all(_ShapeHostView.self).map(\.shapeLayer)
        try #require(layers.count == 4)
        #expect(layers.compactMap(\.path).map(\.boundingBox) == [bounds, bounds, bounds, bounds.insetBy(dx: 4, dy: 4)])
        #expect(layers[2].lineWidth == 4)
        #expect(layers[3].lineWidth == 8)
        let other = Hosted(Rectangle().fill(Color.blue)
            .stroke(Color.black, lineWidth: 2)
            .strokeBorder(Color.red, style: edge)
            .frame(width: 80, height: 40))
        let paths = other.all(_ShapeHostView.self).compactMap { $0.shapeLayer.path?.boundingBox }
        #expect(paths == [bounds, bounds, bounds.insetBy(dx: 2, dy: 2)])
    }

    @Test func systemBordersKeepInsetsAcrossRepeatedComposition() throws {
        #expect(TextInputBorderShape.textInputBorder == .roundedRectangle)
        #expect(TextInputBorderShape.capsule != .roundedRectangle)
        for shape in [TextInputBorderShape.automatic, .capsule, .roundedRectangle] {
            try checkShape(shape.inset(by: 1).inset(by: 2), box: bounds.insetBy(dx: 3, dy: 3))
        }
        for shape in [ButtonBorderShape.buttonBorder, .capsule, .circle] {
            let box = shape == .circle ? CGRect(x: 20, y: 0, width: 40, height: 40) : bounds
            try checkShape(shape, box: box)
            try checkShape(shape.inset(by: 2).inset(by: 3), box: box.insetBy(dx: 5, dy: 5))
        }
        try checkShape(Capsule.capsule(style: .circular), box: bounds)
    }

    @Test func strokeAsAShapeRetainsItsRoleAndOutline() throws {
        let line = Path {
            $0.move(to: CGPoint(x: 10, y: 20))
            $0.addLine(to: CGPoint(x: 70, y: 20))
        }
        let box = CGRect(x: 10, y: 17, width: 60, height: 6)
        try checkShape(line.stroke(lineWidth: 6), role: .stroke, box: box)
        try checkShape(line.stroke(style: StrokeStyle(lineWidth: 6)), role: .stroke, box: box)
        #expect(Set([ShapeRole.fill, .stroke, .separator, .stroke]).count == 3)
    }

    @Test func mixedCurveElementsSurviveCopyingAndTrimming() throws {
        let path = Path {
            $0.move(to: .zero)
            $0.addLine(to: CGPoint(x: 8, y: 0))
            $0.addQuadCurve(to: CGPoint(x: 16, y: 0), control: CGPoint(x: 12, y: 8))
            $0.addCurve(to: CGPoint(x: 24, y: 0), control1: CGPoint(x: 18, y: 8), control2: CGPoint(x: 22, y: 8))
            $0.closeSubpath()
        }
        let copy = Path(path.cgPath)
        var elements: [Path.Element] = []
        copy.forEach { elements.append($0) }
        #expect(elements == [
            .move(to: .zero), .line(to: CGPoint(x: 8, y: 0)),
            .quadCurve(to: CGPoint(x: 16, y: 0), control: CGPoint(x: 12, y: 8)),
            .curve(to: CGPoint(x: 24, y: 0), control1: CGPoint(x: 18, y: 8), control2: CGPoint(x: 22, y: 8)),
            .closeSubpath
        ])
        #expect(copy.description == "0 0 m 8 0 l 12 8 16 0 q 18 8 22 8 24 0 c h")
        #expect(copy.trimmedPath(from: -1, to: 2) == copy)
        #expect(copy.trimmedPath(from: 0.8, to: 0.2).isEmpty)
        let part = copy.trimmedPath(from: 0.1, to: 0.5)
        #expect(part.boundingRect.minX > 0)
        #expect(part.boundingRect.height > 0)
        try checkShape(part, box: part.boundingRect)
    }

    @Test func relativeArcsAndUnevenCornersPreserveGeometry() throws {
        let radii = RectangleCornerRadii(topLeading: 2, bottomLeading: 4, bottomTrailing: 6, topTrailing: 8)
        let rounded = Path(roundedRect: bounds, cornerRadii: radii)
        try checkShape(rounded, box: bounds)
        var arc = Path()
        arc.addRelativeArc(center: CGPoint(x: 20, y: 20), radius: 10, startAngle: .zero, delta: .degrees(90))
        let end = try #require(arc.currentPoint)
        #expect(abs(end.x - 20) < 0.001)
        #expect(abs(end.y - 30) < 0.001)
    }
}
}
