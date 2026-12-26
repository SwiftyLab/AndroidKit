// Color: a color that's also a view filling its space, backed by a UIColor (so dynamic colors follow light and dark
// mode).
import UIKit

/// A color. As a view, it fills the space it's offered.
public struct Color: Hashable, CustomStringConvertible, Sendable {
    nonisolated(unsafe) let uiColor: UIColor
    let name: String?

    init(platform: UIColor, name: String? = nil) {
        uiColor = platform
        self.name = name
    }

    /// The color space of a color's components.
    public enum RGBColorSpace: Sendable {
        case sRGB, sRGBLinear, displayP3
    }

    public init(_ colorSpace: RGBColorSpace = .sRGB, red: Double, green: Double, blue: Double, opacity: Double = 1) {
        self.init(platform: UIColor(red: CGFloat(red), green: CGFloat(green), blue: CGFloat(blue), alpha: CGFloat(opacity)))
    }

    public init(_ colorSpace: RGBColorSpace = .sRGB, white: Double, opacity: Double = 1) {
        self.init(platform: UIColor(white: CGFloat(white), alpha: CGFloat(opacity)))
    }

    public init(hue: Double, saturation: Double, brightness: Double, opacity: Double = 1) {
        self.init(platform: UIColor(hue: CGFloat(hue), saturation: CGFloat(saturation), brightness: CGFloat(brightness), alpha: CGFloat(opacity)))
    }

    /// The color of a UIKit color.
    public init(uiColor: UIColor) { self.init(platform: uiColor) }

    /// The color of a UIKit color.
    public init(_ color: UIColor) { self.init(platform: color) }

    /// A color from the app's asset catalog, clear if there's none by that name.
    public init(_ name: String, bundle: Bundle? = nil) {
        self.init(platform: UIColor(named: name, in: bundle, compatibleWith: nil) ?? .clear, name: name)
    }

    /// The color at `opacity` times its alpha.
    public func opacity(_ opacity: Double) -> Color {
        let base = uiColor
        return Color(platform: UIColor(dynamicProvider: { traits in
            let resolved = base.resolvedColor(with: traits)
            return resolved.withAlphaComponent(resolved.cgColor.alpha * CGFloat(opacity))
        }))
    }

    /// The color resolved for `environment`'s color scheme.
    func resolved(in environment: EnvironmentValues) -> UIColor {
        // The accent color (UIKit's tint color) is the hosting view's tint, as on iOS.
        if uiColor === UIColor.tintColor { return environment.accentTintColor }
        return uiColor.resolvedColor(with: environment.traitCollection)
    }

    public static func == (lhs: Color, rhs: Color) -> Bool {
        lhs.uiColor === rhs.uiColor || (lhs.name == rhs.name && lhs.uiColor.isEqual(rhs.uiColor))
    }

    public func hash(into hasher: inout Hasher) { hasher.combine(name) }

    public var description: String { name ?? "\(uiColor)" }

    public static let black = Color(platform: .black, name: "black")
    public static let white = Color(platform: .white, name: "white")
    public static let gray = Color(platform: .systemGray, name: "gray")
    public static let red = Color(platform: .systemRed, name: "red")
    public static let green = Color(platform: .systemGreen, name: "green")
    public static let blue = Color(platform: .systemBlue, name: "blue")
    public static let orange = Color(platform: .systemOrange, name: "orange")
    public static let yellow = Color(platform: .systemYellow, name: "yellow")
    public static let pink = Color(platform: .systemPink, name: "pink")
    public static let purple = Color(platform: .systemPurple, name: "purple")
    public static let mint = Color(platform: .systemMint, name: "mint")
    public static let teal = Color(platform: .systemTeal, name: "teal")
    public static let cyan = Color(platform: .systemCyan, name: "cyan")
    public static let indigo = Color(platform: .systemIndigo, name: "indigo")
    public static let brown = Color(platform: .systemBrown, name: "brown")
    public static let clear = Color(platform: .clear, name: "clear")
    /// The text color: black in light mode, white in dark.
    public static let primary = Color(platform: .label, name: "primary")
    /// Secondary text.
    public static let secondary = Color(platform: .secondaryLabel, name: "secondary")
    /// The app's accent color: the tint.
    public static let accentColor = Color(platform: .tintColor, name: "accentColor")
}

extension Color: View, _PrimitiveView {
    public typealias Body = Never
    func _makeNode() -> ViewNode { ShapeNode() }
}

extension Color: ShapeStyle {}

extension UIColor {
    /// The UIKit color of a SwiftUI color.
    public convenience init(_ color: Color) {
        self.init(dynamicProvider: { color.uiColor.resolvedColor(with: $0) })
    }
}

extension ShapeStyle where Self == Color {
    public static var black: Color { .black }
    public static var white: Color { .white }
    public static var gray: Color { .gray }
    public static var red: Color { .red }
    public static var green: Color { .green }
    public static var blue: Color { .blue }
    public static var orange: Color { .orange }
    public static var yellow: Color { .yellow }
    public static var pink: Color { .pink }
    public static var purple: Color { .purple }
    public static var mint: Color { .mint }
    public static var teal: Color { .teal }
    public static var cyan: Color { .cyan }
    public static var indigo: Color { .indigo }
    public static var brown: Color { .brown }
    public static var clear: Color { .clear }
}

// MARK: Core Graphics colors and mixing

extension Color {
    /// The color of a Core Graphics color.
    public init(cgColor: CGColor) { self.init(platform: UIColor(cgColor: cgColor)) }

    /// The color of a Core Graphics color (the older initializer: `Color(.clear)` still means UIKit's color).
    @available(*, deprecated, renamed: "init(cgColor:)")
    @_disfavoredOverload
    public init(_ cgColor: CGColor) { self.init(cgColor: cgColor) }

    /// The color as a Core Graphics color, for its light appearance.
    public var cgColor: CGColor? { uiColor.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).cgColor }

    /// This color moved `fraction` of the way to `rhs` (clamped to 0...1), mixed in `colorSpace`. Dynamic colors
    /// are mixed for each appearance.
    public func mix(with rhs: Color, by fraction: Double, in colorSpace: Gradient.ColorSpace = .perceptual) -> Color {
        let lhs = uiColor, rhs = rhs.uiColor
        let t = CGFloat(min(max(fraction, 0), 1))
        return Color(platform: UIColor(dynamicProvider: { traits in
            _ColorMixing.mix(lhs.resolvedColor(with: traits), rhs.resolvedColor(with: traits), t, perceptual: colorSpace == .perceptual)
        }))
    }
}

extension Gradient {
    /// The space a gradient's or a mix's colors are interpolated in.
    public struct ColorSpace: Hashable, Sendable {
        let perceptual: Bool
        /// The colors' own sRGB components.
        public static let device = ColorSpace(perceptual: false)
        /// A space where equal steps look like equal changes (Oklab).
        public static let perceptual = ColorSpace(perceptual: true)
    }

    /// The gradient interpolated in `space`. AndroidKit's gradients always interpolate their sRGB components.
    public func colorSpace(_ space: ColorSpace) -> AnyGradient { AnyGradient(self) }
}

enum _ColorMixing {
    static func components(_ color: UIColor) -> (CGFloat, CGFloat, CGFloat, CGFloat) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        if !color.getRed(&r, green: &g, blue: &b, alpha: &a) {
            var w: CGFloat = 0
            _ = color.getWhite(&w, alpha: &a)
            (r, g, b) = (w, w, w)
        }
        return (r, g, b, a)
    }

    static func mix(_ lhs: UIColor, _ rhs: UIColor, _ t: CGFloat, perceptual: Bool) -> UIColor {
        let a = components(lhs), b = components(rhs)
        func lerp(_ x: CGFloat, _ y: CGFloat) -> CGFloat { x + (y - x) * t }
        let alpha = lerp(a.3, b.3)
        guard perceptual else { return UIColor(red: lerp(a.0, b.0), green: lerp(a.1, b.1), blue: lerp(a.2, b.2), alpha: alpha) }
        let la = oklab(a.0, a.1, a.2), lb = oklab(b.0, b.1, b.2)
        let (r, g, bl) = srgb(lerp(la.0, lb.0), lerp(la.1, lb.1), lerp(la.2, lb.2))
        return UIColor(red: r, green: g, blue: bl, alpha: alpha)
    }

    private static func linear(_ c: CGFloat) -> CGFloat { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
    private static func gamma(_ c: CGFloat) -> CGFloat {
        let c = min(max(c, 0), 1)
        return c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055
    }

    /// sRGB to Oklab (Björn Ottosson's published matrices).
    static func oklab(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
        let r = linear(r), g = linear(g), b = linear(b)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }

    static func srgb(_ L: CGFloat, _ A: CGFloat, _ B: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
        let l = pow(L + 0.3963377774 * A + 0.2158037573 * B, 3)
        let m = pow(L - 0.1055613458 * A - 0.0638541728 * B, 3)
        let s = pow(L - 0.0894841775 * A - 1.2914855480 * B, 3)
        return (gamma(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
                gamma(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
                gamma(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s))
    }
}
