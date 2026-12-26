import Compositor
import CoreGraphics
import CoreText
import Foundation
import UIKitFoundationShims

public struct CATextLayerTruncationMode: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let none = Self(rawValue: "none")
    public static let start = Self(rawValue: "start")
    public static let end = Self(rawValue: "end")
    public static let middle = Self(rawValue: "middle")
}

public struct CATextLayerAlignmentMode: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let natural = Self(rawValue: "natural")
    public static let left = Self(rawValue: "left")
    public static let right = Self(rawValue: "right")
    public static let center = Self(rawValue: "center")
    public static let justified = Self(rawValue: "justified")
}

/// Draws a string, plain or attributed, in its bounds with the text engine UIKit's labels use. A plain string is
/// set in `font` at `fontSize` in `foregroundColor`; an attributed string's own attributes are used instead, with
/// CoreText's defaults (12-point Helvetica, black) where it has none. Text starts at the top of the bounds and is
/// clipped to them. It's rasterized on the CPU at `contentsScale` whenever what it shows changes.
open class CATextLayer: CALayer, @unchecked Sendable {
    /// A `String` or an `NSAttributedString`.
    open var string: Any? { didSet { CALayer.markDirty() } }
    /// A font object (`UIFont`), a font name, or nil for Helvetica. Its own size is ignored: `fontSize` is used.
    open var font: Any? { didSet { CALayer.markDirty() } }
    open var fontSize: CGFloat = 36 { didSet { CALayer._willAnimate(self, "fontSize", oldValue); CALayer.markDirty() } }
    open var foregroundColor: CGColor? = CGColor(red: 1, green: 1, blue: 1, alpha: 1) {
        didSet { CALayer._willAnimate(self, "foregroundColor", oldValue); CALayer.markDirty() }
    }
    /// Whether lines wrap at the bounds' width; otherwise each paragraph is one line.
    open var isWrapped = false { didSet { CALayer.markDirty() } }
    open var truncationMode: CATextLayerTruncationMode = .none { didSet { CALayer.markDirty() } }
    open var alignmentMode: CATextLayerAlignmentMode = .natural { didSet { CALayer.markDirty() } }
    open var allowsFontSubpixelQuantization = false

    public required init() { super.init() }
    public override init(layer: Any) {
        super.init(layer: layer)
        if let l = layer as? CATextLayer { _copyText(from: l) }
    }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    private func _copyText(from l: CATextLayer) {
        string = l.string; font = l.font; fontSize = l.fontSize; foregroundColor = l.foregroundColor
        isWrapped = l.isWrapped; truncationMode = l.truncationMode; alignmentMode = l.alignmentMode
        allowsFontSubpixelQuantization = l.allowsFontSubpixelQuantization
    }

    override func _isAnimatableExtraKey(_ key: String) -> Bool { key == "fontSize" || key == "foregroundColor" }

    override func _copyProperties(from l: CALayer) {
        super._copyProperties(from: l)
        if let t = l as? CATextLayer { _copyText(from: t) }
    }

    override func _copyPresentedExtras(to copy: CALayer, at time: CFTimeInterval) {
        guard let copy = copy as? CATextLayer else { return }
        let (size, color) = _presentedStyle(at: time)
        copy.fontSize = size
        copy.foregroundColor = color
    }

    override func _modelValue(_ key: String) -> Any? {
        switch key {
        case "string": return string
        case "font": return font
        case "fontSize": return fontSize
        case "foregroundColor": return foregroundColor
        case "wrapped", "isWrapped": return isWrapped
        case "truncationMode": return truncationMode.rawValue
        case "alignmentMode": return alignmentMode.rawValue
        default: return super._modelValue(key)
        }
    }

    override func _setModelValue(_ key: String, _ value: Any?) {
        switch key {
        case "string": string = value
        case "font": font = value
        case "fontSize": if let x = _cgScalar(value) { fontSize = x }
        case "foregroundColor": foregroundColor = _cgColor(value)
        case "wrapped", "isWrapped": if let b = value as? Bool { isWrapped = b }
        case "truncationMode": if let s = value as? String { truncationMode = CATextLayerTruncationMode(rawValue: s) }
        case "alignmentMode": if let s = value as? String { alignmentMode = CATextLayerAlignmentMode(rawValue: s) }
        default: super._setModelValue(key, value)
        }
    }

    private func _presentedStyle(at time: CFTimeInterval) -> (CGFloat, CGColor?) {
        guard !animationsByKey.isEmpty else { return (fontSize, foregroundColor) }
        let keys = Set(animationsByKey.flatMap { $0.1._rootKeys })
        var size = fontSize, color = foregroundColor
        if keys.contains("fontSize") { size = _cgScalar(_applyAnimations("fontSize", to: fontSize, at: time)) ?? size }
        if keys.contains("foregroundColor") { color = _cgColor(_applyAnimations("foregroundColor", to: foregroundColor, at: time)) }
        return (max(size, 0), color)
    }

    /// The text as the engine sets it, or nil for none.
    func _attributedText(fontSize: CGFloat, color: CGColor?, engine: any _CTTextEngine) -> NSAttributedString? {
        switch string {
        case let attributed as NSAttributedString:
            return attributed.length > 0 ? attributed : nil
        case let plain as String:
            guard !plain.isEmpty else { return nil }
            return NSAttributedString(string: plain, attributes: engine.attributes(font: font, fontSize: fontSize, color: color))
        default:
            return nil
        }
    }

    var _boxStyle: _CTTextBoxStyle {
        let truncation = [CATextLayerTruncationMode.start: 1, .end: 2, .middle: 3][truncationMode] ?? 0
        let alignment = [CATextLayerAlignmentMode.left: 1, .right: 2, .center: 3, .justified: 4][alignmentMode] ?? 0
        return _CTTextBoxStyle(wrapped: isWrapped, truncation: truncation, alignment: alignment)
    }

    private var _engine: (any _CTTextEngine)? { _CTTextEngines.engine(forFont: font) ?? _CTTextEngines.engine(for: string as? NSAttributedString) }

    /// Draws the text, as `render(in:)` and `display()` do.
    open override func draw(in ctx: CGContext) {
        guard let engine = _engine, let text = _attributedText(fontSize: fontSize, color: foregroundColor, engine: engine) else { return }
        CALayer.drawCount += 1
        engine.drawText(text, in: bounds, style: _boxStyle, in: ctx)
    }

    /// What the cached bitmap shows.
    struct _Drawn: Equatable {
        var string: Any?, font: Any?, fontSize: CGFloat, color: CGColor?
        var bounds: CGRect, scale: CGFloat
        var wrapped: Bool, truncation: CATextLayerTruncationMode, alignment: CATextLayerAlignmentMode

        static func same(_ a: Any?, _ b: Any?) -> Bool {
            switch (a, b) {
            case (nil, nil): return true
            case let (x as String, y as String): return x == y
            case let (x as NSAttributedString, y as NSAttributedString): return x === y || x.isEqual(to: y)
            case let (x as AnyObject, y as AnyObject): return x === y
            default: return false
            }
        }

        static func == (a: _Drawn, b: _Drawn) -> Bool {
            a.bounds == b.bounds && a.scale == b.scale && a.wrapped == b.wrapped && a.truncation == b.truncation
                && a.alignment == b.alignment && a.fontSize == b.fontSize && a.color == b.color
                && same(a.string, b.string) && same(a.font, b.font)
        }
    }

    private var _cache: (drawn: _Drawn, contents: RenderNode.Contents?)?

    override func _dynamicContents(at time: CFTimeInterval, bounds: CGRect) -> RenderNode.Contents? {
        guard let engine = _engine else { return nil }
        let (size, color) = _presentedStyle(at: time)
        // As on iOS, a mutable attributed string changed in place shows once the layer redraws for another reason.
        let drawn = _Drawn(string: string, font: font, fontSize: size, color: color, bounds: bounds, scale: max(contentsScale, 1),
                           wrapped: isWrapped, truncation: truncationMode, alignment: alignmentMode)
        if let cache = _cache, cache.drawn == drawn { return cache.contents }
        let contents = _rasterize(drawn, text: _attributedText(fontSize: size, color: color, engine: engine), engine: engine)
        _cache = (drawn, contents)
        return contents
    }

    private func _rasterize(_ d: _Drawn, text: NSAttributedString?, engine: any _CTTextEngine) -> RenderNode.Contents? {
        guard let text, d.bounds.width > 0, d.bounds.height > 0 else { return nil }
        let maxSide: CGFloat = 4096
        let scale = min(d.scale, maxSide / d.bounds.width, maxSide / d.bounds.height)
        let w = Int((d.bounds.width * scale).rounded(.up)), h = Int((d.bounds.height * scale).rounded(.up))
        guard w > 0, h > 0, let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                                 space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: scale, y: -scale)
        ctx.translateBy(x: -d.bounds.minX, y: -d.bounds.minY)
        engine.drawText(text, in: d.bounds, style: _boxStyle, in: ctx)
        guard let image = ctx.makeImage() else { return nil }
        let texture = Texture(id: UInt64(image.identifier), version: 0, bitmap: image.bitmap)
        return RenderNode.Contents(texture: texture, frame: SIMD4(Float(d.bounds.minX), Float(d.bounds.minY),
                                                                  Float(d.bounds.width), Float(d.bounds.height)))
    }
}
