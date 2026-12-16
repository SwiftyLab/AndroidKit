import CHarfBuzz
import Rasterizer
#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#elseif canImport(Darwin)
import Darwin
#endif

/// Renders color glyphs (emoji) to premultiplied RGBA through HarfBuzz's paint API, which walks the
/// font's color tables: COLRv1 (Android 13+'s Noto Color Emoji: layers of glyph outlines filled with
/// solid colors and gradients, composited in groups), COLRv0 layers, and CBDT/sbix PNGs (older Androids'
/// Noto Color Emoji), which arrive as images for `FontFace.pngDecoder` to decode.
///
/// Coordinates: HarfBuzz paints in font units, y up; `base` maps them to the image's pixels, y down.
/// Colors are premultiplied, components 0...1, in `Float` layers of `width × height × 4`.
final class ColorGlyphPainter {
    let width: Int
    let height: Int
    private var transforms: [Transform]
    /// The current clip: nil means the whole image.
    private var clips: [CoverageMask?] = [nil]
    /// Group layers; the bottom one is the result.
    private var layers: [[Float]]
    /// The color for "foreground" paints (the text color), premultiplied.
    let foreground: RGBA
    /// Whether any paint used `foreground`, so the image depends on the text color.
    private(set) var usedForeground = false

    init(width: Int, height: Int, base: Transform, foreground: RGBA = (0, 0, 0, 1)) {
        self.width = width
        self.height = height
        self.foreground = foreground
        transforms = [base]
        layers = [[Float](repeating: 0, count: width * height * 4)]
    }

    private var transform: Transform { transforms[transforms.count - 1] }

    /// The glyph's image, and whether it has `foreground` paints (so it depends on the text color), or nil if
    /// HarfBuzz finds no color data for it. `foreground` is the text color, premultiplied.
    static func render(font: OpaquePointer, glyph: UInt32, left: Int, top: Int, width: Int, height: Int, scale: Float,
                       foreground: RGBA = (0, 0, 0, 1)) -> (image: Bitmap, usesForeground: Bool)? {
        guard width > 0, height > 0 else { return nil }
        // Font units → pixels: scale, flip y, and move the image's top-left corner to the origin.
        let base = Transform(a: scale, b: 0, c: 0, d: -scale, tx: Float(-left), ty: Float(top))
        let painter = ColorGlyphPainter(width: width, height: height, base: base, foreground: foreground)
        // HarfBuzz paints foreground colors with the color it's given here; the painter keeps its own, so
        // it can tell them apart from palette colors (`is_foreground`).
        let ok = withExtendedLifetime(painter) {
            hb_font_paint_glyph_or_fail(font, glyph, paintFuncs, Unmanaged.passUnretained(painter).toOpaque(), 0, 0xFF) != 0
        }
        return ok ? (painter.result(), painter.usedForeground) : nil
    }

    func result() -> Bitmap {
        var out = Bitmap(width: width, height: height)
        let src = layers[0]
        for i in 0..<(width * height * 4) { out.pixels[i] = UInt8(max(0, min(255, src[i] * 255 + 0.5))) }
        return out
    }

    // MARK: Transforms and clips

    func pushTransform(_ t: Transform) {
        let m = transform
        transforms.append(Transform(a: m.a * t.a + m.c * t.b, b: m.b * t.a + m.d * t.b,
                                    c: m.a * t.c + m.c * t.d, d: m.b * t.c + m.d * t.d,
                                    tx: m.a * t.tx + m.c * t.ty + m.tx, ty: m.b * t.tx + m.d * t.ty + m.ty))
    }

    func popTransform() { if transforms.count > 1 { transforms.removeLast() } }

    func pushClip(_ path: Path) {
        var mask = Coverage.mask(path: path.transformed(transform), rule: .nonZero, width: width, height: height)
        if let current = clips[clips.count - 1] { mask.intersect(current) }
        clips.append(mask)
    }

    func pushClipRectangle(_ x0: Float, _ y0: Float, _ x1: Float, _ y1: Float) {
        var path = Path()
        path.move(to: Point(x0, y0)); path.line(to: Point(x1, y0)); path.line(to: Point(x1, y1)); path.line(to: Point(x0, y1))
        path.close()
        pushClip(path)
    }

    func popClip() { if clips.count > 1 { clips.removeLast() } }

    // MARK: Groups

    func pushGroup() { layers.append([Float](repeating: 0, count: width * height * 4)) }

    func popGroup(_ mode: hb_paint_composite_mode_t) {
        guard layers.count > 1 else { return }
        let src = layers.removeLast()
        let blend = Self.blend(mode)
        layers[layers.count - 1].withUnsafeMutableBufferPointer { dst in
            src.withUnsafeBufferPointer { s in
                for i in stride(from: 0, to: s.count, by: 4) {
                    let r = blend((s[i], s[i + 1], s[i + 2], s[i + 3]), (dst[i], dst[i + 1], dst[i + 2], dst[i + 3]))
                    dst[i] = r.0; dst[i + 1] = r.1; dst[i + 2] = r.2; dst[i + 3] = r.3
                }
            }
        }
    }

    typealias RGBA = (Float, Float, Float, Float)

    /// Porter-Duff operators and the separable and non-separable (HSL) blend modes of the COLRv1 spec,
    /// which follows the W3C Compositing and Blending spec, on premultiplied colors.
    static func blend(_ mode: hb_paint_composite_mode_t) -> (RGBA, RGBA) -> RGBA {
        func pd(_ fs: @escaping (Float, Float) -> Float, _ fd: @escaping (Float, Float) -> Float) -> (RGBA, RGBA) -> RGBA {
            { s, d in
                let a = fs(s.3, d.3), b = fd(s.3, d.3)
                return (s.0 * a + d.0 * b, s.1 * a + d.1 * b, s.2 * a + d.2 * b, s.3 * a + d.3 * b)
            }
        }
        func separable(_ f: @escaping (Float, Float) -> Float) -> (RGBA, RGBA) -> RGBA {
            { s, d in
                func ch(_ sc: Float, _ dc: Float) -> Float {
                    let cs = s.3 > 0 ? sc / s.3 : 0, cd = d.3 > 0 ? dc / d.3 : 0
                    return sc * (1 - d.3) + dc * (1 - s.3) + s.3 * d.3 * f(cs, cd)
                }
                return (ch(s.0, d.0), ch(s.1, d.1), ch(s.2, d.2), s.3 + d.3 - s.3 * d.3)
            }
        }
        /// A non-separable mode: `f` takes the source and backdrop colors, unpremultiplied.
        func nonSeparable(_ f: @escaping (RGB, RGB) -> RGB) -> (RGBA, RGBA) -> RGBA {
            { s, d in
                let cs = s.3 > 0 ? RGB(s.0 / s.3, s.1 / s.3, s.2 / s.3) : RGB(0, 0, 0)
                let cd = d.3 > 0 ? RGB(d.0 / d.3, d.1 / d.3, d.2 / d.3) : RGB(0, 0, 0)
                let b = f(cs, cd), k = s.3 * d.3
                return (s.0 * (1 - d.3) + d.0 * (1 - s.3) + k * b.x, s.1 * (1 - d.3) + d.1 * (1 - s.3) + k * b.y,
                        s.2 * (1 - d.3) + d.2 * (1 - s.3) + k * b.z, s.3 + d.3 - s.3 * d.3)
            }
        }
        func multiply(_ a: Float, _ b: Float) -> Float { a * b }
        func screen(_ a: Float, _ b: Float) -> Float { a + b - a * b }
        func hardLight(_ cs: Float, _ cd: Float) -> Float { cs <= 0.5 ? multiply(cd, 2 * cs) : screen(cd, 2 * cs - 1) }
        switch mode {
        case HB_PAINT_COMPOSITE_MODE_CLEAR: return { _, _ in (0, 0, 0, 0) }
        case HB_PAINT_COMPOSITE_MODE_SRC: return { s, _ in s }
        case HB_PAINT_COMPOSITE_MODE_DEST: return { _, d in d }
        case HB_PAINT_COMPOSITE_MODE_DEST_OVER: return pd({ _, da in 1 - da }, { _, _ in 1 })
        case HB_PAINT_COMPOSITE_MODE_SRC_IN: return pd({ _, da in da }, { _, _ in 0 })
        case HB_PAINT_COMPOSITE_MODE_DEST_IN: return pd({ _, _ in 0 }, { sa, _ in sa })
        case HB_PAINT_COMPOSITE_MODE_SRC_OUT: return pd({ _, da in 1 - da }, { _, _ in 0 })
        case HB_PAINT_COMPOSITE_MODE_DEST_OUT: return pd({ _, _ in 0 }, { sa, _ in 1 - sa })
        case HB_PAINT_COMPOSITE_MODE_SRC_ATOP: return pd({ _, da in da }, { sa, _ in 1 - sa })
        case HB_PAINT_COMPOSITE_MODE_DEST_ATOP: return pd({ _, da in 1 - da }, { sa, _ in sa })
        case HB_PAINT_COMPOSITE_MODE_XOR: return pd({ _, da in 1 - da }, { sa, _ in 1 - sa })
        case HB_PAINT_COMPOSITE_MODE_PLUS:
            return { s, d in (min(1, s.0 + d.0), min(1, s.1 + d.1), min(1, s.2 + d.2), min(1, s.3 + d.3)) }
        case HB_PAINT_COMPOSITE_MODE_SCREEN: return separable(screen)
        case HB_PAINT_COMPOSITE_MODE_OVERLAY: return separable { cs, cd in hardLight(cd, cs) }
        case HB_PAINT_COMPOSITE_MODE_DARKEN: return separable(min)
        case HB_PAINT_COMPOSITE_MODE_LIGHTEN: return separable(max)
        case HB_PAINT_COMPOSITE_MODE_COLOR_DODGE:
            return separable { cs, cd in cd <= 0 ? 0 : cs >= 1 ? 1 : min(1, cd / (1 - cs)) }
        case HB_PAINT_COMPOSITE_MODE_COLOR_BURN:
            return separable { cs, cd in cd >= 1 ? 1 : cs <= 0 ? 0 : 1 - min(1, (1 - cd) / cs) }
        case HB_PAINT_COMPOSITE_MODE_HARD_LIGHT: return separable(hardLight)
        case HB_PAINT_COMPOSITE_MODE_SOFT_LIGHT:
            return separable { cs, cd in
                if cs <= 0.5 { return cd - (1 - 2 * cs) * cd * (1 - cd) }
                let dd = cd <= 0.25 ? ((16 * cd - 12) * cd + 4) * cd : cd.squareRoot()
                return cd + (2 * cs - 1) * (dd - cd)
            }
        case HB_PAINT_COMPOSITE_MODE_DIFFERENCE: return separable { abs($0 - $1) }
        case HB_PAINT_COMPOSITE_MODE_EXCLUSION: return separable { $0 + $1 - 2 * $0 * $1 }
        case HB_PAINT_COMPOSITE_MODE_MULTIPLY: return separable(multiply)
        case HB_PAINT_COMPOSITE_MODE_HSL_HUE:
            return nonSeparable { cs, cb in HSL.setLum(HSL.setSat(cs, HSL.sat(cb)), HSL.lum(cb)) }
        case HB_PAINT_COMPOSITE_MODE_HSL_SATURATION:
            return nonSeparable { cs, cb in HSL.setLum(HSL.setSat(cb, HSL.sat(cs)), HSL.lum(cb)) }
        case HB_PAINT_COMPOSITE_MODE_HSL_COLOR: return nonSeparable { cs, cb in HSL.setLum(cs, HSL.lum(cb)) }
        case HB_PAINT_COMPOSITE_MODE_HSL_LUMINOSITY: return nonSeparable { cs, cb in HSL.setLum(cb, HSL.lum(cs)) }
        default:
            // SRC_OVER.
            return pd({ _, _ in 1 }, { sa, _ in 1 - sa })
        }
    }

    typealias RGB = SIMD3<Float>

    /// The helpers of the W3C spec's non-separable blend modes, on unpremultiplied colors.
    enum HSL {
        static func lum(_ c: RGB) -> Float { 0.3 * c.x + 0.59 * c.y + 0.11 * c.z }

        static func clipColor(_ c: RGB) -> RGB {
            let l = lum(c), n = min(c.x, c.y, c.z), x = max(c.x, c.y, c.z)
            var c = c
            if n < 0, l - n > 1e-9 { c = RGB(repeating: l) + (c - RGB(repeating: l)) * l / (l - n) }
            if x > 1, x - l > 1e-9 { c = RGB(repeating: l) + (c - RGB(repeating: l)) * (1 - l) / (x - l) }
            return c
        }

        static func setLum(_ c: RGB, _ l: Float) -> RGB { clipColor(c + RGB(repeating: l - lum(c))) }

        static func sat(_ c: RGB) -> Float { max(c.x, c.y, c.z) - min(c.x, c.y, c.z) }

        /// `c` with saturation `s`, keeping its hue: the largest component becomes `s`, the smallest 0.
        static func setSat(_ c: RGB, _ s: Float) -> RGB {
            var v = [c.x, c.y, c.z]
            let order = [0, 1, 2].sorted { v[$0] < v[$1] }
            let lo = order[0], mid = order[1], hi = order[2]
            if v[hi] > v[lo] {
                v[mid] = (v[mid] - v[lo]) * s / (v[hi] - v[lo])
                v[hi] = s
            } else {
                v[mid] = 0
                v[hi] = 0
            }
            v[lo] = 0
            return RGB(v[0], v[1], v[2])
        }
    }

    // MARK: Fills

    /// Paints `source` (premultiplied, given a pixel's center in paint space) over the current layer,
    /// inside the clip.
    func fill(_ source: (Point) -> RGBA) {
        let clip = clips[clips.count - 1]
        let inverse = transform.inverted
        let y0 = clip.map { max(0, $0.minY) } ?? 0, y1 = clip.map { min(height - 1, $0.maxY) } ?? height - 1
        guard y0 <= y1 else { return }
        let top = layers.count - 1
        layers[top].withUnsafeMutableBufferPointer { dst in
            for y in y0...y1 {
                for x in 0..<width {
                    let cov = clip?.values[y * width + x] ?? 1
                    if cov <= 0 { continue }
                    var c = source(inverse.apply(Point(Float(x) + 0.5, Float(y) + 0.5)))
                    if cov < 1 { c = (c.0 * cov, c.1 * cov, c.2 * cov, c.3 * cov) }
                    if c.3 <= 0 { continue }
                    let i = (y * width + x) * 4, k = 1 - c.3
                    dst[i] = c.0 + dst[i] * k; dst[i + 1] = c.1 + dst[i + 1] * k
                    dst[i + 2] = c.2 + dst[i + 2] * k; dst[i + 3] = c.3 + dst[i + 3] * k
                }
            }
        }
    }

    func color(_ c: hb_color_t, isForeground: Bool) -> RGBA {
        if isForeground {
            usedForeground = true
            // Its alpha still scales the foreground.
            let a = Float(c & 0xFF) / 255
            return (foreground.0 * a, foreground.1 * a, foreground.2 * a, foreground.3 * a)
        }
        let a = Float(c & 0xFF) / 255
        return (Float((c >> 8) & 0xFF) / 255 * a, Float((c >> 16) & 0xFF) / 255 * a, Float(c >> 24) / 255 * a, a)
    }

    /// A gradient's color stops, sorted, and how they extend.
    struct ColorLine {
        var offsets: [Float]
        var colors: [RGBA]
        var extend: hb_paint_extend_t

        func color(at t: Float) -> RGBA {
            guard let first = offsets.first, let last = offsets.last, !colors.isEmpty else { return (0, 0, 0, 0) }
            var t = t
            let span = last - first
            if span <= 0 { return t < first ? colors[0] : colors[colors.count - 1] }
            switch extend {
            case HB_PAINT_EXTEND_REPEAT:
                t = first + (t - first).truncatingRemainder(dividingBy: span)
                if t < first { t += span }
            case HB_PAINT_EXTEND_REFLECT:
                var u = (t - first).truncatingRemainder(dividingBy: 2 * span)
                if u < 0 { u += 2 * span }
                t = first + (u > span ? 2 * span - u : u)
            default:
                t = min(max(t, first), last)
            }
            var i = 0
            while i < offsets.count - 1 && offsets[i + 1] < t { i += 1 }
            if i == offsets.count - 1 { return colors[i] }
            let o0 = offsets[i], o1 = offsets[i + 1]
            let f = o1 > o0 ? (t - o0) / (o1 - o0) : 0
            let a = colors[i], b = colors[i + 1]
            return (a.0 + (b.0 - a.0) * f, a.1 + (b.1 - a.1) * f, a.2 + (b.2 - a.2) * f, a.3 + (b.3 - a.3) * f)
        }
    }

    func colorLine(_ line: UnsafeMutablePointer<hb_color_line_t>) -> ColorLine {
        var count: UInt32 = 0
        let total = hb_color_line_get_color_stops(line, 0, &count, nil)
        var stops = [hb_color_stop_t](repeating: hb_color_stop_t(), count: Int(total))
        count = total
        _ = stops.withUnsafeMutableBufferPointer { hb_color_line_get_color_stops(line, 0, &count, $0.baseAddress) }
        stops = Array(stops.prefix(Int(count))).sorted { $0.offset < $1.offset }
        return ColorLine(offsets: stops.map(\.offset), colors: stops.map { color($0.color, isForeground: $0.is_foreground != 0) },
                         extend: hb_color_line_get_extend(line))
    }

    func linearGradient(_ line: ColorLine, _ p0: Point, _ p1: Point, _ p2: Point) {
        // COLRv1: the gradient runs from p0 to p1 projected onto the line through p0 perpendicular to p0→p2.
        let q1 = Point(p1.x - p0.x, p1.y - p0.y), q2 = Point(p2.x - p0.x, p2.y - p0.y)
        let s = q2.x * q2.x + q2.y * q2.y
        var p3 = p1
        if s > 1e-6 {
            let k = (q2.x * q1.x + q2.y * q1.y) / s
            p3 = Point(p1.x - k * q2.x, p1.y - k * q2.y)
        }
        let dx = p3.x - p0.x, dy = p3.y - p0.y
        let len2 = dx * dx + dy * dy
        guard len2 > 1e-9 else { return }
        fill { p in line.color(at: ((p.x - p0.x) * dx + (p.y - p0.y) * dy) / len2) }
    }

    func radialGradient(_ line: ColorLine, _ c0: Point, _ r0: Float, _ c1: Point, _ r1: Float) {
        // Two-point conical: the largest t with |p − c(t)| = r(t) and r(t) ≥ 0.
        let cdx = c1.x - c0.x, cdy = c1.y - c0.y, dr = r1 - r0
        let a = cdx * cdx + cdy * cdy - dr * dr
        fill { p in
            let pdx = p.x - c0.x, pdy = p.y - c0.y
            let b = pdx * cdx + pdy * cdy + r0 * dr
            let c = pdx * pdx + pdy * pdy - r0 * r0
            var t: Float
            if abs(a) < 1e-6 {
                guard abs(b) > 1e-9 else { return (0, 0, 0, 0) }
                t = c / (2 * b)
            } else {
                let disc = b * b - a * c
                guard disc >= 0 else { return (0, 0, 0, 0) }
                let root = disc.squareRoot()
                let t1 = (b + root) / a, t2 = (b - root) / a
                t = max(t1, t2)
                if r0 + t * dr < 0 { t = min(t1, t2) }
            }
            guard r0 + t * dr >= 0 else { return (0, 0, 0, 0) }
            return line.color(at: t)
        }
    }

    func sweepGradient(_ line: ColorLine, _ center: Point, _ start: Float, _ end: Float) {
        let span = end - start
        guard abs(span) > 1e-6 else { return }
        fill { p in
            var angle = Float(atan2(Double(p.y - center.y), Double(p.x - center.x)))
            if angle < 0 { angle += 2 * .pi }
            return line.color(at: (angle - start) / span)
        }
    }

    /// A bitmap glyph's image (CBDT, sbix), stretched over `extents` (font units, y up, height negative).
    func image(_ bitmap: Bitmap, extents e: hb_glyph_extents_t) {
        let ew = Float(e.width), eh = Float(e.height)
        guard ew != 0, eh != 0, bitmap.width > 0, bitmap.height > 0 else { return }
        // Shrink the image to about the size it lands at first, so sampling doesn't alias.
        let s = transform.scale
        let tw = max(1, Int((abs(ew) * s).rounded())), th = max(1, Int((abs(eh) * s).rounded()))
        let image = tw < bitmap.width || th < bitmap.height ? FontFace.resample(bitmap, width: tw, height: th) : bitmap
        let iw = Float(image.width), ih = Float(image.height)
        let xb = Float(e.x_bearing), yb = Float(e.y_bearing)
        fill { p in
            let u = (p.x - xb) / ew * iw, v = (p.y - yb) / eh * ih
            guard u >= 0, v >= 0, u < iw, v < ih else { return (0, 0, 0, 0) }
            let c = image.sampleBilinear(u - 0.5, v - 0.5)
            return (c.r, c.g, c.b, c.a)
        }
    }
}

// MARK: - HarfBuzz callbacks

private func painter(_ data: UnsafeMutableRawPointer?) -> ColorGlyphPainter {
    Unmanaged<ColorGlyphPainter>.fromOpaque(data!).takeUnretainedValue()
}

/// Collects a glyph outline from `hb_font_draw_glyph` into a path, in font units.
private final class PathBuilder {
    var path = Path()
}

nonisolated(unsafe) private let drawFuncs: OpaquePointer = {
    let f = hb_draw_funcs_create()!
    hb_draw_funcs_set_move_to_func(f, { _, d, _, x, y, _ in
        Unmanaged<PathBuilder>.fromOpaque(d!).takeUnretainedValue().path.move(to: Point(x, y))
    }, nil, nil)
    hb_draw_funcs_set_line_to_func(f, { _, d, _, x, y, _ in
        Unmanaged<PathBuilder>.fromOpaque(d!).takeUnretainedValue().path.line(to: Point(x, y))
    }, nil, nil)
    hb_draw_funcs_set_quadratic_to_func(f, { _, d, _, cx, cy, x, y, _ in
        Unmanaged<PathBuilder>.fromOpaque(d!).takeUnretainedValue().path.quad(to: Point(x, y), control: Point(cx, cy))
    }, nil, nil)
    hb_draw_funcs_set_cubic_to_func(f, { _, d, _, c1x, c1y, c2x, c2y, x, y, _ in
        Unmanaged<PathBuilder>.fromOpaque(d!).takeUnretainedValue().path
            .cubic(to: Point(x, y), control1: Point(c1x, c1y), control2: Point(c2x, c2y))
    }, nil, nil)
    hb_draw_funcs_set_close_path_func(f, { _, d, _, _ in
        Unmanaged<PathBuilder>.fromOpaque(d!).takeUnretainedValue().path.close()
    }, nil, nil)
    hb_draw_funcs_make_immutable(f)
    return f
}()

func glyphOutline(font: OpaquePointer?, glyph: UInt32) -> Path {
    let b = PathBuilder()
    withExtendedLifetime(b) { hb_font_draw_glyph(font, glyph, drawFuncs, Unmanaged.passUnretained(b).toOpaque()) }
    return b.path
}

nonisolated(unsafe) private let paintFuncs: OpaquePointer = {
    let f = hb_paint_funcs_create()!
    hb_paint_funcs_set_push_transform_func(f, { _, d, xx, yx, xy, yy, dx, dy, _ in
        painter(d).pushTransform(Transform(a: xx, b: yx, c: xy, d: yy, tx: dx, ty: dy))
    }, nil, nil)
    hb_paint_funcs_set_pop_transform_func(f, { _, d, _ in painter(d).popTransform() }, nil, nil)
    hb_paint_funcs_set_push_clip_glyph_func(f, { _, d, glyph, font, _ in
        painter(d).pushClip(glyphOutline(font: font, glyph: glyph))
    }, nil, nil)
    hb_paint_funcs_set_push_clip_rectangle_func(f, { _, d, x0, y0, x1, y1, _ in
        painter(d).pushClipRectangle(x0, y0, x1, y1)
    }, nil, nil)
    hb_paint_funcs_set_pop_clip_func(f, { _, d, _ in painter(d).popClip() }, nil, nil)
    hb_paint_funcs_set_color_func(f, { _, d, isForeground, color, _ in
        let p = painter(d)
        let c = p.color(color, isForeground: isForeground != 0)
        p.fill { _ in c }
    }, nil, nil)
    hb_paint_funcs_set_linear_gradient_func(f, { _, d, line, x0, y0, x1, y1, x2, y2, _ in
        guard let line else { return }
        let p = painter(d)
        p.linearGradient(p.colorLine(line), Point(x0, y0), Point(x1, y1), Point(x2, y2))
    }, nil, nil)
    hb_paint_funcs_set_radial_gradient_func(f, { _, d, line, x0, y0, r0, x1, y1, r1, _ in
        guard let line else { return }
        let p = painter(d)
        p.radialGradient(p.colorLine(line), Point(x0, y0), r0, Point(x1, y1), r1)
    }, nil, nil)
    hb_paint_funcs_set_sweep_gradient_func(f, { _, d, line, x0, y0, start, end, _ in
        guard let line else { return }
        let p = painter(d)
        p.sweepGradient(p.colorLine(line), Point(x0, y0), start, end)
    }, nil, nil)
    hb_paint_funcs_set_push_group_func(f, { _, d, _ in painter(d).pushGroup() }, nil, nil)
    hb_paint_funcs_set_pop_group_func(f, { _, d, mode, _ in painter(d).popGroup(mode) }, nil, nil)
    hb_paint_funcs_set_image_func(f, { _, d, blob, _, _, format, _, extents, _ in
        // PNGs only (CBDT, sbix); SVG glyphs aren't supported.
        guard format == pngTag, let blob, let extents, let decode = FontFace.pngDecoder else { return 0 }
        var length: UInt32 = 0
        guard let data = hb_blob_get_data(blob, &length), length > 0 else { return 0 }
        let bytes = data.withMemoryRebound(to: UInt8.self, capacity: Int(length)) { Array(UnsafeBufferPointer(start: $0, count: Int(length))) }
        guard let bitmap = decode(bytes) else { return 0 }
        painter(d).image(bitmap, extents: extents.pointee)
        return 1
    }, nil, nil)
    hb_paint_funcs_make_immutable(f)
    return f
}()

private let pngTag: UInt32 = 0x706E_6720  // 'png '
