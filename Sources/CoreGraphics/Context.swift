import Foundation
import Rasterizer

public enum CGBlendMode: Int32, Sendable {
    case normal = 0, multiply, screen, overlay, darken, lighten, colorDodge, colorBurn, softLight, hardLight,
         difference, exclusion, hue, saturation, color, luminosity, clear, copy, sourceIn, sourceOut, sourceAtop,
         destinationOver, destinationIn, destinationOut, destinationAtop, xor, plusDarker, plusLighter

    var rasterizer: Rasterizer.BlendMode {
        switch self {
        case .multiply: return .multiply
        case .screen: return .screen
        case .darken: return .darken
        case .lighten: return .lighten
        case .clear: return .clear
        case .copy: return .copy
        case .sourceIn: return .sourceIn
        case .sourceOut: return .sourceOut
        case .sourceAtop: return .sourceAtop
        case .destinationOver: return .destinationOver
        case .destinationIn: return .destinationIn
        case .destinationOut: return .destinationOut
        case .destinationAtop: return .destinationAtop
        case .xor: return .xor
        case .plusLighter: return .plusLighter
        default: return .normal
        }
    }
}

public enum CGPathDrawingMode: Int32, Sendable { case fill = 0, eoFill, stroke, fillStroke, eoFillStroke }
public enum CGTextDrawingMode: Int32, Sendable { case fill = 0, stroke, fillStroke, invisible, fillClip, strokeClip, fillStrokeClip, clip }

/// A drawing destination. Android has bitmap contexts only: pixels are premultiplied RGBA, and user space
/// starts y-up like on iOS (UIKit's graphics functions flip it, as they do there).
public final class CGContext: @unchecked Sendable {
    public private(set) var bitmap: Rasterizer.Bitmap {
        didSet { _isTouched = true }
    }
    /// Whether anything has drawn into the context or changed its drawing state since this was last cleared
    /// (UIKit uses it to tell a `draw(_:)` override that draws from UIView's own, which draws nothing).
    public var _isTouched = false

    struct GState {
        var ctm: CGAffineTransform
        var fill = Rasterizer.Color.black
        var stroke = Rasterizer.Color.black
        /// The spaces `setFillColor(_:)` and `setStrokeColor(_:)` with components read them in: the last color's,
        /// or the one set with `setFillColorSpace(_:)`. Device gray at first, as on iOS.
        var fillSpace = CGColorSpace.deviceGray
        var strokeSpace = CGColorSpace.deviceGray
        var lineWidth: CGFloat = 1
        var cap = CGLineCap.butt
        var join = CGLineJoin.miter
        var miterLimit: CGFloat = 10
        var dashes: [CGFloat] = []
        var dashPhase: CGFloat = 0
        var alpha: CGFloat = 1
        var blend = CGBlendMode.normal
        var clip: CoverageMask?
        var shadow: (offset: CGSize, blur: CGFloat, color: Rasterizer.Color)?
        var antialias = true
        var interpolation = CGInterpolationQuality.default
        var textMatrix = CGAffineTransform.identity
        var textDrawingMode = CGTextDrawingMode.fill
        /// Clips of a recording context (see Recording.swift), as paths.
        var recordedClips: [CGRecordedClip] = []
    }
    var state: GState {
        didSet { _isTouched = true }
    }
    var stack: [GState] = []
    var currentPath = CGMutablePath()
    /// Set for a context that records its drawing (a PDF context) instead of rasterizing it; the recorder owns the context.
    weak var recorder: (any CGContextRecorder)?
    var recordingSize: CGSize = .zero

    public init?(data: UnsafeMutableRawPointer?, width: Int, height: Int, bitsPerComponent: Int, bytesPerRow: Int,
                 space: CGColorSpace, bitmapInfo: UInt32) {
        guard width > 0, height > 0 else { return nil }
        bitmap = Rasterizer.Bitmap(width: width, height: height)
        state = GState(ctm: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: CGFloat(height)))
    }

    /// The same context, with the bitmap info as a `CGBitmapInfo` and an optional space (device RGB when nil).
    public convenience init?(data: UnsafeMutableRawPointer?, width: Int, height: Int, bitsPerComponent: Int, bytesPerRow: Int,
                             space: CGColorSpace?, bitmapInfo: CGBitmapInfo) {
        self.init(data: data, width: width, height: height, bitsPerComponent: bitsPerComponent, bytesPerRow: bytesPerRow,
                  space: space ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmapInfo.rawValue)
    }

    /// A context drawing into an existing bitmap (UIKit's image renderer and layer backing stores).
    public init(bitmap: Rasterizer.Bitmap) {
        self.bitmap = bitmap
        state = GState(ctm: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: CGFloat(bitmap.height)))
    }

    public var width: Int { recorder != nil ? Int(recordingSize.width.rounded(.up)) : bitmap.width }
    public var height: Int { recorder != nil ? Int(recordingSize.height.rounded(.up)) : bitmap.height }
    public var bytesPerRow: Int { bitmap.width * 4 }
    public var bitsPerComponent: Int { 8 }
    public var bitsPerPixel: Int { 32 }
    public var colorSpace: CGColorSpace? { CGColorSpaceCreateDeviceRGB() }

    public func makeImage() -> CGImage? { CGImage(bitmap: bitmap) }

    // MARK: Graphics state

    public func saveGState() { stack.append(state) }
    public func restoreGState() { if let s = stack.popLast() { state = s } }

    public var ctm: CGAffineTransform { state.ctm }
    public var userSpaceToDeviceSpaceTransform: CGAffineTransform { state.ctm }
    public func concatenate(_ t: CGAffineTransform) { state.ctm = t.concatenating(state.ctm) }
    public func translateBy(x: CGFloat, y: CGFloat) { concatenate(CGAffineTransform(translationX: x, y: y)) }
    public func scaleBy(x: CGFloat, y: CGFloat) { concatenate(CGAffineTransform(scaleX: x, y: y)) }
    public func rotate(by angle: CGFloat) { concatenate(CGAffineTransform(rotationAngle: angle)) }
    public func convertToDeviceSpace(_ p: CGPoint) -> CGPoint { p.applying(state.ctm) }
    public func convertToUserSpace(_ p: CGPoint) -> CGPoint { p.applying(state.ctm.inverted()) }
    public func convertToDeviceSpace(_ r: CGRect) -> CGRect { r.applying(state.ctm) }
    public func convertToUserSpace(_ r: CGRect) -> CGRect { r.applying(state.ctm.inverted()) }
    /// A size isn't moved by the transform's translation.
    public func convertToDeviceSpace(_ s: CGSize) -> CGSize { s.applying(state.ctm) }
    public func convertToUserSpace(_ s: CGSize) -> CGSize { s.applying(state.ctm.inverted()) }

    public func setFillColor(_ color: CGColor) {
        state.fill = Self.premultiplied(color)
        state.fillSpace = color.colorSpace ?? .deviceRGB
    }
    public func setStrokeColor(_ color: CGColor) {
        state.stroke = Self.premultiplied(color)
        state.strokeSpace = color.colorSpace ?? .deviceRGB
    }
    /// The color's components (and alpha) in the fill color space.
    public func setFillColor(_ components: UnsafePointer<CGFloat>) {
        if let color = CGColor(colorSpace: state.fillSpace, components: components) { setFillColor(color) }
    }
    /// The color's components (and alpha) in the stroke color space.
    public func setStrokeColor(_ components: UnsafePointer<CGFloat>) {
        if let color = CGColor(colorSpace: state.strokeSpace, components: components) { setStrokeColor(color) }
    }
    /// Sets the fill color space, and the fill color to opaque black in it.
    public func setFillColorSpace(_ space: CGColorSpace) {
        state.fill = .black
        state.fillSpace = space
    }
    /// Sets the stroke color space, and the stroke color to opaque black in it.
    public func setStrokeColorSpace(_ space: CGColorSpace) {
        state.stroke = .black
        state.strokeSpace = space
    }
    public func setFillColor(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) { setFillColor(CGColor(red: red, green: green, blue: blue, alpha: alpha)) }
    public func setStrokeColor(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) { setStrokeColor(CGColor(red: red, green: green, blue: blue, alpha: alpha)) }
    public func setFillColor(gray: CGFloat, alpha: CGFloat) { setFillColor(CGColor(gray: gray, alpha: alpha)) }
    public func setStrokeColor(gray: CGFloat, alpha: CGFloat) { setStrokeColor(CGColor(gray: gray, alpha: alpha)) }
    public func setLineWidth(_ w: CGFloat) { state.lineWidth = w }
    public func setLineCap(_ cap: CGLineCap) { state.cap = cap }
    public func setLineJoin(_ join: CGLineJoin) { state.join = join }
    public func setMiterLimit(_ limit: CGFloat) { state.miterLimit = limit }
    public func setLineDash(phase: CGFloat, lengths: [CGFloat]) { state.dashPhase = phase; state.dashes = lengths }
    public func setAlpha(_ alpha: CGFloat) { state.alpha = alpha }
    public func setBlendMode(_ mode: CGBlendMode) { state.blend = mode }
    public func setShouldAntialias(_ v: Bool) { state.antialias = v }
    public func setAllowsAntialiasing(_ v: Bool) {}
    public var interpolationQuality: CGInterpolationQuality {
        get { state.interpolation }
        set { state.interpolation = newValue }
    }
    public var textMatrix: CGAffineTransform {
        get { state.textMatrix }
        set { state.textMatrix = newValue }
    }
    /// Where the next text drawn starts (CoreText's `CTLineDraw`): the text matrix's translation.
    public var textPosition: CGPoint {
        get { CGPoint(x: state.textMatrix.tx, y: state.textMatrix.ty) }
        set { state.textMatrix.tx = newValue.x; state.textMatrix.ty = newValue.y }
    }
    public func setTextDrawingMode(_ mode: CGTextDrawingMode) { state.textDrawingMode = mode }
    public func setShadow(offset: CGSize, blur: CGFloat, color: CGColor?) {
        if let color, color.alpha > 0 {
            state.shadow = (offset, blur, Self.premultiplied(color))
        } else {
            state.shadow = nil
        }
    }
    public func setShadow(offset: CGSize, blur: CGFloat) {
        setShadow(offset: offset, blur: blur, color: CGColor(gray: 0, alpha: 1.0 / 3.0))
    }

    static func premultiplied(_ c: CGColor) -> Rasterizer.Color {
        let rgba = c.rgba
        return Rasterizer.Color(straightR: Float(rgba.r), g: Float(rgba.g), b: Float(rgba.b), a: Float(rgba.a))
    }

    // MARK: Path construction (user space; stored in device space)

    public func beginPath() { currentPath = CGMutablePath() }
    public func move(to p: CGPoint) { currentPath.move(to: p, transform: state.ctm) }
    public func addLine(to p: CGPoint) { currentPath.addLine(to: p, transform: state.ctm) }
    public func addLines(between points: [CGPoint]) { currentPath.addLines(between: points, transform: state.ctm) }
    public func addCurve(to end: CGPoint, control1: CGPoint, control2: CGPoint) {
        currentPath.addCurve(to: end, control1: control1, control2: control2, transform: state.ctm)
    }
    public func addQuadCurve(to end: CGPoint, control: CGPoint) { currentPath.addQuadCurve(to: end, control: control, transform: state.ctm) }
    public func addRect(_ rect: CGRect) { currentPath.addRect(rect, transform: state.ctm) }
    public func addRects(_ rects: [CGRect]) { currentPath.addRects(rects, transform: state.ctm) }
    public func addEllipse(in rect: CGRect) { currentPath.addEllipse(in: rect, transform: state.ctm) }
    public func addArc(center: CGPoint, radius: CGFloat, startAngle: CGFloat, endAngle: CGFloat, clockwise: Bool) {
        currentPath.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: clockwise, transform: state.ctm)
    }
    public func addArc(tangent1End: CGPoint, tangent2End: CGPoint, radius: CGFloat) {
        // Built in user space, then moved to device space.
        let user = CGMutablePath()
        user.move(to: convertToUserSpace(currentPath.currentPoint))
        user.addArc(tangent1End: tangent1End, tangent2End: tangent2End, radius: radius)
        for e in user.elements.dropFirst() { currentPath.elements.append(e.applying(state.ctm)) }
    }
    public func addPath(_ path: CGPath) { currentPath.addPath(path, transform: state.ctm) }
    public func closePath() { currentPath.closeSubpath() }

    public var isPathEmpty: Bool { currentPath.isEmpty }
    public var currentPointOfPath: CGPoint { convertToUserSpace(currentPath.currentPoint) }
    public var boundingBoxOfPath: CGRect { currentPath.boundingBox.applying(state.ctm.inverted()) }
    public var path: CGPath? { currentPath.copy(using: [state.ctm.inverted()]) }

    // MARK: Painting

    public func fillPath(using rule: CGPathFillRule = .winding) {
        paint(fill: (rule == .winding ? .nonZero : .evenOdd), stroke: false)
    }
    public func strokePath() { paint(fill: nil, stroke: true) }
    public func drawPath(using mode: CGPathDrawingMode) {
        switch mode {
        case .fill: paint(fill: .nonZero, stroke: false)
        case .eoFill: paint(fill: .evenOdd, stroke: false)
        case .stroke: paint(fill: nil, stroke: true)
        case .fillStroke: paint(fill: .nonZero, stroke: true)
        case .eoFillStroke: paint(fill: .evenOdd, stroke: true)
        }
    }
    public func fill(_ rect: CGRect) {
        if fillUpright(rect) { beginPath(); return }
        beginPath(); addRect(rect); fillPath()
    }

    /// Fills a rectangle whose sides stay level on the bitmap straight into its pixels, touching no others, with
    /// the coverage a path would get. False (for a path to do it) with a shadow, a rotation or a recorder.
    private func fillUpright(_ rect: CGRect) -> Bool {
        let t = state.ctm
        guard recorder == nil, state.shadow == nil, t.b == 0, t.c == 0 else { return false }
        let r = rect.standardized.applying(t)
        guard r.minX.isFinite, r.minY.isFinite, r.maxX.isFinite, r.maxY.isFinite else { return false }
        bitmap.fillRect(x0: Float(r.minX), y0: Float(r.minY), x1: Float(r.maxX), y1: Float(r.maxY),
                        color: state.fill.scaled(Float(state.alpha)), clip: state.clip, blend: state.blend.rasterizer)
        return true
    }
    public func fill(_ rects: [CGRect]) { beginPath(); addRects(rects); fillPath() }
    public func fillEllipse(in rect: CGRect) { beginPath(); addEllipse(in: rect); fillPath() }
    public func stroke(_ rect: CGRect) { beginPath(); addRect(rect); strokePath() }
    public func stroke(_ rect: CGRect, width: CGFloat) { saveGState(); setLineWidth(width); stroke(rect); restoreGState() }
    public func strokeEllipse(in rect: CGRect) { beginPath(); addEllipse(in: rect); strokePath() }
    public func strokeLineSegments(between points: [CGPoint]) {
        beginPath()
        var i = 0
        while i + 1 < points.count { move(to: points[i]); addLine(to: points[i + 1]); i += 2 }
        strokePath()
    }
    public func clear(_ rect: CGRect) {
        saveGState(); setBlendMode(.clear); fill(rect); restoreGState()
    }

    private func paint(fill rule: FillRule?, stroke: Bool) {
        if recorder != nil { recordPaint(fill: rule, stroke: stroke); return }
        let path = currentPath.rasterizerPath()
        currentPath = CGMutablePath()
        if let rule {
            let mask = Coverage.mask(path: path, rule: rule, width: width, height: height)
            composite(mask, color: state.fill)
        }
        if stroke {
            // Stroke width scales with the CTM.
            let scale = Float(sqrt(abs(state.ctm.a * state.ctm.d - state.ctm.b * state.ctm.c)))
            let style = StrokeStyle(
                width: Float(state.lineWidth) * scale,
                cap: state.cap == .round ? .round : state.cap == .square ? .square : .butt,
                join: state.join == .round ? .round : state.join == .bevel ? .bevel : .miter,
                miterLimit: Float(state.miterLimit), dashes: state.dashes.map { Float($0) * scale },
                dashPhase: Float(state.dashPhase) * scale)
            let polys = Stroker.polygons(for: path, style: style)
            let mask = Coverage.mask(polygons: polys, rule: .nonZero, width: width, height: height)
            composite(mask, color: state.stroke)
        }
    }

    /// Paints `mask` (device-space coverage) with `color`, honouring alpha, clip, blend mode and shadow.
    /// UIKit's text drawing uses this for glyphs.
    public func composite(_ mask: CoverageMask, color: Rasterizer.Color) {
        if recorder != nil { record(.mask(mask, color: Self.straight(color))); return }
        if let shadow = state.shadow {
            let shadowMask = Self.shadowMask(mask, offset: deviceOffset(shadow.offset), blur: Float(shadow.blur))
            bitmap.fill(mask: shadowMask, color: shadow.color.scaled(Float(state.alpha)), clip: state.clip, blend: state.blend.rasterizer)
        }
        bitmap.fill(mask: mask, color: color.scaled(Float(state.alpha)), clip: state.clip, blend: state.blend.rasterizer)
    }

    /// Shadow offsets ignore the CTM's rotation and flip: as on iOS, a positive height moves the shadow
    /// down the screen. They scale with the context (points to pixels).
    private func deviceOffset(_ size: CGSize) -> (Int, Int) {
        let scale = sqrt(abs(state.ctm.a * state.ctm.d - state.ctm.b * state.ctm.c))
        return (Int((size.width * scale).rounded()), Int((size.height * scale).rounded()))
    }

    static func shadowMask(_ mask: CoverageMask, offset: (Int, Int), blur: Float) -> CoverageMask {
        var out = CoverageMask(width: mask.width, height: mask.height)
        for y in 0..<mask.height {
            let sy = y - offset.1
            guard sy >= 0, sy < mask.height else { continue }
            for x in 0..<mask.width {
                let sx = x - offset.0
                guard sx >= 0, sx < mask.width else { continue }
                out.values[y * mask.width + x] = mask.values[sy * mask.width + sx]
            }
        }
        out.minY = 0; out.maxY = mask.height - 1
        let radius = Int((blur / 2).rounded())
        guard radius > 0 else { return out }
        for _ in 0..<3 { boxBlur(&out, radius: radius) }
        return out
    }

    static func boxBlur(_ m: inout CoverageMask, radius r: Int) {
        let w = m.width, h = m.height
        var tmp = m.values
        let scale = 1 / Float(2 * r + 1)
        for y in 0..<h {
            var sum: Float = 0
            for x in -r...r { sum += m.values[y * w + max(0, min(w - 1, x))] }
            for x in 0..<w {
                tmp[y * w + x] = sum * scale
                sum += m.values[y * w + min(w - 1, x + r + 1)] - m.values[y * w + max(0, x - r)]
            }
        }
        for x in 0..<w {
            var sum: Float = 0
            for y in -r...r { sum += tmp[max(0, min(h - 1, y)) * w + x] }
            for y in 0..<h {
                m.values[y * w + x] = sum * scale
                sum += tmp[min(h - 1, y + r + 1) * w + x] - tmp[max(0, y - r) * w + x]
            }
        }
    }

    // MARK: Clipping

    public func clip(using rule: CGPathFillRule = .winding) {
        if recorder != nil {
            state.recordedClips.append(CGRecordedClip(path: CGPath(elements: currentPath.elements), rule: rule))
            currentPath = CGMutablePath()
            return
        }
        let mask = Coverage.mask(path: currentPath.rasterizerPath(), rule: rule == .winding ? .nonZero : .evenOdd, width: width, height: height)
        currentPath = CGMutablePath()
        intersectClip(mask)
    }
    public func clip(to rect: CGRect) { beginPath(); addRect(rect); clip() }
    public func clip(to rects: [CGRect]) { beginPath(); addRects(rects); clip() }
    public func resetClip() { state.clip = nil; state.recordedClips = [] }
    public var boundingBoxOfClipPath: CGRect {
        if recorder != nil { return recordedClipBounds }
        guard let clip = state.clip, clip.minY <= clip.maxY else {
            return state.clip == nil ? CGRect(x: 0, y: 0, width: width, height: height).applying(state.ctm.inverted()) : .zero
        }
        return CGRect(x: 0, y: clip.minY, width: width, height: clip.maxY - clip.minY + 1).applying(state.ctm.inverted())
    }
    private func intersectClip(_ mask: CoverageMask) {
        if var existing = state.clip { existing.intersect(mask); state.clip = existing } else { state.clip = mask }
    }

    // MARK: Images and gradients

    /// Draws `image` into `rect` (user space). As on iOS, the image's top row lands at the rect's max-y
    /// edge in user space, which UIKit's flipped coordinates turn into the top.
    public func draw(_ image: CGImage, in rect: CGRect) {
        let sx = rect.width / CGFloat(image.width), sy = rect.height / CGFloat(image.height)
        // Image space (y down from its top row) → user space (y up) → device space.
        let toUser = CGAffineTransform(a: sx, b: 0, c: 0, d: -sy, tx: rect.minX, ty: rect.maxY)
        let t = toUser.concatenating(state.ctm)
        if recorder != nil { record(.image(image, transform: t, interpolate: state.interpolation != .none)); return }
        let transform = Rasterizer.Transform(a: Float(t.a), b: Float(t.b), c: Float(t.c), d: Float(t.d), tx: Float(t.tx), ty: Float(t.ty))
        bitmap.draw(image.bitmap, transform: transform, alpha: Float(state.alpha), clip: state.clip,
                    blend: state.blend.rasterizer, smooth: state.interpolation != .none)
    }

    public func draw(_ image: CGImage, in rect: CGRect, byTiling: Bool) {
        guard byTiling, rect.width > 0, rect.height > 0 else { draw(image, in: rect); return }
        let bounds = boundingBoxOfClipPath
        var y = rect.minY - ((rect.minY - bounds.minY) / rect.height).rounded(.up) * rect.height
        while y < bounds.maxY {
            var x = rect.minX - ((rect.minX - bounds.minX) / rect.width).rounded(.up) * rect.width
            while x < bounds.maxX { draw(image, in: CGRect(x: x, y: y, width: rect.width, height: rect.height)); x += rect.width }
            y += rect.height
        }
    }

    public func drawLinearGradient(_ gradient: CGGradient, start: CGPoint, end: CGPoint, options: CGGradientDrawingOptions) {
        let s = start.applying(state.ctm), e = end.applying(state.ctm)
        if recorder != nil { record(.linearGradient(gradient, start: s, end: e, options: options)); return }
        let dx = e.x - s.x, dy = e.y - s.y, len2 = dx * dx + dy * dy
        let full = CoverageMask(width: width, height: height, fill: 1)
        let alpha = Float(state.alpha)
        bitmap.composite(mask: full, clip: state.clip, blend: state.blend.rasterizer) { x, y in
            var t = len2 > 0 ? ((CGFloat(x) + 0.5 - s.x) * dx + (CGFloat(y) + 0.5 - s.y) * dy) / len2 : 0
            if t < 0 { if !options.contains(.drawsBeforeStartLocation) { return .clear }; t = 0 }
            if t > 1 { if !options.contains(.drawsAfterEndLocation) { return .clear }; t = 1 }
            let c = gradient.color(at: t)
            return Rasterizer.Color(straightR: Float(c.r), g: Float(c.g), b: Float(c.b), a: Float(c.a) * alpha)
        }
    }

    public func drawRadialGradient(_ gradient: CGGradient, startCenter: CGPoint, startRadius: CGFloat, endCenter: CGPoint,
                                   endRadius: CGFloat, options: CGGradientDrawingOptions) {
        // Concentric approximation: interpolate centers and radii along t.
        let scale = sqrt(abs(state.ctm.a * state.ctm.d - state.ctm.b * state.ctm.c))
        let c0 = startCenter.applying(state.ctm), c1 = endCenter.applying(state.ctm)
        let r0 = startRadius * scale, r1 = endRadius * scale
        if recorder != nil {
            record(.radialGradient(gradient, startCenter: c0, startRadius: r0, endCenter: c1, endRadius: r1, options: options))
            return
        }
        let full = CoverageMask(width: width, height: height, fill: 1)
        let alpha = Float(state.alpha)
        bitmap.composite(mask: full, clip: state.clip, blend: state.blend.rasterizer) { x, y in
            let px = CGFloat(x) + 0.5, py = CGFloat(y) + 0.5
            // Solve |p - c(t)| = r(t) for the largest t, with c and r linear in t.
            let cdx = c1.x - c0.x, cdy = c1.y - c0.y, dr = r1 - r0
            let pdx = px - c0.x, pdy = py - c0.y
            let a = cdx * cdx + cdy * cdy - dr * dr
            let b = pdx * cdx + pdy * cdy + r0 * dr
            let c = pdx * pdx + pdy * pdy - r0 * r0
            var t: CGFloat
            if abs(a) < 1e-9 {
                guard b != 0 else { return .clear }
                t = c / (2 * b)
            } else {
                let disc = b * b - a * c
                guard disc >= 0 else { return .clear }
                t = (b + sqrt(disc)) / a
                if r0 + t * dr < 0 { t = (b - sqrt(disc)) / a }
            }
            if t < 0 { if !options.contains(.drawsBeforeStartLocation) { return .clear }; t = 0 }
            if t > 1 { if !options.contains(.drawsAfterEndLocation) { return .clear }; t = 1 }
            let col = gradient.color(at: t)
            return Rasterizer.Color(straightR: Float(col.r), g: Float(col.g), b: Float(col.b), a: Float(col.a) * alpha)
        }
    }

    public func flush() {}
    public func synchronize() {}
}

extension CGPath {
    func copy(using transforms: [CGAffineTransform]) -> CGPath? {
        guard let t = transforms.first else { return copy() }
        return CGPath(elements: elements.map { $0.applying(t) })
    }
}
