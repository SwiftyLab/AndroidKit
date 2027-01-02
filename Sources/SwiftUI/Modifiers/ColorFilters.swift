// The color filters and blur (`brightness`, `contrast`, `saturation`, `grayscale`, `hueRotation`, `colorInvert`,
// `colorMultiply`, `luminanceToAlpha`, `blur`) and the groups that flatten a view (`compositingGroup`,
// `drawingGroup`). Each puts a filter on its wrapper view's layer, which the compositor draws into an image of its own
// and filters (`CALayer._filters`). The matrices work on straight sRGB values, as iOS's do, and follow the CSS filter
// effects' definitions, which iOS gives the same values as.
import UIKit

/// A filter a view modifier or a visual effect asks for, before its color is resolved.
enum _FilterKind: Sendable {
    case brightness(Double)
    case contrast(Double)
    case saturation(Double)
    case grayscale(Double)
    case hueRotation(Angle)
    case colorInvert
    case colorMultiply(Color)
    case luminanceToAlpha
    case blur(radius: CGFloat, opaque: Bool)

    /// The filter `t` of the way to `other`, if it's the same kind (colors switch halfway).
    func interpolated(to other: _FilterKind, _ t: Double) -> _FilterKind? {
        func lerp(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
        switch (self, other) {
        case let (.brightness(a), .brightness(b)): return .brightness(lerp(a, b))
        case let (.contrast(a), .contrast(b)): return .contrast(lerp(a, b))
        case let (.saturation(a), .saturation(b)): return .saturation(lerp(a, b))
        case let (.grayscale(a), .grayscale(b)): return .grayscale(lerp(a, b))
        case let (.hueRotation(a), .hueRotation(b)): return .hueRotation(.radians(lerp(a.radians, b.radians)))
        case (.colorInvert, .colorInvert): return .colorInvert
        case (.luminanceToAlpha, .luminanceToAlpha): return .luminanceToAlpha
        case let (.colorMultiply(a), .colorMultiply(b)): return .colorMultiply(t < 0.5 ? a : b)
        case let (.blur(a, o), .blur(b, p)) where o == p: return .blur(radius: CGFloat(lerp(Double(a), Double(b))), opaque: o)
        default: return nil
        }
    }

    /// The layer filter, with colors resolved in `environment`.
    func layerFilter(in environment: EnvironmentValues) -> _CALayerFilter {
        switch self {
        case .brightness(let amount): return .colorMatrix(_ColorMatrices.brightness(amount))
        case .contrast(let amount): return .colorMatrix(_ColorMatrices.contrast(amount))
        case .saturation(let amount): return .colorMatrix(_ColorMatrices.saturation(amount))
        case .grayscale(let amount): return .colorMatrix(_ColorMatrices.saturation(1 - amount))
        case .hueRotation(let angle): return .colorMatrix(_ColorMatrices.hueRotation(angle))
        case .colorInvert: return .colorMatrix(_ColorMatrices.invert)
        case .colorMultiply(let color):
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            color.resolved(in: environment).getRed(&r, green: &g, blue: &b, alpha: &a)
            return .colorMatrix(_ColorMatrices.multiply(SIMD4(Float(r), Float(g), Float(b), Float(a))))
        case .luminanceToAlpha: return .colorMatrix(_ColorMatrices.luminanceToAlpha)
        case let .blur(radius, opaque): return .blur(radius: Float(max(0, radius)), opaque: opaque)
        }
    }
}

/// The filters' matrices, on straight colors.
enum _ColorMatrices {
    /// Adds `amount` to each color component.
    static func brightness(_ amount: Double) -> _CAColorMatrix {
        let k = Float(amount)
        return _CAColorMatrix(offset: SIMD4(k, k, k, 0))
    }

    /// Scales each component's distance from middle gray by `amount`.
    static func contrast(_ amount: Double) -> _CAColorMatrix {
        let k = Float(amount), o = 0.5 * (1 - Float(amount))
        return _CAColorMatrix(r: SIMD4(k, 0, 0, 0), g: SIMD4(0, k, 0, 0), b: SIMD4(0, 0, k, 0), offset: SIMD4(o, o, o, 0))
    }

    /// Mixes each color with its luminance: 0 is gray, 1 the color, past 1 more vivid and below 0 the opposite hue.
    static func saturation(_ amount: Double) -> _CAColorMatrix {
        let s = Float(amount)
        let lr: Float = 0.213, lg: Float = 0.715, lb: Float = 0.072
        return _CAColorMatrix(r: SIMD4(lr + (1 - lr) * s, lg - lg * s, lb - lb * s, 0),
                              g: SIMD4(lr - lr * s, lg + (1 - lg) * s, lb - lb * s, 0),
                              b: SIMD4(lr - lr * s, lg - lg * s, lb + (1 - lb) * s, 0))
    }

    /// Turns hues by `angle` about the gray axis, keeping the luminance.
    static func hueRotation(_ angle: Angle) -> _CAColorMatrix {
        let c = Float(cos(angle.radians)), s = Float(sin(angle.radians))
        return _CAColorMatrix(
            r: SIMD4(0.213 + c * 0.787 - s * 0.213, 0.715 - c * 0.715 - s * 0.715, 0.072 - c * 0.072 + s * 0.928, 0),
            g: SIMD4(0.213 - c * 0.213 + s * 0.143, 0.715 + c * 0.285 + s * 0.140, 0.072 - c * 0.072 - s * 0.283, 0),
            b: SIMD4(0.213 - c * 0.213 - s * 0.787, 0.715 - c * 0.715 + s * 0.715, 0.072 + c * 0.928 + s * 0.072, 0))
    }

    /// One minus each color component.
    static let invert = _CAColorMatrix(r: SIMD4(-1, 0, 0, 0), g: SIMD4(0, -1, 0, 0), b: SIMD4(0, 0, -1, 0), offset: SIMD4(1, 1, 1, 0))

    /// Multiplies each component, alpha too, by `color`'s.
    static func multiply(_ color: SIMD4<Float>) -> _CAColorMatrix {
        _CAColorMatrix(r: SIMD4(color.x, 0, 0, 0), g: SIMD4(0, color.y, 0, 0), b: SIMD4(0, 0, color.z, 0), a: SIMD4(0, 0, 0, color.w))
    }

    /// Black, with the color's luminance as its alpha (the color's own alpha doesn't count).
    static let luminanceToAlpha = _CAColorMatrix(r: .zero, g: .zero, b: .zero, a: SIMD4(0.2125, 0.7154, 0.0721, 0))
}

struct _FilterModifier: ViewModifier, _PrimitiveModifier {
    let filter: _FilterKind
    typealias Body = Never
    func makeNode() -> ViewNode { FilterNode() }
}

@MainActor final class FilterNode: EffectNode<_FilterModifier> {
    override func applyEffect(to view: _SwiftUIContainerView) {
        let filters = [modifier.filter.layerFilter(in: environment)]
        if view.layer._filters != filters { view.layer._filters = filters }
    }
}

/// `compositingGroup` and `drawingGroup`: the view is flattened before the effects outside it apply.
struct _GroupModifier: ViewModifier, _PrimitiveModifier {
    typealias Body = Never
    func makeNode() -> ViewNode { GroupNode() }
}

@MainActor final class GroupNode: EffectNode<_GroupModifier> {
    override func applyEffect(to view: _SwiftUIContainerView) {
        if !view.layer._isolatesGroup { view.layer._isolatesGroup = true }
    }
}

nonisolated extension View {
    private func filter(_ filter: _FilterKind) -> some View { modifier(_FilterModifier(filter: filter)) }

    /// Blurs the view, with a Gaussian whose standard deviation is `radius` points. The blur spreads past the view's
    /// frame, unless `opaque`: then it stays inside the frame, repeats the edge pixels there, and comes out opaque.
    public func blur(radius: CGFloat, opaque: Bool = false) -> some View { filter(.blur(radius: radius, opaque: opaque)) }

    /// Adds `amount` to each color component: 0 changes nothing, 1 makes the view white, negative values darken.
    public func brightness(_ amount: Double) -> some View { filter(.brightness(amount)) }

    /// Scales the colors' distance from middle gray by `amount`: 1 changes nothing, 0 is gray, negative values
    /// invert about gray.
    public func contrast(_ amount: Double) -> some View { filter(.contrast(amount)) }

    /// Scales the colors' saturation: 0 is gray, 1 changes nothing, larger values are more vivid.
    public func saturation(_ amount: Double) -> some View { filter(.saturation(amount)) }

    /// Takes `amount` of the color out: 0 changes nothing, 1 is gray.
    public func grayscale(_ amount: Double) -> some View { filter(.grayscale(amount)) }

    /// Turns the view's hues by `angle`.
    public func hueRotation(_ angle: Angle) -> some View { filter(.hueRotation(angle)) }

    /// Inverts each color component, keeping the alpha.
    public func colorInvert() -> some View { filter(.colorInvert) }

    /// Multiplies each color component, alpha too, by `color`'s.
    public func colorMultiply(_ color: Color) -> some View { filter(.colorMultiply(color)) }

    /// Black with the luminance of the view's colors as its alpha, as a mask wants.
    public func luminanceToAlpha() -> some View { filter(.luminanceToAlpha) }

    /// Flattens the view and what's inside it before the effects outside it apply: an `opacity` outside it fades the
    /// whole, so overlapping parts don't show through each other.
    public func compositingGroup() -> some View { modifier(_GroupModifier()) }

    /// Draws the view into an image before it's composited, as `compositingGroup` does. The color mode and
    /// `opaque` don't change the drawing here.
    public func drawingGroup(opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear) -> some View { modifier(_GroupModifier()) }
}
