import Rasterizer

/// The CPU side of a group's filters (`DrawGroup.Filter`), on premultiplied 8-bit pixels. `Shaders/quad.frag` does
/// the same on the GPU; keep the two in step.
public enum GroupFilters {
    /// Runs `filter` over `bitmap`.
    public static func apply(_ filter: DrawGroup.Filter, to bitmap: inout Bitmap) {
        switch filter {
        case .colorMatrix(let matrix): applyMatrix(matrix, to: &bitmap)
        case let .blur(sigma, opaque): blur(&bitmap, sigma: sigma, opaque: opaque)
        }
    }

    static func applyMatrix(_ matrix: ColorMatrix, to bitmap: inout Bitmap) {
        bitmap.pixels.withUnsafeMutableBufferPointer { px in
            for i in stride(from: 0, to: px.count, by: 4) {
                let c = SIMD4(Float(px[i]), Float(px[i + 1]), Float(px[i + 2]), Float(px[i + 3])) * (1 / 255)
                let out = matrix.applyPremultiplied(c) * 255 + 0.5
                px[i] = UInt8(out.x); px[i + 1] = UInt8(out.y); px[i + 2] = UInt8(out.z); px[i + 3] = UInt8(out.w)
            }
        }
    }

    /// The downsampling a blur of `sigma` pixels is done at, a power of two that leaves it 3 to 6 pixels, at most 8.
    /// The GPU halves its copy as many times.
    public static func blurFactor(sigma: Float) -> Int {
        sigma <= 6 ? 1 : sigma <= 12 ? 2 : sigma <= 24 ? 4 : 8
    }

    /// A normalized Gaussian kernel out to 3σ.
    static func kernel(sigma: Float) -> [Float] {
        let r = max(1, Int((sigma * 3).rounded(.up)))
        var k = (-r...r).map { i -> Float in SDF.exp(-Float(i * i) / (2 * sigma * sigma)) }
        let total = k.reduce(0, +)
        for i in k.indices { k[i] /= total }
        return k
    }

    /// A separable Gaussian blur of premultiplied pixels. Past the edges the image is clear, or (opaque) repeats its
    /// edge pixels; an opaque blur's result has alpha 1. Wide blurs run on a box-averaged copy and are filtered back up.
    static func blur(_ bitmap: inout Bitmap, sigma: Float, opaque: Bool) {
        let w = bitmap.width, h = bitmap.height
        guard w > 0, h > 0 else { return }
        if sigma > 0.01 {
            let f = blurFactor(sigma: sigma)
            let lw = (w + f - 1) / f, lh = (h + f - 1) / f
            var low = [SIMD4<Float>](repeating: .zero, count: lw * lh)
            bitmap.pixels.withUnsafeBufferPointer { px in
                for ly in 0..<lh {
                    for lx in 0..<lw {
                        var sum = SIMD4<Float>.zero
                        var n: Float = 0
                        for y in ly * f..<min(ly * f + f, h) {
                            for x in lx * f..<min(lx * f + f, w) {
                                let i = (y * w + x) * 4
                                sum += SIMD4(Float(px[i]), Float(px[i + 1]), Float(px[i + 2]), Float(px[i + 3]))
                                n += 1
                            }
                        }
                        low[ly * lw + lx] = sum / (n * 255)
                    }
                }
            }
            let k = kernel(sigma: sigma / Float(f))
            let r = k.count / 2
            var tmp = low
            for y in 0..<lh {
                for x in 0..<lw {
                    var acc = SIMD4<Float>.zero
                    for t in -r...r {
                        let sx = x + t
                        if sx < 0 || sx >= lw {
                            if opaque { acc += low[y * lw + min(max(sx, 0), lw - 1)] * k[t + r] }
                        } else {
                            acc += low[y * lw + sx] * k[t + r]
                        }
                    }
                    tmp[y * lw + x] = acc
                }
            }
            for y in 0..<lh {
                for x in 0..<lw {
                    var acc = SIMD4<Float>.zero
                    for t in -r...r {
                        let sy = y + t
                        if sy < 0 || sy >= lh {
                            if opaque { acc += tmp[min(max(sy, 0), lh - 1) * lw + x] * k[t + r] }
                        } else {
                            acc += tmp[sy * lw + x] * k[t + r]
                        }
                    }
                    low[y * lw + x] = acc
                }
            }
            bitmap.pixels.withUnsafeMutableBufferPointer { px in
                for y in 0..<h {
                    for x in 0..<w {
                        var c: SIMD4<Float>
                        if f == 1 {
                            c = low[y * lw + x]
                        } else {
                            // Bilinear from the low-resolution copy, clamped to it.
                            let fx = (Float(x) + 0.5) / Float(f) - 0.5, fy = (Float(y) + 0.5) / Float(f) - 0.5
                            let ix = Int(fx.rounded(.down)), iy = Int(fy.rounded(.down))
                            let wx = fx - Float(ix), wy = fy - Float(iy)
                            func at(_ x: Int, _ y: Int) -> SIMD4<Float> { low[min(max(y, 0), lh - 1) * lw + min(max(x, 0), lw - 1)] }
                            c = (at(ix, iy) * (1 - wx) + at(ix + 1, iy) * wx) * (1 - wy)
                                + (at(ix, iy + 1) * (1 - wx) + at(ix + 1, iy + 1) * wx) * wy
                        }
                        var out = c * 255 + 0.5
                        out = out.replacing(with: 0, where: out .< 0)
                        out = out.replacing(with: 255, where: out .> 255)
                        let i = (y * w + x) * 4
                        px[i] = UInt8(out.x); px[i + 1] = UInt8(out.y); px[i + 2] = UInt8(out.z); px[i + 3] = UInt8(out.w)
                    }
                }
            }
        }
        if opaque {
            bitmap.pixels.withUnsafeMutableBufferPointer { px in
                for i in stride(from: 3, to: px.count, by: 4) { px[i] = 255 }
            }
        }
    }
}
