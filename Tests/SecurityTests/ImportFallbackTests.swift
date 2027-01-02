import Crypto
import Foundation
@testable import Security
import Testing

@Suite struct ImportFallbackTests {
    @Test func trustNormalizesCompressedAndBracketedAddresses() throws {
        let bytes = try #require(HostnameMatch.ipBytes("[2001:DB8::aB:1]"))
        #expect(bytes == Data([32, 1, 13, 184, 0, 0, 0, 0, 0, 0, 0, 0, 0, 171, 0, 1]))
        #expect(bytes == HostnameMatch.ipBytes("2001:0db8:0:0:0:0:00ab:0001"))
        #expect(HostnameMatch.ipBytes("::") == Data(repeating: 0, count: 16))
        #expect(HostnameMatch.ipBytes("192.0.2.1") == Data([192, 0, 2, 1]))
        for invalid in ["::1::2", "1:2:3", "1:2:3:4:5:6:7::8", "::10000", "gg::", "192.0.2.256", "+1.2.3.4"] {
            #expect(HostnameMatch.ipBytes(invalid) == nil)
        }
    }

    @Test func certificateKeyIdentifierSurvivesReimport() throws {
        let certificate = try #require(SecCertificateCreateWithData(nil, TestCertificates.leaf as NSData))
        let copy = try #require(SecCertificateCreateWithData(nil, SecCertificateCopyData(certificate)))
        let key = try #require(SecCertificateCopyKey(copy))
        let bytes = try #require(SecKeyCopyExternalRepresentation(key, nil))
        #expect(certificate.parsed.publicKeyHash == Data(Insecure.SHA1.hash(data: bytes as Data)))
    }
}

extension ImportFallbackTests {
    @Test func numericKeychainAttributesPreserveLargeIdentifiersAndFractions() throws {
        let exact = try #require(StoredValue(587.0))
        let fractional = try #require(StoredValue(587.25))
        let outsideIntegerRange = try #require(StoredValue(1.0e20))
        #expect(exact == .int(587))
        #expect(fractional == .double(587.25))
        #expect(outsideIntegerRange == .double(1.0e20))
        let values = [exact, fractional, outsideIntegerRange]
        let archive = try JSONEncoder().encode(values)
        #expect(try JSONDecoder().decode([StoredValue].self, from: archive) == values)
    }

    @Test func referenceOnlyLookupNeedsAClassWithReferenceSemantics() throws {
        let anonymous = try #require(ParsedQuery([kSecReturnRef: true]))
        let password = try #require(ParsedQuery([kSecClass: kSecClassGenericPassword, kSecReturnRef: true]))
        let certificate = try #require(ParsedQuery([kSecClass: kSecClassCertificate, kSecReturnRef: true]))
        #expect(!anonymous.returnsAnything)
        #expect(!password.returnsAnything)
        #expect(certificate.returnsAnything)
        #expect(ParsedQuery([kSecMatchLimit: [2]]) == nil)
    }
}

extension ImportFallbackTests {
    @Test func invalidArchiveWithoutAnImportPasswordLeavesTheResultEmpty() {
        var items: CFArray?
        let status = SecPKCS12Import(Data([0x30, 0x00]) as CFData, [:], &items)
        #if ANDROIDKIT_ADB_SHELL
        #expect(status == errSecNotAvailable)
        #elseif os(Android)
        #expect(status == errSecDecode)
        #else
        #expect(status == errSecUnimplemented)
        #endif
        #expect(items == nil)
    }
}
