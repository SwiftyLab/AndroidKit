import Foundation

// The keychain item calls. Each takes its dictionary as `CFDictionary`, so iOS's call shapes compile:
//
//     let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "svc"]
//     var result: CFTypeRef?
//     let status = SecItemCopyMatching(query as CFDictionary, &result)
//
// `[CFString: AnyObject]` dictionaries work the same way. Generic and internet passwords are stored; see
// docs/frameworks/security.md for how items are kept on Android and what differs from iOS.

/// Adds an item. `attributes` needs `kSecClass`, and usually `kSecValueData` and the attributes that identify the
/// item. Returns `errSecDuplicateItem` if an item with the same identity is already stored. When `result` isn't nil,
/// it's set to what the `kSecReturn` keys in `attributes` ask for, or to nil.
public func SecItemAdd(_ attributes: CFDictionary, _ result: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus {
    KeychainDatabase.shared.add(attributes, result)
}

/// Finds the items that match `query` (its class and every attribute in it) and sets `result` to what the
/// `kSecReturn` keys ask for: one value for `kSecMatchLimitOne` (the default), otherwise an array. A value is `Data`
/// when only `kSecReturnData` is set, otherwise a `[String: Any]` dictionary. Returns `errSecItemNotFound` if
/// nothing matches.
public func SecItemCopyMatching(_ query: CFDictionary, _ result: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus {
    KeychainDatabase.shared.copyMatching(query, result)
}

/// Changes every item that matches `query`: sets the attributes and data in `attributesToUpdate`, which can't contain
/// `kSecClass`. Returns `errSecItemNotFound` if nothing matches, and `errSecDuplicateItem`, changing nothing, if
/// the change would give two items the same identity.
public func SecItemUpdate(_ query: CFDictionary, _ attributesToUpdate: CFDictionary) -> OSStatus {
    KeychainDatabase.shared.update(query, attributesToUpdate)
}

/// Deletes every item that matches `query`. Returns `errSecItemNotFound` if nothing matches.
public func SecItemDelete(_ query: CFDictionary) -> OSStatus {
    KeychainDatabase.shared.delete(query)
}

// MARK: Random bytes

/// A source of random bytes. There's only the default, `kSecRandomDefault`.
public final class SecRandom: Sendable {}
public typealias SecRandomRef = SecRandom

/// The system's secure random generator.
public let kSecRandomDefault: SecRandomRef = SecRandom()

/// Fills `bytes` with `count` cryptographically secure random bytes (the system's generator: `getrandom` on Android
/// and Linux). Returns `errSecSuccess`.
public func SecRandomCopyBytes(_ rnd: SecRandomRef?, _ count: Int, _ bytes: UnsafeMutableRawPointer) -> Int32 {
    guard count > 0 else { return errSecSuccess }
    var generator = SystemRandomNumberGenerator()
    var offset = 0
    while offset < count {
        var word = generator.next()
        let chunk = min(8, count - offset)
        withUnsafeBytes(of: &word) { source in
            (bytes + offset).copyMemory(from: source.baseAddress!, byteCount: chunk)
        }
        offset += chunk
    }
    return errSecSuccess
}
