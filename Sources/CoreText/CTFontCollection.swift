import CoreGraphics
import Foundation
import TextEngine
import UIKitPlatform

/// A set of fonts: the system's, or those matching query descriptors.
open class CTFontCollection: NSObject, @unchecked Sendable {
    private let _cfHeader: UInt64 = 0x3FF << 8
    /// Nil for all available fonts.
    let queries: [CTFontDescriptor]?
    let options: [String: Any]

    init(queries: [CTFontDescriptor]?, options: [String: Any]) {
        self.queries = queries
        self.options = options
        super.init()
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? CTFontCollection else { return false }
        return other === self || (other.queries ?? []) == (queries ?? []) && (other.queries == nil) == (queries == nil)
    }

    open override var hash: Int { queries?.count ?? -1 }

    /// The matching faces' descriptors, without duplicates.
    func matches() -> [CTFontDescriptor] {
        let found: [CTFontDescriptor]
        if let queries {
            found = queries.flatMap { $0._ctMatches() }
        } else {
            found = _CTFontSystem.collection.sources.map { _CTFontFiles.descriptor(for: $0, size: nil) }
        }
        var seen = Set<String>()
        return found.filter { seen.insert(($0._ctAttributes[kCTFontNameAttribute as String] as? String) ?? "").inserted }
    }
}

/// A font collection that can change. iOS makes none through its public API; it's here for its type.
open class CTMutableFontCollection: CTFontCollection, @unchecked Sendable {}

/// The system's fonts and the app's registered ones.
@discardableResult
public func CTFontCollectionCreateFromAvailableFonts(_ options: CFDictionary?) -> CTFontCollection {
    CTFontCollection(queries: nil, options: _CTStringKeyed(options) ?? [:])
}

@discardableResult
public func CTFontCollectionCreateWithFontDescriptors(_ queryDescriptors: CFArray?, _ options: CFDictionary?) -> CTFontCollection {
    CTFontCollection(queries: (queryDescriptors ?? []).compactMap { $0 as? CTFontDescriptor }, options: _CTStringKeyed(options) ?? [:])
}

/// The collection with its queries replaced.
@discardableResult
public func CTFontCollectionCreateCopyWithFontDescriptors(_ original: CTFontCollection, _ queryDescriptors: CFArray?,
                                                          _ options: CFDictionary?) -> CTFontCollection {
    CTFontCollection(queries: queryDescriptors.map { $0.compactMap { $0 as? CTFontDescriptor } } ?? original.queries,
                     options: original.options.merging(_CTStringKeyed(options) ?? [:]) { $1 })
}

/// The descriptors of the faces in the collection; nil when there are none.
@discardableResult
public func CTFontCollectionCreateMatchingFontDescriptors(_ collection: CTFontCollection) -> CFArray? {
    let matches = collection.matches()
    return matches.isEmpty ? nil : matches
}

@discardableResult
public func CTFontCollectionCreateMatchingFontDescriptorsWithOptions(_ collection: CTFontCollection, _ options: CFDictionary?) -> CFArray? {
    CTFontCollectionCreateMatchingFontDescriptors(collection)
}

/// The descriptors sorted by `sortCallback`, or by family and style without one.
@discardableResult
public func CTFontCollectionCreateMatchingFontDescriptorsSortedWithCallback(_ collection: CTFontCollection,
                                                                            _ sortCallback: CTFontCollectionSortDescriptorsCallback?,
                                                                            _ refCon: UnsafeMutableRawPointer?) -> CFArray? {
    var matches = collection.matches()
    guard !matches.isEmpty else { return nil }
    if let sortCallback {
        let context = refCon ?? UnsafeMutableRawPointer(bitPattern: 1)!
        matches.sort { sortCallback($0, $1, context) == .compareLessThan }
    } else {
        func key(_ d: CTFontDescriptor) -> String {
            ((d._ctAttributes[kCTFontFamilyNameAttribute as String] as? String) ?? "") + "\u{0}" + ((d._ctAttributes[kCTFontNameAttribute as String] as? String) ?? "")
        }
        matches.sort { key($0) < key($1) }
    }
    return matches
}

/// One attribute of every face in the collection, in order (unique values with `.unique`).
@discardableResult
public func CTFontCollectionCopyFontAttribute(_ collection: CTFontCollection, _ attributeName: CFString,
                                              _ options: CTFontCollectionCopyOptions) -> CFArray {
    var descriptors = collection.matches()
    if options.contains(.standardSort) {
        descriptors.sort { (($0._ctAttributes[kCTFontNameAttribute as String] as? String) ?? "") < (($1._ctAttributes[kCTFontNameAttribute as String] as? String) ?? "") }
    }
    var values: [Any] = []
    for d in descriptors {
        guard let value = CTFontDescriptorCopyAttribute(d, attributeName) else { continue }
        if options.contains(.unique), values.contains(where: { ($0 as? NSObject)?.isEqual(value) ?? false }) { continue }
        values.append(value)
    }
    return values
}

/// Several attributes of every face, a dictionary each.
@discardableResult
public func CTFontCollectionCopyFontAttributes(_ collection: CTFontCollection, _ attributeNames: CFSet,
                                               _ options: CTFontCollectionCopyOptions) -> CFArray {
    let names = attributeNames.allObjects.compactMap(_CTKeyString)
    var result: [[String: Any]] = []
    for d in collection.matches() {
        var values: [String: Any] = [:]
        for name in names { values[name] = CTFontDescriptorCopyAttribute(d, name) }
        if options.contains(.unique), result.contains(where: { ($0 as NSDictionary).isEqual(to: values) }) { continue }
        result.append(values)
    }
    return result
}

@discardableResult
public func CTFontCollectionGetTypeID() -> CFTypeID { 76 }

// MARK: Font manager

/// The installed families, sorted, without the system font's hidden family.
@discardableResult
public func CTFontManagerCopyAvailableFontFamilyNames() -> CFArray {
    _CTFontSystem.collection.families.sorted().map { $0 as NSString }
}

@discardableResult
public func CTFontManagerCopyAvailablePostScriptNames() -> CFArray {
    var seen = Set<String>()
    return _CTFontSystem.collection.sources.compactMap { source -> NSString? in
        let name = _CTFontFiles.descriptor(for: source, size: nil)._ctAttributes[kCTFontNameAttribute as String] as? String ?? ""
        return seen.insert(name).inserted ? name as NSString : nil
    }.sorted { ($0 as String) < ($1 as String) }
}

/// The fonts the app registered (in any scope: Android has one per process).
@discardableResult
public func CTFontManagerCopyRegisteredFontDescriptors(_ scope: CTFontManagerScope, _ enabled: Bool) -> CFArray {
    guard enabled, scope != .none else { return [] as [Any] }
    return _CTFontSystem.registered.map { _CTFontFiles.descriptor(for: $0.source, size: nil) }
}

/// The faces of a font file, as descriptors; nil when it isn't a font.
@discardableResult
public func CTFontManagerCreateFontDescriptorsFromURL(_ fileURL: CFURL) -> CFArray? {
    guard let path = fileURL.path else { return nil }
    let faces = _CTFontFiles.allFaces(path: path)
    return faces.isEmpty ? nil : faces.map { _CTFontFiles.descriptor(for: $0, url: fileURL as URL) }
}

/// A descriptor of the first face in font data, usable with `CTFontCreateWithFontDescriptor` without registering.
@discardableResult
public func CTFontManagerCreateFontDescriptorFromData(_ data: CFData) -> CTFontDescriptor? {
    guard let face = FontFace(data: [UInt8](data as Data)) else { return nil }
    return _CTFontFiles.descriptor(for: face, url: nil)
}

@discardableResult
public func CTFontManagerCreateFontDescriptorsFromData(_ data: CFData) -> CFArray {
    _CTFontFiles.allFaces(data: [UInt8](data as Data)).map { _CTFontFiles.descriptor(for: $0, url: nil) }
}

private func _fontError(_ code: CTFontManagerError, urls: [URL] = [], descriptors: [CTFontDescriptor] = []) -> NSError {
    var info: [String: Any] = [:]
    if !urls.isEmpty { info[kCTFontManagerErrorFontURLsKey as String] = urls.map { $0 as NSURL } }
    if !descriptors.isEmpty { info[kCTFontManagerErrorFontDescriptorsKey as String] = descriptors }
    return NSError(domain: kCTFontManagerErrorDomain as String, code: code.rawValue, userInfo: info)
}

/// Registers the faces of a font file for the process.
private func _register(_ url: URL, scope: CTFontManagerScope) -> NSError? {
    guard scope != .none else { return _fontError(.unsupportedScope, urls: [url]) }
    let path = url.path
    guard FileManager.default.fileExists(atPath: path) else { return _fontError(.fileNotFound, urls: [url]) }
    guard FileManager.default.isReadableFile(atPath: path) else { return _fontError(.insufficientPermissions, urls: [url]) }
    let faces = _CTFontFiles.allFaces(path: path)
    guard !faces.isEmpty else { return _fontError(.invalidFontData, urls: [url]) }
    let fonts = faces.map { face in
        _CTRegisteredFont(source: FontSource(path: path, index: face.index, family: face.familyName, weight: face.weightClass,
                                             italic: face.isItalic, variations: face.variations),
                          postScriptName: face.postScriptName, url: url)
    }
    return _CTFontSystem.register(fonts).contains(true) ? nil : _fontError(.alreadyRegistered, urls: [url])
}

private func _unregister(_ url: URL) -> NSError? {
    _CTFontSystem.unregister(path: url.path) ? nil : _fontError(.notRegistered, urls: [url])
}

private func _setError(_ error: NSError?, _ pointer: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Bool {
    if let error { pointer?.pointee = Unmanaged.passRetained(error) }
    return error == nil
}

/// Registers a font file's faces, so `CTFontCreateWithName` and `UIFont(name:size:)` find them by PostScript name
/// and family. Every scope is the process's: Android has no fonts shared between apps.
@discardableResult
public func CTFontManagerRegisterFontsForURL(_ fontURL: CFURL, _ scope: CTFontManagerScope,
                                             _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Bool {
    _setError(_register(fontURL as URL, scope: scope), error)
}

@discardableResult
public func CTFontManagerUnregisterFontsForURL(_ fontURL: CFURL, _ scope: CTFontManagerScope,
                                               _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Bool {
    _setError(_unregister(fontURL as URL), error)
}

private func _urls(_ array: CFArray) -> [URL] {
    array.compactMap { ($0 as? URL) ?? ($0 as? NSURL).flatMap { $0 as URL } }
}

/// Registers font files; `registrationHandler` gets the errors and `true` once all are done (and returns whether
/// to go on).
public func CTFontManagerRegisterFontURLs(_ fontURLs: CFArray, _ scope: CTFontManagerScope, _ enabled: Bool,
                                          _ registrationHandler: ((CFArray, Bool) -> Bool)?) {
    var errors: [NSError] = []
    for url in _urls(fontURLs) { if let e = _register(url, scope: scope) { errors.append(e) } }
    _ = registrationHandler?(errors, true)
}

public func CTFontManagerUnregisterFontURLs(_ fontURLs: CFArray, _ scope: CTFontManagerScope,
                                            _ registrationHandler: ((CFArray, Bool) -> Bool)?) {
    var errors: [NSError] = []
    for url in _urls(fontURLs) { if let e = _unregister(url) { errors.append(e) } }
    _ = registrationHandler?(errors, true)
}

@available(*, deprecated, renamed: "CTFontManagerRegisterFontURLs")
@discardableResult
public func CTFontManagerRegisterFontsForURLs(_ fontURLs: CFArray, _ scope: CTFontManagerScope,
                                              _ errors: UnsafeMutablePointer<Unmanaged<NSArray>?>?) -> Bool {
    let failed = _urls(fontURLs).compactMap { _register($0, scope: scope) }
    if !failed.isEmpty { errors?.pointee = Unmanaged.passRetained(failed as NSArray) }
    return failed.isEmpty
}

@available(*, deprecated, renamed: "CTFontManagerUnregisterFontURLs")
@discardableResult
public func CTFontManagerUnregisterFontsForURLs(_ fontURLs: CFArray, _ scope: CTFontManagerScope,
                                                _ errors: UnsafeMutablePointer<Unmanaged<NSArray>?>?) -> Bool {
    let failed = _urls(fontURLs).compactMap(_unregister)
    if !failed.isEmpty { errors?.pointee = Unmanaged.passRetained(failed as NSArray) }
    return failed.isEmpty
}

/// The file a descriptor's font is in: its URL, or for a font made from data, a copy of it in the caches folder.
private func _file(of descriptor: CTFontDescriptor) -> URL? {
    if let url = descriptor._ctAttributes[kCTFontURLAttribute as String] as? NSURL { return url as URL }
    if let url = descriptor._ctAttributes[kCTFontURLAttribute as String] as? URL { return url }
    guard let face = descriptor._ctAttributes[_CTFontDescriptorFaceKey] as? FontFace, let bytes = face.fileData else { return nil }
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("CoreTextFonts", isDirectory: true)
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var hasher = Hasher()
    hasher.combine(bytes)
    let file = folder.appendingPathComponent("\(face.postScriptName)-\(UInt(bitPattern: hasher.finalize())).font")
    if !FileManager.default.fileExists(atPath: file.path) {
        guard (try? Data(bytes).write(to: file)) != nil else { return nil }
    }
    return file
}

/// Registers the fonts behind descriptors: from their files, or from the data they were made from.
public func CTFontManagerRegisterFontDescriptors(_ fontDescriptors: CFArray, _ scope: CTFontManagerScope, _ enabled: Bool,
                                                 _ registrationHandler: ((CFArray, Bool) -> Bool)?) {
    var errors: [NSError] = []
    for descriptor in fontDescriptors.compactMap({ $0 as? CTFontDescriptor }) {
        guard let url = _file(of: descriptor) else { errors.append(_fontError(.invalidFontData, descriptors: [descriptor])); continue }
        if let e = _register(url, scope: scope) { errors.append(e) }
    }
    _ = registrationHandler?(errors, true)
}

public func CTFontManagerUnregisterFontDescriptors(_ fontDescriptors: CFArray, _ scope: CTFontManagerScope,
                                                   _ registrationHandler: ((CFArray, Bool) -> Bool)?) {
    var errors: [NSError] = []
    for descriptor in fontDescriptors.compactMap({ $0 as? CTFontDescriptor }) {
        guard let url = _file(of: descriptor) else { errors.append(_fontError(.notRegistered, descriptors: [descriptor])); continue }
        if let e = _unregister(url) { errors.append(e) }
    }
    _ = registrationHandler?(errors, true)
}

/// Calls `completionHandler` (on a background queue) with the descriptors no installed font matches. There are no
/// fonts to download on Android, so those stay unresolved.
public func CTFontManagerRequestFonts(_ fontDescriptors: CFArray, _ completionHandler: @escaping (CFArray) -> Void) {
    let descriptors = fontDescriptors.compactMap { $0 as? CTFontDescriptor }
    nonisolated(unsafe) let handler = completionHandler
    DispatchQueue.global().async {
        let unresolved = descriptors.filter {
            CTFontDescriptorCreateMatchingFontDescriptor($0, Set([kCTFontFamilyNameAttribute as String, kCTFontNameAttribute as String]) as NSSet) == nil
        }
        handler(unresolved)
    }
}

extension _CTFontSystem {
    /// Registers the fonts `bundle`'s `Info.plist` lists under `UIAppFonts`, as iOS does for the main bundle before
    /// the app delegate is made, so `UIFont(name:size:)` and `CTFontCreateWithName` find them by PostScript name. A
    /// path is relative to the bundle's folder; one that isn't there is looked up by its file name anywhere in the
    /// bundle, since a packer may not keep Xcode's flat resource layout. Returns the paths whose fonts were
    /// registered; listing a file again, or calling this again, registers nothing more.
    @discardableResult
    public static func _registerAppFonts(in bundle: Bundle) -> [String] {
        let listed: [String]
        switch MainBundle.infoValue("UIAppFonts", in: bundle) {
        case let paths as [String]: listed = paths
        case let path as String: listed = [path]
        default: return []
        }
        let manager = FileManager.default
        let root = bundle.bundlePath
        var byName: [String: String]?
        func find(_ path: String) -> String? {
            let direct = (root as NSString).appendingPathComponent(path)
            if manager.fileExists(atPath: direct) { return direct }
            if byName == nil {
                var names: [String: String] = [:]
                for case let file as String in manager.enumerator(atPath: root) ?? FileManager.DirectoryEnumerator() {
                    let name = (file as NSString).lastPathComponent
                    if names[name] == nil { names[name] = (root as NSString).appendingPathComponent(file) }
                }
                byName = names
            }
            return byName?[(path as NSString).lastPathComponent]
        }
        var registered: [String] = []
        for path in listed where !path.isEmpty {
            guard let file = find(path) else {
                Platforms.current?.log(.warning, "CoreText: UIAppFonts lists \(path), which the app's bundle doesn't have")
                continue
            }
            if CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: file) as CFURL, .process, nil) { registered.append(path) }
        }
        return registered
    }
}
