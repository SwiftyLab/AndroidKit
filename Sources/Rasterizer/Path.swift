// A small, dependency-free 2D rasterizer: anti-aliased path filling and stroking into premultiplied
// RGBA8 bitmaps. CoreGraphics' CGContext draws through it; everything here is in device pixels.

public struct Point: Hashable, Sendable {
    public var x: Float
    public var y: Float
    public init(_ x: Float, _ y: Float) { self.x = x; self.y = y }

    static func + (a: Point, b: Point) -> Point { Point(a.x + b.x, a.y + b.y) }
    static func - (a: Point, b: Point) -> Point { Point(a.x - b.x, a.y - b.y) }
    static func * (a: Point, s: Float) -> Point { Point(a.x * s, a.y * s) }
    var length: Float { (x * x + y * y).squareRoot() }
    var normalized: Point { let l = length; return l > 0 ? Point(x / l, y / l) : Point(0, 0) }
    /// Rotated 90° counter-clockwise (in y-down space, clockwise on screen).
    var perpendicular: Point { Point(-y, x) }
}

/// An affine transform `x' = a·x + c·y + tx`, `y' = b·x + d·y + ty`, as in CoreGraphics.
public struct Transform: Hashable, Sendable {
    public var a: Float, b: Float, c: Float, d: Float, tx: Float, ty: Float
    public init(a: Float, b: Float, c: Float, d: Float, tx: Float, ty: Float) {
        self.a = a; self.b = b; self.c = c; self.d = d; self.tx = tx; self.ty = ty
    }
    public static let identity = Transform(a: 1, b: 0, c: 0, d: 1, tx: 0, ty: 0)
    public func apply(_ p: Point) -> Point { Point(a * p.x + c * p.y + tx, b * p.x + d * p.y + ty) }
    public var inverted: Transform {
        let det = a * d - b * c
        guard det != 0 else { return self }
        return Transform(a: d / det, b: -b / det, c: -c / det, d: a / det,
                         tx: (c * ty - d * tx) / det, ty: (b * tx - a * ty) / det)
    }
    /// How much the transform scales lengths, roughly (for stroke widths and flattening tolerance).
    public var scale: Float { ((abs(a * d - b * c))).squareRoot() }
}

public enum FillRule: Sendable { case nonZero, evenOdd }

/// A vector path: subpaths of lines and Bézier curves.
public struct Path: Sendable {
    public enum Element: Hashable, Sendable {
        case move(Point)
        case line(Point)
        case quad(Point, Point)
        case cubic(Point, Point, Point)
        case close
    }
    public var elements: [Element] = []
    public init() {}
    public init(_ elements: [Element]) { self.elements = elements }

    public mutating func move(to p: Point) { elements.append(.move(p)) }
    public mutating func line(to p: Point) { elements.append(.line(p)) }
    public mutating func quad(to p: Point, control: Point) { elements.append(.quad(control, p)) }
    public mutating func cubic(to p: Point, control1: Point, control2: Point) { elements.append(.cubic(control1, control2, p)) }
    public mutating func close() { elements.append(.close) }
    public var isEmpty: Bool { elements.isEmpty }

    public static func rect(x: Float, y: Float, width: Float, height: Float) -> Path {
        Path([.move(Point(x, y)), .line(Point(x + width, y)), .line(Point(x + width, y + height)),
              .line(Point(x, y + height)), .close])
    }

    /// An ellipse inscribed in the rect, as four cubic arcs.
    public static func ellipse(x: Float, y: Float, width: Float, height: Float) -> Path {
        let k: Float = 0.5522847498
        let rx = width / 2, ry = height / 2, cx = x + rx, cy = y + ry
        return Path([
            .move(Point(cx + rx, cy)),
            .cubic(Point(cx + rx, cy + ry * k), Point(cx + rx * k, cy + ry), Point(cx, cy + ry)),
            .cubic(Point(cx - rx * k, cy + ry), Point(cx - rx, cy + ry * k), Point(cx - rx, cy)),
            .cubic(Point(cx - rx, cy - ry * k), Point(cx - rx * k, cy - ry), Point(cx, cy - ry)),
            .cubic(Point(cx + rx * k, cy - ry), Point(cx + rx, cy - ry * k), Point(cx + rx, cy)),
            .close,
        ])
    }

    /// A rect with circular corners of `radius` (clamped to half the shorter side).
    public static func roundedRect(x: Float, y: Float, width: Float, height: Float, radius: Float) -> Path {
        let r = max(0, min(radius, min(width, height) / 2))
        if r == 0 { return rect(x: x, y: y, width: width, height: height) }
        let k: Float = 0.5522847498 * r
        let x1 = x + width, y1 = y + height
        return Path([
            .move(Point(x + r, y)),
            .line(Point(x1 - r, y)),
            .cubic(Point(x1 - r + k, y), Point(x1, y + r - k), Point(x1, y + r)),
            .line(Point(x1, y1 - r)),
            .cubic(Point(x1, y1 - r + k), Point(x1 - r + k, y1), Point(x1 - r, y1)),
            .line(Point(x + r, y1)),
            .cubic(Point(x + r - k, y1), Point(x, y1 - r + k), Point(x, y1 - r)),
            .line(Point(x, y + r)),
            .cubic(Point(x, y + r - k), Point(x + r - k, y), Point(x + r, y)),
            .close,
        ])
    }

    public func transformed(_ t: Transform) -> Path {
        Path(elements.map { e in
            switch e {
            case .move(let p): return .move(t.apply(p))
            case .line(let p): return .line(t.apply(p))
            case .quad(let c, let p): return .quad(t.apply(c), t.apply(p))
            case .cubic(let c1, let c2, let p): return .cubic(t.apply(c1), t.apply(c2), t.apply(p))
            case .close: return .close
            }
        })
    }

    /// Subpaths as polylines, curves split until within `tolerance` pixels. `closed` says whether the
    /// subpath ended with `close` (fills treat every subpath as closed).
    public func flattened(tolerance: Float = 0.2) -> [(points: [Point], closed: Bool)] {
        var result: [(points: [Point], closed: Bool)] = []
        var current: [Point] = []
        var start = Point(0, 0)
        func finish(closed: Bool) {
            if current.count > 1 { result.append((current, closed)) }
            current = []
        }
        for e in elements {
            switch e {
            case .move(let p):
                finish(closed: false)
                current = [p]; start = p
            case .line(let p):
                if current.isEmpty { current = [start] }
                current.append(p)
            case .quad(let c, let p):
                if current.isEmpty { current = [start] }
                let p0 = current.last!
                let n = Self.segments(for: (c - p0).length + (p - c).length, tolerance: tolerance)
                for i in 1...n {
                    let t = Float(i) / Float(n), u = 1 - t
                    current.append(Point(u * u * p0.x + 2 * u * t * c.x + t * t * p.x,
                                         u * u * p0.y + 2 * u * t * c.y + t * t * p.y))
                }
            case .cubic(let c1, let c2, let p):
                if current.isEmpty { current = [start] }
                let p0 = current.last!
                let n = Self.segments(for: (c1 - p0).length + (c2 - c1).length + (p - c2).length, tolerance: tolerance)
                for i in 1...n {
                    let t = Float(i) / Float(n), u = 1 - t
                    let w0 = u * u * u, w1 = 3 * u * u * t, w2 = 3 * u * t * t, w3 = t * t * t
                    current.append(Point(w0 * p0.x + w1 * c1.x + w2 * c2.x + w3 * p.x,
                                         w0 * p0.y + w1 * c1.y + w2 * c2.y + w3 * p.y))
                }
            case .close:
                if !current.isEmpty { start = current[0] }
                finish(closed: true)
                current = []
            }
        }
        finish(closed: false)
        return result
    }

    private static func segments(for length: Float, tolerance: Float) -> Int {
        // Enough segments that each chord deviates less than `tolerance` from the curve, roughly.
        max(1, min(256, Int((length / max(tolerance, 0.01)).squareRoot().rounded(.up))))
    }
}
