import Foundation
import CoreGraphics
import UIKitFoundationShims
import UIKitPlatform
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

/// The system's fonts, read once from the platform (on Android, `ASystemFontIterator`). Every thread shares them:
/// `FontCollection` and `FontFace` do their own locking.
enum _Fonts {
    /// The collection once it's made; setting nil makes it again on the next use. CoreText owns it, so fonts an app
    /// registers there (`CTFontManagerRegisterFontsForURL`) work here too.
    static var _collection: FontCollection? {
        get { _CTFontSystem._collection }
        set {
            _CTFontSystem._collection = newValue
            if newValue == nil {
                family.value = nil
                _CTFontSystem._resetSystemFamily()
            }
        }
    }

    /// Made once a platform is installed: see `_CTFontSystem.collection`.
    static var collection: FontCollection { _CTFontSystem.collection }

    static let robotoFamily = "Roboto"
    private static let family = _Locked<String?>(nil)

    /// The device's default sans-serif, which system fonts use: Roboto unless the manufacturer replaced it. The
    /// collection draws with Roboto if it has no such family.
    static var systemFamily: String {
        family.withLock { known in
            if let known { return known }
            guard let platform = Platforms.current else { return robotoFamily }
            let found = platform.systemFontFile()?.family ?? robotoFamily
            known = found
            return found
        }
    }

    /// The narrow system font (Android's `sans-serif-condensed`): the system family's, or Roboto's when it has none.
    static var condensedFamily: String? {
        let families = collection.families
        return [systemFamily, robotoFamily].map { $0 + " Condensed" }.first(where: families.contains)
    }

    static let monospacedFamilies = ["RobotoMono", "DroidSansMono", "CutiveMono"]

    /// UIKit's weight scale (−1...1) to CSS weights (100...900).
    static func cssWeight(_ w: UIFont.Weight) -> Int {
        let table: [(CGFloat, Int)] = [(-0.8, 100), (-0.6, 200), (-0.4, 300), (0, 400), (0.23, 500), (0.3, 600),
                                       (0.4, 700), (0.56, 800), (0.62, 900)]
        var best = table[0]
        for entry in table where abs(entry.0 - w.rawValue) < abs(best.0 - w.rawValue) { best = entry }
        return best.1
    }

    static func uiWeight(_ css: Int) -> UIFont.Weight {
        switch css {
        case ..<150: return .ultraLight
        case ..<250: return .thin
        case ..<350: return .light
        case ..<450: return .regular
        case ..<550: return .medium
        case ..<650: return .semibold
        case ..<750: return .bold
        case ..<850: return .heavy
        default: return .black
        }
    }

    static let styleNames: [Int: String] = [100: "Thin", 200: "ExtraLight", 300: "Light", 400: "Regular", 500: "Medium",
                                            600: "SemiBold", 700: "Bold", 800: "ExtraBold", 900: "Black"]
}

/// Sendable, as on iOS: a font doesn't change once made, and the face it loads lazily is behind a lock. A `CTFont`,
/// as iOS's fonts are toll-free bridged to Core Text's: `font as CTFont` works with every `CTFont…` function.
open class UIFont: CTFont, @unchecked Sendable {
    /// Keeps CoreFoundation from mistaking this object for a CF type: see `_cfSwiftObjectHeader`.
    private let _cfHeader = _cfSwiftObjectHeader
    var _family: String = _Fonts.systemFamily
    var _size: CGFloat = 17
    /// CSS weight, 100...900.
    var _weight: Int = 400
    var _italic = false
    var _isSystem = true
    /// The text style of a `preferredFont(forTextStyle:)` font, and the base size of a `UIFontMetrics`-scaled
    /// one: how `adjustsFontForContentSizeCategory` rescales them.
    var _textStyle: UIFont.TextStyle?
    /// The PostScript name of a registered font made by that name.
    var _registeredName: String?
    var _scaling: (style: UIFont.TextStyle, base: CGFloat, maximum: CGFloat)?
    private var _resolvedFace: FontFace??
    /// Guards every font's `_resolvedFace`, as threads share fonts. Held only to read or set one.
    private static let _resolvedFaceLock = NSLock()

    init(_family family: String, size: CGFloat, weight: Int, italic: Bool, isSystem: Bool) {
        _family = family
        _size = size
        _weight = weight
        _italic = italic
        _isSystem = isSystem
        super.init()
    }

    public override init() { super.init() }

    /// Decodes a keyed archive's font (`UIFontName`, `UIFontPointSize`); nil otherwise.
    public required init?(coder: NSCoder) {
        guard coder.allowsKeyedCoding, let name = coder.decodeObject(forKey: "UIFontName") as? String else { return nil }
        let size = CGFloat(coder.decodeDouble(forKey: "UIFontPointSize"))
        let parts = name.split(separator: "-", maxSplits: 1).map(String.init)
        let family = parts.first ?? name
        let system = family.hasPrefix(".SF") || [_Fonts.systemFamily, _Fonts.robotoFamily].contains {
            family.caseInsensitiveCompare($0) == .orderedSame
        }
        _family = system ? _Fonts.systemFamily : family
        _size = size > 0 ? size : UIFont.systemFontSize
        _isSystem = system
        if parts.count > 1 {
            let style = parts[1].lowercased()
            _italic = style.contains("italic")
            if style.contains("bold") { _weight = 700 }
        }
        super.init()
    }

    /// `Family-Style` (`Roboto-Bold`, `NotoSerif-Italic`) or a bare family name. Nil if the system has
    /// no such family.
    public init?(name fontName: String, size fontSize: CGFloat) {
        // A font the app registered with CoreText, by its PostScript name.
        if let registered = _CTFontSystem._registeredFace(postScriptName: fontName) {
            _family = registered.family
            _size = fontSize
            _weight = registered.weight
            _italic = registered.italic
            _isSystem = false
            _registeredName = fontName
            super.init()
            return
        }
        let parts = fontName.split(separator: "-", maxSplits: 1).map(String.init)
        let family = parts.first ?? fontName
        guard _Fonts.collection.families.contains(where: { $0.caseInsensitiveCompare(family) == .orderedSame }) else { return nil }
        _family = family
        _size = fontSize
        _isSystem = false
        if parts.count > 1 {
            let style = parts[1].lowercased()
            _italic = style.contains("italic")
            let stem = style.replacingOccurrences(of: "italic", with: "")
            if let match = _Fonts.styleNames.first(where: { $0.value.lowercased() == stem }) { _weight = match.key }
            else if stem == "semibold" || stem == "demibold" { _weight = 600 }
            else if stem == "heavy" { _weight = 800 }
        }
        super.init()
    }

    // MARK: Factories

    open class func systemFont(ofSize fontSize: CGFloat) -> UIFont { systemFont(ofSize: fontSize, weight: .regular) }
    open class func boldSystemFont(ofSize fontSize: CGFloat) -> UIFont { systemFont(ofSize: fontSize, weight: .bold) }
    open class func italicSystemFont(ofSize fontSize: CGFloat) -> UIFont {
        UIFont(_family: _Fonts.systemFamily, size: fontSize, weight: 400, italic: true, isSystem: true)
    }
    open class func systemFont(ofSize fontSize: CGFloat, weight: UIFont.Weight) -> UIFont {
        UIFont(_family: _Fonts.systemFamily, size: fontSize, weight: _Fonts.cssWeight(weight), italic: false, isSystem: true)
    }
    open class func systemFont(ofSize fontSize: CGFloat, weight: UIFont.Weight, width: UIFont.Width) -> UIFont {
        // The width axis gives Android one narrow width (sans-serif-condensed) and no wide one.
        let family = (width.rawValue < 0 ? _Fonts.condensedFamily : nil) ?? _Fonts.systemFamily
        return UIFont(_family: family, size: fontSize, weight: _Fonts.cssWeight(weight), italic: false, isSystem: true)
    }
    open class func monospacedSystemFont(ofSize fontSize: CGFloat, weight: UIFont.Weight) -> UIFont {
        let families = _Fonts.collection.families
        let family = _Fonts.monospacedFamilies.first(where: families.contains) ?? _Fonts.systemFamily
        return UIFont(_family: family, size: fontSize, weight: _Fonts.cssWeight(weight), italic: false, isSystem: true)
    }
    /// Roboto's digits are already tabular.
    open class func monospacedDigitSystemFont(ofSize fontSize: CGFloat, weight: UIFont.Weight) -> UIFont {
        systemFont(ofSize: fontSize, weight: weight)
    }

    open class func preferredFont(forTextStyle style: UIFont.TextStyle) -> UIFont {
        preferredFont(forTextStyle: style, compatibleWith: nil)
    }

    /// The theme's sizes for the Large (default) content size category, scaled for the trait collection's category
    /// (the system font scale by default) and one weight heavier with bold text on.
    open class func preferredFont(forTextStyle style: UIFont.TextStyle, compatibleWith traitCollection: UITraitCollection?) -> UIFont {
        let font = _scaledFont((traitCollection ?? .current).theme.typography[style], compatibleWith: traitCollection)
        font._textStyle = style
        return font
    }

    /// The system font in a theme's size and weight, scaled for the trait collection's category, and one weight heavier
    /// with bold text on.
    class func _scaledFont(_ base: UITheme.Typography.Style, compatibleWith traitCollection: UITraitCollection?) -> UIFont {
        var (size, weight) = (base.size, base.weight)
        var category = traitCollection?.preferredContentSizeCategory ?? .unspecified
        if category == .unspecified { category = UITraitCollection.current.preferredContentSizeCategory }
        size = (size * category._fontScale).rounded()
        if _AccessibilityState.settings.isBoldTextEnabled {
            weight = weight == .regular ? .semibold : weight == .semibold ? .bold : weight == .bold ? .heavy : weight
        }
        return systemFont(ofSize: size, weight: weight)
    }

    open class var systemFontSize: CGFloat { 14 }
    open class var smallSystemFontSize: CGFloat { 12 }
    open class var labelFontSize: CGFloat { 17 }
    open class var buttonFontSize: CGFloat { 18 }

    open class var familyNames: [String] { _Fonts.collection.families }

    open class func fontNames(forFamilyName familyName: String) -> [String] {
        let sources = _Fonts.collection.sources.filter { $0.family == familyName }
        var names = Set<String>()
        for s in sources {
            let style = (_Fonts.styleNames[s.weight] ?? "Regular") + (s.italic ? "Italic" : "")
            names.insert(familyName + "-" + (style == "RegularItalic" ? "Italic" : style))
        }
        return names.sorted()
    }

    open func withSize(_ fontSize: CGFloat) -> UIFont {
        let font = UIFont(_family: _family, size: fontSize, weight: _weight, italic: _italic, isSystem: _isSystem)
        font._registeredName = _registeredName
        return font
    }

    // MARK: Core Text

    /// What Core Text sees: this font's family, size, weight and slant.
    public override var _ctSpec: _CTFontSpec {
        var spec = _CTFontSpec(family: _family, size: _size, weight: _weight, italic: _italic, isSystem: _isSystem)
        spec.textStyle = _textStyle?.rawValue
        spec.postScriptName = _registeredName
        return spec
    }

    public override var _ctFace: FontFace? { _face }

    // MARK: Attributes

    open var pointSize: CGFloat { _size }
    open var familyName: String { _isSystem ? ".SFUI" : _family }
    open var fontName: String {
        if let _registeredName { return _registeredName }
        let style = (_Fonts.styleNames[_weight] ?? "Regular") + (_italic ? "Italic" : "")
        return (_isSystem ? ".SFUI" : _family) + "-" + style
    }

    /// The face that renders this font, if the system has one.
    var _face: FontFace? {
        UIFont._resolvedFaceLock.lock()
        let cached = _resolvedFace
        UIFont._resolvedFaceLock.unlock()
        if let cached { return cached }
        let face = _Fonts.collection.face(family: _family, weight: _weight, italic: _italic)
        UIFont._resolvedFaceLock.lock()
        _resolvedFace = .some(face)
        UIFont._resolvedFaceLock.unlock()
        return face
    }

    private var _metrics: FontMetrics {
        if let face = _face { return face.metrics(size: Float(_size)) }
        // No font files (headless tests without fonts): Roboto's proportions.
        let s = Float(_size)
        return FontMetrics(ascender: s * 0.928, descender: s * 0.244, lineGap: 0, capHeight: s * 0.711, xHeight: s * 0.528)
    }

    open var ascender: CGFloat { CGFloat(_metrics.ascender) }
    /// Negative, as on iOS.
    open var descender: CGFloat { -CGFloat(_metrics.descender) }
    open var leading: CGFloat { CGFloat(_metrics.lineGap) }
    open var lineHeight: CGFloat { CGFloat(_metrics.ascender + _metrics.descender + _metrics.lineGap) }
    open var capHeight: CGFloat { CGFloat(_metrics.capHeight) }
    open var xHeight: CGFloat { CGFloat(_metrics.xHeight) }

    var _uiWeight: UIFont.Weight { _Fonts.uiWeight(_weight) }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let o = object as? UIFont else { return false }
        return o._family == _family && o._size == _size && o._weight == _weight && o._italic == _italic
    }

    open override var hash: Int {
        var h = Hasher()
        h.combine(_family); h.combine(_size); h.combine(_weight); h.combine(_italic)
        return h.finalize()
    }

    open override var description: String { "<UIFont \(fontName) \(_size)pt>" }

    // MARK: Descriptors

    static let _systemFamilyName = ".SFUI"

    /// The font that best matches the descriptor (see `UIFontDescriptor`). A size of 0 keeps the descriptor's
    /// size (its text style's, or 12 when it has none).
    public init(descriptor: UIFontDescriptor, size pointSize: CGFloat) {
        let resolved = UIFontDescriptor._Resolved(descriptor)
        var size = pointSize > 0 ? pointSize : descriptor.pointSize
        if size <= 0 { size = resolved.textStyle.map { UIFont.preferredFont(forTextStyle: $0).pointSize } ?? 12 }
        _family = resolved.family
        _size = size
        _weight = resolved.weight
        _italic = resolved.italic
        _isSystem = resolved.isSystem
        _textStyle = resolved.textStyle
        super.init()
    }

    /// The font's family, name, size and traits (and text style, for a `preferredFont(forTextStyle:)` font).
    open var fontDescriptor: UIFontDescriptor {
        var symbolic: UIFontDescriptor.SymbolicTraits = []
        if _weight >= 700 { symbolic.insert(.traitBold) }
        if _italic { symbolic.insert(.traitItalic) }
        let monospaced = _Fonts.monospacedFamilies.contains(_family)
        if monospaced { symbolic.insert(.traitMonoSpace) }
        if _family.hasSuffix("Condensed") { symbolic.insert(.traitCondensed) }
        var attributes: [UIFontDescriptor.AttributeName: Any] = [
            .family: familyName, .name: fontName, .size: _size,
            .traits: [UIFontDescriptor.TraitKey.weight: _uiWeight.rawValue, .symbolic: symbolic.rawValue] as [UIFontDescriptor.TraitKey: Any],
        ]
        if let _textStyle { attributes[.textStyle] = _textStyle.rawValue }
        if _isSystem, monospaced { attributes[UIFontDescriptor._designAttribute] = UIFontDescriptor.SystemDesign.monospaced.rawValue }
        if _isSystem, _family != _Fonts.systemFamily, !monospaced, _family.lowercased().contains("serif"), !_family.lowercased().contains("sans") {
            attributes[UIFontDescriptor._designAttribute] = UIFontDescriptor.SystemDesign.serif.rawValue
        }
        return UIFontDescriptor(fontAttributes: attributes)
    }

    // MARK: @generated stubs begin UIFont
    // MARK: @generated stubs end
}

extension UIFont.Weight {
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

extension UIFont.Width {
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}
