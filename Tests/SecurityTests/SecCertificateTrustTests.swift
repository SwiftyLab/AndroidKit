// lint-allow: platform: PKCS #12 import needs the Java keystore, which the adb shell test process lacks; it checks the error instead.
import Foundation
import Security
import Testing

/// Certificates read from DER, and trust evaluated over the test chain (TestCertificates.swift).
@Suite struct SecCertificateTests {
    private func certificate(_ data: Data) throws -> SecCertificate {
        try #require(SecCertificateCreateWithData(nil, data as CFData))
    }

    @Test func readsTheLeaf() throws {
        let leaf = try certificate(TestCertificates.leaf)
        #expect(SecCertificateCopyData(leaf) as Data == TestCertificates.leaf)
        #expect(SecCertificateCopySubjectSummary(leaf) == "www.example.test")
        var commonName: CFString?
        #expect(SecCertificateCopyCommonName(leaf, &commonName) == errSecSuccess)
        #expect(commonName == "www.example.test")
        var emails: CFArray?
        #expect(SecCertificateCopyEmailAddresses(leaf, &emails) == errSecSuccess)
        #expect(emails as? [String] == ["someone@example.test"])
        #expect(SecCertificateCopySerialNumberData(leaf, nil) as Data? == Data([1, 2, 3, 4, 5]))
        #expect((SecCertificateCopyNotValidBeforeDate(leaf) as Date?)?.timeIntervalSince1970 == 1_798_109_981)
        #expect((SecCertificateCopyNotValidAfterDate(leaf) as Date?)?.timeIntervalSince1970 == 2_113_469_981)
        #expect(SecCertificateGetTypeID() != SecKeyGetTypeID())
    }

    @Test func publicKeys() throws {
        let leaf = try certificate(TestCertificates.leaf)
        let key = try #require(SecCertificateCopyKey(leaf))
        // The leaf's key is the test private key's public half.
        #expect(SecKeyCopyExternalRepresentation(key, nil) as Data? == TestCertificates.leafKey.prefix(65))
        let intermediateKey = try #require(SecCertificateCopyKey(try certificate(TestCertificates.intermediate)))
        let attributes = try #require(SecKeyCopyAttributes(intermediateKey))
        #expect(attributes[kSecAttrKeyType] as? String == kSecAttrKeyTypeRSA as String)
        #expect(attributes[kSecAttrKeySizeInBits] as? NSNumber == 2048)
    }

    @Test func names() throws {
        let leaf = try certificate(TestCertificates.leaf)
        let intermediate = try certificate(TestCertificates.intermediate)
        // The leaf's issuer is the intermediate's subject.
        let issuer = try #require(SecCertificateCopyNormalizedIssuerSequence(leaf)) as Data
        #expect(issuer == SecCertificateCopyNormalizedSubjectSequence(intermediate) as Data?)
        #expect(issuer != SecCertificateCopyNormalizedSubjectSequence(leaf) as Data?)
        #expect(String(decoding: issuer, as: UTF8.self).contains("ANDROIDKIT TEST INTERMEDIATE"))
    }

    @Test func refusesWhatIsNotACertificate() {
        #expect(SecCertificateCreateWithData(nil, Data() as CFData) == nil)
        #expect(SecCertificateCreateWithData(nil, Data("not DER".utf8) as CFData) == nil)
        #expect(SecCertificateCreateWithData(nil, TestCertificates.leaf.dropLast() as CFData) == nil)
    }

    @Test func equality() throws {
        #expect(try certificate(TestCertificates.root) == certificate(TestCertificates.root))
        #expect(try certificate(TestCertificates.root) != certificate(TestCertificates.leaf))
    }

    @Test func identities() throws {
        let leaf = try certificate(TestCertificates.leaf)
        let key = try #require(SecKeyCreateWithData(TestCertificates.leafKey as CFData, [
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
        ] as CFDictionary, nil))
        let identity = try #require(SecIdentityCreate(nil, leaf, key))
        var copiedCertificate: SecCertificate?
        var copiedKey: SecKey?
        #expect(SecIdentityCopyCertificate(identity, &copiedCertificate) == errSecSuccess)
        #expect(SecIdentityCopyPrivateKey(identity, &copiedKey) == errSecSuccess)
        #expect(copiedCertificate == leaf)
        #expect(copiedKey == key)
        // Another certificate's key doesn't make an identity.
        #expect(SecIdentityCreate(nil, try certificate(TestCertificates.root), key) == nil)
    }
}

@Suite struct SecTrustTests {
    /// Inside every test certificate's validity.
    static let verifyDate = Date(timeIntervalSince1970: 1_811_808_000)

    private func chain() throws -> (leaf: SecCertificate, intermediate: SecCertificate, root: SecCertificate) {
        (try #require(SecCertificateCreateWithData(nil, TestCertificates.leaf as CFData)),
         try #require(SecCertificateCreateWithData(nil, TestCertificates.intermediate as CFData)),
         try #require(SecCertificateCreateWithData(nil, TestCertificates.root as CFData)))
    }

    private func trust(host: String?, anchors: Bool = true, intermediate: Bool = true, date: Date = verifyDate) throws -> SecTrust {
        let (leaf, middle, root) = try chain()
        var trust: SecTrust?
        let certificates: [SecCertificate] = intermediate ? [leaf, middle] : [leaf]
        #expect(SecTrustCreateWithCertificates(certificates as CFArray, SecPolicyCreateSSL(true, host as CFString?), &trust) == errSecSuccess)
        let made = try #require(trust)
        if anchors { #expect(SecTrustSetAnchorCertificates(made, [root] as CFArray) == errSecSuccess) }
        #expect(SecTrustSetVerifyDate(made, date as CFDate) == errSecSuccess)
        return made
    }

    private func evaluate(_ trust: SecTrust) -> (Bool, Int?) {
        var error: CFError?
        let trusted = SecTrustEvaluateWithError(trust, &error)
        return (trusted, error?.code)
    }

    @Test func trustsTheChainToItsAnchor() throws {
        let trust = try trust(host: "www.example.test")
        #expect(evaluate(trust) == (true, nil))
        var result = SecTrustResultType.invalid
        #expect(SecTrustGetTrustResult(trust, &result) == errSecSuccess)
        #expect(result == .unspecified)
        let chain = try #require(SecTrustCopyCertificateChain(trust) as? [SecCertificate])
        #expect(chain.map { SecCertificateCopySubjectSummary($0) } == ["www.example.test", "AndroidKit Test Intermediate", "AndroidKit Test Root"])
        #expect(SecTrustGetCertificateCount(trust) == 3)
        #expect(SecTrustGetVerifyTime(trust) == Self.verifyDate.timeIntervalSinceReferenceDate)
        let resultDictionary = try #require(SecTrustCopyResult(trust))
        #expect(resultDictionary[kSecTrustResultValue] as? NSNumber == NSNumber(value: SecTrustResultType.unspecified.rawValue))
        // The leaf's key, for public key pinning.
        let key = try #require(SecTrustCopyKey(trust))
        #expect(SecKeyCopyExternalRepresentation(key, nil) as Data? == TestCertificates.leafKey.prefix(65))
    }

    @Test func hostNames() throws {
        #expect(evaluate(try trust(host: "WWW.Example.Test")).0)
        #expect(evaluate(try trust(host: "v1.api.example.test")).0)
        #expect(evaluate(try trust(host: "127.0.0.1")).0)
        #expect(evaluate(try trust(host: nil)).0)
        #expect(evaluate(try trust(host: "example.test")) == (false, Int(errSecHostNameMismatch)))
        #expect(evaluate(try trust(host: "a.b.api.example.test")) == (false, Int(errSecHostNameMismatch)))
        #expect(evaluate(try trust(host: "api.example.test")) == (false, Int(errSecHostNameMismatch)))
        #expect(evaluate(try trust(host: "127.0.0.2")) == (false, Int(errSecHostNameMismatch)))
    }

    @Test func failures() throws {
        // Without the custom anchor, the test root isn't trusted.
        #expect(evaluate(try trust(host: "www.example.test", anchors: false)) == (false, Int(errSecNotTrusted)))
        // Without the intermediate there's no chain.
        #expect(evaluate(try trust(host: "www.example.test", intermediate: false)) == (false, Int(errSecNotTrusted)))
        // Before or after the leaf's validity.
        #expect(evaluate(try trust(host: "www.example.test", date: Date(timeIntervalSince1970: 2_208_988_800)))
            == (false, Int(errSecCertificateExpired)))
        #expect(evaluate(try trust(host: "www.example.test", date: Date(timeIntervalSince1970: 1_767_225_600)))
            == (false, Int(errSecCertificateNotValidYet)))
        // A client policy wants clientAuth, which the leaf doesn't have.
        let trust = try trust(host: nil)
        #expect(SecTrustSetPolicies(trust, SecPolicyCreateSSL(false, nil)) == errSecSuccess)
        #expect(evaluate(trust) == (false, Int(errSecInvalidExtendedKeyUsage)))
        var result = SecTrustResultType.invalid
        #expect(SecTrustGetTrustResult(trust, &result) == errSecSuccess)
        #expect(result == .recoverableTrustFailure)
    }

    @Test func pinningTheLeafAsAnchor() throws {
        let (leaf, _, _) = try chain()
        var trust: SecTrust?
        #expect(SecTrustCreateWithCertificates(leaf, SecPolicyCreateBasicX509(), &trust) == errSecSuccess)
        let made = try #require(trust)
        #expect(SecTrustSetAnchorCertificates(made, [leaf] as CFArray) == errSecSuccess)
        #expect(SecTrustSetVerifyDate(made, Self.verifyDate as CFDate) == errSecSuccess)
        #expect(evaluate(made) == (true, nil))
        var anchors: CFArray?
        #expect(SecTrustCopyCustomAnchorCertificates(made, &anchors) == errSecSuccess)
        #expect((anchors as? [SecCertificate])?.count == 1)
    }

    @Test func exceptions() throws {
        let trust = try trust(host: "www.example.test", anchors: false)
        #expect(!evaluate(trust).0)
        let exceptions = try #require(SecTrustCopyExceptions(trust))
        #expect(SecTrustSetExceptions(trust, exceptions))
        #expect(evaluate(trust).0)
        var result = SecTrustResultType.invalid
        #expect(SecTrustGetTrustResult(trust, &result) == errSecSuccess)
        #expect(result == .proceed)
        // Another leaf's exceptions don't apply.
        let other = try self.trust(host: "www.example.test", anchors: false)
        #expect(SecTrustSetPolicies(other, [SecPolicyCreateSSL(true, "www.example.test")] as CFArray) == errSecSuccess)
        #expect(SecTrustSetExceptions(other, Data("nope".utf8) as CFData) == false)
        #expect(!evaluate(other).0)
    }

    @Test func settings() throws {
        let trust = try trust(host: "www.example.test")
        var policies: CFArray?
        #expect(SecTrustCopyPolicies(trust, &policies) == errSecSuccess)
        let policy = try #require((policies as? [SecPolicy])?.first)
        let properties = try #require(SecPolicyCopyProperties(policy))
        #expect(properties[kSecPolicyOid] as? String == kSecPolicyAppleSSL as String)
        #expect(properties[kSecPolicyName] as? String == "www.example.test")
        var allowed = DarwinBoolean(true)
        #expect(SecTrustGetNetworkFetchAllowed(trust, &allowed) == errSecSuccess)
        #expect(!allowed.boolValue)
        #expect(SecTrustSetNetworkFetchAllowed(trust, true) == errSecSuccess)
        #expect(SecTrustGetNetworkFetchAllowed(trust, &allowed) == errSecSuccess)
        #expect(allowed.boolValue)
        #expect(SecTrustSetOCSPResponse(trust, Data([1]) as CFData) == errSecSuccess)
        #expect(SecTrustSetSignedCertificateTimestamps(trust, [Data([2])] as CFArray) == errSecSuccess)
        // A revocation policy that requires an answer can't pass: revocation isn't checked.
        let strict = try #require(SecPolicyCreateRevocation(kSecRevocationUseAnyAvailableMethod | kSecRevocationRequirePositiveResponse))
        #expect(SecTrustSetPolicies(trust, [SecPolicyCreateBasicX509(), strict] as CFArray) == errSecSuccess)
        #expect(evaluate(trust) == (false, Int(errSecIncompleteCertRevocationCheck)))
        let lenient = try #require(SecPolicyCreateRevocation(kSecRevocationUseAnyAvailableMethod))
        #expect(SecTrustSetPolicies(trust, [SecPolicyCreateBasicX509(), lenient] as CFArray) == errSecSuccess)
        #expect(evaluate(trust).0)
    }

    @Test func policiesFromProperties() throws {
        let ssl = try #require(SecPolicyCreateWithProperties(kSecPolicyAppleSSL, [kSecPolicyName: "host.example"] as CFDictionary))
        #expect(ssl == SecPolicyCreateSSL(true, "host.example"))
        let client = try #require(SecPolicyCreateWithProperties(kSecPolicyAppleSSL, [kSecPolicyClient: true] as CFDictionary))
        #expect(client == SecPolicyCreateSSL(false, nil))
        #expect(SecPolicyCreateWithProperties(kSecPolicyAppleX509Basic, nil) == SecPolicyCreateBasicX509())
        #expect(SecPolicyCreateWithProperties(kSecPolicyAppleSMIME, nil) == nil)
    }

    @Test func evaluatesAsynchronously() async throws {
        let trust = try trust(host: "elsewhere.example")
        let (trusted, code) = await withCheckedContinuation { continuation in
            _ = SecTrustEvaluateAsyncWithError(trust, DispatchQueue.global()) { _, trusted, error in
                continuation.resume(returning: (trusted, error?.code))
            }
        }
        #expect(!trusted)
        #expect(code == Int(errSecHostNameMismatch))
    }

    @available(*, deprecated)
    @Test func olderTrustCalls() throws {
        let trust = try trust(host: "www.example.test")
        var result = SecTrustResultType.invalid
        #expect(SecTrustEvaluate(trust, &result) == errSecSuccess)
        #expect(result == .unspecified)
        #expect(SecTrustGetCertificateAtIndex(trust, 0).flatMap(SecCertificateCopySubjectSummary) == "www.example.test")
        #expect(SecTrustGetCertificateAtIndex(trust, 5) == nil)
        #expect(SecTrustCopyPublicKey(trust) != nil)
        let properties = try #require(SecTrustCopyProperties(trust) as? [[AnyHashable: Any]])
        #expect(properties.first?[kSecPropertyTypeTitle] as? String == "www.example.test")
    }
}

@Suite struct SecurityMiscTests {
    @Test func sharedWebCredentialPasswords() throws {
        let password = try #require(SecCreateSharedWebCredentialPassword())
        let groups = password.split(separator: "-")
        #expect(groups.count == 4)
        #expect(groups.allSatisfy { $0.count == 3 && $0.allSatisfy { $0.isLetter || $0.isNumber } })
        #expect(SecCreateSharedWebCredentialPassword() != password)
    }

    @Test func accessControls() throws {
        var error: Unmanaged<CFError>?
        let control = try #require(SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage], &error))
        #expect(control == SecAccessControlCreateWithFlags(kCFAllocatorDefault, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, .privateKeyUsage, nil))
        #expect(SecAccessControlCreateWithFlags(nil, "bogus" as NSString, [], &error) == nil)
        #expect(error != nil)
        #expect(SecAccessControlCreateFlags.biometryCurrentSet.rawValue == 8)
    }

    @Test func resultCodesAndValues() {
        #expect(errSecNotTrusted == -67843)
        #expect(errSecHostNameMismatch == -67602)
        #expect(errSSLClosedAbort == -9806)
        #expect(TLS_AES_128_GCM_SHA256 == 0x1301)
        #expect(TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384 == 0xC02C)
        #expect(tls_protocol_version_t.TLSv13.rawValue == 0x0304)
        #expect(tls_ciphersuite_t(rawValue: 0x1302) == .AES_256_GCM_SHA384)
        #expect(SecTrustResultType(rawValue: 5) == .recoverableTrustFailure)
        #expect(SecKeyOperationType.keyExchange.rawValue == 4)
        #expect(kSecRevocationUseAnyAvailableMethod == 3)
        #expect(SecCopyErrorMessageString(errSecNotTrusted, nil) != nil)
    }

    @Test func objectWrappers() throws {
        let certificate = try #require(SecCertificateCreateWithData(nil, TestCertificates.leaf as CFData))
        let object = try #require(sec_certificate_create(certificate))
        #expect(sec_certificate_copy_ref(object).takeRetainedValue() == certificate)
        let key = try #require(SecKeyCreateWithData(TestCertificates.leafKey as CFData, [
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
        ] as CFDictionary, nil))
        let identity = try #require(SecIdentityCreate(nil, certificate, key))
        let root = try #require(SecCertificateCreateWithData(nil, TestCertificates.root as CFData))
        let identityObject = try #require(sec_identity_create_with_certificates(identity, [certificate, root] as CFArray))
        #expect(sec_identity_copy_ref(identityObject)?.takeRetainedValue() == identity)
        var seen: [String] = []
        #expect(sec_identity_access_certificates(identityObject) { seen.append(SecCertificateCopySubjectSummary(sec_certificate_copy_ref($0).takeRetainedValue()) ?? "") })
        #expect(seen == ["www.example.test", "AndroidKit Test Root"])
        var trust: SecTrust?
        #expect(SecTrustCreateWithCertificates(certificate, nil, &trust) == errSecSuccess)
        let madeTrust = try #require(trust)
        let trustObject = try #require(sec_trust_create(madeTrust))
        #expect(sec_trust_copy_ref(trustObject).takeRetainedValue() === trust)
        let pointer = Unmanaged.passRetained(certificate).toOpaque()
        #expect(sec_retain(pointer) == pointer)
        sec_release(pointer)
        sec_release(pointer)
    }

    @Test func pkcs12NeedsAndroid() {
        var items: CFArray?
        let status = SecPKCS12Import(Data([0x30, 0x00]) as CFData, [kSecImportExportPassphrase: "x"] as CFDictionary, &items)
        #if ANDROIDKIT_ADB_SHELL
        #expect(status == errSecNotAvailable)
        #elseif os(Android)
        #expect(status == errSecDecode)
        #else
        #expect(status == errSecUnimplemented)
        #endif
    }
}
