import Crypto
import Foundation

/// An X.509 certificate, read from its DER encoding (in Swift, the same on every platform).
public final class SecCertificate: Hashable, @unchecked Sendable {
    let der: Data
    let parsed: X509Certificate

    init(der: Data, parsed: X509Certificate) {
        self.der = der
        self.parsed = parsed
    }

    public static func == (lhs: SecCertificate, rhs: SecCertificate) -> Bool { lhs.der == rhs.der }
    public func hash(into hasher: inout Hasher) { hasher.combine(der) }
}

public typealias SecCertificateRef = SecCertificate

/// What's read from a certificate.
struct X509Certificate {
    struct Name {
        /// The whole Name, as DER.
        let der: Data
        /// Each attribute (OID, text), in order.
        let attributes: [(oid: String, value: String)]

        func values(_ oid: String) -> [String] { attributes.filter { $0.oid == oid }.map(\.value) }
    }

    struct Extension {
        let oid: String
        let critical: Bool
        let value: ArraySlice<UInt8>
    }

    let tbs: Data
    let version: Int
    let serial: Data
    let signatureAlgorithm: String
    let signature: Data
    let issuer: Name
    let subject: Name
    let notBefore: Date
    let notAfter: Date
    /// The SubjectPublicKeyInfo's DER, its algorithm and the algorithm's parameter OID (an EC key's curve).
    let publicKeyInfo: Data
    let publicKeyAlgorithm: String
    let publicKeyParameter: String?
    let publicKeyBits: Data
    let extensions: [Extension]

    // Extensions read for evaluation and the accessors.
    var dnsNames: [String] = []
    var emailNames: [String] = []
    var ipAddresses: [Data] = []
    var isCA = false
    var pathLength: Int?
    var keyUsage: UInt16?
    var extendedKeyUsage: [String]?
    var subjectKeyID: Data?
    var authorityKeyID: Data?
    var hasNameConstraints = false

    static let knownExtensions: Set<String> = [
        OID.subjectAltName, OID.basicConstraints, OID.keyUsage, OID.extendedKeyUsage, OID.subjectKeyID,
        OID.authorityKeyID, OID.certificatePolicies, OID.crlDistributionPoints, OID.authorityInfoAccess,
        OID.policyConstraints, OID.inhibitAnyPolicy, OID.ctPoison, OID.sctList, OID.nameConstraints,
    ]

    init(der data: Data) throws {
        let bytes = ArraySlice([UInt8](data))
        let certificate = try DERReader.single(bytes)
        guard certificate.tag == DERTag.sequence else { throw DERError.malformed }
        var outer = DERReader(certificate.contents)
        let tbsElement = try outer.next(DERTag.sequence)
        let algorithm = try outer.next(DERTag.sequence)
        let signatureElement = try outer.next(DERTag.bitString)
        guard outer.isAtEnd else { throw DERError.malformed }
        tbs = Data(tbsElement.encoded)
        var algorithmReader = DERReader(algorithm.contents)
        signatureAlgorithm = try algorithmReader.next().objectIdentifier()
        signature = Data(try signatureElement.bitStringBytes())

        var reader = DERReader(tbsElement.contents)
        if let explicitVersion = try reader.optional(0xA0) {
            version = try DERReader.single(explicitVersion.contents).integer() + 1
        } else {
            version = 1
        }
        let serialElement = try reader.next(DERTag.integer)
        serial = Data(serialElement.contents)
        _ = try reader.next(DERTag.sequence)
        issuer = try Self.name(try reader.next(DERTag.sequence))
        var validity = DERReader(try reader.next(DERTag.sequence).contents)
        notBefore = try validity.next().time()
        notAfter = try validity.next().time()
        subject = try Self.name(try reader.next(DERTag.sequence))
        let spki = try reader.next(DERTag.sequence)
        publicKeyInfo = Data(spki.encoded)
        var spkiReader = DERReader(spki.contents)
        var keyAlgorithm = DERReader(try spkiReader.next(DERTag.sequence).contents)
        publicKeyAlgorithm = try keyAlgorithm.next().objectIdentifier()
        if let parameter = try keyAlgorithm.optional(DERTag.objectIdentifier) {
            publicKeyParameter = try parameter.objectIdentifier()
        } else {
            publicKeyParameter = nil
        }
        publicKeyBits = Data(try spkiReader.next(DERTag.bitString).bitStringBytes())
        _ = try reader.optional(0x81)
        _ = try reader.optional(0x82)
        var found: [Extension] = []
        if let wrapper = try reader.optional(0xA3) {
            let list = try DERReader.single(wrapper.contents)
            for element in try list.children() {
                var fields = DERReader(element.contents)
                let oid = try fields.next().objectIdentifier()
                let critical = try fields.optional(DERTag.boolean)?.boolean() ?? false
                let value = try fields.next(DERTag.octetString)
                found.append(Extension(oid: oid, critical: critical, value: value.contents))
            }
        }
        guard reader.isAtEnd else { throw DERError.malformed }
        extensions = found
        for item in found { try read(item) }
    }

    private mutating func read(_ item: Extension) throws {
        let value = try DERReader.single(item.value)
        switch item.oid {
        case OID.subjectAltName:
            for name in try value.children() {
                switch name.tag {
                case 0x81: if let text = name.string() { emailNames.append(text) }
                case 0x82: if let text = name.string() { dnsNames.append(text) }
                case 0x87: ipAddresses.append(Data(name.contents))
                default: break
                }
            }
        case OID.basicConstraints:
            var fields = DERReader(value.contents)
            isCA = try fields.optional(DERTag.boolean)?.boolean() ?? false
            pathLength = try fields.optional(DERTag.integer)?.integer()
        case OID.keyUsage:
            let bits = value.contents.dropFirst()
            var usage: UInt16 = 0
            if let first = bits.first { usage = UInt16(first) << 8 }
            if bits.count > 1 { usage |= UInt16(bits[bits.startIndex + 1]) }
            keyUsage = usage
        case OID.extendedKeyUsage:
            extendedKeyUsage = try value.children().map { try $0.objectIdentifier() }
        case OID.subjectKeyID:
            subjectKeyID = Data(value.contents)
        case OID.authorityKeyID:
            authorityKeyID = try value.children().first(where: { $0.tag == 0x80 }).map { Data($0.contents) }
        case OID.nameConstraints:
            hasNameConstraints = true
        default:
            break
        }
    }

    private static func name(_ element: DERElement) throws -> Name {
        var attributes: [(String, String)] = []
        for set in try element.children() {
            guard set.tag == DERTag.set else { throw DERError.malformed }
            for pair in try set.children() {
                var fields = DERReader(pair.contents)
                let oid = try fields.next().objectIdentifier()
                let value = try fields.next()
                if let text = value.string() { attributes.append((oid, text)) }
            }
        }
        return Name(der: Data(element.encoded), attributes: attributes)
    }

    /// Whether key usage allows a purpose (bit 0 is digitalSignature, 5 is keyCertSign); no extension allows all.
    func allowsKeyUsage(bit: Int) -> Bool {
        guard let keyUsage else { return true }
        return keyUsage & (UInt16(0x8000) >> UInt16(bit)) != 0
    }

    /// The SHA-1 of the public key's bits: iOS's public key hash.
    var publicKeyHash: Data { Data(Insecure.SHA1.hash(data: publicKeyBits)) }

    /// A Name with its strings trimmed, inner runs of spaces made one, and ASCII letters upper-cased, each as a
    /// UTF8String: what normalized names compare by.
    static func normalized(_ name: Name) -> Data {
        var sets: [[UInt8]] = []
        for (oid, value) in name.attributes {
            let collapsed = value.split(whereSeparator: \.isWhitespace).joined(separator: " ").uppercased()
            let pair = DER.sequence([DER.objectIdentifier(oid), DER.encode(DERTag.utf8String, Array(collapsed.utf8))])
            sets.append(DER.encode(DERTag.set, pair))
        }
        return Data(DER.sequence(sets))
    }
}

enum OID {
    static let commonName = "2.5.4.3"
    static let organization = "2.5.4.10"
    static let organizationalUnit = "2.5.4.11"
    static let emailAddress = "1.2.840.113549.1.9.1"

    static let subjectKeyID = "2.5.29.14"
    static let keyUsage = "2.5.29.15"
    static let subjectAltName = "2.5.29.17"
    static let basicConstraints = "2.5.29.19"
    static let nameConstraints = "2.5.29.30"
    static let crlDistributionPoints = "2.5.29.31"
    static let certificatePolicies = "2.5.29.32"
    static let policyConstraints = "2.5.29.36"
    static let authorityKeyID = "2.5.29.35"
    static let extendedKeyUsage = "2.5.29.37"
    static let inhibitAnyPolicy = "2.5.29.54"
    static let authorityInfoAccess = "1.3.6.1.5.5.7.1.1"
    static let ctPoison = "1.3.6.1.4.1.11129.2.4.3"
    static let sctList = "1.3.6.1.4.1.11129.2.4.2"

    static let serverAuth = "1.3.6.1.5.5.7.3.1"
    static let clientAuth = "1.3.6.1.5.5.7.3.2"
    static let anyExtendedKeyUsage = "2.5.29.37.0"

    static let rsaEncryption = "1.2.840.113549.1.1.1"
    static let sha1WithRSA = "1.2.840.113549.1.1.5"
    static let sha256WithRSA = "1.2.840.113549.1.1.11"
    static let sha384WithRSA = "1.2.840.113549.1.1.12"
    static let sha512WithRSA = "1.2.840.113549.1.1.13"
    static let ecPublicKey = "1.2.840.10045.2.1"
    static let ecdsaWithSHA256 = "1.2.840.10045.4.3.2"
    static let ecdsaWithSHA384 = "1.2.840.10045.4.3.3"
    static let ecdsaWithSHA512 = "1.2.840.10045.4.3.4"
    static let p256 = "1.2.840.10045.3.1.7"
    static let p384 = "1.3.132.0.34"
    static let p521 = "1.3.132.0.35"
}

// MARK: Calls

/// The type number of certificates.
public func SecCertificateGetTypeID() -> CFTypeID { SecTypeID.certificate }

/// A certificate from its DER encoding, or nil if `data` isn't a DER X.509 certificate.
public func SecCertificateCreateWithData(_ allocator: CFAllocator?, _ data: CFData) -> SecCertificate? {
    let bytes = Data(referencing: data)
    guard let parsed = try? X509Certificate(der: bytes) else { return nil }
    return SecCertificate(der: bytes, parsed: parsed)
}

/// The certificate's DER encoding.
public func SecCertificateCopyData(_ certificate: SecCertificate) -> CFData {
    NSData(data: certificate.der)
}

/// A short name for the certificate: its subject's common name, or else an email address, a DNS name, or its
/// organization.
public func SecCertificateCopySubjectSummary(_ certificate: SecCertificate) -> CFString? {
    let parsed = certificate.parsed
    return parsed.subject.values(OID.commonName).last
        ?? parsed.subject.values(OID.emailAddress).first
        ?? parsed.emailNames.first
        ?? parsed.dnsNames.first
        ?? parsed.subject.values(OID.organizationalUnit).last
        ?? parsed.subject.values(OID.organization).last
}

/// Sets `commonName` to the subject's (last) common name, or nil if it has none. Returns `errSecSuccess`.
public func SecCertificateCopyCommonName(_ certificate: SecCertificate, _ commonName: UnsafeMutablePointer<CFString?>) -> OSStatus {
    commonName.pointee = certificate.parsed.subject.values(OID.commonName).last
    return errSecSuccess
}

/// Sets `emailAddresses` to the subject's email addresses and the alternative names' ones. Returns `errSecSuccess`.
public func SecCertificateCopyEmailAddresses(_ certificate: SecCertificate, _ emailAddresses: UnsafeMutablePointer<CFArray?>) -> OSStatus {
    let parsed = certificate.parsed
    emailAddresses.pointee = parsed.subject.values(OID.emailAddress) + parsed.emailNames
    return errSecSuccess
}

/// The certificate's public key: RSA, or EC on P-256, P-384 or P-521; nil for other kinds.
public func SecCertificateCopyKey(_ certificate: SecCertificate) -> SecKey? {
    SecKey(publicKeyInfo: certificate.parsed)
}

/// The same as `SecCertificateCopyKey`.
@available(*, deprecated, renamed: "SecCertificateCopyKey")
public func SecCertificateCopyPublicKey(_ certificate: SecCertificate) -> SecKey? {
    SecKey(publicKeyInfo: certificate.parsed)
}

/// The serial number's bytes (the DER INTEGER's contents).
public func SecCertificateCopySerialNumberData(_ certificate: SecCertificate, _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> CFData? {
    NSData(data: certificate.parsed.serial)
}

/// The serial number's bytes.
@available(*, deprecated, renamed: "SecCertificateCopySerialNumberData")
public func SecCertificateCopySerialNumber(_ certificate: SecCertificate) -> CFData? {
    NSData(data: certificate.parsed.serial)
}

/// The issuer's name, normalized (trimmed, spaces collapsed, upper-cased) and DER-encoded.
public func SecCertificateCopyNormalizedIssuerSequence(_ certificate: SecCertificate) -> CFData? {
    NSData(data: X509Certificate.normalized(certificate.parsed.issuer))
}

/// The subject's name, normalized (trimmed, spaces collapsed, upper-cased) and DER-encoded.
public func SecCertificateCopyNormalizedSubjectSequence(_ certificate: SecCertificate) -> CFData? {
    NSData(data: X509Certificate.normalized(certificate.parsed.subject))
}

/// The first day the certificate is valid.
public func SecCertificateCopyNotValidBeforeDate(_ certificate: SecCertificate) -> CFDate? {
    certificate.parsed.notBefore as NSDate
}

/// The last moment the certificate is valid.
public func SecCertificateCopyNotValidAfterDate(_ certificate: SecCertificate) -> CFDate? {
    certificate.parsed.notAfter as NSDate
}
