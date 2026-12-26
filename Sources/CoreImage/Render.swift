// The software renderer behind CIContext: an image's recipe is evaluated over a rectangle of whole pixels into
// premultiplied RGBA floats. Core Image's coordinates have y going up, so row 0 of a plane is its bottom row.
import Foundation
import CoreGraphics
import Rasterizer

/// A rectangle of whole pixels in Core Image's coordinates.
struct PixelRect: Equatable {
    var x: Int, y: Int, width: Int, height: Int
    var maxX: Int { x + width }
    var maxY: Int { y + height }
    var isEmpty: Bool { width <= 0 || height <= 0 }

    init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x; self.y = y; self.width = max(0, width); self.height = max(0, height)
    }

    /// The pixels the rectangle touches; nil for an infinite or null one.
    init?(covering r: CGRect) {
        guard !r.isNull, !r.isInfinite, r.minX.isFinite, r.maxX.isFinite, r.minY.isFinite, r.maxY.isFinite else { return nil }
        let x0 = Int((r.minX + 1e-6).rounded(.down)), y0 = Int((r.minY + 1e-6).rounded(.down))
        let x1 = Int((r.maxX - 1e-6).rounded(.up)), y1 = Int((r.maxY - 1e-6).rounded(.up))
        self.init(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    func intersection(_ o: PixelRect) -> PixelRect {
        let x0 = max(x, o.x), y0 = max(y, o.y)
        return PixelRect(x: x0, y: y0, width: min(maxX, o.maxX) - x0, height: min(maxY, o.maxY) - y0)
    }

    func insetBy(_ d: Int) -> PixelRect { PixelRect(x: x + d, y: y + d, width: width - 2 * d, height: height - 2 * d) }

    /// Limited to an image extent (which may be infinite).
    func clipped(to extent: CGRect) -> PixelRect {
        if extent.isInfinite { return self }
        guard let e = PixelRect(covering: extent) else { return PixelRect(x: x, y: y, width: 0, height: 0) }
        return intersection(e)
    }
}

/// Premultiplied RGBA floats over a pixel rectangle, bottom row first.
struct Plane {
    var rect: PixelRect
    var data: [Float]

    init(rect: PixelRect) {
        self.rect = rect
        data = [Float](repeating: 0, count: max(0, rect.width * rect.height * 4))
    }

    @inline(__always) func index(_ x: Int, _ y: Int) -> Int { ((y - rect.y) * rect.width + (x - rect.x)) * 4 }

    @inline(__always) func pixel(_ x: Int, _ y: Int) -> SIMD4<Float> {
        guard x >= rect.x, x < rect.maxX, y >= rect.y, y < rect.maxY else { return .zero }
        let i = index(x, y)
        return SIMD4(data[i], data[i + 1], data[i + 2], data[i + 3])
    }

    @inline(__always) mutating func set(_ x: Int, _ y: Int, _ c: SIMD4<Float>) {
        let i = index(x, y)
        data[i] = c.x; data[i + 1] = c.y; data[i + 2] = c.z; data[i + 3] = c.w
    }

    /// Bilinear at a point in Core Image's coordinates (pixel centers at half-integers); clear outside.
    func bilinear(_ px: Double, _ py: Double) -> SIMD4<Float> {
        let fx = px - 0.5, fy = py - 0.5
        let x0 = Int(fx.rounded(.down)), y0 = Int(fy.rounded(.down))
        let tx = Float(fx - Double(x0)), ty = Float(fy - Double(y0))
        let a = pixel(x0, y0), b = pixel(x0 + 1, y0), c = pixel(x0, y0 + 1), d = pixel(x0 + 1, y0 + 1)
        let bottom = a + (b - a) * tx, top = c + (d - c) * tx
        return bottom + (top - bottom) * ty
    }

    func nearest(_ px: Double, _ py: Double) -> SIMD4<Float> {
        pixel(Int(px.rounded(.down)), Int(py.rounded(.down)))
    }

    /// The part over `r` (which must lie inside).
    func cropped(to r: PixelRect) -> Plane {
        if r == rect { return self }
        var out = Plane(rect: r)
        guard !r.isEmpty else { return out }
        for y in r.y..<r.maxY {
            let src = index(r.x, y), dst = out.index(r.x, y)
            out.data.replaceSubrange(dst..<(dst + r.width * 4), with: data[src..<(src + r.width * 4)])
        }
        return out
    }
}

enum Sampling { case linear, nearest }

/// What an image is: a source and the operations on it, evaluated when a context renders it.
indirect enum Recipe {
    case empty
    case bitmap(CGImage)
    case color(SIMD4<Float>)
    case clamp(Recipe, CGRect)
    case crop(Recipe, CGRect)
    case transform(Recipe, CGAffineTransform, highQuality: Bool)
    case blur(Recipe, sigma: Double)
    /// Saturation, brightness and contrast.
    case colorControls(Recipe, saturation: Float, brightness: Float, contrast: Float)
    /// Each output channel is the dot product of the unpremultiplied input with a row, plus the bias.
    case colorMatrix(Recipe, r: SIMD4<Float>, g: SIMD4<Float>, b: SIMD4<Float>, a: SIMD4<Float>, bias: SIMD4<Float>)
    /// Multiplies colors by 2^ev.
    case exposure(Recipe, ev: Float)
    case invert(Recipe)
    case sourceOver(Recipe, Recipe)
    case sampling(Recipe, Sampling)
    case alphaOne(Recipe)
    case premultiply(Recipe)
    case unpremultiply(Recipe)
    /// To CIE L*a*b* (`toLab`) or back.
    case lab(Recipe, toLab: Bool)
    /// A built-in blend kernel: foreground, background.
    case blend(Recipe, Recipe, BlendMode)
    /// Pixels already rendered (an accumulator's, a processor kernel's).
    case pixels(Plane)
    /// One of an image processor kernel's outputs.
    case processor(ProcessorNode, output: Int)
    /// A function of each pixel's unpremultiplied color; the result is clamped to 0...1 and premultiplied.
    case pointwise(Recipe, (SIMD4<Float>) -> SIMD4<Float>)
    /// A premultiplied color for each pixel center (in Core Image's coordinates), over an infinite extent.
    case generator((Double, Double) -> SIMD4<Float>)
    /// An operation on a whole plane: it gets the source over the region asked for grown by `reach` pixels, and
    /// returns a plane over that same rectangle. `grows` widens the extent by `reach` (blurs, dilation).
    case planeOperation(Recipe, reach: Int, grows: Bool, (Plane) -> Plane)
    /// A function of several images' premultiplied colors at each pixel, over `extent` (nil: their union).
    case combine([Recipe], extent: CGRect?, ([SIMD4<Float>]) -> SIMD4<Float>)

    /// The sampling the image itself asks for (`samplingNearest()`, `samplingLinear()`), through crops and clamps,
    /// which an operation that resamples it uses.
    var ownSampling: Sampling? {
        switch self {
        case .sampling(_, let mode): return mode
        case .crop(let child, _), .clamp(let child, _): return child.ownSampling
        default: return nil
        }
    }

    var extent: CGRect {
        switch self {
        case .empty: return .null
        case .bitmap(let cg): return CGRect(x: 0, y: 0, width: cg.width, height: cg.height)
        case .color: return .infinite
        case .clamp: return .infinite
        case .crop(let child, let rect):
            let e = child.extent
            if e.isInfinite { return rect.standardized }
            return e.intersection(rect)
        case .transform(let child, let t, _): return child.extent.applying(t)
        case .blur(let child, let sigma):
            let e = child.extent
            return e.isInfinite || e.isNull ? e : e.insetBy(dx: -CGFloat(sigma * 3), dy: -CGFloat(sigma * 3))
        case .colorControls(let child, _, _, _), .exposure(let child, _), .invert(let child), .sampling(let child, _),
             .alphaOne(let child), .colorMatrix(let child, _, _, _, _, _), .premultiply(let child), .unpremultiply(let child),
             .lab(let child, _):
            return child.extent
        case .pixels(let plane):
            return CGRect(x: plane.rect.x, y: plane.rect.y, width: plane.rect.width, height: plane.rect.height)
        case .processor(let node, let output):
            return node.extents[output]
        case .pointwise(let child, _):
            return child.extent
        case .generator:
            return .infinite
        case .planeOperation(let child, let reach, let grows, _):
            let e = child.extent
            return !grows || e.isInfinite || e.isNull ? e : e.insetBy(dx: -CGFloat(reach), dy: -CGFloat(reach))
        case .combine(let inputs, let extent, _):
            if let extent { return extent }
            return inputs.reduce(CGRect.null) { a, input in
                let b = input.extent
                if a.isNull { return b }
                if b.isNull { return a }
                return a.isInfinite || b.isInfinite ? .infinite : a.union(b)
            }
        case .sourceOver(let top, let bottom), .blend(let top, let bottom, _):
            let a = top.extent, b = bottom.extent
            if a.isNull { return b }
            if b.isNull { return a }
            if a.isInfinite || b.isInfinite { return .infinite }
            return a.union(b)
        }
    }

    /// The image over `r`, clear outside its extent.
    func render(_ r: PixelRect, sampling: Sampling = .linear) -> Plane {
        guard !r.isEmpty else { return Plane(rect: r) }
        switch self {
        case .empty:
            return Plane(rect: r)

        case .bitmap(let cg):
            var out = Plane(rect: r)
            let bitmap = cg.bitmap, w = bitmap.width, h = bitmap.height
            let inside = r.intersection(PixelRect(x: 0, y: 0, width: w, height: h))
            guard !inside.isEmpty else { return out }
            bitmap.pixels.withUnsafeBufferPointer { px in
                for y in inside.y..<inside.maxY {
                    let row = h - 1 - y
                    for x in inside.x..<inside.maxX {
                        let s = (row * w + x) * 4
                        out.set(x, y, SIMD4(Float(px[s]), Float(px[s + 1]), Float(px[s + 2]), Float(px[s + 3])) * (1 / 255))
                    }
                }
            }
            return out

        case .color(let c):
            var out = Plane(rect: r)
            for i in stride(from: 0, to: out.data.count, by: 4) {
                out.data[i] = c.x; out.data[i + 1] = c.y; out.data[i + 2] = c.z; out.data[i + 3] = c.w
            }
            return out

        case .clamp(let child, let rect):
            // Each pixel reads the nearest pixel inside the rectangle.
            guard let box = PixelRect(covering: rect), !box.isEmpty else { return Plane(rect: r) }
            func clampX(_ x: Int) -> Int { min(max(x, box.x), box.maxX - 1) }
            func clampY(_ y: Int) -> Int { min(max(y, box.y), box.maxY - 1) }
            let needX0 = clampX(r.x), needX1 = clampX(r.maxX - 1), needY0 = clampY(r.y), needY1 = clampY(r.maxY - 1)
            let source = child.render(PixelRect(x: needX0, y: needY0, width: needX1 - needX0 + 1, height: needY1 - needY0 + 1), sampling: sampling)
            var out = Plane(rect: r)
            for y in r.y..<r.maxY {
                let sy = clampY(y)
                for x in r.x..<r.maxX { out.set(x, y, source.pixel(clampX(x), sy)) }
            }
            return out

        case .crop(let child, let rect):
            let region = r.clipped(to: rect.standardized.integral)
            var out = Plane(rect: r)
            guard !region.isEmpty else { return out }
            let source = child.render(region, sampling: sampling)
            for y in region.y..<region.maxY {
                for x in region.x..<region.maxX { out.set(x, y, source.pixel(x, y)) }
            }
            return out

        case .transform(let child, let t, let highQuality):
            // `samplingNearest()` (or `samplingLinear()`) on the image being transformed picks how it's resampled.
            return Self.transformed(child, t, highQuality: highQuality, r, sampling: child.ownSampling ?? sampling)

        case .blur(let child, let sigma):
            guard sigma > 0.01 else { return child.render(r, sampling: sampling) }
            let reach = Int((sigma * 3).rounded(.up)) + 1
            let source = child.render(r.insetBy(-reach), sampling: sampling)
            return Self.gaussian(source, sigma: sigma).cropped(to: r)

        case .colorControls(let child, let saturation, let brightness, let contrast):
            return child.render(r, sampling: sampling).mapColors { c in
                guard c.w > 0 else { return c }
                var rgb = SIMD3(c.x, c.y, c.z) / c.w
                let luma = (rgb * SIMD3(0.2125, 0.7154, 0.0721)).sum()
                rgb = SIMD3(repeating: luma) + (rgb - SIMD3(repeating: luma)) * saturation
                rgb += SIMD3(repeating: brightness)
                rgb = (rgb - SIMD3(repeating: 0.5)) * contrast + SIMD3(repeating: 0.5)
                rgb = simd_clamp(rgb, .zero, SIMD3(repeating: 1))
                return SIMD4(rgb * c.w, c.w)
            }

        case .colorMatrix(let child, let mr, let mg, let mb, let ma, let bias):
            return child.render(r, sampling: sampling).mapColors { c in
                let u = c.w > 0 ? SIMD4(c.x / c.w, c.y / c.w, c.z / c.w, c.w) : .zero
                var o = SIMD4((u * mr).sum(), (u * mg).sum(), (u * mb).sum(), (u * ma).sum()) + bias
                o = simd_clamp(o, .zero, SIMD4(repeating: 1))
                return SIMD4(o.x * o.w, o.y * o.w, o.z * o.w, o.w)
            }

        case .exposure(let child, let ev):
            let k = Float(pow(2, Double(ev)))
            return child.render(r, sampling: sampling).mapColors { c in
                SIMD4(min(c.x * k, c.w), min(c.y * k, c.w), min(c.z * k, c.w), c.w)
            }

        case .invert(let child):
            return child.render(r, sampling: sampling).mapColors { c in SIMD4(c.w - c.x, c.w - c.y, c.w - c.z, c.w) }

        case .sourceOver(let top, let bottom):
            let a = top.render(r, sampling: sampling), b = bottom.render(r, sampling: sampling)
            var out = Plane(rect: r)
            for i in stride(from: 0, to: out.data.count, by: 4) {
                let k = 1 - a.data[i + 3]
                for j in 0..<4 { out.data[i + j] = a.data[i + j] + b.data[i + j] * k }
            }
            return out

        case .sampling(let child, let mode):
            return child.render(r, sampling: mode)

        case .alphaOne(let child):
            return child.render(r, sampling: sampling).mapColors { c in
                c.w > 0 ? SIMD4(c.x / c.w, c.y / c.w, c.z / c.w, 1) : SIMD4(0, 0, 0, 1)
            }

        case .premultiply(let child):
            return child.render(r, sampling: sampling).mapColors { c in SIMD4(c.x * c.w, c.y * c.w, c.z * c.w, c.w) }

        case .unpremultiply(let child):
            return child.render(r, sampling: sampling).mapColors { c in
                c.w > 0 ? SIMD4(c.x / c.w, c.y / c.w, c.z / c.w, c.w) : .zero
            }

        case .lab(let child, let toLab):
            return child.render(r, sampling: sampling).mapColors { c in
                guard c.w > 0 else { return .zero }
                let u = SIMD3(c.x, c.y, c.z) / c.w
                let v = toLab ? LabColor.lab(fromRGB: u) : LabColor.rgb(fromLab: u)
                return SIMD4(v * c.w, c.w)
            }

        case .blend(let top, let bottom, let mode):
            let a = top.render(r, sampling: sampling), b = bottom.render(r, sampling: sampling)
            var out = Plane(rect: r)
            for i in stride(from: 0, to: out.data.count, by: 4) {
                let c = mode.blend(SIMD4(a.data[i], a.data[i + 1], a.data[i + 2], a.data[i + 3]),
                                   SIMD4(b.data[i], b.data[i + 1], b.data[i + 2], b.data[i + 3]))
                out.data[i] = c.x; out.data[i + 1] = c.y; out.data[i + 2] = c.z; out.data[i + 3] = c.w
            }
            return out

        case .pixels(let plane):
            if plane.rect == r { return plane }
            var out = Plane(rect: r)
            let inside = r.intersection(plane.rect)
            guard !inside.isEmpty else { return out }
            for y in inside.y..<inside.maxY {
                for x in inside.x..<inside.maxX { out.set(x, y, plane.pixel(x, y)) }
            }
            return out

        case .processor(let node, let output):
            return node.render(output: output, r)

        case .pointwise(let child, let f):
            return child.render(r, sampling: sampling).mapColors { c in
                guard c.w > 0 else { return .zero }
                let o = simd_clamp(f(SIMD4(c.x / c.w, c.y / c.w, c.z / c.w, c.w)), .zero, SIMD4(repeating: 1))
                return SIMD4(o.x * o.w, o.y * o.w, o.z * o.w, o.w)
            }

        case .generator(let f):
            var out = Plane(rect: r)
            for y in r.y..<r.maxY {
                for x in r.x..<r.maxX { out.set(x, y, f(Double(x) + 0.5, Double(y) + 0.5)) }
            }
            return out

        case .planeOperation(let child, let reach, _, let f):
            let region = r.clipped(to: extent)
            guard !region.isEmpty else { return Plane(rect: r) }
            let result = f(child.render(region.insetBy(-reach), sampling: sampling))
            var out = Plane(rect: r)
            for y in region.y..<region.maxY {
                for x in region.x..<region.maxX { out.set(x, y, result.pixel(x, y)) }
            }
            return out

        case .combine(let inputs, _, let f):
            let region = r.clipped(to: extent)
            var out = Plane(rect: r)
            guard !region.isEmpty else { return out }
            let planes = inputs.map { $0.render(region, sampling: sampling) }
            for y in region.y..<region.maxY {
                for x in region.x..<region.maxX { out.set(x, y, f(planes.map { $0.pixel(x, y) })) }
            }
            return out
        }
    }

    // MARK: Resampling

    private static func transformed(_ child: Recipe, _ t: CGAffineTransform, highQuality: Bool, _ r: PixelRect, sampling: Sampling) -> Plane {
        var out = Plane(rect: r)
        let det = t.a * t.d - t.b * t.c
        guard det != 0, det.isFinite else { return out }
        let inv = t.inverted()
        // The child's pixels the output needs: the region mapped back, plus a pixel for filtering.
        let back = CGRect(x: r.x, y: r.y, width: r.width, height: r.height).applying(inv)
        guard var need = PixelRect(covering: back) else { return out }
        need = need.insetBy(-2).clipped(to: child.extent)
        guard !need.isEmpty else { return out }
        // A large source (a full-size photo being scaled down) is rendered a band of output rows at a time, so
        // only part of it is held as floats at once.
        let bandLimit = 1 << 22
        if need.width * need.height > bandLimit, r.height > 1 {
            let bands = min(r.height, (need.width * need.height + bandLimit - 1) / bandLimit)
            let rows = (r.height + bands - 1) / bands
            var y = r.y
            while y < r.maxY {
                let band = PixelRect(x: r.x, y: y, width: r.width, height: min(rows, r.maxY - y))
                let part = transformed(child, t, highQuality: highQuality, band, sampling: sampling)
                let dst = out.index(r.x, y)
                out.data.replaceSubrange(dst..<(dst + part.data.count), with: part.data)
                y += band.height
            }
            return out
        }
        let source = child.render(need, sampling: sampling)
        // Shrinking by more than half averages several samples a pixel, so detail doesn't alias.
        let sx = Double(hypot(t.a, t.b)), sy = Double(hypot(t.c, t.d))
        let nx = highQuality || sampling == .linear ? min(8, max(1, Int((1 / sx).rounded(.up)))) : 1
        let ny = highQuality || sampling == .linear ? min(8, max(1, Int((1 / sy).rounded(.up)))) : 1
        let a = Double(inv.a), b = Double(inv.b), c = Double(inv.c), d = Double(inv.d), tx = Double(inv.tx), ty = Double(inv.ty)
        let weight = 1 / Float(nx * ny)
        for y in r.y..<r.maxY {
            for x in r.x..<r.maxX {
                var sum = SIMD4<Float>.zero
                for j in 0..<ny {
                    let py = Double(y) + (Double(j) + 0.5) / Double(ny)
                    for i in 0..<nx {
                        let px = Double(x) + (Double(i) + 0.5) / Double(nx)
                        let qx = a * px + c * py + tx, qy = b * px + d * py + ty
                        sum += sampling == .nearest ? source.nearest(qx, qy) : source.bilinear(qx, qy)
                    }
                }
                out.set(x, y, sum * weight)
            }
        }
        return out
    }

    // MARK: Blur

    /// A Gaussian blur: an exact kernel for small radii, three box blurs (which approach it) for large ones.
    static func gaussian(_ plane: Plane, sigma: Double) -> Plane {
        var p = plane
        if sigma <= 3 {
            let radius = Int((sigma * 3).rounded(.up))
            var kernel = (-radius...radius).map { Float(exp(-Double($0 * $0) / (2 * sigma * sigma))) }
            let total = kernel.reduce(0, +)
            kernel = kernel.map { $0 / total }
            p = convolve(p, kernel, horizontal: true)
            p = convolve(p, kernel, horizontal: false)
        } else {
            for size in boxSizes(sigma: sigma) {
                p = box(p, radius: (size - 1) / 2, horizontal: true)
                p = box(p, radius: (size - 1) / 2, horizontal: false)
            }
        }
        return p
    }

    private static func convolve(_ p: Plane, _ kernel: [Float], horizontal: Bool) -> Plane {
        var out = Plane(rect: p.rect)
        let radius = kernel.count / 2, w = p.rect.width, h = p.rect.height
        p.data.withUnsafeBufferPointer { src in
            out.data.withUnsafeMutableBufferPointer { dst in
                for y in 0..<h {
                    for x in 0..<w {
                        var s = SIMD4<Float>.zero
                        for k in 0..<kernel.count {
                            let xx = horizontal ? x + k - radius : x, yy = horizontal ? y : y + k - radius
                            guard xx >= 0, xx < w, yy >= 0, yy < h else { continue }
                            let i = (yy * w + xx) * 4
                            s += SIMD4(src[i], src[i + 1], src[i + 2], src[i + 3]) * kernel[k]
                        }
                        let o = (y * w + x) * 4
                        dst[o] = s.x; dst[o + 1] = s.y; dst[o + 2] = s.z; dst[o + 3] = s.w
                    }
                }
            }
        }
        return out
    }

    /// Box widths whose three passes approximate a Gaussian of `sigma`.
    private static func boxSizes(sigma: Double) -> [Int] {
        let ideal = (12 * sigma * sigma / 3 + 1).squareRoot()
        var lower = Int(ideal.rounded(.down))
        if lower % 2 == 0 { lower -= 1 }
        let upper = lower + 2
        let m = Int(((12 * sigma * sigma - 3 * Double(lower * lower) - 12 * Double(lower) - 9) / (-4 * Double(lower) - 4)).rounded())
        return (0..<3).map { $0 < m ? lower : upper }
    }

    /// A running-sum box blur: pixels outside the plane count as clear.
    static func box(_ p: Plane, radius: Int, horizontal: Bool) -> Plane {
        var out = Plane(rect: p.rect)
        let w = p.rect.width, h = p.rect.height
        let lines = horizontal ? h : w, length = horizontal ? w : h
        let scale = 1 / Float(2 * radius + 1)
        p.data.withUnsafeBufferPointer { src in
            out.data.withUnsafeMutableBufferPointer { dst in
                func at(_ line: Int, _ k: Int) -> Int { horizontal ? (line * w + k) * 4 : (k * w + line) * 4 }
                func read(_ line: Int, _ k: Int) -> SIMD4<Float> {
                    guard k >= 0, k < length else { return .zero }
                    let i = at(line, k)
                    return SIMD4(src[i], src[i + 1], src[i + 2], src[i + 3])
                }
                for line in 0..<lines {
                    var sum = SIMD4<Float>.zero
                    for k in -radius...radius { sum += read(line, k) }
                    for k in 0..<length {
                        let o = at(line, k), v = sum * scale
                        dst[o] = v.x; dst[o + 1] = v.y; dst[o + 2] = v.z; dst[o + 3] = v.w
                        sum += read(line, k + radius + 1) - read(line, k - radius)
                    }
                }
            }
        }
        return out
    }
}

extension Plane {
    func mapColors(_ f: (SIMD4<Float>) -> SIMD4<Float>) -> Plane {
        var out = self
        for i in stride(from: 0, to: data.count, by: 4) {
            let c = f(SIMD4(data[i], data[i + 1], data[i + 2], data[i + 3]))
            out.data[i] = c.x; out.data[i + 1] = c.y; out.data[i + 2] = c.z; out.data[i + 3] = c.w
        }
        return out
    }

    /// 8-bit premultiplied RGBA, top row first, as CGImage holds it.
    func bitmap() -> Bitmap {
        let w = rect.width, h = rect.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        data.withUnsafeBufferPointer { src in
            for row in 0..<h {
                let y = h - 1 - row
                for x in 0..<w {
                    let s = (y * w + x) * 4, d = (row * w + x) * 4
                    let a = max(0, min(1, src[s + 3]))
                    pixels[d + 3] = UInt8(a * 255 + 0.5)
                    for k in 0..<3 { pixels[d + k] = UInt8(max(0, min(a, src[s + k])) * 255 + 0.5) }
                }
            }
        }
        return Bitmap(width: w, height: h, pixels: pixels)
    }
}

@inline(__always) func simd_clamp<V: SIMD>(_ v: V, _ lo: V, _ hi: V) -> V where V.Scalar: FloatingPoint {
    v.replacing(with: lo, where: v .< lo).replacing(with: hi, where: v .> hi)
}
