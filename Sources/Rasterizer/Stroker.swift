public enum LineCap: Sendable { case butt, round, square }
public enum LineJoin: Sendable { case miter, round, bevel }

public struct StrokeStyle: Sendable {
    public var width: Float
    public var cap: LineCap
    public var join: LineJoin
    public var miterLimit: Float
    public var dashes: [Float]
    public var dashPhase: Float

    public init(width: Float, cap: LineCap = .butt, join: LineJoin = .miter, miterLimit: Float = 10,
                dashes: [Float] = [], dashPhase: Float = 0) {
        self.width = width; self.cap = cap; self.join = join; self.miterLimit = miterLimit
        self.dashes = dashes; self.dashPhase = dashPhase
    }
}

/// Turns a stroked path into polygons to fill with the non-zero rule.
///
/// Each segment becomes a quad, each join and cap its own small polygon; all are oriented the same way,
/// so their non-zero union is the stroke's outline without having to compute that outline.
public enum Stroker {
    public static func polygons(for path: Path, style: StrokeStyle, tolerance: Float = 0.2) -> [[Point]] {
        let h = style.width / 2
        guard h > 0 else { return [] }
        var result: [[Point]] = []
        var lines = path.flattened(tolerance: tolerance)
        if !style.dashes.isEmpty, style.dashes.contains(where: { $0 > 0 }) {
            lines = lines.flatMap { dash($0.points, closed: $0.closed, pattern: style.dashes, phase: style.dashPhase) }
        }
        for (raw, closed) in lines {
            var pts: [Point] = []
            for p in raw where pts.last.map({ ($0 - p).length > 1e-4 }) ?? true { pts.append(p) }
            if closed, pts.count > 2, (pts[0] - pts[pts.count - 1]).length < 1e-4 { pts.removeLast() }
            if pts.count == 1 {
                if style.cap == .round { result.append(circle(pts[0], radius: h)) }
                if style.cap == .square {
                    let p = pts[0]
                    result.append([Point(p.x - h, p.y - h), Point(p.x + h, p.y - h), Point(p.x + h, p.y + h), Point(p.x - h, p.y + h)])
                }
                continue
            }
            let count = closed ? pts.count : pts.count - 1
            for i in 0..<count {
                var a = pts[i], b = pts[(i + 1) % pts.count]
                let dir = (b - a).normalized
                if !closed && style.cap == .square {
                    if i == 0 { a = a - dir * h }
                    if i == count - 1 { b = b + dir * h }
                }
                let n = dir.perpendicular * h
                result.append(oriented([a + n, b + n, b - n, a - n]))
            }
            // Joins.
            let joinIndices = closed ? Array(0..<pts.count) : Array(1..<(pts.count - 1))
            for i in joinIndices {
                let prev = pts[(i - 1 + pts.count) % pts.count], v = pts[i], next = pts[(i + 1) % pts.count]
                let d0 = (v - prev).normalized, d1 = (next - v).normalized
                let cross = d0.x * d1.y - d0.y * d1.x
                if abs(cross) < 1e-6 && (d0.x * d1.x + d0.y * d1.y) > 0 { continue }  // straight
                switch style.join {
                case .round:
                    result.append(circle(v, radius: h))
                case .bevel, .miter:
                    // The outer side is opposite the turn direction.
                    let side: Float = cross > 0 ? -1 : 1
                    let n0 = d0.perpendicular * (h * side), n1 = d1.perpendicular * (h * side)
                    result.append(oriented([v, v + n0, v + n1]))
                    if style.join == .miter {
                        let cosHalf = ((1 + (d0.x * d1.x + d0.y * d1.y)) / 2).squareRoot()
                        if cosHalf > 1e-4, 1 / cosHalf <= style.miterLimit {
                            let mid = (n0 + n1).normalized * (h / cosHalf)
                            result.append(oriented([v + n0, v + mid, v + n1, v]))
                        }
                    }
                }
            }
            if !closed && style.cap == .round {
                result.append(circle(pts[0], radius: h))
                result.append(circle(pts[pts.count - 1], radius: h))
            }
        }
        return result
    }

    static func circle(_ c: Point, radius r: Float) -> [Point] {
        let n = max(8, min(64, Int(r * 2)))
        return (0..<n).map { i in
            let t = Float(i) / Float(n) * 2 * Float.pi
            return Point(c.x + r * Self.cos(t), c.y + r * Self.sin(t))
        }
    }

    /// The polygon with positive signed area (so non-zero filling unions them).
    static func oriented(_ poly: [Point]) -> [Point] {
        var area: Float = 0
        for i in poly.indices {
            let a = poly[i], b = poly[(i + 1) % poly.count]
            area += a.x * b.y - b.x * a.y
        }
        return area < 0 ? poly.reversed() : poly
    }

    static func dash(_ pts: [Point], closed: Bool, pattern: [Float], phase: Float) -> [(points: [Point], closed: Bool)] {
        var points = pts
        if closed, let first = pts.first { points.append(first) }
        let total = pattern.reduce(0, +)
        guard total > 0 else { return [(pts, closed)] }
        var result: [(points: [Point], closed: Bool)] = []
        var index = 0
        var remaining = pattern[0]
        var on = true
        var offset = phase.truncatingRemainder(dividingBy: total)
        while offset > 0 {
            if offset >= remaining { offset -= remaining; index = (index + 1) % pattern.count; remaining = pattern[index]; on.toggle() }
            else { remaining -= offset; offset = 0 }
        }
        var current: [Point] = on ? [points[0]] : []
        for i in 0..<(points.count - 1) {
            var a = points[i]
            let b = points[i + 1]
            var segment = (b - a).length
            while segment > 0 {
                if remaining >= segment {
                    remaining -= segment
                    if on { current.append(b) }
                    segment = 0
                } else {
                    let p = a + (b - a).normalized * remaining
                    if on { current.append(p); result.append((current, false)); current = [] } else { current = [p] }
                    segment -= remaining
                    a = p
                    on.toggle()
                    index = (index + 1) % pattern.count
                    remaining = pattern[index]
                }
            }
        }
        if on, current.count > 1 { result.append((current, false)) }
        return result
    }

    // Foundation-free trigonometry (this module has no dependencies).
    static func sin(_ x: Float) -> Float { Self.cos(x - Float.pi / 2) }
    static func cos(_ x: Float) -> Float {
        var t = x.truncatingRemainder(dividingBy: 2 * Float.pi)
        if t < 0 { t += 2 * Float.pi }
        // Reduce to [0, π/2] and use a Taylor series there.
        var sign: Float = 1
        if t > Float.pi { t = 2 * Float.pi - t }
        if t > Float.pi / 2 { t = Float.pi - t; sign = -1 }
        let t2 = t * t
        let c = 1 - t2 / 2 + t2 * t2 / 24 - t2 * t2 * t2 / 720 + t2 * t2 * t2 * t2 / 40320 - t2 * t2 * t2 * t2 * t2 / 3628800
        return sign * c
    }
}
