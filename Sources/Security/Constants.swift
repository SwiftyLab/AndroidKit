import Foundation

// The keys and values of SecItem dictionaries, with the same string values as on iOS (so a query printed or saved on
// one platform reads the same on the other).
//
// Keys are `CFString`, which is `String` here, so they work as `[CFString: AnyObject]` and `[String: Any]` keys. Values
// that go into a dictionary (item classes, accessibility levels, match limits) are `NSString`, so they work as
// `AnyObject` values without a cast: Swift on Android doesn't convert a `String` to `AnyObject` implicitly.

/// A value constant: an `NSString` that fits `AnyObject` dictionary values. `as String` turns it into a string.
func secValue(_ string: String) -> NSString { NSString(string: string) }

// MARK: Item classes

/// The key for an item's class. Every SecItem call needs it.
public let kSecClass: CFString = "class"
/// Passwords and other secrets for a service and account. Stored and matched in full.
public let kSecClassGenericPassword: NSString = secValue("genp")
/// Passwords for a server, protocol, port and path. Stored and matched in full.
public let kSecClassInternetPassword: NSString = secValue("inet")
/// Certificates, added with `kSecValueRef` (a `SecCertificate`) or `kSecValueData` (DER).
public let kSecClassCertificate: NSString = secValue("cert")
/// Cryptographic keys, added with `kSecValueRef` (a `SecKey`); secure-hardware keys stay in the Android Keystore.
public let kSecClassKey: NSString = secValue("keys")
/// Certificates with their private keys: a stored certificate paired with the stored private key it matches.
public let kSecClassIdentity: NSString = secValue("idnt")

// MARK: Attributes

/// When the item may be read: one of the `kSecAttrAccessible` values. Stored and matched; see
/// docs/frameworks/security.md for what each level means on Android.
public let kSecAttrAccessible: CFString = "pdmn"
/// The access group an item belongs to. Stored and returned, but not matched and not part of an item's identity:
/// an Android app's items are its own, so every group is the same group.
public let kSecAttrAccessGroup: CFString = "agrp"
/// Whether the item syncs to the user's other devices. Accepted and ignored: nothing syncs.
public let kSecAttrSynchronizable: CFString = "sync"
/// When the item was added (a `Date`), set by `SecItemAdd`.
public let kSecAttrCreationDate: CFString = "cdat"
/// When the item last changed (a `Date`), set by `SecItemAdd` and `SecItemUpdate`.
public let kSecAttrModificationDate: CFString = "mdat"
public let kSecAttrDescription: CFString = "desc"
public let kSecAttrComment: CFString = "icmt"
/// A four-character code as a number.
public let kSecAttrCreator: CFString = "crtr"
/// A four-character code as a number.
public let kSecAttrType: CFString = "type"
public let kSecAttrLabel: CFString = "labl"
public let kSecAttrIsInvisible: CFString = "invi"
public let kSecAttrIsNegative: CFString = "nega"
/// The account name: a string or data. With the service, it identifies a generic password.
public let kSecAttrAccount: CFString = "acct"
/// The service name: a string or data. With the account, it identifies a generic password.
public let kSecAttrService: CFString = "svce"
/// Data of the caller's own.
public let kSecAttrGeneric: CFString = "gena"
public let kSecAttrSecurityDomain: CFString = "sdmn"
public let kSecAttrServer: CFString = "srvr"
/// One of the `kSecAttrProtocol` values.
public let kSecAttrProtocol: CFString = "ptcl"
/// One of the `kSecAttrAuthenticationType` values.
public let kSecAttrAuthenticationType: CFString = "atyp"
/// A port number.
public let kSecAttrPort: CFString = "port"
public let kSecAttrPath: CFString = "path"

// MARK: Accessibility levels

/// Readable while the device is unlocked. The default for new items.
public let kSecAttrAccessibleWhenUnlocked: NSString = secValue("ak")
/// Readable after the first unlock since the device started.
public let kSecAttrAccessibleAfterFirstUnlock: NSString = secValue("ck")
/// Always readable. Deprecated on iOS.
public let kSecAttrAccessibleAlways: NSString = secValue("dk")
/// Readable while unlocked, only on a device with a passcode, never moved to another device.
public let kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly: NSString = secValue("akpu")
/// Readable while unlocked, never moved to another device.
public let kSecAttrAccessibleWhenUnlockedThisDeviceOnly: NSString = secValue("aku")
/// Readable after the first unlock, never moved to another device.
public let kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly: NSString = secValue("cku")
/// Always readable, never moved to another device. Deprecated on iOS.
public let kSecAttrAccessibleAlwaysThisDeviceOnly: NSString = secValue("dku")

// MARK: Synchronization

/// As a `kSecAttrSynchronizable` value in a search: items that sync and items that don't. Nothing syncs here, so
/// every item matches.
public let kSecAttrSynchronizableAny: NSString = secValue("syna")

// MARK: Internet password protocols and authentication types

public let kSecAttrProtocolFTP: NSString = secValue("ftp ")
public let kSecAttrProtocolHTTP: NSString = secValue("http")
public let kSecAttrProtocolHTTPS: NSString = secValue("htps")
public let kSecAttrProtocolSSH: NSString = secValue("ssh ")
public let kSecAttrProtocolIMAP: NSString = secValue("imap")
public let kSecAttrProtocolSMTP: NSString = secValue("smtp")
public let kSecAttrAuthenticationTypeDefault: NSString = secValue("dflt")
public let kSecAttrAuthenticationTypeHTMLForm: NSString = secValue("form")
public let kSecAttrAuthenticationTypeHTTPBasic: NSString = secValue("http")
public let kSecAttrAuthenticationTypeHTTPDigest: NSString = secValue("httd")

// MARK: Search

/// How many items a search returns: `kSecMatchLimitOne` (the default), `kSecMatchLimitAll` or a number.
public let kSecMatchLimit: CFString = "m_Limit"
public let kSecMatchLimitOne: NSString = secValue("m_LimitOne")
public let kSecMatchLimitAll: NSString = secValue("m_LimitAll")
/// Accepted and ignored: matching is always case-sensitive.
public let kSecMatchCaseInsensitive: CFString = "m_CaseInsensitive"

// MARK: Results

/// Return each item's data (`Data`).
public let kSecReturnData: CFString = "r_Data"
/// Return each item's attributes (`[String: Any]`).
public let kSecReturnAttributes: CFString = "r_Attributes"
/// Return item references (`SecCertificate`, `SecKey` or `SecIdentity`). Passwords have none.
public let kSecReturnRef: CFString = "r_Ref"
/// Return a persistent reference (`Data`) that `kSecValuePersistentRef` finds the item by later.
public let kSecReturnPersistentRef: CFString = "r_PersistentRef"

// MARK: Values

/// The item's secret (`Data`), encrypted at rest.
public let kSecValueData: CFString = "v_Data"
/// An item reference: a `SecCertificate`, `SecKey` or `SecIdentity` to add, or to search and delete by.
public let kSecValueRef: CFString = "v_Ref"
/// A persistent reference from `kSecReturnPersistentRef`, to find that item.
public let kSecValuePersistentRef: CFString = "v_PersistentRef"

// MARK: Options

/// Accepted and ignored: there's one keychain.
public let kSecUseDataProtectionKeychain: CFString = "nleg"
/// Accepted and ignored: nothing asks the user.
public let kSecUseAuthenticationUI: CFString = "u_AuthUI"
/// Accepted and ignored.
public let kSecUseOperationPrompt: CFString = "u_OpPrompt"
