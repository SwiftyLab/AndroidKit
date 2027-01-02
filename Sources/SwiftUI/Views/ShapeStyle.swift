// ShapeStyle: what shapes and text are filled with — colors, gradients, the hierarchical styles and materials.
import UIKit

/// A color or pattern to fill shapes and text with. A style of your own resolves to another style in each
/// environment.
public protocol ShapeStyle: Sendable {
    /// The style this one comes to in an environment; `Never` for AndroidKit's own styles.
    associatedtype Resolved: ShapeStyle = Never

    /// The style this one comes to in `environment`.
    func resolve(in environment: EnvironmentValues) -> Self.Resolved
}

/// What a style comes to in an environment.
enum ResolvedStyle {
    case color(UIColor)
    case gradient(colors: [UIColor], locations: [CGFloat]?, start: UnitPoint, end: UnitPoint, kind: GradientKind)

    enum GradientKind { case linear, radial, angular }

    /// A single color for the style: a gradient's first.
    var color: UIColor {
        switch self {
        case .color(let color): color
        case .gradient(let colors, _, _, _, _): colors.first ?? .clear
        }
    }
}

extension ShapeStyle {
    /// The style in `environment`.
    func _resolve(in environment: EnvironmentValues) -> ResolvedStyle {
        if let style = self as? any _ResolvableStyle { return style.resolveStyle(in: environment) }
        if Resolved.self != Never.self { return resolve(in: environment)._resolve(in: environment) }
        return .color(environment.foregroundColor)
    }

    /// This style at `opacity`.
    public func opacity(_ opacity: Double) -> some ShapeStyle { _OpacityStyle(base: AnyShapeStyle(self), opacity: opacity) }
}

protocol _ResolvableStyle {
    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle
}

extension Color: _ResolvableStyle {
    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle { .color(resolved(in: environment)) }
}

struct _OpacityStyle: ShapeStyle, _ResolvableStyle {
    let base: AnyShapeStyle
    let opacity: Double
    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle {
        switch base._resolve(in: environment) {
        case .color(let c): .color(c.withAlphaComponent(c.cgColor.alpha * CGFloat(opacity)))
        case .gradient(let colors, let l, let s, let e, let k):
            .gradient(colors: colors.map { $0.withAlphaComponent($0.cgColor.alpha * CGFloat(opacity)) }, locations: l, start: s, end: e, kind: k)
        }
    }
}

/// A style of any type.
public struct AnyShapeStyle: ShapeStyle, _ResolvableStyle {
    let base: any ShapeStyle
    public init<S: ShapeStyle>(_ style: S) { base = (style as? AnyShapeStyle)?.base ?? style }
    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle { base._resolve(in: environment) }
}

extension AnyShapeStyle: _SameValueComparable {
    func _isSame(as other: Any) -> Bool {
        guard let other = other as? AnyShapeStyle else { return false }
        return SameValue.equal(base, other.base)
    }
}

extension _OpacityStyle: _SameValueComparable {
    func _isSame(as other: Any) -> Bool {
        guard let other = other as? _OpacityStyle else { return false }
        return opacity == other.opacity && base._isSame(as: other.base)
    }
}

/// The foreground style's levels: primary text, secondary text, and fainter.
public struct HierarchicalShapeStyle: ShapeStyle, _ResolvableStyle {
    let level: Int
    public static let primary = HierarchicalShapeStyle(level: 0)
    public static let secondary = HierarchicalShapeStyle(level: 1)
    public static let tertiary = HierarchicalShapeStyle(level: 2)
    public static let quaternary = HierarchicalShapeStyle(level: 3)
    public static let quinary = HierarchicalShapeStyle(level: 4)

    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle {
        let base = environment.foregroundColor
        let alpha: [CGFloat] = [1, 0.6, 0.3, 0.18, 0.1]
        if level == 0 { return .color(base) }
        return .color(base.withAlphaComponent(base.cgColor.alpha * alpha[min(level, alpha.count - 1)]))
    }
}

extension ShapeStyle where Self == HierarchicalShapeStyle {
    public static var primary: HierarchicalShapeStyle { .primary }
    public static var secondary: HierarchicalShapeStyle { .secondary }
    public static var tertiary: HierarchicalShapeStyle { .tertiary }
    public static var quaternary: HierarchicalShapeStyle { .quaternary }
}

/// The foreground style in effect: what `foregroundStyle(_:)` set, or the text color.
public struct ForegroundStyle: ShapeStyle, _ResolvableStyle {
    public init() {}
    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle {
        environment.foregroundStyle?._resolve(in: environment.withoutForegroundStyle) ?? .color(UIColor.label.resolvedColor(with: environment.traitCollection))
    }
}

extension ShapeStyle where Self == ForegroundStyle {
    public static var foreground: ForegroundStyle { ForegroundStyle() }
}

/// The background style in effect: the system background.
public struct BackgroundStyle: ShapeStyle, _ResolvableStyle {
    public init() {}
    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle {
        .color(environment.backgroundStyle?._resolve(in: environment).color ?? UIColor.systemBackground.resolvedColor(with: environment.traitCollection))
    }
}

extension ShapeStyle where Self == BackgroundStyle {
    public static var background: BackgroundStyle { BackgroundStyle() }
}

/// The tint in effect.
public struct TintShapeStyle: ShapeStyle, _ResolvableStyle {
    public init() {}
    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle { .color(environment.tintColor) }
}

extension ShapeStyle where Self == TintShapeStyle {
    public static var tint: TintShapeStyle { TintShapeStyle() }
}

/// The separator color.
public struct SeparatorShapeStyle: ShapeStyle, _ResolvableStyle {
    public init() {}
    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle { .color(UIColor.separator.resolvedColor(with: environment.traitCollection)) }
}

extension ShapeStyle where Self == SeparatorShapeStyle {
    public static var separator: SeparatorShapeStyle { SeparatorShapeStyle() }
}

/// A translucent background. Android has no live blur behind views, so materials are flat translucent fills.
public struct Material: ShapeStyle, _ResolvableStyle, Sendable {
    let alpha: CGFloat
    public static let ultraThinMaterial = Material(alpha: 0.55)
    public static let thinMaterial = Material(alpha: 0.7)
    public static let regularMaterial = Material(alpha: 0.8)
    public static let thickMaterial = Material(alpha: 0.9)
    public static let ultraThickMaterial = Material(alpha: 0.95)
    public static let bar = Material(alpha: 0.85)

    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle {
        .color(UIColor.systemBackground.resolvedColor(with: environment.traitCollection).withAlphaComponent(alpha))
    }
}

extension ShapeStyle where Self == Material {
    public static var ultraThinMaterial: Material { .ultraThinMaterial }
    public static var thinMaterial: Material { .thinMaterial }
    public static var regularMaterial: Material { .regularMaterial }
    public static var thickMaterial: Material { .thickMaterial }
    public static var ultraThickMaterial: Material { .ultraThickMaterial }
    public static var bar: Material { .bar }
}

// MARK: Gradients

/// Colors and where they are along a gradient.
public struct Gradient: Hashable, Sendable {
    /// A color at a location from 0 to 1.
    public struct Stop: Hashable, Sendable {
        public var color: Color
        public var location: CGFloat
        public init(color: Color, location: CGFloat) {
            self.color = color
            self.location = location
        }
    }

    public var stops: [Stop]

    public init(stops: [Stop]) { self.stops = stops }

    public init(colors: [Color]) {
        let n = max(1, colors.count - 1)
        stops = colors.enumerated().map { Stop(color: $1, location: CGFloat($0) / CGFloat(n)) }
    }

    func resolved(in environment: EnvironmentValues) -> ([UIColor], [CGFloat]) {
        (stops.map { $0.color.resolved(in: environment) }, stops.map(\.location))
    }
}

extension Color {
    /// A gentle gradient of this color.
    public var gradient: AnyGradient { AnyGradient(Gradient(colors: [self.opacity(0.85), self])) }
}

/// A gradient as a style, as `.tint(Gradient(colors: …))` takes: from top to bottom, as `AnyGradient` draws.
extension Gradient: ShapeStyle, _ResolvableStyle {
    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle { AnyGradient(self).resolveStyle(in: environment) }
}

/// A gradient of any kind, as `Color.gradient` gives.
public struct AnyGradient: ShapeStyle, _ResolvableStyle, Hashable, Sendable {
    let gradient: Gradient
    public init(_ gradient: Gradient) { self.gradient = gradient }
    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle {
        let (colors, locations) = gradient.resolved(in: environment)
        return .gradient(colors: colors, locations: locations, start: .top, end: .bottom, kind: .linear)
    }
}

/// Colors blending along a line.
public struct LinearGradient: ShapeStyle, _ResolvableStyle, View, _PrimitiveView {
    let gradient: Gradient
    let startPoint: UnitPoint
    let endPoint: UnitPoint

    public init(gradient: Gradient, startPoint: UnitPoint, endPoint: UnitPoint) {
        self.gradient = gradient
        self.startPoint = startPoint
        self.endPoint = endPoint
    }

    public init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) {
        self.init(gradient: Gradient(colors: colors), startPoint: startPoint, endPoint: endPoint)
    }

    public init(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) {
        self.init(gradient: Gradient(stops: stops), startPoint: startPoint, endPoint: endPoint)
    }

    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle {
        let (colors, locations) = gradient.resolved(in: environment)
        return .gradient(colors: colors, locations: locations, start: startPoint, end: endPoint, kind: .linear)
    }

    public typealias Body = Never
    func _makeNode() -> ViewNode { ShapeNode() }
}

/// Colors blending out from a center.
public struct RadialGradient: ShapeStyle, _ResolvableStyle, View, _PrimitiveView {
    let gradient: Gradient
    let center: UnitPoint

    public init(gradient: Gradient, center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) {
        self.gradient = gradient
        self.center = center
    }

    public init(colors: [Color], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) {
        self.init(gradient: Gradient(colors: colors), center: center, startRadius: startRadius, endRadius: endRadius)
    }

    public init(stops: [Gradient.Stop], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) {
        self.init(gradient: Gradient(stops: stops), center: center, startRadius: startRadius, endRadius: endRadius)
    }

    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle {
        let (colors, locations) = gradient.resolved(in: environment)
        return .gradient(colors: colors, locations: locations, start: center, end: .bottomTrailing, kind: .radial)
    }

    public typealias Body = Never
    func _makeNode() -> ViewNode { ShapeNode() }
}

/// Colors blending around a center. AndroidKit draws it as a radial gradient.
public struct AngularGradient: ShapeStyle, _ResolvableStyle, View, _PrimitiveView {
    let gradient: Gradient
    let center: UnitPoint

    public init(gradient: Gradient, center: UnitPoint, startAngle: Angle = .zero, endAngle: Angle = .zero) {
        self.gradient = gradient
        self.center = center
    }

    public init(colors: [Color], center: UnitPoint, startAngle: Angle = .zero, endAngle: Angle = .zero) {
        self.init(gradient: Gradient(colors: colors), center: center, startAngle: startAngle, endAngle: endAngle)
    }

    public init(gradient: Gradient, center: UnitPoint, angle: Angle) {
        self.init(gradient: gradient, center: center, startAngle: angle, endAngle: .degrees(angle.degrees + 360))
    }

    public init(colors: [Color], center: UnitPoint, angle: Angle) {
        self.init(gradient: Gradient(colors: colors), center: center, angle: angle)
    }

    public init(stops: [Gradient.Stop], center: UnitPoint, angle: Angle) {
        self.init(gradient: Gradient(stops: stops), center: center, angle: angle)
    }

    public init(stops: [Gradient.Stop], center: UnitPoint, startAngle: Angle = .zero, endAngle: Angle = .zero) {
        self.init(gradient: Gradient(stops: stops), center: center, startAngle: startAngle, endAngle: endAngle)
    }

    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle {
        let (colors, locations) = gradient.resolved(in: environment)
        return .gradient(colors: colors, locations: locations, start: center, end: .bottomTrailing, kind: .angular)
    }

    public typealias Body = Never
    func _makeNode() -> ViewNode { ShapeNode() }
}

extension ShapeStyle where Self == LinearGradient {
    public static func linearGradient(_ gradient: Gradient, startPoint: UnitPoint, endPoint: UnitPoint) -> LinearGradient {
        LinearGradient(gradient: gradient, startPoint: startPoint, endPoint: endPoint)
    }
    public static func linearGradient(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) -> LinearGradient {
        LinearGradient(colors: colors, startPoint: startPoint, endPoint: endPoint)
    }
}
