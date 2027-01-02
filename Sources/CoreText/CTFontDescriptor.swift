import CoreGraphics
import Foundation
import TextEngine

/// A font described by attributes (family, name, size, traits, variations, features), matched against the
/// system's fonts when a font is made from it. UIKit's `UIFontDescriptor` is one, as on iOS.
open class CTFontDescriptor: NSObject, @unchecked Sendable {
    /// Keeps CoreFoundation from mistaking the object for a CF type (see `CTFont`).
    private let _cfHeader: UInt64 = 0x3FF << 8
    private let _attributes: [String: Any]

    public override init() {
        _attributes = [:]
        super.init()
    }

    public init(_attributes attributes: [String: Any]) {
        _attributes = attributes
        super.init()
    }

    /// The attributes by their names. UIKit's descriptors override it with their own.
    open var _ctAttributes: [String: Any] { _attributes }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? CTFontDescriptor else { return false }
        return other === self || (other._ctAttributes as NSDictionary).isEqual(to: _ctAttributes)
    }

    open override var hash: Int { _ctAttributes.keys.sorted().hashValue }

    open override var description: String { "<CTFontDescriptor \(_ctAttributes)>" }
}

/// A dictionary's keys as strings: `String`s, `NSString`s and string-backed keys such as UIKit's attribute names.
func _CTStringKeyed(_ value: Any?) -> [String: Any]? {
    if let d = value as? [String: Any] { return d }
    guard let d = value as? [AnyHashable: Any] else {
        guard let ns = value as? NSDictionary else { return nil }
        var out: [String: Any] = [:]
        for (k, v) in ns { if let key = _CTKeyString(k) { out[key] = v } }
        return out
    }
    var out: [String: Any] = [:]
    for (k, v) in d { if let key = _CTKeyString(k.base) { out[key] = v } }
    return out
}

func _CTKeyString(_ key: Any) -> String? {
    if let s = key as? String { return s }
    if let s = key as? NSString { return s as String }
    if let r = key as? any RawRepresentable, let s = r.rawValue as? String { return s }
    return nil
}

func _CTDouble(_ value: Any?) -> Double? {
    switch value {
    case let v as Double: return v
    case let v as CGFloat: return Double(v)
    case let v as Float: return Double(v)
    case let v as Int: return Double(v)
    case let v as UInt32: return Double(v)
    case let v as NSNumber: return v.doubleValue
    default: return nil
    }
}

/// A transform from a matrix attribute: a `CGAffineTransform`, or `CFData` holding one, as iOS keeps it.
func _CTMatrix(_ value: Any?) -> CGAffineTransform? {
    if let t = value as? CGAffineTransform { return t }
    // Data and NSData bridge in both directions, including for malformed attributes.
    guard let data = value as? NSData, data.length == 6 * MemoryLayout<CGFloat>.size else { return nil }
    var values = [CGFloat](repeating: 0, count: 6)
    values.withUnsafeMutableBytes { data.getBytes($0.baseAddress!, length: $0.count) }
    return CGAffineTransform(a: values[0], b: values[1], c: values[2], d: values[3], tx: values[4], ty: values[5])
}

func _CTMatrixData(_ t: CGAffineTransform) -> NSData {
    let values = [t.a, t.b, t.c, t.d, t.tx, t.ty]
    return values.withUnsafeBytes { NSData(bytes: $0.baseAddress!, length: $0.count) }
}

extension CTFontDescriptor {
    var _ctTraitsDictionary: [String: Any] { _CTStringKeyed(_ctAttributes[kCTFontTraitsAttribute as String]) ?? [:] }

    /// The spec of the font that best matches the attributes.
    func _ctResolvedSpec(size: CGFloat, matrix: CGAffineTransform?) -> _CTFontSpec {
        let a = _ctAttributes
        let attributeSize = _CTDouble(a[kCTFontSizeAttribute as String]).map { CGFloat($0) } ?? 0
        let pointSize = size > 0 ? size : (attributeSize > 0 ? attributeSize : 12)
        var spec: _CTFontSpec
        if let face = a[_CTFontDescriptorFaceKey] as? FontFace {
            spec = _CTFontSpec(family: face.familyName, size: pointSize, weight: face.weightClass, italic: face.isItalic)
            spec.face = face
        } else if let url = (a[kCTFontURLAttribute as String] as? NSURL)?.path ?? (a[kCTFontURLAttribute as String] as? URL)?.path,
                  _CTFontSystem.registered.first(where: { $0.source.path == url }) == nil,
                  let face = _CTFontFiles.face(path: url, postScriptName: a[kCTFontNameAttribute as String] as? String) {
            spec = _CTFontSpec(family: face.familyName, size: pointSize, weight: face.weightClass, italic: face.isItalic)
            spec.face = face
        } else if let name = a[kCTFontNameAttribute as String] as? String, !name.isEmpty {
            spec = .named(name, size: pointSize)
        } else if let family = a[kCTFontFamilyNameAttribute as String] as? String {
            let style = _CTFontSpec.style(a[kCTFontStyleNameAttribute as String] as? String ?? "")
            if family.hasPrefix(".") || family == _CTFontSystem.systemFamilyName {
                spec = .system(size: pointSize, weight: style.weight, italic: style.italic)
            } else {
                let installed = _CTFontSpec.installedFamily(family) ?? _CTFontSpec.aliasFamily(family) ?? _CTFontSystem.systemFamily
                spec = _CTFontSpec(family: installed, size: pointSize, weight: style.weight, italic: style.italic)
            }
        } else if a["NSCTFontUIUsageAttribute"] != nil || a["NSCTFontUIFontDesignTrait"] != nil {
            spec = .system(size: pointSize)
        } else {
            // No name or family: the default font, Helvetica on iOS, the system's sans serif here.
            spec = _CTFontSpec(family: _CTFontSystem.systemFamily, size: pointSize)
        }
        if let style = a["NSCTFontUIUsageAttribute"] as? String { spec.textStyle = style; spec.isSystem = true }
        let traits = _ctTraitsDictionary
        if let symbolic = _CTDouble(traits[kCTFontSymbolicTrait as String]) {
            let s = CTFontSymbolicTraits(rawValue: UInt32(truncatingIfNeeded: Int64(symbolic)))
            if s.contains(.traitBold) { spec.weight = max(spec.weight, 700) }
            if s.contains(.traitItalic) { spec.italic = true }
            if s.contains(.traitMonoSpace) { spec.family = _CTFontSystem.monospacedFamily; spec.isSystem = false }
            if s.contains(.traitCondensed), let condensed = _CTFontSpec.installedFamily(spec.family + " Condensed") { spec.family = condensed }
        }
        if let weight = _CTDouble(traits[kCTFontWeightTrait as String]) { spec.weight = _CTFontSystem.cssWeight(CGFloat(weight)) }
        if let width = _CTDouble(traits[kCTFontWidthTrait as String]), width < 0,
           let condensed = _CTFontSpec.installedFamily(spec.family + " Condensed") { spec.family = condensed }
        if let slant = _CTDouble(traits[kCTFontSlantTrait as String]), slant > 0 { spec.italic = true }
        if let design = (traits["NSCTFontUIFontDesignTrait"] ?? a["NSCTFontUIFontDesignTrait"]) as? String {
            if design.hasSuffix("Monospaced") { spec.family = _CTFontSystem.monospacedFamily; spec.isSystem = true }
            if design.hasSuffix("Serif") { spec.family = _CTFontSystem.serifFamily; spec.isSystem = true }
        }
        if let m = matrix ?? _CTMatrix(a[kCTFontMatrixAttribute as String]) { spec.matrix = m }
        if let variations = a[kCTFontVariationAttribute as String] as? [AnyHashable: Any] ?? (a[kCTFontVariationAttribute as String] as? NSDictionary).map({ d in
            var out: [AnyHashable: Any] = [:]
            for (k, v) in d { if let h = k as? AnyHashable { out[h] = v } }
            return out
        }) {
            for (key, value) in variations {
                guard let tag = _CTDouble(key.base).map({ UInt32($0) }) ?? (key.base as? String).map({ TextEngine.FontVariation($0, 0).tag }),
                      let v = _CTDouble(value) else { continue }
                spec.variations[tag] = CGFloat(v)
            }
        }
        if let settings = a[kCTFontFeatureSettingsAttribute as String] as? [Any] {
            spec.featureSettings = settings.compactMap { _CTStringKeyed($0) }
        }
        return spec
    }

    /// The installed faces the descriptor matches, as descriptors: those of its family (or of its name's
    /// family), with its traits when it has them.
    func _ctMatches() -> [CTFontDescriptor] {
        let a = _ctAttributes
        let spec = _ctResolvedSpec(size: 0, matrix: nil)
        if spec.face != nil { return [CTFontCopyFontDescriptor(CTFont(_spec: spec))] }
        let collection = _CTFontSystem.collection
        let hasName = a[kCTFontNameAttribute as String] != nil
        let hasFamily = a[kCTFontFamilyNameAttribute as String] != nil || spec.isSystem
        var sources = collection.sources
        if hasName || hasFamily {
            sources = sources.filter { $0.family.caseInsensitiveCompare(spec.family) == .orderedSame }
        }
        let traits = _ctTraitsDictionary
        if let symbolic = _CTDouble(traits[kCTFontSymbolicTrait as String]) {
            let s = CTFontSymbolicTraits(rawValue: UInt32(truncatingIfNeeded: Int64(symbolic)))
            if s.contains(.traitBold) { sources = sources.filter { $0.weight >= 600 } }
            if s.contains(.traitItalic) { sources = sources.filter { $0.italic } }
        }
        if hasName { sources = sources.filter { $0.weight == spec.weight && $0.italic == spec.italic } }
        var seen = Set<String>()
        var result: [CTFontDescriptor] = []
        for source in sources {
            let d = _CTFontFiles.descriptor(for: source, size: _CTDouble(a[kCTFontSizeAttribute as String]))
            let name = d._ctAttributes[kCTFontNameAttribute as String] as? String ?? ""
            if seen.insert(name).inserted { result.append(d) }
        }
        if result.isEmpty, hasName || hasFamily, collection.sources.isEmpty {
            // No font files at all: the font the attributes make, so callers still get one.
            result = [CTFontCopyFontDescriptor(CTFont(_spec: spec))]
        }
        return result
    }
}

/// Font files outside the collection and descriptors of the collection's faces.
enum _CTFontFiles {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var opened: [String: FontFace] = [:]

    /// A face of a font file, by PostScript name when the file has several; cached.
    static func face(path: String, postScriptName: String?) -> FontFace? {
        let key = path + "#" + (postScriptName ?? "")
        if let face = lock.withLock({ opened[key] }) { return face }
        let faces = allFaces(path: path)
        let face = faces.first { postScriptName == nil || $0.postScriptName == postScriptName } ?? faces.first
        if let face { lock.withLock { opened[key] = face } }
        return face
    }

    /// Every face in a font file (a collection has several).
    static func allFaces(path: String) -> [FontFace] {
        var faces: [FontFace] = []
        var index = 0
        while index < 64, let face = FontFace(path: path, index: index) {
            faces.append(face)
            index += 1
        }
        return faces
    }

    /// Every face in font data.
    static func allFaces(data: [UInt8]) -> [FontFace] {
        var faces: [FontFace] = []
        var index = 0
        while index < 64, let face = FontFace(data: data, index: index) {
            faces.append(face)
            index += 1
        }
        return faces
    }

    static func descriptor(for source: FontSource, size: Double?) -> CTFontDescriptor {
        var spec = _CTFontSpec(family: source.family, size: CGFloat(size ?? 0), weight: source.weight, italic: source.italic)
        if let registered = _CTFontSystem.registered.first(where: { $0.source == source }) { spec.postScriptName = registered.postScriptName }
        var attributes: [String: Any] = [
            kCTFontNameAttribute as String: spec.resolvedPostScriptName,
            kCTFontFamilyNameAttribute as String: source.family,
            kCTFontStyleNameAttribute as String: spec.styleName,
            kCTFontURLAttribute as String: NSURL(fileURLWithPath: source.path),
        ]
        if let size, size > 0 { attributes[kCTFontSizeAttribute as String] = NSNumber(value: size) }
        return CTFontDescriptor(_attributes: attributes)
    }

    static func descriptor(for face: FontFace, url: URL?) -> CTFontDescriptor {
        var attributes: [String: Any] = [
            kCTFontNameAttribute as String: face.postScriptName,
            kCTFontFamilyNameAttribute as String: face.familyName,
            kCTFontStyleNameAttribute as String: face.styleName,
        ]
        if let url { attributes[kCTFontURLAttribute as String] = url as NSURL } else { attributes[_CTFontDescriptorFaceKey] = face }
        return CTFontDescriptor(_attributes: attributes)
    }
}

// MARK: Creating descriptors

@discardableResult
public func CTFontDescriptorCreateWithAttributes(_ attributes: CFDictionary) -> CTFontDescriptor {
    CTFontDescriptor(_attributes: _CTStringKeyed(attributes) ?? [:])
}

@discardableResult
public func CTFontDescriptorCreateWithNameAndSize(_ name: CFString, _ size: CGFloat) -> CTFontDescriptor {
    var attributes: [String: Any] = [kCTFontNameAttribute as String: name]
    if size > 0 { attributes[kCTFontSizeAttribute as String] = NSNumber(value: Double(size)) }
    return CTFontDescriptor(_attributes: attributes)
}

/// The descriptor with `attributes` laid over its own.
@discardableResult
public func CTFontDescriptorCreateCopyWithAttributes(_ original: CTFontDescriptor, _ attributes: CFDictionary) -> CTFontDescriptor {
    CTFontDescriptor(_attributes: original._ctAttributes.merging(_CTStringKeyed(attributes) ?? [:]) { $1 })
}

/// The descriptor in another family, keeping its traits; nil when the system has no such family.
@discardableResult
public func CTFontDescriptorCreateCopyWithFamily(_ original: CTFontDescriptor, _ family: CFString) -> CTFontDescriptor? {
    guard family.hasPrefix(".") || _CTFontSpec.installedFamily(family) != nil || _CTFontSpec.aliasFamily(family) != nil else { return nil }
    var attributes = original._ctAttributes
    attributes[kCTFontNameAttribute as String] = nil
    attributes[kCTFontFamilyNameAttribute as String] = family
    return CTFontDescriptor(_attributes: attributes)
}

/// The descriptor with the masked symbolic traits set as `symTraitValue` has them.
@discardableResult
public func CTFontDescriptorCreateCopyWithSymbolicTraits(_ original: CTFontDescriptor, _ symTraitValue: CTFontSymbolicTraits,
                                                         _ symTraitMask: CTFontSymbolicTraits) -> CTFontDescriptor? {
    var attributes = original._ctAttributes
    var traits = original._ctTraitsDictionary
    let current = CTFontSymbolicTraits(rawValue: UInt32(truncatingIfNeeded: Int64(_CTDouble(traits[kCTFontSymbolicTrait as String]) ?? 0)))
    let updated = current.subtracting(symTraitMask).union(symTraitValue.intersection(symTraitMask))
    traits[kCTFontSymbolicTrait as String] = NSNumber(value: updated.rawValue)
    if symTraitMask.contains(.traitBold) { traits[kCTFontWeightTrait as String] = nil }
    attributes[kCTFontTraitsAttribute as String] = traits
    // A name pins the face: keep its family and let the traits pick the face.
    if let name = attributes[kCTFontNameAttribute as String] as? String {
        attributes[kCTFontNameAttribute as String] = nil
        if attributes[kCTFontFamilyNameAttribute as String] == nil {
            let spec = _CTFontSpec.named(name, size: 12)
            attributes[kCTFontFamilyNameAttribute as String] = spec.isSystem ? _CTFontSystem.systemFamilyName : spec.family
        }
    }
    return CTFontDescriptor(_attributes: attributes)
}

/// The descriptor with a variation axis set.
@discardableResult
public func CTFontDescriptorCreateCopyWithVariation(_ original: CTFontDescriptor, _ variationIdentifier: CFNumber,
                                                    _ variationValue: CGFloat) -> CTFontDescriptor {
    var attributes = original._ctAttributes
    var variations = (attributes[kCTFontVariationAttribute as String] as? [AnyHashable: Any]) ?? [:]
    variations[variationIdentifier] = NSNumber(value: Double(variationValue))
    attributes[kCTFontVariationAttribute as String] = variations
    return CTFontDescriptor(_attributes: attributes)
}

/// The descriptor with a feature setting added (an AAT type and selector).
@discardableResult
public func CTFontDescriptorCreateCopyWithFeature(_ original: CTFontDescriptor, _ featureTypeIdentifier: CFNumber,
                                                  _ featureSelectorIdentifier: CFNumber) -> CTFontDescriptor {
    var attributes = original._ctAttributes
    var settings = (attributes[kCTFontFeatureSettingsAttribute as String] as? [Any]) ?? []
    settings.removeAll { (_CTStringKeyed($0)?[kCTFontFeatureTypeIdentifierKey as String] as? NSNumber) == featureTypeIdentifier }
    settings.append([kCTFontFeatureTypeIdentifierKey as String: featureTypeIdentifier,
                     kCTFontFeatureSelectorIdentifierKey as String: featureSelectorIdentifier] as [String: Any])
    attributes[kCTFontFeatureSettingsAttribute as String] = settings
    return CTFontDescriptor(_attributes: attributes)
}

// MARK: Reading descriptors

@discardableResult
public func CTFontDescriptorCopyAttributes(_ descriptor: CTFontDescriptor) -> CFDictionary {
    var out: [AnyHashable: Any] = [:]
    for (k, v) in descriptor._ctAttributes where k != _CTFontDescriptorFaceKey { out[k] = v }
    return out
}

/// An attribute the descriptor has, or for the family, style, traits, display name and the font's file, characters
/// and languages, what the matching font has.
@discardableResult
public func CTFontDescriptorCopyAttribute(_ descriptor: CTFontDescriptor, _ attribute: CFString) -> CFTypeRef? {
    if attribute != _CTFontDescriptorFaceKey, let value = descriptor._ctAttributes[attribute] { return value as AnyObject }
    let derived = [kCTFontFamilyNameAttribute, kCTFontStyleNameAttribute, kCTFontTraitsAttribute, kCTFontDisplayNameAttribute,
                   kCTFontURLAttribute, kCTFontCharacterSetAttribute, kCTFontLanguagesAttribute, kCTFontVariationAxesAttribute,
                   kCTFontFormatAttribute, kCTFontFeaturesAttribute].map { $0 as String }
    guard derived.contains(attribute) else { return nil }
    return CTFontCopyAttribute(CTFont(_spec: descriptor._ctResolvedSpec(size: 0, matrix: nil)), attribute)
}

@discardableResult
public func CTFontDescriptorCopyLocalizedAttribute(_ descriptor: CTFontDescriptor, _ attribute: CFString,
                                                   _ language: UnsafeMutablePointer<Unmanaged<NSString>?>?) -> CFTypeRef? {
    let value = CTFontDescriptorCopyAttribute(descriptor, attribute)
    if value != nil { language?.pointee = Unmanaged.passRetained("en" as NSString) }
    return value
}

// MARK: Matching

/// The installed faces that match, as descriptors; nil when none do. Attributes in `mandatoryAttributes` must
/// match: a family, a name, traits.
@discardableResult
public func CTFontDescriptorCreateMatchingFontDescriptors(_ descriptor: CTFontDescriptor, _ mandatoryAttributes: CFSet?) -> CFArray? {
    let matches = descriptor._ctMatches()
    return matches.isEmpty ? nil : matches
}

/// The installed face that matches best; nil when a mandatory family or name isn't installed.
@discardableResult
public func CTFontDescriptorCreateMatchingFontDescriptor(_ descriptor: CTFontDescriptor, _ mandatoryAttributes: CFSet?) -> CTFontDescriptor? {
    let a = descriptor._ctAttributes
    let mandatory = Set((mandatoryAttributes?.allObjects ?? []).compactMap(_CTKeyString))
    if mandatory.contains(kCTFontFamilyNameAttribute as String), let family = a[kCTFontFamilyNameAttribute as String] as? String,
       !family.hasPrefix("."), _CTFontSpec.installedFamily(family) == nil { return nil }
    if mandatory.contains(kCTFontNameAttribute as String), let name = a[kCTFontNameAttribute as String] as? String,
       _CTFontSystem.registeredFont(postScriptName: name) == nil, !name.hasPrefix("."),
       _CTFontSpec.installedFamily(String(name.split(separator: "-").first ?? Substring(name))) == nil { return nil }
    let font = CTFont(_spec: descriptor._ctResolvedSpec(size: 0, matrix: nil))
    var attributes = font._ctDescriptorAttributes
    if a[kCTFontSizeAttribute as String] == nil { attributes[kCTFontSizeAttribute as String] = nil }
    attributes[kCTFontFamilyNameAttribute as String] = CTFontCopyFamilyName(font)
    return CTFontDescriptor(_attributes: attributes)
}

/// Matches the descriptors on a background queue, telling `progressBlock` how it goes: everything is installed
/// already, so matching begins, each descriptor matches (or fails) and matching finishes, without downloads.
@discardableResult
public func CTFontDescriptorMatchFontDescriptorsWithProgressHandler(_ descriptors: CFArray, _ mandatoryAttributes: CFSet?,
                                                                    _ progressBlock: @escaping CTFontDescriptorProgressHandler) -> Bool {
    let list = descriptors.compactMap { $0 as? CTFontDescriptor }
    nonisolated(unsafe) let block = progressBlock
    nonisolated(unsafe) let mandatory = mandatoryAttributes
    DispatchQueue.global().async {
        guard block(.didBegin, [:]) else { return }
        var matched: [CTFontDescriptor] = []
        for (i, descriptor) in list.enumerated() {
            let source = [kCTFontDescriptorMatchingSourceDescriptor as String: descriptor] as [AnyHashable: Any]
            guard block(.willBeginQuerying, source) else { return }
            if let match = CTFontDescriptorCreateMatchingFontDescriptor(descriptor, mandatory) {
                matched.append(match)
                var info = source
                info[kCTFontDescriptorMatchingResult as String] = match
                info[kCTFontDescriptorMatchingPercentage as String] = NSNumber(value: Double(i + 1) * 100 / Double(list.count))
                guard block(.didMatch, info) else { return }
            } else {
                var info = source
                info[kCTFontDescriptorMatchingError as String] = NSError(domain: kCTFontManagerErrorDomain as String,
                                                                         code: CTFontManagerError.fileNotFound.rawValue)
                guard block(.didFailWithError, info) else { return }
            }
        }
        _ = block(.didFinish, [kCTFontDescriptorMatchingDescriptors as String: matched])
    }
    return true
}

@discardableResult
public func CTFontDescriptorGetTypeID() -> CFTypeID { 75 }
