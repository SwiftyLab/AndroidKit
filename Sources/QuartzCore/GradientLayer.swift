import Compositor
import CoreGraphics
import Foundation
import Rasterizer
import UIKitFoundationShims

public struct CAGradientLayerType: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let axial = Self(rawValue: "axial")
    public static let radial = Self(rawValue: "radial")
    public static let conic = Self(rawValue: "conic")
}

/// A gradient over the layer's bounds (under its sublayers, rounded and clipped like its background):
/// axial along `startPoint`→`endPoint`, radial (an ellipse centered on `startPoint` reaching `endPoint`) or
/// conic (around `startPoint`, starting toward `endPoint`, clockwise). Points are in the unit coordinate
/// space of the bounds. `colors`, `locations` and the points animate. Colors interpolate premultiplied.
open class CAGradientLayer: CALayer, @unchecked Sendable {
    open var colors: [Any]? { didSet { CALayer._willAnimate(self, "colors", oldValue); CALayer.markDirty() } }
    open var locations: [NSNumber]? { didSet { CALayer._willAnimate(self, "locations", oldValue); CALayer.markDirty() } }
    open var startPoint = CGPoint(x: 0.5, y: 0) { didSet { CALayer._willAnimate(self, "startPoint", oldValue); CALayer.markDirty() } }
    open var endPoint = CGPoint(x: 0.5, y: 1) { didSet { CALayer._willAnimate(self, "endPoint", oldValue); CALayer.markDirty() } }
    open var type: CAGradientLayerType = .axial { didSet { CALayer.markDirty() } }

    public required init() { super.init() }
    public override init(layer: Any) { super.init(layer: layer) }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    override func _isAnimatableExtraKey(_ key: String) -> Bool { ["colors", "locations", "startPoint", "endPoint"].contains(key) }

    override func _copyProperties(from l: CALayer) {
        super._copyProperties(from: l)
        guard let g = l as? CAGradientLayer else { return }
        colors = g.colors; locations = g.locations; startPoint = g.startPoint; endPoint = g.endPoint; type = g.type
    }

    override func _copyPresentedExtras(to copy: CALayer, at time: CFTimeInterval) {
        guard let copy = copy as? CAGradientLayer else { return }
        let g = _presentedGradient(at: time, bounds: bounds)
        copy.colors = g.colors; copy.locations = g.locations?.map { NSNumber(value: Double($0)) }
        copy.startPoint = g.start; copy.endPoint = g.end
    }

    override func _modelValue(_ key: String) -> Any? {
        switch key {
        case "colors": return colors.map { $0.compactMap(_cgColor) }
        case "locations": return locations
        case "startPoint": return startPoint
        case "endPoint": return endPoint
        case "type": return type.rawValue
        default: return super._modelValue(key)
        }
    }

    override func _setModelValue(_ key: String, _ value: Any?) {
        switch key {
        case "colors": colors = value as? [Any]
        case "locations": locations = (value as? [Any])?.compactMap { _cgScalar($0).map { NSNumber(value: Double($0)) } }
        case "startPoint": if let p = _cgPoint(value) { startPoint = p }
        case "endPoint": if let p = _cgPoint(value) { endPoint = p }
        case "type": if let s = value as? String { type = CAGradientLayerType(rawValue: s) }
        default: super._setModelValue(key, value)
        }
    }

    struct _Gradient: Equatable {
        var colors: [CGColor], locations: [CGFloat]?, start: CGPoint, end: CGPoint, type: CAGradientLayerType
        var size: CGSize, scale: CGFloat
        /// A shape layer mask and where its coordinates start in the layer's: the gradient shows only inside it.
        var mask: CAShapeLayer._Shape?
        var maskOrigin: CGPoint = .zero
    }

    func _presentedGradient(at time: CFTimeInterval, bounds: CGRect) -> _Gradient {
        var g = _Gradient(colors: (colors ?? []).compactMap(_cgColor), locations: locations?.map { CGFloat($0.doubleValue) },
                          start: startPoint, end: endPoint, type: type, size: bounds.size, scale: max(contentsScale, 1))
        guard !animationsByKey.isEmpty else { return g }
        let keys = Set(animationsByKey.flatMap { $0.1._rootKeys })
        if keys.contains("colors"), let c = _applyAnimations("colors", to: g.colors, at: time) as? [Any] { g.colors = c.compactMap(_cgColor) }
        if keys.contains("locations"), let v = _vector(_applyAnimations("locations", to: locations, at: time)) { g.locations = v.map { CGFloat($0) } }
        if keys.contains("startPoint"), let p = _cgPoint(_applyAnimations("startPoint", to: startPoint, at: time)) { g.start = p }
        if keys.contains("endPoint"), let p = _cgPoint(_applyAnimations("endPoint", to: endPoint, at: time)) { g.end = p }
        return g
    }

    private var _cache: (gradient: _Gradient, contents: RenderNode.Contents?)?

    override var _drawsMaskItself: Bool {
        guard let shape = mask as? CAShapeLayer else { return false }
        return CATransform3DIsIdentity(shape.transform)
    }

    override func _dynamicContents(at time: CFTimeInterval, bounds: CGRect) -> RenderNode.Contents? {
        var g = _presentedGradient(at: time, bounds: bounds)
        // The compositor clips to a mask's frame and corners only; a shape's outline masks the pixels here.
        if _drawsMaskItself, let shape = mask as? CAShapeLayer {
            g.mask = shape._presentedShape(at: time)
            g.maskOrigin = CGPoint(x: shape.frame.minX - shape.bounds.minX, y: shape.frame.minY - shape.bounds.minY)
        }
        // While animating, the gradient is redrawn every frame: a point per pixel is plenty for a smooth fill.
        if !animationsByKey.isEmpty { g.scale = min(g.scale, 1) }
        if let cache = _cache, cache.gradient == g {
            guard var c = cache.contents else { return nil }
            c.frame = SIMD4(Float(bounds.minX), Float(bounds.minY), Float(bounds.width), Float(bounds.height))
            return c
        }
        var contents = Self._rasterize(g)
        contents?.frame = SIMD4(Float(bounds.minX), Float(bounds.minY), Float(bounds.width), Float(bounds.height))
        _cache = (g, contents)
        return contents
    }

    /// The gradient's pixels. Gradients are smooth, so big ones are drawn at a lower scale and filtered up.
    static func _rasterize(_ g: _Gradient) -> RenderNode.Contents? {
        guard !g.colors.isEmpty, g.size.width > 0, g.size.height > 0 else { return nil }
        var scale = g.scale
        let maxPixels: CGFloat = 300_000
        let pixels = g.size.width * g.size.height * scale * scale
        if pixels > maxPixels { scale *= (maxPixels / pixels).squareRoot() }
        scale = min(scale, 4096 / g.size.width, 4096 / g.size.height)
        let w = max(1, Int((g.size.width * scale).rounded(.up))), h = max(1, Int((g.size.height * scale).rounded(.up)))
        // Premultiplied stops.
        let stops: [SIMD4<Float>] = g.colors.map { c in
            let x = c.rgba
            return SIMD4(Float(x.r * x.a), Float(x.g * x.a), Float(x.b * x.a), Float(x.a))
        }
        let n = stops.count
        var locs: [Float]
        if let l = g.locations, l.count == n { locs = l.map { Float($0) } } else {
            locs = n == 1 ? [0] : (0..<n).map { Float($0) / Float(n - 1) }
        }
        func color(_ t: Float) -> SIMD4<Float> {
            if n == 1 || t <= locs[0] { return stops[0] }
            if t >= locs[n - 1] { return stops[n - 1] }
            var i = 0
            while i < n - 2 && t > locs[i + 1] { i += 1 }
            let span = max(locs[i + 1] - locs[i], 1e-6)
            let f = min(max((t - locs[i]) / span, 0), 1)
            return stops[i] + (stops[i + 1] - stops[i]) * f
        }
        let W = Float(g.size.width), H = Float(g.size.height)
        let sx = Float(g.start.x) * W, sy = Float(g.start.y) * H
        let ex = Float(g.end.x) * W, ey = Float(g.end.y) * H
        let dx = ex - sx, dy = ey - sy
        let len2 = max(dx * dx + dy * dy, 1e-6)
        let rx = max(abs(dx), 1e-3), ry = max(abs(dy), 1e-3)
        let startAngle = Float(atan2(Double(dy), Double(dx)))
        var bitmap = Bitmap(width: w, height: h)
        let ppx = Float(w) / W, ppy = Float(h) / H
        bitmap.pixels.withUnsafeMutableBufferPointer { px in
            for y in 0..<h {
                let py = (Float(y) + 0.5) / ppy
                for x in 0..<w {
                    let pxp = (Float(x) + 0.5) / ppx
                    let t: Float
                    switch g.type {
                    case .radial:
                        // The ellipse through the end point's offsets from the center.
                        let u = (pxp - sx) / (g.end.x == g.start.x ? ry : rx)
                        let v = (py - sy) / (g.end.y == g.start.y ? rx : ry)
                        t = (u * u + v * v).squareRoot()
                    case .conic:
                        var a = Float(atan2(Double(py - sy), Double(pxp - sx))) - startAngle
                        while a < 0 { a += 2 * .pi }
                        while a >= 2 * .pi { a -= 2 * .pi }
                        t = a / (2 * .pi)
                    default:
                        t = ((pxp - sx) * dx + (py - sy) * dy) / len2
                    }
                    let c = color(t)
                    let i = (y * w + x) * 4
                    px[i] = UInt8(min(255, c.x * 255 + 0.5)); px[i + 1] = UInt8(min(255, c.y * 255 + 0.5))
                    px[i + 2] = UInt8(min(255, c.z * 255 + 0.5)); px[i + 3] = UInt8(min(255, c.w * 255 + 0.5))
                }
            }
        }
        if let mask = g.mask { _apply(mask, origin: g.maskOrigin, to: &bitmap, size: g.size) }
        let image = CGImage(bitmap: bitmap)
        var contents = RenderNode.Contents(texture: Texture(id: UInt64(image.identifier), version: 0, bitmap: bitmap), frame: .zero)
        contents.rounded = true
        return contents
    }

    /// Keeps the gradient's pixels only where `mask` draws, scaled by its coverage.
    static func _apply(_ mask: CAShapeLayer._Shape, origin: CGPoint, to bitmap: inout Bitmap, size: CGSize) {
        let w = bitmap.width, h = bitmap.height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0) else { return }
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: CGFloat(w) / size.width, y: -CGFloat(h) / size.height)
        ctx.translateBy(x: origin.x, y: origin.y)
        CAShapeLayer._draw(mask, in: ctx)
        guard let coverage = ctx.makeImage()?.bitmap, coverage.width == w, coverage.height == h else { return }
        coverage.pixels.withUnsafeBufferPointer { m in
            bitmap.pixels.withUnsafeMutableBufferPointer { px in
                for p in 0..<(w * h) {
                    let a = UInt16(m[p * 4 + 3])
                    for k in 0..<4 { px[p * 4 + k] = UInt8((UInt16(px[p * 4 + k]) * a + 127) / 255) }
                }
            }
        }
    }
}

/// Copies its sublayers `instanceCount` times, each copy `instanceTransform` further along (about the
/// layer's anchor point), `instanceDelay` seconds later in its animations, and colored by `instanceColor`
/// plus the offsets times the copy's index.
open class CAReplicatorLayer: CALayer, @unchecked Sendable {
    open var instanceCount = 1 { didSet { CALayer.markDirty() } }
    open var preservesDepth = false
    open var instanceDelay: CFTimeInterval = 0 { didSet { CALayer.markDirty() } }
    open var instanceTransform = CATransform3DIdentity { didSet { CALayer._willAnimate(self, "instanceTransform", oldValue); CALayer.markDirty() } }
    open var instanceColor: CGColor? { didSet { CALayer._willAnimate(self, "instanceColor", oldValue); CALayer.markDirty() } }
    open var instanceRedOffset: Float = 0 { didSet { CALayer._willAnimate(self, "instanceRedOffset", oldValue); CALayer.markDirty() } }
    open var instanceGreenOffset: Float = 0 { didSet { CALayer._willAnimate(self, "instanceGreenOffset", oldValue); CALayer.markDirty() } }
    open var instanceBlueOffset: Float = 0 { didSet { CALayer._willAnimate(self, "instanceBlueOffset", oldValue); CALayer.markDirty() } }
    open var instanceAlphaOffset: Float = 0 { didSet { CALayer._willAnimate(self, "instanceAlphaOffset", oldValue); CALayer.markDirty() } }

    public required init() { super.init() }
    public override init(layer: Any) { super.init(layer: layer) }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    override func _isAnimatableExtraKey(_ key: String) -> Bool {
        ["instanceTransform", "instanceColor", "instanceRedOffset", "instanceGreenOffset", "instanceBlueOffset", "instanceAlphaOffset"].contains(key)
    }

    override func _copyProperties(from l: CALayer) {
        super._copyProperties(from: l)
        guard let r = l as? CAReplicatorLayer else { return }
        instanceCount = r.instanceCount; instanceDelay = r.instanceDelay; instanceTransform = r.instanceTransform
        instanceColor = r.instanceColor; instanceRedOffset = r.instanceRedOffset; instanceGreenOffset = r.instanceGreenOffset
        instanceBlueOffset = r.instanceBlueOffset; instanceAlphaOffset = r.instanceAlphaOffset; preservesDepth = r.preservesDepth
    }

    override func _modelValue(_ key: String) -> Any? {
        switch key {
        case "instanceCount": return instanceCount
        case "instanceDelay": return instanceDelay
        case "instanceTransform": return instanceTransform
        case "instanceColor": return instanceColor
        case "instanceRedOffset": return instanceRedOffset
        case "instanceGreenOffset": return instanceGreenOffset
        case "instanceBlueOffset": return instanceBlueOffset
        case "instanceAlphaOffset": return instanceAlphaOffset
        default: return super._modelValue(key)
        }
    }

    override func _setModelValue(_ key: String, _ value: Any?) {
        switch key {
        case "instanceCount": if let x = _cgScalar(value) { instanceCount = Int(x) }
        case "instanceDelay": if let x = _cgScalar(value) { instanceDelay = Double(x) }
        case "instanceTransform": if let t = value as? CATransform3D { instanceTransform = t }
        case "instanceColor": instanceColor = _cgColor(value)
        case "instanceRedOffset": if let x = _cgScalar(value) { instanceRedOffset = Float(x) }
        case "instanceGreenOffset": if let x = _cgScalar(value) { instanceGreenOffset = Float(x) }
        case "instanceBlueOffset": if let x = _cgScalar(value) { instanceBlueOffset = Float(x) }
        case "instanceAlphaOffset": if let x = _cgScalar(value) { instanceAlphaOffset = Float(x) }
        default: super._setModelValue(key, value)
        }
    }

    override func _renderSublayers(at time: CFTimeInterval, sublayerMatrix: Matrix4?, into children: inout [RenderNode]) {
        let count = max(0, instanceCount)
        guard count > 0 else { return }
        let keys = Set(animationsByKey.flatMap { $0.1._rootKeys })
        func scalar(_ k: String, _ m: Float) -> Float {
            keys.contains(k) ? Float(_cgScalar(_applyAnimations(k, to: CGFloat(m), at: time)) ?? CGFloat(m)) : m
        }
        var step = instanceTransform
        if keys.contains("instanceTransform"), let t = _applyAnimations("instanceTransform", to: instanceTransform, at: time) as? CATransform3D { step = t }
        let base = (keys.contains("instanceColor") ? _cgColor(_applyAnimations("instanceColor", to: instanceColor, at: time)) : instanceColor)?.rgba
        let r = Float(base?.r ?? 1), g = Float(base?.g ?? 1), b = Float(base?.b ?? 1), a = Float(base?.a ?? 1)
        let color = SIMD4<Float>(r, g, b, a)
        let dr = scalar("instanceRedOffset", instanceRedOffset), dg = scalar("instanceGreenOffset", instanceGreenOffset)
        let db = scalar("instanceBlueOffset", instanceBlueOffset), da = scalar("instanceAlphaOffset", instanceAlphaOffset)
        let offset = SIMD4<Float>(dr, dg, db, da)
        let axp: CGFloat = bounds.minX + anchorPoint.x * bounds.width
        let ayp: CGFloat = bounds.minY + anchorPoint.y * bounds.height
        let ax = Float(axp), ay = Float(ayp)
        var t = CATransform3DIdentity
        for i in 0..<count {
            var copies: [RenderNode] = []
            super._renderSublayers(at: time - Double(i) * instanceDelay, sublayerMatrix: sublayerMatrix, into: &copies)
            let m = Matrix4.translation(-ax, -ay).concat(t._matrix).concat(.translation(ax, ay))
            var tint = color + offset * Float(i)
            tint = tint.replacing(with: 0, where: tint .< 0).replacing(with: 1, where: tint .> 1)
            for var copy in copies {
                if i > 0 { copy.transform = copy.transform.concat(m) }
                if tint != SIMD4(repeating: 1) {
                    copy.colorMultiplier = copy.colorMultiplier.map { $0 * tint } ?? tint
                }
                children.append(copy)
            }
            t = CATransform3DConcat(t, step)
        }
    }
}
