import Foundation
import Security
import Testing

@Suite struct SecProtocolOptionsTests {
    @Test func optionsKeepTheirSettings() {
        let tls = _SecProtocolOptions()
        #expect(tls.minVersion == sec_protocol_options_get_default_min_tls_protocol_version())
        #expect(tls.maxVersion == .TLSv13)
        #expect(_SecProtocolOptions(datagram: true).minVersion == .DTLSv12)
        let options: sec_protocol_options_t = tls
        sec_protocol_options_set_min_tls_protocol_version(options, .TLSv13)
        sec_protocol_options_add_tls_application_protocol(options, "h2")
        sec_protocol_options_add_tls_application_protocol(options, "http/1.1")
        sec_protocol_options_append_tls_ciphersuite(options, .AES_128_GCM_SHA256)
        sec_protocol_options_add_tls_ciphersuite(options, 0x1302)
        sec_protocol_options_append_tls_ciphersuite_group(options, .ats)
        sec_protocol_options_set_tls_server_name(options, "example.com")
        sec_protocol_options_set_peer_authentication_required(options, true)
        sec_protocol_options_set_tls_tickets_enabled(options, false)
        #expect(tls.minVersion == .TLSv13)
        #expect(tls.applicationProtocols == ["h2", "http/1.1"])
        #expect(tls.ciphersuites == [.AES_128_GCM_SHA256, .AES_256_GCM_SHA384])
        #expect(tls.ciphersuiteGroups == [.ats])
        #expect(tls.serverName == "example.com")
        #expect(tls.peerAuthenticationRequired && !tls.ticketsEnabled)

        let other = _SecProtocolOptions()
        #expect(!sec_protocol_options_are_equal(options, other))
        sec_protocol_options_set_min_tls_protocol_version(other, .TLSv13)
        sec_protocol_options_add_tls_application_protocol(other, "h2")
        sec_protocol_options_add_tls_application_protocol(other, "http/1.1")
        sec_protocol_options_append_tls_ciphersuite(other, .AES_128_GCM_SHA256)
        sec_protocol_options_append_tls_ciphersuite(other, .AES_256_GCM_SHA384)
        sec_protocol_options_append_tls_ciphersuite_group(other, .ats)
        sec_protocol_options_set_tls_server_name(other, "example.com")
        sec_protocol_options_set_peer_authentication_required(other, true)
        sec_protocol_options_set_tls_tickets_enabled(other, false)
        #expect(sec_protocol_options_are_equal(options, other))
        sec_protocol_options_set_verify_block(other, { _, _, complete in complete(true) }, .main)
        #expect(other.verifyBlock != nil)
        #expect(!sec_protocol_options_are_equal(options, other))
    }

    @Test func metadataDescribesTheSession() throws {
        let leaf = try #require(SecCertificateCreateWithData(nil, TestCertificates.leaf as CFData))
        let session = _SecProtocolMetadata(protocolVersion: .TLSv13, ciphersuite: .CHACHA20_POLY1305_SHA256, negotiatedProtocol: "h2",
                                           serverName: "example.com", peerCertificates: [leaf], signatureAlgorithms: [0x0804])
        let metadata: sec_protocol_metadata_t = session
        #expect(sec_protocol_metadata_get_negotiated_tls_protocol_version(metadata) == .TLSv13)
        #expect(sec_protocol_metadata_get_negotiated_tls_ciphersuite(metadata) == .CHACHA20_POLY1305_SHA256)
        #expect(sec_protocol_metadata_get_negotiated_ciphersuite(metadata) == 0x1303)
        #expect(sec_protocol_metadata_get_negotiated_protocol(metadata).map { String(cString: $0) } == "h2")
        #expect(sec_protocol_metadata_get_server_name(metadata).map { String(cString: $0) } == "example.com")
        let copy = try #require(sec_protocol_metadata_copy_negotiated_protocol(metadata))
        #expect(String(cString: copy) == "h2")
        free(UnsafeMutablePointer(mutating: copy))
        var certificates = 0
        #expect(sec_protocol_metadata_access_peer_certificate_chain(metadata) { _ in certificates += 1 })
        #expect(certificates == 1)
        var algorithms: [UInt16] = []
        #expect(sec_protocol_metadata_access_supported_signature_algorithms(metadata) { algorithms.append($0) })
        #expect(algorithms == [0x0804])
        let same = _SecProtocolMetadata(protocolVersion: .TLSv12, ciphersuite: .AES_128_GCM_SHA256, peerCertificates: [leaf], signatureAlgorithms: [0x0804])
        #expect(sec_protocol_metadata_peers_are_equal(metadata, same))
        #expect(sec_protocol_metadata_challenge_parameters_are_equal(metadata, same))
        #expect(!sec_protocol_metadata_peers_are_equal(metadata, _SecProtocolMetadata(protocolVersion: .TLSv12, ciphersuite: .AES_128_GCM_SHA256)))
        #expect(!sec_protocol_metadata_get_early_data_accepted(metadata))
    }
}
