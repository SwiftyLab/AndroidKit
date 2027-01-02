// The enumerations and option sets of Security's API, with iOS's raw values.

// MARK: Trust results

/// The outcome of a trust evaluation.
public enum SecTrustResultType: UInt32, Sendable {
    case invalid = 0
    case proceed = 1
    case deny = 3
    case unspecified = 4
    case recoverableTrustFailure = 5
    case fatalTrustFailure = 6
    case otherError = 7
}

// MARK: Keys

/// What a key is asked to do, for `SecKeyIsAlgorithmSupported`.
public enum SecKeyOperationType: CFIndex, Sendable {
    case sign = 0
    case verify = 1
    case encrypt = 2
    case decrypt = 3
    case keyExchange = 4
}

/// The paddings of the older key calls (`SecKeyRawSign`, `SecKeyEncrypt` and the others).
@available(*, deprecated, message: "Use SecKeyAlgorithm with SecKeyCreateSignature and SecKeyCreateEncryptedData")
public struct SecPadding: OptionSet, Sendable {
    public let rawValue: UInt32
    @available(*, deprecated)
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    @available(*, deprecated) public static var PKCS1: SecPadding { SecPadding(rawValue: 1) }
    @available(*, deprecated) public static var OAEP: SecPadding { SecPadding(rawValue: 2) }
    @available(*, deprecated) public static var sigRaw: SecPadding { SecPadding(rawValue: 0x4000) }
    @available(*, deprecated) public static var PKCS1MD2: SecPadding { SecPadding(rawValue: 0x8000) }
    @available(*, deprecated) public static var PKCS1MD5: SecPadding { SecPadding(rawValue: 0x8001) }
    @available(*, deprecated) public static var PKCS1SHA1: SecPadding { SecPadding(rawValue: 0x8002) }
    @available(*, deprecated) public static var PKCS1SHA224: SecPadding { SecPadding(rawValue: 0x8003) }
    @available(*, deprecated) public static var PKCS1SHA256: SecPadding { SecPadding(rawValue: 0x8004) }
    @available(*, deprecated) public static var PKCS1SHA384: SecPadding { SecPadding(rawValue: 0x8005) }
    @available(*, deprecated) public static var PKCS1SHA512: SecPadding { SecPadding(rawValue: 0x8006) }
}

// MARK: Access control

/// The conditions an access control puts on using an item.
public struct SecAccessControlCreateFlags: OptionSet, Sendable {
    public let rawValue: CFOptionFlags
    public init(rawValue: CFOptionFlags) { self.rawValue = rawValue }

    public static var userPresence: SecAccessControlCreateFlags { SecAccessControlCreateFlags(rawValue: 1 << 0) }
    public static var biometryAny: SecAccessControlCreateFlags { SecAccessControlCreateFlags(rawValue: 1 << 1) }
    @available(*, deprecated, renamed: "biometryAny")
    public static var touchIDAny: SecAccessControlCreateFlags { SecAccessControlCreateFlags(rawValue: 1 << 1) }
    public static var biometryCurrentSet: SecAccessControlCreateFlags { SecAccessControlCreateFlags(rawValue: 1 << 3) }
    @available(*, deprecated, renamed: "biometryCurrentSet")
    public static var touchIDCurrentSet: SecAccessControlCreateFlags { SecAccessControlCreateFlags(rawValue: 1 << 3) }
    public static var devicePasscode: SecAccessControlCreateFlags { SecAccessControlCreateFlags(rawValue: 1 << 4) }
    @available(Android, unavailable, message: "Not available on Android: there's no paired companion device to approve with")
    public static var companion: SecAccessControlCreateFlags { SecAccessControlCreateFlags(rawValue: 1 << 5) }
    public static var or: SecAccessControlCreateFlags { SecAccessControlCreateFlags(rawValue: 1 << 14) }
    public static var and: SecAccessControlCreateFlags { SecAccessControlCreateFlags(rawValue: 1 << 15) }
    public static var privateKeyUsage: SecAccessControlCreateFlags { SecAccessControlCreateFlags(rawValue: 1 << 30) }
    public static var applicationPassword: SecAccessControlCreateFlags { SecAccessControlCreateFlags(rawValue: 1 << 31) }
}

// MARK: Two-QWAC bindings

/// Why a qualified website certificate's TLS binding was rejected (codes in `kSecQWACTLSBindingErrorDomain`).
public enum SecQWACTLSBindingError: CFIndex, Sendable {
    case unavailable = 1
    case malformed = 2
    case profile = 3
    case signature = 4
    case certificate = 5
    case notBound = 6
    case expired = 7
}

/// The error domain of `SecQWACTLSBindingError` codes.
public let kSecQWACTLSBindingErrorDomain: CFString = "com.apple.security.qwac-tls-binding"

// MARK: TLS versions and cipher suites

/// A TLS or DTLS version, by its wire number.
public enum tls_protocol_version_t: UInt16, Sendable {
    @available(*, deprecated, message: "Use TLSv12 or TLSv13")
    case TLSv10 = 0x0301
    @available(*, deprecated, message: "Use TLSv12 or TLSv13")
    case TLSv11 = 0x0302
    case TLSv12 = 0x0303
    case TLSv13 = 0x0304
    @available(*, deprecated, message: "Use DTLSv12")
    case DTLSv10 = 0xFEFF
    case DTLSv12 = 0xFEFD
}

/// A TLS cipher suite, by its IANA number.
public enum tls_ciphersuite_t: UInt16, Sendable {
    @available(*, deprecated) case RSA_WITH_3DES_EDE_CBC_SHA = 0x000A
    case RSA_WITH_AES_128_CBC_SHA = 0x002F
    case RSA_WITH_AES_256_CBC_SHA = 0x0035
    case RSA_WITH_AES_128_GCM_SHA256 = 0x009C
    case RSA_WITH_AES_256_GCM_SHA384 = 0x009D
    case RSA_WITH_AES_128_CBC_SHA256 = 0x003C
    case RSA_WITH_AES_256_CBC_SHA256 = 0x003D
    @available(*, deprecated) case ECDHE_ECDSA_WITH_3DES_EDE_CBC_SHA = 0xC008
    case ECDHE_ECDSA_WITH_AES_128_CBC_SHA = 0xC009
    case ECDHE_ECDSA_WITH_AES_256_CBC_SHA = 0xC00A
    @available(*, deprecated) case ECDHE_RSA_WITH_3DES_EDE_CBC_SHA = 0xC012
    case ECDHE_RSA_WITH_AES_128_CBC_SHA = 0xC013
    case ECDHE_RSA_WITH_AES_256_CBC_SHA = 0xC014
    case ECDHE_ECDSA_WITH_AES_128_CBC_SHA256 = 0xC023
    case ECDHE_ECDSA_WITH_AES_256_CBC_SHA384 = 0xC024
    case ECDHE_RSA_WITH_AES_128_CBC_SHA256 = 0xC027
    case ECDHE_RSA_WITH_AES_256_CBC_SHA384 = 0xC028
    case ECDHE_ECDSA_WITH_AES_128_GCM_SHA256 = 0xC02B
    case ECDHE_ECDSA_WITH_AES_256_GCM_SHA384 = 0xC02C
    case ECDHE_RSA_WITH_AES_128_GCM_SHA256 = 0xC02F
    case ECDHE_RSA_WITH_AES_256_GCM_SHA384 = 0xC030
    case ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256 = 0xCCA8
    case ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256 = 0xCCA9
    case AES_128_GCM_SHA256 = 0x1301
    case AES_256_GCM_SHA384 = 0x1302
    case CHACHA20_POLY1305_SHA256 = 0x1303
}

/// A named set of cipher suites.
public enum tls_ciphersuite_group_t: UInt16, Sendable {
    case `default` = 0
    case compatibility = 1
    case legacy = 2
    case ats = 3
    case ats_compatibility = 4
    case ats_fcp_v2_1 = 5
}

/// The older name of `tls_ciphersuite_group_t`'s sets.
public enum SSLCiphersuiteGroup: Int32, Sendable {
    case `default` = 0
    case compatibility = 1
    case legacy = 2
    case ATS = 3
    case atsCompatibility = 4
    case atsfcp_v2_1 = 5
}

/// The older TLS and SSL version numbers (use `tls_protocol_version_t`).
public enum SSLProtocol: Int32, Sendable {
    @available(*, deprecated) case sslProtocolUnknown = 0
    @available(*, deprecated) case tlsProtocol1 = 4
    @available(*, deprecated) case tlsProtocol11 = 7
    @available(*, deprecated) case tlsProtocol12 = 8
    @available(*, deprecated) case dtlsProtocol1 = 9
    @available(*, deprecated) case tlsProtocol13 = 10
    @available(*, deprecated) case dtlsProtocol12 = 11
    @available(*, deprecated) case tlsProtocolMaxSupported = 999
    @available(*, deprecated) case sslProtocol2 = 1
    @available(*, deprecated) case sslProtocol3 = 2
    @available(*, deprecated) case sslProtocol3Only = 3
    @available(*, deprecated) case tlsProtocol1Only = 5
    @available(*, deprecated) case sslProtocolAll = 6
}
