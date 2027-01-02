import Crypto
import Foundation
@testable import Security
import Testing

@Suite struct CertificateEdgeTests {
    @Test(arguments: [384, 521])
    func importedAndExportedKeysAgreeOnMessageSignatures(bits: Int) throws {
        let parameters: Security.CFDictionary = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom,
                                                 kSecAttrKeySizeInBits: String(bits)]
        let key = try #require(SecKeyCreateRandomKey(parameters, nil))
        let publicKey = try #require(SecKeyCopyPublicKey(key))
        let bytes = try #require(SecKeyCopyExternalRepresentation(publicKey, nil)) as Data
        let attributes: Security.CFDictionary = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom,
                                                 kSecAttrKeyClass: kSecAttrKeyClassPublic]
        let imported = try #require(SecKeyCreateWithData(bytes as NSData, attributes, nil))
        let algorithm: SecKeyAlgorithm = bits == 384 ? .ecdsaSignatureMessageX962SHA384 : .ecdsaSignatureMessageX962SHA512
        let data = Data("Local fixture".utf8)
        let signature = try #require(SecKeyCreateSignature(key, algorithm, data as NSData, nil))
        #expect(SecKeyVerifySignature(imported, algorithm, data as NSData, signature, nil))
        if bits == 384 {
            let verifier = try P384.Signing.PublicKey(x963Representation: bytes)
            let parsed = try P384.Signing.ECDSASignature(derRepresentation: signature as Data)
            #expect(verifier.isValidSignature(parsed, for: data))
        } else {
            let verifier = try P521.Signing.PublicKey(x963Representation: bytes)
            let parsed = try P521.Signing.ECDSASignature(derRepresentation: signature as Data)
            #expect(verifier.isValidSignature(parsed, for: data))
        }
    }

    @Test func internationalNamesAndSerialNumbersSurviveASequenceRoundTrip() throws {
        let sequence = DER.sequence([
            DER.encode(0x1e, [0x00, 0x41, 0x00, 0xe9]),
            DER.encode(0x1c, [0, 1, 0xf3, 0x10]),
            DER.integer([0, 0, 0x80, 1]), DER.integer([0, 0])
        ])
        var reader = DERReader(Data(sequence))
        let root = try reader.next()
        #expect(root.isConstructed && reader.isAtEnd)
        let fields = try root.children()
        try #require(fields.count == 4)
        #expect(fields.allSatisfy { !$0.isConstructed })
        #expect(fields[0].string() == "Aé")
        #expect(fields[1].string() == "\u{1f310}")
        #expect(try fields[2].integer() == 32769)
        #expect(try fields[3].integer() == 0)
        #expect(Array(fields[2].contents) == [0, 0x80, 1])
    }

    @Test func trustAcceptsSupplementalDataWithoutChangingTheCertificates() throws {
        let leaf = try #require(SecCertificateCreateWithData(nil, TestCertificates.leaf as NSData))
        var made: SecTrust?
        #expect(SecTrustCreateWithCertificates(leaf, SecPolicyCreateBasicX509(), &made) == errSecSuccess)
        let trust = try #require(made)
        let supplementary: [Any] = [Data([1]), NSNull(), Data([2]) as NSData]
        #expect(SecTrustSetOCSPResponse(trust, supplementary as NSArray) == errSecSuccess)
        #expect(SecTrustSetSignedCertificateTimestamps(trust, supplementary) == errSecSuccess)
        #expect(SecTrustSetOCSPResponse(trust, nil) == errSecSuccess)
        #expect(SecTrustSetSignedCertificateTimestamps(trust, nil) == errSecSuccess)
        #expect(SecTrustGetCertificateCount(trust) == 1)
    }
}
