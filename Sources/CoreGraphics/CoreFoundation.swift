import Foundation

// More of the CoreFoundation names that iOS's CoreGraphics (and so UIKit and CoreText) brings along. Android's
// Foundation keeps its CoreFoundation private, so these are Swift and Foundation types, like the aliases in
// Path.swift. `CFIndex` matches UIKitFoundationShims' and Security's alias, so files that import several of
// these modules see one type.

public typealias CFIndex = Int
public typealias CFNumber = NSNumber
public typealias CFAttributedString = NSAttributedString
public typealias CFMutableAttributedString = NSMutableAttributedString
// Core Text's signatures take these. The class ones are Foundation's toll-free counterparts, so `url as CFURL` and
// `characterSet as CharacterSet` work as on iOS; they match Security's aliases.
public typealias CFData = NSData
public typealias CFError = NSError
public typealias CFURL = NSURL
public typealias CFSet = NSSet
public typealias CFCharacterSet = NSCharacterSet
public typealias CFBundle = Bundle
public typealias CFTypeID = UInt
public typealias CFOptionFlags = UInt
public typealias CFStringEncoding = UInt32

// The MacTypes integers that come with CoreFoundation on iOS.
public typealias FourCharCode = UInt32
public typealias OSType = FourCharCode
/// A 16.16 fixed-point number.
public typealias Fixed = Int32
public typealias UniChar = UInt16
public typealias UniCharCount = UInt
/// A result code: zero for success, negative for errors.
public typealias OSStatus = Int32

/// Success, as an `OSStatus`. Security and Core Media re-export it, so a file that imports several of them sees one.
public let noErr: OSStatus = 0

/// A C boolean an out-parameter or a callback can hold: `boolValue` reads it. It's declared here, below Security and
/// Core Media, so the modules share one type.
@frozen public struct DarwinBoolean: ExpressibleByBooleanLiteral, Hashable, Sendable, CustomStringConvertible {
    private var value: UInt8

    public init(_ value: Bool) { self.value = value ? 1 : 0 }
    public init(booleanLiteral value: Bool) { self.init(value) }

    public var boolValue: Bool { value != 0 }
    public var description: String { boolValue.description }

    public static func == (lhs: DarwinBoolean, rhs: DarwinBoolean) -> Bool { lhs.boolValue == rhs.boolValue }
    public func hash(into hasher: inout Hasher) { hasher.combine(boolValue) }
}

extension Bool {
    public init(_ value: DarwinBoolean) { self = value.boolValue }
}

/// The order of two values, as CoreFoundation's comparison callbacks return it.
public enum CFComparisonResult: CFIndex, Sendable {
    case compareLessThan = -1
    case compareEqualTo = 0
    case compareGreaterThan = 1
}

/// A span of a string or an array: where it starts and how many elements it has.
public struct CFRange: Hashable, Sendable {
    public var location: CFIndex
    public var length: CFIndex

    public init() {
        location = 0
        length = 0
    }

    public init(location: CFIndex, length: CFIndex) {
        self.location = location
        self.length = length
    }
}

/// A range from its start and length.
@discardableResult
public func CFRangeMake(_ loc: CFIndex, _ len: CFIndex) -> CFRange { CFRange(location: loc, length: len) }

/// Who allocates CoreFoundation objects' memory. Swift manages it here, so there's only the default allocator.
public final class CFAllocator: Sendable {
    init() {}
}

/// The default allocator. Pass it wherever an allocator is asked for.
public let kCFAllocatorDefault: CFAllocator! = CFAllocator()
/// The same as the default allocator here.
public let kCFAllocatorSystemDefault: CFAllocator! = kCFAllocatorDefault

/// `string` with its percent escapes decoded, except those of the characters in `charactersToLeaveEscaped`, or nil
/// when an escape isn't valid UTF-8. Nil for `charactersToLeaveEscaped` decodes nothing, as on iOS.
@discardableResult
public func CFURLCreateStringByReplacingPercentEscapes(_ allocator: CFAllocator!, _ originalString: CFString!,
                                                       _ charactersToLeaveEscaped: CFString!) -> CFString! {
    guard let originalString else { return nil }
    guard let keep = charactersToLeaveEscaped else { return originalString }
    let kept = Set(keep.unicodeScalars)
    var bytes: [UInt8] = []
    var out = ""
    func flush() -> Bool {
        guard !bytes.isEmpty else { return true }
        guard let decoded = String(validating: bytes, as: UTF8.self) else { return false }
        out += decoded
        bytes.removeAll()
        return true
    }
    let utf8 = Array(originalString.utf8)
    var i = 0
    while i < utf8.count {
        if utf8[i] == UInt8(ascii: "%"), i + 2 < utf8.count, _isHexDigit(utf8[i + 1]), _isHexDigit(utf8[i + 2]),
           let byte = UInt8(String(decoding: utf8[(i + 1)...(i + 2)], as: UTF8.self), radix: 16) {
            // An escaped ASCII character that's to stay escaped is copied as it is.
            if byte < 0x80, kept.contains(Unicode.Scalar(byte)) {
                guard flush() else { return nil }
                out += String(decoding: utf8[i...(i + 2)], as: UTF8.self)
            } else {
                bytes.append(byte)
            }
            i += 3
        } else {
            guard flush() else { return nil }
            var j = i
            while j < utf8.count, utf8[j] != UInt8(ascii: "%") { j += 1 }
            if j == i { j += 1 }
            out += String(decoding: utf8[i..<j], as: UTF8.self)
            i = j
        }
    }
    guard flush() else { return nil }
    return out
}

/// The same, for `NSString` arguments.
@_disfavoredOverload
@discardableResult
public func CFURLCreateStringByReplacingPercentEscapes(_ allocator: CFAllocator!, _ originalString: NSString!,
                                                       _ charactersToLeaveEscaped: NSString!) -> CFString! {
    CFURLCreateStringByReplacingPercentEscapes(allocator, originalString.map { $0 as String },
                                               charactersToLeaveEscaped.map { $0 as String })
}

/// The same, for a string and `NSString` escapes to keep (`"" as NSString`).
@_disfavoredOverload
@discardableResult
public func CFURLCreateStringByReplacingPercentEscapes(_ allocator: CFAllocator!, _ originalString: CFString!,
                                                       _ charactersToLeaveEscaped: NSString!) -> CFString! {
    CFURLCreateStringByReplacingPercentEscapes(allocator, originalString, charactersToLeaveEscaped.map { $0 as String })
}

// The standard Info.plist keys, for `Bundle.infoDictionary` and `object(forInfoDictionaryKey:)`.

public let kCFBundleVersionKey: CFString = "CFBundleVersion"
public let kCFBundleIdentifierKey: CFString = "CFBundleIdentifier"
public let kCFBundleNameKey: CFString = "CFBundleName"
public let kCFBundleExecutableKey: CFString = "CFBundleExecutable"
public let kCFBundleInfoDictionaryVersionKey: CFString = "CFBundleInfoDictionaryVersion"
public let kCFBundleDevelopmentRegionKey: CFString = "CFBundleDevelopmentRegion"
public let kCFBundleLocalizationsKey: CFString = "CFBundleLocalizations"

/// Whether `byte` is an ASCII hex digit (`UInt8(_:radix:)` alone would also take a sign).
private func _isHexDigit(_ byte: UInt8) -> Bool {
    switch byte {
    case UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "a")...UInt8(ascii: "f"), UInt8(ascii: "A")...UInt8(ascii: "F"): true
    default: false
    }
}
