import Foundation
import Security
import Testing

// Keys, certificates and identities in the keychain. These are in SecItemTests' serialized suite, as the keychain is
// one per process.
extension SecItemTests {
    private func leafCertificate() throws -> SecCertificate {
        try #require(SecCertificateCreateWithData(nil, TestCertificates.leaf as CFData))
    }

    private func leafKey() throws -> SecKey {
        try #require(SecKeyCreateWithData(TestCertificates.leafKey as CFData, [
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
        ] as CFDictionary, nil))
    }

    @Test func certificatesByReference() throws {
        let certificate = try leafCertificate()
        var added: CFTypeRef?
        let addition: [String: Any] = [
            kSecClass as String: kSecClassCertificate, kSecValueRef as String: certificate,
            kSecReturnPersistentRef as String: true,
        ]
        #expect(SecItemAdd(addition as CFDictionary, &added) == errSecSuccess)
        #expect(added is Data || added is NSData)
        #expect(SecItemAdd(addition as CFDictionary, nil) == errSecDuplicateItem)

        // Found by its label (the subject summary, by default), as a reference.
        var found: CFTypeRef?
        let query: [String: Any] = [
            kSecClass as String: kSecClassCertificate, kSecAttrLabel as String: "www.example.test",
            kSecReturnRef as String: true,
        ]
        #expect(SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess)
        #expect(found as? SecCertificate == certificate)

        var attributes: CFTypeRef?
        let byIssuer: [String: Any] = [
            kSecClass as String: kSecClassCertificate,
            kSecAttrSerialNumber as String: Data([1, 2, 3, 4, 5]),
            kSecReturnAttributes as String: true, kSecReturnData as String: true,
        ]
        #expect(SecItemCopyMatching(byIssuer as CFDictionary, &attributes) == errSecSuccess)
        let dictionary = try #require(attributes as? [String: Any])
        #expect(dictionary[kSecValueData] as? Data == TestCertificates.leaf)
        #expect(dictionary[kSecAttrPublicKeyHash] as? Data == SecKeyCopyAttributes(try leafKey())?[kSecAttrApplicationLabel] as? Data)
        #expect(dictionary.keys.allSatisfy { !$0.hasPrefix("androidkit.") })

        #expect(SecItemDelete([kSecClass as String: kSecClassCertificate, kSecValueRef as String: certificate] as CFDictionary) == errSecSuccess)
        #expect(SecItemCopyMatching(query as CFDictionary, nil) == errSecItemNotFound)
    }

    @Test func permanentKeys() throws {
        let tag = Data("com.example.keys.signing".utf8)
        var error: Unmanaged<CFError>?
        let key = try #require(SecKeyCreateRandomKey([
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits as String: 256,
            kSecPrivateKeyAttrs as String: [kSecAttrIsPermanent as String: true, kSecAttrApplicationTag as String: tag],
        ] as CFDictionary, &error))
        #expect(error == nil)

        var found: CFTypeRef?
        let query: [String: Any] = [
            kSecClass as String: kSecClassKey, kSecAttrApplicationTag as String: tag,
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom, kSecReturnRef as String: true,
        ]
        #expect(SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess)
        let stored = try #require(found as? SecKey)
        #expect(stored == key)
        // The stored key signs, and the original's public key verifies.
        let message = Data("from the keychain".utf8) as CFData
        let signature = try #require(SecKeyCreateSignature(stored, .ecdsaSignatureMessageX962SHA256, message, nil))
        #expect(SecKeyVerifySignature(try #require(SecKeyCopyPublicKey(key)), .ecdsaSignatureMessageX962SHA256, message, signature, nil))
        #expect(SecKeyCopyAttributes(stored)?[kSecAttrIsPermanent] as? NSNumber == true)

        #expect(SecItemDelete([kSecClass as String: kSecClassKey, kSecAttrApplicationTag as String: tag] as CFDictionary) == errSecSuccess)
        #expect(SecItemCopyMatching(query as CFDictionary, nil) == errSecItemNotFound)
    }

    @Test func identitiesPairCertificatesWithKeys() throws {
        let certificate = try leafCertificate()
        let key = try leafKey()
        #expect(SecItemCopyMatching([kSecClass as String: kSecClassIdentity] as CFDictionary, nil) == errSecItemNotFound)
        #expect(SecItemAdd([kSecValueRef as String: certificate] as CFDictionary, nil) == errSecSuccess)
        // A certificate alone isn't an identity.
        #expect(SecItemCopyMatching([kSecClass as String: kSecClassIdentity] as CFDictionary, nil) == errSecItemNotFound)
        #expect(SecItemAdd([kSecClass as String: kSecClassKey, kSecValueRef as String: key, kSecAttrLabel as String: "leaf key"] as CFDictionary,
                           nil) == errSecSuccess)

        var found: CFTypeRef?
        let query: [String: Any] = [kSecClass as String: kSecClassIdentity, kSecReturnRef as String: true]
        #expect(SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess)
        let identity = try #require(found as? SecIdentity)
        var copied: SecCertificate?
        #expect(SecIdentityCopyCertificate(identity, &copied) == errSecSuccess)
        #expect(copied == certificate)

        #expect(SecItemDelete([kSecClass as String: kSecClassIdentity] as CFDictionary) == errSecSuccess)
        #expect(SecItemCopyMatching([kSecClass as String: kSecClassCertificate] as CFDictionary, nil) == errSecItemNotFound)
        #expect(SecItemCopyMatching([kSecClass as String: kSecClassKey] as CFDictionary, nil) == errSecItemNotFound)

        // Adding an identity adds both halves.
        let made = try #require(SecIdentityCreate(nil, certificate, key))
        #expect(SecItemAdd([kSecValueRef as String: made] as CFDictionary, nil) == errSecSuccess)
        #expect(SecItemCopyMatching([kSecClass as String: kSecClassCertificate] as CFDictionary, nil) == errSecSuccess)
        #expect(SecItemCopyMatching([kSecClass as String: kSecClassKey] as CFDictionary, nil) == errSecSuccess)
    }

    @Test func accessControlsThatNeedTheUserAreRefused() throws {
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "guarded", kSecValueData as String: Data([1]),
        ]
        let guarded = try #require(SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlocked, .userPresence, nil))
        #expect(SecItemAdd(item.merging([kSecAttrAccessControl as String: guarded]) { $1 } as CFDictionary, nil) == errSecUnimplemented)
        let plain = try #require(SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, [], nil))
        #expect(SecItemAdd(item.merging([kSecAttrAccessControl as String: plain]) { $1 } as CFDictionary, nil) == errSecSuccess)
        var attributes: CFTypeRef?
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "guarded", kSecReturnAttributes as String: true,
        ]
        #expect(SecItemCopyMatching(query as CFDictionary, &attributes) == errSecSuccess)
        #expect((attributes as? [String: Any])?[kSecAttrAccessible] as? String == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)

        // A permanent key with a biometric access control isn't made.
        var error: Unmanaged<CFError>?
        let biometric = try #require(SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage, .biometryAny], nil))
        #expect(SecKeyCreateRandomKey([
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
            kSecPrivateKeyAttrs as String: [kSecAttrIsPermanent as String: true, kSecAttrAccessControl as String: biometric],
        ] as CFDictionary, &error) == nil)
        #expect(error.map { $0.takeRetainedValue().code } == Int(errSecUnimplemented))
    }

    @Test func passwordsStillHaveNoReferences() {
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "plain", kSecValueData as String: Data([1]),
        ]
        #expect(SecItemAdd(item as CFDictionary, nil) == errSecSuccess)
        var result: CFTypeRef? = NSData()
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecReturnRef as String: true]
        #expect(SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess)
        #expect(result == nil)
    }
}
