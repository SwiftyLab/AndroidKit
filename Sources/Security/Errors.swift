import Foundation

// The result codes the SecItem calls return, with iOS's numbers.

public let errSecSuccess: OSStatus = 0
/// Not implemented here, e.g. adding a key or certificate.
public let errSecUnimplemented: OSStatus = -4
public let errSecDiskFull: OSStatus = -34
/// Reading or writing the keychain's file failed.
public let errSecIO: OSStatus = -36
public let errSecOpWr: OSStatus = -49
/// A parameter was missing or had the wrong type, e.g. a query without `kSecClass`.
public let errSecParam: OSStatus = -50
public let errSecWrPerm: OSStatus = -61
public let errSecAllocate: OSStatus = -108
public let errSecUserCanceled: OSStatus = -128
public let errSecBadReq: OSStatus = -909
public let errSecInternalComponent: OSStatus = -2070
public let errSecCoreFoundationUnknown: OSStatus = -4960
/// The keychain can't be used now: on Android, before the app's activity exists (no Java VM yet) or when the
/// Keystore refuses.
public let errSecNotAvailable: OSStatus = -25291
public let errSecReadOnly: OSStatus = -25292
public let errSecAuthFailed: OSStatus = -25293
public let errSecNoSuchKeychain: OSStatus = -25294
public let errSecInvalidKeychain: OSStatus = -25295
/// `SecItemAdd` found an item with the same identity (class, and account and service for a generic password).
public let errSecDuplicateItem: OSStatus = -25299
/// No item matched the query.
public let errSecItemNotFound: OSStatus = -25300
public let errSecBufferTooSmall: OSStatus = -25301
public let errSecDataTooLarge: OSStatus = -25302
public let errSecNoSuchAttr: OSStatus = -25303
public let errSecInvalidItemRef: OSStatus = -25304
public let errSecInvalidSearchRef: OSStatus = -25305
public let errSecNoSuchClass: OSStatus = -25306
public let errSecNoDefaultKeychain: OSStatus = -25307
public let errSecInteractionNotAllowed: OSStatus = -25308
public let errSecReadOnlyAttr: OSStatus = -25309
public let errSecInvalidOwnerEdit: OSStatus = -25244
public let errSecDecode: OSStatus = -26275
public let errSecMissingEntitlement: OSStatus = -34018

/// Messages for the codes above, in AndroidKit's own words.
private let messages: [OSStatus: String] = [
    errSecSuccess: "Success.",
    errSecUnimplemented: "Not implemented on this platform.",
    errSecDiskFull: "No space left to save the keychain.",
    errSecIO: "Reading or writing the keychain failed.",
    errSecOpWr: "Already open for writing.",
    errSecParam: "A parameter is missing or has the wrong type.",
    errSecWrPerm: "Not allowed to write.",
    errSecAllocate: "Out of memory.",
    errSecUserCanceled: "Canceled by the user.",
    errSecBadReq: "The request is not valid now.",
    errSecInternalComponent: "Something inside the keychain failed.",
    errSecCoreFoundationUnknown: "Unknown CoreFoundation failure.",
    errSecNotAvailable: "The keychain can't be used now.",
    errSecReadOnly: "Read-only keychain.",
    errSecAuthFailed: "Not authorized.",
    errSecNoSuchKeychain: "No such keychain.",
    errSecInvalidKeychain: "Invalid keychain.",
    errSecDuplicateItem: "An item with this identity is already stored.",
    errSecItemNotFound: "No item matches.",
    errSecBufferTooSmall: "Buffer too small.",
    errSecDataTooLarge: "Data too large.",
    errSecNoSuchAttr: "No such attribute.",
    errSecInvalidItemRef: "Invalid item reference.",
    errSecInvalidSearchRef: "Invalid search reference.",
    errSecNoSuchClass: "No such item class.",
    errSecNoDefaultKeychain: "No default keychain.",
    errSecInteractionNotAllowed: "Can't ask the user now.",
    errSecReadOnlyAttr: "Read-only attribute.",
    errSecInvalidOwnerEdit: "Can't change the owner.",
    errSecDecode: "Can't decode the data.",
    errSecMissingEntitlement: "Missing entitlement.",
]

/// A description of a result code; codes this module doesn't know get a generic one.
public func SecCopyErrorMessageString(_ status: OSStatus, _ reserved: UnsafeMutableRawPointer?) -> CFString? {
    messages[status] ?? "OSStatus \(status)"
}
