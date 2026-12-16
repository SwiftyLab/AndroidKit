import Foundation
import CoreGraphics
import UIKitFoundationShims
import Rasterizer
import TextEngine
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

// MARK: - Paragraph style

struct _ParagraphValues {
    var alignment: NSTextAlignment = .natural
    var lineBreakMode: NSLineBreakMode = .byWordWrapping
    var lineSpacing: CGFloat = 0
    var paragraphSpacing: CGFloat = 0
    var paragraphSpacingBefore: CGFloat = 0
    var lineHeightMultiple: CGFloat = 0
    var minimumLineHeight: CGFloat = 0
    var maximumLineHeight: CGFloat = 0
    var firstLineHeadIndent: CGFloat = 0
    var headIndent: CGFloat = 0
    var tailIndent: CGFloat = 0
    var hyphenationFactor: Float = 0
    var defaultTabInterval: CGFloat = 0
    var baseWritingDirection: NSWritingDirection = .natural
    var allowsDefaultTighteningForTruncation = false
    var lineBreakStrategy: NSParagraphStyle.LineBreakStrategy = .standard
    var usesDefaultHyphenation = false
    var tabStops: [NSTextTab] = _ParagraphValues.defaultTabStops
    var textBlocks: [NSTextBlock] = []
    var textLists: [NSTextList] = []

    /// iOS's default: 12 left tabs, 28 points apart.
    nonisolated(unsafe) static let defaultTabStops = (1...12).map { NSTextTab(textAlignment: .left, location: CGFloat($0) * 28) }
}

open class NSParagraphStyle: NSObject {
    /// Keeps CoreFoundation from mistaking this object for a CF type: see `_cfSwiftObjectHeader`.
    private let _cfHeader = _cfSwiftObjectHeader
    var _values = _ParagraphValues()

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init() }

    open class var `default`: NSParagraphStyle { NSParagraphStyle() }

    open var alignment: NSTextAlignment { _values.alignment }
    open var lineBreakMode: NSLineBreakMode { _values.lineBreakMode }
    open var lineSpacing: CGFloat { _values.lineSpacing }
    open var paragraphSpacing: CGFloat { _values.paragraphSpacing }
    open var paragraphSpacingBefore: CGFloat { _values.paragraphSpacingBefore }
    open var lineHeightMultiple: CGFloat { _values.lineHeightMultiple }
    open var minimumLineHeight: CGFloat { _values.minimumLineHeight }
    open var maximumLineHeight: CGFloat { _values.maximumLineHeight }
    open var firstLineHeadIndent: CGFloat { _values.firstLineHeadIndent }
    open var headIndent: CGFloat { _values.headIndent }
    open var tailIndent: CGFloat { _values.tailIndent }
    open var hyphenationFactor: Float { _values.hyphenationFactor }
    open var defaultTabInterval: CGFloat { _values.defaultTabInterval }
    open var baseWritingDirection: NSWritingDirection { _values.baseWritingDirection }
    open var allowsDefaultTighteningForTruncation: Bool { _values.allowsDefaultTighteningForTruncation }
    open var lineBreakStrategy: NSParagraphStyle.LineBreakStrategy { _values.lineBreakStrategy }
    open var usesDefaultHyphenation: Bool { _values.usesDefaultHyphenation }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let o = object as? NSParagraphStyle else { return false }
        let a = _values, b = o._values
        return a.alignment == b.alignment && a.lineBreakMode == b.lineBreakMode && a.lineSpacing == b.lineSpacing
            && a.paragraphSpacing == b.paragraphSpacing && a.lineHeightMultiple == b.lineHeightMultiple
            && a.minimumLineHeight == b.minimumLineHeight && a.maximumLineHeight == b.maximumLineHeight
            && a.firstLineHeadIndent == b.firstLineHeadIndent && a.headIndent == b.headIndent && a.tailIndent == b.tailIndent
            && a.paragraphSpacingBefore == b.paragraphSpacingBefore && a.defaultTabInterval == b.defaultTabInterval
            && a.tabStops == b.tabStops && a.textLists.elementsEqual(b.textLists, by: ===)
            && a.textBlocks.elementsEqual(b.textBlocks, by: ===)
    }

    open override var hash: Int {
        var h = Hasher()
        h.combine(_values.alignment); h.combine(_values.lineBreakMode); h.combine(_values.lineSpacing)
        h.combine(_values.lineHeightMultiple); h.combine(_values.firstLineHeadIndent); h.combine(_values.headIndent)
        return h.finalize()
    }

    open var tabStops: [NSTextTab] { _values.tabStops }
    open var textBlocks: [NSTextBlock] { _values.textBlocks }
    open var textLists: [NSTextList] { _values.textLists }

    /// Right to left for the languages written that way (Arabic, Hebrew, Persian, Urdu and others), else left
    /// to right. With no language, the user's preferred language decides.
    open class func defaultWritingDirection(forLanguage languageName: String?) -> NSWritingDirection {
        let code = languageName ?? Locale.preferredLanguages.first ?? "en"
        let base = code.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init)?.lowercased() ?? code
        let rightToLeft: Set<String> = ["ar", "he", "iw", "fa", "ur", "yi", "ps", "sd", "ug", "ckb", "dv", "syr", "arc", "ku"]
        return rightToLeft.contains(base) ? .rightToLeft : .leftToRight
    }

    // MARK: @generated stubs begin NSParagraphStyle
    // MARK: @generated stubs end
}

extension NSParagraphStyle: NSCopying, NSMutableCopying {
    public func copy(with zone: NSZone? = nil) -> Any {
        let c = NSParagraphStyle()
        c._values = _values
        return c
    }

    public func mutableCopy(with zone: NSZone? = nil) -> Any {
        let c = NSMutableParagraphStyle()
        c._values = _values
        return c
    }
}

open class NSMutableParagraphStyle: NSParagraphStyle {
    open override var alignment: NSTextAlignment { get { _values.alignment } set { _values.alignment = newValue } }
    open override var lineBreakMode: NSLineBreakMode { get { _values.lineBreakMode } set { _values.lineBreakMode = newValue } }
    open override var lineSpacing: CGFloat { get { _values.lineSpacing } set { _values.lineSpacing = newValue } }
    open override var paragraphSpacing: CGFloat { get { _values.paragraphSpacing } set { _values.paragraphSpacing = newValue } }
    open override var paragraphSpacingBefore: CGFloat { get { _values.paragraphSpacingBefore } set { _values.paragraphSpacingBefore = newValue } }
    open override var lineHeightMultiple: CGFloat { get { _values.lineHeightMultiple } set { _values.lineHeightMultiple = newValue } }
    open override var minimumLineHeight: CGFloat { get { _values.minimumLineHeight } set { _values.minimumLineHeight = newValue } }
    open override var maximumLineHeight: CGFloat { get { _values.maximumLineHeight } set { _values.maximumLineHeight = newValue } }
    open override var firstLineHeadIndent: CGFloat { get { _values.firstLineHeadIndent } set { _values.firstLineHeadIndent = newValue } }
    open override var headIndent: CGFloat { get { _values.headIndent } set { _values.headIndent = newValue } }
    open override var tailIndent: CGFloat { get { _values.tailIndent } set { _values.tailIndent = newValue } }
    open override var hyphenationFactor: Float { get { _values.hyphenationFactor } set { _values.hyphenationFactor = newValue } }
    open override var defaultTabInterval: CGFloat { get { _values.defaultTabInterval } set { _values.defaultTabInterval = newValue } }
    open override var baseWritingDirection: NSWritingDirection { get { _values.baseWritingDirection } set { _values.baseWritingDirection = newValue } }
    open override var allowsDefaultTighteningForTruncation: Bool {
        get { _values.allowsDefaultTighteningForTruncation } set { _values.allowsDefaultTighteningForTruncation = newValue }
    }
    open override var lineBreakStrategy: NSParagraphStyle.LineBreakStrategy { get { _values.lineBreakStrategy } set { _values.lineBreakStrategy = newValue } }
    open override var usesDefaultHyphenation: Bool { get { _values.usesDefaultHyphenation } set { _values.usesDefaultHyphenation = newValue } }

    open func setParagraphStyle(_ obj: NSParagraphStyle) { _values = obj._values }

    open override var tabStops: [NSTextTab] {
        get { _values.tabStops }
        set { _values.tabStops = newValue.sorted { $0.location < $1.location } }
    }
    open override var textBlocks: [NSTextBlock] { get { _values.textBlocks } set { _values.textBlocks = newValue } }
    open override var textLists: [NSTextList] { get { _values.textLists } set { _values.textLists = newValue } }

    /// Adds a tab stop, keeping them in order of location.
    open func addTabStop(_ anObject: NSTextTab) {
        _values.tabStops.append(anObject)
        _values.tabStops.sort { $0.location < $1.location }
    }

    open func removeTabStop(_ anObject: NSTextTab) {
        if let i = _values.tabStops.firstIndex(of: anObject) { _values.tabStops.remove(at: i) }
    }

    // MARK: @generated stubs begin NSMutableParagraphStyle
    // MARK: @generated stubs end
}

open class NSShadow: NSObject {
    /// Keeps CoreFoundation from mistaking this object for a CF type: see `_cfSwiftObjectHeader`.
    private let _cfHeader = _cfSwiftObjectHeader
    open var shadowOffset: CGSize = .zero
    open var shadowBlurRadius: CGFloat = 0
    open var shadowColor: Any?

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init() }

    // MARK: @generated stubs begin NSShadow
    // MARK: @generated stubs end
}

// MARK: - Layout and drawing

/// How one span of text is painted (the layout's run tags index these).
struct _TextStyle {
    var color: UIColor
    var backgroundColor: UIColor?
    var underline: Bool
    var strikethrough: Bool
    var shadow: NSShadow?
    /// The `NSUnderlineStyle` raw values: thickness, double, pattern and by-word bits.
    var underlineStyle = 0
    var strikethroughStyle = 0
    var underlineColor: UIColor?
    var strikethroughColor: UIColor?
}

/// Attributed text laid out by TextEngine, in points with y down from the text's top-left.
struct _TextBlock {
    var layout: TextLayout
    var styles: [_TextStyle]
    /// Attachments (`NSTextAttachment` or `NSAdaptiveImageGlyph`) and their frames, from TextKit layout.
    var attachments: [(object: AnyObject, index: Int, frame: CGRect)] = []
    /// Text blocks' and table cells' backgrounds and borders, from TextKit layout.
    var decorations: [_TKDecoration] = []

    var size: CGSize { CGSize(width: CGFloat(layout.size.x), height: CGFloat(layout.size.y)) }
    var isTruncated: Bool { layout.isTruncated }
    var lineCount: Int { layout.lines.count }

    static let empty = _TextBlock(layout: TextLayout.make([]), styles: [])
}

enum _Text {
    static func number(_ value: Any?) -> CGFloat? {
        switch value {
        case let v as CGFloat: return v
        case let v as Double: return CGFloat(v)
        case let v as Float: return CGFloat(v)
        case let v as Int: return CGFloat(v)
        case let v as NSNumber: return CGFloat(v.doubleValue)
        default: return nil
        }
    }

    static func alignment(_ a: NSTextAlignment) -> TextAlignment {
        switch a {
        case .left: return .left
        case .center: return .center
        case .right: return .right
        case .justified: return .justified
        case .natural: return .natural
        }
    }

    static func lineBreak(_ m: NSLineBreakMode) -> LineBreakMode {
        switch m {
        case .byWordWrapping: return .wordWrap
        case .byCharWrapping: return .charWrap
        case .byClipping: return .clip
        case .byTruncatingHead: return .truncateHead
        case .byTruncatingTail: return .truncateTail
        case .byTruncatingMiddle: return .truncateMiddle
        }
    }

    /// Lays out `text`. `width` is `.infinity` for one line per paragraph; `maximumLines` 0 means any.
    /// The paragraph style is the first character's, with `alignment`/`lineBreakMode` overriding it.
    static func layout(_ text: NSAttributedString, width: CGFloat, maximumLines: Int = 0,
                       defaultFont: UIFont = .systemFont(ofSize: 12), defaultColor: UIColor = .black,
                       alignment: NSTextAlignment? = nil, lineBreakMode: NSLineBreakMode? = nil, paragraphMarker: String?? = nil) -> _TextBlock {
        let runs = text._runs
        if needsTextKit(text.string, runs) {
            return textKitLayout(text, width: width, maximumLines: maximumLines, defaultFont: defaultFont, defaultColor: defaultColor,
                                 alignment: alignment, lineBreakMode: lineBreakMode, paragraphMarker: paragraphMarker)
        }
        var spans: [TextSpan] = []
        var styles: [_TextStyle] = []
        var paragraph: NSParagraphStyle?
        var missingFont: UIFont?
        let string = text.string as NSString
        for run in runs {
            let attrs = run.attributes
            if paragraph == nil { paragraph = attrs[.paragraphStyle] as? NSParagraphStyle }
            let font = (attrs[.font] as? UIFont) ?? defaultFont
            guard let face = font._face else {
                if missingFont == nil || font.pointSize > missingFont!.pointSize { missingFont = font }
                continue
            }
            let underlineStyle = Int(number(attrs[.underlineStyle]) ?? 0)
            let strikeStyle = Int(number(attrs[.strikethroughStyle]) ?? 0)
            var textStyle = _TextStyle(color: (attrs[.foregroundColor] as? UIColor) ?? defaultColor,
                                       backgroundColor: attrs[.backgroundColor] as? UIColor,
                                       underline: underlineStyle != 0, strikethrough: strikeStyle != 0, shadow: attrs[.shadow] as? NSShadow)
            textStyle.underlineStyle = underlineStyle
            textStyle.strikethroughStyle = strikeStyle
            textStyle.underlineColor = attrs[.underlineColor] as? UIColor
            textStyle.strikethroughColor = attrs[.strikethroughColor] as? UIColor
            styles.append(textStyle)
            spans.append(TextSpan(text: string.substring(with: run.range), face: face, size: Float(font.pointSize),
                                  kern: Float(number(attrs[.kern]) ?? 0), baselineOffset: Float(number(attrs[.baselineOffset]) ?? 0),
                                  tag: styles.count - 1))
        }
        var style = ParagraphStyle()
        if let p = paragraph {
            style.alignment = Self.alignment(p.alignment)
            style.lineBreakMode = lineBreak(p.lineBreakMode)
            style.lineSpacing = Float(p.lineSpacing)
            style.paragraphSpacing = Float(p.paragraphSpacing)
            style.lineHeightMultiple = Float(p.lineHeightMultiple)
            style.minimumLineHeight = Float(p.minimumLineHeight)
            style.maximumLineHeight = Float(p.maximumLineHeight)
            style.firstLineHeadIndent = Float(p.firstLineHeadIndent)
            style.headIndent = Float(p.headIndent)
        }
        if let alignment { style.alignment = Self.alignment(alignment) }
        if let lineBreakMode { style.lineBreakMode = lineBreak(lineBreakMode) }
        if spans.isEmpty, let font = missingFont {
            return _TextBlock(layout: estimate(text.string, font: font, width: width, maximumLines: maximumLines), styles: [])
        }
        let layout = TextLayout.make(spans, width: width.isFinite ? Float(max(width, 0)) : .infinity,
                                     maximumLines: maximumLines, style: style, fonts: _Fonts.collection)
        return _TextBlock(layout: layout, styles: styles)
    }

    /// Whether TextEngine's one-style paragraphs can't lay `text` out: it has attachments, tabs, lists or blocks.
    static func needsTextKit(_ text: NSAttributedString) -> Bool { needsTextKit(text.string, text._runs) }

    private static func needsTextKit(_ string: String, _ runs: [NSAttributedString._Run]) -> Bool {
        let ns = string as NSString
        guard ns.length > 0 else { return false }
        if ns.range(of: "\t").location != NSNotFound || ns.range(of: "\u{FFFC}").location != NSNotFound { return true }
        return runs.contains {
            guard let p = $0.attributes[.paragraphStyle] as? NSParagraphStyle else { return false }
            return !p.textLists.isEmpty || !p.textBlocks.isEmpty
        }
    }

    /// Lays `text` out with TextKit 1's typesetter in a container `width` wide (no padding), as a `_TextBlock`.
    static func textKitLayout(_ text: NSAttributedString, width: CGFloat, maximumLines: Int, defaultFont: UIFont, defaultColor: UIColor,
                              alignment: NSTextAlignment?, lineBreakMode: NSLineBreakMode?, paragraphMarker: String?? = nil,
                              defaultAlignment: NSTextAlignment = .natural) -> _TextBlock {
        let text = text._ownCopy()
        let container = NSTextContainer(size: CGSize(width: width.isFinite ? max(width, 0.01) : 0, height: 0))
        container.lineFragmentPadding = 0
        container.maximumNumberOfLines = maximumLines
        var settings = _TKSettings()
        settings.defaultFont = defaultFont
        settings.defaultColor = defaultColor
        settings.alignment = alignment
        settings.defaultAlignment = defaultAlignment
        settings.paragraphMarker = paragraphMarker
        let firstStyle = text.length > 0 ? text.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle : nil
        settings.lineBreakMode = lineBreakMode ?? firstStyle?.lineBreakMode ?? .byWordWrapping
        let r = _Typesetter(text: text, containers: [container], settings: settings, layoutManager: nil).run()
        return block(from: r, container: 0, textLength: text.length)
    }

    /// A TextKit layout's lines in one container as a `_TextBlock`.
    static func block(from r: _TKResult, container: Int, textLength: Int) -> _TextBlock {
        var lines: [TextLine] = []
        var attachments: [(object: AnyObject, index: Int, frame: CGRect)] = []
        var width: CGFloat = 0, height: CGFloat = 0
        for l in r.lines where l.container == container {
            var line = l.line
            line.runs += l.extraRuns
            lines.append(line)
            width = max(width, l.usedRect.maxX)
            height = max(height, l.usedRect.maxY)
            for a in l.attachments { attachments.append((a.object, a.index, a.frame)) }
        }
        for d in r.decorations where d.container == container { height = max(height, d.frame.maxY) }
        let truncated = r.firstUnlaid < textLength || r.lines.contains { $0.truncated != nil }
        var block = _TextBlock(layout: TextLayout(lines: lines, size: SIMD2(Float(width), Float(height)), isTruncated: truncated), styles: r.styles)
        block.attachments = attachments
        block.decorations = r.decorations.filter { $0.container == container }
        return block
    }

    /// The size of text that has no font to set it in (no font files at all): half an em per character and
    /// the font's fallback line height, wrapped at `width`. Nothing is drawn.
    static func estimate(_ string: String, font: UIFont, width: CGFloat, maximumLines: Int) -> TextLayout {
        let advance = Float(font.pointSize) / 2, lineHeight = Float(font.lineHeight)
        let available = width.isFinite ? Float(max(width, 0)) : .infinity
        var lines = 0, used: Float = 0
        for paragraph in string.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let natural = Float(paragraph.unicodeScalars.count) * advance
            let count = available.isFinite && available > 0 ? max(1, Int((natural / available).rounded(.up))) : 1
            lines += count
            used = max(used, min(natural, available))
        }
        let truncated = maximumLines > 0 && lines > maximumLines
        if truncated { lines = maximumLines }
        return TextLayout(size: SIMD2(used, Float(lines) * lineHeight), isTruncated: truncated)
    }

    static func attributed(_ string: String, _ attrs: [NSAttributedString.Key: Any]?) -> NSAttributedString {
        NSAttributedString(string: string, attributes: attrs ?? [:])
    }

    /// Draws `block` with its top-left at `origin` (user space) into `ctx`. Lines whose bottom passes
    /// `maxHeight` are left out, except the first.
    static func draw(_ block: _TextBlock, at origin: CGPoint, maxHeight: CGFloat = .infinity, in ctx: CGContext) {
        let t = ctx.ctm
        let scale = sqrt(abs(t.a * t.d - t.b * t.c))
        guard scale > 0 else { return }
        let lines = block.layout.lines.enumerated().filter { i, line in
            i == 0 || CGFloat(line.origin.y + line.height) <= maxHeight + 0.5
        }.map(\.element)
        drawDecorations(block.decorations, at: origin, in: ctx)

        // Backgrounds, then glyphs per style, then decorations.
        for line in lines {
            for run in line.runs where run.tag < block.styles.count {
                guard let bg = block.styles[run.tag].backgroundColor, let (x0, x1) = extent(run) else { continue }
                ctx.saveGState()
                ctx.setFillColor(bg.cgColor)
                ctx.fill(CGRect(x: origin.x + x0, y: origin.y + CGFloat(line.origin.y), width: x1 - x0, height: CGFloat(line.height)))
                ctx.restoreGState()
            }
        }

        var masks: [Int: CoverageMask] = [:]
        // Color glyphs (emoji) draw as images, after the text, in their own colors, except that COLR
        // `foreground` paints take the text color (opaque: the whole image fades by its alpha below).
        var colorGlyphs: [(image: GlyphImage, x: Int, y: Int, tag: Int)] = []
        // The color glyphs' silhouettes, per style with a shadow: the shape of their shadows.
        var colorShadowMasks: [Int: CoverageMask] = [:]
        // A PDF context gets glyph outlines (see _PDFText), per style.
        var outlines: [Int: CGMutablePath] = [:]
        for line in lines {
            for run in line.runs {
                let pixelSize = run.size * Float(scale)
                let style = run.tag < block.styles.count ? block.styles[run.tag] : nil
                var foreground: Rasterizer.Color?
                if run.face.hasColorGlyphs, let c = style?.color._components {
                    foreground = Rasterizer.Color(r: Float(c.r), g: Float(c.g), b: Float(c.b), a: 1)
                }
                for (glyph, p) in zip(run.glyphs, run.positions) {
                    if ctx.isRecording, _PDFText.addOutline(face: run.face, size: run.size, glyph: glyph,
                                                            at: CGPoint(x: origin.x + CGFloat(p.x), y: origin.y + CGFloat(p.y)),
                                                            into: &outlines[run.tag]) { continue }
                    let device = CGPoint(x: origin.x + CGFloat(p.x), y: origin.y + CGFloat(p.y)).applying(t)
                    let fx = Float(device.x).rounded(.down)
                    let image = run.face.image(glyph: glyph, pixelSize: pixelSize, subpixel: Float(device.x) - fx,
                                               foreground: foreground)
                    guard image.width > 0, image.height > 0 else { continue }
                    if image.color != nil {
                        let x = Int(Float(device.x).rounded()) + image.left, y = Int(Float(device.y).rounded()) - image.top
                        colorGlyphs.append((image, x, y, run.tag))
                        if style?.shadow != nil {
                            accumulate(image, x: x, y: y,
                                       into: &colorShadowMasks[run.tag, default: CoverageMask(width: ctx.width, height: ctx.height)])
                        }
                        continue
                    }
                    // In place: a mask taken out of the dictionary and put back is as big as the canvas and would
                    // be copied for every glyph.
                    accumulate(image, x: Int(fx) + image.left, y: Int(Float(device.y).rounded()) - image.top,
                               into: &masks[run.tag, default: CoverageMask(width: ctx.width, height: ctx.height)])
                }
            }
        }
        // Color glyphs' shadows, under all the text: their alpha as the mask, painted clear so only the
        // shadow shows.
        for (tag, mask) in colorShadowMasks.sorted(by: { $0.key < $1.key }) {
            guard let shadow = block.styles[tag].shadow else { continue }
            let color = (shadow.shadowColor as? UIColor)?.cgColor ?? UIColor(white: 0, alpha: 1.0 / 3.0).cgColor
            ctx.saveGState()
            ctx.setShadow(offset: shadow.shadowOffset, blur: shadow.shadowBlurRadius, color: color)
            ctx.composite(mask, color: .clear)
            ctx.restoreGState()
        }
        _PDFText.fill(outlines, colors: { $0 < block.styles.count ? block.styles[$0].color.cgColor : UIColor.black.cgColor }, in: ctx)
        for (tag, mask) in masks.sorted(by: { $0.key < $1.key }) {
            let style = tag < block.styles.count ? block.styles[tag] : _TextStyle(color: .black, underline: false, strikethrough: false)
            ctx.saveGState()
            if let shadow = style.shadow {
                let color = (shadow.shadowColor as? UIColor)?.cgColor ?? UIColor(white: 0, alpha: 1.0 / 3.0).cgColor
                ctx.setShadow(offset: shadow.shadowOffset, blur: shadow.shadowBlurRadius, color: color)
            }
            let c = style.color._components
            ctx.composite(mask, color: Rasterizer.Color(straightR: Float(c.r), g: Float(c.g), b: Float(c.b), a: Float(c.a)))
            ctx.restoreGState()
        }
        if !colorGlyphs.isEmpty {
            // Draw in device pixels: a y-flip as the whole CTM, so an image's top row lands at the rect's top.
            ctx.saveGState()
            ctx.concatenate(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: 0).concatenating(t.inverted()))
            for g in colorGlyphs {
                guard var bitmap = g.image.color else { continue }
                // Faded by the text color's alpha.
                let alpha = g.tag < block.styles.count ? Float(block.styles[g.tag].color._components.a) : 1
                if alpha < 1 {
                    for i in bitmap.pixels.indices { bitmap.pixels[i] = UInt8(Float(bitmap.pixels[i]) * max(0, alpha) + 0.5) }
                }
                ctx.draw(CGImage(bitmap: bitmap), in: CGRect(x: g.x, y: -g.y - bitmap.height, width: bitmap.width, height: bitmap.height))
            }
            ctx.restoreGState()
        }

        for line in lines {
            for run in line.runs where run.tag < block.styles.count {
                let style = block.styles[run.tag]
                guard style.underline || style.strikethrough, let (x0, x1) = extent(run) else { continue }
                let thickness = max(CGFloat(run.size) / 14, 1 / scale)
                let baseline = origin.y + CGFloat(line.baseline)
                if style.underline {
                    drawRule(style: style.underlineStyle, color: style.underlineColor ?? style.color, from: origin.x + x0, to: origin.x + x1,
                             y: baseline + CGFloat(run.size) * 0.1, thickness: thickness, in: ctx)
                }
                if style.strikethrough {
                    drawRule(style: style.strikethroughStyle, color: style.strikethroughColor ?? style.color, from: origin.x + x0,
                             to: origin.x + x1, y: baseline - CGFloat(run.size) * 0.3, thickness: thickness, in: ctx)
                }
            }
        }
        for a in block.attachments where a.frame.minY < maxHeight + 0.5 || a.frame.minY <= 0 {
            drawAttachment(a.object, index: a.index, frame: a.frame.offsetBy(dx: origin.x, dy: origin.y), container: nil)
        }
    }

    /// A run's horizontal extent: first pen position to the last glyph's advance (estimated from its image).
    private static func extent(_ run: PositionedRun) -> (CGFloat, CGFloat)? {
        guard let first = run.positions.first, let last = run.positions.last, let g = run.glyphs.last else { return nil }
        let image = run.face.image(glyph: g, pixelSize: run.size)
        return (CGFloat(first.x), CGFloat(last.x) + CGFloat(max(image.left + image.width, 0)))
    }

    private static func accumulate(_ image: GlyphImage, x: Int, y: Int, into mask: inout CoverageMask) {
        let x0 = max(0, -x), y0 = max(0, -y)
        let x1 = min(image.width, mask.width - x), y1 = min(image.height, mask.height - y)
        guard x0 < x1, y0 < y1 else { return }
        image.coverage.withUnsafeBufferPointer { src in
            mask.values.withUnsafeMutableBufferPointer { dst in
                for row in y0..<y1 {
                    let s = row * image.width, d = (y + row) * mask.width + x
                    for col in x0..<x1 {
                        let v = Float(src[s + col]) * (1.0 / 255.0)
                        if v > 0 { dst[d + col] = min(1, dst[d + col] + v) }
                    }
                }
            }
        }
        mask.minY = min(mask.minY, y + y0)
        mask.maxY = max(mask.maxY, y + y1 - 1)
    }
}

// MARK: - NSString and NSAttributedString drawing

extension NSAttributedString {
    public func size() -> CGSize { _Text.layout(self, width: .infinity).size }

    public func boundingRect(with size: CGSize, options: NSStringDrawingOptions = [], context: NSStringDrawingContext?) -> CGRect {
        let block = _drawingBlock(size: size, options: options, context: context)
        var s = block.size
        if options.contains(.truncatesLastVisibleLine), size.height > 0 { s.height = min(s.height, size.height) }
        return CGRect(origin: .zero, size: s)
    }

    public func draw(at point: CGPoint) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        _Text.draw(_Text.layout(self, width: .infinity), at: point, in: ctx)
    }

    public func draw(in rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.saveGState()
        ctx.clip(to: rect)
        _Text.draw(_Text.layout(self, width: rect.width), at: rect.origin, maxHeight: rect.height, in: ctx)
        ctx.restoreGState()
    }

    public func draw(with rect: CGRect, options: NSStringDrawingOptions = [], context: NSStringDrawingContext?) {
        let block = _drawingBlock(size: rect.size, options: options, context: context)
        context?._totalBounds.origin = rect.origin
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        _Text.draw(block, at: rect.origin, maxHeight: options.contains(.truncatesLastVisibleLine) ? rect.height : .infinity, in: ctx)
    }
}

extension NSString {
    public func size(withAttributes attrs: [NSAttributedString.Key: Any]? = nil) -> CGSize {
        _Text.attributed(self as String, attrs).size()
    }

    public func boundingRect(with size: CGSize, options: NSStringDrawingOptions = [], attributes: [NSAttributedString.Key: Any]? = nil, context: NSStringDrawingContext?) -> CGRect {
        _Text.attributed(self as String, attributes).boundingRect(with: size, options: options, context: context)
    }

    public func draw(at point: CGPoint, withAttributes attrs: [NSAttributedString.Key: Any]? = nil) {
        _Text.attributed(self as String, attrs).draw(at: point)
    }

    public func draw(in rect: CGRect, withAttributes attrs: [NSAttributedString.Key: Any]? = nil) {
        _Text.attributed(self as String, attrs).draw(in: rect)
    }

    public func draw(with rect: CGRect, options: NSStringDrawingOptions = [], attributes: [NSAttributedString.Key: Any]? = nil, context: NSStringDrawingContext?) {
        _Text.attributed(self as String, attributes).draw(with: rect, options: options, context: context)
    }
}

/// On iOS these reach `String` through Foundation's bridging; here String forwards to NSString.
extension StringProtocol {
    public func size(withAttributes attrs: [NSAttributedString.Key: Any]? = nil) -> CGSize {
        NSString(string: String(self)).size(withAttributes: attrs)
    }

    public func boundingRect(with size: CGSize, options: NSStringDrawingOptions = [], attributes: [NSAttributedString.Key: Any]? = nil, context: NSStringDrawingContext?) -> CGRect {
        NSString(string: String(self)).boundingRect(with: size, options: options, attributes: attributes, context: context)
    }

    public func draw(at point: CGPoint, withAttributes attrs: [NSAttributedString.Key: Any]? = nil) {
        NSString(string: String(self)).draw(at: point, withAttributes: attrs)
    }

    public func draw(in rect: CGRect, withAttributes attrs: [NSAttributedString.Key: Any]? = nil) {
        NSString(string: String(self)).draw(in: rect, withAttributes: attrs)
    }

    public func draw(with rect: CGRect, options: NSStringDrawingOptions = [], attributes: [NSAttributedString.Key: Any]? = nil, context: NSStringDrawingContext?) {
        NSString(string: String(self)).draw(with: rect, options: options, attributes: attributes, context: context)
    }
}
