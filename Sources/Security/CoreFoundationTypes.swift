import Foundation
import Dispatch
// `CFAllocator` and `kCFAllocatorDefault` are CoreGraphics' (UIKit brings them on iOS, and so does Security): a file
// that imports both modules sees one of each.
@_exported import class CoreGraphics.CFAllocator
@_exported import var CoreGraphics.kCFAllocatorDefault
// So are `noErr` and `DarwinBoolean`, which Core Media's API also uses.
@_exported import var CoreGraphics.noErr
@_exported import struct CoreGraphics.DarwinBoolean

// The CoreFoundation names that Security's API is written in. Android's Foundation has no public CoreFoundation, so
// these alias Swift and Foundation types. The first four match CoreGraphics' aliases exactly, so a file that imports
// both modules sees one type for each name.

/// A string key or value. Attribute keys (`kSecAttrService` and the others) are this type, so they work as
/// `[CFString: AnyObject]` keys and with `as String`.
public typealias CFString = String
public typealias CFArray = [Any]
/// The dictionary type the SecItem calls take: write the query as a dictionary literal and add `as CFDictionary`.
public typealias CFDictionary = [AnyHashable: Any]
public typealias CFTypeRef = AnyObject
public typealias CFData = NSData
public typealias CFBoolean = NSNumber
public typealias CFIndex = Int
/// A point in time, as an object: `as Date` reads it, `as CFDate` (or `as NSDate`) makes one.
public typealias CFDate = NSDate
/// An error object. `takeRetainedValue()` of an `Unmanaged<CFError>` out-parameter gives it, and `as Error` makes it
/// a Swift error.
public typealias CFError = NSError
/// A CoreFoundation type's number, from the `Get...TypeID()` functions.
public typealias CFTypeID = UInt
public typealias CFOptionFlags = UInt
/// Seconds since 1 January 2001 (`Date.timeIntervalSinceReferenceDate`).
public typealias CFAbsoluteTime = Double
public typealias CFTimeInterval = Double
/// The queue type C APIs take: `DispatchQueue`.
public typealias dispatch_queue_t = DispatchQueue
/// The data type C APIs take and return: `DispatchData`.
public typealias dispatch_data_t = DispatchData

/// True, as an object, so it fits `[CFString: AnyObject]` and `[String: AnyObject]` queries.
public let kCFBooleanTrue: CFBoolean! = NSNumber(value: true)
/// False, as an object.
public let kCFBooleanFalse: CFBoolean! = NSNumber(value: false)

/// A result code: zero for success, negative for errors. See the `errSec` constants.
public typealias OSStatus = Int32


/// Whether the SDK's Security types are unified (they are, as on iOS).
public var SECURITY_TYPE_UNIFICATION: Int32 { 1 }
/// The iOS flavor of Security's API: 1, as on iOS.
public var SEC_OS_IPHONE: Int32 { 1 }
/// The macOS flavor: 0, as on iOS.
public var SEC_OS_OSX: Int32 { 0 }
/// Whether macOS-only API is declared: false, as on iOS.
public var SEC_OS_OSX_INCLUDES: Bool { false }

// `NSOSStatusErrorDomain`, for `NSError(domain: NSOSStatusErrorDomain, code: Int(status))`, comes from Foundation.

/// Type numbers for the `Get...TypeID()` functions: AndroidKit's own, the same in every process.
enum SecTypeID {
    static let certificate: CFTypeID = 0x5EC0_0001
    static let identity: CFTypeID = 0x5EC0_0002
    static let key: CFTypeID = 0x5EC0_0003
    static let policy: CFTypeID = 0x5EC0_0004
    static let trust: CFTypeID = 0x5EC0_0005
    static let accessControl: CFTypeID = 0x5EC0_0006
}

/// An `NSOSStatusErrorDomain` error with a description, as the `CFError` out-parameters return.
func secError(_ status: OSStatus, _ description: String) -> NSError {
    NSError(domain: NSOSStatusErrorDomain, code: Int(status), userInfo: [NSLocalizedDescriptionKey: description])
}

/// Sets an `Unmanaged<CFError>` out-parameter, if there is one.
func setError(_ pointer: UnsafeMutablePointer<Unmanaged<CFError>?>?, _ status: OSStatus, _ description: String) {
    pointer?.pointee = Unmanaged.passRetained(secError(status, description))
}

/// A `CFTypeRef`, `CFArray` or Swift array argument as an array of elements (one element when it's a single object).
func elements(of value: Any?) -> [Any] {
    guard let value else { return [] }
    if let array = value as? [Any] { return array }
    if let array = value as? NSArray { return array.map { $0 } }
    return [value]
}
