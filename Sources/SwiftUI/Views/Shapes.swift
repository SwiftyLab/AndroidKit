// Paths and shapes, filled or stroked with a style, drawn by Core Animation shape and gradient layers.
import UIKit

/// An outline to fill or stroke, made with lines and curves.
public struct Path: Equatable, Shape {
    var storage: CGMutablePath

    public init() { storage = CGMutablePath() }

    public init(_ path: CGPath) { storage = path.mutableCopy() ?? CGMutablePath() }

    public init(_ path: CGMutablePath) { storage = path.mutableCopy() ?? CGMutablePath() }

    public init(_ rect: CGRect) {
        self.init()
        addRect(rect)
    }

    public init(roundedRect rect: CGRect, cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) {
        self.init()
        addRoundedRect(in: rect, cornerSize: CGSize(width: cornerRadius, height: cornerRadius), style: style)
    }

    public init(roundedRect rect: CGRect, cornerSize: CGSize, style: RoundedCornerStyle = .continuous) {
        self.init()
        addRoundedRect(in: rect, cornerSize: cornerSize, style: style)
    }

    public init(ellipseIn rect: CGRect) {
        self.init()
        addEllipse(in: rect)
    }

    public init(_ callback: (inout Path) -> Void) {
        self.init()
        callback(&self)
    }

    /// The Core Graphics path.
    public var cgPath: CGPath { storage.copy() ?? storage }

    public var isEmpty: Bool { storage.isEmpty }
    public var boundingRect: CGRect { storage.isEmpty ? .zero : storage.boundingBox }
    public var currentPoint: CGPoint? { storage.isEmpty ? nil : storage.currentPoint }

    /// Copies before a change, as paths are values.
    private mutating func mutate(_ body: (CGMutablePath) -> Void) {
        if !isKnownUniquelyReferenced(&storage) { storage = storage.mutableCopy() ?? CGMutablePath() }
        body(storage)
    }

    public mutating func move(to point: CGPoint) { mutate { $0.move(to: point) } }
    public mutating func addLine(to point: CGPoint) { mutate { $0.addLine(to: point) } }
    public mutating func addLines(_ lines: [CGPoint]) { mutate { $0.addLines(between: lines) } }
    public mutating func addQuadCurve(to point: CGPoint, control: CGPoint) { mutate { $0.addQuadCurve(to: point, control: control) } }
    public mutating func addCurve(to point: CGPoint, control1: CGPoint, control2: CGPoint) {
        mutate { $0.addCurve(to: point, control1: control1, control2: control2) }
    }
    public mutating func closeSubpath() { mutate { $0.closeSubpath() } }
    public mutating func addRect(_ rect: CGRect, transform: CGAffineTransform = .identity) { mutate { $0.addRect(rect, transform: transform) } }
    public mutating func addRects(_ rects: [CGRect], transform: CGAffineTransform = .identity) { mutate { $0.addRects(rects, transform: transform) } }
    public mutating func addRoundedRect(in rect: CGRect, cornerSize: CGSize, style: RoundedCornerStyle = .continuous, transform: CGAffineTransform = .identity) {
        let w = min(cornerSize.width, rect.width / 2), h = min(cornerSize.height, rect.height / 2)
        mutate { $0.addRoundedRect(in: rect, cornerWidth: max(0, w), cornerHeight: max(0, h), transform: transform) }
    }
    public mutating func addEllipse(in rect: CGRect, transform: CGAffineTransform = .identity) { mutate { $0.addEllipse(in: rect, transform: transform) } }
    public mutating func addArc(center: CGPoint, radius: CGFloat, startAngle: Angle, endAngle: Angle, clockwise: Bool, transform: CGAffineTransform = .identity) {
        mutate { $0.addArc(center: center, radius: radius, startAngle: CGFloat(startAngle.radians), endAngle: CGFloat(endAngle.radians), clockwise: clockwise, transform: transform) }
    }
    public mutating func addArc(tangent1End: CGPoint, tangent2End: CGPoint, radius: CGFloat, transform: CGAffineTransform = .identity) {
        mutate { $0.addArc(tangent1End: tangent1End, tangent2End: tangent2End, radius: radius, transform: transform) }
    }
    public mutating func addPath(_ path: Path, transform: CGAffineTransform = .identity) { mutate { $0.addPath(path.storage, transform: transform) } }

    public func applying(_ transform: CGAffineTransform) -> Path {
        let path = CGMutablePath()
        path.addPath(storage, transform: transform)
        return Path(path)
    }

    public func offsetBy(dx: CGFloat, dy: CGFloat) -> Path { applying(CGAffineTransform(translationX: dx, y: dy)) }

    public func contains(_ point: CGPoint, eoFill: Bool = false) -> Bool { storage.contains(point, using: eoFill ? .evenOdd : .winding) }

    public func path(in rect: CGRect) -> Path { self }

    public static func == (lhs: Path, rhs: Path) -> Bool { lhs.storage == rhs.storage }
}

/// A 2D shape: its path for a rectangle. As a view, it fills the space it's offered with the foreground style.
///
/// As on iOS, shapes aren't isolated to the main actor the way other views are, so their paths can be made
/// anywhere and a shape's `Animatable` conformance needs no isolation.
nonisolated public protocol Shape: Animatable, View {
    func path(in rect: CGRect) -> Path
    /// What the shape is drawn as, for styles that depend on it.
    static var role: ShapeRole { get }
    /// Whether the shape's path mirrors in a right-to-left layout.
    var layoutDirectionBehavior: LayoutDirectionBehavior { get }
    func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize
}

extension Shape {
    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { proposal.replacingUnspecifiedDimensions() }

    public var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }

    /// The shape filled with `content`.
    public func fill<S: ShapeStyle>(_ content: S = .foreground, style: FillStyle = FillStyle()) -> _ShapeView<Self, S> {
        _ShapeView(shape: self, style: content, fillStyle: style)
    }

    /// The shape's outline drawn with `content`.
    public func stroke<S: ShapeStyle>(_ content: S, lineWidth: CGFloat = 1, antialiased: Bool = true) -> StrokeShapeView<Self, S, EmptyView> {
        StrokeShapeView(shape: self, style: content, strokeStyle: StrokeStyle(lineWidth: lineWidth), isAntialiased: antialiased, background: EmptyView())
    }

    /// The shape's outline drawn with `content`.
    public func stroke<S: ShapeStyle>(_ content: S, style: StrokeStyle, antialiased: Bool = true) -> StrokeShapeView<Self, S, EmptyView> {
        StrokeShapeView(shape: self, style: content, strokeStyle: style, isAntialiased: antialiased, background: EmptyView())
    }

    /// The part of the outline from `from` to `to`, as fractions of its length.
    public func trim(from startFraction: CGFloat = 0, to endFraction: CGFloat = 1) -> some Shape {
        _TrimmedShape(shape: self, from: startFraction, to: endFraction)
    }

    /// The shape made in a rectangle of `size` at the proposed rectangle's origin, whatever the proposed size.
    public func size(_ size: CGSize) -> some Shape { _SizedShape(shape: self, size: size, anchor: .topLeading) }
    public func size(width: CGFloat, height: CGFloat) -> some Shape { size(CGSize(width: width, height: height)) }
}

extension InsettableShape {
    /// The outline drawn inside the shape's edge.
    public func strokeBorder<S: ShapeStyle>(_ content: S = .foreground, lineWidth: CGFloat = 1, antialiased: Bool = true)
        -> StrokeBorderShapeView<Self, S, EmptyView>
    {
        StrokeBorderShapeView(shape: self, style: content, strokeStyle: StrokeStyle(lineWidth: lineWidth), isAntialiased: antialiased,
                              background: EmptyView())
    }

    /// The outline drawn inside the shape's edge.
    public func strokeBorder<S: ShapeStyle>(_ content: S = .foreground, style: StrokeStyle, antialiased: Bool = true)
        -> StrokeBorderShapeView<Self, S, EmptyView>
    {
        StrokeBorderShapeView(shape: self, style: content, strokeStyle: style, isAntialiased: antialiased, background: EmptyView())
    }
}

/// A shape that can be inset, for `strokeBorder`.
nonisolated public protocol InsettableShape: Shape {
    associatedtype InsetShape: InsettableShape
    func inset(by amount: CGFloat) -> Self.InsetShape
}

/// How a shape is filled.
public struct FillStyle: Equatable, Sendable {
    public var isEOFilled: Bool
    public var isAntialiased: Bool
    public init(eoFill: Bool = false, antialiased: Bool = true) {
        isEOFilled = eoFill
        isAntialiased = antialiased
    }
}

/// How an outline is drawn.
public struct StrokeStyle: Equatable, Sendable, Animatable {
    public typealias AnimatableData = AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>>

    /// The line width, miter limit and dash phase.
    public var animatableData: AnimatableData {
        get { AnimatablePair(lineWidth, AnimatablePair(miterLimit, dashPhase)) }
        set {
            lineWidth = newValue.first
            miterLimit = newValue.second.first
            dashPhase = newValue.second.second
        }
    }

    public var lineWidth: CGFloat
    public var lineCap: CGLineCap
    public var lineJoin: CGLineJoin
    public var miterLimit: CGFloat
    public var dash: [CGFloat]
    public var dashPhase: CGFloat

    public init(lineWidth: CGFloat = 1, lineCap: CGLineCap = .butt, lineJoin: CGLineJoin = .miter, miterLimit: CGFloat = 10,
                dash: [CGFloat] = [], dashPhase: CGFloat = 0) {
        self.lineWidth = lineWidth
        self.lineCap = lineCap
        self.lineJoin = lineJoin
        self.miterLimit = miterLimit
        self.dash = dash
        self.dashPhase = dashPhase
    }
}

/// Rounded corners' shape. Android draws both as circular arcs.
public enum RoundedCornerStyle: Hashable, Sendable {
    case circular, continuous
}

/// A rectangle.
public struct Rectangle: InsettableShape {
    public typealias AnimatableData = EmptyAnimatableData
    public typealias InsetShape = Rectangle
    var insetAmount: CGFloat = 0
    public init() {}
    public func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: insetAmount, dy: insetAmount)) }
    public func inset(by amount: CGFloat) -> Rectangle {
        var shape = self
        shape.insetAmount += amount
        return shape
    }
}

/// A rectangle with rounded corners.
public struct RoundedRectangle: InsettableShape {
    public typealias AnimatableData = CGSize.AnimatableData
    public typealias InsetShape = RoundedRectangle
    public var cornerSize: CGSize
    public var style: RoundedCornerStyle
    var insetAmount: CGFloat = 0

    public init(cornerSize: CGSize, style: RoundedCornerStyle = .continuous) {
        self.cornerSize = cornerSize
        self.style = style
    }

    public init(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) {
        self.init(cornerSize: CGSize(width: cornerRadius, height: cornerRadius), style: style)
    }

    public func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        return Path(roundedRect: r, cornerSize: CGSize(width: max(0, cornerSize.width - insetAmount), height: max(0, cornerSize.height - insetAmount)), style: style)
    }

    public var animatableData: CGSize.AnimatableData {
        get { cornerSize.animatableData }
        set { cornerSize.animatableData = newValue }
    }

    public func inset(by amount: CGFloat) -> RoundedRectangle {
        var shape = self
        shape.insetAmount += amount
        return shape
    }
}

/// Corner radii for each corner.
public struct RectangleCornerRadii: Equatable, Sendable, Animatable {
    public typealias AnimatableData = AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>>

    public var animatableData: AnimatableData {
        get { AnimatablePair(AnimatablePair(topLeading, bottomLeading), AnimatablePair(bottomTrailing, topTrailing)) }
        set {
            topLeading = newValue.first.first
            bottomLeading = newValue.first.second
            bottomTrailing = newValue.second.first
            topTrailing = newValue.second.second
        }
    }

    public var topLeading: CGFloat
    public var bottomLeading: CGFloat
    public var bottomTrailing: CGFloat
    public var topTrailing: CGFloat
    public init(topLeading: CGFloat = 0, bottomLeading: CGFloat = 0, bottomTrailing: CGFloat = 0, topTrailing: CGFloat = 0) {
        self.topLeading = topLeading
        self.bottomLeading = bottomLeading
        self.bottomTrailing = bottomTrailing
        self.topTrailing = topTrailing
    }
}

/// A rectangle whose corners each have their own radius.
public struct UnevenRoundedRectangle: InsettableShape {
    public typealias AnimatableData = RectangleCornerRadii.AnimatableData
    public typealias InsetShape = UnevenRoundedRectangle
    public var cornerRadii: RectangleCornerRadii
    public var style: RoundedCornerStyle
    var insetAmount: CGFloat = 0

    public init(cornerRadii: RectangleCornerRadii, style: RoundedCornerStyle = .continuous) {
        self.cornerRadii = cornerRadii
        self.style = style
    }

    public init(topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0,
                topTrailingRadius: CGFloat = 0, style: RoundedCornerStyle = .continuous) {
        self.init(cornerRadii: RectangleCornerRadii(topLeading: topLeadingRadius, bottomLeading: bottomLeadingRadius,
                                                    bottomTrailing: bottomTrailingRadius, topTrailing: topTrailingRadius), style: style)
    }

    public func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let limit = min(r.width, r.height) / 2
        func radius(_ value: CGFloat) -> CGFloat { min(max(0, value - insetAmount), limit) }
        let tl = radius(cornerRadii.topLeading), tr = radius(cornerRadii.topTrailing)
        let bl = radius(cornerRadii.bottomLeading), br = radius(cornerRadii.bottomTrailing)
        var path = Path()
        path.move(to: CGPoint(x: r.minX + tl, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX - tr, y: r.minY))
        if tr > 0 { path.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY + tr), radius: tr) }
        path.addLine(to: CGPoint(x: r.maxX, y: r.maxY - br))
        if br > 0 { path.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.maxX - br, y: r.maxY), radius: br) }
        path.addLine(to: CGPoint(x: r.minX + bl, y: r.maxY))
        if bl > 0 { path.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY - bl), radius: bl) }
        path.addLine(to: CGPoint(x: r.minX, y: r.minY + tl))
        if tl > 0 { path.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.minX + tl, y: r.minY), radius: tl) }
        path.closeSubpath()
        return path
    }

    public var animatableData: RectangleCornerRadii.AnimatableData {
        get { cornerRadii.animatableData }
        set { cornerRadii.animatableData = newValue }
    }

    public func inset(by amount: CGFloat) -> UnevenRoundedRectangle {
        var shape = self
        shape.insetAmount += amount
        return shape
    }
}

/// A circle, centered in its frame, as wide as the frame's shorter side.
public struct Circle: InsettableShape {
    public typealias AnimatableData = EmptyAnimatableData
    public typealias InsetShape = Circle
    var insetAmount: CGFloat = 0
    public init() {}
    public func path(in rect: CGRect) -> Path {
        let d = max(0, min(rect.width, rect.height) - insetAmount * 2)
        return Path(ellipseIn: CGRect(x: rect.midX - d / 2, y: rect.midY - d / 2, width: d, height: d))
    }
    public func inset(by amount: CGFloat) -> Circle {
        var shape = self
        shape.insetAmount += amount
        return shape
    }
}

/// An ellipse filling its frame.
public struct Ellipse: InsettableShape {
    public typealias AnimatableData = EmptyAnimatableData
    public typealias InsetShape = Ellipse
    var insetAmount: CGFloat = 0
    public init() {}
    public func path(in rect: CGRect) -> Path { Path(ellipseIn: rect.insetBy(dx: insetAmount, dy: insetAmount)) }
    public func inset(by amount: CGFloat) -> Ellipse {
        var shape = self
        shape.insetAmount += amount
        return shape
    }
}

/// A rectangle with fully rounded ends.
public struct Capsule: InsettableShape {
    public typealias AnimatableData = EmptyAnimatableData
    public typealias InsetShape = Capsule
    public var style: RoundedCornerStyle
    var insetAmount: CGFloat = 0
    public init(style: RoundedCornerStyle = .continuous) { self.style = style }
    public func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let radius = min(r.width, r.height) / 2
        return Path(roundedRect: r, cornerRadius: radius, style: style)
    }
    public func inset(by amount: CGFloat) -> Capsule {
        var shape = self
        shape.insetAmount += amount
        return shape
    }
}

/// The shape of the container the view is in. AndroidKit uses a rectangle.
public struct ContainerRelativeShape: InsettableShape {
    public typealias InsetShape = ContainerRelativeShape
    var insetAmount: CGFloat = 0
    public init() {}
    public func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: insetAmount, dy: insetAmount)) }
    public func inset(by amount: CGFloat) -> ContainerRelativeShape {
        var shape = self
        shape.insetAmount += amount
        return shape
    }
}

/// A shape of any type.
public struct AnyShape: Shape {
    let pathOf: (CGRect) -> Path
    /// The rounded rectangle the shape is in a frame, for the shapes that are one (rectangles, rounded rectangles with
    /// equal corner sizes, circles, capsules): the compositor clips to those exactly, but not to other paths.
    let roundedRectOf: (CGRect) -> (rect: CGRect, radius: CGFloat)?
    public init<S: Shape>(_ shape: S) {
        pathOf = { rect in MainActor.assumeIsolated { shape.path(in: rect) } }
        roundedRectOf = { rect in _roundedRect(of: shape, in: rect) }
    }
    public func path(in rect: CGRect) -> Path { pathOf(rect) }
}

/// The rounded rectangle `shape` is in `rect`, or nil when it isn't one (or isn't one of the built-in shapes).
func _roundedRect<S: Shape>(of shape: S, in rect: CGRect) -> (rect: CGRect, radius: CGFloat)? {
    func inset(_ amount: CGFloat) -> CGRect { rect.insetBy(dx: amount, dy: amount) }
    switch shape {
    case let shape as AnyShape:
        return shape.roundedRectOf(rect)
    case let shape as Rectangle:
        return (inset(shape.insetAmount), 0)
    case let shape as ContainerRelativeShape:
        return (inset(shape.insetAmount), 0)
    case let shape as RoundedRectangle:
        guard shape.cornerSize.width == shape.cornerSize.height else { return nil }
        let r = inset(shape.insetAmount)
        return (r, min(max(0, shape.cornerSize.width - shape.insetAmount), min(r.width, r.height) / 2))
    case let shape as Capsule:
        let r = inset(shape.insetAmount)
        return (r, min(r.width, r.height) / 2)
    case let shape as Circle:
        let d = max(0, min(rect.width, rect.height) - shape.insetAmount * 2)
        return (CGRect(x: rect.midX - d / 2, y: rect.midY - d / 2, width: d, height: d), d / 2)
    case let shape as Ellipse:
        let r = inset(shape.insetAmount)
        guard abs(r.width - r.height) < 0.5 else { return nil }
        return (r, min(r.width, r.height) / 2)
    default:
        return nil
    }
}

struct _TrimmedShape<S: Shape>: Shape {
    let shape: S
    let from: CGFloat
    let to: CGFloat
    func path(in rect: CGRect) -> Path { shape.path(in: rect).trimmedPath(from: from, to: to) }
}

struct _SizedShape<S: Shape>: Shape {
    let shape: S
    let size: CGSize
    let anchor: UnitPoint
    func path(in rect: CGRect) -> Path {
        let origin = CGPoint(x: rect.minX + (rect.width - size.width) * anchor.x, y: rect.minY + (rect.height - size.height) * anchor.y)
        return shape.path(in: CGRect(origin: origin, size: size))
    }
}

/// A shape filled or stroked with a style.
nonisolated public struct _ShapeView<Content: Shape, Style: ShapeStyle>: View, _PrimitiveView {
    public var shape: Content
    public var style: Style
    public var fillStyle: FillStyle
    var strokeOutline: StrokeStyle?

    public init(shape: Content, style: Style, fillStyle: FillStyle = FillStyle()) {
        self.shape = shape
        self.style = style
        self.fillStyle = fillStyle
    }

    init(shape: Content, style: Style, stroke: StrokeStyle) {
        self.shape = shape
        self.style = style
        fillStyle = FillStyle()
        strokeOutline = stroke
    }

    public typealias Body = Never
    @MainActor func _makeNode() -> ViewNode { ShapeNode() }
}

protocol _ShapeViewProtocol {
    @MainActor func path(in rect: CGRect) -> Path
    var anyStyle: any ShapeStyle { get }
    var strokeStyle: StrokeStyle? { get }
    var isEOFilled: Bool { get }
    var trim: (CGFloat, CGFloat) { get }
    @MainActor func shapeSize(_ proposal: ProposedViewSize) -> CGSize
}

extension _ShapeView: _ShapeViewProtocol {
    func path(in rect: CGRect) -> Path { shape.path(in: rect) }
    var anyStyle: any ShapeStyle { style }
    var strokeStyle: StrokeStyle? { strokeOutline }
    var isEOFilled: Bool { fillStyle.isEOFilled }
    var trim: (CGFloat, CGFloat) { (0, 1) }
    func shapeSize(_ proposal: ProposedViewSize) -> CGSize { shape.sizeThatFits(proposal) }
}

/// Draws colors, gradients and shapes.
@MainActor final class _ShapeHostView: UIView {
    let shapeLayer = CAShapeLayer()
    var gradientLayer: CAGradientLayer?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

@MainActor final class ShapeNode: ViewNode {
    let view = _ShapeHostView()
    private enum Content {
        case color(Color)
        case gradient(any ShapeStyle)
        case shape(any _ShapeViewProtocol)
    }
    private var content: Content?

    override func update(_ view: any View) {
        if let color = view as? Color {
            content = .color(color)
        } else if let shape = view as? any _ShapeViewProtocol {
            content = .shape(shape)
        } else if let style = view as? any ShapeStyle {
            content = .gradient(style)
        }
        redraw()
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize {
        if case .shape(let shape)? = content { return shape.shapeSize(proposal) }
        return proposal.replacingUnspecifiedDimensions()
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        attach(view, to: container, rect: rect)
        redraw()
    }

    override func removeViews() { view.removeFromSuperview() }

    /// Shows `style` over the view, or through `mask`; `outset` is how far the mask draws outside the bounds (a
    /// stroke's outer half), which the gradient covers too, keeping its geometry relative to the bounds.
    private func setGradient(_ style: ResolvedStyle?, mask: CALayer?, outset: CGFloat = 0) {
        guard case let .gradient(colors, locations, start, end, kind)? = style else {
            view.gradientLayer?.removeFromSuperlayer()
            view.gradientLayer = nil
            return
        }
        let layer = view.gradientLayer ?? CAGradientLayer()
        if view.gradientLayer == nil {
            view.layer.addSublayer(layer)
            view.gradientLayer = layer
        }
        let bounds = view.bounds
        let frame = bounds.insetBy(dx: -outset, dy: -outset)
        layer.frame = frame
        layer.colors = colors.map(\.cgColor)
        layer.locations = locations?.map { NSNumber(value: Double($0)) }
        func unit(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            guard frame.width > 0, frame.height > 0 else { return CGPoint(x: x, y: y) }
            return CGPoint(x: (x * bounds.width + outset) / frame.width, y: (y * bounds.height + outset) / frame.height)
        }
        layer.startPoint = unit(start.x, start.y)
        layer.endPoint = unit(end.x, end.y)
        layer.type = kind == .linear ? .axial : .radial
        mask?.frame = CGRect(origin: CGPoint(x: outset, y: outset), size: bounds.size)
        layer.mask = mask
    }

    private func redraw() {
        let bounds = view.bounds
        switch content {
        case .color(let color)?:
            view.shapeLayer.removeFromSuperlayer()
            setGradient(nil, mask: nil)
            view.backgroundColor = color.resolved(in: environment)
        case .gradient(let style)?:
            view.shapeLayer.removeFromSuperlayer()
            view.backgroundColor = nil
            setGradient(style._resolve(in: environment), mask: nil)
        case .shape(let shape)?:
            view.backgroundColor = nil
            let resolved = shape.anyStyle._resolve(in: environment)
            let layer = view.shapeLayer
            layer.frame = bounds
            layer.path = shape.path(in: bounds).cgPath
            layer.fillRule = shape.isEOFilled ? .evenOdd : .nonZero
            let (from, to) = shape.trim
            layer.strokeStart = from
            layer.strokeEnd = to
            let color: CGColor
            if case .gradient = resolved { color = UIColor.black.cgColor } else { color = resolved.color.cgColor }
            if let stroke = shape.strokeStyle {
                layer.fillColor = nil
                layer.strokeColor = color
                layer.lineWidth = stroke.lineWidth
                layer.lineCap = stroke.lineCap == .round ? .round : stroke.lineCap == .square ? .square : .butt
                layer.lineJoin = stroke.lineJoin == .round ? .round : stroke.lineJoin == .bevel ? .bevel : .miter
                layer.miterLimit = stroke.miterLimit
                layer.lineDashPattern = stroke.dash.isEmpty ? nil : stroke.dash.map { NSNumber(value: Double($0)) }
                layer.lineDashPhase = stroke.dashPhase
            } else {
                layer.fillColor = color
                layer.strokeColor = nil
            }
            if case .gradient = resolved {
                layer.removeFromSuperlayer()
                // A stroke's outer half and caps reach past the bounds, and show there, as on iOS.
                var outset: CGFloat = 0
                if let stroke = shape.strokeStyle, let path = layer.path {
                    let drawn = path.copy(strokingWithWidth: stroke.lineWidth, lineCap: stroke.lineCap, lineJoin: stroke.lineJoin,
                                          miterLimit: stroke.miterLimit).boundingBoxOfPath
                    outset = max(0, bounds.minX - drawn.minX, bounds.minY - drawn.minY, drawn.maxX - bounds.maxX, drawn.maxY - bounds.maxY)
                    if outset > 0 { outset = outset.rounded(.up) + 1 }
                }
                setGradient(resolved, mask: layer, outset: outset)
            } else {
                setGradient(nil, mask: nil)
                if layer.superlayer !== view.layer { view.layer.addSublayer(layer) }
            }
        case nil:
            break
        }
    }
}
