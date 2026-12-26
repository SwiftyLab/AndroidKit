import Foundation
import Rasterizer

// Android has no public CoreFoundation types; CoreGraphics API that takes them uses these.
public typealias CFString = String
public typealias CFArray = [Any]
public typealias CFDictionary = [AnyHashable: Any]
public typealias CFTypeRef = AnyObject

public enum CGLineCap: Int32, Sendable { case butt = 0, round, square }
public enum CGLineJoin: Int32, Sendable { case miter = 0, round, bevel }
public enum CGPathFillRule: Int, Sendable { case winding = 0, evenOdd }

public enum CGPathElementType: Int32, Sendable {
    case moveToPoint = 0, addLineToPoint, addQuadCurveToPoint, addCurveToPoint, closeSubpath
}

/// An immutable path. `CGMutablePath` adds the building methods.
public class CGPath: @unchecked Sendable, Hashable {
    public enum Element: Hashable, Sendable {
        case moveToPoint(CGPoint)
        case addLineToPoint(CGPoint)
        case addQuadCurveToPoint(control: CGPoint, end: CGPoint)
        case addCurveToPoint(control1: CGPoint, control2: CGPoint, end: CGPoint)
        case closeSubpath
    }

    public internal(set) var elements: [Element] = []
    var start: CGPoint = .zero

    init(elements: [Element]) { self.elements = elements }

    public convenience init(rect: CGRect, transform: UnsafePointer<CGAffineTransform>?) {
        let p = CGMutablePath()
        p.addRect(rect, transform: transform?.pointee ?? .identity)
        self.init(elements: p.elements)
    }
    public convenience init(ellipseIn rect: CGRect, transform: UnsafePointer<CGAffineTransform>?) {
        let p = CGMutablePath()
        p.addEllipse(in: rect, transform: transform?.pointee ?? .identity)
        self.init(elements: p.elements)
    }
    public convenience init(roundedRect rect: CGRect, cornerWidth: CGFloat, cornerHeight: CGFloat, transform: UnsafePointer<CGAffineTransform>?) {
        let p = CGMutablePath()
        p.addRoundedRect(in: rect, cornerWidth: cornerWidth, cornerHeight: cornerHeight, transform: transform?.pointee ?? .identity)
        self.init(elements: p.elements)
    }

    public var isEmpty: Bool { elements.isEmpty }
    public var currentPoint: CGPoint {
        switch elements.last {
        case .moveToPoint(let p)?, .addLineToPoint(let p)?: return p
        case .addQuadCurveToPoint(_, let p)?, .addCurveToPoint(_, _, let p)?: return p
        case .closeSubpath?: return start
        case nil: return .zero
        }
    }

    /// The bounding box of all points, control points included.
    public var boundingBox: CGRect {
        var pts: [CGPoint] = []
        for e in elements {
            switch e {
            case .moveToPoint(let p), .addLineToPoint(let p): pts.append(p)
            case .addQuadCurveToPoint(let c, let p): pts += [c, p]
            case .addCurveToPoint(let c1, let c2, let p): pts += [c1, c2, p]
            case .closeSubpath: break
            }
        }
        guard let first = pts.first else { return .null }
        var minX = first.x, minY = first.y, maxX = first.x, maxY = first.y
        for p in pts { minX = min(minX, p.x); minY = min(minY, p.y); maxX = max(maxX, p.x); maxY = max(maxY, p.y) }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
    public var boundingBoxOfPath: CGRect { boundingBox }

    public func copy() -> CGPath? { CGPath(elements: elements) }
    public func mutableCopy() -> CGMutablePath? { let p = CGMutablePath(); p.elements = elements; return p }
    public func copy(using transform: UnsafePointer<CGAffineTransform>?) -> CGPath? {
        guard let t = transform?.pointee else { return copy() }
        return CGPath(elements: elements.map { $0.applying(t) })
    }

    public func contains(_ point: CGPoint, using rule: CGPathFillRule = .winding, transform: CGAffineTransform = .identity) -> Bool {
        let polys = rasterizerPath(transform: transform).flattened(tolerance: 0.1).map(\.points)
        let p = Rasterizer.Point(Float(point.x), Float(point.y))
        var winding = 0
        for poly in polys {
            for i in poly.indices {
                let a = poly[i], b = poly[(i + 1) % poly.count]
                if (a.y <= p.y) != (b.y <= p.y) {
                    let x = a.x + (p.y - a.y) * (b.x - a.x) / (b.y - a.y)
                    if x > p.x { winding += a.y < b.y ? 1 : -1 }
                }
            }
        }
        return rule == .winding ? winding != 0 : winding & 1 != 0
    }

    /// Calls `block` with each element in turn. The element and its points are only valid during the call.
    public func applyWithBlock(_ block: (UnsafePointer<CGPathElement>) -> Void) {
        let points = UnsafeMutablePointer<CGPoint>.allocate(capacity: 3)
        points.initialize(repeating: .zero, count: 3)
        defer { points.deallocate() }
        for e in elements {
            var element = CGPathElement(e, points: points)
            withUnsafePointer(to: &element) { block($0) }
        }
    }

    /// Calls `function` with `info` and each element in turn. The element and its points are only valid during the
    /// call.
    public func apply(info: UnsafeMutableRawPointer?, function: CGPathApplierFunction) {
        applyWithBlock { function(info, $0) }
    }

    /// The path in the rasterizer's terms, through `transform`.
    public func rasterizerPath(transform: CGAffineTransform = .identity) -> Rasterizer.Path {
        var path = Rasterizer.Path()
        func p(_ q: CGPoint) -> Rasterizer.Point { let t = q.applying(transform); return .init(Float(t.x), Float(t.y)) }
        for e in elements {
            switch e {
            case .moveToPoint(let a): path.move(to: p(a))
            case .addLineToPoint(let a): path.line(to: p(a))
            case .addQuadCurveToPoint(let c, let a): path.quad(to: p(a), control: p(c))
            case .addCurveToPoint(let c1, let c2, let a): path.cubic(to: p(a), control1: p(c1), control2: p(c2))
            case .closeSubpath: path.close()
            }
        }
        return path
    }

    public static func == (a: CGPath, b: CGPath) -> Bool { a.elements == b.elements }
    public func hash(into h: inout Hasher) { h.combine(elements) }
}

// MARK: Stroked outlines

extension CGPath {
    /// The area the path covers when stroked with these settings, as a path to fill. It's made of one polygon per
    /// segment, join and cap, all wound the same way, rather than one traced outline: filling it with the
    /// non-zero rule paints exactly the stroke, but filling it even-odd or stroking it doesn't look as on iOS.
    public func copy(strokingWithWidth lineWidth: CGFloat, lineCap: CGLineCap, lineJoin: CGLineJoin, miterLimit: CGFloat,
                     transform: CGAffineTransform = .identity) -> CGPath {
        _strokedOutline(width: lineWidth, cap: lineCap, join: lineJoin, miterLimit: miterLimit, transform: transform)
    }

    /// `copy(strokingWithWidth:…)` with a dash pattern too, for SwiftUI's `Path.strokedPath(_:)`.
    public func _strokedOutline(width: CGFloat, cap: CGLineCap, join: CGLineJoin, miterLimit: CGFloat,
                                dashes: [CGFloat] = [], dashPhase: CGFloat = 0,
                                transform: CGAffineTransform = .identity) -> CGPath {
        let style = Rasterizer.StrokeStyle(
            width: Float(width), cap: cap == .round ? .round : cap == .square ? .square : .butt,
            join: join == .round ? .round : join == .bevel ? .bevel : .miter, miterLimit: Float(miterLimit),
            dashes: dashes.map { Float($0) }, dashPhase: Float(dashPhase))
        let result = CGMutablePath()
        for polygon in Stroker.polygons(for: rasterizerPath(), style: style) where polygon.count > 2 {
            result.addLines(between: polygon.map { CGPoint(x: CGFloat($0.x), y: CGFloat($0.y)) }, transform: transform)
            result.closeSubpath()
        }
        return result
    }
}

/// A function `CGPath.apply(info:function:)` calls with its `info` and each element.
public typealias CGPathApplierFunction = (UnsafeMutableRawPointer?, UnsafePointer<CGPathElement>) -> Void

/// One element of a path, as `applyWithBlock` and `apply(info:function:)` hand it out: its kind and its points (one
/// for a move or line, two for a quad curve, three for a cubic curve, none for a close).
public struct CGPathElement {
    public var type: CGPathElementType
    public var points: UnsafeMutablePointer<CGPoint>

    public init(type: CGPathElementType, points: UnsafeMutablePointer<CGPoint>) {
        self.type = type
        self.points = points
    }

    /// The element `e`, with its points written to `points` (room for 3).
    init(_ e: CGPath.Element, points: UnsafeMutablePointer<CGPoint>) {
        self.points = points
        switch e {
        case .moveToPoint(let p): type = .moveToPoint; points[0] = p
        case .addLineToPoint(let p): type = .addLineToPoint; points[0] = p
        case .addQuadCurveToPoint(let c, let p): type = .addQuadCurveToPoint; points[0] = c; points[1] = p
        case .addCurveToPoint(let c1, let c2, let p):
            type = .addCurveToPoint; points[0] = c1; points[1] = c2; points[2] = p
        case .closeSubpath: type = .closeSubpath
        }
    }
}

extension CGPath.Element {
    func applying(_ t: CGAffineTransform) -> CGPath.Element {
        switch self {
        case .moveToPoint(let p): return .moveToPoint(p.applying(t))
        case .addLineToPoint(let p): return .addLineToPoint(p.applying(t))
        case .addQuadCurveToPoint(let c, let p): return .addQuadCurveToPoint(control: c.applying(t), end: p.applying(t))
        case .addCurveToPoint(let c1, let c2, let p): return .addCurveToPoint(control1: c1.applying(t), control2: c2.applying(t), end: p.applying(t))
        case .closeSubpath: return .closeSubpath
        }
    }
}

public final class CGMutablePath: CGPath, @unchecked Sendable {
    public init() { super.init(elements: []) }

    public func move(to point: CGPoint, transform: CGAffineTransform = .identity) {
        let p = point.applying(transform)
        elements.append(.moveToPoint(p)); start = p
    }
    public func addLine(to point: CGPoint, transform: CGAffineTransform = .identity) {
        if elements.isEmpty { move(to: .zero) }
        elements.append(.addLineToPoint(point.applying(transform)))
    }
    public func addLines(between points: [CGPoint], transform: CGAffineTransform = .identity) {
        guard let first = points.first else { return }
        move(to: first, transform: transform)
        for p in points.dropFirst() { addLine(to: p, transform: transform) }
    }
    public func addQuadCurve(to end: CGPoint, control: CGPoint, transform: CGAffineTransform = .identity) {
        if elements.isEmpty { move(to: .zero) }
        elements.append(.addQuadCurveToPoint(control: control.applying(transform), end: end.applying(transform)))
    }
    public func addCurve(to end: CGPoint, control1: CGPoint, control2: CGPoint, transform: CGAffineTransform = .identity) {
        if elements.isEmpty { move(to: .zero) }
        elements.append(.addCurveToPoint(control1: control1.applying(transform), control2: control2.applying(transform), end: end.applying(transform)))
    }
    public func closeSubpath() { if !elements.isEmpty { elements.append(.closeSubpath) } }

    public func addRect(_ rect: CGRect, transform: CGAffineTransform = .identity) {
        let r = rect.standardized
        move(to: CGPoint(x: r.minX, y: r.minY), transform: transform)
        addLine(to: CGPoint(x: r.maxX, y: r.minY), transform: transform)
        addLine(to: CGPoint(x: r.maxX, y: r.maxY), transform: transform)
        addLine(to: CGPoint(x: r.minX, y: r.maxY), transform: transform)
        closeSubpath()
    }
    public func addRects(_ rects: [CGRect], transform: CGAffineTransform = .identity) {
        for r in rects { addRect(r, transform: transform) }
    }
    public func addEllipse(in rect: CGRect, transform: CGAffineTransform = .identity) {
        let k: CGFloat = 0.5522847498
        let rx = rect.width / 2, ry = rect.height / 2, cx = rect.midX, cy = rect.midY
        move(to: CGPoint(x: cx + rx, y: cy), transform: transform)
        addCurve(to: CGPoint(x: cx, y: cy + ry), control1: CGPoint(x: cx + rx, y: cy + ry * k), control2: CGPoint(x: cx + rx * k, y: cy + ry), transform: transform)
        addCurve(to: CGPoint(x: cx - rx, y: cy), control1: CGPoint(x: cx - rx * k, y: cy + ry), control2: CGPoint(x: cx - rx, y: cy + ry * k), transform: transform)
        addCurve(to: CGPoint(x: cx, y: cy - ry), control1: CGPoint(x: cx - rx, y: cy - ry * k), control2: CGPoint(x: cx - rx * k, y: cy - ry), transform: transform)
        addCurve(to: CGPoint(x: cx + rx, y: cy), control1: CGPoint(x: cx + rx * k, y: cy - ry), control2: CGPoint(x: cx + rx, y: cy - ry * k), transform: transform)
        closeSubpath()
    }
    public func addRoundedRect(in rect: CGRect, cornerWidth: CGFloat, cornerHeight: CGFloat, transform: CGAffineTransform = .identity) {
        let r = rect.standardized
        let rx = min(cornerWidth, r.width / 2), ry = min(cornerHeight, r.height / 2)
        guard rx > 0, ry > 0 else { addRect(r, transform: transform); return }
        let kx = rx * 0.5522847498, ky = ry * 0.5522847498
        move(to: CGPoint(x: r.minX + rx, y: r.minY), transform: transform)
        addLine(to: CGPoint(x: r.maxX - rx, y: r.minY), transform: transform)
        addCurve(to: CGPoint(x: r.maxX, y: r.minY + ry), control1: CGPoint(x: r.maxX - rx + kx, y: r.minY), control2: CGPoint(x: r.maxX, y: r.minY + ry - ky), transform: transform)
        addLine(to: CGPoint(x: r.maxX, y: r.maxY - ry), transform: transform)
        addCurve(to: CGPoint(x: r.maxX - rx, y: r.maxY), control1: CGPoint(x: r.maxX, y: r.maxY - ry + ky), control2: CGPoint(x: r.maxX - rx + kx, y: r.maxY), transform: transform)
        addLine(to: CGPoint(x: r.minX + rx, y: r.maxY), transform: transform)
        addCurve(to: CGPoint(x: r.minX, y: r.maxY - ry), control1: CGPoint(x: r.minX + rx - kx, y: r.maxY), control2: CGPoint(x: r.minX, y: r.maxY - ry + ky), transform: transform)
        addLine(to: CGPoint(x: r.minX, y: r.minY + ry), transform: transform)
        addCurve(to: CGPoint(x: r.minX + rx, y: r.minY), control1: CGPoint(x: r.minX, y: r.minY + ry - ky), control2: CGPoint(x: r.minX + rx - kx, y: r.minY), transform: transform)
        closeSubpath()
    }

    /// A circular arc, as cubic Béziers. Angles in radians; `clockwise` in CoreGraphics' y-up sense,
    /// which looks counter-clockwise in UIKit's flipped coordinates (UIBezierPath flips it back).
    public func addArc(center: CGPoint, radius: CGFloat, startAngle: CGFloat, endAngle: CGFloat, clockwise: Bool,
                       transform: CGAffineTransform = .identity) {
        var sweep = endAngle - startAngle
        let twoPi = 2 * CGFloat.pi
        if clockwise {
            if sweep > 0 { sweep = sweep.truncatingRemainder(dividingBy: twoPi) - twoPi }
            if sweep == 0 && endAngle != startAngle { sweep = -twoPi }
        } else {
            if sweep < 0 { sweep = sweep.truncatingRemainder(dividingBy: twoPi) + twoPi }
            if sweep == 0 && endAngle != startAngle { sweep = twoPi }
        }
        sweep = max(-twoPi, min(twoPi, sweep))
        let startPoint = CGPoint(x: center.x + radius * cos(startAngle), y: center.y + radius * sin(startAngle))
        if elements.isEmpty || isAtClose { move(to: startPoint, transform: transform) } else { addLine(to: startPoint, transform: transform) }
        let segments = max(1, Int((abs(sweep) / (CGFloat.pi / 2)).rounded(.up)))
        let step = sweep / CGFloat(segments)
        let k = 4.0 / 3.0 * tan(step / 4)
        var a = startAngle
        for _ in 0..<segments {
            let b = a + step
            let p0 = CGPoint(x: center.x + radius * cos(a), y: center.y + radius * sin(a))
            let p3 = CGPoint(x: center.x + radius * cos(b), y: center.y + radius * sin(b))
            let c1 = CGPoint(x: p0.x - k * radius * sin(a), y: p0.y + k * radius * cos(a))
            let c2 = CGPoint(x: p3.x + k * radius * sin(b), y: p3.y - k * radius * cos(b))
            addCurve(to: p3, control1: c1, control2: c2, transform: transform)
            a = b
        }
    }

    public func addArc(tangent1End p1: CGPoint, tangent2End p2: CGPoint, radius: CGFloat, transform: CGAffineTransform = .identity) {
        let p0 = currentPoint
        let v1 = CGVector(dx: p0.x - p1.x, dy: p0.y - p1.y), v2 = CGVector(dx: p2.x - p1.x, dy: p2.y - p1.y)
        let l1 = hypot(v1.dx, v1.dy), l2 = hypot(v2.dx, v2.dy)
        guard l1 > 0, l2 > 0, radius > 0 else { addLine(to: p1, transform: transform); return }
        let cosTheta = (v1.dx * v2.dx + v1.dy * v2.dy) / (l1 * l2)
        let theta = acos(max(-1, min(1, cosTheta)))
        guard theta > 1e-6, theta < .pi - 1e-6 else { addLine(to: p1, transform: transform); return }
        let d = radius / tan(theta / 2)
        let t1 = CGPoint(x: p1.x + v1.dx / l1 * d, y: p1.y + v1.dy / l1 * d)
        let t2 = CGPoint(x: p1.x + v2.dx / l2 * d, y: p1.y + v2.dy / l2 * d)
        let bis = CGVector(dx: v1.dx / l1 + v2.dx / l2, dy: v1.dy / l1 + v2.dy / l2)
        let bl = hypot(bis.dx, bis.dy)
        let h = radius / sin(theta / 2)
        let center = CGPoint(x: p1.x + bis.dx / bl * h, y: p1.y + bis.dy / bl * h)
        let a0 = atan2(t1.y - center.y, t1.x - center.x), a1 = atan2(t2.y - center.y, t2.x - center.x)
        let cross = v1.dx * v2.dy - v1.dy * v2.dx
        addLine(to: t1, transform: transform)
        addArc(center: center, radius: radius, startAngle: a0, endAngle: a1, clockwise: cross > 0, transform: transform)
    }

    public func addPath(_ path: CGPath, transform: CGAffineTransform = .identity) {
        elements += path.elements.map { $0.applying(transform) }
    }

    private var isAtClose: Bool { if case .closeSubpath? = elements.last { return true }; return false }
}
