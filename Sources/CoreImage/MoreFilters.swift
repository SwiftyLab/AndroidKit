// The built-in filters beyond the basic ones in CIFilter.swift: color effects, generators, blurs and sharpening,
// compositing through the blend kernels, and mask blends. Each is a recipe the software renderer runs; the looks
// follow the usual formulas, so colors can differ slightly from iOS's.
import Foundation
import CoreGraphics

private typealias Color = SIMD4<Float>

/// Rec. 709 luminance of an unpremultiplied color.
@inline(__always) private func luminance(_ c: Color) -> Float { 0.2126 * c.x + 0.7152 * c.y + 0.0722 * c.z }

@inline(__always) private func rgb(_ c: Color, _ v: SIMD3<Float>) -> Color { Color(v.x, v.y, v.z, c.w) }

@inline(__always) private func mixed(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> { a + (b - a) * t }

private func smoothstep(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
    guard e1 != e0 else { return x < e0 ? 0 : 1 }
    let t = min(1, max(0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)
}

private func srgbToLinear(_ v: Float) -> Float { v <= 0.04045 ? v / 12.92 : Float(pow(Double((v + 0.055) / 1.055), 2.4)) }
private func linearToSRGB(_ v: Float) -> Float { v <= 0.0031308 ? v * 12.92 : 1.055 * Float(pow(Double(v), 1 / 2.4)) - 0.055 }

extension CIFilter {
    private func vector(_ key: String) -> CIVector? {
        switch values[key] {
        case let v as CIVector: return v
        case let p as CGPoint: return CIVector(cgPoint: p)
        default: return nil
        }
    }

    private func point(_ key: String, _ fallback: CGPoint) -> CGPoint { vector(key)?.cgPointValue ?? fallback }

    private func color(_ key: String, _ fallback: CIColor) -> CIColor { values[key] as? CIColor ?? fallback }

    private func simd(_ key: String, _ fallback: Color) -> Color {
        guard let v = vector(key) else { return fallback }
        return Color((0..<4).map { $0 < v.count ? Float(v.value(at: $0)) : fallback[$0] })
    }

    private func other(_ key: String) -> CIImage? { values[key] as? CIImage }

    private static func colorEffect(_ categories: [String] = [kCICategoryColorEffect], _ inputs: [String: Any] = [:],
                                    _ make: @escaping (CIFilter) -> (Color) -> Color) -> Definition {
        Definition(categories: categories, inputs: inputs) { f in
            guard let image = f.image else { return nil }
            return CIImage(recipe: .pointwise(image.recipe, make(f)))
        }
    }

    private static func generator(_ categories: [String], _ inputs: [String: Any],
                                  _ make: @escaping (CIFilter) -> (Double, Double) -> Color) -> Definition {
        Definition(categories: [kCICategoryGenerator] + categories, inputs: inputs) { f in CIImage(recipe: .generator(make(f))) }
    }

    /// A per-pixel operation on the input image and the source pixels within `reach`.
    private static func neighborhood(_ categories: [String], _ inputs: [String: Any], grows: Bool,
                                     reach: @escaping (CIFilter) -> Int,
                                     _ make: @escaping (CIFilter) -> (Plane, Int, Int) -> Color) -> Definition {
        Definition(categories: categories, inputs: inputs) { f in
            guard let image = f.image else { return nil }
            let r = max(0, reach(f)), op = make(f)
            return CIImage(recipe: .planeOperation(image.recipe, reach: r, grows: grows) { source in
                var out = Plane(rect: source.rect)
                for y in source.rect.y..<source.rect.maxY {
                    for x in source.rect.x..<source.rect.maxX { out.set(x, y, op(source, x, y)) }
                }
                return out
            })
        }
    }

    /// A blend kernel applied to the input image over the background image.
    private static func blend(_ mode: BlendMode, _ category: String) -> Definition {
        Definition(categories: [category], inputs: [:]) { f in
            guard let top = f.image else { return nil }
            guard let bottom = f.other(kCIInputBackgroundImageKey) else { return top }
            return CIImage(recipe: .blend(top.recipe, bottom.recipe, mode))
        }
    }

    /// The input image where the mask's weight is 1, the background where it's 0.
    private static func maskBlend(_ weight: @escaping (Color) -> Float) -> Definition {
        Definition(categories: [kCICategoryCompositeOperation], inputs: [:]) { f in
            guard let top = f.image else { return nil }
            let bottom = f.other(kCIInputBackgroundImageKey) ?? CIImage()
            guard let mask = f.other(kCIInputMaskImageKey) else { return top }
            return CIImage(recipe: .combine([top.recipe, bottom.recipe, mask.recipe], extent: nil) { c in
                let m = min(1, max(0, weight(c[2])))
                return c[1] + (c[0] - c[1]) * m
            })
        }
    }

    private static func disc(_ radius: Int) -> [(Int, Int)] {
        guard radius > 0 else { return [(0, 0)] }
        var offsets: [(Int, Int)] = []
        let limit = Double(radius) + 0.5
        for dy in -radius...radius {
            for dx in -radius...radius where Double(dx * dx + dy * dy).squareRoot() <= limit { offsets.append((dx, dy)) }
        }
        return offsets
    }

    private static func convolution(_ size: Int) -> Definition {
        var identity = [CGFloat](repeating: 0, count: size * size)
        identity[size * size / 2] = 1
        return Definition(categories: [kCICategoryStylize], inputs: [kCIInputWeightsKey: CIVector(_values: identity), kCIInputBiasKey: 0.0]) { f in
            guard let image = f.image else { return nil }
            let v = f.vector(kCIInputWeightsKey) ?? CIVector(_values: identity)
            let weights = (0..<(size * size)).map { Float($0 < v.count ? v.value(at: $0) : 0) }
            let bias = Float(f.number(kCIInputBiasKey)), half = size / 2
            return CIImage(recipe: .planeOperation(image.recipe, reach: half, grows: false) { source in
                var out = Plane(rect: source.rect)
                for y in source.rect.y..<source.rect.maxY {
                    for x in source.rect.x..<source.rect.maxX {
                        // The weights are given top row first; plane rows go up.
                        var sum = Color.zero
                        for j in 0..<size {
                            for i in 0..<size { sum += source.pixel(x + i - half, y + half - j) * weights[j * size + i] }
                        }
                        out.set(x, y, simd_clamp(sum + Color(repeating: bias), .zero, Color(repeating: 1)))
                    }
                }
                return out
            })
        }
    }

    private static func photoEffect(saturation: Float, contrast: Float, tint: SIMD3<Float>) -> Definition {
        colorEffect { _ in { c in
            let l = luminance(c)
            var v = SIMD3(repeating: l) + (SIMD3(c.x, c.y, c.z) - SIMD3(repeating: l)) * saturation
            v = (v - SIMD3(repeating: 0.5)) * contrast + SIMD3(repeating: 0.5)
            return rgb(c, v * tint)
        } }
    }

    static let moreDefinitions: [String: Definition] = {
        var d: [String: Definition] = [:]

        // MARK: Color effects and adjustments

        d["CISepiaTone"] = colorEffect([kCICategoryColorEffect], [kCIInputIntensityKey: 1.0]) { f in
            let t = Float(f.number(kCIInputIntensityKey))
            return { c in
                let sepia = SIMD3<Float>(0.393 * c.x + 0.769 * c.y + 0.189 * c.z, 0.349 * c.x + 0.686 * c.y + 0.168 * c.z,
                                         0.272 * c.x + 0.534 * c.y + 0.131 * c.z)
                return rgb(c, mixed(SIMD3(c.x, c.y, c.z), sepia, t))
            }
        }
        d["CIColorMonochrome"] = colorEffect([kCICategoryColorEffect],
                                             [kCIInputColorKey: CIColor(red: 0.6, green: 0.45, blue: 0.3), kCIInputIntensityKey: 1.0]) { f in
            let tint = f.color(kCIInputColorKey, CIColor(red: 0.6, green: 0.45, blue: 0.3)), t = Float(f.number(kCIInputIntensityKey))
            let target = SIMD3(Float(tint.red), Float(tint.green), Float(tint.blue))
            return { c in rgb(c, mixed(SIMD3(c.x, c.y, c.z), target * luminance(c), t)) }
        }
        d["CIFalseColor"] = colorEffect([kCICategoryColorEffect], [
            kCIInputColor0Key: CIColor(red: 0.3, green: 0, blue: 0), kCIInputColor1Key: CIColor(red: 1, green: 0.9, blue: 0.8),
        ]) { f in
            let a = f.color(kCIInputColor0Key, CIColor(red: 0.3, green: 0, blue: 0)), b = f.color(kCIInputColor1Key, CIColor(red: 1, green: 0.9, blue: 0.8))
            let c0 = SIMD3(Float(a.red), Float(a.green), Float(a.blue)), c1 = SIMD3(Float(b.red), Float(b.green), Float(b.blue))
            return { c in rgb(c, mixed(c0, c1, luminance(c))) }
        }
        d["CIHueAdjust"] = colorEffect([kCICategoryColorAdjustment], [kCIInputAngleKey: 0.0]) { f in
            // A rotation about the gray axis.
            let angle = f.number(kCIInputAngleKey), cosA = Float(cos(angle)), sinA = Float(sin(angle))
            let k = (1 - cosA) / 3, s = Float(1.0 / 3.0).squareRoot() * sinA
            let r = SIMD3(cosA + k, k - s, k + s), g = SIMD3(k + s, cosA + k, k - s), b = SIMD3(k - s, k + s, cosA + k)
            return { c in
                let v = SIMD3(c.x, c.y, c.z)
                return rgb(c, SIMD3((v * r).sum(), (v * g).sum(), (v * b).sum()))
            }
        }
        d["CIGammaAdjust"] = colorEffect([kCICategoryColorAdjustment], ["inputPower": 1.0]) { f in
            let p = Float(f.number("inputPower"))
            return { c in rgb(c, SIMD3(powf(max(0, c.x), p), powf(max(0, c.y), p), powf(max(0, c.z), p))) }
        }
        d["CIVibrance"] = colorEffect([kCICategoryColorAdjustment], [kCIInputAmountKey: 0.0]) { f in
            // Saturates muted colors more than saturated ones.
            let amount = Float(f.number(kCIInputAmountKey))
            return { c in
                let v = SIMD3(c.x, c.y, c.z), l = luminance(c), sat = v.max() - v.min()
                let k = 1 + amount * (1 - sat)
                return rgb(c, SIMD3(repeating: l) + (v - SIMD3(repeating: l)) * k)
            }
        }
        d["CIColorClamp"] = colorEffect([kCICategoryColorAdjustment], [
            "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0), "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1),
        ]) { f in
            let lo = f.simd("inputMinComponents", .zero), hi = f.simd("inputMaxComponents", Color(repeating: 1))
            return { c in simd_clamp(c, lo, hi) }
        }
        d["CIColorPolynomial"] = colorEffect([kCICategoryColorAdjustment], [
            "inputRedCoefficients": CIVector(x: 0, y: 1, z: 0, w: 0), "inputGreenCoefficients": CIVector(x: 0, y: 1, z: 0, w: 0),
            "inputBlueCoefficients": CIVector(x: 0, y: 1, z: 0, w: 0), "inputAlphaCoefficients": CIVector(x: 0, y: 1, z: 0, w: 0),
        ]) { f in
            let identity = Color(0, 1, 0, 0)
            let k = ["inputRedCoefficients", "inputGreenCoefficients", "inputBlueCoefficients", "inputAlphaCoefficients"].map { f.simd($0, identity) }
            func poly(_ x: Float, _ a: Color) -> Float { a.x + x * (a.y + x * (a.z + x * a.w)) }
            return { c in Color(poly(c.x, k[0]), poly(c.y, k[1]), poly(c.z, k[2]), poly(c.w, k[3])) }
        }
        d["CIColorPosterize"] = colorEffect([kCICategoryColorEffect], ["inputLevels": 6.0]) { f in
            let levels = Float(max(2, f.number("inputLevels")))
            return { c in
                let v = SIMD3(c.x, c.y, c.z) * (levels - 1)
                return rgb(c, SIMD3(v.x.rounded(), v.y.rounded(), v.z.rounded()) / (levels - 1))
            }
        }
        d["CIColorThreshold"] = colorEffect([kCICategoryColorAdjustment], [kCIInputThresholdKey: 0.5]) { f in
            let t = Float(f.number(kCIInputThresholdKey))
            return { c in rgb(c, SIMD3(c.x > t ? 1 : 0, c.y > t ? 1 : 0, c.z > t ? 1 : 0)) }
        }
        d["CIColorThresholdOtsu"] = Definition(categories: [kCICategoryColorAdjustment], inputs: [:]) { f in
            guard let image = f.image else { return nil }
            let t = Float(CIFilter.otsuThreshold(image))
            return CIImage(recipe: .pointwise(image.recipe) { c in rgb(c, SIMD3(c.x > t ? 1 : 0, c.y > t ? 1 : 0, c.z > t ? 1 : 0)) })
        }
        d["CIMaskToAlpha"] = colorEffect { _ in { c in Color(1, 1, 1, luminance(c) * c.w) } }
        d["CIMaximumComponent"] = colorEffect { _ in { c in rgb(c, SIMD3(repeating: max(c.x, c.y, c.z))) } }
        d["CIMinimumComponent"] = colorEffect { _ in { c in rgb(c, SIMD3(repeating: min(c.x, c.y, c.z))) } }
        d["CILinearToSRGBToneCurve"] = colorEffect([kCICategoryColorAdjustment]) { _ in { c in
            rgb(c, SIMD3(linearToSRGB(c.x), linearToSRGB(c.y), linearToSRGB(c.z)))
        } }
        d["CISRGBToneCurveToLinear"] = colorEffect([kCICategoryColorAdjustment]) { _ in { c in
            rgb(c, SIMD3(srgbToLinear(c.x), srgbToLinear(c.y), srgbToLinear(c.z)))
        } }
        d["CIWhitePointAdjust"] = colorEffect([kCICategoryColorAdjustment], [kCIInputColorKey: CIColor.white]) { f in
            let w = f.color(kCIInputColorKey, .white)
            let k = SIMD3(Float(w.red), Float(w.green), Float(w.blue))
            return { c in rgb(c, SIMD3(c.x, c.y, c.z) * k) }
        }
        let tonePoints: [(String, CGPoint)] = (0..<5).map { ("inputPoint\($0)", CGPoint(x: CGFloat($0) / 4, y: CGFloat($0) / 4)) }
        d["CIToneCurve"] = colorEffect([kCICategoryColorAdjustment],
                                       Dictionary(uniqueKeysWithValues: tonePoints.map { ($0.0, CIVector(cgPoint: $0.1) as Any) })) { f in
            // Straight lines between the points, sorted by x.
            let points = tonePoints.map { f.point($0.0, $0.1) }.sorted { $0.x < $1.x }.map { (Float($0.x), Float($0.y)) }
            func curve(_ x: Float) -> Float {
                if x <= points[0].0 { return points[0].1 }
                for i in 1..<points.count where x <= points[i].0 {
                    let (x0, y0) = points[i - 1], (x1, y1) = points[i]
                    return x1 > x0 ? y0 + (y1 - y0) * (x - x0) / (x1 - x0) : y1
                }
                return points[points.count - 1].1
            }
            return { c in rgb(c, SIMD3(curve(c.x), curve(c.y), curve(c.z))) }
        }
        d["CIColorCube"] = colorCube()
        d["CIColorCubeWithColorSpace"] = colorCube()
        d["CIPhotoEffectNoir"] = photoEffect(saturation: 0, contrast: 1.3, tint: SIMD3(repeating: 1))
        d["CIPhotoEffectTonal"] = photoEffect(saturation: 0, contrast: 1.1, tint: SIMD3(repeating: 1))
        d["CIPhotoEffectFade"] = photoEffect(saturation: 0.7, contrast: 0.8, tint: SIMD3(1, 0.98, 0.95))
        d["CIPhotoEffectChrome"] = photoEffect(saturation: 1.25, contrast: 1.1, tint: SIMD3(repeating: 1))
        d["CIPhotoEffectInstant"] = photoEffect(saturation: 0.85, contrast: 0.95, tint: SIMD3(1.05, 1, 0.9))
        d["CIPhotoEffectProcess"] = photoEffect(saturation: 0.9, contrast: 1.1, tint: SIMD3(0.95, 1, 1.05))
        d["CIPhotoEffectTransfer"] = photoEffect(saturation: 0.9, contrast: 1, tint: SIMD3(1.08, 1, 0.88))

        // MARK: Generators

        let white = CIColor.white, black = CIColor.black
        d["CILinearGradient"] = generator([kCICategoryGradient], [
            kCIInputPoint0Key: CIVector(x: 0, y: 0), kCIInputPoint1Key: CIVector(x: 200, y: 200),
            kCIInputColor0Key: white, kCIInputColor1Key: black,
        ]) { f in gradient(f, smooth: false) }
        d["CISmoothLinearGradient"] = generator([kCICategoryGradient], [
            kCIInputPoint0Key: CIVector(x: 0, y: 0), kCIInputPoint1Key: CIVector(x: 200, y: 200),
            kCIInputColor0Key: white, kCIInputColor1Key: black,
        ]) { f in gradient(f, smooth: true) }
        d["CIRadialGradient"] = generator([kCICategoryGradient], [
            kCIInputCenterKey: CIVector(x: 150, y: 150), kCIInputRadius0Key: 5.0, kCIInputRadius1Key: 100.0,
            kCIInputColor0Key: white, kCIInputColor1Key: black,
        ]) { f in
            let c = f.point(kCIInputCenterKey, CGPoint(x: 150, y: 150))
            let r0 = f.number(kCIInputRadius0Key), r1 = f.number(kCIInputRadius1Key)
            let a = f.color(kCIInputColor0Key, .white).premultiplied, b = f.color(kCIInputColor1Key, .black).premultiplied
            return { x, y in
                let d = hypot(x - Double(c.x), y - Double(c.y))
                let t = r1 == r0 ? (d < r0 ? 0 : 1) : min(1, max(0, (d - r0) / (r1 - r0)))
                return a + (b - a) * Float(t)
            }
        }
        d["CICheckerboardGenerator"] = generator([kCICategoryTileEffect], [
            kCIInputCenterKey: CIVector(x: 150, y: 150), kCIInputColor0Key: white, kCIInputColor1Key: black,
            kCIInputWidthKey: 80.0, kCIInputSharpnessKey: 1.0,
        ]) { f in
            let c = f.point(kCIInputCenterKey, CGPoint(x: 150, y: 150)), w = max(1e-6, f.number(kCIInputWidthKey))
            let a = f.color(kCIInputColor0Key, .white).premultiplied, b = f.color(kCIInputColor1Key, .black).premultiplied
            return { x, y in
                let i = Int(((x - Double(c.x)) / w).rounded(.down)) + Int(((y - Double(c.y)) / w).rounded(.down))
                return i & 1 == 0 ? a : b
            }
        }
        d["CIStripesGenerator"] = generator([kCICategoryTileEffect], [
            kCIInputCenterKey: CIVector(x: 150, y: 150), kCIInputColor0Key: white, kCIInputColor1Key: black,
            kCIInputWidthKey: 80.0, kCIInputSharpnessKey: 1.0,
        ]) { f in
            let c = f.point(kCIInputCenterKey, CGPoint(x: 150, y: 150)), w = max(1e-6, f.number(kCIInputWidthKey))
            let a = f.color(kCIInputColor0Key, .white).premultiplied, b = f.color(kCIInputColor1Key, .black).premultiplied
            return { x, _ in Int(((x - Double(c.x)) / w).rounded(.down)) & 1 == 0 ? a : b }
        }
        d["CIRandomGenerator"] = generator([], [:]) { _ in
            { x, y in
                // A hash of the pixel, the same every render.
                var h = UInt64(bitPattern: Int64(Int(x.rounded(.down)))) &* 0x9E37_79B9_7F4A_7C15
                h ^= UInt64(bitPattern: Int64(Int(y.rounded(.down)))) &* 0xC2B2_AE3D_27D4_EB4F
                var out = Color.zero
                for k in 0..<4 {
                    h ^= h >> 31; h = h &* 0xBF58_476D_1CE4_E5B9; h ^= h >> 27
                    out[k] = Float(h >> 40) / Float(1 << 24)
                }
                return Color(out.x * out.w, out.y * out.w, out.z * out.w, out.w)
            }
        }

        // MARK: Blurs, sharpening and neighborhoods

        d["CIBoxBlur"] = Definition(categories: [kCICategoryBlur], inputs: [kCIInputRadiusKey: 10.0]) { f in
            guard let image = f.image else { return nil }
            let radius = max(0, Int(f.number(kCIInputRadiusKey).rounded()))
            guard radius > 0 else { return image }
            return CIImage(recipe: .planeOperation(image.recipe, reach: radius, grows: true) { p in
                Recipe.box(Recipe.box(p, radius: radius, horizontal: true), radius: radius, horizontal: false)
            })
        }
        d["CIDiscBlur"] = neighborhood([kCICategoryBlur], [kCIInputRadiusKey: 8.0], grows: true,
                                       reach: { Int($0.number(kCIInputRadiusKey).rounded()) }) { f in
            let offsets = disc(max(0, Int(f.number(kCIInputRadiusKey).rounded()))), scale = 1 / Float(offsets.count)
            return { p, x, y in offsets.reduce(Color.zero) { $0 + p.pixel(x + $1.0, y + $1.1) } * scale }
        }
        d["CIMorphologyMaximum"] = neighborhood([kCICategoryBlur], [kCIInputRadiusKey: 0.0], grows: true,
                                                reach: { Int($0.number(kCIInputRadiusKey).rounded()) }) { f in
            let offsets = disc(max(0, Int(f.number(kCIInputRadiusKey).rounded())))
            return { p, x, y in offsets.reduce(Color.zero) { pointwiseMax($0, p.pixel(x + $1.0, y + $1.1)) } }
        }
        d["CIMorphologyMinimum"] = neighborhood([kCICategoryBlur], [kCIInputRadiusKey: 0.0], grows: false,
                                                reach: { Int($0.number(kCIInputRadiusKey).rounded()) }) { f in
            let offsets = disc(max(0, Int(f.number(kCIInputRadiusKey).rounded())))
            return { p, x, y in offsets.reduce(Color(repeating: .infinity)) { pointwiseMin($0, p.pixel(x + $1.0, y + $1.1)) } }
        }
        d["CIMedianFilter"] = neighborhood([kCICategoryBlur], [:], grows: false, reach: { _ in 1 }) { _ in
            { p, x, y in
                var samples: [Color] = []
                samples.reserveCapacity(9)
                for dy in -1...1 { for dx in -1...1 { samples.append(p.pixel(x + dx, y + dy)) } }
                var out = Color.zero
                for k in 0..<4 { out[k] = samples.map { $0[k] }.sorted()[4] }
                return out
            }
        }
        d["CIPixellate"] = neighborhood([kCICategoryStylize], [kCIInputCenterKey: CIVector(x: 150, y: 150), kCIInputScaleKey: 8.0], grows: false,
                                        reach: { Int(max(1, $0.number(kCIInputScaleKey)).rounded(.up)) }) { f in
            let c = f.point(kCIInputCenterKey, CGPoint(x: 150, y: 150)), s = max(1, f.number(kCIInputScaleKey))
            return { p, x, y in
                // Every pixel of a cell takes the color at the cell's center.
                let cx = ((Double(x) + 0.5 - Double(c.x)) / s).rounded(.down), cy = ((Double(y) + 0.5 - Double(c.y)) / s).rounded(.down)
                let mx = Double(c.x) + (cx + 0.5) * s, my = Double(c.y) + (cy + 0.5) * s
                return p.pixel(Int(mx.rounded(.down)), Int(my.rounded(.down)))
            }
        }
        d["CIUnsharpMask"] = Definition(categories: [kCICategorySharpen], inputs: [kCIInputRadiusKey: 2.5, kCIInputIntensityKey: 0.5]) { f in
            guard let image = f.image else { return nil }
            let k = Float(f.number(kCIInputIntensityKey))
            return CIImage(recipe: .combine([image.recipe, .blur(image.recipe, sigma: f.number(kCIInputRadiusKey))], extent: image.extent) { c in
                let o = c[0] + (c[0] - c[1]) * k
                return simd_clamp(o, .zero, Color(repeating: c[0].w))
            })
        }
        d["CISharpenLuminance"] = Definition(categories: [kCICategorySharpen], inputs: [kCIInputSharpnessKey: 0.4, kCIInputRadiusKey: 1.69]) { f in
            guard let image = f.image else { return nil }
            let k = Float(f.number(kCIInputSharpnessKey))
            return CIImage(recipe: .combine([image.recipe, .blur(image.recipe, sigma: f.number(kCIInputRadiusKey))], extent: image.extent) { c in
                // Only the luminance is sharpened, so colors don't fringe.
                let delta = (luminance(c[0]) - luminance(c[1])) * k
                let o = c[0] + Color(delta, delta, delta, 0)
                return simd_clamp(o, .zero, Color(repeating: c[0].w))
            })
        }
        d["CIConvolution3X3"] = convolution(3)
        d["CIConvolution5X5"] = convolution(5)
        d["CIConvolution7X7"] = convolution(7)
        d["CIVignette"] = Definition(categories: [kCICategoryColorEffect], inputs: [kCIInputRadiusKey: 1.0, kCIInputIntensityKey: 0.0]) { f in
            guard let image = f.image else { return nil }
            let e = image.extent
            guard !e.isInfinite, !e.isNull else { return image }
            let radius = max(1e-6, f.number(kCIInputRadiusKey)), intensity = f.number(kCIInputIntensityKey)
            let cx = Double(e.midX), cy = Double(e.midY), half = max(1e-6, hypot(Double(e.width), Double(e.height)) / 2)
            let falloff = Recipe.generator { x, y in
                let d = hypot(x - cx, y - cy) / half / radius
                return Color(repeating: Float(max(0, 1 - intensity * d * d)))
            }
            return CIImage(recipe: .combine([image.recipe, falloff], extent: e) { c in
                Color(c[0].x * c[1].x, c[0].y * c[1].x, c[0].z * c[1].x, c[0].w)
            })
        }
        d["CIVignetteEffect"] = Definition(categories: [kCICategoryColorEffect], inputs: [
            kCIInputCenterKey: CIVector(x: 150, y: 150), kCIInputRadiusKey: 150.0, kCIInputIntensityKey: 1.0, "inputFalloff": 0.5,
        ]) { f in
            guard let image = f.image else { return nil }
            let c = f.point(kCIInputCenterKey, CGPoint(x: 150, y: 150)), radius = f.number(kCIInputRadiusKey)
            let intensity = f.number(kCIInputIntensityKey), falloff = min(1, max(0, f.number("inputFalloff")))
            let darken = Recipe.generator { x, y in
                let d = hypot(x - Double(c.x), y - Double(c.y))
                let t = smoothstep(radius * (1 - falloff), radius * (1 + falloff), d)
                return Color(repeating: Float(max(0, 1 - intensity * t)))
            }
            return CIImage(recipe: .combine([image.recipe, darken], extent: image.extent) { c in
                Color(c[0].x * c[1].x, c[0].y * c[1].x, c[0].z * c[1].x, c[0].w)
            })
        }

        // MARK: Compositing

        d["CIAdditionCompositing"] = blend(.componentAdd, kCICategoryCompositeOperation)
        d["CIMultiplyCompositing"] = blend(.componentMultiply, kCICategoryCompositeOperation)
        d["CIMinimumCompositing"] = blend(.componentMin, kCICategoryCompositeOperation)
        d["CIMaximumCompositing"] = blend(.componentMax, kCICategoryCompositeOperation)
        d["CISourceAtopCompositing"] = blend(.sourceAtop, kCICategoryCompositeOperation)
        d["CISourceInCompositing"] = blend(.sourceIn, kCICategoryCompositeOperation)
        d["CISourceOutCompositing"] = blend(.sourceOut, kCICategoryCompositeOperation)
        let modes: [BlendMode] = [.multiply, .screen, .overlay, .darken, .lighten, .colorDodge, .colorBurn, .hardLight, .softLight,
                                  .difference, .exclusion, .hue, .saturation, .color, .luminosity, .subtract, .divide, .linearBurn,
                                  .linearDodge, .vividLight, .linearLight, .pinLight, .hardMix, .darkerColor, .lighterColor]
        for mode in modes {
            let name = mode.rawValue.prefix(1).uppercased() + mode.rawValue.dropFirst()
            d["CI\(name)BlendMode"] = blend(mode, kCICategoryCompositeOperation)
        }
        d["CIBlendWithMask"] = maskBlend { c in c.w > 0 ? luminance(c) : 0 }
        d["CIBlendWithAlphaMask"] = maskBlend { $0.w }
        d["CIBlendWithRedMask"] = maskBlend { $0.x }
        d["CIBlendWithBlueMask"] = maskBlend { $0.z }
        d["CIDissolveTransition"] = Definition(categories: [kCICategoryTransition], inputs: [kCIInputTimeKey: 0.0]) { f in
            guard let image = f.image else { return nil }
            let target = f.other(kCIInputTargetImageKey) ?? CIImage()
            let t = Float(min(1, max(0, f.number(kCIInputTimeKey))))
            return CIImage(recipe: .combine([image.recipe, target.recipe], extent: nil) { c in c[0] + (c[1] - c[0]) * t })
        }
        d["CIColorAbsoluteDifference"] = Definition(categories: [kCICategoryColorAdjustment], inputs: [:]) { f in
            guard let image = f.image else { return nil }
            guard let second = f.other("inputImage2") else { return image }
            return CIImage(recipe: .combine([image.recipe, second.recipe], extent: nil) { c in
                let d = pointwiseMax(c[0] - c[1], c[1] - c[0])
                return Color(min(d.x, 1), min(d.y, 1), min(d.z, 1), max(c[0].w, c[1].w))
            })
        }
        return d
    }()

    private static func gradient(_ f: CIFilter, smooth: Bool) -> (Double, Double) -> Color {
        let p0 = f.point(kCIInputPoint0Key, .zero), p1 = f.point(kCIInputPoint1Key, CGPoint(x: 200, y: 200))
        let a = f.color(kCIInputColor0Key, .white).premultiplied, b = f.color(kCIInputColor1Key, .black).premultiplied
        let dx = Double(p1.x - p0.x), dy = Double(p1.y - p0.y), length2 = dx * dx + dy * dy
        return { x, y in
            var t = length2 > 0 ? ((x - Double(p0.x)) * dx + (y - Double(p0.y)) * dy) / length2 : 0
            t = min(1, max(0, t))
            if smooth { t = smoothstep(0, 1, t) }
            return a + (b - a) * Float(t)
        }
    }

    /// A 3D lookup table of RGBA float32 colors (red varying fastest), trilinearly interpolated.
    private static func colorCube() -> Definition {
        Definition(categories: [kCICategoryColorEffect], inputs: ["inputCubeDimension": 2.0, "inputExtrapolate": false]) { f in
            guard let image = f.image else { return nil }
            let n = Int(f.number("inputCubeDimension"))
            let data: Data
            switch f.values["inputCubeData"] {
            case let value as Data: data = value
            case let value as NSData: data = value as Data
            default: return image
            }
            guard n >= 2, n <= 128, data.count >= n * n * n * 16 else { return image }
            let table: [Float] = data.withUnsafeBytes { raw in (0..<(n * n * n * 4)).map { raw.loadUnaligned(fromByteOffset: $0 * 4, as: Float.self) } }
            func entry(_ r: Int, _ g: Int, _ b: Int) -> Color {
                let i = ((b * n + g) * n + r) * 4
                return Color(table[i], table[i + 1], table[i + 2], table[i + 3])
            }
            return CIImage(recipe: .pointwise(image.recipe) { c in
                let scaled = simd_clamp(SIMD3(c.x, c.y, c.z), .zero, SIMD3(repeating: 1)) * Float(n - 1)
                let i0 = SIMD3<Int>(Int(scaled.x), Int(scaled.y), Int(scaled.z))
                let i1 = SIMD3<Int>(min(i0.x + 1, n - 1), min(i0.y + 1, n - 1), min(i0.z + 1, n - 1))
                let t = scaled - SIMD3(Float(i0.x), Float(i0.y), Float(i0.z))
                func lerp(_ a: Color, _ b: Color, _ t: Float) -> Color { a + (b - a) * t }
                let c00 = lerp(entry(i0.x, i0.y, i0.z), entry(i1.x, i0.y, i0.z), t.x)
                let c10 = lerp(entry(i0.x, i1.y, i0.z), entry(i1.x, i1.y, i0.z), t.x)
                let c01 = lerp(entry(i0.x, i0.y, i1.z), entry(i1.x, i0.y, i1.z), t.x)
                let c11 = lerp(entry(i0.x, i1.y, i1.z), entry(i1.x, i1.y, i1.z), t.x)
                let v = lerp(lerp(c00, c10, t.y), lerp(c01, c11, t.y), t.z)
                // The table's colors are premultiplied: back to unpremultiplied, with the input's alpha applied.
                let alpha = v.w * c.w
                return v.w > 0 ? Color(v.x / v.w, v.y / v.w, v.z / v.w, alpha) : .zero
            })
        }
    }

    /// The luminance threshold that best splits the image's histogram in two (Otsu's method).
    private static func otsuThreshold(_ image: CIImage) -> Double {
        let e = image.extent
        guard !e.isNull, !e.isInfinite, let rect = PixelRect(covering: e), !rect.isEmpty else { return 0.5 }
        let plane = image.recipe.render(rect)
        var histogram = [Double](repeating: 0, count: 256)
        for i in stride(from: 0, to: plane.data.count, by: 4) where plane.data[i + 3] > 0 {
            let a = plane.data[i + 3]
            let l = luminance(Color(plane.data[i] / a, plane.data[i + 1] / a, plane.data[i + 2] / a, a))
            histogram[min(255, max(0, Int(l * 255)))] += 1
        }
        let total = histogram.reduce(0, +)
        guard total > 0 else { return 0.5 }
        let sum = histogram.enumerated().reduce(0) { $0 + Double($1.offset) * $1.element }
        var weightBelow = 0.0, sumBelow = 0.0, best = 0.0, threshold = 127
        for t in 0..<256 {
            weightBelow += histogram[t]
            guard weightBelow > 0, weightBelow < total else { continue }
            sumBelow += Double(t) * histogram[t]
            let meanBelow = sumBelow / weightBelow, meanAbove = (sum - sumBelow) / (total - weightBelow)
            let between = weightBelow * (total - weightBelow) * (meanBelow - meanAbove) * (meanBelow - meanAbove)
            if between > best { best = between; threshold = t }
        }
        return (Double(threshold) + 0.5) / 255
    }

    static let moreDescriptions: [String: String] = {
        var d: [String: String] = [
            "CISepiaTone": "Tints the image brown, like an old photograph.",
            "CIColorMonochrome": "Remaps the image to shades of one color.",
            "CIFalseColor": "Maps luminance to a blend between two colors.",
            "CIHueAdjust": "Rotates the hues by an angle in radians.",
            "CIGammaAdjust": "Raises each color component to a power.",
            "CIVibrance": "Saturates muted colors more than vivid ones.",
            "CIColorClamp": "Limits each component to a range.",
            "CIColorPolynomial": "Maps each component through a cubic polynomial.",
            "CIColorPosterize": "Reduces each component to a number of levels.",
            "CIColorThreshold": "Sets each color component to 0 or 1 at a threshold.",
            "CIColorThresholdOtsu": "Sets each color component to 0 or 1 at a threshold picked from the image's histogram.",
            "CIMaskToAlpha": "Makes a white image whose alpha is the input's luminance.",
            "CIMaximumComponent": "Makes a gray image from each pixel's largest component.",
            "CIMinimumComponent": "Makes a gray image from each pixel's smallest component.",
            "CILinearToSRGBToneCurve": "Converts linear colors to the sRGB curve.",
            "CISRGBToneCurveToLinear": "Converts sRGB colors to linear.",
            "CIWhitePointAdjust": "Multiplies the colors by a white point color.",
            "CIToneCurve": "Maps each component through a curve of five points.",
            "CIColorCube": "Maps colors through a 3D lookup table.",
            "CIColorCubeWithColorSpace": "Maps colors through a 3D lookup table.",
            "CILinearGradient": "Makes a gradient between two colors along a line.",
            "CISmoothLinearGradient": "Makes an eased gradient between two colors along a line.",
            "CIRadialGradient": "Makes a gradient between two colors between two circles.",
            "CICheckerboardGenerator": "Makes a checkerboard of two colors.",
            "CIStripesGenerator": "Makes vertical stripes of two colors.",
            "CIRandomGenerator": "Makes an image of random noise in every channel.",
            "CIBoxBlur": "Blurs the image by averaging a square around each pixel.",
            "CIDiscBlur": "Blurs the image by averaging a disc around each pixel.",
            "CIMorphologyMaximum": "Takes each component's largest value within a radius.",
            "CIMorphologyMinimum": "Takes each component's smallest value within a radius.",
            "CIMedianFilter": "Takes each component's median over a 3 by 3 neighborhood.",
            "CIPixellate": "Turns the image into square cells of one color.",
            "CIUnsharpMask": "Sharpens edges by adding back the difference from a blurred copy.",
            "CISharpenLuminance": "Sharpens the luminance only.",
            "CIConvolution3X3": "Convolves the image with a 3 by 3 kernel.",
            "CIConvolution5X5": "Convolves the image with a 5 by 5 kernel.",
            "CIConvolution7X7": "Convolves the image with a 7 by 7 kernel.",
            "CIVignette": "Darkens the image toward its corners.",
            "CIVignetteEffect": "Darkens the image outside a circle.",
            "CIAdditionCompositing": "Adds the image to the background.",
            "CIMultiplyCompositing": "Multiplies the image with the background.",
            "CIMinimumCompositing": "Takes the smaller of each component of the image and the background.",
            "CIMaximumCompositing": "Takes the larger of each component of the image and the background.",
            "CISourceAtopCompositing": "Places the image over the background where the background is.",
            "CISourceInCompositing": "Keeps the image where the background is.",
            "CISourceOutCompositing": "Keeps the image where the background isn't.",
            "CIBlendWithMask": "Blends the image and the background by the mask's luminance.",
            "CIBlendWithAlphaMask": "Blends the image and the background by the mask's alpha.",
            "CIBlendWithRedMask": "Blends the image and the background by the mask's red component.",
            "CIBlendWithBlueMask": "Blends the image and the background by the mask's blue component.",
            "CIDissolveTransition": "Fades from the image to the target image over time.",
            "CIColorAbsoluteDifference": "Takes the absolute difference of two images.",
            "CIPhotoEffectNoir": "Turns the image black and white with strong contrast.",
            "CIPhotoEffectTonal": "Turns the image black and white with gentle contrast.",
            "CIPhotoEffectFade": "Fades the colors and the contrast.",
            "CIPhotoEffectChrome": "Strengthens the colors and the contrast.",
            "CIPhotoEffectInstant": "Warms and softens the colors, like an instant photo.",
            "CIPhotoEffectProcess": "Cools the colors and adds contrast.",
            "CIPhotoEffectTransfer": "Warms the colors, like an old print.",
        ]
        for key in moreDefinitions.keys where key.hasSuffix("BlendMode") {
            d[key] = "Blends the image with the background in the \(words(String(key.dropFirst(2).dropLast("BlendMode".count))).lowercased()) mode."
        }
        return d
    }()
}
