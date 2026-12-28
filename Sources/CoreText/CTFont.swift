import CoreGraphics
import Foundation
import Rasterizer
import TextEngine

// Fonts on the system's font files, through TextEngine (FreeType for outlines, HarfBuzz for names, tables and
// metrics). As on iOS, UIKit's `UIFont` is a `CTFont`: UIKit's fonts subclass this class and describe themselves
// with `_ctSpec`, so `uiFont as CTFont` and every `CTFont…` function work on them. When UIKit has started, the
// fonts CoreText makes are `UIFont`s as well, so they can go into a label's attributed text.

/// What a font is made of: the family and face it draws with, its size, and what changes its glyphs.
public struct _CTFontSpec: @unchecked Sendable {
    /// The family in the system's collection (for the system font, the device's sans-serif).
    public var family: String
    public var size: CGFloat
    /// CSS weight, 100...900.
    public var weight: Int
    public var italic: Bool
    /// Whether it's the system font, which reports `.SFUI` names as UIKit's does.
    public var isSystem: Bool
    public var matrix: CGAffineTransform = .identity
    /// Variation axis values by axis tag.
    public var variations: [UInt32: CGFloat] = [:]
    /// Feature settings, as `kCTFontFeatureSettingsAttribute` holds them.
    public var featureSettings: [[String: Any]] = []
    public var uiType: CTFontUIFontType?
    /// The text style of a `UIFont.preferredFont(forTextStyle:)` font (its raw value).
    public var textStyle: String?
    /// A face outside the collection: a font made from data.
    public var face: FontFace?
    /// The name the font file gives, for fonts the app registered.
    public var postScriptName: String?

    public init(family: String, size: CGFloat, weight: Int = 400, italic: Bool = false, isSystem: Bool = false) {
        self.family = family
        self.size = size
        self.weight = weight
        self.italic = italic
        self.isSystem = isSystem
    }

    static func system(size: CGFloat, weight: Int = 400, italic: Bool = false) -> _CTFontSpec {
        _CTFontSpec(family: _CTFontSystem.systemFamily, size: size, weight: weight, italic: italic, isSystem: true)
    }

    /// The style part of a font name (`Bold`, `SemiboldItalic`, …).
    var styleName: String {
        let base = _CTFontSystem.styleNames[weight] ?? "Regular"
        if italic { return base == "Regular" ? "Italic" : base + "Italic" }
        return base
    }

    /// The family name fonts report: `.SFUI` for the system font, as UIKit's `familyName`.
    var familyName: String { isSystem ? _CTFontSystem.systemFamilyName : family }

    var resolvedPostScriptName: String {
        if let postScriptName { return postScriptName }
        if let face { return face.postScriptName }
        if isSystem { return _CTFontSystem.systemFamilyName + "-" + (styleName == "Italic" ? "RegularItalic" : styleName) }
        return family.replacingOccurrences(of: " ", with: "") + "-" + styleName
    }

    var symbolicTraits: CTFontSymbolicTraits {
        var traits: CTFontSymbolicTraits = []
        if weight >= 600 { traits.insert(.traitBold) }
        if italic { traits.insert(.traitItalic) }
        let lower = family.lowercased()
        if _CTFontSystem.monospacedFamilies.contains(family) || lower.contains("mono") { traits.insert(.traitMonoSpace) }
        if lower.contains("condensed") { traits.insert(.traitCondensed) }
        if lower.contains("expanded") { traits.insert(.traitExpanded) }
        if face?.hasColorGlyphs == true || lower.contains("emoji") { traits.insert(.traitColorGlyphs) }
        if isSystem { traits.insert(.traitUIOptimized) }
        // The family class: serif or sans serif, from the family's name.
        if !isSystem {
            let classBits: UInt32 = lower.contains("sans") || lower.contains("roboto") || lower.contains("mono") ? 8 : lower.contains("serif") ? 1 : 0
            traits.formUnion(CTFontSymbolicTraits(rawValue: classBits << 28))
        }
        return traits
    }

    /// Whether two specs make the same font.
    func isSame(as other: _CTFontSpec) -> Bool {
        family == other.family && size == other.size && weight == other.weight && italic == other.italic
            && isSystem == other.isSystem && matrix == other.matrix && variations == other.variations
            && face === other.face && postScriptName == other.postScriptName
            && (featureSettings as NSArray).isEqual(to: other.featureSettings)
    }
}

/// A font: a face of a family at a size, with its metrics, glyphs and names.
open class CTFont: NSObject, @unchecked Sendable {
    /// Keeps CoreFoundation from mistaking the object for a CF type, as UIKit's attribute values do: an attributed
    /// string's dictionary reads the word past the object header as a CF type ID.
    private let _cfHeader: UInt64 = 0x3FF << 8
    private let _spec: _CTFontSpec
    private let _faceLock = NSLock()
    private var _resolvedFace: FontFace??

    /// The system font at 12 points. Subclasses (UIKit's fonts) describe themselves through `_ctSpec`.
    public override init() {
        _spec = .system(size: 12)
        super.init()
    }

    public init(_spec spec: _CTFontSpec) {
        _spec = spec
        super.init()
    }

    /// What the font is. UIKit's fonts override it with their own family, size and traits.
    open var _ctSpec: _CTFontSpec { _spec }

    /// The face that draws the font, if the system has one.
    open var _ctFace: FontFace? {
        _faceLock.lock()
        let cached = _resolvedFace
        _faceLock.unlock()
        if let cached { return cached }
        let face = _ctSpec.resolveFace()
        _faceLock.withLock { _resolvedFace = .some(face) }
        return face
    }

    // MARK: Swift initializers

    /// The font named `name` (a PostScript name, a full name or a family) at `size` (12 for 0).
    public convenience init(_ name: CFString, size: CGFloat) {
        self.init(_spec: .named(name, size: size))
    }

    public convenience init(_ name: CFString, transform matrix: CGAffineTransform) {
        var spec = _CTFontSpec.named(name, size: 0)
        spec.matrix = matrix
        self.init(_spec: spec)
    }

    public convenience init(_ descriptor: CTFontDescriptor, size: CGFloat) {
        self.init(_spec: descriptor._ctResolvedSpec(size: size, matrix: nil))
    }

    public convenience init(_ descriptor: CTFontDescriptor, transform matrix: CGAffineTransform) {
        self.init(_spec: descriptor._ctResolvedSpec(size: 0, matrix: matrix))
    }

    public convenience init(_ uiType: CTFontUIFontType, size: CGFloat) {
        self.init(uiType, size: size, language: nil)
    }

    public convenience init(_ uiType: CTFontUIFontType, size: CGFloat, language: CFString?) {
        self.init(_spec: _CTFontSpec.ui(uiType, size: size) ?? .system(size: size > 0 ? size : 12))
    }

    public convenience init(font currentFont: CTFont, string: CFString, range: CFRange) {
        self.init(font: currentFont, string: string, range: range, language: nil)
    }

    public convenience init(font currentFont: CTFont, string: CFString, range: CFRange, language: CFString?) {
        self.init(_spec: currentFont._ctSpec.forString(string, range: range, current: currentFont._ctFace))
    }

    // MARK: Equality

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? CTFont else { return false }
        return other === self || other._ctSpec.isSame(as: _ctSpec)
    }

    open override var hash: Int {
        let spec = _ctSpec
        var h = Hasher()
        h.combine(spec.family); h.combine(spec.size); h.combine(spec.weight); h.combine(spec.italic)
        return h.finalize()
    }

    open override var description: String { "<CTFont \(_ctSpec.resolvedPostScriptName) \(_ctSpec.size)pt>" }
}

// MARK: Resolving names and faces

extension _CTFontSpec {
    /// Weight and slant from a style name such as `BoldItalic` or `Semibold`.
    static func style(_ name: String) -> (weight: Int, italic: Bool) {
        let s = name.lowercased().replacingOccurrences(of: " ", with: "")
        let italic = s.contains("italic") || s.contains("oblique")
        let stem = s.replacingOccurrences(of: "italic", with: "").replacingOccurrences(of: "oblique", with: "")
        let weights: [(String, Int)] = [("ultralight", 100), ("extralight", 200), ("thin", 100), ("semibold", 600),
                                        ("demibold", 600), ("extrabold", 800), ("ultrabold", 800), ("heavy", 800),
                                        ("black", 900), ("light", 300), ("medium", 500), ("bold", 700),
                                        ("regular", 400), ("book", 400), ("roman", 400)]
        let weight = weights.first { stem.contains($0.0) }?.1 ?? 400
        return (weight, italic)
    }

    /// The installed family `name` stands for, ignoring case and spaces.
    static func installedFamily(_ name: String) -> String? {
        let key = name.lowercased().replacingOccurrences(of: " ", with: "")
        return _CTFontSystem.collection.families.first { $0.lowercased().replacingOccurrences(of: " ", with: "") == key }
    }

    /// iOS's common families, as Android's fonts.xml aliases them: sans serif, serif and monospaced.
    static func aliasFamily(_ name: String) -> String? {
        let key = name.lowercased().replacingOccurrences(of: " ", with: "")
        let sans = ["helvetica", "helveticaneue", "arial", "arialmt", "verdana", "tahoma", "trebuchetms", "avenir",
                    "avenirnext", "gillsans", "futura", "sanfrancisco", "sfpro", "sfprotext", "sfprodisplay", "sans-serif",
                    "sansserif", "lucidagrande"]
        let serif = ["times", "timesnewroman", "timesnewromanpsmt", "georgia", "palatino", "baskerville", "didot",
                     "hoefler", "hoeflertext", "americantypewriter", "charter", "newyork", "serif", "cochin", "bodoni"]
        let mono = ["courier", "couriernew", "menlo", "monaco", "sfmono", "monospace", "andalemono"]
        if sans.contains(key) { return _CTFontSystem.systemFamily }
        if serif.contains(key) { return _CTFontSystem.serifFamily }
        if mono.contains(key) { return _CTFontSystem.monospacedFamily }
        return nil
    }

    /// The font a name stands for: a registered font's PostScript name, the system font's names, `Family-Style`
    /// of an installed family or of one of iOS's families Android aliases, and otherwise the system's sans serif,
    /// as iOS falls back to Helvetica.
    static func named(_ name: String, size: CGFloat) -> _CTFontSpec {
        let size = size > 0 ? size : 12
        if let registered = _CTFontSystem.registeredFont(postScriptName: name) {
            var spec = _CTFontSpec(family: registered.source.family, size: size, weight: registered.source.weight,
                                   italic: registered.source.italic)
            spec.postScriptName = registered.postScriptName
            return spec
        }
        let lower = name.lowercased()
        let dash = name.firstIndex(of: "-")
        let familyPart = dash.map { String(name[..<$0]) } ?? name
        let stylePart = dash.map { String(name[name.index(after: $0)...]) } ?? ""
        let style = Self.style(stylePart)
        if lower.hasPrefix(".sf") || lower.hasPrefix(".applesystemuifont") || lower == "system" || lower.hasPrefix("systemfont") {
            return .system(size: size, weight: style.weight, italic: style.italic)
        }
        if let family = installedFamily(familyPart) ?? installedFamily(name) {
            let s = installedFamily(familyPart) == nil ? (400, false) : style
            return _CTFontSpec(family: family, size: size, weight: s.0, italic: s.1)
        }
        // `HelveticaNeue-Bold`, `Arial-BoldMT`, `TimesNewRomanPS-ItalicMT`.
        var aliasKey = familyPart
        for suffix in ["PSMT", "PS", "MT"] where aliasKey.hasSuffix(suffix) && aliasKey.count > suffix.count {
            aliasKey.removeLast(suffix.count)
            break
        }
        let family = aliasFamily(aliasKey) ?? aliasFamily(familyPart) ?? _CTFontSystem.systemFamily
        return _CTFontSpec(family: family, size: size, weight: style.weight, italic: style.italic)
    }

    /// The sizes and weights iOS gives its UI font types.
    static func ui(_ type: CTFontUIFontType, size: CGFloat) -> _CTFontSpec? {
        let table: [CTFontUIFontType: (CGFloat, Int)] = [
            .user: (12, 400), .userFixedPitch: (10, 400), .system: (13, 400), .emphasizedSystem: (13, 600),
            .smallSystem: (11, 400), .smallEmphasizedSystem: (11, 600), .miniSystem: (9, 400),
            .miniEmphasizedSystem: (9, 600), .views: (12, 400), .application: (13, 400), .label: (10, 400),
            .menuTitle: (14, 400), .menuItem: (14, 400), .menuItemMark: (14, 400), .menuItemCmdKey: (14, 400),
            .windowTitle: (13, 700), .pushButton: (13, 400), .utilityWindowTitle: (11, 400), .alertHeader: (13, 700),
            .systemDetail: (9, 400), .emphasizedSystemDetail: (9, 700), .toolbar: (11, 400), .smallToolbar: (10, 400),
            .message: (13, 400), .palette: (11, 400), .toolTip: (11, 400), .controlContent: (12, 400),
        ]
        guard let (defaultSize, weight) = table[type] else { return nil }
        let s = size > 0 ? size : defaultSize
        var spec: _CTFontSpec
        switch type {
        case .user, .menuItemCmdKey: spec = _CTFontSpec(family: _CTFontSystem.systemFamily, size: s)
        case .userFixedPitch: spec = _CTFontSpec(family: _CTFontSystem.monospacedFamily, size: s)
        default: spec = .system(size: s, weight: weight)
        }
        spec.uiType = type
        return spec
    }

    /// The face the spec draws with: its own, or the collection's closest, at its variation values.
    func resolveFace() -> FontFace? {
        if let face { return face }
        let collection = _CTFontSystem.collection
        guard let base = collection.face(family: family, weight: weight, italic: italic) else { return nil }
        guard !variations.isEmpty else { return base }
        var values = base.variations
        for (tag, value) in variations {
            values.removeAll { $0.tag == tag }
            values.append(TextEngine.FontVariation(tag: tag, value: Float(value)))
        }
        return collection.open(FontSource(path: base.path, index: base.index, family: family, weight: weight, italic: italic,
                                          variations: values)) ?? base
    }

    /// The font to draw `range` of `string` with: this one when it has the first character, else a system font
    /// that does, as `CTFontCreateForString` picks.
    func forString(_ string: String, range: CFRange, current face: FontFace?) -> _CTFontSpec {
        let ns = string as NSString
        let start = max(0, min(range.location, ns.length))
        let end = max(start, min(range.location + max(range.length, 0), ns.length))
        let part = ns.substring(with: NSRange(location: start, length: end - start))
        guard let first = part.unicodeScalars.first(where: { !$0.properties.isWhitespace }) else { return self }
        if face?.hasGlyph(for: first) ?? true { return self }
        guard let fallback = _CTFontSystem.collection.fallback(for: first, weight: weight, italic: italic) else { return self }
        var spec = _CTFontSpec(family: fallback.familyName, size: size, weight: weight, italic: italic)
        if Self.installedFamily(fallback.familyName) == nil { spec.face = fallback }
        else { spec.family = Self.installedFamily(fallback.familyName) ?? fallback.familyName }
        spec.matrix = matrix
        return spec
    }
}

extension CTFont {
    /// Font units to points.
    var _ctScale: CGFloat {
        guard let face = _ctFace, face.unitsPerEm > 0 else { return _ctSpec.size / 1000 }
        return _ctSpec.size / CGFloat(face.unitsPerEm)
    }

    var _ctMetrics: FontMetrics {
        let size = Float(_ctSpec.size)
        if let face = _ctFace { return face.metrics(size: size) }
        // No font files (headless runs without fonts): Roboto's proportions.
        return FontMetrics(ascender: size * 0.928, descender: size * 0.244, lineGap: 0, capHeight: size * 0.711, xHeight: size * 0.528)
    }
}

/// Makes a font from a spec: a `UIFont` once UIKit has installed its text engine, so the font works in UIKit's
/// attributed text too, and a `CTFont` otherwise.
func _CTFontMake(_ spec: _CTFontSpec) -> CTFont {
    _CTTextEngines.current?.font(for: spec) ?? CTFont(_spec: spec)
}

// MARK: Creating fonts

private func _matrix(_ matrix: UnsafePointer<CGAffineTransform>?) -> CGAffineTransform { matrix?.pointee ?? .identity }

/// The font named `name` at `size` (12 for 0): see `CTFont.init(_:size:)` for how names are matched.
@discardableResult
public func CTFontCreateWithName(_ name: CFString, _ size: CGFloat, _ matrix: UnsafePointer<CGAffineTransform>?) -> CTFont {
    var spec = _CTFontSpec.named(name, size: size)
    spec.matrix = _matrix(matrix)
    return _CTFontMake(spec)
}

/// The same; the options change nothing here (there's no font cache to keep out of, and no system-wide fonts).
@discardableResult
public func CTFontCreateWithNameAndOptions(_ name: CFString, _ size: CGFloat, _ matrix: UnsafePointer<CGAffineTransform>?,
                                           _ options: CTFontOptions) -> CTFont {
    CTFontCreateWithName(name, size, matrix)
}

/// The font that best matches the descriptor's attributes, at `size` (the descriptor's, or 12, for 0).
@discardableResult
public func CTFontCreateWithFontDescriptor(_ descriptor: CTFontDescriptor, _ size: CGFloat,
                                           _ matrix: UnsafePointer<CGAffineTransform>?) -> CTFont {
    _CTFontMake(descriptor._ctResolvedSpec(size: size, matrix: matrix?.pointee))
}

@discardableResult
public func CTFontCreateWithFontDescriptorAndOptions(_ descriptor: CTFontDescriptor, _ size: CGFloat,
                                                     _ matrix: UnsafePointer<CGAffineTransform>?, _ options: CTFontOptions) -> CTFont {
    CTFontCreateWithFontDescriptor(descriptor, size, matrix)
}

/// The system's font for a user interface element, at `size` (its own size for 0); nil for `.none`.
@discardableResult
public func CTFontCreateUIFontForLanguage(_ uiType: CTFontUIFontType, _ size: CGFloat, _ language: CFString?) -> CTFont? {
    _CTFontSpec.ui(uiType, size: size).map(_CTFontMake)
}

/// The font at another size and matrix, with the descriptor's attributes laid over its own.
@discardableResult
public func CTFontCreateCopyWithAttributes(_ font: CTFont, _ size: CGFloat, _ matrix: UnsafePointer<CGAffineTransform>?,
                                           _ attributes: CTFontDescriptor?) -> CTFont {
    var spec = font._ctSpec
    if let attributes {
        let merged = CTFontDescriptor(_attributes: font._ctDescriptorAttributes.merging(attributes._ctAttributes) { $1 })
        spec = merged._ctResolvedSpec(size: size > 0 ? size : spec.size, matrix: nil)
        spec.face = spec.face ?? font._ctSpec.face
    } else if size > 0 {
        spec.size = size
    }
    if let matrix { spec.matrix = matrix.pointee }
    return _CTFontMake(spec)
}

/// The font with its traits changed: those in `symTraitMask` set as `symTraitValue` has them. Nil when no face of
/// the family has them.
@discardableResult
public func CTFontCreateCopyWithSymbolicTraits(_ font: CTFont, _ size: CGFloat, _ matrix: UnsafePointer<CGAffineTransform>?,
                                               _ symTraitValue: CTFontSymbolicTraits, _ symTraitMask: CTFontSymbolicTraits) -> CTFont? {
    var spec = font._ctSpec
    if size > 0 { spec.size = size }
    if let matrix { spec.matrix = matrix.pointee }
    guard spec.applying(symTraitValue, mask: symTraitMask) else { return nil }
    return _CTFontMake(spec)
}

/// The font in another family, with the same traits; nil when the system has no such family.
@discardableResult
public func CTFontCreateCopyWithFamily(_ font: CTFont, _ size: CGFloat, _ matrix: UnsafePointer<CGAffineTransform>?,
                                       _ family: CFString) -> CTFont? {
    var spec = font._ctSpec
    if size > 0 { spec.size = size }
    if let matrix { spec.matrix = matrix.pointee }
    if family == _CTFontSystem.systemFamilyName || family.hasPrefix(".") {
        spec.family = _CTFontSystem.systemFamily
        spec.isSystem = true
    } else {
        guard let installed = _CTFontSpec.installedFamily(family) ?? _CTFontSpec.aliasFamily(family) else { return nil }
        spec.family = installed
        spec.isSystem = false
    }
    spec.face = nil
    spec.postScriptName = nil
    return _CTFontMake(spec)
}

/// A font that has the first character of `range`: `currentFont` when it does, else a fallback the system picks.
@discardableResult
public func CTFontCreateForString(_ currentFont: CTFont, _ string: CFString, _ range: CFRange) -> CTFont {
    CTFontCreateForStringWithLanguage(currentFont, string, range, nil)
}

@discardableResult
public func CTFontCreateForStringWithLanguage(_ currentFont: CTFont, _ string: CFString, _ range: CFRange,
                                              _ language: CFString?) -> CTFont {
    let spec = currentFont._ctSpec.forString(string, range: range, current: currentFont._ctFace)
    return spec.isSame(as: currentFont._ctSpec) ? currentFont : _CTFontMake(spec)
}

extension _CTFontSpec {
    /// Sets the masked traits; false when the family has no face with them.
    mutating func applying(_ value: CTFontSymbolicTraits, mask: CTFontSymbolicTraits) -> Bool {
        if mask.contains(.traitBold) { weight = value.contains(.traitBold) ? max(weight, 700) : (weight >= 600 ? 400 : weight) }
        if mask.contains(.traitItalic) { italic = value.contains(.traitItalic) }
        if mask.contains(.traitMonoSpace), value.contains(.traitMonoSpace) {
            family = _CTFontSystem.monospacedFamily
            isSystem = false
        }
        if mask.contains(.traitCondensed), value.contains(.traitCondensed),
           let condensed = Self.installedFamily(family + " Condensed") {
            family = condensed
        }
        guard face == nil else { return mask.subtracting([.traitBold, .traitItalic]).isEmpty }
        // The family must have a face close to the request: same slant, and bold when bold was asked for.
        let sources = _CTFontSystem.collection.sources.filter { $0.family.caseInsensitiveCompare(family) == .orderedSame }
        guard !sources.isEmpty else { return sources.isEmpty && _CTFontSystem.collection.sources.isEmpty }
        if mask.contains(.traitItalic), value.contains(.traitItalic), !sources.contains(where: { $0.italic }) {
            // A variable font may slant along an axis.
            guard let face = resolveFace(), face.axis("ital") != nil || face.axis("slnt") != nil else { return false }
        }
        postScriptName = nil
        return true
    }
}

// MARK: Names and attributes

extension CTFont {
    /// The font's attributes, as its descriptor gives them.
    var _ctDescriptorAttributes: [String: Any] {
        let spec = _ctSpec
        var attributes: [String: Any] = [
            kCTFontNameAttribute as String: spec.resolvedPostScriptName,
            kCTFontSizeAttribute as String: NSNumber(value: Double(spec.size)),
        ]
        if spec.matrix != .identity { attributes[kCTFontMatrixAttribute as String] = _CTMatrixData(spec.matrix) }
        if !spec.variations.isEmpty {
            attributes[kCTFontVariationAttribute as String] = Dictionary(uniqueKeysWithValues: spec.variations.map {
                (AnyHashable(NSNumber(value: $0.key)), NSNumber(value: Double($0.value)) as Any)
            })
        }
        if !spec.featureSettings.isEmpty { attributes[kCTFontFeatureSettingsAttribute as String] = spec.featureSettings }
        if let textStyle = spec.textStyle { attributes["NSCTFontUIUsageAttribute"] = textStyle }
        if let face = spec.face { attributes[_CTFontDescriptorFaceKey] = face }
        return attributes
    }

    var _ctTraits: [AnyHashable: Any] {
        let spec = _ctSpec
        var traits: [AnyHashable: Any] = [
            kCTFontSymbolicTrait as String: NSNumber(value: CTFontGetSymbolicTraits(self).rawValue),
            kCTFontWeightTrait as String: NSNumber(value: Double(_CTFontSystem.ctWeight(spec.weight))),
            kCTFontWidthTrait as String: NSNumber(value: Double(_ctWidthTrait)),
            kCTFontSlantTrait as String: NSNumber(value: Double(spec.italic ? max(_ctSlant, 0.07) : _ctSlant)),
        ]
        if spec.isSystem { traits["NSCTFontUIFontDesignTrait"] = "NSCTFontUIFontDesignDefault" }
        return traits
    }

    /// The width trait (−1 narrowest, 0 normal, 1 widest) from the face's width.
    var _ctWidthTrait: CGFloat {
        let lower = _ctSpec.family.lowercased()
        if let face = _ctFace {
            let percent = CGFloat(face.widthPercent)
            if percent > 0, percent != 100 { return max(-1, min(1, (percent - 100) / 100)) }
        }
        if lower.contains("condensed") { return -0.2 }
        if lower.contains("expanded") { return 0.2 }
        return 0
    }

    /// The slant trait: the italic angle over 180°, positive leaning right.
    var _ctSlant: CGFloat {
        guard let face = _ctFace else { return 0 }
        return CGFloat(-face.italicAngle) / 180
    }
}

/// The descriptor key under which a font made from data keeps its face.
let _CTFontDescriptorFaceKey = "_CTFontFace"

@discardableResult
public func CTFontCopyPostScriptName(_ font: CTFont) -> CFString { font._ctSpec.resolvedPostScriptName }

@discardableResult
public func CTFontCopyFamilyName(_ font: CTFont) -> CFString {
    let spec = font._ctSpec
    if spec.isSystem { return _CTFontSystem.systemFamilyName }
    if spec.face != nil || spec.postScriptName != nil, let family = font._ctFace?.familyName, !family.isEmpty { return family }
    return spec.family
}

/// The full name: the family and style, as the font file's name table gives them.
@discardableResult
public func CTFontCopyFullName(_ font: CTFont) -> CFString {
    let spec = font._ctSpec
    if spec.isSystem { return CTFontCopyPostScriptName(font) }
    if let face = font._ctFace, spec.variations.isEmpty, face.familyName.caseInsensitiveCompare(spec.family) == .orderedSame
        || spec.face != nil || spec.postScriptName != nil, let full = face.name(id: 4) { return full }
    let style = spec.styleName
    return style == "Regular" ? spec.family : spec.family + " " + style
}

@discardableResult
public func CTFontCopyDisplayName(_ font: CTFont) -> CFString { CTFontCopyFullName(font) }

/// The name table's entry for `nameKey` (`kCTFontCopyrightNameKey`, `kCTFontFamilyNameKey`, …).
@discardableResult
public func CTFontCopyName(_ font: CTFont, _ nameKey: CFString) -> CFString? {
    switch nameKey as NSString {
    case kCTFontPostScriptNameKey: return CTFontCopyPostScriptName(font)
    case kCTFontFamilyNameKey: return CTFontCopyFamilyName(font)
    case kCTFontFullNameKey: return CTFontCopyFullName(font)
    case kCTFontStyleNameKey, kCTFontSubFamilyNameKey:
        if font._ctSpec.isSystem { return font._ctSpec.styleName }
    default: break
    }
    guard let id = _CTFontNameIDs[nameKey], let face = font._ctFace else { return nil }
    return face.name(id: id)
}

/// The name in the user's language when the font has it, and through `actualLanguage` the language it's in.
@discardableResult
public func CTFontCopyLocalizedName(_ font: CTFont, _ nameKey: CFString,
                                    _ actualLanguage: UnsafeMutablePointer<Unmanaged<NSString>?>?) -> CFString? {
    guard let id = _CTFontNameIDs[nameKey], let face = font._ctFace, !font._ctSpec.isSystem else {
        let name = CTFontCopyName(font, nameKey)
        if name != nil { actualLanguage?.pointee = Unmanaged.passRetained("en" as NSString) }
        return name
    }
    let preferred = Locale.preferredLanguages.first ?? "en"
    let languages = face.nameLanguages(id: id)
    let language = languages.first { preferred.hasPrefix($0) || $0.hasPrefix(preferred) } ?? languages.first { $0.hasPrefix("en") } ?? languages.first
    guard let name = face.name(id: id, language: language) else { return nil }
    if let language { actualLanguage?.pointee = Unmanaged.passRetained(language as NSString) }
    return name
}

/// The OpenType name IDs behind the name keys. The style key aliases the subfamily key.
let _CTFontNameIDs: [String: UInt32] = [
    kCTFontCopyrightNameKey as String: 0, kCTFontFamilyNameKey as String: 1, kCTFontSubFamilyNameKey as String: 2,
    kCTFontUniqueNameKey as String: 3, kCTFontFullNameKey as String: 4,
    kCTFontVersionNameKey as String: 5, kCTFontPostScriptNameKey as String: 6, kCTFontTrademarkNameKey as String: 7,
    kCTFontManufacturerNameKey as String: 8, kCTFontDesignerNameKey as String: 9, kCTFontDescriptionNameKey as String: 10,
    kCTFontVendorURLNameKey as String: 11, kCTFontDesignerURLNameKey as String: 12, kCTFontLicenseNameKey as String: 13,
    kCTFontLicenseURLNameKey as String: 14, kCTFontSampleTextNameKey as String: 19, kCTFontPostScriptCIDNameKey as String: 20,
]

@discardableResult
public func CTFontCopyFontDescriptor(_ font: CTFont) -> CTFontDescriptor { CTFontDescriptor(_attributes: font._ctDescriptorAttributes) }

/// One of the font's attributes (`kCTFontNameAttribute`, `kCTFontTraitsAttribute`, …).
@discardableResult
public func CTFontCopyAttribute(_ font: CTFont, _ attribute: CFString) -> CFTypeRef? {
    switch attribute as NSString {
    case kCTFontFamilyNameAttribute: return CTFontCopyFamilyName(font) as NSString
    case kCTFontDisplayNameAttribute: return CTFontCopyDisplayName(font) as NSString
    case kCTFontStyleNameAttribute: return font._ctSpec.styleName as NSString
    case kCTFontTraitsAttribute: return CTFontCopyTraits(font) as NSDictionary
    case kCTFontVariationAxesAttribute: return CTFontCopyVariationAxes(font).map { $0 as NSArray }
    case kCTFontCharacterSetAttribute: return CTFontCopyCharacterSet(font)
    case kCTFontLanguagesAttribute: return CTFontCopySupportedLanguages(font) as NSArray
    case kCTFontFeaturesAttribute: return CTFontCopyFeatures(font).map { $0 as NSArray }
    case kCTFontURLAttribute: return font._ctFace.flatMap { $0.path.hasPrefix("/") ? NSURL(fileURLWithPath: $0.path) : nil }
    case kCTFontFormatAttribute: return NSNumber(value: font._ctFormat.rawValue)
    case kCTFontFixedAdvanceAttribute: return nil
    case kCTFontOrientationAttribute: return NSNumber(value: CTFontOrientation.horizontal.rawValue)
    case kCTFontEnabledAttribute: return NSNumber(value: true)
    case kCTFontRegistrationScopeAttribute:
        return _CTFontSystem.registeredFont(postScriptName: CTFontCopyPostScriptName(font)) == nil ? nil
            : NSNumber(value: CTFontManagerScope.process.rawValue)
    default: return font._ctDescriptorAttributes[attribute] as AnyObject?
    }
}

extension CTFont {
    var _ctFormat: CTFontFormat {
        guard let face = _ctFace else { return .unrecognized }
        if face.hasTable("CFF ") || face.hasTable("CFF2") { return .openTypePostScript }
        if face.hasTable("glyf") { return face.hasTable("GSUB") || face.hasTable("GPOS") ? .openTypeTrueType : .trueType }
        if face.hasTable("CBDT") || face.hasTable("sbix") { return .bitmap }
        return .unrecognized
    }
}

/// The font's traits: `kCTFontSymbolicTrait`, `kCTFontWeightTrait`, `kCTFontWidthTrait` and `kCTFontSlantTrait`.
@discardableResult
public func CTFontCopyTraits(_ font: CTFont) -> CFDictionary { font._ctTraits }

@discardableResult
public func CTFontGetSymbolicTraits(_ font: CTFont) -> CTFontSymbolicTraits {
    var traits = font._ctSpec.symbolicTraits
    if let face = font._ctFace {
        if face.isFixedPitch { traits.insert(.traitMonoSpace) }
        if face.hasColorGlyphs { traits.insert(.traitColorGlyphs) }
        if face.isItalic { traits.insert(.traitItalic) }
    }
    return traits
}

@discardableResult
public func CTFontGetUIFontType(_ font: CTFont) -> CTFontUIFontType { font._ctSpec.uiType ?? (font._ctSpec.isSystem ? .system : .none) }

// MARK: Metrics

@discardableResult
public func CTFontGetSize(_ font: CTFont) -> CGFloat { font._ctSpec.size }

@discardableResult
public func CTFontGetMatrix(_ font: CTFont) -> CGAffineTransform { font._ctSpec.matrix }

@discardableResult
public func CTFontGetAscent(_ font: CTFont) -> CGFloat { CGFloat(font._ctMetrics.ascender) }

/// Below the baseline, positive.
@discardableResult
public func CTFontGetDescent(_ font: CTFont) -> CGFloat { CGFloat(font._ctMetrics.descender) }

@discardableResult
public func CTFontGetLeading(_ font: CTFont) -> CGFloat { CGFloat(font._ctMetrics.lineGap) }

@discardableResult
public func CTFontGetCapHeight(_ font: CTFont) -> CGFloat { CGFloat(font._ctMetrics.capHeight) }

@discardableResult
public func CTFontGetXHeight(_ font: CTFont) -> CGFloat { CGFloat(font._ctMetrics.xHeight) }

@discardableResult
public func CTFontGetUnitsPerEm(_ font: CTFont) -> UInt32 { font._ctFace.map { UInt32($0.unitsPerEm) } ?? 1000 }

@discardableResult
public func CTFontGetGlyphCount(_ font: CTFont) -> CFIndex { font._ctFace?.glyphCount ?? 0 }

/// The box every glyph fits in, in points.
@discardableResult
public func CTFontGetBoundingBox(_ font: CTFont) -> CGRect {
    guard let face = font._ctFace else { return CGRect(x: 0, y: -CTFontGetDescent(font), width: font._ctSpec.size, height: font._ctSpec.size) }
    let b = face.boundingBox, s = font._ctScale
    return CGRect(x: CGFloat(b.x) * s, y: CGFloat(b.y) * s, width: CGFloat(b.width) * s, height: CGFloat(b.height) * s)
}

@discardableResult
public func CTFontGetUnderlinePosition(_ font: CTFont) -> CGFloat {
    guard let face = font._ctFace else { return -font._ctSpec.size * 0.1 }
    return CGFloat(face.underline.position) * font._ctScale
}

@discardableResult
public func CTFontGetUnderlineThickness(_ font: CTFont) -> CGFloat {
    guard let face = font._ctFace else { return font._ctSpec.size * 0.05 }
    return CGFloat(face.underline.thickness) * font._ctScale
}

/// The italic angle in degrees: negative for a font that leans right.
@discardableResult
public func CTFontGetSlantAngle(_ font: CTFont) -> CGFloat { CGFloat(font._ctFace?.italicAngle ?? 0) }

/// Unicode, as for every OpenType font.
@discardableResult
public func CTFontGetStringEncoding(_ font: CTFont) -> CFStringEncoding { 0x0100 }

// MARK: Glyphs

/// The glyphs for UTF-16 characters (the second unit of a surrogate pair gets glyph 0); false when the font lacks
/// one.
@discardableResult
public func CTFontGetGlyphsForCharacters(_ font: CTFont, _ characters: UnsafePointer<UniChar>,
                                         _ glyphs: UnsafeMutablePointer<CGGlyph>, _ count: CFIndex) -> Bool {
    let face = font._ctFace
    var all = true
    var i = 0
    while i < count {
        let unit = characters[i]
        var scalar: Unicode.Scalar?
        var width = 1
        if UTF16.isLeadSurrogate(unit), i + 1 < count, UTF16.isTrailSurrogate(characters[i + 1]) {
            scalar = Unicode.Scalar(UTF16.decode(UTF16.EncodedScalar([unit, characters[i + 1]])).value)
            width = 2
        } else {
            scalar = Unicode.Scalar(unit)
        }
        let glyph = scalar.flatMap { s in face.map { CGGlyph(truncatingIfNeeded: $0.glyph(for: s)) } } ?? 0
        glyphs[i] = glyph
        if width == 2 { glyphs[i + 1] = 0 }
        if glyph == 0 { all = false }
        i += width
    }
    return all
}

@discardableResult
public func CTFontGetGlyphWithName(_ font: CTFont, _ glyphName: CFString) -> CGGlyph {
    CGGlyph(truncatingIfNeeded: font._ctFace?.glyph(named: glyphName) ?? 0)
}

@discardableResult
public func CTFontCopyNameForGlyph(_ font: CTFont, _ glyph: CGGlyph) -> CFString? { font._ctFace?.glyphName(UInt32(glyph)) }

/// The glyphs' advances, through `advances` when it isn't nil, and their sum.
@discardableResult
public func CTFontGetAdvancesForGlyphs(_ font: CTFont, _ orientation: CTFontOrientation, _ glyphs: UnsafePointer<CGGlyph>,
                                       _ advances: UnsafeMutablePointer<CGSize>?, _ count: CFIndex) -> Double {
    guard let face = font._ctFace else { return 0 }
    let s = font._ctScale
    var total: CGFloat = 0
    for i in 0..<max(count, 0) {
        let g = UInt32(glyphs[i])
        let size = orientation == .vertical ? CGSize(width: 0, height: CGFloat(face.verticalAdvance(glyph: g)) * s)
                                            : CGSize(width: CGFloat(face.advance(glyph: g)) * s, height: 0)
        advances?[i] = size
        total += orientation == .vertical ? size.height : size.width
    }
    return Double(total)
}

/// Each glyph's ink box from its origin (y up), through `boundingRects`, and the box of them all.
@discardableResult
public func CTFontGetBoundingRectsForGlyphs(_ font: CTFont, _ orientation: CTFontOrientation, _ glyphs: UnsafePointer<CGGlyph>,
                                            _ boundingRects: UnsafeMutablePointer<CGRect>?, _ count: CFIndex) -> CGRect {
    let face = font._ctFace
    let s = font._ctScale
    var union = CGRect.null
    for i in 0..<max(count, 0) {
        var rect = CGRect.zero
        if let e = face?.glyphExtents(glyph: UInt32(glyphs[i])), e.width > 0 || e.height > 0 {
            rect = CGRect(x: CGFloat(e.left) * s, y: CGFloat(e.top - e.height) * s, width: CGFloat(e.width) * s, height: CGFloat(e.height) * s)
            if orientation == .vertical, let face {
                let o = face.verticalOrigin(glyph: UInt32(glyphs[i]))
                rect = rect.offsetBy(dx: -CGFloat(o.x) * s, dy: -CGFloat(o.y) * s)
            }
            union = union.union(rect)
        }
        boundingRects?[i] = rect
    }
    return union.isNull ? .zero : union
}

/// The glyphs' optical bounds: their ink boxes here, as Android's fonts carry no `opbd` table.
@discardableResult
public func CTFontGetOpticalBoundsForGlyphs(_ font: CTFont, _ glyphs: UnsafePointer<CGGlyph>,
                                            _ boundingRects: UnsafeMutablePointer<CGRect>?, _ count: CFIndex,
                                            _ options: CFOptionFlags) -> CGRect {
    CTFontGetBoundingRectsForGlyphs(font, .horizontal, glyphs, boundingRects, count)
}

/// How far to move each glyph from its horizontal origin to set it vertically.
public func CTFontGetVerticalTranslationsForGlyphs(_ font: CTFont, _ glyphs: UnsafePointer<CGGlyph>,
                                                   _ translations: UnsafeMutablePointer<CGSize>, _ count: CFIndex) {
    let s = font._ctScale
    for i in 0..<max(count, 0) {
        guard let face = font._ctFace else { translations[i] = .zero; continue }
        let o = face.verticalOrigin(glyph: UInt32(glyphs[i]))
        translations[i] = CGSize(width: -CGFloat(o.x) * s, height: -CGFloat(o.y) * s)
    }
}

/// The caret positions inside a ligature (from the font's GDEF table), through `positions`, and how many it has.
@discardableResult
public func CTFontGetLigatureCaretPositions(_ font: CTFont, _ glyph: CGGlyph, _ positions: UnsafeMutablePointer<CGFloat>?,
                                            _ maxPositions: CFIndex) -> CFIndex {
    let carets = font._ctFace?.ligatureCarets(glyph: UInt32(glyph)) ?? []
    if let positions {
        for (i, c) in carets.prefix(max(maxPositions, 0)).enumerated() { positions[i] = CGFloat(c) * font._ctScale }
    }
    return carets.count
}

/// A glyph's outline at the font's size, in a y-up space with the origin on the baseline, through `matrix` and the
/// font's own matrix; nil for a glyph with no outline (a space, a bitmap emoji).
@discardableResult
public func CTFontCreatePathForGlyph(_ font: CTFont, _ glyph: CGGlyph, _ matrix: UnsafePointer<CGAffineTransform>?) -> CGPath? {
    guard let face = font._ctFace else { return nil }
    let outline = face.outline(glyph: UInt32(glyph))
    guard !outline.isEmpty else { return nil }
    let s = font._ctScale
    let t = CGAffineTransform(scaleX: s, y: s).concatenating(font._ctSpec.matrix).concatenating(_matrix(matrix))
    let path = CGMutablePath()
    func p(_ q: Rasterizer.Point) -> CGPoint { CGPoint(x: CGFloat(q.x), y: CGFloat(q.y)).applying(t) }
    for element in outline.elements {
        switch element {
        case .move(let a): path.move(to: p(a))
        case .line(let a): path.addLine(to: p(a))
        case .quad(let c, let a): path.addQuadCurve(to: p(a), control: p(c))
        case .cubic(let c1, let c2, let a): path.addCurve(to: p(a), control1: p(c1), control2: p(c2))
        case .close: path.closeSubpath()
        }
    }
    return path
}

/// Draws glyphs at positions (in the context's text space: the text matrix applies) in the fill color. Color
/// glyphs (emoji) draw as their images.
public func CTFontDrawGlyphs(_ font: CTFont, _ glyphs: UnsafePointer<CGGlyph>, _ positions: UnsafePointer<CGPoint>, _ count: Int,
                             _ context: CGContext) {
    guard let face = font._ctFace, count > 0 else { return }
    let text = context.textMatrix
    context.saveGState()
    defer { context.restoreGState() }
    if face.hasColorGlyphs {
        let scale = sqrt(abs(context.ctm.a * context.ctm.d - context.ctm.b * context.ctm.c))
        let pixelSize = Float(font._ctSpec.size * max(scale, 1))
        for i in 0..<count {
            let image = face.image(glyph: UInt32(glyphs[i]), pixelSize: pixelSize)
            if let color = image.color, image.width > 0 {
                let origin = positions[i].applying(text)
                let k = font._ctSpec.size / CGFloat(pixelSize)
                let rect = CGRect(x: origin.x + CGFloat(image.left) * k, y: origin.y + CGFloat(image.top - image.height) * k,
                                  width: CGFloat(image.width) * k, height: CGFloat(image.height) * k)
                context.draw(CGImage(bitmap: color), in: rect)
            } else if let path = CTFontCreatePathForGlyph(font, glyphs[i], nil) {
                var t = CGAffineTransform(translationX: positions[i].x, y: positions[i].y).concatenating(text)
                context.addPath(path.copy(using: &t) ?? path)
            }
        }
        context.fillPath()
        return
    }
    let all = CGMutablePath()
    for i in 0..<count {
        guard let path = CTFontCreatePathForGlyph(font, glyphs[i], nil) else { continue }
        let t = CGAffineTransform(translationX: positions[i].x, y: positions[i].y).concatenating(text)
        all.addPath(path, transform: t)
    }
    guard !all.isEmpty else { return }
    context.addPath(all)
    context.fillPath()
}

// MARK: Tables, characters, languages, features and variations

/// The tags of the font's tables; with `.excludeSynthetic`, the same (no tables are made up here).
@discardableResult
public func CTFontCopyAvailableTables(_ font: CTFont, _ options: CTFontTableOptions) -> CFArray? {
    font._ctFace.map { $0.tableTags.map { NSNumber(value: $0) } }
}

@discardableResult
public func CTFontHasTable(_ font: CTFont, _ tag: CTFontTableTag) -> Bool { font._ctFace?.tableTags.contains(tag) ?? false }

/// A table's bytes, as the font file has them.
@discardableResult
public func CTFontCopyTable(_ font: CTFont, _ table: CTFontTableTag, _ options: CTFontTableOptions) -> CFData? {
    font._ctFace?.tableData(table).map { NSData(bytes: $0, length: $0.count) }
}

/// The characters the font has glyphs for.
@discardableResult
public func CTFontCopyCharacterSet(_ font: CTFont) -> CFCharacterSet {
    var set = CharacterSet()
    guard let face = font._ctFace else { return set as NSCharacterSet }
    var start: Unicode.Scalar?
    var previous: Unicode.Scalar?
    func flush() { if let start, let previous { set.insert(charactersIn: start...previous) } }
    for s in face.coveredScalars {
        if let p = previous, s.value == p.value + 1 { previous = s; continue }
        flush()
        start = s
        previous = s
    }
    flush()
    return set as NSCharacterSet
}

/// The languages the font is meant for: the platform's word for its file (`ja`, `zh-Hans`, …), else the scripts its
/// characters cover.
@discardableResult
public func CTFontCopySupportedLanguages(_ font: CTFont) -> CFArray {
    guard let face = font._ctFace else { return [] as [Any] }
    let source = _CTFontSystem.collection.sources.first { $0.path == face.path && $0.index == face.index }
    if let locales = source?.locales, !locales.isEmpty {
        return locales.split(separator: ",").map { String($0.split(separator: "-").first ?? $0) as NSString }
    }
    var languages: [String] = []
    let probes: [(Unicode.Scalar, [String])] = [
        ("a", ["en", "fr", "de", "es", "it", "pt", "nl", "sv", "da", "nb", "fi", "pl", "cs", "tr"]), ("\u{0430}", ["ru", "uk", "bg"]),
        ("\u{03B1}", ["el"]), ("\u{05D0}", ["he"]), ("\u{0627}", ["ar", "fa"]), ("\u{0915}", ["hi"]), ("\u{0E01}", ["th"]),
        ("\u{3042}", ["ja"]), ("\u{AC00}", ["ko"]), ("\u{4E00}", ["zh"]),
    ]
    for (scalar, codes) in probes where face.hasGlyph(for: scalar) { languages += codes }
    return languages.map { $0 as NSString }
}

/// The system's fallback fonts, as descriptors, for the languages (the user's when nil).
@discardableResult
public func CTFontCopyDefaultCascadeListForLanguages(_ font: CTFont, _ languagePrefList: CFArray?) -> CFArray? {
    let collection = _CTFontSystem.collection
    var seen = Set<String>()
    var result: [CTFontDescriptor] = []
    let own = font._ctSpec.family
    for source in collection.sources where source.family != own && seen.insert(source.family).inserted {
        result.append(CTFontDescriptor(_attributes: [kCTFontFamilyNameAttribute as String: source.family]))
    }
    return result
}

/// The font's OpenType layout features, one dictionary each with `kCTFontOpenTypeFeatureTag`, as iOS gives them
/// for features AAT doesn't name.
@discardableResult
public func CTFontCopyFeatures(_ font: CTFont) -> CFArray? {
    guard let face = font._ctFace else { return nil }
    let features: [[String: Any]] = face.featureTags.map { tag in
        let name = _CTFourCC(tag)
        return [kCTFontOpenTypeFeatureTag as String: name, kCTFontFeatureTypeNameKey as String: name,
                kCTFontFeatureTypeSelectorsKey as String: [[kCTFontOpenTypeFeatureValue as String: NSNumber(value: 1),
                                                            kCTFontFeatureSelectorNameKey as String: "On"]]]
    }
    return features.isEmpty ? nil : features
}

/// The features set off their defaults.
@discardableResult
public func CTFontCopyFeatureSettings(_ font: CTFont) -> CFArray? {
    let settings = font._ctSpec.featureSettings
    return settings.isEmpty ? nil : settings
}

/// A variable font's axes: identifier, range, default and name, one dictionary each.
@discardableResult
public func CTFontCopyVariationAxes(_ font: CTFont) -> CFArray? {
    guard let face = font._ctFace else { return nil }
    let axes = face.axes
    guard !axes.isEmpty else { return nil }
    let names: [String: String] = ["wght": "Weight", "wdth": "Width", "ital": "Italic", "slnt": "Slant", "opsz": "Optical Size"]
    return axes.map { axis -> [String: Any] in
        let tag = _CTFourCC(axis.tag)
        return [kCTFontVariationAxisIdentifierKey as String: NSNumber(value: axis.tag),
                kCTFontVariationAxisMinimumValueKey as String: NSNumber(value: axis.minimum),
                kCTFontVariationAxisMaximumValueKey as String: NSNumber(value: axis.maximum),
                kCTFontVariationAxisDefaultValueKey as String: NSNumber(value: axis.defaultValue),
                kCTFontVariationAxisNameKey as String: names[tag] ?? tag]
    }
}

/// The variation values the font is set to, by axis identifier.
@discardableResult
public func CTFontCopyVariation(_ font: CTFont) -> CFDictionary? {
    let spec = font._ctSpec
    var values: [AnyHashable: Any] = [:]
    for v in font._ctFace?.variations ?? [] { values[NSNumber(value: v.tag)] = NSNumber(value: v.value) }
    for (tag, value) in spec.variations { values[NSNumber(value: tag)] = NSNumber(value: Double(value)) }
    return values.isEmpty ? nil : values
}

/// A four-character tag as text (`wght`).
func _CTFourCC(_ tag: UInt32) -> String {
    String(String.UnicodeScalarView([24, 16, 8, 0].compactMap { Unicode.Scalar((tag >> $0) & 0xFF) }))
}

@discardableResult
public func CTFontGetTypeID() -> CFTypeID { 72 }
