// Shapes made from shapes (offset, scaled, rotated, transformed, stroked), the shape views that fill and stroke
// them, roles, system shapes, and path elements, trimming and arcs.
import CoreGraphics
import Foundation
import UIKit

// MARK: Roles

/// What a shape is drawn as.
public enum ShapeRole: Hashable, Sendable {
    case fill, stroke, separator

    public static func == (a: ShapeRole, b: ShapeRole) -> Bool {
        switch (a, b) {
        case (.fill, .fill), (.stroke, .stroke), (.separator, .separator): true
        default: false
        }
    }

    public func hash(into hasher: inout Hasher) {
        switch self {
        case .fill: hasher.combine(0)
        case .stroke: hasher.combine(1)
        case .separator: hasher.combine(2)
        }
    }
}

extension Shape {
    public static var role: ShapeRole { .fill }
    public var layoutDirectionBehavior: LayoutDirectionBehavior { .mirrors }
}

// MARK: Shapes made from shapes

/// A shape moved by an offset.
public struct OffsetShape<Content>: Shape where Content: Shape {
    public var shape: Content
    public var offset: CGSize

    public init(shape: Content, offset: CGSize) {
        self.shape = shape
        self.offset = offset
    }

    public func path(in rect: CGRect) -> Path { shape.path(in: rect).offsetBy(dx: offset.width, dy: offset.height) }

    public static var role: ShapeRole { Content.role }
    public var layoutDirectionBehavior: LayoutDirectionBehavior { shape.layoutDirectionBehavior }

    public typealias AnimatableData = AnimatablePair<Content.AnimatableData, AnimatablePair<CGFloat, CGFloat>>
    public var animatableData: OffsetShape<Content>.AnimatableData {
        get { AnimatablePair(shape.animatableData, AnimatablePair(offset.width, offset.height)) }
        set {
            shape.animatableData = newValue.first
            offset = CGSize(width: newValue.second.first, height: newValue.second.second)
        }
    }
}

extension OffsetShape: InsettableShape where Content: InsettableShape {
    public typealias InsetShape = OffsetShape<Content.InsetShape>
    public func inset(by amount: CGFloat) -> OffsetShape<Content.InsetShape> { OffsetShape<Content.InsetShape>(shape: shape.inset(by: amount), offset: offset) }
}

/// A shape scaled about an anchor.
public struct ScaledShape<Content>: Shape where Content: Shape {
    public var shape: Content
    public var scale: CGSize
    public var anchor: UnitPoint

    public init(shape: Content, scale: CGSize, anchor: UnitPoint = .center) {
        self.shape = shape
        self.scale = scale
        self.anchor = anchor
    }

    public func path(in rect: CGRect) -> Path {
        let x = rect.minX + anchor.x * rect.width, y = rect.minY + anchor.y * rect.height
        let t = CGAffineTransform(translationX: -x, y: -y).concatenating(CGAffineTransform(scaleX: scale.width, y: scale.height))
            .concatenating(CGAffineTransform(translationX: x, y: y))
        return shape.path(in: rect).applying(t)
    }

    public static var role: ShapeRole { Content.role }
    public var layoutDirectionBehavior: LayoutDirectionBehavior { shape.layoutDirectionBehavior }

    public typealias AnimatableData = AnimatablePair<Content.AnimatableData, AnimatablePair<AnimatablePair<CGFloat, CGFloat>, UnitPoint.AnimatableData>>
    public var animatableData: ScaledShape<Content>.AnimatableData {
        get { AnimatablePair(shape.animatableData, AnimatablePair(AnimatablePair(scale.width, scale.height), anchor.animatableData)) }
        set {
            shape.animatableData = newValue.first
            scale = CGSize(width: newValue.second.first.first, height: newValue.second.first.second)
            anchor.animatableData = newValue.second.second
        }
    }
}

/// A shape rotated about an anchor.
public struct RotatedShape<Content>: Shape where Content: Shape {
    public var shape: Content
    public var angle: Angle
    public var anchor: UnitPoint

    public init(shape: Content, angle: Angle, anchor: UnitPoint = .center) {
        self.shape = shape
        self.angle = angle
        self.anchor = anchor
    }

    public func path(in rect: CGRect) -> Path {
        let x = rect.minX + anchor.x * rect.width, y = rect.minY + anchor.y * rect.height
        let t = CGAffineTransform(translationX: -x, y: -y).concatenating(CGAffineTransform(rotationAngle: CGFloat(angle.radians)))
            .concatenating(CGAffineTransform(translationX: x, y: y))
        return shape.path(in: rect).applying(t)
    }

    public static var role: ShapeRole { Content.role }
    public var layoutDirectionBehavior: LayoutDirectionBehavior { shape.layoutDirectionBehavior }

    public typealias AnimatableData = AnimatablePair<Content.AnimatableData, AnimatablePair<Angle.AnimatableData, UnitPoint.AnimatableData>>
    public var animatableData: RotatedShape<Content>.AnimatableData {
        get { AnimatablePair(shape.animatableData, AnimatablePair(angle.animatableData, anchor.animatableData)) }
        set {
            shape.animatableData = newValue.first
            angle.animatableData = newValue.second.first
            anchor.animatableData = newValue.second.second
        }
    }
}

extension RotatedShape: InsettableShape where Content: InsettableShape {
    public typealias InsetShape = RotatedShape<Content.InsetShape>
    public func inset(by amount: CGFloat) -> RotatedShape<Content.InsetShape> {
        RotatedShape<Content.InsetShape>(shape: shape.inset(by: amount), angle: angle, anchor: anchor)
    }
}

/// A shape with an affine transform applied to its path.
public struct TransformedShape<Content>: Shape where Content: Shape {
    public var shape: Content
    public var transform: CGAffineTransform

    public init(shape: Content, transform: CGAffineTransform) {
        self.shape = shape
        self.transform = transform
    }

    public func path(in rect: CGRect) -> Path { shape.path(in: rect).applying(transform) }

    public static var role: ShapeRole { Content.role }
    public var layoutDirectionBehavior: LayoutDirectionBehavior { shape.layoutDirectionBehavior }

    public typealias AnimatableData = Content.AnimatableData
    public var animatableData: TransformedShape<Content>.AnimatableData {
        get { shape.animatableData }
        set { shape.animatableData = newValue }
    }
}

/// A shape's stroke, as a shape to fill.
struct _StrokedShape<Content: Shape>: Shape {
    var shape: Content
    var style: StrokeStyle
    func path(in rect: CGRect) -> Path { shape.path(in: rect).strokedPath(style) }
    static var role: ShapeRole { .stroke }
}

extension Shape {
    public func offset(_ offset: CGSize) -> OffsetShape<Self> { OffsetShape(shape: self, offset: offset) }
    public func offset(_ offset: CGPoint) -> OffsetShape<Self> { OffsetShape(shape: self, offset: CGSize(width: offset.x, height: offset.y)) }
    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> OffsetShape<Self> { OffsetShape(shape: self, offset: CGSize(width: x, height: y)) }

    public func scale(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> ScaledShape<Self> {
        ScaledShape(shape: self, scale: CGSize(width: x, height: y), anchor: anchor)
    }

    public func scale(_ scale: CGFloat, anchor: UnitPoint = .center) -> ScaledShape<Self> { self.scale(x: scale, y: scale, anchor: anchor) }

    public func rotation(_ angle: Angle, anchor: UnitPoint = .center) -> RotatedShape<Self> { RotatedShape(shape: self, angle: angle, anchor: anchor) }

    public func transform(_ transform: CGAffineTransform) -> TransformedShape<Self> { TransformedShape(shape: self, transform: transform) }

    /// The shape made in a rectangle of `size`, placed at `anchor` in the proposed rectangle.
    public func size(_ size: CGSize, anchor: UnitPoint) -> some Shape { _SizedShape(shape: self, size: size, anchor: anchor) }

    public func size(width: CGFloat, height: CGFloat, anchor: UnitPoint) -> some Shape {
        size(CGSize(width: width, height: height), anchor: anchor)
    }

    /// The area the shape's outline covers, as a shape: filled, it draws the outline.
    public func stroke(style: StrokeStyle) -> some Shape { _StrokedShape(shape: self, style: style) }

    public func stroke(lineWidth: CGFloat = 1) -> some Shape { _StrokedShape(shape: self, style: StrokeStyle(lineWidth: lineWidth)) }

    /// The shape filled with the foreground style.
    public func fill(style: FillStyle = FillStyle()) -> some View { _ShapeView(shape: self, style: ForegroundStyle(), fillStyle: style) }

    /// The shape filled with `content` (the older form, without a default style).
    @_disfavoredOverload
    public func fill<S>(_ content: S, style: FillStyle = FillStyle()) -> some View where S: ShapeStyle {
        _ShapeView(shape: self, style: content, fillStyle: style)
    }

    /// The shape's outline (the older form, without the antialiasing flag).
    @_disfavoredOverload
    public func stroke<S>(_ content: S, style: StrokeStyle) -> some View where S: ShapeStyle {
        StrokeShapeView(shape: self, style: content, strokeStyle: style, isAntialiased: true, background: EmptyView())
    }

    @_disfavoredOverload
    public func stroke<S>(_ content: S, lineWidth: CGFloat = 1) -> some View where S: ShapeStyle {
        StrokeShapeView(shape: self, style: content, strokeStyle: StrokeStyle(lineWidth: lineWidth), isAntialiased: true, background: EmptyView())
    }
}

extension InsettableShape {
    /// The outline drawn inside the shape's edge, in the foreground style.
    @_disfavoredOverload
    public func strokeBorder(style: StrokeStyle, antialiased: Bool = true) -> some View {
        strokeBorder(ForegroundStyle(), style: style, antialiased: antialiased)
    }

    @_disfavoredOverload
    public func strokeBorder(lineWidth: CGFloat = 1, antialiased: Bool = true) -> some View {
        strokeBorder(ForegroundStyle(), lineWidth: lineWidth, antialiased: antialiased)
    }

    @_disfavoredOverload
    public func strokeBorder<S>(_ content: S, style: StrokeStyle, antialiased: Bool = true) -> some View where S: ShapeStyle {
        StrokeBorderShapeView(shape: self, style: content, strokeStyle: style, isAntialiased: antialiased, background: EmptyView())
    }

    @_disfavoredOverload
    public func strokeBorder<S>(_ content: S, lineWidth: CGFloat = 1, antialiased: Bool = true) -> some View where S: ShapeStyle {
        StrokeBorderShapeView(shape: self, style: content, strokeStyle: StrokeStyle(lineWidth: lineWidth), isAntialiased: antialiased,
                              background: EmptyView())
    }
}

// MARK: Shape views

/// A view that draws a shape, which more fills and strokes can be layered over.
nonisolated public protocol ShapeView<Content>: View {
    associatedtype Content: Shape
    var shape: Self.Content { get }
}

extension _ShapeView: ShapeView {}

extension ShapeView {
    /// This view with the shape filled over it.
    public func fill<S>(_ content: S = .foreground, style: FillStyle = FillStyle()) -> FillShapeView<Self.Content, S, Self> where S: ShapeStyle {
        FillShapeView(shape: shape, style: content, fillStyle: style, background: self)
    }

    /// This view with the shape's outline drawn over it.
    public func stroke<S>(_ content: S, style: StrokeStyle, antialiased: Bool = true) -> StrokeShapeView<Self.Content, S, Self> where S: ShapeStyle {
        StrokeShapeView(shape: shape, style: content, strokeStyle: style, isAntialiased: antialiased, background: self)
    }

    public func stroke<S>(_ content: S, lineWidth: CGFloat = 1, antialiased: Bool = true) -> StrokeShapeView<Self.Content, S, Self> where S: ShapeStyle {
        StrokeShapeView(shape: shape, style: content, strokeStyle: StrokeStyle(lineWidth: lineWidth), isAntialiased: antialiased, background: self)
    }
}

extension ShapeView where Self.Content: InsettableShape {
    /// This view with the shape's outline drawn inside its edge, over it.
    public func strokeBorder<S>(_ content: S = .foreground, style: StrokeStyle, antialiased: Bool = true) -> StrokeBorderShapeView<Self.Content, S, Self>
        where S: ShapeStyle
    {
        StrokeBorderShapeView(shape: shape, style: content, strokeStyle: style, isAntialiased: antialiased, background: self)
    }

    public func strokeBorder<S>(_ content: S = .foreground, lineWidth: CGFloat = 1, antialiased: Bool = true)
        -> StrokeBorderShapeView<Self.Content, S, Self> where S: ShapeStyle
    {
        StrokeBorderShapeView(shape: shape, style: content, strokeStyle: StrokeStyle(lineWidth: lineWidth), isAntialiased: antialiased,
                              background: self)
    }
}

/// A shape filled with a style, drawn over a background view.
nonisolated public struct FillShapeView<Content, Style, Background>: ShapeView where Content: Shape, Style: ShapeStyle, Background: View {
    public var shape: Content
    public var style: Style
    public var fillStyle: FillStyle
    public var background: Background

    public init(shape: Content, style: Style, fillStyle: FillStyle, background: Background) {
        self.shape = shape
        self.style = style
        self.fillStyle = fillStyle
        self.background = background
    }

    public var body: some View {
        _LayeredShapeView(background: background, shape: _ShapeView(shape: shape, style: style, fillStyle: fillStyle))
    }
}

/// A shape's outline drawn with a style, over a background view.
nonisolated public struct StrokeShapeView<Content, Style, Background>: ShapeView where Content: Shape, Style: ShapeStyle, Background: View {
    public var shape: Content
    public var style: Style
    public var strokeStyle: StrokeStyle
    public var isAntialiased: Bool
    public var background: Background

    public init(shape: Content, style: Style, strokeStyle: StrokeStyle, isAntialiased: Bool, background: Background) {
        self.shape = shape
        self.style = style
        self.strokeStyle = strokeStyle
        self.isAntialiased = isAntialiased
        self.background = background
    }

    public var body: some View {
        _LayeredShapeView(background: background, shape: _ShapeView(shape: shape, style: style, stroke: strokeStyle))
    }
}

/// A shape's outline drawn inside its edge with a style, over a background view.
nonisolated public struct StrokeBorderShapeView<Content, Style, Background>: ShapeView where Content: InsettableShape, Style: ShapeStyle, Background: View {
    public var shape: Content
    public var style: Style
    public var strokeStyle: StrokeStyle
    public var isAntialiased: Bool
    public var background: Background

    public init(shape: Content, style: Style, strokeStyle: StrokeStyle, isAntialiased: Bool, background: Background) {
        self.shape = shape
        self.style = style
        self.strokeStyle = strokeStyle
        self.isAntialiased = isAntialiased
        self.background = background
    }

    public var body: some View {
        _LayeredShapeView(background: background, shape: _ShapeView(shape: shape.inset(by: strokeStyle.lineWidth / 2), style: style, stroke: strokeStyle))
    }
}

/// A shape view drawn over another; just the shape when there's nothing under it.
struct _LayeredShapeView<Background: View, Layer: View>: View {
    let background: Background
    let shape: Layer

    var body: some View {
        if Background.self == EmptyView.self {
            shape
        } else {
            ZStack {
                background
                shape
            }
        }
    }
}

// MARK: System shapes

extension ButtonBorderShape: InsettableShape {
    public typealias AnimatableData = EmptyAnimatableData

    public func path(in rect: CGRect) -> Path { _ButtonBorderPath.path(self, inset: 0, in: rect) }

    public func inset(by amount: CGFloat) -> some InsettableShape { _InsetButtonBorder(shape: self, amount: amount) }
}

struct _InsetButtonBorder: InsettableShape {
    let shape: ButtonBorderShape
    let amount: CGFloat
    func path(in rect: CGRect) -> Path { _ButtonBorderPath.path(shape, inset: amount, in: rect) }
    func inset(by amount: CGFloat) -> _InsetButtonBorder { _InsetButtonBorder(shape: shape, amount: self.amount + amount) }
}

enum _ButtonBorderPath {
    static func path(_ shape: ButtonBorderShape, inset: CGFloat, in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        switch shape {
        case .capsule: return Capsule().path(in: r)
        case .circle: return Circle().path(in: r)
        default: return RoundedRectangle(cornerRadius: max(0, 8 - inset)).path(in: r)
        }
    }
}

extension Shape where Self == ButtonBorderShape {
    public static var buttonBorder: ButtonBorderShape { .automatic }
}

extension Shape where Self == Capsule {
    public static func capsule(style: RoundedCornerStyle) -> Self { Capsule(style: style) }
}

/// The shape of a text field's border.
public struct TextInputBorderShape: InsettableShape, Equatable {
    public typealias AnimatableData = EmptyAnimatableData
    let isCapsule: Bool
    var insetAmount: CGFloat = 0

    public static var automatic: TextInputBorderShape { TextInputBorderShape(isCapsule: false) }
    public static var capsule: TextInputBorderShape { TextInputBorderShape(isCapsule: true) }
    public static var roundedRectangle: TextInputBorderShape { TextInputBorderShape(isCapsule: false) }

    public func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        return isCapsule ? Capsule().path(in: r) : RoundedRectangle(cornerRadius: max(0, 6 - insetAmount)).path(in: r)
    }

    public func inset(by amount: CGFloat) -> some InsettableShape {
        var shape = self
        shape.insetAmount += amount
        return shape
    }

    public static func == (a: TextInputBorderShape, b: TextInputBorderShape) -> Bool { a.isCapsule == b.isCapsule && a.insetAmount == b.insetAmount }
}

extension Shape where Self == TextInputBorderShape {
    public static var textInputBorder: TextInputBorderShape { .automatic }
}

extension ContainerRelativeShape {
    public typealias AnimatableData = EmptyAnimatableData
}

// MARK: Rounded rectangular shapes

/// The corner styles of a rounded rectangle.
public struct RoundedRectangularShapeCorners: Hashable, Sendable, Animatable {
    public var topLeading: Edge.Corner.Style
    public var topTrailing: Edge.Corner.Style
    public var bottomLeading: Edge.Corner.Style
    public var bottomTrailing: Edge.Corner.Style

    public init(topLeading: Edge.Corner.Style = 0, topTrailing: Edge.Corner.Style = 0, bottomLeading: Edge.Corner.Style = 0,
                bottomTrailing: Edge.Corner.Style = 0) {
        self.topLeading = topLeading
        self.topTrailing = topTrailing
        self.bottomLeading = bottomLeading
        self.bottomTrailing = bottomTrailing
    }

    public init(all: Edge.Corner.Style) { self.init(topLeading: all, topTrailing: all, bottomLeading: all, bottomTrailing: all) }

    public static func fixed(_ radius: CGFloat) -> RoundedRectangularShapeCorners { RoundedRectangularShapeCorners(all: .fixed(radius)) }
    public static var concentric: RoundedRectangularShapeCorners { RoundedRectangularShapeCorners(all: .concentric) }
    public static func concentric(minimum: Edge.Corner.Style? = nil) -> RoundedRectangularShapeCorners {
        RoundedRectangularShapeCorners(all: .concentric(minimum: minimum))
    }

    public subscript(corner: Edge.Corner) -> Edge.Corner.Style {
        switch corner {
        case .topLeading: topLeading
        case .topTrailing: topTrailing
        case .bottomLeading: bottomLeading
        case .bottomTrailing: bottomTrailing
        }
    }

    /// The four corners' animatable data.
    public struct AnimatableData: VectorArithmetic, Sendable {
        var values: [Double]

        public static var zero: RoundedRectangularShapeCorners.AnimatableData { AnimatableData(values: [0, 0, 0, 0]) }
        public static func + (lhs: RoundedRectangularShapeCorners.AnimatableData, rhs: RoundedRectangularShapeCorners.AnimatableData)
            -> RoundedRectangularShapeCorners.AnimatableData
        {
            AnimatableData(values: zip(lhs.values, rhs.values).map(+))
        }
        public static func - (lhs: RoundedRectangularShapeCorners.AnimatableData, rhs: RoundedRectangularShapeCorners.AnimatableData)
            -> RoundedRectangularShapeCorners.AnimatableData
        {
            AnimatableData(values: zip(lhs.values, rhs.values).map(-))
        }
        public mutating func scale(by rhs: Double) { values = values.map { $0 * rhs } }
        public var magnitudeSquared: Double { values.reduce(0) { $0 + $1 * $1 } }
        public static func == (a: RoundedRectangularShapeCorners.AnimatableData, b: RoundedRectangularShapeCorners.AnimatableData) -> Bool {
            a.values == b.values
        }
    }

    public var animatableData: RoundedRectangularShapeCorners.AnimatableData {
        get { AnimatableData(values: [topLeading, topTrailing, bottomLeading, bottomTrailing].map { $0.animatableData.radius }) }
        set {
            let v = newValue.values + Array(repeating: 0, count: max(0, 4 - newValue.values.count))
            topLeading.animatableData = .init(radius: v[0])
            topTrailing.animatableData = .init(radius: v[1])
            bottomLeading.animatableData = .init(radius: v[2])
            bottomTrailing.animatableData = .init(radius: v[3])
        }
    }

    public static func == (a: RoundedRectangularShapeCorners, b: RoundedRectangularShapeCorners) -> Bool {
        a.topLeading == b.topLeading && a.topTrailing == b.topTrailing && a.bottomLeading == b.bottomLeading && a.bottomTrailing == b.bottomTrailing
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(topLeading)
        hasher.combine(topTrailing)
        hasher.combine(bottomLeading)
        hasher.combine(bottomTrailing)
    }
}

/// An insettable shape that's a rectangle with rounded corners, which can report them.
public protocol RoundedRectangularShape: InsettableShape {
    typealias Corners = RoundedRectangularShapeCorners
    /// The shape's corners for a rectangle of `size`, nil when they aren't round.
    func corners(in size: CGSize?) -> Self.Corners?
}

extension RoundedRectangle: RoundedRectangularShape {
    public func corners(in size: CGSize?) -> RoundedRectangularShapeCorners? { .fixed(max(0, cornerSize.width - insetAmount)) }
}

extension UnevenRoundedRectangle: RoundedRectangularShape {
    public func corners(in size: CGSize?) -> RoundedRectangularShapeCorners? {
        RoundedRectangularShapeCorners(topLeading: .fixed(cornerRadii.topLeading), topTrailing: .fixed(cornerRadii.topTrailing),
                                       bottomLeading: .fixed(cornerRadii.bottomLeading), bottomTrailing: .fixed(cornerRadii.bottomTrailing))
    }
}

extension Capsule: RoundedRectangularShape {
    public func corners(in size: CGSize?) -> RoundedRectangularShapeCorners? {
        guard let size else { return nil }
        return .fixed(min(size.width, size.height) / 2)
    }
}

extension Rectangle: RoundedRectangularShape {
    public func corners(in size: CGSize?) -> RoundedRectangularShapeCorners? { .fixed(0) }
}

// MARK: Paths

extension Path: CustomStringConvertible {
    /// An element of a path.
    public enum Element: Equatable, Sendable {
        case move(to: CGPoint)
        case line(to: CGPoint)
        case quadCurve(to: CGPoint, control: CGPoint)
        case curve(to: CGPoint, control1: CGPoint, control2: CGPoint)
        case closeSubpath

        public static func == (a: Path.Element, b: Path.Element) -> Bool {
            switch (a, b) {
            case let (.move(p), .move(q)), let (.line(p), .line(q)): return p == q
            case let (.quadCurve(p, c), .quadCurve(q, d)): return p == q && c == d
            case let (.curve(p, c1, c2), .curve(q, d1, d2)): return p == q && c1 == d1 && c2 == d2
            case (.closeSubpath, .closeSubpath): return true
            default: return false
            }
        }
    }

    /// Calls `body` with each of the path's elements, in order.
    public func forEach(_ body: (Path.Element) -> Void) {
        var elements: [Path.Element] = []
        storage.applyWithBlock { box in
            let e = box.pointee
            switch e.type {
            case .moveToPoint: elements.append(.move(to: e.points[0]))
            case .addLineToPoint: elements.append(.line(to: e.points[0]))
            case .addQuadCurveToPoint: elements.append(.quadCurve(to: e.points[1], control: e.points[0]))
            case .addCurveToPoint: elements.append(.curve(to: e.points[2], control1: e.points[0], control2: e.points[1]))
            case .closeSubpath: elements.append(.closeSubpath)
            @unknown default: break
            }
        }
        for element in elements { body(element) }
    }

    /// The path as SVG-like text: numbers then a letter for each element (m, l, q, c, h).
    public var description: String {
        var parts: [String] = []
        func n(_ v: CGFloat) -> String {
            let d = Double(v)
            return d == d.rounded() ? String(Int(d)) : String(d)
        }
        forEach { element in
            switch element {
            case .move(let p): parts.append("\(n(p.x)) \(n(p.y)) m")
            case .line(let p): parts.append("\(n(p.x)) \(n(p.y)) l")
            case .quadCurve(let p, let c): parts.append("\(n(c.x)) \(n(c.y)) \(n(p.x)) \(n(p.y)) q")
            case .curve(let p, let c1, let c2): parts.append("\(n(c1.x)) \(n(c1.y)) \(n(c2.x)) \(n(c2.y)) \(n(p.x)) \(n(p.y)) c")
            case .closeSubpath: parts.append("h")
            }
        }
        return parts.joined(separator: " ")
    }

    public typealias AnimatableData = EmptyAnimatableData

    public init(roundedRect rect: CGRect, cornerRadii: RectangleCornerRadii, style: RoundedCornerStyle = .continuous) {
        self.init()
        addRoundedRect(in: rect, cornerRadii: cornerRadii, style: style)
    }

    /// Adds a rounded rectangle whose corners each have their own radius.
    public mutating func addRoundedRect(in rect: CGRect, cornerRadii: RectangleCornerRadii, style: RoundedCornerStyle = .continuous,
                                        transform: CGAffineTransform = .identity) {
        addPath(UnevenRoundedRectangle(cornerRadii: cornerRadii, style: style).path(in: rect), transform: transform)
    }

    /// Adds an arc of `delta` from `startAngle` (positive deltas go clockwise on screen).
    public mutating func addRelativeArc(center: CGPoint, radius: CGFloat, startAngle: Angle, delta: Angle,
                                        transform: CGAffineTransform = .identity) {
        addArc(center: center, radius: radius, startAngle: startAngle, endAngle: Angle(radians: startAngle.radians + delta.radians),
               clockwise: delta.radians < 0, transform: transform)
    }

    /// The part of the path from `from` to `to`, as fractions of its length. Curves are followed as fine line
    /// segments.
    public func trimmedPath(from: CGFloat, to: CGFloat) -> Path {
        let from = min(max(from, 0), 1), to = min(max(to, 0), 1)
        guard to > from else { return Path() }
        if from == 0, to == 1 { return self }
        let polylines = _flattened()
        let total = polylines.reduce(0) { $0 + $1.length }
        guard total > 0 else { return Path() }
        let start = from * total, end = to * total
        var result = Path()
        var travelled: CGFloat = 0
        for line in polylines {
            let lineStart = travelled, lineEnd = travelled + line.length
            travelled = lineEnd
            guard lineEnd > start, lineStart < end else { continue }
            var started = false
            var position = lineStart
            for (a, b) in zip(line.points, line.points.dropFirst()) {
                let length = hypot(b.x - a.x, b.y - a.y)
                let segStart = position, segEnd = position + length
                position = segEnd
                guard segEnd >= start, segStart <= end, length > 0 else { continue }
                let t0 = max(0, (start - segStart) / length), t1 = min(1, (end - segStart) / length)
                let p0 = CGPoint(x: a.x + (b.x - a.x) * t0, y: a.y + (b.y - a.y) * t0)
                let p1 = CGPoint(x: a.x + (b.x - a.x) * t1, y: a.y + (b.y - a.y) * t1)
                if !started {
                    result.move(to: p0)
                    started = true
                }
                result.addLine(to: p1)
            }
        }
        return result
    }

    /// The path as polylines, one for each subpath (a closed subpath ends at its start).
    func _flattened() -> [(points: [CGPoint], length: CGFloat)] {
        var lines: [[CGPoint]] = []
        var current: [CGPoint] = []
        var start = CGPoint.zero, last = CGPoint.zero
        func finish() {
            if current.count > 1 { lines.append(current) }
            current = []
        }
        func steps(_ points: [CGPoint]) -> Int {
            var length: CGFloat = 0
            for (a, b) in zip(points, points.dropFirst()) { length += hypot(b.x - a.x, b.y - a.y) }
            return max(4, min(64, Int(length / 2)))
        }
        forEach { element in
            switch element {
            case .move(let p):
                finish()
                current = [p]
                start = p
                last = p
            case .line(let p):
                if current.isEmpty { current = [last] }
                current.append(p)
                last = p
            case .quadCurve(let p, let c):
                if current.isEmpty { current = [last] }
                let p0 = last, n = steps([p0, c, p])
                for i in 1...n {
                    let t = CGFloat(i) / CGFloat(n), u = 1 - t
                    current.append(CGPoint(x: u * u * p0.x + 2 * u * t * c.x + t * t * p.x, y: u * u * p0.y + 2 * u * t * c.y + t * t * p.y))
                }
                last = p
            case .curve(let p, let c1, let c2):
                if current.isEmpty { current = [last] }
                let p0 = last, n = steps([p0, c1, c2, p])
                for i in 1...n {
                    let t = CGFloat(i) / CGFloat(n), u = 1 - t
                    let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
                    current.append(CGPoint(x: a * p0.x + b * c1.x + c * c2.x + d * p.x, y: a * p0.y + b * c1.y + c * c2.y + d * p.y))
                }
                last = p
            case .closeSubpath:
                if !current.isEmpty, current.last != start { current.append(start) }
                last = start
                finish()
            }
        }
        finish()
        return lines.map { points in
            var length: CGFloat = 0
            for (a, b) in zip(points, points.dropFirst()) { length += hypot(b.x - a.x, b.y - a.y) }
            return (points, length)
        }
    }
}
