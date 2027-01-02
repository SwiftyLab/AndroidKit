import Rasterizer

/// Shape math shared with the Vulkan shaders (`Shaders/quad.frag`); keep the two in step.
public enum SDF {
    /// Signed distance from `p` to a rounded rectangle centered at the origin with half-size `half` and
    /// radii (top-left, top-right, bottom-right, bottom-left), y pointing down.
    @inline(__always)
    public static func roundedRect(_ p: SIMD2<Float>, half: SIMD2<Float>, radii: SIMD4<Float>) -> Float {
        var r = p.x < 0 ? (p.y < 0 ? radii.x : radii.w) : (p.y < 0 ? radii.y : radii.z)
        r = min(r, min(half.x, half.y))
        let q = SIMD2(abs(p.x), abs(p.y)) - half + SIMD2(repeating: r)
        let outside = SIMD2(max(q.x, 0), max(q.y, 0))
        return min(max(q.x, q.y), 0) + (outside.x * outside.x + outside.y * outside.y).squareRoot() - r
    }

    /// Coverage of a Gaussian-blurred edge at signed distance `d`: `0.5 - 0.5 erf(d / (σ√2))`.
    @inline(__always)
    public static func blurredCoverage(_ d: Float, sigma: Float) -> Float {
        0.5 - 0.5 * erf(d / (sigma * 1.41421356))
    }

    /// Abramowitz and Stegun 7.1.26, |error| < 1.5e-7, without Foundation.
    @inline(__always)
    public static func erf(_ x: Float) -> Float {
        let t = 1 / (1 + 0.3275911 * abs(x))
        let poly = t * (0.254829592 + t * (-0.284496736 + t * (1.421413741 + t * (-1.453152027 + t * 1.061405429))))
        let y = 1 - poly * exp(-x * x)
        return x < 0 ? -y : y
    }

    /// e^x for the shadow falloff, accurate to about 1e-6 over the range it's used in.
    @inline(__always)
    public static func exp(_ x: Float) -> Float {
        guard x > -30 else { return 0 }
        // e^x = 2^(x log2 e), split into an integer power of two and a polynomial for the fraction.
        let y = x * 1.442695041
        let i = y.rounded(.down)
        let f = y - i
        let p = 1 + f * (0.6931472 + f * (0.2402265 + f * (0.0555041 + f * (0.0096181 + f * 0.0013334))))
        return p * Float(sign: .plus, exponent: Int(i), significand: 1)
    }
}

/// Draws a draw list into a bitmap on the CPU: for host tests, and on devices without Vulkan, where
/// the platform copies the result into the window's buffer.
public struct SoftwareRenderer {
    /// Whether rows skip the shape math in their interior runs (see `draw`); off only in tests, which check
    /// that the results are the same.
    var usesSpans = true

    public init() {}

    public func render(_ items: [DrawItem], into bitmap: inout Bitmap, clear: Color = .clear) {
        // An opaque first item that covers every pixel (a full-screen background) leaves nothing of the clear.
        if items.first.map({ Self.coversOpaquely($0, bitmap) }) != true {
            let c = clear
            let r = UInt8(max(0, min(255, c.r * 255 + 0.5))), g = UInt8(max(0, min(255, c.g * 255 + 0.5)))
            let b = UInt8(max(0, min(255, c.b * 255 + 0.5))), a = UInt8(max(0, min(255, c.a * 255 + 0.5)))
            // One 32-bit store a pixel, in the bytes' memory order.
            let pixel = [r, g, b, a].withUnsafeBytes { $0.load(as: UInt32.self) }
            bitmap.pixels.withUnsafeMutableBytes { bytes in
                bytes.bindMemory(to: UInt32.self).update(repeating: pixel)
            }
        }
        for item in items {
            if case .backdrop(let sigma, let saturation) = item.fill {
                drawBackdrop(item, sigma: sigma, saturation: saturation, into: &bitmap)
            } else if case .group(let group) = item.fill {
                drawGroup(item, group, into: &bitmap)
            } else if !item.transform.isAffine2D {
                drawProjective(item, into: &bitmap)
            } else {
                draw(item, into: &bitmap)
            }
        }
    }

    /// Whether `item` sets every pixel of `bitmap` to an opaque color whatever was there: a solid,
    /// square-cornered, unclipped rect whose pixel centers are all at least half a pixel inside it.
    static func coversOpaquely(_ item: DrawItem, _ bitmap: Bitmap) -> Bool {
        guard case .color = item.fill, item.color.a >= 1, item.borderWidth == 0, item.radii == .zero, item.clip == nil,
              let inv = item.transform.inverseAffine2D(), inv.b == 0, inv.c == 0 else { return false }
        let box = item.transform.bounds(of: item.rect)
        return box.x <= 0 && box.y <= 0 && box.z >= Float(bitmap.width) && box.w >= Float(bitmap.height)
    }

    private func draw(_ item: DrawItem, into bitmap: inout Bitmap) {
        guard let inv = item.transform.inverseAffine2D() else { return }
        var box = item.transform.bounds(of: item.coveredRect)
        if let clip = item.clip {
            box = SIMD4(max(box.x, clip.rect.x), max(box.y, clip.rect.y), min(box.z, clip.rect.z), min(box.w, clip.rect.w))
        }
        let x0 = max(0, Int(box.x.rounded(.down))), y0 = max(0, Int(box.y.rounded(.down)))
        let x1 = min(bitmap.width, Int(box.z.rounded(.up))), y1 = min(bitmap.height, Int(box.w.rounded(.up)))
        guard x0 < x1, y0 < y1 else { return }

        let scale = item.transform.approximateScale
        let half = SIMD2(item.rect.z / 2, item.rect.w / 2)
        let center = SIMD2(item.rect.x, item.rect.y) + half
        let width = bitmap.width

        // Constants (`let`, not `var`: the nested functions below capture them, and captured variables cost
        // an exclusivity check per access).
        let texture: Bitmap?, uv: SIMD4<Float>, nearest: Bool, sigma: Float
        switch item.fill {
        case .color: (texture, uv, nearest, sigma) = (nil, SIMD4(0, 0, 1, 1), false, 0)
        case .texture(let t, let u): (texture, uv, nearest, sigma) = (t.bitmap, u, t.nearest, 0)
        case .shadow(let s): (texture, uv, nearest, sigma) = (nil, SIMD4(0, 0, 1, 1), false, s)
        case .backdrop, .group: return
        }
        // An empty texture has nothing to draw (and no texels to sample).
        if let texture, texture.width <= 0 || texture.height <= 0 || texture.pixels.isEmpty { return }
        let texWidth = texture?.width ?? 0, texHeight = texture?.height ?? 0
        // Pixels deep inside the clip (`clipInner`, in pixels) are fully covered by it. A clip that covers every
        // pixel the item touches that way (often the screen's) is left out.
        let clipInset = (item.clip?.radius ?? 0) + 1
        let clipInnerRect = item.clip.map {
            SIMD4($0.rect.x + clipInset, $0.rect.y + clipInset, $0.rect.z - clipInset, $0.rect.w - clipInset)
        }
        let clipIsNoOp = clipInnerRect.map {
            Float(x0) + 0.5 >= $0.x && Float(x1) - 0.5 <= $0.z && Float(y0) + 0.5 >= $0.y && Float(y1) - 0.5 <= $0.w
        } ?? true
        let clip = clipIsNoOp ? nil : item.clip
        let hasClip = clip != nil
        let clipHalf = clip.map { SIMD2(($0.rect.z - $0.rect.x) / 2, ($0.rect.w - $0.rect.y) / 2) } ?? .zero
        let clipCenter = clip.map { SIMD2($0.rect.x, $0.rect.y) + clipHalf } ?? .zero
        let clipRadii = clip?.radii ?? .zero
        let clipInner = clipIsNoOp ? SIMD4(-.infinity, -.infinity, .infinity, .infinity) : clipInnerRect!
        let axisAligned = inv.b == 0 && inv.c == 0 && inv.a != 0 && inv.d != 0

        // A texture drawn at one texel a pixel, on whole texels (a layer's contents at the screen's scale, on
        // the pixel grid), is copied texel by texel instead of filtered: the filter would give the texels anyway.
        var oneToOne = false
        if let texture, !nearest, axisAligned, texture.width > 0, texture.height > 0 {
            let du = (uv.z - uv.x) / item.rect.z * Float(texture.width), dv = (uv.w - uv.y) / item.rect.w * Float(texture.height)
            let ax = inv.a * du, ay = inv.d * dv
            let bx = (uv.x + (inv.a * 0.5 + inv.tx - item.rect.x) / item.rect.z * (uv.z - uv.x)) * Float(texture.width) - 0.5
            let by = (uv.y + (inv.d * 0.5 + inv.ty - item.rect.y) / item.rect.w * (uv.w - uv.y)) * Float(texture.height) - 0.5
            oneToOne = abs(ax - 1) < 1e-4 && abs(ay - 1) < 1e-4 && abs(bx - bx.rounded()) < 1e-3 && abs(by - by.rounded()) < 1e-3
        }

        // Spans: with an axis-aligned transform, each row has one run of pixels deep inside both the shape
        // and the clip, where the coverage is exactly 1 (or exactly 0 inside a border ring), so the shape
        // math can be skipped there. `inner` is that part of the shape, in local units: inset by the largest
        // radius plus the anti-aliasing (or the blur's reach, or the ring); `clipInner` is the clip's, in pixels.
        let maxRadius = max(max(item.radii.x, item.radii.y), max(item.radii.z, item.radii.w))
        let cornerRadius = min(maxRadius, min(half.x, half.y))
        let inset = cornerRadius + (sigma > 0 ? sigma * 6 : item.borderWidth + 1 / max(scale, 1e-6))
        let inner = SIMD4(center.x - half.x + inset, center.y - half.y + inset, center.x + half.x - inset, center.y + half.y - inset)
        // A shadow with its shape knocked out isn't constant inside: no spans.
        let knockout = sigma > 0 ? item.knockout : nil
        let spans = usesSpans && axisAligned && knockout == nil
        let interiorSpans = spans && inner.x <= inner.z && inner.y <= inner.w
        // Inside a border ring nothing is drawn; elsewhere a solid color is one premultiplied value.
        let interiorEmpty = sigma == 0 && item.borderWidth > 0
        let solid = item.color
        let shadowProfile = sigma > 0 ? ShadowProfile(sigma: sigma) : nil
        // Across the middle of a row (between the corners, wherever the nearest edge is the top or bottom one) the
        // distance to the shape depends only on the row and the side (the corners' radii may differ), so a color
        // fill's coverage is the same there: `rowRuns` works it out once a side.
        let rowRuns = spans && texture == nil

        let solidPixel: UInt32 = {
            let r = UInt8(min(255, solid.r * 255 + 0.5)), g = UInt8(min(255, solid.g * 255 + 0.5))
            let b = UInt8(min(255, solid.b * 255 + 0.5))
            return [r, g, b, 255].withUnsafeBytes { $0.load(as: UInt32.self) }
        }()

        let emptyTexels: [UInt8] = []
        (texture?.pixels ?? emptyTexels).withUnsafeBufferPointer { texels in
        bitmap.pixels.withUnsafeMutableBufferPointer { px in
            let base = UnsafeMutableRawPointer(px.baseAddress!)
            // Nil for color and shadow fills (an empty array can still have a base address).
            let tex = texture == nil ? nil : texels.baseAddress

            // The generic SIMD integer/float conversions aren't specialized: convert lane by lane.
            @inline(__always) func floats(_ p: UnsafeRawPointer) -> SIMD4<Float> {
                let v = p.loadUnaligned(as: SIMD4<UInt8>.self)
                return SIMD4(Float(v.x), Float(v.y), Float(v.z), Float(v.w))
            }
            /// Blends a premultiplied color over pixel `x, y`.
            @inline(__always) func blend(_ s: SIMD4<Float>, _ x: Int, _ y: Int) {
                let p = base + (y * width + x) * 4
                var out = s * 255 + 0.5
                if s.w != 1 { out = s * 255 + floats(p) * (1 - s.w) + 0.5 }
                out = out.replacing(with: 255, where: out .> 255)
                p.storeBytes(of: SIMD4(UInt8(out.x), UInt8(out.y), UInt8(out.z), UInt8(out.w)), as: SIMD4<UInt8>.self)
            }
            @inline(__always) func texel(_ x: Int, _ y: Int) -> SIMD4<Float> {
                floats(UnsafeRawPointer(tex! + (y * texWidth + x) * 4)) * (1 / 255)
            }
            /// The texture at texel coordinates (`Bitmap.sampleNearest` / `sampleBilinear`, on the raw texels).
            @inline(__always) func sample(_ tx: Float, _ ty: Float) -> SIMD4<Float> {
                if nearest || oneToOne {
                    let fx = nearest ? tx : (tx - 0.5).rounded(), fy = nearest ? ty : (ty - 0.5).rounded()
                    return texel(max(0, min(texWidth - 1, Int(fx))), max(0, min(texHeight - 1, Int(fy))))
                }
                let x = tx - 0.5, y = ty - 0.5
                let fx = x.rounded(.down), fy = y.rounded(.down)
                let wx = x - fx, wy = y - fy
                let ix0 = max(0, min(texWidth - 1, Int(fx))), ix1 = max(0, min(texWidth - 1, Int(fx) + 1))
                let iy0 = max(0, min(texHeight - 1, Int(fy))), iy1 = max(0, min(texHeight - 1, Int(fy) + 1))
                // Clear texels (most of a label's) filter to clear: skip the arithmetic.
                @inline(__always) func word(_ x: Int, _ y: Int) -> UInt32 {
                    UnsafeRawPointer(tex! + (y * texWidth + x) * 4).loadUnaligned(as: UInt32.self)
                }
                if word(ix0, iy0) | word(ix1, iy0) | word(ix0, iy1) | word(ix1, iy1) == 0 { return .zero }
                let top = texel(ix0, iy0) * (1 - wx) + texel(ix1, iy0) * wx
                let bottom = texel(ix0, iy1) * (1 - wx) + texel(ix1, iy1) * wx
                return top * (1 - wy) + bottom * wy
            }
            let tint = SIMD4(item.color.r, item.color.g, item.color.b, item.color.a)
            /// The item's color at a local point, before coverage.
            @inline(__always) func source(_ local: SIMD2<Float>) -> SIMD4<Float> {
                guard tex != nil else { return tint }
                let u = uv.x + (local.x - item.rect.x) / item.rect.z * (uv.z - uv.x)
                let v = uv.y + (local.y - item.rect.y) / item.rect.w * (uv.w - uv.y)
                return sample(u * Float(texWidth), v * Float(texHeight)) * tint
            }
            /// The shape's (and clip's) coverage of pixel `x, y`, whose center is `local` in the item's space.
            @inline(__always) func coverage(_ local: SIMD2<Float>, _ dx: Float, _ dy: Float) -> Float {
                let d = SDF.roundedRect(local - center, half: half, radii: item.radii)
                var coverage: Float
                if let shadowProfile {
                    coverage = shadowProfile.coverage(d)
                    if let knockout {
                        let k = SDF.roundedRect(local - center - knockout, half: half, radii: item.radii)
                        coverage *= 1 - min(max(0.5 - k * scale, 0), 1)
                    }
                } else {
                    coverage = min(max(0.5 - d * scale, 0), 1)
                    if item.borderWidth > 0 {
                        coverage -= min(max(0.5 - (d + item.borderWidth) * scale, 0), 1)
                    }
                }
                if hasClip {
                    let cd = SDF.roundedRect(SIMD2(dx, dy) - clipCenter, half: clipHalf, radii: clipRadii)
                    coverage *= min(max(0.5 - cd, 0), 1)
                }
                return coverage
            }
            /// The full computation for one pixel.
            @inline(__always) func shade(_ x: Int, _ y: Int) {
                let dx = Float(x) + 0.5, dy = Float(y) + 0.5
                let local = SIMD2(inv.a * dx + inv.c * dy + inv.tx, inv.b * dx + inv.d * dy + inv.ty)
                let coverage = coverage(local, dx, dy)
                guard coverage > 0.001 else { return }
                let s = source(local) * coverage
                guard s.w > 0 else { return }
                blend(s, x, y)
            }
            /// Pixels `from..<to` of row `y`, shaded one by one, except where (`rowRuns`) the row's coverage is
            /// constant on each side of the shape's middle: there it's worked out once a side.
            @inline(__always) func shadeRun(_ from: Int, _ to: Int, _ y: Int) {
                guard from < to else { return }
                let dy = Float(y) + 0.5
                let ly = inv.d * dy + inv.ty
                guard rowRuns else {
                    for x in from..<to { shade(x, y) }
                    return
                }
                // In `SDF.roundedRect`, `q = |p| - half + r`. Where `q.x <= min(q.y, 0)` the distance reads only
                // `q.y` and `r`: that's `|p.x| <= half.x - r + min(q.y, 0)`, on both sides.
                let py = ly - center.y
                func reach(_ radius: Float) -> Float {
                    let r = min(radius, min(half.x, half.y))
                    let qy = (SIMD2(0, abs(py)) - half + SIMD2(repeating: r)).y
                    return half.x - r + min(qy, 0)
                }
                let l = min(reach(py < 0 ? item.radii.x : item.radii.w), reach(py < 0 ? item.radii.y : item.radii.z))
                // The device x range of that part (a pixel in from each end), where the clip covers fully too.
                let ax = (center.x - l - inv.tx) / inv.a - 0.5, bx = (center.x + l - inv.tx) / inv.a - 0.5
                let lo = max(min(ax, bx).rounded(.up) + 1, (clipInner.x - 0.5).rounded(.up), Float(from))
                let hi = min(max(ax, bx).rounded(.down) - 1, (clipInner.z - 0.5).rounded(.down), Float(to - 1))
                guard l > 0, lo <= hi, !hasClip || (dy >= clipInner.y && dy <= clipInner.w) else {
                    for x in from..<to { shade(x, y) }
                    return
                }
                let runStart = Int(lo), runEnd = Int(hi) + 1
                // Each side's color, worked out at its first pixel exactly as `shade` would.
                var known = (false, false)
                var color = (SIMD4<Float>.zero, SIMD4<Float>.zero)
                for x in from..<runStart { shade(x, y) }
                for x in runStart..<runEnd {
                    let dx = Float(x) + 0.5
                    let lx = inv.a * dx + inv.tx
                    let left = lx - center.x < 0
                    if !(left ? known.0 : known.1) {
                        let c = coverage(SIMD2(lx, ly), dx, dy)
                        let s = c > 0.001 ? tint * c : .zero
                        if left { known.0 = true; color.0 = s } else { known.1 = true; color.1 = s }
                    }
                    let s = left ? color.0 : color.1
                    if s.w > 0 { blend(s, x, y) }
                }
                for x in runEnd..<to { shade(x, y) }
            }

            for y in y0..<y1 {
                // This row's run of interior pixels, [spanStart, spanEnd), or an empty one.
                var spanStart = x1, spanEnd = x1
                let dy = Float(y) + 0.5
                if interiorSpans, dy >= clipInner.y, dy <= clipInner.w {
                    let ly = inv.d * dy + inv.ty
                    if ly >= inner.y, ly <= inner.w {
                        // Local x = inv.a * (x + 0.5) + inv.tx, increasing or decreasing with x.
                        let ax = (inner.x - inv.tx) / inv.a - 0.5, bx = (inner.z - inv.tx) / inv.a - 0.5
                        let lo = max(min(ax, bx).rounded(.up), (clipInner.x - 0.5).rounded(.up), Float(x0))
                        let hi = min(max(ax, bx).rounded(.down), (clipInner.z - 0.5).rounded(.down), Float(x1 - 1))
                        if lo <= hi {
                            spanStart = max(x0, Int(lo))
                            spanEnd = max(spanStart, min(x1, Int(hi) + 1))
                        }
                    }
                }
                if spanStart >= spanEnd {
                    shadeRun(x0, x1, y)
                    continue
                }
                for x in x0..<min(spanStart, x1) { shade(x, y) }
                if !interiorEmpty {
                    if tex != nil {
                        let ly = inv.d * dy + inv.ty
                        for x in spanStart..<spanEnd {
                            let s = source(SIMD2(inv.a * (Float(x) + 0.5) + inv.tx, ly))
                            if s.w > 0 { blend(s, x, y) }
                        }
                    } else if solid.a >= 1 {
                        (base.assumingMemoryBound(to: UInt32.self) + y * width + spanStart)
                            .update(repeating: solidPixel, count: spanEnd - spanStart)
                    } else if solid.a > 0 {
                        for x in spanStart..<spanEnd { blend(tint, x, y) }
                    }
                }
                for x in max(spanEnd, x0)..<x1 { shade(x, y) }
            }
        }
        }
    }
}

extension SoftwareRenderer {
    /// The group's items drawn into an image of their own, filtered, then drawn as a texture.
    func drawGroup(_ item: DrawItem, _ group: DrawGroup, into bitmap: inout Bitmap) {
        guard group.width > 0, group.height > 0, item.color.a > 0.001 else { return }
        var image = Bitmap(width: group.width, height: group.height)
        render(group.items, into: &image, clear: .clear)
        for filter in group.filters { GroupFilters.apply(filter, to: &image) }
        var composite = item
        composite.fill = .texture(Texture(id: 0, version: 0, bitmap: image, nearest: true), uv: SIMD4(0, 0, 1, 1))
        if composite.transform.isAffine2D { draw(composite, into: &bitmap) } else { drawProjective(composite, into: &bitmap) }
    }

    /// The coverage of a device pixel center `(dx, dy)` by a clip.
    @inline(__always)
    static func clipCoverage(_ clip: Clip?, _ dx: Float, _ dy: Float) -> Float {
        guard let clip else { return 1 }
        let half = SIMD2((clip.rect.z - clip.rect.x) / 2, (clip.rect.w - clip.rect.y) / 2)
        let center = SIMD2(clip.rect.x, clip.rect.y) + half
        let cd = SDF.roundedRect(SIMD2(dx, dy) - center, half: half, radii: clip.radii)
        return min(max(0.5 - cd, 0), 1)
    }

    /// Blurs what's under the item's rounded rect (a frosted-glass backdrop): the area, with a margin for the
    /// blur's reach, is box-averaged down by a factor that leaves the blur a few pixels wide, blurred with a
    /// separable Gaussian, its saturation scaled, then put back with bilinear filtering where the shape covers.
    func drawBackdrop(_ item: DrawItem, sigma: Float, saturation: Float, into bitmap: inout Bitmap) {
        guard let inv = item.transform.inverseAffine2D(), item.color.a > 0.001 else { return }
        let scale = item.transform.approximateScale
        var box = item.transform.bounds(of: item.rect)
        if let clip = item.clip {
            box = SIMD4(max(box.x, clip.rect.x), max(box.y, clip.rect.y), min(box.z, clip.rect.z), min(box.w, clip.rect.w))
        }
        let x0 = max(0, Int(box.x.rounded(.down))), y0 = max(0, Int(box.y.rounded(.down)))
        let x1 = min(bitmap.width, Int(box.z.rounded(.up))), y1 = min(bitmap.height, Int(box.w.rounded(.up)))
        guard x0 < x1, y0 < y1 else { return }
        let sigmaPx = sigma * scale
        let factor = max(1, min(8, Int(sigmaPx / 3)))
        let margin = Int((sigmaPx * 3).rounded(.up)) + factor
        // The sampled region, in device pixels, and its low-resolution copy.
        let rx0 = max(0, x0 - margin), ry0 = max(0, y0 - margin)
        let rx1 = min(bitmap.width, x1 + margin), ry1 = min(bitmap.height, y1 + margin)
        let lw = (rx1 - rx0 + factor - 1) / factor, lh = (ry1 - ry0 + factor - 1) / factor
        guard lw > 0, lh > 0 else { return }
        var low = [SIMD4<Float>](repeating: .zero, count: lw * lh)
        let width = bitmap.width
        bitmap.pixels.withUnsafeBufferPointer { px in
            for ly in 0..<lh {
                for lx in 0..<lw {
                    var sum = SIMD4<Float>.zero
                    var n: Float = 0
                    let sx = rx0 + lx * factor, sy = ry0 + ly * factor
                    for y in sy..<min(sy + factor, ry1) {
                        for x in sx..<min(sx + factor, rx1) {
                            let i = (y * width + x) * 4
                            sum += SIMD4(Float(px[i]), Float(px[i + 1]), Float(px[i + 2]), Float(px[i + 3]))
                            n += 1
                        }
                    }
                    low[ly * lw + lx] = n > 0 ? sum / (n * 255) : .zero
                }
            }
        }
        // Separable Gaussian at the low resolution (clamped at the region's edges).
        let ls = sigmaPx / Float(factor)
        if ls > 0.3 {
            let r = Int((ls * 3).rounded(.up))
            var kernel = (-r...r).map { i -> Float in SDF.exp(-Float(i * i) / (2 * ls * ls)) }
            let total = kernel.reduce(0, +)
            kernel = kernel.map { $0 / total }
            var tmp = low
            for y in 0..<lh {
                for x in 0..<lw {
                    var acc = SIMD4<Float>.zero
                    for k in -r...r { acc += low[y * lw + min(max(x + k, 0), lw - 1)] * kernel[k + r] }
                    tmp[y * lw + x] = acc
                }
            }
            for y in 0..<lh {
                for x in 0..<lw {
                    var acc = SIMD4<Float>.zero
                    for k in -r...r { acc += tmp[min(max(y + k, 0), lh - 1) * lw + x] * kernel[k + r] }
                    low[y * lw + x] = acc
                }
            }
        }
        if abs(saturation - 1) > 0.001 {
            for i in low.indices {
                let c = low[i]
                let lum = 0.2126 * c.x + 0.7152 * c.y + 0.0722 * c.z
                var out = SIMD4(repeating: lum) + (c - SIMD4(repeating: lum)) * saturation
                out.w = c.w
                out = out.replacing(with: 0, where: out .< 0)
                low[i] = out.replacing(with: c.w, where: out .> c.w)
            }
        }
        let half = SIMD2(item.rect.z / 2, item.rect.w / 2)
        let center = SIMD2(item.rect.x, item.rect.y) + half
        let fade = item.color.a
        bitmap.pixels.withUnsafeMutableBufferPointer { px in
            for y in y0..<y1 {
                for x in x0..<x1 {
                    let dx = Float(x) + 0.5, dy = Float(y) + 0.5
                    let local = SIMD2(inv.a * dx + inv.c * dy + inv.tx, inv.b * dx + inv.d * dy + inv.ty)
                    let d = SDF.roundedRect(local - center, half: half, radii: item.radii)
                    let k = min(max(0.5 - d * scale, 0), 1) * Self.clipCoverage(item.clip, dx, dy) * fade
                    guard k > 0.001 else { continue }
                    // Bilinear from the low-resolution copy.
                    let fx = (dx - Float(rx0)) / Float(factor) - 0.5, fy = (dy - Float(ry0)) / Float(factor) - 0.5
                    let ix = Int(fx.rounded(.down)), iy = Int(fy.rounded(.down))
                    let wx = fx - Float(ix), wy = fy - Float(iy)
                    func at(_ x: Int, _ y: Int) -> SIMD4<Float> { low[min(max(y, 0), lh - 1) * lw + min(max(x, 0), lw - 1)] }
                    let c = (at(ix, iy) * (1 - wx) + at(ix + 1, iy) * wx) * (1 - wy) + (at(ix, iy + 1) * (1 - wx) + at(ix + 1, iy + 1) * wx) * wy
                    let i = (y * width + x) * 4
                    let dst = SIMD4(Float(px[i]), Float(px[i + 1]), Float(px[i + 2]), Float(px[i + 3]))
                    var out = dst * (1 - k) + c * 255 * k + 0.5
                    out = out.replacing(with: 255, where: out .> 255)
                    px[i] = UInt8(out.x); px[i + 1] = UInt8(out.y); px[i + 2] = UInt8(out.z); px[i + 3] = UInt8(out.w)
                }
            }
        }
    }

    /// Draws an item whose transform has perspective (a 3D flip): every pixel is mapped back to the item's
    /// plane through the inverse of the transform's 2D projection, the slow, exact way.
    func drawProjective(_ item: DrawItem, into bitmap: inout Bitmap) {
        let m = item.transform.m
        // Device (X, Y, W) = x · row0 + y · row1 + row3, keeping columns 0, 1 and 3.
        let h = (m[0], m[1], m[3], m[4], m[5], m[7], m[12], m[13], m[15])
        let det = h.0 * (h.4 * h.8 - h.5 * h.7) - h.1 * (h.3 * h.8 - h.5 * h.6) + h.2 * (h.3 * h.7 - h.4 * h.6)
        guard abs(det) > 1e-12 else { return }
        // Inverse (row-vector convention: local_h = device_h × H⁻¹).
        let i0 = (h.4 * h.8 - h.5 * h.7) / det, i1 = (h.2 * h.7 - h.1 * h.8) / det, i2 = (h.1 * h.5 - h.2 * h.4) / det
        let i3 = (h.5 * h.6 - h.3 * h.8) / det, i4 = (h.0 * h.8 - h.2 * h.6) / det, i5 = (h.2 * h.3 - h.0 * h.5) / det
        let i6 = (h.3 * h.7 - h.4 * h.6) / det, i7 = (h.1 * h.6 - h.0 * h.7) / det, i8 = (h.0 * h.4 - h.1 * h.3) / det
        func local(_ X: Float, _ Y: Float) -> SIMD2<Float>? {
            let w = X * i2 + Y * i5 + i8
            guard w > 1e-6 else { return nil }
            return SIMD2((X * i0 + Y * i3 + i6) / w, (X * i1 + Y * i4 + i7) / w)
        }
        // The device bounds of the corners that are in front of the viewer.
        let r = item.coveredRect
        var lo = SIMD2<Float>(.infinity, .infinity), hi = SIMD2<Float>(-.infinity, -.infinity)
        for (x, y) in [(r.x, r.y), (r.x + r.z, r.y), (r.x, r.y + r.w), (r.x + r.z, r.y + r.w)] {
            let w = x * m[3] + y * m[7] + m[15]
            guard w > 1e-6 else { lo = .zero; hi = SIMD2(Float(bitmap.width), Float(bitmap.height)); break }
            let p = SIMD2((x * m[0] + y * m[4] + m[12]) / w, (x * m[1] + y * m[5] + m[13]) / w)
            lo = pointwiseMin(lo, p); hi = pointwiseMax(hi, p)
        }
        if let clip = item.clip { lo = pointwiseMax(lo, SIMD2(clip.rect.x, clip.rect.y)); hi = pointwiseMin(hi, SIMD2(clip.rect.z, clip.rect.w)) }
        let x0 = max(0, Int(lo.x.rounded(.down))), y0 = max(0, Int(lo.y.rounded(.down)))
        let x1 = min(bitmap.width, Int(hi.x.rounded(.up))), y1 = min(bitmap.height, Int(hi.y.rounded(.up)))
        guard x0 < x1, y0 < y1 else { return }
        let half = SIMD2(item.rect.z / 2, item.rect.w / 2)
        let center = SIMD2(item.rect.x, item.rect.y) + half
        var texture: Bitmap?, uv = SIMD4<Float>(0, 0, 1, 1), sigma: Float = 0
        switch item.fill {
        case .texture(let t, let u): texture = t.bitmap; uv = u
        case .shadow(let s): sigma = s
        default: break
        }
        if let t = texture, t.width <= 0 || t.height <= 0 { return }
        let tint = SIMD4(item.color.r, item.color.g, item.color.b, item.color.a)
        let width = bitmap.width
        bitmap.pixels.withUnsafeMutableBufferPointer { px in
            for y in y0..<y1 {
                for x in x0..<x1 {
                    let dx = Float(x) + 0.5, dy = Float(y) + 0.5
                    guard let p = local(dx, dy), let q = local(dx + 1, dy) else { continue }
                    let scale = 1 / max(((q - p) * (q - p)).sum().squareRoot(), 1e-6)
                    let d = SDF.roundedRect(p - center, half: half, radii: item.radii)
                    var cov: Float
                    if sigma > 0 {
                        cov = SDF.blurredCoverage(d, sigma: sigma)
                        if let knockout = item.knockout {
                            let k = SDF.roundedRect(p - center - knockout, half: half, radii: item.radii)
                            cov *= 1 - min(max(0.5 - k * scale, 0), 1)
                        }
                    } else {
                        cov = min(max(0.5 - d * scale, 0), 1)
                        if item.borderWidth > 0 { cov -= min(max(0.5 - (d + item.borderWidth) * scale, 0), 1) }
                    }
                    cov *= Self.clipCoverage(item.clip, dx, dy)
                    guard cov > 0.001 else { continue }
                    var src = tint
                    if let t = texture {
                        let u = (uv.x + (p.x - item.rect.x) / item.rect.z * (uv.z - uv.x)) * Float(t.width) - 0.5
                        let v = (uv.y + (p.y - item.rect.y) / item.rect.w * (uv.w - uv.y)) * Float(t.height) - 0.5
                        let fx = u.rounded(.down), fy = v.rounded(.down)
                        let wx = u - fx, wy = v - fy
                        func texel(_ ix: Int, _ iy: Int) -> SIMD4<Float> {
                            let c = t.color(x: max(0, min(t.width - 1, ix)), y: max(0, min(t.height - 1, iy)))
                            return SIMD4(c.r, c.g, c.b, c.a)
                        }
                        let ix = Int(fx), iy = Int(fy)
                        let s = (texel(ix, iy) * (1 - wx) + texel(ix + 1, iy) * wx) * (1 - wy)
                            + (texel(ix, iy + 1) * (1 - wx) + texel(ix + 1, iy + 1) * wx) * wy
                        src = s * tint
                    }
                    let c = src * cov
                    guard c.w > 0 else { continue }
                    let i = (y * width + x) * 4
                    let dst = SIMD4(Float(px[i]), Float(px[i + 1]), Float(px[i + 2]), Float(px[i + 3]))
                    var out = c * 255 + dst * (1 - c.w) + 0.5
                    out = out.replacing(with: 255, where: out .> 255)
                    px[i] = UInt8(out.x); px[i + 1] = UInt8(out.y); px[i + 2] = UInt8(out.z); px[i + 3] = UInt8(out.w)
                }
            }
        }
    }
}

/// `SDF.blurredCoverage` for one sigma, tabulated: the shadow's falloff across ±6σ, linearly interpolated
/// (within 2e-5 of the exact value, well under a 1/255 step), as `erf` per pixel is most of a shadow's cost.
struct ShadowProfile {
    static let steps = 512
    let start: Float
    let stepsPerUnit: Float
    let values: [Float]

    init(sigma: Float) {
        start = -6 * sigma
        let step = 12 * sigma / Float(Self.steps)
        stepsPerUnit = 1 / step
        values = (0...Self.steps + 1).map { SDF.blurredCoverage(-6 * sigma + Float($0) * step, sigma: sigma) }
    }

    @inline(__always)
    func coverage(_ d: Float) -> Float {
        let t = (d - start) * stepsPerUnit
        guard t > 0 else { return 1 }
        guard t < Float(Self.steps) else { return 0 }
        let i = Int(t), f = t - Float(i)
        return values.withUnsafeBufferPointer { $0[i] + ($0[i + 1] - $0[i]) * f }
    }
}

/// Keeps the last draw list, for tests that check what would reach the screen.
public final class RecordingRenderer: @unchecked Sendable {
    public private(set) var frames: [[DrawItem]] = []
    public init() {}
    public func record(_ items: [DrawItem]) { frames.append(items) }
    public var lastFrame: [DrawItem] { frames.last ?? [] }
}
