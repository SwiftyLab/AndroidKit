// Resolved colors, the system shape styles and their modifiers, and more gradient styles.
import Foundation
import UIKit

// MARK: Resolving styles

extension Never: ShapeStyle {
    public typealias Resolved = Never
}

extension ShapeStyle where Self.Resolved == Never {
    /// Styles that resolve to nothing of their own are primitive: AndroidKit resolves them itself.
    public func resolve(in environment: EnvironmentValues) -> Never {
        fatalError("\(Self.self) is a primitive shape style and resolves to no other style")
    }
}

extension ShapeStyle where Self: View, Self.Body == _ShapeView<Rectangle, Self> {
    /// A style shown as a view: a rectangle filled with it.
    public var body: _ShapeView<Rectangle, Self> { _ShapeView(shape: Rectangle(), style: self) }
}

// MARK: Resolved colors

extension Color {
    /// A color's components in a given environment: linear sRGB values and opacity.
    public struct Resolved: Hashable, Sendable, ShapeStyle, CustomStringConvertible, Animatable, Codable {
        public typealias Resolved = Never
        public typealias AnimatableData = AnimatablePair<Float, AnimatablePair<Float, AnimatablePair<Float, Float>>>

        public var linearRed: Float
        public var linearGreen: Float
        public var linearBlue: Float
        public var opacity: Float

        /// A color from gamma-encoded components in `colorSpace` (Display P3 is treated as sRGB).
        public init(colorSpace: Color.RGBColorSpace = .sRGB, red: Float, green: Float, blue: Float, opacity: Float = 1) {
            if colorSpace == .sRGBLinear {
                (linearRed, linearGreen, linearBlue) = (red, green, blue)
            } else {
                (linearRed, linearGreen, linearBlue) = (Self.linear(red), Self.linear(green), Self.linear(blue))
            }
            self.opacity = opacity
        }

        init(linearRed: Float, linearGreen: Float, linearBlue: Float, opacity: Float) {
            (self.linearRed, self.linearGreen, self.linearBlue, self.opacity) = (linearRed, linearGreen, linearBlue, opacity)
        }

        /// The gamma-encoded sRGB components.
        public var red: Float {
            get { Self.gamma(linearRed) }
            set { linearRed = Self.linear(newValue) }
        }

        public var green: Float {
            get { Self.gamma(linearGreen) }
            set { linearGreen = Self.linear(newValue) }
        }

        public var blue: Float {
            get { Self.gamma(linearBlue) }
            set { linearBlue = Self.linear(newValue) }
        }

        /// The color as a Core Graphics color.
        public var cgColor: CGColor { CGColor(red: CGFloat(red), green: CGFloat(green), blue: CGFloat(blue), alpha: CGFloat(opacity)) }

        public var animatableData: Color.Resolved.AnimatableData {
            get { AnimatablePair(linearRed, AnimatablePair(linearGreen, AnimatablePair(linearBlue, opacity))) }
            set {
                linearRed = newValue.first
                linearGreen = newValue.second.first
                linearBlue = newValue.second.second.first
                opacity = newValue.second.second.second
            }
        }

        /// `#RRGGBBAA`, as iOS prints a resolved color.
        public var description: String {
            func hex(_ v: Float) -> String {
                let byte = Int((min(max(v, 0), 1) * 255).rounded())
                return String(byte, radix: 16, uppercase: true).count == 1 ? "0" + String(byte, radix: 16, uppercase: true)
                    : String(byte, radix: 16, uppercase: true)
            }
            return "#" + hex(red) + hex(green) + hex(blue) + hex(opacity)
        }

        public static func == (a: Color.Resolved, b: Color.Resolved) -> Bool {
            a.linearRed == b.linearRed && a.linearGreen == b.linearGreen && a.linearBlue == b.linearBlue && a.opacity == b.opacity
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(linearRed)
            hasher.combine(linearGreen)
            hasher.combine(linearBlue)
            hasher.combine(opacity)
        }

        public func encode(to encoder: any Encoder) throws {
            var container = encoder.unkeyedContainer()
            try container.encode(linearRed)
            try container.encode(linearGreen)
            try container.encode(linearBlue)
            try container.encode(opacity)
        }

        public init(from decoder: any Decoder) throws {
            var container = try decoder.unkeyedContainer()
            linearRed = try container.decode(Float.self)
            linearGreen = try container.decode(Float.self)
            linearBlue = try container.decode(Float.self)
            opacity = try container.decode(Float.self)
        }

        var uiColor: UIColor { UIColor(red: CGFloat(red), green: CGFloat(green), blue: CGFloat(blue), alpha: CGFloat(opacity)) }

        init(_ color: UIColor) {
            let (r, g, b, a) = _ColorMixing.components(color)
            self.init(red: Float(r), green: Float(g), blue: Float(b), opacity: Float(a))
        }

        static func linear(_ c: Float) -> Float {
            let sign: Float = c < 0 ? -1 : 1, c = abs(c)
            return sign * (c <= 0.04045 ? c / 12.92 : powf((c + 0.055) / 1.055, 2.4))
        }

        static func gamma(_ c: Float) -> Float {
            let sign: Float = c < 0 ? -1 : 1, c = abs(c)
            return sign * (c <= 0.0031308 ? c * 12.92 : 1.055 * powf(c, 1 / 2.4) - 0.055)
        }
    }

    /// A resolved color that may be brighter than white, up to `headroom` times. Android draws standard dynamic
    /// range colors, so components above 1 are clamped when drawn.
    public struct ResolvedHDR: Hashable, Sendable, ShapeStyle, CustomStringConvertible, Animatable, Codable {
        public typealias Resolved = Never
        public typealias AnimatableData = AnimatablePair<Color.Resolved.AnimatableData, Float>

        var base: Color.Resolved
        public var headroom: Float?

        public init(_ color: Color.Resolved, headroom: Float? = nil) {
            base = color
            self.headroom = headroom
        }

        public var linearRed: Float {
            get { base.linearRed }
            set { base.linearRed = newValue }
        }
        public var linearGreen: Float {
            get { base.linearGreen }
            set { base.linearGreen = newValue }
        }
        public var linearBlue: Float {
            get { base.linearBlue }
            set { base.linearBlue = newValue }
        }
        public var red: Float {
            get { base.red }
            set { base.red = newValue }
        }
        public var green: Float {
            get { base.green }
            set { base.green = newValue }
        }
        public var blue: Float {
            get { base.blue }
            set { base.blue = newValue }
        }
        public var opacity: Float {
            get { base.opacity }
            set { base.opacity = newValue }
        }

        public var animatableData: Color.ResolvedHDR.AnimatableData {
            get { AnimatablePair(base.animatableData, headroom ?? 1) }
            set {
                base.animatableData = newValue.first
                headroom = newValue.second
            }
        }

        public var description: String { headroom.map { "\(base.description) headroom \($0)" } ?? base.description }

        public static func == (lhs: Color.ResolvedHDR, rhs: Color.ResolvedHDR) -> Bool { lhs.base == rhs.base && lhs.headroom == rhs.headroom }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(base)
            hasher.combine(headroom)
        }

        public func encode(to encoder: any Encoder) throws {
            var container = encoder.unkeyedContainer()
            try container.encode(base)
            try container.encode(headroom)
        }

        public init(from decoder: any Decoder) throws {
            var container = try decoder.unkeyedContainer()
            base = try container.decode(Color.Resolved.self)
            headroom = try container.decode(Float?.self)
        }
    }

    /// The color's components in `environment` (its color scheme and contrast).
    public func resolve(in environment: EnvironmentValues) -> Color.Resolved { Color.Resolved(resolved(in: environment)) }

    /// The color's components in `environment`, as a high dynamic range color.
    public func resolveHDR(in environment: EnvironmentValues) -> Color.ResolvedHDR {
        Color.ResolvedHDR(resolve(in: environment), headroom: nil)
    }

    /// The color of resolved components.
    public init(_ resolved: Color.Resolved) { self.init(platform: resolved.uiColor) }

    /// The color of resolved high dynamic range components, clamped to standard range.
    public init(_ resolved: Color.ResolvedHDR) { self.init(platform: resolved.base.uiColor) }

    /// A color that's whatever `color` resolves to in the environment it's drawn in.
    public init<T>(_ color: T) where T: Hashable, T: ShapeStyle, T.Resolved == Color.Resolved {
        self.init(platform: UIColor(dynamicProvider: { traits in
            var environment = EnvironmentValues()
            environment.adopt(traits)
            return color.resolve(in: environment).uiColor
        }))
    }

    public init<T>(_ color: T) where T: Hashable, T: ShapeStyle, T.Resolved == Color.ResolvedHDR {
        self.init(platform: UIColor(dynamicProvider: { traits in
            var environment = EnvironmentValues()
            environment.adopt(traits)
            return color.resolve(in: environment).base.uiColor
        }))
    }

    /// The color with a high dynamic range headroom. AndroidKit draws in standard range, so it's the same color.
    public func headroom(_ headroom: Double?) -> Color { self }

    /// The color brightened (positive) or darkened (negative) by `stops` photographic stops, clamped to standard
    /// range.
    public func exposureAdjust(_ stops: Double) -> Color {
        let base = uiColor, factor = CGFloat(pow(2, stops))
        return Color(platform: UIColor(dynamicProvider: { traits in
            var resolved = Color.Resolved(base.resolvedColor(with: traits))
            resolved.linearRed = min(1, resolved.linearRed * Float(factor))
            resolved.linearGreen = min(1, resolved.linearGreen * Float(factor))
            resolved.linearBlue = min(1, resolved.linearBlue * Float(factor))
            return resolved.uiColor
        }))
    }
}

extension Color.Resolved: _ResolvableStyle {
    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle { .color(uiColor) }
}

extension Color.ResolvedHDR: _ResolvableStyle {
    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle { .color(base.uiColor) }
}

extension Color.RGBColorSpace: Hashable {
    public static func == (a: Color.RGBColorSpace, b: Color.RGBColorSpace) -> Bool {
        switch (a, b) {
        case (.sRGB, .sRGB), (.sRGBLinear, .sRGBLinear), (.displayP3, .displayP3): true
        default: false
        }
    }

    public func hash(into hasher: inout Hasher) {
        switch self {
        case .sRGB: hasher.combine(0)
        case .sRGBLinear: hasher.combine(1)
        case .displayP3: hasher.combine(2)
        }
    }
}

// MARK: System styles

/// The fill color of thin and small shapes, such as a slider's track.
public struct FillShapeStyle: ShapeStyle, _ResolvableStyle {
    public typealias Resolved = Never
    public init() {}
    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle {
        .color(UIColor.systemFill.resolvedColor(with: environment.traitCollection))
    }
}

/// The color of links.
public struct LinkShapeStyle: ShapeStyle, _ResolvableStyle {
    public typealias Resolved = Never
    public init() {}
    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle {
        .color(UIColor.link.resolvedColor(with: environment.traitCollection))
    }
}

/// The color of placeholder text.
public struct PlaceholderTextShapeStyle: ShapeStyle, _ResolvableStyle {
    public typealias Resolved = Never
    public init() {}
    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle {
        .color(UIColor.placeholderText.resolvedColor(with: environment.traitCollection))
    }
}

/// The color behind selected content: the tint, translucent.
public struct SelectionShapeStyle: ShapeStyle, _ResolvableStyle {
    public typealias Resolved = Never
    public init() {}
    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle {
        let tint = environment.tintColor
        return .color(tint.withAlphaComponent(tint.cgColor.alpha * 0.3))
    }
}

/// The window's background color.
public struct WindowBackgroundShapeStyle: ShapeStyle, _ResolvableStyle {
    public typealias Resolved = Never
    public init() {}
    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle {
        .color(UIColor.systemBackground.resolvedColor(with: environment.traitCollection))
    }
}

extension ShapeStyle where Self == FillShapeStyle {
    public static var fill: FillShapeStyle { FillShapeStyle() }
}

extension ShapeStyle where Self == LinkShapeStyle {
    public static var link: LinkShapeStyle { LinkShapeStyle() }
}

extension ShapeStyle where Self == PlaceholderTextShapeStyle {
    public static var placeholder: PlaceholderTextShapeStyle { PlaceholderTextShapeStyle() }
}

extension ShapeStyle where Self == SelectionShapeStyle {
    public static var selection: SelectionShapeStyle { SelectionShapeStyle() }
}

extension ShapeStyle where Self == WindowBackgroundShapeStyle {
    public static var windowBackground: WindowBackgroundShapeStyle { WindowBackgroundShapeStyle() }
}

extension ShapeStyle where Self == HierarchicalShapeStyle {
    public static var quinary: HierarchicalShapeStyle { .quinary }
}

// MARK: Hierarchical levels of any style

/// A style at a lower level of its hierarchy: fainter, as secondary text is to primary.
public struct HierarchicalShapeStyleModifier<Base>: ShapeStyle, _ResolvableStyle where Base: ShapeStyle {
    public typealias Resolved = Never
    let base: Base
    let level: Int

    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle {
        let alpha: [CGFloat] = [1, 0.6, 0.3, 0.18, 0.1]
        let factor = alpha[min(max(level, 0), alpha.count - 1)]
        return _OpacityStyle(base: AnyShapeStyle(base), opacity: Double(factor)).resolveStyle(in: environment)
    }
}

extension ShapeStyle {
    /// This style's second level.
    public var secondary: some ShapeStyle { HierarchicalShapeStyleModifier(base: self, level: 1) }
    /// This style's third level.
    public var tertiary: some ShapeStyle { HierarchicalShapeStyleModifier(base: self, level: 2) }
    /// This style's fourth level.
    public var quaternary: some ShapeStyle { HierarchicalShapeStyleModifier(base: self, level: 3) }
    /// This style's fifth level.
    public var quinary: some ShapeStyle { HierarchicalShapeStyleModifier(base: self, level: 4) }
}

extension ShapeStyle where Self == AnyShapeStyle {
    /// The foreground style at `opacity`.
    public static func opacity(_ opacity: Double) -> some ShapeStyle { _OpacityStyle(base: AnyShapeStyle(ForegroundStyle()), opacity: opacity) }
}

// MARK: Materials

/// Whether a material looks active, as in a window in front.
public struct MaterialActiveAppearance: Equatable, Sendable {
    let raw: Int
    public static let automatic = MaterialActiveAppearance(raw: 0)
    public static let active = MaterialActiveAppearance(raw: 1)
    public static let matchWindow = MaterialActiveAppearance(raw: 3)

    public static func == (a: MaterialActiveAppearance, b: MaterialActiveAppearance) -> Bool { a.raw == b.raw }
}

extension Material {
    public typealias Resolved = Never

    public static let regular = Material.regularMaterial
    public static let thick = Material.thickMaterial
    public static let thin = Material.thinMaterial
    public static let ultraThin = Material.ultraThinMaterial
    public static let ultraThick = Material.ultraThickMaterial

    /// The material with an active appearance. Android's windows are always active, so it's the same material.
    public func materialActiveAppearance(_ appearance: MaterialActiveAppearance) -> Material { self }
}

extension ShapeStyle {
    /// The style with an active appearance: Android's windows are always active, so it's the same style.
    public func materialActiveAppearance(_ appearance: MaterialActiveAppearance) -> some ShapeStyle { self }
}

// MARK: Shadows, blend modes and rectangles

/// A shadow a style casts or casts inside: its color, blur radius and offset.
public struct ShadowStyle: Equatable, Sendable {
    enum Kind: Equatable, Sendable { case drop, inner }
    let kind: Kind
    let color: Color
    let radius: CGFloat
    let x: CGFloat
    let y: CGFloat

    public static func drop(color: Color = .init(.sRGBLinear, white: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> ShadowStyle {
        ShadowStyle(kind: .drop, color: color, radius: radius, x: x, y: y)
    }

    public static func inner(color: Color = .init(.sRGBLinear, white: 0, opacity: 0.55), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> ShadowStyle {
        ShadowStyle(kind: .inner, color: color, radius: radius, x: x, y: y)
    }

    public static func == (a: ShadowStyle, b: ShadowStyle) -> Bool {
        a.kind == b.kind && a.color == b.color && a.radius == b.radius && a.x == b.x && a.y == b.y
    }
}

/// A style with a shadow or blend mode AndroidKit's shape layers don't draw: it draws as its base style.
struct _PassThroughStyle: ShapeStyle, _ResolvableStyle {
    let base: AnyShapeStyle
    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle { base._resolve(in: environment) }
}

extension ShapeStyle {
    /// The style with a shadow. AndroidKit's shape views don't draw style shadows: it fills like this style.
    public func shadow(_ style: ShadowStyle) -> some ShapeStyle { _PassThroughStyle(base: AnyShapeStyle(self)) }

    /// The style blended with what's under it. AndroidKit's shape views composite normally.
    public func blendMode(_ mode: BlendMode) -> some ShapeStyle { _PassThroughStyle(base: AnyShapeStyle(self)) }

    /// The style with its gradient laid out in `rect` rather than the shape's bounds. AndroidKit's gradients
    /// always span the shape's bounds.
    public func `in`(_ rect: CGRect) -> some ShapeStyle { _PassThroughStyle(base: AnyShapeStyle(self)) }
}

extension ShapeStyle where Self == AnyShapeStyle {
    /// The foreground style with a shadow (not drawn by AndroidKit's shape views).
    public static func shadow(_ style: ShadowStyle) -> some ShapeStyle { ForegroundStyle().shadow(style) }

    /// The foreground style with a blend mode (composited normally by AndroidKit's shape views).
    public static func blendMode(_ mode: BlendMode) -> some ShapeStyle { ForegroundStyle().blendMode(mode) }
}

// MARK: Gradients

extension AnyGradient {
    public typealias Resolved = Never

    /// The gradient interpolated in `space`. AndroidKit's gradients interpolate their sRGB components.
    public func colorSpace(_ space: Gradient.ColorSpace) -> AnyGradient { self }

    public static func == (lhs: AnyGradient, rhs: AnyGradient) -> Bool { lhs.gradient == rhs.gradient }
    public func hash(into hasher: inout Hasher) { hasher.combine(gradient) }
}

extension Gradient {
    public typealias Resolved = Never
}

extension LinearGradient { public typealias Resolved = Never }
extension RadialGradient { public typealias Resolved = Never }
extension AngularGradient { public typealias Resolved = Never }
extension AnyShapeStyle { public typealias Resolved = Never }
extension HierarchicalShapeStyle { public typealias Resolved = Never }
extension TintShapeStyle { public typealias Resolved = Never }
extension SeparatorShapeStyle { public typealias Resolved = Never }

/// Colors blending out from a center in ellipses the shape of the view's bounds. AndroidKit draws it as a radial
/// gradient.
public struct EllipticalGradient: ShapeStyle, _ResolvableStyle, View, _PrimitiveView {
    public typealias Resolved = Never
    let gradient: Gradient
    let center: UnitPoint
    let startRadiusFraction: CGFloat
    let endRadiusFraction: CGFloat

    nonisolated public init(gradient: Gradient, center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) {
        self.gradient = gradient
        self.center = center
        self.startRadiusFraction = startRadiusFraction
        self.endRadiusFraction = endRadiusFraction
    }

    nonisolated public init(colors: [Color], center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) {
        self.init(gradient: Gradient(colors: colors), center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction)
    }

    nonisolated public init(stops: [Gradient.Stop], center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) {
        self.init(gradient: Gradient(stops: stops), center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction)
    }

    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle {
        let (colors, locations) = gradient.resolved(in: environment)
        // A radial gradient layer reaches from its start point to its end point: put the end at the fraction.
        let end = UnitPoint(x: center.x + endRadiusFraction, y: center.y + endRadiusFraction)
        return .gradient(colors: colors, locations: locations, start: center, end: end, kind: .radial)
    }

    public typealias Body = Never
    func _makeNode() -> ViewNode { ShapeNode() }
}

extension ShapeStyle where Self == LinearGradient {
    public static func linearGradient(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) -> LinearGradient {
        LinearGradient(stops: stops, startPoint: startPoint, endPoint: endPoint)
    }

    public static func linearGradient(_ gradient: AnyGradient, startPoint: UnitPoint, endPoint: UnitPoint) -> some ShapeStyle {
        LinearGradient(gradient: gradient.gradient, startPoint: startPoint, endPoint: endPoint)
    }
}

extension ShapeStyle where Self == RadialGradient {
    public static func radialGradient(_ gradient: Gradient, center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) -> RadialGradient {
        RadialGradient(gradient: gradient, center: center, startRadius: startRadius, endRadius: endRadius)
    }

    public static func radialGradient(colors: [Color], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) -> RadialGradient {
        RadialGradient(colors: colors, center: center, startRadius: startRadius, endRadius: endRadius)
    }

    public static func radialGradient(stops: [Gradient.Stop], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) -> RadialGradient {
        RadialGradient(stops: stops, center: center, startRadius: startRadius, endRadius: endRadius)
    }

    public static func radialGradient(_ gradient: AnyGradient, center: UnitPoint = .center, startRadius: CGFloat = 0, endRadius: CGFloat) -> some ShapeStyle {
        RadialGradient(gradient: gradient.gradient, center: center, startRadius: startRadius, endRadius: endRadius)
    }
}

extension ShapeStyle where Self == EllipticalGradient {
    public static func ellipticalGradient(_ gradient: Gradient, center: UnitPoint = .center, startRadiusFraction: CGFloat = 0,
                                          endRadiusFraction: CGFloat = 0.5) -> EllipticalGradient {
        EllipticalGradient(gradient: gradient, center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction)
    }

    public static func ellipticalGradient(colors: [Color], center: UnitPoint = .center, startRadiusFraction: CGFloat = 0,
                                          endRadiusFraction: CGFloat = 0.5) -> EllipticalGradient {
        EllipticalGradient(colors: colors, center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction)
    }

    public static func ellipticalGradient(stops: [Gradient.Stop], center: UnitPoint = .center, startRadiusFraction: CGFloat = 0,
                                          endRadiusFraction: CGFloat = 0.5) -> EllipticalGradient {
        EllipticalGradient(stops: stops, center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction)
    }

    public static func ellipticalGradient(_ gradient: AnyGradient, center: UnitPoint = .center, startRadiusFraction: CGFloat = 0,
                                          endRadiusFraction: CGFloat = 0.5) -> some ShapeStyle {
        EllipticalGradient(gradient: gradient.gradient, center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction)
    }
}

extension ShapeStyle where Self == AngularGradient {
    public static func angularGradient(_ gradient: Gradient, center: UnitPoint, startAngle: Angle, endAngle: Angle) -> AngularGradient {
        AngularGradient(gradient: gradient, center: center, startAngle: startAngle, endAngle: endAngle)
    }

    public static func angularGradient(colors: [Color], center: UnitPoint, startAngle: Angle, endAngle: Angle) -> AngularGradient {
        AngularGradient(colors: colors, center: center, startAngle: startAngle, endAngle: endAngle)
    }

    public static func angularGradient(stops: [Gradient.Stop], center: UnitPoint, startAngle: Angle, endAngle: Angle) -> AngularGradient {
        AngularGradient(stops: stops, center: center, startAngle: startAngle, endAngle: endAngle)
    }

    public static func angularGradient(_ gradient: AnyGradient, center: UnitPoint = .center, startAngle: Angle, endAngle: Angle) -> some ShapeStyle {
        AngularGradient(gradient: gradient.gradient, center: center, startAngle: startAngle, endAngle: endAngle)
    }

    public static func conicGradient(_ gradient: Gradient, center: UnitPoint, angle: Angle = .zero) -> AngularGradient {
        AngularGradient(gradient: gradient, center: center, angle: angle)
    }

    public static func conicGradient(colors: [Color], center: UnitPoint, angle: Angle = .zero) -> AngularGradient {
        AngularGradient(colors: colors, center: center, angle: angle)
    }

    public static func conicGradient(stops: [Gradient.Stop], center: UnitPoint, angle: Angle = .zero) -> AngularGradient {
        AngularGradient(stops: stops, center: center, angle: angle)
    }

    public static func conicGradient(_ gradient: AnyGradient, center: UnitPoint = .center, angle: Angle = .zero) -> some ShapeStyle {
        AngularGradient(gradient: gradient.gradient, center: center, angle: angle)
    }
}
