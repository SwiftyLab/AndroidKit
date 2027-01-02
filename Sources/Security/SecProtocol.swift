import Foundation

// TLS options and the metadata of a negotiated session, as the objects Network's TLS API hands out. The options
// are kept on the object and read back by whatever sets up the connection; the metadata describes a session that
// has been negotiated.

/// The options of a TLS session: versions, cipher suites, ALPN protocols, the server name, the local identity and
/// the verify, challenge and key update blocks.
public final class _SecProtocolOptions: NSObject, OS_sec_protocol_options, @unchecked Sendable {
    public var minVersion: tls_protocol_version_t
    public var maxVersion: tls_protocol_version_t
    public var applicationProtocols: [String] = []
    public var ciphersuites: [tls_ciphersuite_t] = []
    public var ciphersuiteNumbers: [SSLCipherSuite] = []
    public var ciphersuiteGroups: [tls_ciphersuite_group_t] = []
    public var serverName: String?
    public var localIdentity: sec_identity_t?
    public var peerAuthenticationRequired = false
    public var falseStartEnabled = false
    public var isFallbackAttempt = false
    public var ocspEnabled = false
    public var renegotiationEnabled = false
    public var resumptionEnabled = true
    public var sctEnabled = false
    public var ticketsEnabled = true
    public var verifyBlock: (sec_protocol_verify_t, DispatchQueue)?
    public var challengeBlock: (sec_protocol_challenge_t, DispatchQueue)?
    public var keyUpdateBlock: (sec_protocol_key_update_t, DispatchQueue)?

    /// TLS options (`datagram` for DTLS) with the default version range.
    public init(datagram: Bool = false) {
        minVersion = datagram ? sec_protocol_options_get_default_min_dtls_protocol_version() : sec_protocol_options_get_default_min_tls_protocol_version()
        maxVersion = datagram ? sec_protocol_options_get_default_max_dtls_protocol_version() : sec_protocol_options_get_default_max_tls_protocol_version()
        super.init()
    }

    /// Whether the settings match; blocks and identities are compared by identity.
    func matches(_ other: _SecProtocolOptions) -> Bool {
        minVersion == other.minVersion && maxVersion == other.maxVersion && applicationProtocols == other.applicationProtocols
            && ciphersuites == other.ciphersuites && ciphersuiteNumbers == other.ciphersuiteNumbers
            && ciphersuiteGroups == other.ciphersuiteGroups && serverName == other.serverName
            && localIdentity === other.localIdentity && peerAuthenticationRequired == other.peerAuthenticationRequired
            && falseStartEnabled == other.falseStartEnabled && isFallbackAttempt == other.isFallbackAttempt
            && ocspEnabled == other.ocspEnabled && renegotiationEnabled == other.renegotiationEnabled
            && resumptionEnabled == other.resumptionEnabled && sctEnabled == other.sctEnabled
            && ticketsEnabled == other.ticketsEnabled && verifyBlock == nil && other.verifyBlock == nil
            && challengeBlock == nil && other.challengeBlock == nil && keyUpdateBlock == nil && other.keyUpdateBlock == nil
    }
}

/// What a negotiated TLS session agreed on, and the peer's certificates.
public final class _SecProtocolMetadata: NSObject, OS_sec_protocol_metadata, @unchecked Sendable {
    public let protocolVersion: tls_protocol_version_t
    public let ciphersuite: tls_ciphersuite_t
    public let negotiatedProtocol: String?
    public let serverName: String?
    public let peerCertificates: [SecCertificate]
    public let signatureAlgorithms: [UInt16]
    public let earlyDataAccepted: Bool
    /// The distinguished names of the certificate authorities a server's certificate request accepts.
    public let acceptableIssuers: [Data]
    private var cStrings: [UnsafeMutablePointer<CChar>] = []
    private let lock = NSLock()

    public init(protocolVersion: tls_protocol_version_t, ciphersuite: tls_ciphersuite_t, negotiatedProtocol: String? = nil,
                serverName: String? = nil, peerCertificates: [SecCertificate] = [], signatureAlgorithms: [UInt16] = [],
                earlyDataAccepted: Bool = false, acceptableIssuers: [Data] = []) {
        self.protocolVersion = protocolVersion
        self.ciphersuite = ciphersuite
        self.negotiatedProtocol = negotiatedProtocol
        self.serverName = serverName
        self.peerCertificates = peerCertificates
        self.signatureAlgorithms = signatureAlgorithms
        self.earlyDataAccepted = earlyDataAccepted
        self.acceptableIssuers = acceptableIssuers
        super.init()
    }

    deinit { cStrings.forEach { free($0) } }

    /// A C string that lives as long as the metadata.
    func borrowed(_ string: String?) -> UnsafePointer<CChar>? {
        guard let string, let copy = strdup(string) else { return nil }
        lock.withLock { cStrings.append(copy) }
        return UnsafePointer(copy)
    }
}

private func options(_ o: sec_protocol_options_t) -> _SecProtocolOptions? { o as? _SecProtocolOptions }
private func metadata(_ m: sec_protocol_metadata_t) -> _SecProtocolMetadata? { m as? _SecProtocolMetadata }

private func version(_ old: SSLProtocol) -> tls_protocol_version_t? {
    switch old.rawValue {
    case 4, 5: return tls_protocol_version_t(rawValue: 0x0301)
    case 7: return tls_protocol_version_t(rawValue: 0x0302)
    case 8: return .TLSv12
    case 10, 999: return .TLSv13
    case 9: return tls_protocol_version_t(rawValue: 0xFEFF)
    case 11: return .DTLSv12
    default: return nil
    }
}

private func oldVersion(_ v: tls_protocol_version_t) -> SSLProtocol {
    let raw: Int32
    switch v.rawValue {
    case 0x0301: raw = 4
    case 0x0302: raw = 7
    case 0x0303: raw = 8
    case 0x0304: raw = 10
    case 0xFEFF: raw = 9
    case 0xFEFD: raw = 11
    default: raw = 0
    }
    return SSLProtocol(rawValue: raw)!
}

// MARK: Options

public func sec_protocol_options_get_default_min_tls_protocol_version() -> tls_protocol_version_t { .TLSv12 }
public func sec_protocol_options_get_default_max_tls_protocol_version() -> tls_protocol_version_t { .TLSv13 }
public func sec_protocol_options_get_default_min_dtls_protocol_version() -> tls_protocol_version_t { .DTLSv12 }
public func sec_protocol_options_get_default_max_dtls_protocol_version() -> tls_protocol_version_t { .DTLSv12 }

/// Whether two option objects have the same settings.
public func sec_protocol_options_are_equal(_ optionsA: sec_protocol_options_t, _ optionsB: sec_protocol_options_t) -> Bool {
    if optionsA === optionsB { return true }
    guard let a = options(optionsA), let b = options(optionsB) else { return false }
    return a.matches(b)
}

public func sec_protocol_options_set_min_tls_protocol_version(_ options: sec_protocol_options_t, _ version: tls_protocol_version_t) {
    Security.options(options)?.minVersion = version
}

public func sec_protocol_options_set_max_tls_protocol_version(_ options: sec_protocol_options_t, _ version: tls_protocol_version_t) {
    Security.options(options)?.maxVersion = version
}

public func sec_protocol_options_set_tls_min_version(_ options: sec_protocol_options_t, _ version: SSLProtocol) {
    if let v = Security.version(version) { Security.options(options)?.minVersion = v }
}

public func sec_protocol_options_set_tls_max_version(_ options: sec_protocol_options_t, _ version: SSLProtocol) {
    if let v = Security.version(version) { Security.options(options)?.maxVersion = v }
}

/// Adds an ALPN protocol, such as "h2", to those offered.
public func sec_protocol_options_add_tls_application_protocol(_ options: sec_protocol_options_t, _ application_protocol: UnsafePointer<CChar>) {
    Security.options(options)?.applicationProtocols.append(String(cString: application_protocol))
}

public func sec_protocol_options_append_tls_ciphersuite(_ options: sec_protocol_options_t, _ ciphersuite: tls_ciphersuite_t) {
    Security.options(options)?.ciphersuites.append(ciphersuite)
}

public func sec_protocol_options_add_tls_ciphersuite(_ options: sec_protocol_options_t, _ ciphersuite: SSLCipherSuite) {
    guard let o = Security.options(options) else { return }
    if let suite = tls_ciphersuite_t(rawValue: ciphersuite) { o.ciphersuites.append(suite) } else { o.ciphersuiteNumbers.append(ciphersuite) }
}

public func sec_protocol_options_append_tls_ciphersuite_group(_ options: sec_protocol_options_t, _ group: tls_ciphersuite_group_t) {
    Security.options(options)?.ciphersuiteGroups.append(group)
}

public func sec_protocol_options_add_tls_ciphersuite_group(_ options: sec_protocol_options_t, _ group: SSLCiphersuiteGroup) {
    if let g = tls_ciphersuite_group_t(rawValue: UInt16(group.rawValue)) { Security.options(options)?.ciphersuiteGroups.append(g) }
}

public func sec_protocol_options_set_tls_server_name(_ options: sec_protocol_options_t, _ server_name: UnsafePointer<CChar>) {
    Security.options(options)?.serverName = String(cString: server_name)
}

public func sec_protocol_options_set_local_identity(_ options: sec_protocol_options_t, _ identity: sec_identity_t) {
    Security.options(options)?.localIdentity = identity
}

public func sec_protocol_options_set_peer_authentication_required(_ options: sec_protocol_options_t, _ peer_authentication_required: Bool) {
    Security.options(options)?.peerAuthenticationRequired = peer_authentication_required
}

public func sec_protocol_options_set_tls_false_start_enabled(_ options: sec_protocol_options_t, _ false_start_enabled: Bool) {
    Security.options(options)?.falseStartEnabled = false_start_enabled
}

public func sec_protocol_options_set_tls_is_fallback_attempt(_ options: sec_protocol_options_t, _ is_fallback_attempt: Bool) {
    Security.options(options)?.isFallbackAttempt = is_fallback_attempt
}

public func sec_protocol_options_set_tls_ocsp_enabled(_ options: sec_protocol_options_t, _ ocsp_enabled: Bool) {
    Security.options(options)?.ocspEnabled = ocsp_enabled
}

public func sec_protocol_options_set_tls_renegotiation_enabled(_ options: sec_protocol_options_t, _ renegotiation_enabled: Bool) {
    Security.options(options)?.renegotiationEnabled = renegotiation_enabled
}

public func sec_protocol_options_set_tls_resumption_enabled(_ options: sec_protocol_options_t, _ resumption_enabled: Bool) {
    Security.options(options)?.resumptionEnabled = resumption_enabled
}

public func sec_protocol_options_set_tls_sct_enabled(_ options: sec_protocol_options_t, _ sct_enabled: Bool) {
    Security.options(options)?.sctEnabled = sct_enabled
}

public func sec_protocol_options_set_tls_tickets_enabled(_ options: sec_protocol_options_t, _ tickets_enabled: Bool) {
    Security.options(options)?.ticketsEnabled = tickets_enabled
}

public func sec_protocol_options_set_verify_block(_ options: sec_protocol_options_t, _ verify_block: @escaping sec_protocol_verify_t, _ verify_block_queue: dispatch_queue_t) {
    Security.options(options)?.verifyBlock = (verify_block, verify_block_queue)
}

public func sec_protocol_options_set_challenge_block(_ options: sec_protocol_options_t, _ challenge_block: @escaping sec_protocol_challenge_t, _ challenge_queue: dispatch_queue_t) {
    Security.options(options)?.challengeBlock = (challenge_block, challenge_queue)
}

public func sec_protocol_options_set_key_update_block(_ options: sec_protocol_options_t, _ key_update_block: @escaping sec_protocol_key_update_t, _ key_update_queue: dispatch_queue_t) {
    Security.options(options)?.keyUpdateBlock = (key_update_block, key_update_queue)
}

// MARK: Metadata

public func sec_protocol_metadata_get_negotiated_tls_protocol_version(_ metadata: sec_protocol_metadata_t) -> tls_protocol_version_t {
    Security.metadata(metadata)?.protocolVersion ?? .TLSv12
}

public func sec_protocol_metadata_get_negotiated_protocol_version(_ metadata: sec_protocol_metadata_t) -> SSLProtocol {
    Security.metadata(metadata).map { oldVersion($0.protocolVersion) } ?? SSLProtocol(rawValue: 0)!
}

public func sec_protocol_metadata_get_negotiated_tls_ciphersuite(_ metadata: sec_protocol_metadata_t) -> tls_ciphersuite_t {
    Security.metadata(metadata)?.ciphersuite ?? .AES_128_GCM_SHA256
}

public func sec_protocol_metadata_get_negotiated_ciphersuite(_ metadata: sec_protocol_metadata_t) -> SSLCipherSuite {
    Security.metadata(metadata)?.ciphersuite.rawValue ?? 0
}

/// The ALPN protocol agreed on; the pointer lives as long as the metadata.
public func sec_protocol_metadata_get_negotiated_protocol(_ metadata: sec_protocol_metadata_t) -> UnsafePointer<CChar>? {
    guard let m = Security.metadata(metadata) else { return nil }
    return m.borrowed(m.negotiatedProtocol)
}

/// A copy of the ALPN protocol agreed on, which the caller frees.
public func sec_protocol_metadata_copy_negotiated_protocol(_ metadata: sec_protocol_metadata_t) -> UnsafePointer<CChar>? {
    Security.metadata(metadata)?.negotiatedProtocol.flatMap { strdup($0) }.map { UnsafePointer($0) }
}

/// The server name the client asked for; the pointer lives as long as the metadata.
public func sec_protocol_metadata_get_server_name(_ metadata: sec_protocol_metadata_t) -> UnsafePointer<CChar>? {
    guard let m = Security.metadata(metadata) else { return nil }
    return m.borrowed(m.serverName)
}

/// A copy of the server name, which the caller frees.
public func sec_protocol_metadata_copy_server_name(_ metadata: sec_protocol_metadata_t) -> UnsafePointer<CChar>? {
    Security.metadata(metadata)?.serverName.flatMap { strdup($0) }.map { UnsafePointer($0) }
}

public func sec_protocol_metadata_get_early_data_accepted(_ metadata: sec_protocol_metadata_t) -> Bool {
    Security.metadata(metadata)?.earlyDataAccepted ?? false
}

/// Calls `handler` with each of the peer's certificates, leaf first; false when there are none.
public func sec_protocol_metadata_access_peer_certificate_chain(_ metadata: sec_protocol_metadata_t, _ handler: @escaping (sec_certificate_t) -> Void) -> Bool {
    guard let m = Security.metadata(metadata), !m.peerCertificates.isEmpty else { return false }
    for certificate in m.peerCertificates {
        if let object = sec_certificate_create(certificate) { handler(object) }
    }
    return true
}

/// Calls `handler` with each signature algorithm the peer supports; false when none are known.
public func sec_protocol_metadata_access_supported_signature_algorithms(_ metadata: sec_protocol_metadata_t, _ handler: @escaping (UInt16) -> Void) -> Bool {
    guard let m = Security.metadata(metadata), !m.signatureAlgorithms.isEmpty else { return false }
    m.signatureAlgorithms.forEach(handler)
    return true
}

/// Whether two sessions' peers present the same certificates.
public func sec_protocol_metadata_peers_are_equal(_ metadataA: sec_protocol_metadata_t, _ metadataB: sec_protocol_metadata_t) -> Bool {
    guard let a = Security.metadata(metadataA), let b = Security.metadata(metadataB) else { return false }
    return a.peerCertificates.map { SecCertificateCopyData($0) as Data } == b.peerCertificates.map { SecCertificateCopyData($0) as Data }
}

/// Whether two sessions' certificate requests ask for the same thing: the same signature algorithms and issuers.
public func sec_protocol_metadata_challenge_parameters_are_equal(_ metadataA: sec_protocol_metadata_t, _ metadataB: sec_protocol_metadata_t) -> Bool {
    guard let a = Security.metadata(metadataA), let b = Security.metadata(metadataB) else { return false }
    return a.signatureAlgorithms == b.signatureAlgorithms && a.acceptableIssuers == b.acceptableIssuers
}
