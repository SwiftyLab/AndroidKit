import Foundation
import Security
import Testing

@Suite struct ProtocolIdentityJourneyTests {
    private func certificate(_ data: Data) throws -> SecCertificate {
        try #require(SecCertificateCreateWithData(nil, data as CFData))
    }

    @Test func clientIdentityAndProtocolCallbacks() throws {
        let leaf = try certificate(TestCertificates.leaf)
        let attributes = [kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
                          kSecAttrKeyClass as String: kSecAttrKeyClassPrivate] as CFDictionary
        let key = try #require(SecKeyCreateWithData(TestCertificates.leafKey as CFData, attributes, nil))
        let identity = try #require(SecIdentityCreate(nil, leaf, key))
        let token = try #require(sec_identity_create(identity))
        #expect(SecCertificateCopyPublicKey(leaf) != nil)
        #expect(SecCertificateCopySerialNumber(leaf) as Data? == Data([1, 2, 3, 4, 5]))
        #expect(Set([leaf, try certificate(TestCertificates.leaf)]).count == 1)
        #expect(Set([key, key]).count == 1)
        #expect(Set([identity, identity]).count == 1)

        let options = _SecProtocolOptions()
        sec_protocol_options_set_local_identity(options, token)
        sec_protocol_options_set_max_tls_protocol_version(options, .TLSv13)
        #expect(options.maxVersion == .TLSv13)
        sec_protocol_options_set_tls_min_version(options, .tlsProtocol12)
        sec_protocol_options_set_tls_max_version(options, .tlsProtocol13)
        sec_protocol_options_add_tls_ciphersuite_group(options, .ATS)
        sec_protocol_options_set_tls_false_start_enabled(options, true)
        sec_protocol_options_set_tls_is_fallback_attempt(options, true)
        sec_protocol_options_set_tls_ocsp_enabled(options, true)
        sec_protocol_options_set_tls_renegotiation_enabled(options, true)
        sec_protocol_options_set_tls_resumption_enabled(options, false)
        sec_protocol_options_set_tls_sct_enabled(options, true)
        #expect(options.localIdentity != nil)
        #expect(options.minVersion == .TLSv12 && options.maxVersion == .TLSv13)
        #expect(options.ciphersuiteGroups == [.ats])
        #expect(options.falseStartEnabled && options.isFallbackAttempt && options.ocspEnabled)
        #expect(options.renegotiationEnabled && !options.resumptionEnabled && options.sctEnabled)

        let metadata = _SecProtocolMetadata(protocolVersion: .TLSv13, ciphersuite: .CHACHA20_POLY1305_SHA256,
            negotiatedProtocol: "h2", serverName: "example.test", peerCertificates: [leaf], signatureAlgorithms: [0x0804])
        sec_protocol_options_set_challenge_block(options, { _, done in done(token) }, .main)
        sec_protocol_options_set_key_update_block(options, { _, done in done() }, .main)
        var events: [String] = []
        options.challengeBlock?.0(metadata) { if $0 != nil { events.append("identity") } }
        options.keyUpdateBlock?.0(metadata) { events.append("updated") }
        #expect(events == ["identity", "updated"])
        #expect(sec_protocol_metadata_get_negotiated_protocol_version(metadata) == .tlsProtocol13)
        let name = try #require(sec_protocol_metadata_copy_server_name(metadata))
        defer { free(UnsafeMutablePointer(mutating: name)) }
        #expect(String(cString: name) == "example.test")
    }

    @Test func evaluatesOnlyAgainstFixtureAnchor() async throws {
        let leaf = try certificate(TestCertificates.leaf)
        let issuer = try certificate(TestCertificates.intermediate)
        let root = try certificate(TestCertificates.root)
        let policy = SecPolicyCreateBasicX509()
        #expect(Set([policy, policy]).count == 1)
        let policies = [policy] as CFArray
        var chain: SecTrust?
        var single: SecTrust?
        #expect(SecTrustCreateWithCertificates([leaf, issuer] as CFArray, policies, &chain) == errSecSuccess)
        #expect(SecTrustCreateWithCertificates(leaf, policies, &single) == errSecSuccess)
        let trust = try #require(chain)
        let other = try #require(single)
        #expect(Set([trust, trust, other]).count == 2)
        #expect(SecTrustSetAnchorCertificates(trust, [root] as CFArray) == errSecSuccess)
        #expect(SecTrustSetAnchorCertificatesOnly(trust, true) == errSecSuccess)
        let date = Date(timeIntervalSince1970: 1_811_808_000)
        #expect(SecTrustSetVerifyDate(trust, date as CFDate) == errSecSuccess)
        let verified = await withCheckedContinuation { continuation in
            let status = SecTrustEvaluateAsync(trust, DispatchQueue.global()) { returned, result in
                continuation.resume(returning: returned == trust && result == .unspecified)
            }
            if status != errSecSuccess { continuation.resume(returning: false) }
        }
        #expect(verified)
    }

    @Test func securityObjectTypesAndCompatibilityValues() throws {
        let acl = try #require(SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlocked, .userPresence, nil))
        #expect(Set([acl, acl]).count == 1)
        #expect(Set([SecAccessControlGetTypeID(), SecPolicyGetTypeID(), SecIdentityGetTypeID(), SecTrustGetTypeID()]).count == 4)
        #expect(!SEC_OS_OSX_INCLUDES)
        #expect(kSecRevocationPreferCRL == 4)
        #expect(kSecRevocationNetworkAccessDisabled == 16)
        let flags: [SecAccessControlCreateFlags] = [.touchIDAny, .touchIDCurrentSet, .devicePasscode, .or, .and, .applicationPassword]
        #expect(flags.map(\.rawValue) == [1, 3, 4, 14, 15, 31].map { 1 << $0 })
        let padding: [SecPadding] = [.OAEP, .sigRaw, .PKCS1MD2, .PKCS1MD5, .PKCS1SHA1, .PKCS1SHA224, .PKCS1SHA384, .PKCS1SHA512]
        #expect(padding.map(\.rawValue) == [2, 0x4000, 0x8000, 0x8001, 0x8002, 0x8003, 0x8005, 0x8006])
    }
}
