import Foundation
@testable import Security
import Testing

@Suite struct TrustStateAndKeyAttributeTests {
    private final class ForeignMetadata: NSObject, OS_sec_protocol_metadata {}

    @Test func unrecognizedMetadataHasNoNegotiatedProtocol() {
        let metadata = ForeignMetadata()
        #expect(sec_protocol_metadata_get_negotiated_tls_protocol_version(metadata) == .TLSv12)
        #expect(sec_protocol_metadata_get_negotiated_protocol_version(metadata).rawValue == 0)
        #expect(sec_protocol_metadata_get_negotiated_tls_ciphersuite(metadata) == .AES_128_GCM_SHA256)
        #expect(sec_protocol_metadata_get_negotiated_ciphersuite(metadata) == 0)
        #expect(!sec_protocol_metadata_get_early_data_accepted(metadata))
        #expect(sec_protocol_metadata_get_negotiated_protocol(metadata) == nil)
    }

    @Test func trustKeepsItsInitialStateWhileCollectingEvidence() throws {
        let leaf = try #require(SecCertificateCreateWithData(nil, TestCertificates.leaf as NSData))
        let policy = try #require(SecPolicyCreateWithProperties(kSecPolicyAppleRevocation, nil))
        #expect(policy == SecPolicyCreateRevocation(kSecRevocationUseAnyAvailableMethod))
        var trust: SecTrust?
        #expect(SecTrustCreateWithCertificates(leaf, policy, &trust) == errSecSuccess)
        let pending = try #require(trust)
        #expect(SecTrustGetVerifyTime(pending).isFinite)
        let responses: [Any] = [NSNull(), Data([1, 2, 3])]
        #expect(SecTrustSetOCSPResponse(pending, responses as NSArray) == errSecSuccess)
        #expect(SecTrustSetSignedCertificateTimestamps(pending, responses) == errSecSuccess)
        var result: SecTrustResultType = .proceed
        #expect(SecTrustGetTrustResult(pending, &result) == errSecSuccess)
        #expect(result == .invalid)
    }

    @Test func nonStringPolicyAndProtectionAreRejected() {
        #expect(SecPolicyCreateWithProperties(NSNull(), nil) == nil)
        #expect(SecAccessControlCreateWithFlags(nil, NSNumber(value: 5), [], nil) == nil)
    }

    @Test func keyCreationReadsNestedFoundationAttributes() throws {
        let values: NSDictionary = [kSecAttrLabel: "local", kSecAttrIsPermanent: false]
        let attributes: Security.CFDictionary = [
            kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom,
            kSecPrivateKeyAttrs: bridge(values),
        ]
        let key = try #require(SecKeyCreateRandomKey(attributes, nil))
        let description = try #require(SecKeyCopyAttributes(key))
        #expect(description[kSecAttrLabel] as? String == "local")
        #expect(SecKeyCopyExternalRepresentation(key, nil) != nil)
    }
}
