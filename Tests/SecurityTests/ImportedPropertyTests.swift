import Foundation
@testable import Security
import Testing

@Suite struct ImportedPropertyTests {
    /// A typed value supplied by an importer, with a Foundation representation.
    private struct Field<Object: AnyObject>: _ObjectiveCBridgeable {
        let object: Object

        func _bridgeToObjectiveC() -> Object { object }
        static func _forceBridgeFromObjectiveC(_ source: Object, result: inout Self?) {
            result = Self(object: source)
        }
        static func _conditionallyBridgeFromObjectiveC(_ source: Object, result: inout Self?) -> Bool {
            result = Self(object: source)
            return true
        }
        static func _unconditionallyBridgeFromObjectiveC(_ source: Object?) -> Self {
            Self(object: source!)
        }
    }

    // A lazy list delivers each field on demand. Packing it in an array
    // literal would eagerly bridge all the fields to their native types.
    private final class Responses: NSArray {
        override var count: Int { 2 }
        override func object(at index: Int) -> Any {
            Field(object: Data([UInt8(index + 1)]) as NSData)
        }
    }

    @Test func importedNameAndSupplementalFieldsSurviveTrustSetup() throws {
        let server = Field(object: "workshops.example" as NSString)
        let policy = try #require(SecPolicyCreateWithProperties(kSecPolicyAppleSSL as NSString, [kSecPolicyName: server]))
        let properties = try #require(SecPolicyCopyProperties(policy))
        #expect(properties[kSecPolicyName] as? String == "workshops.example")
        let leaf = try #require(SecCertificateCreateWithData(nil, TestCertificates.leaf as NSData))
        var created: SecTrust?
        try #require(SecTrustCreateWithCertificates(leaf, policy, &created) == errSecSuccess)
        let trust = try #require(created)
        let responses = Responses()
        try #require(SecTrustSetOCSPResponse(trust, responses) == errSecSuccess)
        try #require(SecTrustSetSignedCertificateTimestamps(trust, [responses.object(at: 0), NSNull()]) == errSecSuccess)
        #expect(SecTrustGetCertificateCount(trust) == 1)
        #expect(SecTrustCopyCertificateChain(trust)?.first as? SecCertificate === leaf)
    }

    @Test func archiveImportAcceptsAnImportedPassphrase() {
        let archive = Data([0x30, 0x00]) as NSData
        var native, imported: Security.CFArray?
        let text = "temporary"
        let expected = SecPKCS12Import(archive, [kSecImportExportPassphrase: text], &native)
        let status = SecPKCS12Import(archive, [kSecImportExportPassphrase: Field(object: text as NSString)], &imported)
        #expect(status == expected && expected != errSecSuccess)
        #expect(native == nil && imported == nil)
    }

    @Test func wrappedSharedInfoAgreesWithNativeData() throws {
        let options: Security.CFDictionary = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom]
        let sender = try #require(SecKeyCreateRandomKey(options, nil))
        let receiver = try #require(SecKeyCreateRandomKey(options, nil))
        let to = try #require(SecKeyCopyPublicKey(receiver))
        let from = try #require(SecKeyCopyPublicKey(sender))
        let algorithm = SecKeyAlgorithm.ecdhKeyExchangeStandardX963SHA256
        let size = SecKeyKeyExchangeParameter.requestedSize.rawValue
        let info = SecKeyKeyExchangeParameter.sharedInfo.rawValue
        let data = Data("receipt".utf8)
        let imported = Field(object: data as NSData)
        let a = try #require(SecKeyCopyKeyExchangeResult(sender, algorithm, to, [size: 32, info: imported], nil))
        let b = try #require(SecKeyCopyKeyExchangeResult(receiver, algorithm, from, [size: 32, info: data], nil))
        #expect(a.length == 32 && a == b)
    }
}
