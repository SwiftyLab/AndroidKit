import Foundation
import CoreGraphics
import UIKitFoundationShims
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// MARK: - Context stack

/// Each thread has its own stack, as on iOS.
enum _GraphicsStack {
    static var contexts: [CGContext] {
        get { _ThreadState.current.contexts }
        _modify { yield &_ThreadState.current.contexts }
    }
    /// Contexts made by `UIGraphicsBeginImageContext`, with their scale.
    static var imageContexts: [(CGContext, CGFloat)] {
        get { _ThreadState.current.imageContexts }
        _modify { yield &_ThreadState.current.imageContexts }
    }

    /// A bitmap context for `size` points at `scale`, set up like UIKit's: y down, in points.
    static func makeContext(size: CGSize, scale: CGFloat, origin: CGPoint = .zero) -> CGContext? {
        let w = Int((size.width * scale).rounded(.up)), h = Int((size.height * scale).rounded(.up))
        guard w > 0, h > 0, let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                                 space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: scale, y: -scale)
        ctx.translateBy(x: -origin.x, y: -origin.y)
        return ctx
    }
}

public func UIGraphicsGetCurrentContext() -> CGContext? { _GraphicsStack.contexts.last }
public func UIGraphicsPushContext(_ context: CGContext) { _GraphicsStack.contexts.append(context) }
public func UIGraphicsPopContext() { _ = _GraphicsStack.contexts.popLast() }

public func UIGraphicsBeginImageContext(_ size: CGSize) { UIGraphicsBeginImageContextWithOptions(size, false, 1) }

public func UIGraphicsBeginImageContextWithOptions(_ size: CGSize, _ opaque: Bool, _ scale: CGFloat) {
    let s = scale > 0 ? scale : UIScreen._mainScale
    guard let ctx = _GraphicsStack.makeContext(size: size, scale: s) else { return }
    _GraphicsStack.imageContexts.append((ctx, s))
    UIGraphicsPushContext(ctx)
}

public func UIGraphicsGetImageFromCurrentImageContext() -> UIImage? {
    guard let (ctx, scale) = _GraphicsStack.imageContexts.last, ctx === UIGraphicsGetCurrentContext(),
          let image = ctx.makeImage() else { return nil }
    return UIImage(cgImage: image, scale: scale, orientation: .up)
}

public func UIGraphicsEndImageContext() {
    guard let (ctx, _) = _GraphicsStack.imageContexts.popLast() else { return }
    if let i = _GraphicsStack.contexts.lastIndex(where: { $0 === ctx }) { _GraphicsStack.contexts.remove(at: i) }
}

public func UIRectFill(_ rect: CGRect) { UIGraphicsGetCurrentContext()?.fill(rect) }

public func UIRectFillUsingBlendMode(_ rect: CGRect, _ blendMode: CGBlendMode) {
    guard let ctx = UIGraphicsGetCurrentContext() else { return }
    ctx.saveGState(); ctx.setBlendMode(blendMode); ctx.fill(rect); ctx.restoreGState()
}

/// A one-point frame drawn inside the rect, as on iOS.
public func UIRectFrame(_ rect: CGRect) {
    guard let ctx = UIGraphicsGetCurrentContext() else { return }
    ctx.stroke(rect.insetBy(dx: 0.5, dy: 0.5), width: 1)
}

public func UIRectFrameUsingBlendMode(_ rect: CGRect, _ blendMode: CGBlendMode) {
    guard let ctx = UIGraphicsGetCurrentContext() else { return }
    ctx.saveGState(); ctx.setBlendMode(blendMode); UIRectFrame(rect); ctx.restoreGState()
}

public func UIRectClip(_ rect: CGRect) { UIGraphicsGetCurrentContext()?.clip(to: rect) }

// MARK: - Geometry

extension CGRect {
    public func inset(by insets: UIEdgeInsets) -> CGRect {
        CGRect(x: origin.x + insets.left, y: origin.y + insets.top,
               width: size.width - insets.left - insets.right, height: size.height - insets.top - insets.bottom)
    }
}

public func UIEdgeInsetsEqualToEdgeInsets(_ insets1: UIEdgeInsets, _ insets2: UIEdgeInsets) -> Bool { insets1 == insets2 }

// MARK: - Renderers

open class UIGraphicsRendererFormat: NSObject {
    var _bounds: CGRect = .zero

    public required override init() { super.init() }

    open var bounds: CGRect { _bounds }
    open class func `default`() -> Self { Self() }
    open class func preferred() -> Self { Self() }

    // MARK: @generated stubs begin UIGraphicsRendererFormat
    // MARK: @generated stubs end
}

open class UIGraphicsImageRendererFormat: UIGraphicsRendererFormat {
    open var scale: CGFloat = UIScreen._mainScale
    open var opaque = false
    open var prefersExtendedRange = false
    open var preferredRange: UIGraphicsImageRendererFormat.Range = .automatic
    open var supportsHighDynamicRange: Bool { false }

    public required init() { super.init() }

    public convenience init(for traitCollection: UITraitCollection) {
        self.init()
        if traitCollection.displayScale > 0 { scale = traitCollection.displayScale }
    }

    // MARK: @generated stubs begin UIGraphicsImageRendererFormat
    // MARK: @generated stubs end
}

open class UIGraphicsRendererContext: NSObject {
    let _cgContext: CGContext
    let _format: UIGraphicsRendererFormat

    init(_cgContext: CGContext, format: UIGraphicsRendererFormat) {
        self._cgContext = _cgContext
        _format = format
        super.init()
    }

    open var cgContext: CGContext { _cgContext }
    open var format: UIGraphicsRendererFormat { _format }

    open func fill(_ rect: CGRect) { _cgContext.fill(rect) }
    open func fill(_ rect: CGRect, blendMode: CGBlendMode) {
        _cgContext.saveGState(); _cgContext.setBlendMode(blendMode); _cgContext.fill(rect); _cgContext.restoreGState()
    }
    open func stroke(_ rect: CGRect) { _cgContext.stroke(rect) }
    open func stroke(_ rect: CGRect, blendMode: CGBlendMode) {
        _cgContext.saveGState(); _cgContext.setBlendMode(blendMode); _cgContext.stroke(rect); _cgContext.restoreGState()
    }
    open func clip(to rect: CGRect) { _cgContext.clip(to: rect) }

    // MARK: @generated stubs begin UIGraphicsRendererContext
    // MARK: @generated stubs end
}

open class UIGraphicsImageRendererContext: UIGraphicsRendererContext {
    open var currentImage: UIImage {
        let scale = (format as? UIGraphicsImageRendererFormat)?.scale ?? 1
        guard let image = cgContext.makeImage() else { return UIImage() }
        return UIImage(cgImage: image, scale: scale, orientation: .up)
    }

    // MARK: @generated stubs begin UIGraphicsImageRendererContext
    // MARK: @generated stubs end
}

open class UIGraphicsRenderer: NSObject {
    let _format: UIGraphicsRendererFormat

    public init(bounds: CGRect, format: UIGraphicsRendererFormat) {
        _format = format
        _format._bounds = bounds
        super.init()
    }

    public convenience init(bounds: CGRect) { self.init(bounds: bounds, format: .default()) }

    public override init() {
        _format = UIGraphicsRendererFormat()
        super.init()
    }

    open var format: UIGraphicsRendererFormat { _format }
    open var allowsImageOutput: Bool { true }

    open class func rendererContextClass() -> AnyClass { UIGraphicsRendererContext.self }
    open class func context(with format: UIGraphicsRendererFormat) -> CGContext? {
        _GraphicsStack.makeContext(size: format.bounds.size, scale: 1, origin: format.bounds.origin)
    }
    open class func prepare(_ context: CGContext, with rendererContext: UIGraphicsRendererContext) {}

    open func runDrawingActions(_ drawingActions: (UIGraphicsRendererContext) -> Void, completionActions: ((UIGraphicsRendererContext) -> Void)? = nil) throws {
        guard let ctx = type(of: self).context(with: format) else { return }
        let rc = UIGraphicsRendererContext(_cgContext: ctx, format: format)
        type(of: self).prepare(ctx, with: rc)
        UIGraphicsPushContext(ctx)
        drawingActions(rc)
        UIGraphicsPopContext()
        completionActions?(rc)
    }

    // MARK: @generated stubs begin UIGraphicsRenderer
    // MARK: @generated stubs end
}

open class UIGraphicsImageRenderer: UIGraphicsRenderer {
    public init(size: CGSize, format: UIGraphicsImageRendererFormat) {
        super.init(bounds: CGRect(origin: .zero, size: size), format: format)
    }

    public convenience init(size: CGSize) { self.init(size: size, format: UIGraphicsImageRendererFormat()) }

    public init(bounds: CGRect, format: UIGraphicsImageRendererFormat) {
        super.init(bounds: bounds, format: format)
    }

    public convenience init(bounds: CGRect) { self.init(bounds: bounds, format: UIGraphicsImageRendererFormat()) }

    public override init() { super.init(bounds: .zero, format: UIGraphicsImageRendererFormat()) }

    private var _imageFormat: UIGraphicsImageRendererFormat {
        (format as? UIGraphicsImageRendererFormat) ?? UIGraphicsImageRendererFormat()
    }

    open func image(actions: (UIGraphicsImageRendererContext) -> Void) -> UIImage {
        let f = _imageFormat
        guard let ctx = _GraphicsStack.makeContext(size: f.bounds.size, scale: f.scale, origin: f.bounds.origin) else { return UIImage() }
        let rc = UIGraphicsImageRendererContext(_cgContext: ctx, format: f)
        UIGraphicsPushContext(ctx)
        actions(rc)
        UIGraphicsPopContext()
        guard let image = ctx.makeImage() else { return UIImage() }
        return UIImage(cgImage: image, scale: f.scale, orientation: .up)
    }

    /// The drawing as a PNG file (the system's encoder, else UIKit's own).
    @discardableResult open func pngData(actions: (UIGraphicsImageRendererContext) -> Void) -> Data {
        image(actions: actions).pngData() ?? Data()
    }

    /// The drawing as a JPEG file; empty without the system's encoder (headless tests).
    @discardableResult open func jpegData(withCompressionQuality compressionQuality: CGFloat, actions: (UIGraphicsImageRendererContext) -> Void) -> Data {
        image(actions: actions).jpegData(compressionQuality: compressionQuality) ?? Data()
    }

    // MARK: @generated stubs begin UIGraphicsImageRenderer
    // MARK: @generated stubs end
}

// MARK: - UIBezierPath

open class UIBezierPath: NSObject {
    var _path = CGMutablePath()
    open var lineWidth: CGFloat = 1
    open var lineCapStyle: CGLineCap = .butt
    open var lineJoinStyle: CGLineJoin = .miter
    open var miterLimit: CGFloat = 10
    open var flatness: CGFloat = 0.6
    open var usesEvenOddFillRule = false
    var _dashes: [CGFloat] = []
    var _dashPhase: CGFloat = 0

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init() }

    public convenience init(rect: CGRect) {
        self.init()
        _path.addRect(rect)
    }

    public convenience init(ovalIn rect: CGRect) {
        self.init()
        _path.addEllipse(in: rect)
    }

    public convenience init(roundedRect rect: CGRect, cornerRadius: CGFloat) {
        self.init(roundedRect: rect, byRoundingCorners: .allCorners, cornerRadii: CGSize(width: cornerRadius, height: cornerRadius))
    }

    public convenience init(roundedRect rect: CGRect, byRoundingCorners corners: UIRectCorner, cornerRadii: CGSize) {
        self.init()
        let r = min(max(cornerRadii.width, 0), rect.width / 2, rect.height / 2)
        func radius(_ c: UIRectCorner) -> CGFloat { corners.contains(c) ? r : 0 }
        let tl = radius(.topLeft), tr = radius(.topRight), br = radius(.bottomRight), bl = radius(.bottomLeft)
        _path.move(to: CGPoint(x: rect.minX + tl, y: rect.minY))
        _path.addLine(to: CGPoint(x: rect.maxX - tr, y: rect.minY))
        if tr > 0 { _path.addArc(center: CGPoint(x: rect.maxX - tr, y: rect.minY + tr), radius: tr, startAngle: -.pi / 2, endAngle: 0, clockwise: false) }
        _path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - br))
        if br > 0 { _path.addArc(center: CGPoint(x: rect.maxX - br, y: rect.maxY - br), radius: br, startAngle: 0, endAngle: .pi / 2, clockwise: false) }
        _path.addLine(to: CGPoint(x: rect.minX + bl, y: rect.maxY))
        if bl > 0 { _path.addArc(center: CGPoint(x: rect.minX + bl, y: rect.maxY - bl), radius: bl, startAngle: .pi / 2, endAngle: .pi, clockwise: false) }
        _path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + tl))
        if tl > 0 { _path.addArc(center: CGPoint(x: rect.minX + tl, y: rect.minY + tl), radius: tl, startAngle: .pi, endAngle: 3 * .pi / 2, clockwise: false) }
        _path.closeSubpath()
    }

    /// `clockwise` is in UIKit's y-down coordinates, as on iOS.
    public convenience init(arcCenter center: CGPoint, radius: CGFloat, startAngle: CGFloat, endAngle: CGFloat, clockwise: Bool) {
        self.init()
        addArc(withCenter: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: clockwise)
    }

    public convenience init(cgPath CGPath: CGPath) {
        self.init()
        _path.addPath(CGPath)
    }

    open var cgPath: CGPath {
        get { _path.copy() ?? CGMutablePath() }
        set { _path = CGMutablePath(); _path.addPath(newValue) }
    }

    // MARK: Construction

    open func move(to point: CGPoint) { _path.move(to: point) }
    open func addLine(to point: CGPoint) { _path.addLine(to: point) }
    open func addCurve(to endPoint: CGPoint, controlPoint1: CGPoint, controlPoint2: CGPoint) {
        _path.addCurve(to: endPoint, control1: controlPoint1, control2: controlPoint2)
    }
    open func addQuadCurve(to endPoint: CGPoint, controlPoint: CGPoint) { _path.addQuadCurve(to: endPoint, control: controlPoint) }

    /// UIKit's `clockwise` is clockwise on screen (y down), which is CoreGraphics' `clockwise: false`
    /// in its y-up convention; the angles themselves are the same numbers.
    open func addArc(withCenter center: CGPoint, radius: CGFloat, startAngle: CGFloat, endAngle: CGFloat, clockwise: Bool) {
        _path.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: !clockwise)
    }

    open func close() { _path.closeSubpath() }
    open func removeAllPoints() { _path = CGMutablePath() }
    open func append(_ bezierPath: UIBezierPath) { _path.addPath(bezierPath._path) }

    open func apply(_ transform: CGAffineTransform) {
        let old = _path
        _path = CGMutablePath()
        _path.addPath(old, transform: transform)
    }

    open func reversing() -> UIBezierPath {
        let result = UIBezierPath()
        result.lineWidth = lineWidth; result.lineCapStyle = lineCapStyle; result.lineJoinStyle = lineJoinStyle
        result.miterLimit = miterLimit; result.usesEvenOddFillRule = usesEvenOddFillRule
        // Split into subpaths, each a start point and segments, and emit them back to front.
        enum Segment { case line(CGPoint), quad(CGPoint, CGPoint), cubic(CGPoint, CGPoint, CGPoint) }
        var subpaths: [(start: CGPoint, segments: [(Segment, from: CGPoint)], closed: Bool)] = []
        var current = CGPoint.zero
        for e in _path.elements {
            switch e {
            case .moveToPoint(let p): subpaths.append((p, [], false)); current = p
            case .addLineToPoint(let p):
                if subpaths.isEmpty { subpaths.append((current, [], false)) }
                subpaths[subpaths.count - 1].segments.append((.line(p), current)); current = p
            case .addQuadCurveToPoint(let c, let p):
                if subpaths.isEmpty { subpaths.append((current, [], false)) }
                subpaths[subpaths.count - 1].segments.append((.quad(c, p), current)); current = p
            case .addCurveToPoint(let c1, let c2, let p):
                if subpaths.isEmpty { subpaths.append((current, [], false)) }
                subpaths[subpaths.count - 1].segments.append((.cubic(c1, c2, p), current)); current = p
            case .closeSubpath:
                if !subpaths.isEmpty { subpaths[subpaths.count - 1].closed = true; current = subpaths[subpaths.count - 1].start }
            }
        }
        for sub in subpaths.reversed() {
            let end: CGPoint
            switch sub.segments.last?.0 {
            case .line(let p)?, .quad(_, let p)?, .cubic(_, _, let p)?: end = p
            case nil: end = sub.start
            }
            result._path.move(to: end)
            for (seg, from) in sub.segments.reversed() {
                switch seg {
                case .line: result._path.addLine(to: from)
                case .quad(let c, _): result._path.addQuadCurve(to: from, control: c)
                case .cubic(let c1, let c2, _): result._path.addCurve(to: from, control1: c2, control2: c1)
                }
            }
            if sub.closed { result._path.closeSubpath() }
        }
        return result
    }

    // MARK: Queries

    open var isEmpty: Bool { _path.isEmpty }
    open var bounds: CGRect { _path.boundingBoxOfPath }
    open var currentPoint: CGPoint { _path.currentPoint }
    open func contains(_ point: CGPoint) -> Bool { _path.contains(point, using: usesEvenOddFillRule ? .evenOdd : .winding) }

    open func setLineDash(_ pattern: UnsafePointer<CGFloat>?, count: Int, phase: CGFloat) {
        _dashes = pattern.map { Array(UnsafeBufferPointer(start: $0, count: count)) } ?? []
        _dashPhase = phase
    }

    open func getLineDash(_ pattern: UnsafeMutablePointer<CGFloat>?, count: UnsafeMutablePointer<Int>?, phase: UnsafeMutablePointer<CGFloat>?) {
        if let pattern { for (i, d) in _dashes.enumerated() { pattern[i] = d } }
        count?.pointee = _dashes.count
        phase?.pointee = _dashPhase
    }

    // MARK: Drawing

    private func _applyStroke(_ ctx: CGContext) {
        ctx.setLineWidth(lineWidth)
        ctx.setLineCap(lineCapStyle)
        ctx.setLineJoin(lineJoinStyle)
        ctx.setMiterLimit(miterLimit)
        ctx.setLineDash(phase: _dashPhase, lengths: _dashes)
    }

    open func fill() {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.beginPath(); ctx.addPath(_path)
        ctx.fillPath(using: usesEvenOddFillRule ? .evenOdd : .winding)
    }

    open func fill(with blendMode: CGBlendMode, alpha: CGFloat) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.saveGState(); ctx.setBlendMode(blendMode); ctx.setAlpha(alpha)
        fill()
        ctx.restoreGState()
    }

    open func stroke() {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.saveGState(); _applyStroke(ctx)
        ctx.beginPath(); ctx.addPath(_path); ctx.strokePath()
        ctx.restoreGState()
    }

    open func stroke(with blendMode: CGBlendMode, alpha: CGFloat) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.saveGState(); ctx.setBlendMode(blendMode); ctx.setAlpha(alpha)
        stroke()
        ctx.restoreGState()
    }

    open func addClip() {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.beginPath(); ctx.addPath(_path)
        ctx.clip(using: usesEvenOddFillRule ? .evenOdd : .winding)
    }

    // MARK: @generated stubs begin UIBezierPath
    // MARK: @generated stubs end
}
