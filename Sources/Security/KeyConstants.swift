import Foundation

// The keys and values for keys, certificates, identities, policies, trust results and imports. String values follow
// iOS's where they're known, so dictionaries printed on either platform read alike; keys are `CFString` and values
// that go into dictionaries are `NSString`, as in Constants.swift.

// MARK: Key attributes

/// What kind of key: `kSecAttrKeyTypeRSA` or `kSecAttrKeyTypeECSECPrimeRandom`.
public let kSecAttrKeyType: CFString = "type"
/// The key's size in bits (a number, or a string of digits): 1024 to 8192 for RSA; 256, 384 or 521 for EC.
public let kSecAttrKeySizeInBits: CFString = "bsiz"
/// The key's effective size in bits.
public let kSecAttrEffectiveKeySize: CFString = "esiz"
/// Public, private or symmetric: one of the `kSecAttrKeyClass` values.
public let kSecAttrKeyClass: CFString = "kcls"
/// The SHA-1 of the public key, set for every key and used to pair a key with its certificate.
public let kSecAttrApplicationLabel: CFString = "klbl"
/// Data of the caller's own that a stored key is found by.
public let kSecAttrApplicationTag: CFString = "atag"
/// Whether `SecKeyCreateRandomKey` keeps the key in the keychain.
public let kSecAttrIsPermanent: CFString = "perm"
/// Accepted and returned; keys made here are always usable.
public let kSecAttrIsSensitive: CFString = "sens"
/// Whether `SecKeyCopyExternalRepresentation` may export the key.
public let kSecAttrIsExtractable: CFString = "extr"
public let kSecAttrCanEncrypt: CFString = "encr"
public let kSecAttrCanDecrypt: CFString = "decr"
public let kSecAttrCanDerive: CFString = "drve"
public let kSecAttrCanSign: CFString = "sign"
public let kSecAttrCanVerify: CFString = "vrfy"
public let kSecAttrCanWrap: CFString = "wrap"
public let kSecAttrCanUnwrap: CFString = "unwp"
/// Where the key lives: `kSecAttrTokenIDSecureEnclave` for a key in the device's secure hardware.
public let kSecAttrTokenID: CFString = "tkid"
/// A `SecAccessControl` for the item.
public let kSecAttrAccessControl: CFString = "accc"
/// The attributes of the private key `SecKeyCreateRandomKey` makes (a dictionary).
public let kSecPrivateKeyAttrs: CFString = "private"
/// The attributes of the public key `SecKeyCreateRandomKey` makes (a dictionary).
public let kSecPublicKeyAttrs: CFString = "public"
/// Accepted and ignored: nothing syncs.
public let kSecAttrSyncViewHint: CFString = "vwht"
/// An item's persistent reference, in the attributes `kSecReturnAttributes` returns.
public let kSecAttrPersistentReference: CFString = "persistref"
/// The same as `kSecAttrPersistentReference` (iOS's older spelling).
public let kSecAttrPersistantReference: CFString = "persistref"

public let kSecAttrKeyTypeRSA: NSString = secValue("42")
/// Elliptic-curve keys on the NIST P-256, P-384 and P-521 curves.
public let kSecAttrKeyTypeECSECPrimeRandom: NSString = secValue("73")
/// The same as `kSecAttrKeyTypeECSECPrimeRandom`.
public let kSecAttrKeyTypeEC: NSString = secValue("73")
public let kSecAttrKeyClassPublic: NSString = secValue("0")
public let kSecAttrKeyClassPrivate: NSString = secValue("1")
public let kSecAttrKeyClassSymmetric: NSString = secValue("2")
/// As a `kSecAttrTokenID`: a P-256 key made in the Android Keystore (backed by the TEE or StrongBox), whose private
/// part never leaves it.
public let kSecAttrTokenIDSecureEnclave: NSString = secValue("com.apple.setoken")
@available(Android, unavailable, message: "Not available on Android: there are no CryptoTokenKit tokens such as smart cards")
public let kSecAttrAccessGroupToken: NSString = secValue("com.apple.token")

// MARK: Certificate attributes

/// The certificate's type (a number), stored with a certificate item.
public let kSecAttrCertificateType: CFString = "ctyp"
/// The certificate's encoding (a number), stored with a certificate item.
public let kSecAttrCertificateEncoding: CFString = "cenc"
/// The DER of the certificate's subject name.
public let kSecAttrSubject: CFString = "subj"
/// The DER of the certificate's issuer name.
public let kSecAttrIssuer: CFString = "issr"
/// The certificate's serial number's bytes.
public let kSecAttrSerialNumber: CFString = "slnr"
/// The certificate's subject key identifier extension.
public let kSecAttrSubjectKeyID: CFString = "skid"
/// The SHA-1 of the certificate's public key, the same as its private key's `kSecAttrApplicationLabel`.
public let kSecAttrPublicKeyHash: CFString = "pkhh"

// MARK: More internet password protocols and authentication types

public let kSecAttrProtocolFTPAccount: NSString = secValue("ftpa")
public let kSecAttrProtocolNNTP: NSString = secValue("nntp")
public let kSecAttrProtocolPOP3: NSString = secValue("pop3")
public let kSecAttrProtocolTelnet: NSString = secValue("teln")
public let kSecAttrProtocolIRC: NSString = secValue("irc ")
public let kSecAttrProtocolAFP: NSString = secValue("afp ")
public let kSecAttrProtocolAppleTalk: NSString = secValue("atlk")
public let kSecAttrProtocolLDAP: NSString = secValue("ldap")
public let kSecAttrProtocolSMB: NSString = secValue("smb ")
public let kSecAttrProtocolHTTPProxy: NSString = secValue("htpx")
public let kSecAttrProtocolHTTPSProxy: NSString = secValue("htsx")
public let kSecAttrProtocolFTPProxy: NSString = secValue("ftpx")
public let kSecAttrProtocolSOCKS: NSString = secValue("sox ")
public let kSecAttrProtocolLDAPS: NSString = secValue("ldps")
public let kSecAttrProtocolTelnetS: NSString = secValue("tels")
public let kSecAttrProtocolIMAPS: NSString = secValue("imps")
public let kSecAttrProtocolIRCS: NSString = secValue("ircs")
public let kSecAttrProtocolPOP3S: NSString = secValue("pops")
public let kSecAttrProtocolFTPS: NSString = secValue("ftps")
public let kSecAttrProtocolNNTPS: NSString = secValue("ntps")
public let kSecAttrProtocolIPP: NSString = secValue("ipp ")
public let kSecAttrProtocolEPPC: NSString = secValue("eppc")
public let kSecAttrProtocolRTSP: NSString = secValue("rtsp")
public let kSecAttrProtocolRTSPProxy: NSString = secValue("rtsx")
public let kSecAttrProtocolDAAP: NSString = secValue("daap")
public let kSecAttrAuthenticationTypeNTLM: NSString = secValue("ntlm")
public let kSecAttrAuthenticationTypeMSN: NSString = secValue("msna")
public let kSecAttrAuthenticationTypeDPA: NSString = secValue("dpaa")
public let kSecAttrAuthenticationTypeRPA: NSString = secValue("rpaa")

// MARK: More search keys

/// Certificates and identities whose chain passes this `SecPolicy`.
public let kSecMatchPolicy: CFString = "m_Policy"
/// Only these items (an array of item references): accepted and ignored.
public let kSecMatchItemList: CFString = "m_ItemList"
/// Accepted and ignored: there's one keychain.
public let kSecMatchSearchList: CFString = "m_SearchList"
/// Certificates and identities issued by one of these names (DER data): accepted and ignored.
public let kSecMatchIssuers: CFString = "m_Issuers"
/// Certificates with this email address: accepted and ignored.
public let kSecMatchEmailAddressIfPresent: CFString = "m_EmailAddressIfPresent"
/// Certificates whose subject contains this string: accepted and ignored.
public let kSecMatchSubjectContains: CFString = "m_SubjectContains"
/// Certificates for this host or its subdomains: accepted and ignored.
public let kSecMatchHostOrSubdomainOfHost: CFString = "m_HostOrSubdomainOfHost"
/// Only trusted certificates: accepted and ignored.
public let kSecMatchTrustedOnly: CFString = "m_TrustedOnly"
/// Certificates valid on this date: accepted and ignored.
public let kSecMatchValidOnDate: CFString = "m_ValidOnDate"

// MARK: More options

/// An authentication context to use: accepted and ignored (nothing asks the user).
public let kSecUseAuthenticationContext: CFString = "u_AuthCtx"
/// Accepted and ignored.
@available(*, deprecated)
public let kSecUseItemList: CFString = "u_ItemList"
/// Accepted and ignored.
@available(*, deprecated, message: "Use kSecUseAuthenticationUI")
public let kSecUseNoAuthenticationUI: CFString = "u_NoAuthUI"
@available(*, deprecated, message: "Use a LocalAuthentication context")
public let kSecUseAuthenticationUIAllow: NSString = secValue("u_AuthUIA")
@available(*, deprecated, message: "Use a LocalAuthentication context")
public let kSecUseAuthenticationUIFail: NSString = secValue("u_AuthUIF")
public let kSecUseAuthenticationUISkip: NSString = secValue("u_AuthUIS")

// MARK: Policies

/// Basic X.509 checks: the chain, signatures and validity dates.
public let kSecPolicyAppleX509Basic: NSString = secValue("1.2.840.113635.100.1.2")
/// TLS: the basic checks, plus the host name and the server (or client) purpose.
public let kSecPolicyAppleSSL: NSString = secValue("1.2.840.113635.100.1.3")
public let kSecPolicyAppleSMIME: NSString = secValue("1.2.840.113635.100.1.8")
public let kSecPolicyAppleEAP: NSString = secValue("1.2.840.113635.100.1.9")
public let kSecPolicyAppleIPsec: NSString = secValue("1.2.840.113635.100.1.11")
public let kSecPolicyAppleTimeStamping: NSString = secValue("1.2.840.113635.100.1.20")
/// Revocation checking (see `SecPolicyCreateRevocation`).
public let kSecPolicyAppleRevocation: NSString = secValue("1.2.840.113635.100.1.32")
@available(Android, unavailable, message: "Not available on Android: Apple code signing has no Android counterpart")
public let kSecPolicyAppleCodeSigning: NSString = secValue("1.2.840.113635.100.1.16")
@available(Android, unavailable, message: "Not available on Android: Mac App Store receipts don't exist there")
public let kSecPolicyMacAppStoreReceipt: NSString = secValue("1.2.840.113635.100.1.19")
@available(Android, unavailable, message: "Not available on Android: Apple ID certificates don't exist there")
public let kSecPolicyAppleIDValidation: NSString = secValue("1.2.840.113635.100.1.30")
@available(Android, unavailable, message: "Not available on Android: Wallet pass signing is Apple's")
public let kSecPolicyApplePassbookSigning: NSString = secValue("1.2.840.113635.100.1.33")
@available(Android, unavailable, message: "Not available on Android: Apple Pay issuer certificates are Apple's")
public let kSecPolicyApplePayIssuerEncryption: NSString = secValue("1.2.840.113635.100.1.39")
public let kSecPolicyAppleSSLServer: NSString = secValue("sslServer")
public let kSecPolicyAppleSSLClient: NSString = secValue("sslClient")
public let kSecPolicyAppleEAPServer: NSString = secValue("eapServer")
public let kSecPolicyAppleEAPClient: NSString = secValue("eapClient")
public let kSecPolicyAppleIPSecServer: NSString = secValue("ipsecServer")
public let kSecPolicyAppleIPSecClient: NSString = secValue("ipsecClient")

/// A policy property: its identifier, one of the `kSecPolicyApple` values.
public let kSecPolicyOid: CFString = "SecPolicyOid"
/// A policy property: the host name (TLS) the leaf certificate must be for.
public let kSecPolicyName: CFString = "SecPolicyName"
/// A policy property: true to check a client's certificate rather than a server's.
public let kSecPolicyClient: CFString = "SecPolicyClient"
/// A policy property: the `kSecRevocation` flags of a revocation policy.
public let kSecPolicyRevocationFlags: CFString = "SecPolicyRevocationFlags"
@available(Android, unavailable, message: "Not available on Android: Apple developer team identifiers don't exist there")
public let kSecPolicyTeamIdentifier: CFString = "SecPolicyTeamIdentifier"

public var kSecRevocationOCSPMethod: CFOptionFlags { 1 << 0 }
public var kSecRevocationCRLMethod: CFOptionFlags { 1 << 1 }
public var kSecRevocationPreferCRL: CFOptionFlags { 1 << 2 }
public var kSecRevocationRequirePositiveResponse: CFOptionFlags { 1 << 3 }
public var kSecRevocationNetworkAccessDisabled: CFOptionFlags { 1 << 4 }
public var kSecRevocationUseAnyAvailableMethod: CFOptionFlags { kSecRevocationOCSPMethod | kSecRevocationCRLMethod }

// MARK: Trust results

/// The keys of `SecTrustCopyResult`'s dictionary.
public let kSecTrustEvaluationDate: CFString = "TrustEvaluationDate"
public let kSecTrustExtendedValidation: CFString = "TrustExtendedValidation"
public let kSecTrustOrganizationName: CFString = "Organization"
public let kSecTrustResultValue: CFString = "TrustResultValue"
public let kSecTrustRevocationChecked: CFString = "TrustRevocationChecked"
public let kSecTrustRevocationValidUntilDate: CFString = "TrustExpirationDate"
public let kSecTrustCertificateTransparency: CFString = "TrustCertificateTransparency"
@available(*, deprecated)
public let kSecTrustCertificateTransparencyWhiteList: CFString = "TrustCertificateTransparencyWhiteList"
public let kSecTrustQCStatements: CFString = "TrustQCStatements"
public let kSecTrustQWACValidation: CFString = "TrustQWACValidation"

/// The keys of `SecTrustCopyProperties`' dictionaries.
public let kSecPropertyTypeTitle: CFString = "title"
public let kSecPropertyTypeError: CFString = "error"

// MARK: Imports

/// The password of a PKCS #12 file, for `SecPKCS12Import`.
public let kSecImportExportPassphrase: CFString = "passphrase"
/// Accepted: imports never go into the keychain.
public let kSecImportToMemoryOnly: CFString = "memory"
/// The keys of each dictionary `SecPKCS12Import` returns.
public let kSecImportItemLabel: CFString = "label"
public let kSecImportItemKeyID: CFString = "keyid"
public let kSecImportItemTrust: CFString = "trust"
public let kSecImportItemCertChain: CFString = "chain"
public let kSecImportItemIdentity: CFString = "identity"

// MARK: Shared web credentials

/// A shared password's key in the dictionaries `SecRequestSharedWebCredential` returns.
public let kSecSharedPassword: CFString = "spwd"
