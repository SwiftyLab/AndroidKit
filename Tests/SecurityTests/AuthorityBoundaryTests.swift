import Foundation
@testable import Security
import Testing

@Suite struct AuthorityBoundaryTests {
    @Test func authenticationAndKeyLookupsBeforeAnActivityStarts() {
        // The package test executable has no activity, even on Android.
        #expect(DeviceOwnerAuthentication.isDeviceSecure() == nil)
        #expect(DeviceOwnerAuthentication.canAuthenticate(DeviceOwnerAuthentication.strongBiometrics) == nil)
        let alias = "org.example.unissued." + UUID().uuidString
        SecureHardwareKeys.delete(alias: alias)
        #expect(throws: SecureHardwareKeys.Failure.self) { try SecureHardwareKeys.publicKey(alias: alias) }
    }

    @Test func systemTrustAloneDoesNotSatisfyServerLifetimePolicy() throws {
        // Use the installed store read-only. A certificate anchors itself under the basic policy.
        // As the sole entry in a server chain it must also pass the server lifetime check.
        let anchors = SystemAnchors.all.filter { certificate in
            let parsed = certificate.parsed
            return parsed.extendedKeyUsage == nil && parsed.notAfter.timeIntervalSince(parsed.notBefore) > 826 * 86400
                && !parsed.extensions.contains { $0.critical && !X509Certificate.knownExtensions.contains($0.oid) }
        }
        try #require(!anchors.isEmpty)
        let periods: [Range<TimeInterval>] = [
            0..<1_561_939_200, 1_561_939_200..<1_598_918_400, 1_598_918_400..<TimeInterval.greatestFiniteMagnitude
        ]
        for period in periods {
            // Trust stores differ across OS versions, particularly for older roots.
            guard let certificate = anchors.first(where: { period.contains($0.parsed.notBefore.timeIntervalSince1970) }) else {
                continue
            }
            let trust = SecTrust(certificates: [certificate], policies: [SecPolicyCreateBasicX509()])
            let date = certificate.parsed.notBefore.addingTimeInterval(86400)
            try #require(SecTrustSetVerifyDate(trust, date as CFDate) == errSecSuccess)
            try #require(SecTrustEvaluateWithError(trust, nil))
            try #require(SecTrustSetPolicies(trust, SecPolicyCreateSSL(true, nil)) == errSecSuccess)
            var error: CFError?
            let valid = SecTrustEvaluateWithError(trust, &error)
            if period.lowerBound == 0 {
                #expect(valid && error == nil)
            } else {
                #expect(!valid && error?.code == Int(errSecCertificateValidityPeriodTooLong))
            }
        }
    }
}

extension AuthorityBoundaryTests {
    @Test func unlabeledPrivateKeyCannotMatchAnIdentity() throws {
        let query = try #require(ParsedQuery([kSecClass: kSecClassIdentity, kSecReturnRef: true]))
        let hash = StoredValue.data(Data([1, 2, 3]))
        let certificate = StoredItem(id: UUID(), itemClass: kSecClassCertificate as String,
                                     attributes: [kSecAttrPublicKeyHash: hash])
        var key = StoredItem(id: UUID(), itemClass: kSecClassKey as String,
                             attributes: [kSecAttrKeyClass: .string(kSecAttrKeyClassPrivate as String)])
        #expect(KeychainDatabase.identities([key, certificate], query).isEmpty)
        key.attributes[kSecAttrApplicationLabel] = hash
        let pairs = KeychainDatabase.identities([key, certificate], query)
        try #require(pairs.count == 1)
        #expect(pairs[0].0.id == certificate.id && pairs[0].1.id == key.id)
    }
}
