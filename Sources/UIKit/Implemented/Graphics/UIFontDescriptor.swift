import Foundation
import CoreGraphics
import UIKitFoundationShims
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

/// A font described by its attributes: family, face, size, traits, design. `UIFont(descriptor:size:)` picks the
/// system font face that matches best; the system font (`.SFUI`) is Roboto on Android, its monospaced design
/// Roboto Mono (or Droid Sans Mono) and its serif design Noto Serif. Android has no rounded system font, so
/// `.rounded` keeps Roboto.
///
/// A `CTFontDescriptor`, as on iOS, so `CTFontCreateWithFontDescriptor` and the other `CTFontDescriptor…` functions
/// take one.
open class UIFontDescriptor: CTFontDescriptor, @unchecked Sendable {
    /// Keeps CoreFoundation from mistaking this object for a CF type: see `_cfSwiftObjectHeader`.
    private let _cfHeader = _cfSwiftObjectHeader
    let _attributes: [UIFontDescriptor.AttributeName: Any]

    /// The attribute holding a system design (`withDesign(_:)`).
    static let _designAttribute = UIFontDescriptor.AttributeName(rawValue: "NSCTFontUIFontDesignTrait")

    public init(fontAttributes attributes: [UIFontDescriptor.AttributeName: Any] = [:]) {
        _attributes = attributes
        super.init()
    }

    public override convenience init() { self.init(fontAttributes: [:]) }

    public convenience init(name fontName: String, size: CGFloat) {
        self.init(fontAttributes: [.name: fontName, .size: size])
    }

    public convenience init(name fontName: String, matrix: CGAffineTransform) {
        self.init(fontAttributes: [.name: fontName, .matrix: matrix])
    }

    public required init?(coder: NSCoder) {
        var attributes: [UIFontDescriptor.AttributeName: Any] = [:]
        if let name = coder.decodeObject(forKey: "name") as? String { attributes[.name] = name }
        if let family = coder.decodeObject(forKey: "family") as? String { attributes[.family] = family }
        let size = coder.decodeDouble(forKey: "size")
        if size > 0 { attributes[.size] = CGFloat(size) }
        _attributes = attributes
        super.init()
    }

    /// The attributes by name, with the traits keyed by name too, for Core Text.
    public override var _ctAttributes: [String: Any] {
        var out: [String: Any] = [:]
        for (key, value) in _attributes {
            if key == .traits, let traits = value as? [UIFontDescriptor.TraitKey: Any] {
                out[key.rawValue] = Dictionary(uniqueKeysWithValues: traits.map { ($0.key.rawValue, $0.value) })
            } else {
                out[key.rawValue] = value
            }
        }
        return out
    }

    // MARK: Attributes

    open var fontAttributes: [UIFontDescriptor.AttributeName: Any] { _attributes }

    @discardableResult open func object(forKey anAttribute: UIFontDescriptor.AttributeName) -> Any? {
        _attributes[anAttribute]
    }

    open var postscriptName: String { _attributes[.name] as? String ?? "" }

    open var pointSize: CGFloat { Self._cgFloat(_attributes[.size]) ?? 0 }

    open var matrix: CGAffineTransform { _attributes[.matrix] as? CGAffineTransform ?? .identity }

    /// The traits the attributes give, along with those the face name and family imply (`-Bold`, `-Italic`, a
    /// monospaced family).
    open var symbolicTraits: UIFontDescriptor.SymbolicTraits {
        var traits = _traits.flatMap { Self._symbolic($0[.symbolic]) } ?? []
        let resolved = _Resolved(self)
        if resolved.weight >= 700 { traits.insert(.traitBold) }
        if resolved.italic { traits.insert(.traitItalic) }
        if _Fonts.monospacedFamilies.contains(resolved.family) { traits.insert(.traitMonoSpace) }
        if resolved.family.lowercased().contains("condensed") { traits.insert(.traitCondensed) }
        if resolved.isSystem || resolved.family.lowercased().contains("sans") { traits.insert(.classSansSerif) }
        return traits
    }

    var _traits: [UIFontDescriptor.TraitKey: Any]? { _attributes[.traits] as? [UIFontDescriptor.TraitKey: Any] }

    // MARK: Making descriptors

    @discardableResult open func addingAttributes(_ attributes: [UIFontDescriptor.AttributeName: Any] = [:]) -> UIFontDescriptor {
        var merged = _attributes
        for (key, value) in attributes { merged[key] = value }
        return UIFontDescriptor(fontAttributes: merged)
    }

    @discardableResult open func withSize(_ newPointSize: CGFloat) -> UIFontDescriptor {
        addingAttributes([.size: newPointSize])
    }

    @discardableResult open func withMatrix(_ matrix: CGAffineTransform) -> UIFontDescriptor {
        addingAttributes([.matrix: matrix])
    }

    /// The same face in another family: the name no longer applies.
    @discardableResult open func withFamily(_ newFamily: String) -> UIFontDescriptor {
        var attributes = _attributes
        attributes[.name] = nil
        attributes[.family] = newFamily
        return UIFontDescriptor(fontAttributes: attributes)
    }

    /// Another face (`"Bold"`, `"Light Italic"`) of the same family.
    @discardableResult open func withFace(_ newFace: String) -> UIFontDescriptor {
        var attributes = _attributes
        if let name = attributes[.name] as? String {
            attributes[.name] = nil
            attributes[.family] = attributes[.family] ?? String(name.split(separator: "-").first ?? Substring(name))
        }
        attributes[.face] = newFace
        return UIFontDescriptor(fontAttributes: attributes)
    }

    /// The descriptor with exactly these traits (bold, italic, monospace, condensed and the class bits); nil
    /// when the family can't give them (expanded or vertical faces, or a monospaced face of a family without
    /// one).
    @discardableResult open func withSymbolicTraits(_ symbolicTraits: UIFontDescriptor.SymbolicTraits) -> UIFontDescriptor? {
        let unsupported: UIFontDescriptor.SymbolicTraits = [.traitExpanded, .traitVertical]
        guard symbolicTraits.isDisjoint(with: unsupported) else { return nil }
        var attributes = _attributes
        var traits = _traits ?? [:]
        traits[.symbolic] = symbolicTraits.rawValue
        // The face the name or face attribute gives would hold its own bold or italic.
        let resolved = _Resolved(self)
        if attributes[.name] != nil || attributes[.face] != nil {
            attributes[.family] = resolved.isSystem ? UIFont._systemFamilyName : resolved.family
            attributes[.name] = nil
            attributes[.face] = nil
        }
        if symbolicTraits.contains(.traitBold) {
            if let weight = UIFontDescriptor._cgFloat(traits[.weight]), weight < UIFont.Weight.bold.rawValue { traits[.weight] = nil }
        } else if let weight = UIFontDescriptor._cgFloat(traits[.weight]), weight >= UIFont.Weight.bold.rawValue {
            traits[.weight] = nil
        }
        if symbolicTraits.contains(.traitMonoSpace), !_Fonts.monospacedFamilies.contains(resolved.family) {
            guard resolved.isSystem else { return nil }
            attributes[Self._designAttribute] = UIFontDescriptor.SystemDesign.monospaced.rawValue
        }
        attributes[.traits] = traits
        return UIFontDescriptor(fontAttributes: attributes)
    }

    /// The system font in another design. Nil for a descriptor of a font that isn't the system font.
    @discardableResult open func withDesign(_ design: UIFontDescriptor.SystemDesign) -> UIFontDescriptor? {
        let resolved = _Resolved(self)
        guard resolved.isSystem else { return nil }
        var attributes = _attributes
        attributes[.name] = nil
        attributes[.family] = UIFont._systemFamilyName
        if resolved.weight != 400 || resolved.italic {
            var traits = _traits ?? [:]
            if traits[.weight] == nil { traits[.weight] = _Fonts.uiWeight(resolved.weight).rawValue }
            if resolved.italic {
                let symbolic = Self._symbolic(traits[.symbolic]) ?? []
                traits[.symbolic] = symbolic.union(.traitItalic).rawValue
            }
            attributes[.traits] = traits
        }
        attributes[Self._designAttribute] = design == .default ? nil : design.rawValue
        return UIFontDescriptor(fontAttributes: attributes)
    }

    /// The system's faces that match this descriptor in the mandatory attributes (all of the descriptor's when
    /// nil): family, name, face and traits are compared.
    @discardableResult open func matchingFontDescriptors(withMandatoryKeys mandatoryKeys: Set<UIFontDescriptor.AttributeName>?) -> [UIFontDescriptor] {
        let keys = mandatoryKeys ?? Set(_attributes.keys)
        let wanted = _Resolved(self)
        var seen = Set<String>()
        var result: [UIFontDescriptor] = []
        for source in _Fonts.collection.sources {
            let style = (_Fonts.styleNames[source.weight] ?? "Regular") + (source.italic ? "Italic" : "")
            let name = source.family + "-" + (style == "RegularItalic" ? "Italic" : style)
            guard seen.insert(name).inserted else { continue }
            let familyMatches = source.family.caseInsensitiveCompare(wanted.family) == .orderedSame
            if keys.contains(.family) || keys.contains(.name), !familyMatches { continue }
            if keys.contains(.name) || keys.contains(.face) || keys.contains(.traits) {
                if source.weight != wanted.weight || source.italic != wanted.italic { continue }
            }
            var attributes: [UIFontDescriptor.AttributeName: Any] = [.name: name, .family: source.family,
                                                                     .face: UIFontDescriptor._faceName(weight: source.weight, italic: source.italic)]
            if let size = _attributes[.size] { attributes[.size] = size }
            result.append(UIFontDescriptor(fontAttributes: attributes))
        }
        return result
    }

    @discardableResult open class func preferredFontDescriptor(withTextStyle style: UIFont.TextStyle) -> UIFontDescriptor {
        preferredFontDescriptor(withTextStyle: style, compatibleWith: nil)
    }

    @discardableResult open class func preferredFontDescriptor(withTextStyle style: UIFont.TextStyle, compatibleWith traitCollection: UITraitCollection?) -> UIFontDescriptor {
        UIFont.preferredFont(forTextStyle: style, compatibleWith: traitCollection).fontDescriptor
    }

    // MARK: Equality

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? UIFontDescriptor else { return false }
        return other.description == description
    }

    open override var hash: Int { description.hashValue }

    open override var description: String {
        let parts = _attributes.map { "\($0.key.rawValue) = \($0.value)" }.sorted()
        return "UIFontDescriptor <" + parts.joined(separator: "; ") + ">"
    }

    // MARK: Resolving

    static func _cgFloat(_ value: Any?) -> CGFloat? {
        switch value {
        case let v as CGFloat: return v
        case let v as Double: return CGFloat(v)
        case let v as Float: return CGFloat(v)
        case let v as Int: return CGFloat(v)
        case let v as NSNumber: return CGFloat(v.doubleValue)
        default: return nil
        }
    }

    static func _symbolic(_ value: Any?) -> UIFontDescriptor.SymbolicTraits? {
        switch value {
        case let v as UIFontDescriptor.SymbolicTraits: return v
        case let v as UInt32: return UIFontDescriptor.SymbolicTraits(rawValue: v)
        case let v as Int: return UIFontDescriptor.SymbolicTraits(rawValue: UInt32(truncatingIfNeeded: v))
        case let v as NSNumber: return UIFontDescriptor.SymbolicTraits(rawValue: v.uint32Value)
        default: return nil
        }
    }

    static func _faceName(weight: Int, italic: Bool) -> String {
        let names: [Int: String] = [100: "Thin", 200: "Ultralight", 300: "Light", 400: "Regular", 500: "Medium",
                                    600: "Semibold", 700: "Bold", 800: "Heavy", 900: "Black"]
        let base = names[weight] ?? "Regular"
        if !italic { return base }
        return base == "Regular" ? "Italic" : base + " Italic"
    }

    /// What the attributes come to: a family (the system's, or a named one), CSS weight, italic, size.
    struct _Resolved {
        var family = _Fonts.systemFamily
        var isSystem = true
        var weight = 400
        var italic = false
        var textStyle: UIFont.TextStyle?

        init(_ descriptor: UIFontDescriptor) {
            let attributes = descriptor._attributes
            if let style = attributes[.textStyle] as? UIFont.TextStyle ?? (attributes[.textStyle] as? String).map(UIFont.TextStyle.init(rawValue:)) {
                textStyle = style
                weight = style == .headline ? 600 : 400
            }
            if let name = attributes[.name] as? String {
                let parts = name.split(separator: "-", maxSplits: 1).map(String.init)
                setFamily(parts.first ?? name)
                if parts.count > 1 { setFace(parts[1]) }
            } else if let family = attributes[.family] as? String {
                setFamily(family)
            }
            if let face = attributes[.face] as? String { setFace(face) }
            let traits = descriptor._traits ?? [:]
            if let w = UIFontDescriptor._cgFloat(traits[.weight]) { weight = _Fonts.cssWeight(UIFont.Weight(rawValue: w)) }
            if let symbolic = UIFontDescriptor._symbolic(traits[.symbolic]) {
                if symbolic.contains(.traitBold) { weight = max(weight, 700) }
                if symbolic.contains(.traitItalic) { italic = true }
                if symbolic.contains(.traitMonoSpace), isSystem { applyDesign(.monospaced) }
                if symbolic.contains(.traitCondensed), isSystem, let condensed = _Fonts.condensedFamily {
                    family = condensed
                }
            }
            if let slant = UIFontDescriptor._cgFloat(traits[.slant]), slant > 0 { italic = true }
            if let design = attributes[UIFontDescriptor._designAttribute] as? String {
                applyDesign(UIFontDescriptor.SystemDesign(rawValue: design))
            }
        }

        private mutating func setFamily(_ name: String) {
            if name.hasPrefix(".SF") || name.hasPrefix("System") || name == _Fonts.systemFamily {
                family = _Fonts.systemFamily
                isSystem = true
            } else {
                let families = _Fonts.collection.families
                family = families.first { $0.caseInsensitiveCompare(name) == .orderedSame } ?? name
                isSystem = false
            }
        }

        private mutating func setFace(_ face: String) {
            let style = face.lowercased().replacingOccurrences(of: " ", with: "")
            italic = style.contains("italic") || style.contains("oblique")
            let stem = style.replacingOccurrences(of: "italic", with: "").replacingOccurrences(of: "oblique", with: "")
            let weights: [String: Int] = ["thin": 100, "ultralight": 200, "extralight": 200, "light": 300, "": 400,
                                          "regular": 400, "medium": 500, "semibold": 600, "demibold": 600, "bold": 700,
                                          "heavy": 800, "extrabold": 800, "black": 900]
            if let w = weights[stem] { weight = w }
        }

        private mutating func applyDesign(_ design: UIFontDescriptor.SystemDesign) {
            let families = _Fonts.collection.families
            switch design {
            case .monospaced:
                if let mono = _Fonts.monospacedFamilies.first(where: families.contains) { family = mono }
            case .serif:
                if let serif = families.first(where: { $0.lowercased().contains("serif") && !$0.lowercased().contains("sans") }) {
                    family = serif
                }
            default:
                break
            }
        }
    }

    // MARK: @generated stubs begin UIFontDescriptor
    // MARK: @generated stubs end
}
