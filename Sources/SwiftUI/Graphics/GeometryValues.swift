// Geometry values for drawing and layout: corners and their sets, edge sets, projection transforms, and the
// coding and animatable data of angles, unit points and insets.
import CoreGraphics
import Foundation
import QuartzCore
import UIKit

// MARK: Corners

extension Edge {
    /// One of a rectangle's corners.
    public enum Corner: Int8, CaseIterable, Hashable, Sendable, CustomDebugStringConvertible {
        case topLeading, topTrailing, bottomLeading, bottomTrailing

        public var debugDescription: String {
            switch self {
            case .topLeading: "topLeading"
            case .topTrailing: "topTrailing"
            case .bottomLeading: "bottomLeading"
            case .bottomTrailing: "bottomTrailing"
            }
        }

        /// A set of corners.
        public struct Set: OptionSet, Hashable, Sendable, CustomDebugStringConvertible {
            public typealias Element = Edge.Corner.Set
            public typealias ArrayLiteralElement = Edge.Corner.Set.Element
            public typealias RawValue = Int8

            public let rawValue: Int8
            public init(rawValue: Int8) { self.rawValue = rawValue }
            public init(_ corner: Edge.Corner) { self.init(rawValue: 1 << corner.rawValue) }

            public static let none = Edge.Corner.Set([])
            public static let topLeading = Edge.Corner.Set(.topLeading)
            public static let topTrailing = Edge.Corner.Set(.topTrailing)
            public static let bottomLeading = Edge.Corner.Set(.bottomLeading)
            public static let bottomTrailing = Edge.Corner.Set(.bottomTrailing)
            public static let all: Edge.Corner.Set = [.topLeading, .topTrailing, .bottomLeading, .bottomTrailing]
            public static let leading: Edge.Corner.Set = [.topLeading, .bottomLeading]
            public static let trailing: Edge.Corner.Set = [.topTrailing, .bottomTrailing]
            public static let bottom: Edge.Corner.Set = [.bottomLeading, .bottomTrailing]
            public static let top: Edge.Corner.Set = [.topLeading, .topTrailing]

            public func contains(_ corner: Edge.Corner) -> Bool { contains(Edge.Corner.Set(corner)) }

            public var debugDescription: String {
                "[" + Edge.Corner.allCases.filter { contains($0) }.map(\.debugDescription).joined(separator: ", ") + "]"
            }
        }

        /// How round a corner is: a fixed radius, or concentric with the container's corner.
        public struct Style: Hashable, Sendable, Animatable, ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral {
            public typealias FloatLiteralType = Float
            public typealias IntegerLiteralType = Int

            enum Kind: Hashable, Sendable {
                case fixed(CGFloat)
                case concentric(minimum: CGFloat?)
            }

            var kind: Kind

            init(kind: Kind) { self.kind = kind }

            public init(floatLiteral value: Edge.Corner.Style.FloatLiteralType) { kind = .fixed(CGFloat(value)) }
            public init(integerLiteral value: Edge.Corner.Style.IntegerLiteralType) { kind = .fixed(CGFloat(value)) }

            /// A corner of `radius` points.
            public static func fixed(_ radius: CGFloat) -> Edge.Corner.Style { Style(kind: .fixed(radius)) }

            /// A corner whose radius is the container's corner radius less the distance to it.
            public static var concentric: Edge.Corner.Style { Style(kind: .concentric(minimum: nil)) }

            /// A concentric corner that's at least as round as `minimum` (a fixed style's radius).
            public static func concentric(minimum: Edge.Corner.Style? = nil) -> Edge.Corner.Style {
                Style(kind: .concentric(minimum: minimum?.radius(container: nil, inset: 0)))
            }

            /// The radius for a container corner of `container` points with the corner `inset` points in from it.
            /// AndroidKit's containers have square corners, so a concentric corner is its minimum.
            func radius(container: CGFloat?, inset: CGFloat) -> CGFloat {
                switch kind {
                case .fixed(let radius): return max(0, radius)
                case .concentric(let minimum):
                    let concentric = max(0, (container ?? 0) - inset)
                    return max(concentric, minimum ?? 0)
                }
            }

            /// The style's radius as animatable data (concentric styles animate their minimum).
            public struct AnimatableData: VectorArithmetic, Sendable {
                var radius: Double

                public static var zero: Edge.Corner.Style.AnimatableData { AnimatableData(radius: 0) }
                public static func + (lhs: Edge.Corner.Style.AnimatableData, rhs: Edge.Corner.Style.AnimatableData)
                    -> Edge.Corner.Style.AnimatableData
                {
                    AnimatableData(radius: lhs.radius + rhs.radius)
                }
                public static func - (lhs: Edge.Corner.Style.AnimatableData, rhs: Edge.Corner.Style.AnimatableData)
                    -> Edge.Corner.Style.AnimatableData
                {
                    AnimatableData(radius: lhs.radius - rhs.radius)
                }
                public mutating func scale(by rhs: Double) { radius *= rhs }
                public var magnitudeSquared: Double { radius * radius }
                public static func == (a: Edge.Corner.Style.AnimatableData, b: Edge.Corner.Style.AnimatableData) -> Bool {
                    a.radius == b.radius
                }
            }

            public var animatableData: Edge.Corner.Style.AnimatableData {
                get {
                    switch kind {
                    case .fixed(let radius): AnimatableData(radius: Double(radius))
                    case .concentric(let minimum): AnimatableData(radius: Double(minimum ?? 0))
                    }
                }
                set {
                    switch kind {
                    case .fixed: kind = .fixed(CGFloat(newValue.radius))
                    case .concentric: kind = .concentric(minimum: CGFloat(newValue.radius))
                    }
                }
            }

            public static func == (a: Edge.Corner.Style, b: Edge.Corner.Style) -> Bool { a.kind == b.kind }
            public func hash(into hasher: inout Hasher) { hasher.combine(kind) }
        }
    }
}

extension Edge.Set {
    public typealias Element = Edge.Set
    public typealias ArrayLiteralElement = Edge.Set.Element
    public typealias RawValue = Int8
}

extension HorizontalEdge {
    /// A set of horizontal edges.
    public struct Set: OptionSet, Sendable {
        public typealias Element = HorizontalEdge.Set
        public typealias ArrayLiteralElement = HorizontalEdge.Set.Element
        public typealias RawValue = Int8

        public let rawValue: Int8
        public init(rawValue: Int8) { self.rawValue = rawValue }
        public init(_ edge: HorizontalEdge) { self.init(rawValue: 1 << edge.rawValue) }

        public static let leading = HorizontalEdge.Set(.leading)
        public static let trailing = HorizontalEdge.Set(.trailing)
        public static let all: HorizontalEdge.Set = [.leading, .trailing]
    }
}

extension HorizontalEdge: Codable {}
extension VerticalEdge: Codable {}

extension VerticalEdge.Set {
    public typealias Element = VerticalEdge.Set
    public typealias ArrayLiteralElement = VerticalEdge.Set.Element
    public typealias RawValue = Int8
}

// MARK: Coding and animatable data

extension Angle: Animatable, Codable {
    public typealias AnimatableData = Double

    public var animatableData: Double {
        get { radians }
        set { radians = newValue }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(radians)
    }

    public init(from decoder: any Decoder) throws {
        self.init(radians: try decoder.singleValueContainer().decode(Double.self))
    }
}

extension UnitPoint: Animatable, Codable {
    public typealias AnimatableData = AnimatablePair<CGFloat, CGFloat>

    public var animatableData: UnitPoint.AnimatableData {
        get { AnimatablePair(x, y) }
        set { (x, y) = (newValue.first, newValue.second) }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.unkeyedContainer()
        try container.encode(x)
        try container.encode(y)
    }

    public init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        let x = try container.decode(CGFloat.self)
        let y = try container.decode(CGFloat.self)
        self.init(x: x, y: y)
    }
}

extension EdgeInsets: Animatable {
    public typealias AnimatableData = AnimatablePair<CGFloat, AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>>>

    public var animatableData: EdgeInsets.AnimatableData {
        get { AnimatablePair(top, AnimatablePair(leading, AnimatablePair(bottom, trailing))) }
        set {
            top = newValue.first
            leading = newValue.second.first
            bottom = newValue.second.second.first
            trailing = newValue.second.second.second
        }
    }

    /// The insets grown on `edges` so they clear the corner insets on those edges' ends.
    public func inset(by corners: RectangleCornerInsets, edges: Edge.Set = .all) -> EdgeInsets {
        var insets = self
        if edges.contains(.top) { insets.top += max(corners.topLeading.height, corners.topTrailing.height) }
        if edges.contains(.bottom) { insets.bottom += max(corners.bottomLeading.height, corners.bottomTrailing.height) }
        if edges.contains(.leading) { insets.leading += max(corners.topLeading.width, corners.bottomLeading.width) }
        if edges.contains(.trailing) { insets.trailing += max(corners.topTrailing.width, corners.bottomTrailing.width) }
        return insets
    }
}

/// How far each corner's rounding reaches into a rectangle, across and down.
public struct RectangleCornerInsets: Hashable, Sendable {
    public var topLeading: CGSize
    public var topTrailing: CGSize
    public var bottomLeading: CGSize
    public var bottomTrailing: CGSize

    public init() { self.init(topLeading: .zero, topTrailing: .zero, bottomLeading: .zero, bottomTrailing: .zero) }

    public init(topLeading: CGSize, topTrailing: CGSize, bottomLeading: CGSize, bottomTrailing: CGSize) {
        self.topLeading = topLeading
        self.topTrailing = topTrailing
        self.bottomLeading = bottomLeading
        self.bottomTrailing = bottomTrailing
    }

    public static func == (a: RectangleCornerInsets, b: RectangleCornerInsets) -> Bool {
        a.topLeading == b.topLeading && a.topTrailing == b.topTrailing && a.bottomLeading == b.bottomLeading
            && a.bottomTrailing == b.bottomTrailing
    }

    public func hash(into hasher: inout Hasher) {
        for size in [topLeading, topTrailing, bottomLeading, bottomTrailing] {
            hasher.combine(size.width)
            hasher.combine(size.height)
        }
    }
}

// MARK: Anchors

extension Anchor: Equatable where Value: Equatable {
    public static func == (lhs: Anchor<Value>, rhs: Anchor<Value>) -> Bool { lhs.value == rhs.value }
}

extension Anchor: Hashable where Value: Hashable {
    public func hash(into hasher: inout Hasher) { hasher.combine(value) }
}

extension Anchor.Source where Value == CGPoint {
    /// A fixed point in the view.
    public static func point(_ p: CGPoint) -> Anchor<Value>.Source { Anchor.Source { CGPoint(x: $0.minX + p.x, y: $0.minY + p.y) } }

    /// A point at fractions of the view's size.
    public static func unitPoint(_ p: UnitPoint) -> Anchor<Value>.Source {
        Anchor.Source { CGPoint(x: $0.minX + p.x * $0.width, y: $0.minY + p.y * $0.height) }
    }

    public static var topLeading: Anchor<CGPoint>.Source { unitPoint(.topLeading) }
    public static var top: Anchor<CGPoint>.Source { unitPoint(.top) }
    public static var topTrailing: Anchor<CGPoint>.Source { unitPoint(.topTrailing) }
    public static var leading: Anchor<CGPoint>.Source { unitPoint(.leading) }
    public static var center: Anchor<CGPoint>.Source { unitPoint(.center) }
    public static var trailing: Anchor<CGPoint>.Source { unitPoint(.trailing) }
    public static var bottomLeading: Anchor<CGPoint>.Source { unitPoint(.bottomLeading) }
    public static var bottom: Anchor<CGPoint>.Source { unitPoint(.bottom) }
    public static var bottomTrailing: Anchor<CGPoint>.Source { unitPoint(.bottomTrailing) }
}

extension Anchor.Source where Value == CGRect {
    /// A fixed rectangle in the view.
    public static func rect(_ r: CGRect) -> Anchor<Value>.Source { Anchor.Source { r.offsetBy(dx: $0.minX, dy: $0.minY) } }
}

extension Anchor.Source {
    /// The values of several anchor sources together.
    public init<T>(_ array: [Anchor<T>.Source]) where Value == [T] {
        self.init { rect in array.map { $0.resolve(rect) } }
    }

    /// The value of an anchor source, if there's one.
    public init<T>(_ anchor: Anchor<T>.Source?) where Value == T? {
        self.init { rect in anchor?.resolve(rect) }
    }
}

// MARK: Alignment

extension Alignment {
    public static var leadingLastTextBaseline: Alignment { Alignment(horizontal: .leading, vertical: .lastTextBaseline) }
    public static var trailingLastTextBaseline: Alignment { Alignment(horizontal: .trailing, vertical: .lastTextBaseline) }
}

extension HorizontalAlignment {
    /// The explicit value a container reports for this guide from its subviews' values: their average, as the
    /// built-in guides combine them, or nil when none has one.
    public func combineExplicit<S>(_ values: S) -> CGFloat? where S: Sequence, S.Element == CGFloat? {
        _combineExplicit(values)
    }
}

extension VerticalAlignment {
    /// The explicit value a container reports for this guide from its subviews' values: their average, or nil
    /// when none has one.
    public func combineExplicit<S>(_ values: S) -> CGFloat? where S: Sequence, S.Element == CGFloat? {
        _combineExplicit(values)
    }
}

private func _combineExplicit<S: Sequence>(_ values: S) -> CGFloat? where S.Element == CGFloat? {
    let present = values.compactMap { $0 }
    guard !present.isEmpty else { return nil }
    return present.reduce(0, +) / CGFloat(present.count)
}

// MARK: UIKit values

extension LayoutDirection {
    /// The layout direction of a UIKit one, nil when it's unspecified.
    public init?(_ uiLayoutDirection: UITraitEnvironmentLayoutDirection) {
        switch uiLayoutDirection {
        case .leftToRight: self = .leftToRight
        case .rightToLeft: self = .rightToLeft
        default: return nil
        }
    }
}

extension UITraitEnvironmentLayoutDirection {
    /// UIKit's layout direction for a SwiftUI one.
    public init(_ layoutDirection: LayoutDirection) {
        self = layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
    }
}

extension ColorSchemeContrast {
    /// The contrast of a UIKit one, nil when it's unspecified.
    public init?(_ uiAccessibilityContrast: UIAccessibilityContrast) {
        switch uiAccessibilityContrast {
        case .normal: self = .standard
        case .high: self = .increased
        default: return nil
        }
    }
}

// MARK: Projection transforms

/// A 3×3 matrix applied to row vectors `(x, y, 1)`, for perspective: the result is divided by its third
/// component.
public struct ProjectionTransform: Equatable, Sendable {
    public var m11: CGFloat = 1, m12: CGFloat = 0, m13: CGFloat = 0
    public var m21: CGFloat = 0, m22: CGFloat = 1, m23: CGFloat = 0
    public var m31: CGFloat = 0, m32: CGFloat = 0, m33: CGFloat = 1

    public init() {}

    public init(_ m: CGAffineTransform) {
        m11 = m.a; m12 = m.b
        m21 = m.c; m22 = m.d
        m31 = m.tx; m32 = m.ty
    }

    /// The transform of a 3D transform's x, y and w rows and columns (z is dropped).
    public init(_ m: CATransform3D) {
        m11 = m.m11; m12 = m.m12; m13 = m.m14
        m21 = m.m21; m22 = m.m22; m23 = m.m24
        m31 = m.m41; m32 = m.m42; m33 = m.m44
    }

    public var isIdentity: Bool { self == ProjectionTransform() }

    /// Whether the transform has no perspective, so it's an affine transform.
    public var isAffine: Bool { m13 == 0 && m23 == 0 && m33 == 1 }

    /// Inverts the transform in place; false, leaving it unchanged, when it can't be inverted.
    public mutating func invert() -> Bool {
        let c11 = m22 * m33 - m23 * m32, c12 = m23 * m31 - m21 * m33, c13 = m21 * m32 - m22 * m31
        let det = m11 * c11 + m12 * c12 + m13 * c13
        guard det != 0, det.isFinite else { return false }
        let inv = ProjectionTransform(
            c11 / det, (m13 * m32 - m12 * m33) / det, (m12 * m23 - m13 * m22) / det,
            c12 / det, (m11 * m33 - m13 * m31) / det, (m13 * m21 - m11 * m23) / det,
            c13 / det, (m12 * m31 - m11 * m32) / det, (m11 * m22 - m12 * m21) / det)
        self = inv
        return true
    }

    public func inverted() -> ProjectionTransform {
        var copy = self
        _ = copy.invert()
        return copy
    }

    /// This transform, then `rhs`.
    public func concatenating(_ rhs: ProjectionTransform) -> ProjectionTransform {
        ProjectionTransform(
            m11 * rhs.m11 + m12 * rhs.m21 + m13 * rhs.m31, m11 * rhs.m12 + m12 * rhs.m22 + m13 * rhs.m32, m11 * rhs.m13 + m12 * rhs.m23 + m13 * rhs.m33,
            m21 * rhs.m11 + m22 * rhs.m21 + m23 * rhs.m31, m21 * rhs.m12 + m22 * rhs.m22 + m23 * rhs.m32, m21 * rhs.m13 + m22 * rhs.m23 + m23 * rhs.m33,
            m31 * rhs.m11 + m32 * rhs.m21 + m33 * rhs.m31, m31 * rhs.m12 + m32 * rhs.m22 + m33 * rhs.m32, m31 * rhs.m13 + m32 * rhs.m23 + m33 * rhs.m33)
    }

    public static func == (a: ProjectionTransform, b: ProjectionTransform) -> Bool {
        a.m11 == b.m11 && a.m12 == b.m12 && a.m13 == b.m13 && a.m21 == b.m21 && a.m22 == b.m22 && a.m23 == b.m23
            && a.m31 == b.m31 && a.m32 == b.m32 && a.m33 == b.m33
    }

    private init(_ m11: CGFloat, _ m12: CGFloat, _ m13: CGFloat, _ m21: CGFloat, _ m22: CGFloat, _ m23: CGFloat,
                 _ m31: CGFloat, _ m32: CGFloat, _ m33: CGFloat) {
        (self.m11, self.m12, self.m13) = (m11, m12, m13)
        (self.m21, self.m22, self.m23) = (m21, m22, m23)
        (self.m31, self.m32, self.m33) = (m31, m32, m33)
    }

    /// Where the transform takes `point`.
    func apply(_ point: CGPoint) -> CGPoint {
        let w = point.x * m13 + point.y * m23 + m33
        let x = point.x * m11 + point.y * m21 + m31, y = point.x * m12 + point.y * m22 + m32
        return w == 0 ? CGPoint(x: x, y: y) : CGPoint(x: x / w, y: y / w)
    }

    /// The affine part of the transform.
    var affine: CGAffineTransform { CGAffineTransform(a: m11, b: m12, c: m21, d: m22, tx: m31, ty: m32) }
}

extension CGPoint {
    /// The point transformed by a projection.
    public func applying(_ m: ProjectionTransform) -> CGPoint { m.apply(self) }
}
