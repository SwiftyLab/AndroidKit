/// Anti-aliased coverage of polygons, per pixel in `0...1`, for a `width`×`height` area.
///
/// Scanline algorithm: each pixel row is sampled at `subsamples` heights; at each, the polygon edges
/// crossing it give spans inside the fill rule, and each span adds its exact horizontal extent (with
/// fractional ends) to the row. That's exact horizontally and `subsamples`-level vertically.
public struct CoverageMask: Sendable {
    public let width: Int
    public let height: Int
    public var values: [Float]
    /// Rows that have any coverage, to skip empty ones when compositing.
    public var minY: Int
    public var maxY: Int

    public init(width: Int, height: Int, fill: Float = 0) {
        self.width = width
        self.height = height
        values = Array(repeating: fill, count: width * height)
        minY = fill > 0 ? 0 : height
        maxY = fill > 0 ? height - 1 : -1
    }

    public subscript(x x: Int, y y: Int) -> Float { values[y * width + x] }

    /// Multiplies by another mask (clip intersection).
    public mutating func intersect(_ other: CoverageMask) {
        precondition(other.width == width && other.height == height)
        for i in values.indices { values[i] *= other.values[i] }
        minY = max(minY, other.minY)
        maxY = min(maxY, other.maxY)
    }
}

public enum Coverage {
    public static let subsamples = 5

    private struct Edge {
        var x0: Float, y0: Float, x1: Float, y1: Float
        var winding: Int
        func x(at y: Float) -> Float { x0 + (y - y0) * (x1 - x0) / (y1 - y0) }
    }

    /// Coverage of closed polygons under `rule`.
    public static func mask(polygons: [[Point]], rule: FillRule, width: Int, height: Int) -> CoverageMask {
        var mask = CoverageMask(width: width, height: height)
        guard width > 0, height > 0 else { return mask }
        var edges: [Edge] = []
        for poly in polygons where poly.count > 2 {
            for i in poly.indices {
                let a = poly[i], b = poly[(i + 1) % poly.count]
                if a.y == b.y || !a.x.isFinite || !a.y.isFinite || !b.x.isFinite || !b.y.isFinite { continue }
                if a.y < b.y {
                    edges.append(Edge(x0: a.x, y0: a.y, x1: b.x, y1: b.y, winding: 1))
                } else {
                    edges.append(Edge(x0: b.x, y0: b.y, x1: a.x, y1: a.y, winding: -1))
                }
            }
        }
        guard !edges.isEmpty else { return mask }
        edges.sort { $0.y0 < $1.y0 }
        let top = max(0, Int(edges.map(\.y0).min()!.rounded(.down)))
        let bottom = min(height - 1, Int(edges.map(\.y1).max()!.rounded(.up)))
        guard top <= bottom else { return mask }

        let n = subsamples
        let weight = 1 / Float(n)
        var active: [Edge] = []
        var next = 0
        var crossings: [(x: Float, w: Int)] = []
        crossings.reserveCapacity(64)
        var row = [Float](repeating: 0, count: width)
        for y in top...bottom {
            for i in row.indices { row[i] = 0 }
            var touched = false
            for s in 0..<n {
                let sy = Float(y) + (Float(s) + 0.5) * weight
                while next < edges.count && edges[next].y0 <= sy { active.append(edges[next]); next += 1 }
                active.removeAll { $0.y1 <= sy }
                crossings.removeAll(keepingCapacity: true)
                for e in active where e.y0 <= sy && e.y1 > sy {
                    crossings.append((e.x(at: sy), e.winding))
                }
                guard crossings.count > 1 else { continue }
                crossings.sort { $0.x < $1.x }
                var winding = 0
                for i in 0..<(crossings.count - 1) {
                    winding += crossings[i].w
                    let inside = rule == .nonZero ? winding != 0 : winding & 1 != 0
                    if inside {
                        addSpan(&row, from: crossings[i].x, to: crossings[i + 1].x, weight: weight)
                        touched = true
                    }
                }
            }
            if touched {
                let base = y * width
                for x in 0..<width where row[x] > 0 { mask.values[base + x] = min(1, row[x]) }
                mask.minY = min(mask.minY, y)
                mask.maxY = max(mask.maxY, y)
            }
        }
        return mask
    }

    private static func addSpan(_ row: inout [Float], from xa: Float, to xb: Float, weight: Float) {
        let w = row.count
        let a = max(0, xa), b = min(Float(w), xb)
        guard b > a else { return }
        let ia = Int(a), ib = Int(b)
        if ia == ib {
            if ia < w { row[ia] += (b - a) * weight }
            return
        }
        row[ia] += (Float(ia + 1) - a) * weight
        if ia + 1 < ib {
            for i in (ia + 1)..<ib { row[i] += weight }
        }
        if ib < w { row[ib] += (b - Float(ib)) * weight }
    }

    /// Coverage of a path filled under `rule`.
    public static func mask(path: Path, rule: FillRule, width: Int, height: Int, tolerance: Float = 0.2) -> CoverageMask {
        mask(polygons: path.flattened(tolerance: tolerance).map(\.points), rule: rule, width: width, height: height)
    }
}
