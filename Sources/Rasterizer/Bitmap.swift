/// A premultiplied color with components in `0...1`.
public struct Color: Hashable, Sendable {
    public var r: Float, g: Float, b: Float, a: Float
    @inlinable public init(r: Float, g: Float, b: Float, a: Float) { self.r = r; self.g = g; self.b = b; self.a = a }
    /// From straight (non-premultiplied) components.
    @inlinable public init(straightR r: Float, g: Float, b: Float, a: Float) { self.init(r: r * a, g: g * a, b: b * a, a: a) }
    public static let clear = Color(r: 0, g: 0, b: 0, a: 0)
    public static let black = Color(r: 0, g: 0, b: 0, a: 1)
    public static let white = Color(r: 1, g: 1, b: 1, a: 1)
    @inlinable public func scaled(_ s: Float) -> Color { Color(r: r * s, g: g * s, b: b * s, a: a * s) }
}

public enum BlendMode: Sendable {
    case normal, copy, clear, sourceIn, sourceOut, sourceAtop, destinationOver, destinationIn, destinationOut,
         destinationAtop, xor, plusLighter, multiply, screen, darken, lighten
}

/// Pixels as premultiplied RGBA, 8 bits per channel, row-major, top row first. The layout Vulkan's
/// `R8G8B8A8_UNORM` textures and Android's `AImageDecoder` (with premultiplied alpha) use.
public struct Bitmap: Sendable {
    public let width: Int
    public let height: Int
    public var pixels: [UInt8]

    public init(width: Int, height: Int) {
        self.width = max(0, width)
        self.height = max(0, height)
        pixels = [UInt8](repeating: 0, count: self.width * self.height * 4)
    }

    public init(width: Int, height: Int, pixels: [UInt8]) {
        precondition(pixels.count == width * height * 4)
        self.width = width; self.height = height; self.pixels = pixels
    }

    public func color(x: Int, y: Int) -> Color {
        let i = (y * width + x) * 4
        return Color(r: Float(pixels[i]) / 255, g: Float(pixels[i + 1]) / 255, b: Float(pixels[i + 2]) / 255, a: Float(pixels[i + 3]) / 255)
    }

    @inline(__always)
    mutating func store(_ c: Color, at i: Int) {
        pixels[i] = UInt8(max(0, min(255, c.r * 255 + 0.5)))
        pixels[i + 1] = UInt8(max(0, min(255, c.g * 255 + 0.5)))
        pixels[i + 2] = UInt8(max(0, min(255, c.b * 255 + 0.5)))
        pixels[i + 3] = UInt8(max(0, min(255, c.a * 255 + 0.5)))
    }

    @inlinable @inline(__always)
    func load(at i: Int) -> Color {
        Color(r: Float(pixels[i]) * (1 / 255), g: Float(pixels[i + 1]) * (1 / 255),
              b: Float(pixels[i + 2]) * (1 / 255), a: Float(pixels[i + 3]) * (1 / 255))
    }

    public mutating func clear(to color: Color = .clear) {
        for i in stride(from: 0, to: pixels.count, by: 4) { store(color, at: i) }
    }

    /// Composites `source(x, y)` (premultiplied) wherever `mask` covers, scaled by coverage and `clip`.
    public mutating func composite(mask: CoverageMask, clip: CoverageMask? = nil, blend: BlendMode = .normal,
                                   source: (Int, Int) -> Color) {
        guard mask.width == width, mask.height == height, mask.minY <= mask.maxY else { return }
        let y0 = max(mask.minY, clip?.minY ?? 0), y1 = min(mask.maxY, clip?.maxY ?? height - 1)
        guard y0 <= y1 else { return }
        for y in y0...y1 {
            let row = y * width
            for x in 0..<width {
                var cov = mask.values[row + x]
                if let clip { cov *= clip.values[row + x] }
                if cov <= 0 { continue }
                let i = (row + x) * 4
                let src = source(x, y)
                store(Self.blend(src, load(at: i), coverage: cov, mode: blend), at: i)
            }
        }
    }

    /// Fills with a solid color.
    public mutating func fill(mask: CoverageMask, color: Color, clip: CoverageMask? = nil, blend: BlendMode = .normal) {
        composite(mask: mask, clip: clip, blend: blend) { _, _ in color }
    }

    /// Fills an upright rectangle, with the coverage `Coverage.mask` gives its outline: exact across,
    /// `Coverage.subsamples` levels down. Only its own pixels are visited.
    public mutating func fillRect(x0: Float, y0: Float, x1: Float, y1: Float, color: Color, clip: CoverageMask? = nil,
                                  blend: BlendMode = .normal) {
        let left = max(0, x0), right = min(Float(width), x1)
        let top = max(0, y0), bottom = min(Float(height), y1)
        guard right > left, bottom > top else { return }
        if let clip, clip.width != width || clip.height != height { return }
        let n = Coverage.subsamples
        let firstX = Int(left), lastX = min(width - 1, Int(right.rounded(.up)) - 1)
        let firstY = max(Int(top), clip?.minY ?? 0), lastY = min(Int(bottom.rounded(.up)) - 1, height - 1, clip?.maxY ?? height - 1)
        guard firstX <= lastX, firstY <= lastY else { return }
        for y in firstY...lastY {
            var rows = 0
            for s in 0..<n {
                let sample = Float(y) + (Float(s) + 0.5) / Float(n)
                if sample >= y0 && sample < y1 { rows += 1 }
            }
            guard rows > 0 else { continue }
            let down = Float(rows) / Float(n)
            for x in firstX...lastX {
                var cov = min(1, down * (min(right, Float(x + 1)) - max(left, Float(x))))
                if let clip { cov *= clip.values[y * width + x] }
                if cov <= 0 { continue }
                let i = (y * width + x) * 4
                store(Self.blend(color, load(at: i), coverage: cov, mode: blend), at: i)
            }
        }
    }

    /// Draws `image` through `transform` (image pixel space → this bitmap's pixel space), bilinear-filtered.
    public mutating func draw(_ image: Bitmap, transform: Transform, alpha: Float = 1, clip: CoverageMask? = nil,
                              blend: BlendMode = .normal, smooth: Bool = true) {
        let w = Float(image.width), h = Float(image.height)
        let corners = [Point(0, 0), Point(w, 0), Point(w, h), Point(0, h)].map(transform.apply)
        let mask = Coverage.mask(polygons: [corners], rule: .nonZero, width: width, height: height)
        let inverse = transform.inverted
        composite(mask: mask, clip: clip, blend: blend) { x, y in
            let p = inverse.apply(Point(Float(x) + 0.5, Float(y) + 0.5))
            return (smooth ? image.sampleBilinear(p.x - 0.5, p.y - 0.5) : image.sampleNearest(p.x, p.y)).scaled(alpha)
        }
    }

    @inlinable public func sampleNearest(_ x: Float, _ y: Float) -> Color {
        let ix = max(0, min(width - 1, Int(x))), iy = max(0, min(height - 1, Int(y)))
        return load(at: (iy * width + ix) * 4)
    }

    @inlinable public func sampleBilinear(_ x: Float, _ y: Float) -> Color {
        let fx = x.rounded(.down), fy = y.rounded(.down)
        let tx = x - fx, ty = y - fy
        let x0 = max(0, min(width - 1, Int(fx))), x1 = max(0, min(width - 1, Int(fx) + 1))
        let y0 = max(0, min(height - 1, Int(fy))), y1 = max(0, min(height - 1, Int(fy) + 1))
        let c00 = load(at: (y0 * width + x0) * 4), c10 = load(at: (y0 * width + x1) * 4)
        let c01 = load(at: (y1 * width + x0) * 4), c11 = load(at: (y1 * width + x1) * 4)
        func mix(_ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float {
            (a * (1 - tx) + b * tx) * (1 - ty) + (c * (1 - tx) + d * tx) * ty
        }
        return Color(r: mix(c00.r, c10.r, c01.r, c11.r), g: mix(c00.g, c10.g, c01.g, c11.g),
                     b: mix(c00.b, c10.b, c01.b, c11.b), a: mix(c00.a, c10.a, c01.a, c11.a))
    }

    /// Porter-Duff and separable blend modes on premultiplied colors, with partial coverage.
    static func blend(_ s: Color, _ d: Color, coverage: Float, mode: BlendMode) -> Color {
        let result: Color
        switch mode {
        case .normal: result = Color(r: s.r + d.r * (1 - s.a), g: s.g + d.g * (1 - s.a), b: s.b + d.b * (1 - s.a), a: s.a + d.a * (1 - s.a))
        case .copy: result = s
        case .clear: result = .clear
        case .sourceIn: result = s.scaled(d.a)
        case .sourceOut: result = s.scaled(1 - d.a)
        case .sourceAtop: result = Color(r: s.r * d.a + d.r * (1 - s.a), g: s.g * d.a + d.g * (1 - s.a), b: s.b * d.a + d.b * (1 - s.a), a: d.a)
        case .destinationOver: result = Color(r: d.r + s.r * (1 - d.a), g: d.g + s.g * (1 - d.a), b: d.b + s.b * (1 - d.a), a: d.a + s.a * (1 - d.a))
        case .destinationIn: result = d.scaled(s.a)
        case .destinationOut: result = d.scaled(1 - s.a)
        case .destinationAtop: result = Color(r: d.r * s.a + s.r * (1 - d.a), g: d.g * s.a + s.g * (1 - d.a), b: d.b * s.a + s.b * (1 - d.a), a: s.a)
        case .xor: result = Color(r: s.r * (1 - d.a) + d.r * (1 - s.a), g: s.g * (1 - d.a) + d.g * (1 - s.a), b: s.b * (1 - d.a) + d.b * (1 - s.a), a: s.a + d.a - 2 * s.a * d.a)
        case .plusLighter: result = Color(r: min(1, s.r + d.r), g: min(1, s.g + d.g), b: min(1, s.b + d.b), a: min(1, s.a + d.a))
        case .multiply, .screen, .darken, .lighten:
            func f(_ sc: Float, _ dc: Float) -> Float {
                switch mode {
                case .multiply: return sc * dc + sc * (1 - d.a) + dc * (1 - s.a)
                case .screen: return sc + dc - sc * dc
                case .darken: return min(sc * d.a, dc * s.a) + sc * (1 - d.a) + dc * (1 - s.a)
                default: return max(sc * d.a, dc * s.a) + sc * (1 - d.a) + dc * (1 - s.a)
                }
            }
            result = Color(r: f(s.r, d.r), g: f(s.g, d.g), b: f(s.b, d.b), a: s.a + d.a * (1 - s.a))
        }
        if coverage >= 1 { return result }
        return Color(r: d.r + (result.r - d.r) * coverage, g: d.g + (result.g - d.g) * coverage,
                     b: d.b + (result.b - d.b) * coverage, a: d.a + (result.a - d.a) * coverage)
    }
}
