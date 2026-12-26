// The built-in blend kernels' math, on premultiplied RGBA. The separable and non-separable modes follow the W3C
// Compositing and Blending formulas; the Porter-Duff and component modes are the usual ones.
import Foundation

enum BlendMode: String, CaseIterable {
    case componentAdd, componentMultiply, componentMin, componentMax
    case clear, source, destination, sourceOver, destinationOver, sourceIn, destinationIn, sourceOut, destinationOut
    case sourceAtop, destinationAtop, exclusiveOr
    case multiply, screen, overlay, darken, lighten, colorDodge, colorBurn, hardLight, softLight, difference, exclusion
    case hue, saturation, color, luminosity
    case subtract, divide, linearBurn, linearDodge, vividLight, linearLight, pinLight, hardMix, darkerColor, lighterColor

    /// `s` (the foreground) blended with `b` (the background), both premultiplied.
    func blend(_ s: SIMD4<Float>, _ b: SIMD4<Float>) -> SIMD4<Float> {
        let sa = s.w, ba = b.w
        switch self {
        case .componentAdd: return s + b
        case .componentMultiply: return s * b
        case .componentMin: return simd_min4(s, b)
        case .componentMax: return simd_max4(s, b)
        case .clear: return .zero
        case .source: return s
        case .destination: return b
        case .sourceOver: return s + b * (1 - sa)
        case .destinationOver: return b + s * (1 - ba)
        case .sourceIn: return s * ba
        case .destinationIn: return b * sa
        case .sourceOut: return s * (1 - ba)
        case .destinationOut: return b * (1 - sa)
        case .sourceAtop: return s * ba + b * (1 - sa)
        case .destinationAtop: return b * sa + s * (1 - ba)
        case .exclusiveOr: return s * (1 - ba) + b * (1 - sa)
        default: break
        }
        // The blend modes: the mixed color where both are present, each alone where only it is.
        let cs = sa > 0 ? SIMD3(s.x, s.y, s.z) / sa : .zero
        let cb = ba > 0 ? SIMD3(b.x, b.y, b.z) / ba : .zero
        let mixed = mix(cb, cs)
        let rgb = SIMD3(s.x, s.y, s.z) * (1 - ba) + SIMD3(b.x, b.y, b.z) * (1 - sa) + mixed * (sa * ba)
        return SIMD4(rgb, sa + ba * (1 - sa))
    }

    /// The blended color of unpremultiplied background `b` and source `s`.
    private func mix(_ b: SIMD3<Float>, _ s: SIMD3<Float>) -> SIMD3<Float> {
        func each(_ f: (Float, Float) -> Float) -> SIMD3<Float> { SIMD3(f(b.x, s.x), f(b.y, s.y), f(b.z, s.z)) }
        switch self {
        case .multiply: return b * s
        case .screen: return b + s - b * s
        case .overlay: return each { cb, cs in Self.hardLight(cs: cb, cb: cs) }
        case .darken: return simd_min3(b, s)
        case .lighten: return simd_max3(b, s)
        case .colorDodge: return each(Self.dodge)
        case .colorBurn: return each(Self.burn)
        case .hardLight: return each { cb, cs in Self.hardLight(cs: cs, cb: cb) }
        case .softLight: return each(Self.softLight)
        case .difference: return each { abs($0 - $1) }
        case .exclusion: return b + s - 2 * b * s
        case .subtract: return each { max(0, $0 - $1) }
        case .divide: return each { cb, cs in cs <= 0 ? (cb > 0 ? 1 : 0) : min(1, cb / cs) }
        case .linearBurn: return each { max(0, $0 + $1 - 1) }
        case .linearDodge: return each { min(1, $0 + $1) }
        case .linearLight: return each { cb, cs in max(0, min(1, cb + 2 * cs - 1)) }
        case .vividLight: return each(Self.vivid)
        case .pinLight: return each { cb, cs in cs <= 0.5 ? min(cb, 2 * cs) : max(cb, 2 * cs - 1) }
        case .hardMix: return each { cb, cs in Self.vivid(cb, cs) < 0.5 ? 0 : 1 }
        case .darkerColor: return Self.lum(s) < Self.lum(b) ? s : b
        case .lighterColor: return Self.lum(s) > Self.lum(b) ? s : b
        case .hue: return Self.setLum(Self.setSat(s, Self.sat(b)), Self.lum(b))
        case .saturation: return Self.setLum(Self.setSat(b, Self.sat(s)), Self.lum(b))
        case .color: return Self.setLum(s, Self.lum(b))
        case .luminosity: return Self.setLum(b, Self.lum(s))
        default: return s
        }
    }

    private static func hardLight(cs: Float, cb: Float) -> Float {
        cs <= 0.5 ? cb * 2 * cs : cb + (2 * cs - 1) - cb * (2 * cs - 1)
    }

    private static func dodge(_ cb: Float, _ cs: Float) -> Float {
        if cb <= 0 { return 0 }
        if cs >= 1 { return 1 }
        return min(1, cb / (1 - cs))
    }

    private static func burn(_ cb: Float, _ cs: Float) -> Float {
        if cb >= 1 { return 1 }
        if cs <= 0 { return 0 }
        return 1 - min(1, (1 - cb) / cs)
    }

    private static func vivid(_ cb: Float, _ cs: Float) -> Float {
        cs <= 0.5 ? burn(cb, 2 * cs) : dodge(cb, 2 * (cs - 0.5))
    }

    private static func softLight(_ cb: Float, _ cs: Float) -> Float {
        if cs <= 0.5 { return cb - (1 - 2 * cs) * cb * (1 - cb) }
        let d = cb <= 0.25 ? ((16 * cb - 12) * cb + 4) * cb : cb.squareRoot()
        return cb + (2 * cs - 1) * (d - cb)
    }

    private static func lum(_ c: SIMD3<Float>) -> Float { 0.3 * c.x + 0.59 * c.y + 0.11 * c.z }

    private static func clipColor(_ c: SIMD3<Float>) -> SIMD3<Float> {
        let l = lum(c), n = min(c.x, c.y, c.z), x = max(c.x, c.y, c.z)
        var out = c
        if n < 0, l - n != 0 { out = SIMD3(repeating: l) + (out - SIMD3(repeating: l)) * l / (l - n) }
        if x > 1, x - l != 0 { out = SIMD3(repeating: l) + (out - SIMD3(repeating: l)) * (1 - l) / (x - l) }
        return out
    }

    private static func setLum(_ c: SIMD3<Float>, _ l: Float) -> SIMD3<Float> {
        clipColor(c + SIMD3(repeating: l - lum(c)))
    }

    private static func sat(_ c: SIMD3<Float>) -> Float { max(c.x, c.y, c.z) - min(c.x, c.y, c.z) }

    private static func setSat(_ c: SIMD3<Float>, _ s: Float) -> SIMD3<Float> {
        let lo = min(c.x, c.y, c.z), hi = max(c.x, c.y, c.z)
        guard hi > lo else { return .zero }
        return (c - SIMD3(repeating: lo)) * s / (hi - lo)
    }
}

@inline(__always) private func simd_min4(_ a: SIMD4<Float>, _ b: SIMD4<Float>) -> SIMD4<Float> { a.replacing(with: b, where: b .< a) }
@inline(__always) private func simd_max4(_ a: SIMD4<Float>, _ b: SIMD4<Float>) -> SIMD4<Float> { a.replacing(with: b, where: b .> a) }
@inline(__always) private func simd_min3(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> { a.replacing(with: b, where: b .< a) }
@inline(__always) private func simd_max3(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> { a.replacing(with: b, where: b .> a) }

// MARK: Lab

/// CIE L*a*b* (D65 white) of an sRGB color, and back. L is 0...100; a and b are roughly -128...127.
enum LabColor {
    private static let white = SIMD3<Float>(0.95047, 1, 1.08883)

    // Double math: Android's C library has no Float overloads of pow.
    private static func power(_ v: Float, _ e: Double) -> Float { Float(pow(Double(v), e)) }
    private static func linear(_ v: Float) -> Float { v <= 0.04045 ? v / 12.92 : power((v + 0.055) / 1.055, 2.4) }
    private static func encoded(_ v: Float) -> Float { v <= 0.0031308 ? v * 12.92 : 1.055 * power(v, 1 / 2.4) - 0.055 }

    static func lab(fromRGB c: SIMD3<Float>) -> SIMD3<Float> {
        let r = linear(c.x), g = linear(c.y), b = linear(c.z)
        let x: Float = 0.4124564 * r + 0.3575761 * g + 0.1804375 * b
        let y: Float = 0.2126729 * r + 0.7151522 * g + 0.0721750 * b
        let z: Float = 0.0193339 * r + 0.1191920 * g + 0.9503041 * b
        let xyz = SIMD3<Float>(x, y, z) / white
        func f(_ t: Float) -> Float {
            let epsilon: Float = 216.0 / 24389, kappa: Float = 24389.0 / 27
            return t > epsilon ? power(t, 1.0 / 3) : (kappa * t + 16) / 116
        }
        let fx = f(xyz.x), fy = f(xyz.y), fz = f(xyz.z)
        return SIMD3(116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz))
    }

    static func rgb(fromLab lab: SIMD3<Float>) -> SIMD3<Float> {
        let fy = (lab.x + 16) / 116, fx = fy + lab.y / 500, fz = fy - lab.z / 200
        func inv(_ t: Float) -> Float {
            let cube = t * t * t, epsilon: Float = 216.0 / 24389
            return cube > epsilon ? cube : (116 * t - 16) * 27 / 24389
        }
        let xyz = SIMD3(inv(fx), inv(fy), inv(fz)) * white
        let r: Float = 3.2404542 * xyz.x - 1.5371385 * xyz.y - 0.4985314 * xyz.z
        let g: Float = -0.9692660 * xyz.x + 1.8760108 * xyz.y + 0.0415560 * xyz.z
        let b: Float = 0.0556434 * xyz.x - 0.2040259 * xyz.y + 1.0572252 * xyz.z
        return SIMD3(encoded(max(0, r)), encoded(max(0, g)), encoded(max(0, b)))
    }
}
