import Foundation
@testable import Security
import Testing

@Suite struct CertificateNameAndSignatureTests {
    // A metadata-only DER fixture. There is no usable public key or signature.
    fileprivate func certificate(organization: String?, unit: String?, issuer: SecCertificate? = nil) throws -> SecCertificate {
        func field(_ suffix: UInt8, _ value: String) -> [UInt8] {
            DER.encode(0x31, DER.sequence([
                DER.encode(0x06, [0x55, 0x04, suffix]), DER.encode(0x0c, Array(value.utf8))
            ]))
        }
        var fields: [[UInt8]] = []
        if let organization { fields.append(field(10, organization)) }
        if let unit { fields.append(field(11, unit)) }
        let algorithm = DER.sequence([DER.encode(0x06, [42, 3, 4])])
        let issuerName = issuer.map { Array($0.parsed.subject.der) } ?? DER.sequence([])
        let signature = issuer == nil ? algorithm
            : DER.sequence([DER.encode(0x06, [42, 134, 72, 134, 247, 13, 1, 1, 11])]) // SHA-256 with RSA
        let interval = DER.sequence([
            DER.encode(0x17, Array("200101000000Z".utf8)),
            DER.encode(0x17, Array("210101000000Z".utf8))
        ])
        let subject = DER.sequence(fields)
        let info = DER.sequence([algorithm, DER.encode(0x03, [0, 1])])
        let body = DER.sequence([DER.integer([1]), signature, issuerName, interval, subject, info])
        let bytes = DER.sequence([body, signature, DER.encode(0x03, [0, 1])])
        return try #require(SecCertificateCreateWithData(nil, Data(bytes) as NSData))
    }

    @Test func matchingIssuerNameCannotAuthorizeAnIncompatibleSignature() throws {
        let root = try #require(SecCertificateCreateWithData(nil, TestCertificates.root as NSData))
        let leaf = try certificate(organization: "Town Library", unit: nil, issuer: root)
        var created: SecTrust?
        try #require(SecTrustCreateWithCertificates(leaf, SecPolicyCreateBasicX509(), &created) == errSecSuccess)
        let trust = try #require(created)
        try #require(SecTrustSetAnchorCertificates(trust, [root]) == errSecSuccess)
        try #require(SecTrustSetAnchorCertificatesOnly(trust, true) == errSecSuccess)
        var error: Security.CFError?
        #expect(!SecTrustEvaluateWithError(trust, &error))
        #expect(error?.code == Int(errSecInvalidSignature))
    }

    @Test func organizationIsTheLastDisplayNameFallbackAfterTheUnit() throws {
        let division = try certificate(organization: "Town Library", unit: "Archives")
        let company = try certificate(organization: "Town Library", unit: nil)
        #expect(SecCertificateCopySubjectSummary(division) == "Archives")
        #expect(SecCertificateCopySubjectSummary(company) == "Town Library")
        var name: Security.CFString?
        #expect(SecCertificateCopyCommonName(division, &name) == errSecSuccess)
        #expect(name == nil)
        #expect(SecCertificateCopyKey(company) == nil)
    }

    @available(*, deprecated)
    @Test func emptySubjectRemainsUntitledWhenTrustIsRejected() throws {
        let unknown = try certificate(organization: nil, unit: nil)
        #expect(SecCertificateCopySubjectSummary(unknown) == nil)
        var created: SecTrust?
        try #require(SecTrustCreateWithCertificates(unknown, SecPolicyCreateBasicX509(), &created) == errSecSuccess)
        let trust = try #require(created)
        #expect(!SecTrustEvaluateWithError(trust, nil))
        let entry = try #require(SecTrustCopyProperties(trust)?.first as? [AnyHashable: Any])
        #expect(entry[kSecPropertyTypeTitle] as? String == "")
        #expect(entry[kSecPropertyTypeError] != nil)
    }

    @Test func numericFoundationAttributesImportTheSamePublicKeyAsStringConstants() throws {
        let certificate = try #require(SecCertificateCreateWithData(nil, TestCertificates.root as NSData))
        let original = try #require(SecCertificateCopyKey(certificate))
        let exported = try #require(SecKeyCopyExternalRepresentation(original, nil))
        let attributes: Security.CFDictionary = [
            kSecAttrKeyType: NSNumber(value: 73),
            kSecAttrKeyClass: NSNumber(value: 0),
            kSecAttrIsPermanent: NSNull()
        ]
        let decoded = try #require(SecKeyCreateWithData(exported, attributes, nil))
        #expect(SecKeyGetBlockSize(decoded) == SecKeyGetBlockSize(original))
        #expect(!SecKeyIsAlgorithmSupported(decoded, .encrypt, .eciesEncryptionStandardX963SHA224AESGCM))
        #expect(!SecKeyIsAlgorithmSupported(decoded, .keyExchange, .ecdhKeyExchangeStandardX963SHA224))
        let copy = try #require(SecKeyCopyExternalRepresentation(decoded, nil))
        #expect(copy as Data == exported as Data)
    }
}

extension SecItemTests {
    @Test func metadataOnlyCertificateRetainsItsKeyIdentifierAndOriginalData() throws {
        let cert = try CertificateNameAndSignatureTests().certificate(organization: "Town Library", unit: nil)
        try #require(SecCertificateCopyKey(cert) == nil)
        let addition: Security.CFDictionary = [kSecClass: kSecClassCertificate, kSecValueRef: cert]
        try #require(SecItemAdd(addition, nil) == errSecSuccess)
        let query: Security.CFDictionary = [
            kSecClass: kSecClassCertificate, kSecAttrLabel: "Town Library",
            kSecReturnAttributes: true, kSecReturnData: true,
        ]
        var result: Security.CFTypeRef?
        try #require(SecItemCopyMatching(query, &result) == errSecSuccess)
        let values = try #require(result as? [String: Any])
        #expect(values[kSecAttrPublicKeyHash] as? Data == cert.parsed.publicKeyHash)
        #expect(values[kSecValueData] as? Data == SecCertificateCopyData(cert) as Data)
        #expect(SecItemDelete(addition) == errSecSuccess)
    }
}
