import Crypto
import _CryptoExtras
import Foundation

/// An RSA or elliptic-curve key (public or private), held in memory and used through swift-crypto; or, on Android,
/// a private key made in the Android Keystore (`kSecAttrTokenIDSecureEnclave`), used there through JNI.
public final class SecKey: Hashable, @unchecked Sendable {
    enum Material {
        case rsaPrivate(_RSA.Signing.PrivateKey)
        case rsaPublic(_RSA.Signing.PublicKey)
        case ecPrivate(ECCurve, Data)
        case ecPublic(ECCurve, Data)
        /// A Keystore private key: its alias and its public key's X9.63 bytes.
        case keystore(String, Data)
    }

    let material: Material
    /// The attributes it was made with (label, tag, permanence, usage flags) that `SecKeyCopyAttributes` returns.
    var extraAttributes: [String: Any]
    /// Called when the last reference goes (a temporary Keystore key deletes itself).
    var onRelease: (() -> Void)?

    init(_ material: Material, attributes: [String: Any] = [:]) {
        self.material = material
        extraAttributes = attributes
    }

    deinit { onRelease?() }

    public static func == (lhs: SecKey, rhs: SecKey) -> Bool {
        lhs === rhs || (lhs.isPrivate == rhs.isPrivate && lhs.identityBytes == rhs.identityBytes)
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(isPrivate)
        hasher.combine(identityBytes)
    }

    /// What two keys compare by: their external form, or a Keystore key's alias.
    private var identityBytes: Data {
        if case .keystore(let alias, _) = material { return Data(alias.utf8) }
        return externalRepresentation ?? Data()
    }

    var isPrivate: Bool {
        switch material {
        case .rsaPrivate, .ecPrivate, .keystore: return true
        case .rsaPublic, .ecPublic: return false
        }
    }

    var isRSA: Bool {
        switch material {
        case .rsaPrivate, .rsaPublic: return true
        default: return false
        }
    }

    var curve: ECCurve? {
        switch material {
        case .ecPrivate(let curve, _), .ecPublic(let curve, _): return curve
        case .keystore: return .p256
        default: return nil
        }
    }

    var sizeInBits: Int {
        switch material {
        case .rsaPrivate(let key): return key.keySizeInBits
        case .rsaPublic(let key): return key.keySizeInBits
        default: return curve?.bits ?? 0
        }
    }

    /// iOS's external form: PKCS #1 for RSA, X9.63 (`04 || X || Y`, then `K` for a private key) for EC. Nil for a
    /// Keystore key, whose private part can't leave the Keystore.
    var externalRepresentation: Data? {
        switch material {
        case .rsaPrivate(let key): return key.derRepresentation
        case .rsaPublic(let key): return key.pkcs1DERRepresentation
        case .ecPrivate(_, let x963), .ecPublic(_, let x963): return x963
        case .keystore: return nil
        }
    }

    /// The public half's external form.
    var publicRepresentation: Data? {
        switch material {
        case .rsaPrivate(let key): return key.publicKey.pkcs1DERRepresentation
        case .rsaPublic(let key): return key.pkcs1DERRepresentation
        case .ecPrivate(let curve, let x963): return x963.prefix(1 + 2 * curve.coordinateBytes)
        case .ecPublic(_, let x963): return x963
        case .keystore(_, let publicX963): return publicX963
        }
    }

    var publicKey: SecKey? {
        switch material {
        case .rsaPrivate(let key): return SecKey(.rsaPublic(key.publicKey))
        case .rsaPublic: return self
        case .ecPrivate(let curve, _), .ecPublic(let curve, _):
            return publicRepresentation.map { SecKey(.ecPublic(curve, $0)) }
        case .keystore(_, let publicX963): return SecKey(.ecPublic(.p256, publicX963))
        }
    }

    /// The SHA-1 of the public key's external form: iOS's `kSecAttrApplicationLabel`, and a certificate's
    /// `kSecAttrPublicKeyHash`.
    var applicationLabel: Data {
        Data(Insecure.SHA1.hash(data: publicRepresentation ?? Data()))
    }

    var isExtractable: Bool {
        if case .keystore = material { return false }
        return ParsedQuery.bool(extraAttributes[kSecAttrIsExtractable] ?? true) ?? true
    }

    /// A certificate's public key.
    convenience init?(publicKeyInfo certificate: X509Certificate) {
        switch certificate.publicKeyAlgorithm {
        case OID.rsaEncryption:
            guard let key = try? _RSA.Signing.PublicKey(unsafeDERRepresentation: certificate.publicKeyInfo) else { return nil }
            self.init(.rsaPublic(key))
        case OID.ecPublicKey:
            guard let curve = certificate.publicKeyParameter.flatMap(ECCurve.init(oid:)),
                  curve.isValidPublic(certificate.publicKeyBits) else { return nil }
            self.init(.ecPublic(curve, certificate.publicKeyBits))
        default:
            return nil
        }
    }

    /// A key from iOS's external form, given its type and class.
    convenience init(externalRepresentation data: Data, rsa: Bool, isPrivate: Bool) throws {
        if rsa {
            if isPrivate {
                self.init(.rsaPrivate(try _RSA.Signing.PrivateKey(unsafeDERRepresentation: data)))
            } else {
                self.init(.rsaPublic(try _RSA.Signing.PublicKey(unsafeDERRepresentation: data)))
            }
            return
        }
        for curve in ECCurve.allCases {
            if isPrivate, data.count == 1 + 3 * curve.coordinateBytes {
                guard curve.isValidPrivate(data) else { throw KeyError.invalid }
                self.init(.ecPrivate(curve, data))
                return
            }
            if !isPrivate, data.count == 1 + 2 * curve.coordinateBytes {
                guard curve.isValidPublic(data) else { throw KeyError.invalid }
                self.init(.ecPublic(curve, data))
                return
            }
        }
        throw KeyError.invalid
    }
}

public typealias SecKeyRef = SecKey

enum KeyError: Error {
    case invalid
    case unsupported(String)
    case failed(String)
    /// A Keystore key bound to user authentication was used without a recent one.
    case needsUserAuthentication
}

/// The NIST curves swift-crypto has.
enum ECCurve: CaseIterable {
    case p256, p384, p521

    init?(oid: String) {
        switch oid {
        case OID.p256: self = .p256
        case OID.p384: self = .p384
        case OID.p521: self = .p521
        default: return nil
        }
    }

    init?(bits: Int) {
        switch bits {
        case 256: self = .p256
        case 384: self = .p384
        case 521: self = .p521
        default: return nil
        }
    }

    var bits: Int {
        switch self {
        case .p256: return 256
        case .p384: return 384
        case .p521: return 521
        }
    }

    var coordinateBytes: Int { (bits + 7) / 8 }
    /// AES key size ECIES uses with this curve.
    var eciesKeyBytes: Int { bits > 256 ? 32 : 16 }

    func isValidPublic(_ x963: Data) -> Bool {
        switch self {
        case .p256: return (try? P256.Signing.PublicKey(x963Representation: x963)) != nil
        case .p384: return (try? P384.Signing.PublicKey(x963Representation: x963)) != nil
        case .p521: return (try? P521.Signing.PublicKey(x963Representation: x963)) != nil
        }
    }

    func isValidPrivate(_ x963: Data) -> Bool {
        switch self {
        case .p256: return (try? P256.Signing.PrivateKey(x963Representation: x963)) != nil
        case .p384: return (try? P384.Signing.PrivateKey(x963Representation: x963)) != nil
        case .p521: return (try? P521.Signing.PrivateKey(x963Representation: x963)) != nil
        }
    }

    /// A new private key's X9.63 form.
    func generate() -> Data {
        switch self {
        case .p256: return P256.Signing.PrivateKey(compactRepresentable: false).x963Representation
        case .p384: return P384.Signing.PrivateKey(compactRepresentable: false).x963Representation
        case .p521: return P521.Signing.PrivateKey(compactRepresentable: false).x963Representation
        }
    }

    // ECDSA over a digest, in DER (X9.62) or raw `r || s` (RFC 4754).

    func sign(_ x963: Data, digest: AnyDigest, raw: Bool) throws -> Data {
        switch self {
        case .p256:
            let signature = try digest.apply { try P256.Signing.PrivateKey(x963Representation: x963).signature(for: $0) }
            return raw ? signature.rawRepresentation : signature.derRepresentation
        case .p384:
            let signature = try digest.apply { try P384.Signing.PrivateKey(x963Representation: x963).signature(for: $0) }
            return raw ? signature.rawRepresentation : signature.derRepresentation
        case .p521:
            let signature = try digest.apply { try P521.Signing.PrivateKey(x963Representation: x963).signature(for: $0) }
            return raw ? signature.rawRepresentation : signature.derRepresentation
        }
    }

    func verify(_ publicX963: Data, digest: AnyDigest, signature: Data, raw: Bool) -> Bool {
        switch self {
        case .p256:
            guard let key = try? P256.Signing.PublicKey(x963Representation: publicX963),
                  let parsed = raw ? try? P256.Signing.ECDSASignature(rawRepresentation: signature)
                                   : try? P256.Signing.ECDSASignature(derRepresentation: signature) else { return false }
            return digest.apply { key.isValidSignature(parsed, for: $0) }
        case .p384:
            guard let key = try? P384.Signing.PublicKey(x963Representation: publicX963),
                  let parsed = raw ? try? P384.Signing.ECDSASignature(rawRepresentation: signature)
                                   : try? P384.Signing.ECDSASignature(derRepresentation: signature) else { return false }
            return digest.apply { key.isValidSignature(parsed, for: $0) }
        case .p521:
            guard let key = try? P521.Signing.PublicKey(x963Representation: publicX963),
                  let parsed = raw ? try? P521.Signing.ECDSASignature(rawRepresentation: signature)
                                   : try? P521.Signing.ECDSASignature(derRepresentation: signature) else { return false }
            return digest.apply { key.isValidSignature(parsed, for: $0) }
        }
    }

    /// The ECDH shared secret's bytes, with `privateX963`'s key and `publicX963`'s.
    func sharedSecret(_ privateX963: Data, _ publicX963: Data) throws -> Data {
        let secret: SharedSecret
        switch self {
        case .p256:
            secret = try P256.KeyAgreement.PrivateKey(x963Representation: privateX963)
                .sharedSecretFromKeyAgreement(with: P256.KeyAgreement.PublicKey(x963Representation: publicX963))
        case .p384:
            secret = try P384.KeyAgreement.PrivateKey(x963Representation: privateX963)
                .sharedSecretFromKeyAgreement(with: P384.KeyAgreement.PublicKey(x963Representation: publicX963))
        case .p521:
            secret = try P521.KeyAgreement.PrivateKey(x963Representation: privateX963)
                .sharedSecretFromKeyAgreement(with: P521.KeyAgreement.PublicKey(x963Representation: publicX963))
        }
        return secret.withUnsafeBytes { Data($0) }
    }
}

// MARK: Digests

/// The hashes the algorithms name.
enum HashKind {
    case sha1, sha256, sha384, sha512

    var byteCount: Int {
        switch self {
        case .sha1: return 20
        case .sha256: return 32
        case .sha384: return 48
        case .sha512: return 64
        }
    }

    init?(byteCount: Int) {
        switch byteCount {
        case 20: self = .sha1
        case 32: self = .sha256
        case 48: self = .sha384
        case 64: self = .sha512
        default: return nil
        }
    }

    func hash(_ data: Data) -> AnyDigest {
        switch self {
        case .sha1: return .sha1(Insecure.SHA1.hash(data: data))
        case .sha256: return .sha256(SHA256.hash(data: data))
        case .sha384: return .sha384(SHA384.hash(data: data))
        case .sha512: return .sha512(SHA512.hash(data: data))
        }
    }

    /// ANSI X9.63's key derivation: the hashes of `secret || counter || sharedInfo` for counters 1, 2, ...
    func x963Key(_ secret: Data, sharedInfo: Data, count: Int) -> Data {
        var output = Data()
        var counter: UInt32 = 1
        while output.count < count {
            var block = secret
            withUnsafeBytes(of: counter.bigEndian) { block.append(contentsOf: $0) }
            block.append(sharedInfo)
            output.append(hash(block).bytes)
            counter += 1
        }
        return output.prefix(count)
    }
}

/// A digest of one of swift-crypto's types, so signing calls can take a digest computed elsewhere.
enum AnyDigest {
    case sha1(Insecure.SHA1Digest)
    case sha256(SHA256Digest)
    case sha384(SHA384Digest)
    case sha512(SHA512Digest)

    /// A digest given as bytes (`...Digest...` algorithms take the digest, not the message).
    init(bytes: Data, kind: HashKind) throws {
        guard bytes.count == kind.byteCount else { throw KeyError.failed("the digest must be \(kind.byteCount) bytes") }
        switch kind {
        case .sha1: self = .sha1(try Self.rebuild(bytes, like: Insecure.SHA1.hash(data: Data())))
        case .sha256: self = .sha256(try Self.rebuild(bytes, like: SHA256.hash(data: Data())))
        case .sha384: self = .sha384(try Self.rebuild(bytes, like: SHA384.hash(data: Data())))
        case .sha512: self = .sha512(try Self.rebuild(bytes, like: SHA512.hash(data: Data())))
        }
    }

    /// swift-crypto's digests are plain words with no public initializer: this copies `bytes` over a digest's
    /// storage, and checks that the result reads back as the same bytes.
    private static func rebuild<D: Digest>(_ bytes: Data, like template: D) throws -> D {
        var digest = template
        let size = MemoryLayout<D>.size
        guard size >= bytes.count else { throw KeyError.unsupported("digest layout") }
        withUnsafeMutableBytes(of: &digest) { raw in
            for index in 0..<size { raw[index] = 0 }
            bytes.copyBytes(to: raw.bindMemory(to: UInt8.self).baseAddress!, count: bytes.count)
        }
        let readBack = digest.withUnsafeBytes { Data($0) }
        guard readBack == bytes else { throw KeyError.unsupported("digest layout") }
        return digest
    }

    func apply<R>(_ body: (any Digest) throws -> R) rethrows -> R {
        switch self {
        case .sha1(let digest): return try body(digest)
        case .sha256(let digest): return try body(digest)
        case .sha384(let digest): return try body(digest)
        case .sha512(let digest): return try body(digest)
        }
    }

    func rsaSign(_ key: _RSA.Signing.PrivateKey, padding: _RSA.Signing.Padding) throws -> Data {
        switch self {
        case .sha1(let digest): return try key.signature(for: digest, padding: padding).rawRepresentation
        case .sha256(let digest): return try key.signature(for: digest, padding: padding).rawRepresentation
        case .sha384(let digest): return try key.signature(for: digest, padding: padding).rawRepresentation
        case .sha512(let digest): return try key.signature(for: digest, padding: padding).rawRepresentation
        }
    }

    func rsaVerify(_ key: _RSA.Signing.PublicKey, signature: Data, padding: _RSA.Signing.Padding) -> Bool {
        let parsed = _RSA.Signing.RSASignature(rawRepresentation: signature)
        switch self {
        case .sha1(let digest): return key.isValidSignature(parsed, for: digest, padding: padding)
        case .sha256(let digest): return key.isValidSignature(parsed, for: digest, padding: padding)
        case .sha384(let digest): return key.isValidSignature(parsed, for: digest, padding: padding)
        case .sha512(let digest): return key.isValidSignature(parsed, for: digest, padding: padding)
        }
    }

    var bytes: Data { apply { $0.withUnsafeBytes { Data($0) } } }
}
