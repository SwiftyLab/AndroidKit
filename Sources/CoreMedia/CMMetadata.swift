// Metadata: identifiers (`keySpace/key`, the key percent-escaped) and their keys and key spaces, the registry of
// metadata data types and what they conform to, and boxed metadata format descriptions, whose keys live in the
// `MetadataKeyTable` extension keyed by local ID, as on iOS. Pure Swift.
import Foundation

public let kCMMetadataBaseDataType_ISOLatin1: CFString = "com.apple.metadata.datatype.ISO-8859-1"
public let kCMMetadataBaseDataType_MacRoman: CFString = "com.apple.metadata.datatype.MacRoman"
public let kCMMetadataDataType_QuickTimeMetadataSMPTE2094_50: CFString = "com.apple.quicktime.smpte2094-50"
public let kCMMetadataIdentifier_ITUT_T35MetadataSMPTE2094_50: CFString = "it35/B500900001:SMPTE-ST2094-50"
public let kCMMetadataFormatDescriptionKey_HumanReadableString: CFString = "MetadataKeyHumanReadableString"
public let kCMMetadataFormatDescriptionMetadataSpecificationKey_HumanReadableString: CFString = "HumanReadableString"
public let kCMSampleAttachmentKey_SMPTE_ST_2094_50Data: CFString = "SMPTE_ST_2094_50Data"

// MARK: - Identifiers

/// Key spaces whose keys are four-character codes, handed out as numbers.
private let _fourCCKeySpaces: Set<String> = ["udta", "uiso", "itsk"]

/// Bytes an identifier keeps as they are; it escapes the others as `%XX`.
private func _keptInIdentifier(_ b: UInt8) -> Bool {
    switch b {
    case UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "a")...UInt8(ascii: "z"): return true
    default: return Array("-._~!$&'()*+,;=:@?".utf8).contains(b)
    }
}

func _escapeIdentifierPart(_ bytes: [UInt8]) -> String {
    var out = ""
    for b in bytes {
        if _keptInIdentifier(b) { out.append(Character(Unicode.Scalar(b))) } else { out += String(format: "%%%02X", b) }
    }
    return out
}

/// The bytes of an escaped part, or nil when an escape is malformed.
func _unescapeIdentifierPart(_ text: Substring) -> [UInt8]? {
    var out: [UInt8] = []
    var bytes = Array(text.utf8)[...]
    while let b = bytes.popFirst() {
        guard b == UInt8(ascii: "%") else { out.append(b); continue }
        guard bytes.count >= 2, let v = UInt8(String(decoding: bytes.prefix(2), as: UTF8.self), radix: 16) else { return nil }
        out.append(v)
        bytes = bytes.dropFirst(2)
    }
    return out
}

/// What an identifier names its key space: the key space, but `id3` for ID3's.
private func _identifierKeySpace(_ keySpace: String) -> String { keySpace == (kCMMetadataKeySpace_ID3 as String) ? "id3" : keySpace }

/// The key's bytes, or the error for a key the key space doesn't take.
private func _keyBytes(_ key: CFTypeRef, keySpace: String) -> Result<[UInt8], NSError> {
    let fourCC = _fourCCKeySpaces.contains(keySpace)
    let bytes: [UInt8]
    switch key {
    case let n as NSNumber:
        guard fourCC else { return .failure(_error(kCMMetadataIdentifierError_BadKeyType)) }
        let code = UInt32(truncatingIfNeeded: n.int64Value)
        bytes = [UInt8(code >> 24), UInt8(code >> 16 & 0xff), UInt8(code >> 8 & 0xff), UInt8(code & 0xff)]
    case let d as NSData: bytes = [UInt8](Data(referencing: d))
    case let d as Data: bytes = [UInt8](d)
    case let s as NSString: bytes = Array(String(describing: s).utf8)
    case let s as String: bytes = Array(s.utf8)
    default: return .failure(_error(kCMMetadataIdentifierError_BadKeyType))
    }
    if bytes.isEmpty || (fourCC && bytes.count != 4) { return .failure(_error(kCMMetadataIdentifierError_BadKeyLength)) }
    return .success(bytes)
}

/// An identifier's key space and key bytes, or the error for a malformed one.
private func _parseIdentifier(_ identifier: String) -> (keySpace: Result<String, NSError>, key: Result<[UInt8], NSError>) {
    let bad = _error(kCMMetadataIdentifierError_BadIdentifier)
    guard let slash = identifier.firstIndex(of: "/"), slash != identifier.startIndex,
          identifier.index(after: slash) != identifier.endIndex else { return (.failure(bad), .failure(bad)) }
    guard let spaceBytes = _unescapeIdentifierPart(identifier[..<slash]) else { return (.failure(bad), .failure(bad)) }
    var space = String(decoding: spaceBytes, as: UTF8.self)
    if space == "id3" { space = kCMMetadataKeySpace_ID3 as String }
    guard let key = _unescapeIdentifierPart(identifier[identifier.index(after: slash)...]) else {
        return (.success(space), .failure(_error(kCMMetadataIdentifierError_BadKey)))
    }
    if _fourCCKeySpaces.contains(space), key.count != 4 { return (.success(space), .failure(_error(kCMMetadataIdentifierError_BadKeyLength))) }
    return (.success(space), .success(key))
}

public func CMMetadataCreateIdentifierForKeyAndKeySpace(allocator: CFAllocator?, key: CFTypeRef, keySpace: CFString,
                                                        identifierOut: UnsafeMutablePointer<CFString?>) -> OSStatus {
    guard !keySpace.isEmpty else { return kCMMetadataIdentifierError_BadKeySpace }
    switch _keyBytes(key, keySpace: keySpace) {
    case .failure(let e): return OSStatus(e.code)
    case .success(let bytes):
        identifierOut.pointee = _escapeIdentifierPart(Array(_identifierKeySpace(keySpace).utf8)) + "/" + _escapeIdentifierPart(bytes)
        return _noErr
    }
}

/// The key: a number in the key spaces of four-character codes, else a string.
public func CMMetadataCreateKeyFromIdentifier(allocator: CFAllocator?, identifier: CFString, keyOut: UnsafeMutablePointer<CFTypeRef?>) -> OSStatus {
    let parsed = _parseIdentifier(identifier)
    switch (parsed.keySpace, parsed.key) {
    case (.failure(let e), _), (_, .failure(let e)): return OSStatus(e.code)
    case (.success(let space), .success(let bytes)):
        if _fourCCKeySpaces.contains(space) {
            keyOut.pointee = NSNumber(value: Int32(bitPattern: bytes.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }))
        } else {
            keyOut.pointee = NSString(string: String(decoding: bytes, as: UTF8.self))
        }
        return _noErr
    }
}

public func CMMetadataCreateKeyFromIdentifierAsCFData(allocator: CFAllocator?, identifier: CFString,
                                                      keyOut: UnsafeMutablePointer<CFData?>) -> OSStatus {
    switch _parseIdentifier(identifier).key {
    case .failure(let e): return OSStatus(e.code)
    case .success(let bytes):
        keyOut.pointee = NSData(data: Data(bytes))
        return _noErr
    }
}

public func CMMetadataCreateKeySpaceFromIdentifier(allocator: CFAllocator?, identifier: CFString,
                                                   keySpaceOut: UnsafeMutablePointer<CFString?>) -> OSStatus {
    switch _parseIdentifier(identifier).keySpace {
    case .failure(let e): return OSStatus(e.code)
    case .success(let space):
        keySpaceOut.pointee = space
        return _noErr
    }
}

// MARK: - Data type registry

/// The registered data types: each one's description and the types it conforms to (none for a base type).
private final class _DataTypeRegistry: @unchecked Sendable {
    static let shared = _DataTypeRegistry()

    let lock = NSLock()
    var types: [String: (description: String, conformsTo: [String])] = [:]
    let baseTypes: [String]

    init() {
        let base: [(CFString, String)] = [
            (kCMMetadataBaseDataType_RawData, "Bytes"),
            (kCMMetadataBaseDataType_UTF8, "Text in UTF-8"),
            (kCMMetadataBaseDataType_UTF16, "Text in UTF-16"),
            (kCMMetadataBaseDataType_MacRoman, "Text in Mac OS Roman"),
            (kCMMetadataBaseDataType_ISOLatin1, "Text in ISO 8859-1"),
            (kCMMetadataBaseDataType_GIF, "A GIF image"),
            (kCMMetadataBaseDataType_JPEG, "A JPEG image"),
            (kCMMetadataBaseDataType_PNG, "A PNG image"),
            (kCMMetadataBaseDataType_BMP, "A BMP image"),
            (kCMMetadataBaseDataType_Float32, "A big-endian 32-bit floating-point number"),
            (kCMMetadataBaseDataType_Float64, "A big-endian 64-bit floating-point number"),
            (kCMMetadataBaseDataType_SInt8, "A signed 8-bit integer"),
            (kCMMetadataBaseDataType_SInt16, "A big-endian signed 16-bit integer"),
            (kCMMetadataBaseDataType_SInt32, "A big-endian signed 32-bit integer"),
            (kCMMetadataBaseDataType_SInt64, "A big-endian signed 64-bit integer"),
            (kCMMetadataBaseDataType_UInt8, "An unsigned 8-bit integer"),
            (kCMMetadataBaseDataType_UInt16, "A big-endian unsigned 16-bit integer"),
            (kCMMetadataBaseDataType_UInt32, "A big-endian unsigned 32-bit integer"),
            (kCMMetadataBaseDataType_UInt64, "A big-endian unsigned 64-bit integer"),
            (kCMMetadataBaseDataType_PointF32, "A point: x and y as big-endian 32-bit floats"),
            (kCMMetadataBaseDataType_DimensionsF32, "A size: width and height as big-endian 32-bit floats"),
            (kCMMetadataBaseDataType_RectF32, "A rectangle: origin and size as big-endian 32-bit floats"),
            (kCMMetadataBaseDataType_AffineTransformF64, "A 3 by 3 affine transform of big-endian 64-bit floats"),
            (kCMMetadataBaseDataType_PolygonF32, "A polygon's points as big-endian 32-bit floats"),
            (kCMMetadataBaseDataType_PolylineF32, "A polyline's points as big-endian 32-bit floats"),
            (kCMMetadataBaseDataType_JSON, "JSON in UTF-8"),
            (kCMMetadataBaseDataType_PerspectiveTransformF64, "A 3 by 3 perspective transform of big-endian 64-bit floats"),
            (kCMMetadataBaseDataType_RasterRectangleValue, "Six big-endian unsigned 16-bit integers"),
            (kCMMetadataBaseDataType_ExtendedRasterRectangleValue,
             "Six big-endian unsigned 16-bit integers, the counts of left and right edge points, then the points"),
            ("com.apple.metadata.datatype.video-atlas-layout-value", "A video atlas layout of big-endian unsigned integers"),
        ]
        baseTypes = base.map { $0.0 as String }
        for (t, d) in base { types[t as String] = (d, []) }
        let derived: [(CFString, String, CFString)] = [
            (kCMMetadataDataType_QuickTimeMetadataDirection, "A direction", kCMMetadataBaseDataType_UTF8),
            (kCMMetadataDataType_QuickTimeMetadataLocation_ISO6709, "A location in ISO 6709 notation", kCMMetadataBaseDataType_UTF8),
            (kCMMetadataDataType_QuickTimeMetadataMilliLux, "Illuminance in thousandths of a lux", kCMMetadataBaseDataType_UInt32),
            (kCMMetadataDataType_QuickTimeMetadataUUID, "A UUID", kCMMetadataBaseDataType_UTF8),
            (kCMMetadataDataType_QuickTimeMetadataSMPTE2094_50, "SMPTE ST 2094-50 HDR metadata", kCMMetadataBaseDataType_RawData),
        ]
        for (t, d, c) in derived { types[t as String] = (d, [c as String]) }
    }

    /// The base types a type conforms to, through the types it conforms to.
    func bases(_ type: String, _ seen: Set<String> = []) -> Set<String> {
        guard let entry = types[type], !seen.contains(type) else { return [] }
        if entry.conformsTo.isEmpty { return [type] }
        return entry.conformsTo.reduce(into: Set<String>()) { $0.formUnion(bases($1, seen.union([type]))) }
    }

    func conforms(_ type: String, to other: String, _ seen: Set<String> = []) -> Bool {
        if type == other { return types[type] != nil }
        guard let entry = types[type], !seen.contains(type) else { return false }
        return entry.conformsTo.contains { conforms($0, to: other, seen.union([type])) }
    }
}

public func CMMetadataDataTypeRegistryRegisterDataType(_ dataType: CFString, description: CFString, conformingDataTypes: CFArray) -> OSStatus {
    let r = _DataTypeRegistry.shared
    guard !dataType.isEmpty else { return kCMMetadataDataTypeRegistryError_BadDataTypeIdentifier }
    let conforming = conformingDataTypes.compactMap { ($0 as? String) ?? ($0 as? NSString).map { String(describing: $0) } }
    return r.lock.withLock {
        if let existing = r.types[dataType] {
            return existing.description == description && existing.conformsTo == conforming
                ? _noErr : kCMMetadataDataTypeRegistryError_DataTypeAlreadyRegistered
        }
        guard !conforming.isEmpty, conforming.allSatisfy({ r.types[$0] != nil }) else {
            return kCMMetadataDataTypeRegistryError_RequiresConformingBaseType
        }
        guard conforming.reduce(into: Set<String>(), { $0.formUnion(r.bases($1)) }).count == 1 else {
            return kCMMetadataDataTypeRegistryError_MultipleConformingBaseTypes
        }
        r.types[dataType] = (description, conforming)
        return _noErr
    }
}

public func CMMetadataDataTypeRegistryDataTypeIsRegistered(_ dataType: CFString) -> Bool {
    let r = _DataTypeRegistry.shared
    return r.lock.withLock { r.types[dataType] != nil }
}

public func CMMetadataDataTypeRegistryGetDataTypeDescription(_ dataType: CFString) -> CFString {
    let r = _DataTypeRegistry.shared
    return r.lock.withLock { r.types[dataType]?.description ?? "" }
}

/// The types a type conforms to directly; none for a base type.
public func CMMetadataDataTypeRegistryGetConformingDataTypes(_ dataType: CFString) -> CFArray {
    let r = _DataTypeRegistry.shared
    return r.lock.withLock { (r.types[dataType]?.conformsTo ?? []).map { NSString(string: $0) } }
}

public func CMMetadataDataTypeRegistryDataTypeConformsToDataType(_ dataType: CFString, conformsTo conformsToDataType: CFString) -> Bool {
    let r = _DataTypeRegistry.shared
    return r.lock.withLock { r.conforms(dataType, to: conformsToDataType) }
}

public func CMMetadataDataTypeRegistryGetBaseDataTypes() -> CFArray? {
    _DataTypeRegistry.shared.baseTypes.map { NSString(string: $0) }
}

public func CMMetadataDataTypeRegistryDataTypeIsBaseDataType(_ dataType: CFString) -> Bool {
    _DataTypeRegistry.shared.baseTypes.contains(dataType)
}

/// The base type a type conforms to, or an empty string for a type that isn't registered.
public func CMMetadataDataTypeRegistryGetBaseDataTypeForConformingDataType(_ dataType: CFString) -> CFString {
    let r = _DataTypeRegistry.shared
    return r.lock.withLock { r.bases(dataType).sorted().first ?? "" }
}

// MARK: - Metadata format descriptions

/// QuickTime's well-known type codes for the base data types; a key's other data types are written as their
/// reverse-DNS names.
private let _wellKnownDataTypes: [String: UInt32] = [
    kCMMetadataBaseDataType_RawData as String: 0,
    kCMMetadataBaseDataType_UTF8 as String: 1,
    kCMMetadataBaseDataType_UTF16 as String: 2,
    kCMMetadataBaseDataType_GIF as String: 12,
    kCMMetadataBaseDataType_JPEG as String: 13,
    kCMMetadataBaseDataType_PNG as String: 14,
    kCMMetadataBaseDataType_Float32 as String: 23,
    kCMMetadataBaseDataType_Float64 as String: 24,
    kCMMetadataBaseDataType_BMP as String: 27,
    kCMMetadataBaseDataType_SInt8 as String: 65,
    kCMMetadataBaseDataType_SInt16 as String: 66,
    kCMMetadataBaseDataType_SInt32 as String: 67,
    kCMMetadataBaseDataType_PointF32 as String: 70,
    kCMMetadataBaseDataType_DimensionsF32 as String: 71,
    kCMMetadataBaseDataType_RectF32 as String: 72,
    kCMMetadataBaseDataType_SInt64 as String: 74,
    kCMMetadataBaseDataType_UInt8 as String: 75,
    kCMMetadataBaseDataType_UInt16 as String: 76,
    kCMMetadataBaseDataType_UInt32 as String: 77,
    kCMMetadataBaseDataType_UInt64 as String: 78,
    kCMMetadataBaseDataType_AffineTransformF64 as String: 79,
]

private let _keyLocalID = kCMMetadataFormatDescriptionKey_LocalID as String
private let _keyTable = kCMFormatDescriptionExtensionKey_MetadataKeyTable as String

/// A data type as a key entry writes it: the well-known code, or the reverse-DNS name.
private func _dataTypeEntry(_ type: String) -> [String: Any] {
    if let code = _wellKnownDataTypes[type] {
        return [kCMMetadataFormatDescriptionKey_DataType as String: Data([UInt8(code >> 24), UInt8(code >> 16 & 0xff),
                                                                           UInt8(code >> 8 & 0xff), UInt8(code & 0xff)]),
                kCMMetadataFormatDescriptionKey_DataTypeNamespace as String: NSNumber(value: 0)]
    }
    return [kCMMetadataFormatDescriptionKey_DataType as String: Data(type.utf8),
            kCMMetadataFormatDescriptionKey_DataTypeNamespace as String: NSNumber(value: 1)]
}

/// The key entry a metadata specification stands for, or nil for a malformed one.
private func _keyEntry(specification: Any) -> [String: Any]? {
    let spec = _stringKeyed(specification as? CFDictionary ?? (specification as? NSDictionary).map(_dictionary) ?? [:])
    guard let identifier = (spec[kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier as String] as? String)
            ?? (spec[kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier as String] as? NSString).map({ String(describing: $0) }),
          let dataType = (spec[kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType as String] as? String)
            ?? (spec[kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType as String] as? NSString).map({ String(describing: $0) }),
          CMMetadataDataTypeRegistryDataTypeIsRegistered(dataType as CFString) else { return nil }
    let parsed = _parseIdentifier(identifier)
    guard case .success(let space) = parsed.keySpace, case .success(let key) = parsed.key else { return nil }
    let namespace = Array(space.utf8)
    guard namespace.count == 4 else { return nil }
    var entry: [String: Any] = [
        kCMMetadataFormatDescriptionKey_Namespace as String: NSNumber(value: namespace.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }),
        kCMMetadataFormatDescriptionKey_Value as String: Data(key),
    ]
    for (k, v) in _dataTypeEntry(dataType) { entry[k] = v }
    if _wellKnownDataTypes[dataType] == nil {
        let conforming = CMMetadataDataTypeRegistryGetConformingDataTypes(dataType as CFString)
            .compactMap { ($0 as? String) ?? ($0 as? NSString).map { String(describing: $0) } }
        if !conforming.isEmpty { entry[kCMMetadataFormatDescriptionKey_ConformingDataTypes as String] = conforming.map(_dataTypeEntry) }
    }
    if let tag = spec[kCMMetadataFormatDescriptionMetadataSpecificationKey_ExtendedLanguageTag as String] {
        entry[kCMMetadataFormatDescriptionKey_LanguageTag as String] = tag
    }
    if let setup = spec[kCMMetadataFormatDescriptionMetadataSpecificationKey_SetupData as String] {
        entry[kCMMetadataFormatDescriptionKey_SetupData as String] = setup
    }
    if let dependency = spec[kCMMetadataFormatDescriptionMetadataSpecificationKey_StructuralDependency as String] {
        entry[kCMMetadataFormatDescriptionKey_StructuralDependency as String] = dependency
    }
    if let text = spec[kCMMetadataFormatDescriptionMetadataSpecificationKey_HumanReadableString as String] {
        entry[kCMMetadataFormatDescriptionKey_HumanReadableString as String] = text
    }
    return entry
}

private func _dictionary(_ d: NSDictionary) -> CFDictionary {
    var out: [AnyHashable: Any] = [:]
    for (k, v) in d { if let k = k as? AnyHashable { out[k] = v } }
    return out
}

extension CMFormatDescription {
    /// The key table: each key entry by local ID.
    var _metadataKeys: [(id: UInt32, entry: [String: Any])] {
        guard let table = _extensions[_keyTable] else { return [] }
        var out: [(UInt32, [String: Any])] = []
        let pairs: [(Any, Any)]
        if let d = table as? NSDictionary { pairs = d.map { ($0.key, $0.value) } } else { pairs = [] }
        for (k, v) in pairs {
            let id: UInt32?
            switch k {
            case let n as NSNumber: id = n.uint32Value
            case let s as NSString: id = UInt32(String(describing: s))
            case let s as String: id = UInt32(s)
            default: id = nil
            }
            guard let id, let entry = v as? NSDictionary else { continue }
            out.append((id, _stringKeyed(_dictionary(entry))))
        }
        return out.sorted { $0.0 < $1.0 }
    }

    /// A boxed metadata description of these key entries, with the other extensions given.
    convenience init(_metadataType type: CMMetadataFormatType, keys: [(UInt32, [String: Any])], extensions: [String: AnyObject] = [:]) {
        var ext: [String: Any] = extensions
        if !keys.isEmpty {
            let table = NSMutableDictionary()
            for (id, entry) in keys {
                var e = entry
                e[_keyLocalID] = NSNumber(value: id)
                table[NSNumber(value: id)] = _plistObject(e)
            }
            ext[_keyTable] = table
        } else {
            ext[_keyTable] = nil
        }
        self.init(mediaType: kCMMediaType_Metadata, mediaSubType: type, extensions: ext.isEmpty ? nil : ext)
    }

    /// The identifiers of its keys, in local ID order.
    public var identifiers: [String] {
        _metadataKeys.compactMap { _, entry in
            guard let namespace = _number(entry[kCMMetadataFormatDescriptionKey_Namespace as String]) else { return nil }
            let value = entry[kCMMetadataFormatDescriptionKey_Value as String]
            let bytes: [UInt8]
            if let d = value as? NSData { bytes = [UInt8](Data(referencing: d)) } else if let d = value as? Data { bytes = [UInt8](d) } else { return nil }
            var space = _fourCCString(UInt32(namespace))
            if space.count != 4 { space = String(decoding: withUnsafeBytes(of: UInt32(namespace).bigEndian) { Array($0) }, as: UTF8.self) }
            var id: CFString?
            guard CMMetadataCreateIdentifierForKeyAndKeySpace(allocator: nil, key: NSData(data: Data(bytes)), keySpace: space,
                                                              identifierOut: &id) == _noErr else { return nil }
            return id
        }
    }

    /// The key entry with a local ID.
    public func keyWithLocalID(_ localKeyID: OSType) -> [String: CFPropertyList]? {
        guard let entry = _metadataKeys.first(where: { $0.id == localKeyID })?.entry else { return nil }
        return entry.mapValues { _plistObject($0) }
    }
}

public func CMMetadataFormatDescriptionCreateWithKeys(allocator: CFAllocator?, metadataType: CMMetadataFormatType, keys: CFArray?,
                                                      formatDescriptionOut: UnsafeMutablePointer<CMMetadataFormatDescription?>) -> OSStatus {
    var entries: [(UInt32, [String: Any])] = []
    for k in keys ?? [] {
        guard let d = (k as? CFDictionary) ?? (k as? NSDictionary).map(_dictionary) else { return kCMFormatDescriptionError_InvalidParameter }
        let entry = _stringKeyed(d)
        // Keys come with their local IDs; one without has nowhere in the table to go.
        guard let id = _number(entry[_keyLocalID]) else { continue }
        entries.append((UInt32(id), entry))
    }
    formatDescriptionOut.pointee = CMFormatDescription(_metadataType: metadataType, keys: entries)
    return _noErr
}

/// A boxed description whose keys are the specifications', numbered from 1.
public func CMMetadataFormatDescriptionCreateWithMetadataSpecifications(
    allocator: CFAllocator?, metadataType: CMMetadataFormatType, metadataSpecifications: CFArray,
    formatDescriptionOut: UnsafeMutablePointer<CMMetadataFormatDescription?>) -> OSStatus {
    guard metadataType == kCMMetadataFormatType_Boxed else { return kCMFormatDescriptionError_InvalidParameter }
    var entries: [(UInt32, [String: Any])] = []
    for spec in metadataSpecifications {
        guard let e = _keyEntry(specification: spec) else { return kCMFormatDescriptionError_InvalidParameter }
        entries.append((UInt32(entries.count + 1), e))
    }
    formatDescriptionOut.pointee = CMFormatDescription(_metadataType: metadataType, keys: entries)
    return _noErr
}

/// The source's keys, then the specifications', numbered after the source's.
public func CMMetadataFormatDescriptionCreateWithMetadataFormatDescriptionAndMetadataSpecifications(
    allocator: CFAllocator?, sourceDescription: CMMetadataFormatDescription, metadataSpecifications: CFArray,
    formatDescriptionOut: UnsafeMutablePointer<CMMetadataFormatDescription?>) -> OSStatus {
    guard sourceDescription._mediaSubType == kCMMetadataFormatType_Boxed else { return kCMFormatDescriptionError_InvalidParameter }
    var entries = sourceDescription._metadataKeys.map { ($0.id, $0.entry) }
    var next = (entries.map(\.0).max() ?? 0) + 1
    for spec in metadataSpecifications {
        guard let e = _keyEntry(specification: spec) else { return kCMFormatDescriptionError_InvalidParameter }
        entries.append((next, e))
        next += 1
    }
    var ext = sourceDescription._extensions
    ext[_keyTable] = nil
    formatDescriptionOut.pointee = CMFormatDescription(_metadataType: kCMMetadataFormatType_Boxed, keys: entries, extensions: ext)
    return _noErr
}

/// The first's keys, then those of the second it hasn't, renumbered after the first's.
public func CMMetadataFormatDescriptionCreateByMergingMetadataFormatDescriptions(
    allocator: CFAllocator?, sourceDescription: CMMetadataFormatDescription, otherSourceDescription: CMMetadataFormatDescription,
    formatDescriptionOut: UnsafeMutablePointer<CMMetadataFormatDescription?>) -> OSStatus {
    guard sourceDescription._mediaSubType == kCMMetadataFormatType_Boxed,
          otherSourceDescription._mediaSubType == kCMMetadataFormatType_Boxed else { return kCMFormatDescriptionError_InvalidParameter }
    func withoutID(_ e: [String: Any]) -> [String: Any] {
        var e = e
        e[_keyLocalID] = nil
        return e
    }
    var entries = sourceDescription._metadataKeys.map { ($0.id, $0.entry) }
    var next = (entries.map(\.0).max() ?? 0) + 1
    for (_, e) in otherSourceDescription._metadataKeys
    where !entries.contains(where: { _plistEqual(withoutID($0.1), withoutID(e)) }) {
        entries.append((next, e))
        next += 1
    }
    var ext = sourceDescription._extensions
    ext[_keyTable] = nil
    formatDescriptionOut.pointee = CMFormatDescription(_metadataType: kCMMetadataFormatType_Boxed, keys: entries, extensions: ext)
    return _noErr
}

public func CMMetadataFormatDescriptionGetIdentifiers(_ desc: CMMetadataFormatDescription) -> CFArray? {
    desc.identifiers.map { NSString(string: $0) }
}

public func CMMetadataFormatDescriptionGetKeyWithLocalID(_ desc: CMMetadataFormatDescription, localKeyID: OSType) -> CFDictionary? {
    desc.keyWithLocalID(localKeyID)
}
