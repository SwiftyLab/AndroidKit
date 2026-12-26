// The basic names Core Media's API is written in: result codes, four-character codes, counts and the small value
// types (sample timings, video dimensions, time mappings). Android's Foundation keeps CoreFoundation private, so
// the CoreFoundation names here alias Swift and Foundation types, as CoreGraphics' and Security's do.
import Foundation

/// A result code: zero for success, negative for errors (see the `kCM…Error` constants).
public typealias OSStatus = Int32
/// Four characters packed into 32 bits, big-endian: `'avc1'` is `0x61766331`.
public typealias FourCharCode = UInt32
public typealias OSType = FourCharCode
/// A number for each kind of Core Media object (see `CMSampleBufferGetTypeID()` and the others).
public typealias CFTypeID = UInt
/// A property-list value: a string, number, data, date, array or dictionary of them.
public typealias CFPropertyList = CFTypeRef
public typealias CFAbsoluteTime = Double
public typealias CFData = NSData

// `CFComparisonResult`, `DarwinBoolean` and `noErr` are CoreGraphics', which this module re-exports.

public typealias CMItemCount = CFIndex
public typealias CMItemIndex = CFIndex
public typealias CMPersistentTrackID = Int32
public typealias CMBaseClassVersion = UInt
public typealias CMStructVersion = UInt

public typealias CMMediaType = FourCharCode
public typealias CMVideoCodecType = FourCharCode
public typealias CMAudioCodecType = FourCharCode
public typealias CMPixelFormatType = FourCharCode
public typealias CMMuxedStreamType = FourCharCode
public typealias CMClosedCaptionFormatType = FourCharCode
public typealias CMTextFormatType = FourCharCode
public typealias CMSubtitleFormatType = FourCharCode
public typealias CMTimeCodeFormatType = FourCharCode
public typealias CMMetadataFormatType = FourCharCode
public typealias CMTaggedBufferGroupFormatType = FourCharCode
public typealias CMTextDisplayFlags = UInt32
public typealias CMTextJustificationValue = Int8
public typealias CMAudioFormatDescriptionMask = UInt32
public typealias CMBlockBufferFlags = UInt32
public typealias CMBufferQueueTriggerCondition = Int32
public typealias CMAttachmentMode = UInt32

/// A video's width and height in pixels.
public struct CMVideoDimensions: Hashable, Sendable {
    public var width: Int32
    public var height: Int32
    public init() {
        width = 0
        height = 0
    }
    public init(width: Int32, height: Int32) {
        self.width = width
        self.height = height
    }
}

/// When a sample is decoded and shown, and for how long.
public struct CMSampleTimingInfo: Sendable, Equatable {
    public var duration: CMTime
    public var presentationTimeStamp: CMTime
    public var decodeTimeStamp: CMTime

    public init() {
        duration = .invalid
        presentationTimeStamp = .invalid
        decodeTimeStamp = .invalid
    }

    public init(duration: CMTime, presentationTimeStamp: CMTime, decodeTimeStamp: CMTime) {
        self.duration = duration
        self.presentationTimeStamp = presentationTimeStamp
        self.decodeTimeStamp = decodeTimeStamp
    }

    /// All three times invalid.
    public static let invalid = CMSampleTimingInfo()

    public static func == (lhs: CMSampleTimingInfo, rhs: CMSampleTimingInfo) -> Bool {
        lhs.duration == rhs.duration && lhs.decodeTimeStamp == rhs.decodeTimeStamp
            && lhs.presentationTimeStamp == rhs.presentationTimeStamp
    }

    public static func != (lhs: CMSampleTimingInfo, rhs: CMSampleTimingInfo) -> Bool { !(lhs == rhs) }
}

public let kCMTimingInfoInvalid = CMSampleTimingInfo.invalid

/// A range of a source timeline and the range of the target timeline it plays in. An empty edit has an invalid
/// source.
public struct CMTimeMapping: Sendable {
    public var source: CMTimeRange
    public var target: CMTimeRange

    public init() {
        source = .invalid
        target = .invalid
    }

    public init(source: CMTimeRange, target: CMTimeRange) {
        self.source = source
        self.target = target
    }

    public static let invalid = CMTimeMapping()
}

public let kCMTimeMappingInvalid = CMTimeMapping.invalid

/// How a stereo frame's two views are packed into one image.
public enum CMPackingType: UInt64, Hashable, Sendable {
    case none = 0x6e6f6e65 // 'none'
    case sideBySide = 0x73696465 // 'side'
    case overUnder = 0x6f766572 // 'over'
}

/// How a frame maps onto the viewer's field of view.
public enum CMProjectionType: UInt64, Hashable, Sendable {
    case rectangular = 0x72656374 // 'rect'
    case equirectangular = 0x65717569 // 'equi'
    case halfEquirectangular = 0x68657175 // 'hequ'
    case fisheye = 0x66697368 // 'fish'
    case parametricImmersive = 0x7072696d // 'prim'
}

/// Which eyes a stereo frame has views for.
public struct CMStereoViewComponents: OptionSet, Hashable, Sendable {
    public var rawValue: UInt64
    public init(rawValue: UInt64) { self.rawValue = rawValue }
    public init() { rawValue = 0 }
}

/// How to read a stereo frame's views.
public struct CMStereoViewInterpretationOptions: OptionSet, Hashable, Sendable {
    public var rawValue: UInt64
    public init(rawValue: UInt64) { self.rawValue = rawValue }
    public init() { rawValue = 0 }
}

/// The flavours of the QuickTime and ISO sample descriptions a format description converts to and from.
public struct CMImageDescriptionFlavor: RawRepresentable, Hashable, Sendable {
    public var rawValue: CFString
    public init(rawValue: CFString) { self.rawValue = rawValue }
    public init(_ rawValue: CFString) { self.rawValue = rawValue }
}

public struct CMSoundDescriptionFlavor: RawRepresentable, Hashable, Sendable {
    public var rawValue: CFString
    public init(rawValue: CFString) { self.rawValue = rawValue }
    public init(_ rawValue: CFString) { self.rawValue = rawValue }
}

public struct CMClosedCaptionDescriptionFlavor: RawRepresentable, Hashable, Sendable {
    public var rawValue: CFString
    public init(rawValue: CFString) { self.rawValue = rawValue }
    public init(_ rawValue: CFString) { self.rawValue = rawValue }
}

public struct CMMetadataDescriptionFlavor: RawRepresentable, Hashable, Sendable {
    public var rawValue: CFString
    public init(rawValue: CFString) { self.rawValue = rawValue }
    public init(_ rawValue: CFString) { self.rawValue = rawValue }
}

public struct CMTextDescriptionFlavor: RawRepresentable, Hashable, Sendable {
    public var rawValue: CFString
    public init(rawValue: CFString) { self.rawValue = rawValue }
    public init(_ rawValue: CFString) { self.rawValue = rawValue }
}

public struct CMTimeCodeDescriptionFlavor: RawRepresentable, Hashable, Sendable {
    public var rawValue: CFString
    public init(rawValue: CFString) { self.rawValue = rawValue }
    public init(_ rawValue: CFString) { self.rawValue = rawValue }
}

// MARK: - Helpers

/// The four characters of a code, or its number when they aren't all printable.
func _fourCCString(_ code: UInt32) -> String {
    let bytes = [UInt8(code >> 24), UInt8((code >> 16) & 0xff), UInt8((code >> 8) & 0xff), UInt8(code & 0xff)]
    if bytes.allSatisfy({ $0 >= 0x20 && $0 < 0x7f }) { return String(decoding: bytes, as: UTF8.self) }
    return String(code)
}

/// The code of up to four characters, padded with spaces.
func _fourCC(_ string: String) -> UInt32 {
    var bytes = Array(string.utf8.prefix(4))
    while bytes.count < 4 { bytes.append(0x20) }
    return bytes.reduce(0) { $0 << 8 | UInt32($1) }
}

/// The NSError iOS throws for a result code.
func _error(_ status: OSStatus) -> NSError { NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }

/// Success.
let _noErr: OSStatus = noErr

/// Throws the result code's error unless it's success.
func _check(_ status: OSStatus) throws {
    if status != _noErr { throw _error(status) }
}

/// A property-list value as Foundation objects, so values compare and hash alike whatever Swift type they came
/// in as: strings as `NSString`, numbers and booleans as `NSNumber`, and so on, recursively.
func _plistObject(_ value: Any) -> AnyObject {
    switch value {
    case let v as NSString: return v
    case let v as NSNumber: return v
    case let v as NSData: return v
    case let v as NSDate: return v
    case let v as String: return NSString(string: v)
    case let v as Bool: return NSNumber(value: v)
    case let v as Int: return NSNumber(value: v)
    case let v as Int8: return NSNumber(value: v)
    case let v as Int16: return NSNumber(value: v)
    case let v as Int32: return NSNumber(value: v)
    case let v as Int64: return NSNumber(value: v)
    case let v as UInt: return NSNumber(value: v)
    case let v as UInt8: return NSNumber(value: v)
    case let v as UInt16: return NSNumber(value: v)
    case let v as UInt32: return NSNumber(value: v)
    case let v as UInt64: return NSNumber(value: v)
    case let v as Float: return NSNumber(value: v)
    case let v as Double: return NSNumber(value: v)
    case let v as CGFloat: return NSNumber(value: Double(v))
    case let v as Data: return NSData(data: v)
    case let v as Date: return NSDate(timeIntervalSinceReferenceDate: v.timeIntervalSinceReferenceDate)
    case let v as [Any]: return NSArray(array: v.map(_plistObject))
    case let v as NSArray: return NSArray(array: v.map(_plistObject))
    case let v as [AnyHashable: Any]:
        let d = NSMutableDictionary()
        for (k, e) in v { d[_plistKey(k.base)] = _plistObject(e) }
        return d
    case let v as NSDictionary:
        let d = NSMutableDictionary()
        for (k, e) in v { d[_plistKey(k)] = _plistObject(e) }
        return d
    default: return value as AnyObject
    }
}

/// A dictionary key as a Foundation object.
private func _plistKey(_ key: Any) -> AnyHashable {
    (_plistObject(key) as? NSObject).map(AnyHashable.init) ?? AnyHashable(String(describing: key))
}

/// Whether two property-list values are equal.
func _plistEqual(_ a: Any?, _ b: Any?) -> Bool {
    switch (a, b) {
    case (nil, nil): return true
    case let (a?, b?): return (_plistObject(a) as? NSObject)?.isEqual(_plistObject(b)) ?? false
    default: return false
    }
}

/// A dictionary with string keys, from one a caller passed as `CFDictionary`.
func _stringKeyed(_ dictionary: CFDictionary?) -> [String: Any] {
    var out: [String: Any] = [:]
    for (k, v) in dictionary ?? [:] {
        if let s = k.base as? String { out[s] = v } else if let s = k.base as? NSString { out[String(describing: s)] = v }
    }
    return out
}
