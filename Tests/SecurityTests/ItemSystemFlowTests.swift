import Foundation
import Security
import Testing

extension SecItemTests {
    @Test func accountWithoutPayloadCanBePopulatedAndDeleted() throws {
        let item: CFDictionary = [
            kSecClass: kSecClassGenericPassword, kSecAttrAccount: "guest", kSecAttrService: "org.example.catalog"
        ]
        try #require(SecItemAdd(item, nil) == errSecSuccess)
        var query = item
        query[kSecReturnData] = true
        var result: CFTypeRef?
        try #require(SecItemCopyMatching(query, &result) == errSecSuccess)
        #expect(result as? Data == Data())

        let payload = Data([5, 10, 15])
        try #require(SecItemUpdate(item, [kSecValueData: payload]) == errSecSuccess)
        result = nil
        try #require(SecItemCopyMatching(query, &result) == errSecSuccess)
        #expect(result as? Data == payload)
        #expect(SecItemDelete(item) == errSecSuccess)
        #expect(SecItemCopyMatching(query, &result) == errSecItemNotFound)
        #expect(result == nil)
    }

    @Test func identityUsesItsCertificateReferenceUntilItIsRemoved() throws {
        let certificate = try #require(SecCertificateCreateWithData(nil, TestCertificates.leaf as CFData))
        let key = try #require(SecKeyCreateWithData(TestCertificates.leafKey as CFData, [
            kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeyClass: kSecAttrKeyClassPrivate
        ], nil))
        let identity = try #require(SecIdentityCreate(nil, certificate, key))
        var stored: CFTypeRef?
        try #require(SecItemAdd([kSecValueRef: identity, kSecReturnPersistentRef: true], &stored) == errSecSuccess)
        let attributes = try #require(stored as? [String: Any])
        let reference = try #require(attributes[kSecValuePersistentRef as String] as? Data)
        var query: CFDictionary = [kSecClass: kSecClassIdentity, kSecReturnRef: true, kSecValuePersistentRef: reference]
        var found: CFTypeRef?
        try #require(SecItemCopyMatching(query, &found) == errSecSuccess)
        let restored = try #require(found as? SecIdentity)
        var paired: SecCertificate?
        #expect(SecIdentityCopyCertificate(restored, &paired) == errSecSuccess)
        #expect(paired == certificate)
        query[kSecValuePersistentRef] = Data()
        #expect(SecItemCopyMatching(query, &found) == errSecItemNotFound)
        #expect(found == nil)
    }
}

@Suite struct KeySystemFlowTests {
    @Test func defaultRSAKeySizeRoundTripsWhenImportedAsUnspecified() throws {
        let pair = try #require(SecKeyCreateRandomKey([kSecAttrKeyType: kSecAttrKeyTypeRSA], nil))
        let key = try #require(SecKeyCopyPublicKey(pair))
        let data = try #require(SecKeyCopyExternalRepresentation(key, nil))
        var attributes: CFDictionary = [
            kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPublic,
            kSecAttrKeySizeInBits: 0, kSecAttrIsExtractable: NSNull()
        ]
        let restored = try #require(SecKeyCreateWithData(data, attributes, nil))
        #expect(SecKeyGetBlockSize(restored) == 256)
        #expect(SecKeyCopyExternalRepresentation(restored, nil) == data)
        attributes[kSecAttrKeySizeInBits] = 4096
        #expect(SecKeyCreateWithData(data, attributes, nil) == nil)
    }

    @Test func optionalExchangeContextDefaultsToAnEmptyBuffer() throws {
        let options: CFDictionary = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom]
        let sender = try #require(SecKeyCreateRandomKey(options, nil))
        let receiver = try #require(SecKeyCreateRandomKey(options, nil))
        let to = try #require(SecKeyCopyPublicKey(receiver))
        let from = try #require(SecKeyCopyPublicKey(sender))
        let algorithm = SecKeyAlgorithm.ecdhKeyExchangeStandardX963SHA256
        let size = SecKeyKeyExchangeParameter.requestedSize.rawValue
        let info = SecKeyKeyExchangeParameter.sharedInfo.rawValue
        let first = try #require(SecKeyCopyKeyExchangeResult(sender, algorithm, to, [size: 32], nil))
        let second = try #require(SecKeyCopyKeyExchangeResult(receiver, algorithm, from, [size: 32, info: Data()], nil))
        #expect(first.length == 32 && first == second)
        #expect(SecKeyCopyKeyExchangeResult(sender, algorithm, to, [size: "invalid"], nil) == nil)
    }
}
