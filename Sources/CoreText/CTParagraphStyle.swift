import CoreGraphics
import Foundation

/// A paragraph's alignment, indents, spacing, line heights, tab stops and line breaking. UIKit's text engine
/// reads it as the `NSParagraphStyle` with the same values when it sets text.
public final class CTParagraphStyle: NSObject, @unchecked Sendable {
    private let _cfHeader: UInt64 = 0x3FF << 8
    public internal(set) var _alignment: CTTextAlignment = .natural
    public internal(set) var _firstLineHeadIndent: CGFloat = 0
    public internal(set) var _headIndent: CGFloat = 0
    public internal(set) var _tailIndent: CGFloat = 0
    public internal(set) var _tabStops: [CTTextTab] = CTParagraphStyle.defaultTabStops
    public internal(set) var _defaultTabInterval: CGFloat = 0
    public internal(set) var _lineBreakMode: CTLineBreakMode = .byWordWrapping
    public internal(set) var _lineHeightMultiple: CGFloat = 0
    public internal(set) var _maximumLineHeight: CGFloat = 0
    public internal(set) var _minimumLineHeight: CGFloat = 0
    public internal(set) var _lineSpacing: CGFloat = 0
    public internal(set) var _paragraphSpacing: CGFloat = 0
    public internal(set) var _paragraphSpacingBefore: CGFloat = 0
    public internal(set) var _baseWritingDirection: CTWritingDirection = .natural
    public internal(set) var _maximumLineSpacing: CGFloat = 0
    public internal(set) var _minimumLineSpacing: CGFloat = 0
    public internal(set) var _lineSpacingAdjustment: CGFloat = 0
    public internal(set) var _lineBoundsOptions: CTLineBoundsOptions = []

    /// Twelve left tabs, 28 points apart, as iOS gives a style without its own.
    static var defaultTabStops: [CTTextTab] { (1...12).map { CTTextTab(alignment: .left, location: Double($0) * 28, options: nil) } }

    override init() { super.init() }

    func copy() -> CTParagraphStyle {
        let c = CTParagraphStyle()
        c._alignment = _alignment; c._firstLineHeadIndent = _firstLineHeadIndent; c._headIndent = _headIndent
        c._tailIndent = _tailIndent; c._tabStops = _tabStops; c._defaultTabInterval = _defaultTabInterval
        c._lineBreakMode = _lineBreakMode; c._lineHeightMultiple = _lineHeightMultiple; c._maximumLineHeight = _maximumLineHeight
        c._minimumLineHeight = _minimumLineHeight; c._lineSpacing = _lineSpacing; c._paragraphSpacing = _paragraphSpacing
        c._paragraphSpacingBefore = _paragraphSpacingBefore; c._baseWritingDirection = _baseWritingDirection
        c._maximumLineSpacing = _maximumLineSpacing; c._minimumLineSpacing = _minimumLineSpacing
        c._lineSpacingAdjustment = _lineSpacingAdjustment; c._lineBoundsOptions = _lineBoundsOptions
        return c
    }

    private var values: [AnyHashable] {
        [_alignment.rawValue, _firstLineHeadIndent, _headIndent, _tailIndent, _tabStops, _defaultTabInterval,
         _lineBreakMode.rawValue, _lineHeightMultiple, _maximumLineHeight, _minimumLineHeight, _lineSpacing, _paragraphSpacing,
         _paragraphSpacingBefore, _baseWritingDirection.rawValue, _maximumLineSpacing, _minimumLineSpacing,
         _lineSpacingAdjustment, _lineBoundsOptions.rawValue]
    }

    public override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? CTParagraphStyle else { return false }
        return other.values == values
    }

    public override var hash: Int { values.hashValue }
}

/// A style from settings: each a specifier and a pointer to its value (a `CTTextAlignment`, a `CGFloat`, a
/// `CFArray` of `CTTextTab`s, …). A setting whose size doesn't match its specifier's type is skipped.
@discardableResult
public func CTParagraphStyleCreate(_ settings: UnsafePointer<CTParagraphStyleSetting>?, _ settingCount: Int) -> CTParagraphStyle {
    let style = CTParagraphStyle()
    guard let settings else { return style }
    for i in 0..<max(settingCount, 0) {
        let s = settings[i]
        func float() -> CGFloat? { s.valueSize == MemoryLayout<CGFloat>.size ? s.value.loadUnaligned(as: CGFloat.self) : nil }
        switch s.spec {
        case .alignment:
            if s.valueSize == MemoryLayout<UInt8>.size, let v = CTTextAlignment(rawValue: s.value.load(as: UInt8.self)) { style._alignment = v }
        case .firstLineHeadIndent: if let v = float() { style._firstLineHeadIndent = v }
        case .headIndent: if let v = float() { style._headIndent = v }
        case .tailIndent: if let v = float() { style._tailIndent = v }
        case .tabStops:
            // CFArray is a Swift array here. Its storage must be loaded as an aligned, managed value.
            guard Int(bitPattern: s.value).isMultiple(of: MemoryLayout<CFArray>.alignment) else { continue }
            if s.valueSize == MemoryLayout<CFArray>.size {
                style._tabStops = s.value.load(as: CFArray.self).compactMap { $0 as? CTTextTab }
            } else if s.valueSize == MemoryLayout<NSArray>.size, let array = s.value.load(as: AnyObject.self) as? NSArray {
                style._tabStops = array.compactMap { $0 as? CTTextTab }
            }
        case .defaultTabInterval: if let v = float() { style._defaultTabInterval = v }
        case .lineBreakMode:
            if s.valueSize == MemoryLayout<UInt8>.size, let v = CTLineBreakMode(rawValue: s.value.load(as: UInt8.self)) { style._lineBreakMode = v }
        case .lineHeightMultiple: if let v = float() { style._lineHeightMultiple = v }
        case .maximumLineHeight: if let v = float() { style._maximumLineHeight = v }
        case .minimumLineHeight: if let v = float() { style._minimumLineHeight = v }
        case .paragraphSpacing: if let v = float() { style._paragraphSpacing = v }
        case .paragraphSpacingBefore: if let v = float() { style._paragraphSpacingBefore = v }
        case .baseWritingDirection:
            if s.valueSize == MemoryLayout<Int8>.size, let v = CTWritingDirection(rawValue: s.value.load(as: Int8.self)) { style._baseWritingDirection = v }
        case .maximumLineSpacing: if let v = float() { style._maximumLineSpacing = v }
        case .minimumLineSpacing: if let v = float() { style._minimumLineSpacing = v }
        case .lineSpacingAdjustment: if let v = float() { style._lineSpacingAdjustment = v }
        case .lineBoundsOptions:
            if s.valueSize == MemoryLayout<CFOptionFlags>.size { style._lineBoundsOptions = CTLineBoundsOptions(rawValue: s.value.loadUnaligned(as: CFOptionFlags.self)) }
        case .count: break
        }
        // The deprecated `kCTParagraphStyleSpecifierLineSpacing` (10) has no case: it sets both line spacings.
    }
    for i in 0..<max(settingCount, 0) where settings[i].spec.rawValue == 10 && settings[i].valueSize == MemoryLayout<CGFloat>.size {
        style._lineSpacing = settings[i].value.loadUnaligned(as: CGFloat.self)
    }
    return style
}

@discardableResult
public func CTParagraphStyleCreateCopy(_ paragraphStyle: CTParagraphStyle) -> CTParagraphStyle { paragraphStyle.copy() }

/// Copies the value for `spec` (its default when the style doesn't set it) into `valueBuffer`; false when the
/// buffer's size isn't the value's.
@discardableResult
public func CTParagraphStyleGetValueForSpecifier(_ paragraphStyle: CTParagraphStyle, _ spec: CTParagraphStyleSpecifier,
                                                 _ valueBufferSize: Int, _ valueBuffer: UnsafeMutableRawPointer) -> Bool {
    let p = paragraphStyle
    func put<T>(_ value: T) -> Bool {
        guard valueBufferSize == MemoryLayout<T>.size else { return false }
        valueBuffer.storeBytes(of: value, as: T.self)
        return true
    }
    switch spec {
    case .alignment: return put(p._alignment.rawValue)
    case .firstLineHeadIndent: return put(p._firstLineHeadIndent)
    case .headIndent: return put(p._headIndent)
    case .tailIndent: return put(p._tailIndent)
    case .tabStops:
        guard valueBufferSize == MemoryLayout<CFArray>.size else { return false }
        valueBuffer.initializeMemory(as: CFArray.self, repeating: p._tabStops as CFArray, count: 1)
        return true
    case .defaultTabInterval: return put(p._defaultTabInterval)
    case .lineBreakMode: return put(p._lineBreakMode.rawValue)
    case .lineHeightMultiple: return put(p._lineHeightMultiple)
    case .maximumLineHeight: return put(p._maximumLineHeight)
    case .minimumLineHeight: return put(p._minimumLineHeight)
    case .paragraphSpacing: return put(p._paragraphSpacing)
    case .paragraphSpacingBefore: return put(p._paragraphSpacingBefore)
    case .baseWritingDirection: return put(p._baseWritingDirection.rawValue)
    case .maximumLineSpacing: return put(p._maximumLineSpacing)
    case .minimumLineSpacing: return put(p._minimumLineSpacing)
    case .lineSpacingAdjustment: return put(p._lineSpacingAdjustment)
    case .lineBoundsOptions: return put(p._lineBoundsOptions.rawValue)
    case .count: return false
    }
}

@discardableResult
public func CTParagraphStyleGetTypeID() -> CFTypeID { 80 }

// MARK: Tabs

/// A tab stop: where it is, and how text aligns to it.
public final class CTTextTab: NSObject, @unchecked Sendable {
    private let _cfHeader: UInt64 = 0x3FF << 8
    public let _alignment: CTTextAlignment
    public let _location: Double
    public let _options: [AnyHashable: Any]?

    init(alignment: CTTextAlignment, location: Double, options: [AnyHashable: Any]?) {
        _alignment = alignment
        _location = location
        _options = options
        super.init()
    }

    public override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? CTTextTab else { return false }
        return other._alignment == _alignment && other._location == _location
    }

    public override var hash: Int { _location.hashValue ^ Int(_alignment.rawValue) }
}

@discardableResult
public func CTTextTabCreate(_ alignment: CTTextAlignment, _ location: Double, _ options: CFDictionary?) -> CTTextTab {
    CTTextTab(alignment: alignment, location: location, options: options)
}

@discardableResult
public func CTTextTabGetAlignment(_ tab: CTTextTab) -> CTTextAlignment { tab._alignment }

@discardableResult
public func CTTextTabGetLocation(_ tab: CTTextTab) -> Double { tab._location }

@discardableResult
public func CTTextTabGetOptions(_ tab: CTTextTab) -> CFDictionary? { tab._options }

@discardableResult
public func CTTextTabGetTypeID() -> CFTypeID { 83 }

// MARK: Glyph infos

/// Which glyph to draw for a string: a glyph of a font, a glyph name, or a character identifier of a
/// character collection. Kept under `kCTGlyphInfoAttributeName`.
public final class CTGlyphInfo: NSObject, @unchecked Sendable {
    private let _cfHeader: UInt64 = 0x3FF << 8
    let glyph: CGGlyph
    let glyphName: String?
    let characterIdentifier: CGFontIndex
    let collection: CTCharacterCollection
    let baseString: String

    init(glyph: CGGlyph, glyphName: String?, characterIdentifier: CGFontIndex, collection: CTCharacterCollection, baseString: String) {
        self.glyph = glyph
        self.glyphName = glyphName
        self.characterIdentifier = characterIdentifier
        self.collection = collection
        self.baseString = baseString
        super.init()
    }
}

@discardableResult
public func CTGlyphInfoCreateWithGlyph(_ glyph: CGGlyph, _ font: CTFont, _ baseString: CFString) -> CTGlyphInfo? {
    CTGlyphInfo(glyph: glyph, glyphName: CTFontCopyNameForGlyph(font, glyph), characterIdentifier: 0, collection: .identityMapping,
                baseString: baseString)
}

/// Nil when the font has no glyph of that name.
@discardableResult
public func CTGlyphInfoCreateWithGlyphName(_ glyphName: CFString, _ font: CTFont, _ baseString: CFString) -> CTGlyphInfo? {
    let glyph = CTFontGetGlyphWithName(font, glyphName)
    guard glyph != 0 else { return nil }
    return CTGlyphInfo(glyph: glyph, glyphName: glyphName, characterIdentifier: 0, collection: .identityMapping, baseString: baseString)
}

@discardableResult
public func CTGlyphInfoCreateWithCharacterIdentifier(_ cid: CGFontIndex, _ collection: CTCharacterCollection,
                                                     _ baseString: CFString) -> CTGlyphInfo? {
    CTGlyphInfo(glyph: collection == .identityMapping ? CGGlyph(cid) : 0, glyphName: nil, characterIdentifier: cid,
                collection: collection, baseString: baseString)
}

@discardableResult
public func CTGlyphInfoGetGlyph(_ glyphInfo: CTGlyphInfo) -> CGGlyph { glyphInfo.glyph }

@discardableResult
public func CTGlyphInfoGetGlyphName(_ glyphInfo: CTGlyphInfo) -> CFString? { glyphInfo.glyphName }

@discardableResult
public func CTGlyphInfoGetCharacterIdentifier(_ glyphInfo: CTGlyphInfo) -> CGFontIndex { glyphInfo.characterIdentifier }

@discardableResult
public func CTGlyphInfoGetCharacterCollection(_ glyphInfo: CTGlyphInfo) -> CTCharacterCollection { glyphInfo.collection }

@discardableResult
public func CTGlyphInfoGetTypeID() -> CFTypeID { 81 }

// MARK: Ruby annotations

/// Small text set above, below or beside base characters (furigana). Kept under `kCTRubyAnnotationAttributeName`;
/// the text engine doesn't draw it.
public final class CTRubyAnnotation: NSObject, @unchecked Sendable {
    private let _cfHeader: UInt64 = 0x3FF << 8
    let alignment: CTRubyAlignment
    let overhang: CTRubyOverhang
    let sizeFactor: CGFloat
    /// By position: before, after, inter-character and inline.
    let texts: [String?]
    let attributes: [AnyHashable: Any]

    init(alignment: CTRubyAlignment, overhang: CTRubyOverhang, sizeFactor: CGFloat, texts: [String?], attributes: [AnyHashable: Any]) {
        self.alignment = alignment
        self.overhang = overhang
        self.sizeFactor = sizeFactor
        self.texts = texts
        self.attributes = attributes
        super.init()
    }
}

/// An annotation from its texts by position (four of them: before, after, inter-character, inline; nil for none).
@discardableResult
public func CTRubyAnnotationCreate(_ alignment: CTRubyAlignment, _ overhang: CTRubyOverhang, _ sizeFactor: CGFloat,
                                   _ text: UnsafeMutablePointer<Unmanaged<NSString>?>) -> CTRubyAnnotation {
    let texts = (0..<Int(CTRubyPosition.count.rawValue)).map { text[$0]?.takeUnretainedValue() as String? }
    return CTRubyAnnotation(alignment: alignment, overhang: overhang, sizeFactor: sizeFactor, texts: texts, attributes: [:])
}

/// An annotation with one text at `position`, and attributes for it (`kCTRubyAnnotationSizeFactorAttributeName`, …).
@discardableResult
public func CTRubyAnnotationCreateWithAttributes(_ alignment: CTRubyAlignment, _ overhang: CTRubyOverhang, _ position: CTRubyPosition,
                                                 _ string: CFString, _ attributes: CFDictionary) -> CTRubyAnnotation {
    var texts = [String?](repeating: nil, count: Int(CTRubyPosition.count.rawValue))
    if Int(position.rawValue) < texts.count { texts[Int(position.rawValue)] = string }
    let factor = _CTDouble(_CTStringKeyed(attributes)?[kCTRubyAnnotationSizeFactorAttributeName as String]).map { CGFloat($0) } ?? 0.5
    return CTRubyAnnotation(alignment: alignment, overhang: overhang, sizeFactor: factor, texts: texts, attributes: attributes)
}

@discardableResult
public func CTRubyAnnotationCreateCopy(_ rubyAnnotation: CTRubyAnnotation) -> CTRubyAnnotation {
    CTRubyAnnotation(alignment: rubyAnnotation.alignment, overhang: rubyAnnotation.overhang, sizeFactor: rubyAnnotation.sizeFactor,
                     texts: rubyAnnotation.texts, attributes: rubyAnnotation.attributes)
}

@discardableResult
public func CTRubyAnnotationGetAlignment(_ rubyAnnotation: CTRubyAnnotation) -> CTRubyAlignment { rubyAnnotation.alignment }

@discardableResult
public func CTRubyAnnotationGetOverhang(_ rubyAnnotation: CTRubyAnnotation) -> CTRubyOverhang { rubyAnnotation.overhang }

@discardableResult
public func CTRubyAnnotationGetSizeFactor(_ rubyAnnotation: CTRubyAnnotation) -> CGFloat { rubyAnnotation.sizeFactor }

@discardableResult
public func CTRubyAnnotationGetTextForPosition(_ rubyAnnotation: CTRubyAnnotation, _ position: CTRubyPosition) -> CFString? {
    let i = Int(position.rawValue)
    return i < rubyAnnotation.texts.count ? rubyAnnotation.texts[i] : nil
}

@discardableResult
public func CTRubyAnnotationGetTypeID() -> CFTypeID { 84 }

// MARK: Run delegates

/// Reserves space in a line: the text engine asks the callbacks for the ascent, descent and width of the
/// characters it's set on (usually U+FFFC) and leaves them blank, for the app to draw into.
public final class CTRunDelegate: NSObject, @unchecked Sendable {
    private let _cfHeader: UInt64 = 0x3FF << 8
    let callbacks: CTRunDelegateCallbacks
    let refCon: UnsafeMutableRawPointer

    init(callbacks: CTRunDelegateCallbacks, refCon: UnsafeMutableRawPointer) {
        self.callbacks = callbacks
        self.refCon = refCon
        super.init()
    }

    deinit { callbacks.dealloc(refCon) }

    public var _ascent: CGFloat { callbacks.getAscent(refCon) }
    public var _descent: CGFloat { callbacks.getDescent(refCon) }
    public var _width: CGFloat { callbacks.getWidth(refCon) }
}

/// Nil when the callbacks' version isn't `kCTRunDelegateVersion1`.
@discardableResult
public func CTRunDelegateCreate(_ callbacks: UnsafePointer<CTRunDelegateCallbacks>, _ refCon: UnsafeMutableRawPointer?) -> CTRunDelegate? {
    guard callbacks.pointee.version == kCTRunDelegateVersion1 || callbacks.pointee.version == kCTRunDelegateCurrentVersion else { return nil }
    return CTRunDelegate(callbacks: callbacks.pointee, refCon: refCon ?? UnsafeMutableRawPointer(bitPattern: 0x1)!)
}

@discardableResult
public func CTRunDelegateGetRefCon(_ runDelegate: CTRunDelegate) -> UnsafeMutableRawPointer { runDelegate.refCon }

@discardableResult
public func CTRunDelegateGetTypeID() -> CFTypeID { 82 }

// MARK: Adaptive image glyphs

/// Something that gives the image of an adaptive image glyph for a size.
public protocol CTAdaptiveImageProviding {
    func image(forProposedSize proposedSize: CGSize, scaleFactor: CGFloat, imageOffset outImageOffset: UnsafeMutablePointer<CGPoint>,
               imageSize outImageSize: UnsafeMutablePointer<CGSize>) -> CGImage?
}

/// The box an adaptive image glyph takes in the font: a square as tall as the font's ascent and descent, on the
/// baseline.
@discardableResult
public func CTFontGetTypographicBoundsForAdaptiveImageProvider(_ font: CTFont, _ provider: (any CTAdaptiveImageProviding)?) -> CGRect {
    let ascent = CTFontGetAscent(font), descent = CTFontGetDescent(font)
    return CGRect(x: 0, y: -descent, width: ascent + descent, height: ascent + descent)
}

/// Asks the provider for the image at the font's size and draws it with its origin at `point`.
public func CTFontDrawImageFromAdaptiveImageProviderAtPoint(_ font: CTFont, _ provider: any CTAdaptiveImageProviding, _ point: CGPoint,
                                                            _ context: CGContext) {
    let bounds = CTFontGetTypographicBoundsForAdaptiveImageProvider(font, provider)
    let t = context.ctm
    let scale = max(1, sqrt(abs(t.a * t.d - t.b * t.c)))
    var offset = CGPoint.zero
    var size = bounds.size
    guard let image = provider.image(forProposedSize: bounds.size, scaleFactor: scale, imageOffset: &offset, imageSize: &size) else { return }
    context.draw(image, in: CGRect(x: point.x + offset.x, y: point.y + bounds.minY + offset.y, width: size.width, height: size.height))
}

// MARK: Version

@available(*, deprecated)
@discardableResult
public func CTGetCoreTextVersion() -> UInt32 { 0x000D_0000 }
