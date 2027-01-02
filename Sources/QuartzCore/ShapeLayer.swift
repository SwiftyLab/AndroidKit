import Compositor
import CoreGraphics
import Foundation
import Rasterizer
import UIKitFoundationShims

public struct CAShapeLayerFillRule: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let nonZero = Self(rawValue: "non-zero")
    public static let evenOdd = Self(rawValue: "even-odd")
}

public struct CAShapeLayerLineCap: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let butt = Self(rawValue: "butt")
    public static let round = Self(rawValue: "round")
    public static let square = Self(rawValue: "square")
}

public struct CAShapeLayerLineJoin: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let miter = Self(rawValue: "miter")
    public static let round = Self(rawValue: "round")
    public static let bevel = Self(rawValue: "bevel")
}

/// Draws a path, filled and stroked, in its own coordinates (the path may reach outside the bounds, which
/// don't clip it unless `masksToBounds`). Every property but the rule, caps and joins animates, `strokeStart`
/// and `strokeEnd` included. It's rasterized on the CPU at `contentsScale` whenever what it shows changes,
/// so animating a large shape redraws it every frame.
open class CAShapeLayer: CALayer, @unchecked Sendable {
    open var path: CGPath? { didSet { CALayer._willAnimate(self, "path", oldValue); CALayer.markDirty() } }
    open var fillColor: CGColor? = CGColor.black { didSet { CALayer._willAnimate(self, "fillColor", oldValue); CALayer.markDirty() } }
    open var fillRule: CAShapeLayerFillRule = .nonZero { didSet { CALayer.markDirty() } }
    open var strokeColor: CGColor? { didSet { CALayer._willAnimate(self, "strokeColor", oldValue); CALayer.markDirty() } }
    open var strokeStart: CGFloat = 0 { didSet { CALayer._willAnimate(self, "strokeStart", oldValue); CALayer.markDirty() } }
    open var strokeEnd: CGFloat = 1 { didSet { CALayer._willAnimate(self, "strokeEnd", oldValue); CALayer.markDirty() } }
    open var lineWidth: CGFloat = 1 { didSet { CALayer._willAnimate(self, "lineWidth", oldValue); CALayer.markDirty() } }
    open var miterLimit: CGFloat = 10 { didSet { CALayer._willAnimate(self, "miterLimit", oldValue); CALayer.markDirty() } }
    open var lineCap: CAShapeLayerLineCap = .butt { didSet { CALayer.markDirty() } }
    open var lineJoin: CAShapeLayerLineJoin = .miter { didSet { CALayer.markDirty() } }
    open var lineDashPhase: CGFloat = 0 { didSet { CALayer._willAnimate(self, "lineDashPhase", oldValue); CALayer.markDirty() } }
    open var lineDashPattern: [NSNumber]? { didSet { CALayer._willAnimate(self, "lineDashPattern", oldValue); CALayer.markDirty() } }

    public required init() { super.init() }
    public override init(layer: Any) {
        super.init(layer: layer)
        if let l = layer as? CAShapeLayer { _copyShape(from: l) }
    }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    private func _copyShape(from l: CAShapeLayer) {
        path = l.path; fillColor = l.fillColor; fillRule = l.fillRule; strokeColor = l.strokeColor
        strokeStart = l.strokeStart; strokeEnd = l.strokeEnd; lineWidth = l.lineWidth; miterLimit = l.miterLimit
        lineCap = l.lineCap; lineJoin = l.lineJoin; lineDashPhase = l.lineDashPhase; lineDashPattern = l.lineDashPattern
    }

    static let _shapeKeys: Set<String> = ["path", "fillColor", "strokeColor", "strokeStart", "strokeEnd", "lineWidth",
                                          "miterLimit", "lineDashPhase", "lineDashPattern"]

    /// The keys that animate implicitly. As on iOS, `path` and `lineDashPattern` only animate explicitly:
    /// a path set in a layout pass shows at once.
    override func _isAnimatableExtraKey(_ key: String) -> Bool {
        key != "path" && key != "lineDashPattern" && Self._shapeKeys.contains(key)
    }

    override func _copyProperties(from l: CALayer) {
        super._copyProperties(from: l)
        if let s = l as? CAShapeLayer { _copyShape(from: s) }
    }

    override func _copyPresentedExtras(to copy: CALayer, at time: CFTimeInterval) {
        guard let copy = copy as? CAShapeLayer else { return }
        let s = _presentedShape(at: time)
        copy.path = s.path; copy.fillColor = s.fill; copy.strokeColor = s.stroke; copy.strokeStart = s.start
        copy.strokeEnd = s.end; copy.lineWidth = s.lineWidth; copy.miterLimit = s.miterLimit
        copy.lineDashPhase = s.dashPhase; copy.lineDashPattern = s.dashes.map { $0.map { NSNumber(value: Double($0)) } }
    }

    override func _modelValue(_ key: String) -> Any? {
        switch key {
        case "path": return path
        case "fillColor": return fillColor
        case "strokeColor": return strokeColor
        case "strokeStart": return strokeStart
        case "strokeEnd": return strokeEnd
        case "lineWidth": return lineWidth
        case "miterLimit": return miterLimit
        case "lineDashPhase": return lineDashPhase
        case "lineDashPattern": return lineDashPattern
        case "fillRule": return fillRule.rawValue
        case "lineCap": return lineCap.rawValue
        case "lineJoin": return lineJoin.rawValue
        default: return super._modelValue(key)
        }
    }

    override func _setModelValue(_ key: String, _ value: Any?) {
        switch key {
        case "path": path = value as? CGPath
        case "fillColor": fillColor = _cgColor(value)
        case "strokeColor": strokeColor = _cgColor(value)
        case "strokeStart": if let x = _cgScalar(value) { strokeStart = x }
        case "strokeEnd": if let x = _cgScalar(value) { strokeEnd = x }
        case "lineWidth": if let x = _cgScalar(value) { lineWidth = x }
        case "miterLimit": if let x = _cgScalar(value) { miterLimit = x }
        case "lineDashPhase": if let x = _cgScalar(value) { lineDashPhase = x }
        case "lineDashPattern": lineDashPattern = (value as? [Any])?.compactMap { _cgScalar($0).map { NSNumber(value: Double($0)) } }
        case "fillRule": if let s = value as? String { fillRule = CAShapeLayerFillRule(rawValue: s) }
        case "lineCap": if let s = value as? String { lineCap = CAShapeLayerLineCap(rawValue: s) }
        case "lineJoin": if let s = value as? String { lineJoin = CAShapeLayerLineJoin(rawValue: s) }
        default: super._setModelValue(key, value)
        }
    }

    struct _Shape: Equatable {
        var path: CGPath?, fill: CGColor?, stroke: CGColor?, start: CGFloat, end: CGFloat, lineWidth: CGFloat
        var miterLimit: CGFloat, dashPhase: CGFloat, dashes: [CGFloat]?
        var rule: CAShapeLayerFillRule, cap: CAShapeLayerLineCap, join: CAShapeLayerLineJoin, scale: CGFloat
    }

    func _presentedShape(at time: CFTimeInterval) -> _Shape {
        var s = _Shape(path: path, fill: fillColor, stroke: strokeColor, start: strokeStart, end: strokeEnd, lineWidth: lineWidth,
                       miterLimit: miterLimit, dashPhase: lineDashPhase, dashes: lineDashPattern?.map { CGFloat($0.doubleValue) },
                       rule: fillRule, cap: lineCap, join: lineJoin, scale: max(contentsScale, 1))
        guard !animationsByKey.isEmpty else { return s }
        let keys = Set(animationsByKey.flatMap { $0.1._rootKeys })
        func scalar(_ k: String, _ m: CGFloat) -> CGFloat {
            keys.contains(k) ? (_cgScalar(_applyAnimations(k, to: m, at: time)) ?? m) : m
        }
        if keys.contains("path") { s.path = _applyAnimations("path", to: path, at: time) as? CGPath }
        if keys.contains("fillColor") { s.fill = _cgColor(_applyAnimations("fillColor", to: fillColor, at: time)) }
        if keys.contains("strokeColor") { s.stroke = _cgColor(_applyAnimations("strokeColor", to: strokeColor, at: time)) }
        s.start = min(max(scalar("strokeStart", s.start), 0), 1)
        s.end = min(max(scalar("strokeEnd", s.end), 0), 1)
        s.lineWidth = max(0, scalar("lineWidth", s.lineWidth))
        s.miterLimit = scalar("miterLimit", s.miterLimit)
        s.dashPhase = scalar("lineDashPhase", s.dashPhase)
        if keys.contains("lineDashPattern"), let v = _vector(_applyAnimations("lineDashPattern", to: lineDashPattern, at: time)) {
            s.dashes = v.map { CGFloat($0) }
        }
        return s
    }

    private var _cache: (shape: _Shape, contents: RenderNode.Contents?)?

    override func _dynamicContents(at time: CFTimeInterval, bounds: CGRect) -> RenderNode.Contents? {
        let shape = _presentedShape(at: time)
        if let cache = _cache, cache.shape == shape { return cache.contents }
        let contents = Self._rasterize(shape)
        _cache = (shape, contents)
        return contents
    }

    /// Draws the shape into a bitmap covering the path's bounds, grown by the stroke.
    static func _rasterize(_ s: _Shape) -> RenderNode.Contents? {
        guard let path = s.path, !path.isEmpty else { return nil }
        let strokes = s.stroke != nil && s.lineWidth > 0 && s.end > s.start
        let fills = s.fill.map { $0.alpha > 0 } ?? false
        guard strokes || fills else { return nil }
        var area = path.boundingBox
        let grow = strokes ? s.lineWidth / 2 * (s.join == .miter ? max(s.miterLimit, 1) : 1.5) + 1 : 1
        area = area.insetBy(dx: -grow, dy: -grow).integral
        guard area.width > 0, area.height > 0 else { return nil }
        // Keep within a texture's reach: shrink the scale for huge shapes.
        var scale = s.scale
        let maxSide: CGFloat = 4096
        scale = min(scale, maxSide / area.width, maxSide / area.height)
        let w = Int((area.width * scale).rounded(.up)), h = Int((area.height * scale).rounded(.up))
        guard w > 0, h > 0, let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                                 space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: scale, y: -scale)
        ctx.translateBy(x: -area.minX, y: -area.minY)
        _draw(s, in: ctx)
        guard let image = ctx.makeImage() else { return nil }
        let texture = Texture(id: UInt64(image.identifier), version: 0, bitmap: image.bitmap)
        return RenderNode.Contents(texture: texture, frame: SIMD4(Float(area.minX), Float(area.minY), Float(area.width), Float(area.height)))
    }

    /// Fills and strokes the shape in `ctx`, in the layer's coordinates.
    static func _draw(_ s: _Shape, in ctx: CGContext) {
        guard let path = s.path, !path.isEmpty else { return }
        let strokes = s.stroke != nil && s.lineWidth > 0 && s.end > s.start
        let fills = s.fill.map { $0.alpha > 0 } ?? false
        if fills, let fill = s.fill {
            ctx.setFillColor(fill)
            ctx.beginPath()
            ctx.addPath(path)
            ctx.fillPath(using: s.rule == .evenOdd ? .evenOdd : .winding)
        }
        if strokes, let stroke = s.stroke {
            ctx.setStrokeColor(stroke)
            ctx.setLineWidth(s.lineWidth)
            ctx.setMiterLimit(s.miterLimit)
            ctx.setLineCap(s.cap == .round ? .round : s.cap == .square ? .square : .butt)
            ctx.setLineJoin(s.join == .round ? .round : s.join == .bevel ? .bevel : .miter)
            if let dashes = s.dashes, !dashes.isEmpty, dashes.contains(where: { $0 > 0 }) {
                ctx.setLineDash(phase: s.dashPhase, lengths: dashes)
            }
            ctx.beginPath()
            ctx.addPath(s.start <= 0 && s.end >= 1 ? path : _trim(path, from: s.start, to: s.end))
            ctx.strokePath()
        }
    }

    /// The part of `path` from `start` to `end` (fractions of its total length, over all its subpaths),
    /// with curves flattened finely.
    static func _trim(_ path: CGPath, from start: CGFloat, to end: CGFloat) -> CGPath {
        // Subpaths as polylines.
        var subpaths: [[CGPoint]] = []
        var current = CGPoint.zero, first = CGPoint.zero
        func line(_ p: CGPoint) {
            if subpaths.isEmpty { subpaths.append([current]) }
            subpaths[subpaths.count - 1].append(p)
        }
        for e in path.elements {
            switch e {
            case .moveToPoint(let p):
                subpaths.append([p]); current = p; first = p
            case .addLineToPoint(let p):
                line(p); current = p
            case .addQuadCurveToPoint(let c, let p):
                let n = 24
                for i in 1...n {
                    let t = CGFloat(i) / CGFloat(n), u = 1 - t
                    line(CGPoint(x: u * u * current.x + 2 * u * t * c.x + t * t * p.x, y: u * u * current.y + 2 * u * t * c.y + t * t * p.y))
                }
                current = p
            case .addCurveToPoint(let c1, let c2, let p):
                let n = 32
                for i in 1...n {
                    let t = CGFloat(i) / CGFloat(n), u = 1 - t
                    let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
                    line(CGPoint(x: a * current.x + b * c1.x + c * c2.x + d * p.x, y: a * current.y + b * c1.y + c * c2.y + d * p.y))
                }
                current = p
            case .closeSubpath:
                line(first); current = first
            }
        }
        func dist(_ a: CGPoint, _ b: CGPoint) -> CGFloat { ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot() }
        let total = subpaths.reduce(CGFloat(0)) { sum, pts in sum + zip(pts, pts.dropFirst()).reduce(0) { $0 + dist($1.0, $1.1) } }
        let out = CGMutablePath()
        guard total > 0 else { return out }
        let a = start * total, b = end * total
        var walked: CGFloat = 0
        for pts in subpaths {
            var drawing = false
            for (p, q) in zip(pts, pts.dropFirst()) {
                let l = dist(p, q)
                let s0 = walked, s1 = walked + l
                walked = s1
                guard s1 > a, s0 < b, l > 0 else { if drawing, s0 >= b { drawing = false }; continue }
                let t0 = max(0, (a - s0) / l), t1 = min(1, (b - s0) / l)
                let from = CGPoint(x: p.x + (q.x - p.x) * t0, y: p.y + (q.y - p.y) * t0)
                let to = CGPoint(x: p.x + (q.x - p.x) * t1, y: p.y + (q.y - p.y) * t1)
                if !drawing { out.move(to: from); drawing = true }
                out.addLine(to: to)
            }
        }
        return out
    }
}
