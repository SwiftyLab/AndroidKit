import UIKit

// This file imports only UIKit: the Security names below must come through UIKit's re-export, as they do on iOS. It
// doesn't import Testing (see SecurityExportTests.swift), and it doesn't touch the keychain, which SecurityTests owns.

/// The size of a keychain query and the status of a random-bytes call, written with Security's names.
func securityNamesThroughUIKit() -> (count: Int, status: Int32) {
    let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "example"]
    var bytes = [UInt8](repeating: 0, count: 16)
    let status: OSStatus = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
    return ((query as CFDictionary).count, status)
}
