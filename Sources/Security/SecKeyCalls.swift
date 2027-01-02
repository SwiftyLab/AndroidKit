import Crypto
import _CryptoExtras
import Foundation

/// A key operation's algorithm: the scheme, the padding or format, and the hash. `SecKeyIsAlgorithmSupported` says
/// which ones work with a key here (see docs/frameworks/security.md for the list).
public struct SecKeyAlgorithm: RawRepresentable, Hashable, Sendable {
    public let rawValue: CFString
    public init(rawValue: CFString) { self.rawValue = rawValue }

    public static let ecdhKeyExchangeCofactor = SecKeyAlgorithm(rawValue: "algid:keyexchange:ECDHC")
    public static let ecdhKeyExchangeCofactorX963SHA1 = SecKeyAlgorithm(rawValue: "algid:keyexchange:ECDHC:KDFX963:SHA1")
    public static let ecdhKeyExchangeCofactorX963SHA224 = SecKeyAlgorithm(rawValue: "algid:keyexchange:ECDHC:KDFX963:SHA224")
    public static let ecdhKeyExchangeCofactorX963SHA256 = SecKeyAlgorithm(rawValue: "algid:keyexchange:ECDHC:KDFX963:SHA256")
    public static let ecdhKeyExchangeCofactorX963SHA384 = SecKeyAlgorithm(rawValue: "algid:keyexchange:ECDHC:KDFX963:SHA384")
    public static let ecdhKeyExchangeCofactorX963SHA512 = SecKeyAlgorithm(rawValue: "algid:keyexchange:ECDHC:KDFX963:SHA512")
    public static let ecdhKeyExchangeStandard = SecKeyAlgorithm(rawValue: "algid:keyexchange:ECDH")
    public static let ecdhKeyExchangeStandardX963SHA1 = SecKeyAlgorithm(rawValue: "algid:keyexchange:ECDH:KDFX963:SHA1")
    public static let ecdhKeyExchangeStandardX963SHA224 = SecKeyAlgorithm(rawValue: "algid:keyexchange:ECDH:KDFX963:SHA224")
    public static let ecdhKeyExchangeStandardX963SHA256 = SecKeyAlgorithm(rawValue: "algid:keyexchange:ECDH:KDFX963:SHA256")
    public static let ecdhKeyExchangeStandardX963SHA384 = SecKeyAlgorithm(rawValue: "algid:keyexchange:ECDH:KDFX963:SHA384")
    public static let ecdhKeyExchangeStandardX963SHA512 = SecKeyAlgorithm(rawValue: "algid:keyexchange:ECDH:KDFX963:SHA512")
    public static let ecdsaSignatureDigestRFC4754 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:digest-RFC4754")
    public static let ecdsaSignatureDigestRFC4754SHA1 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:digest-RFC4754:SHA1")
    public static let ecdsaSignatureDigestRFC4754SHA224 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:digest-RFC4754:SHA224")
    public static let ecdsaSignatureDigestRFC4754SHA256 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:digest-RFC4754:SHA256")
    public static let ecdsaSignatureDigestRFC4754SHA384 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:digest-RFC4754:SHA384")
    public static let ecdsaSignatureDigestRFC4754SHA512 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:digest-RFC4754:SHA512")
    public static let ecdsaSignatureDigestX962 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:digest-X962")
    public static let ecdsaSignatureDigestX962SHA1 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:digest-X962:SHA1")
    public static let ecdsaSignatureDigestX962SHA224 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:digest-X962:SHA224")
    public static let ecdsaSignatureDigestX962SHA256 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:digest-X962:SHA256")
    public static let ecdsaSignatureDigestX962SHA384 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:digest-X962:SHA384")
    public static let ecdsaSignatureDigestX962SHA512 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:digest-X962:SHA512")
    public static let ecdsaSignatureMessageRFC4754SHA1 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:message-RFC4754:SHA1")
    public static let ecdsaSignatureMessageRFC4754SHA224 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:message-RFC4754:SHA224")
    public static let ecdsaSignatureMessageRFC4754SHA256 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:message-RFC4754:SHA256")
    public static let ecdsaSignatureMessageRFC4754SHA384 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:message-RFC4754:SHA384")
    public static let ecdsaSignatureMessageRFC4754SHA512 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:message-RFC4754:SHA512")
    public static let ecdsaSignatureMessageX962SHA1 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:message-X962:SHA1")
    public static let ecdsaSignatureMessageX962SHA224 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:message-X962:SHA224")
    public static let ecdsaSignatureMessageX962SHA256 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:message-X962:SHA256")
    public static let ecdsaSignatureMessageX962SHA384 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:message-X962:SHA384")
    public static let ecdsaSignatureMessageX962SHA512 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:message-X962:SHA512")
    @available(*, deprecated, renamed: "ecdsaSignatureDigestRFC4754")
    public static let ecdsaSignatureRFC4754 = SecKeyAlgorithm(rawValue: "algid:sign:ECDSA:RFC4754")
    public static let eciesEncryptionCofactorVariableIVX963SHA224AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:ECIES:ECDHC:KDFX963:SHA224:AESGCM-KDFIV")
    public static let eciesEncryptionCofactorVariableIVX963SHA256AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:ECIES:ECDHC:KDFX963:SHA256:AESGCM-KDFIV")
    public static let eciesEncryptionCofactorVariableIVX963SHA384AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:ECIES:ECDHC:KDFX963:SHA384:AESGCM-KDFIV")
    public static let eciesEncryptionCofactorVariableIVX963SHA512AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:ECIES:ECDHC:KDFX963:SHA512:AESGCM-KDFIV")
    public static let eciesEncryptionCofactorX963SHA1AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:ECIES:ECDHC:KDFX963:SHA1:AESGCM")
    public static let eciesEncryptionCofactorX963SHA224AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:ECIES:ECDHC:KDFX963:SHA224:AESGCM")
    public static let eciesEncryptionCofactorX963SHA256AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:ECIES:ECDHC:KDFX963:SHA256:AESGCM")
    public static let eciesEncryptionCofactorX963SHA384AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:ECIES:ECDHC:KDFX963:SHA384:AESGCM")
    public static let eciesEncryptionCofactorX963SHA512AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:ECIES:ECDHC:KDFX963:SHA512:AESGCM")
    public static let eciesEncryptionStandardVariableIVX963SHA224AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:ECIES:ECDH:KDFX963:SHA224:AESGCM-KDFIV")
    public static let eciesEncryptionStandardVariableIVX963SHA256AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:ECIES:ECDH:KDFX963:SHA256:AESGCM-KDFIV")
    public static let eciesEncryptionStandardVariableIVX963SHA384AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:ECIES:ECDH:KDFX963:SHA384:AESGCM-KDFIV")
    public static let eciesEncryptionStandardVariableIVX963SHA512AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:ECIES:ECDH:KDFX963:SHA512:AESGCM-KDFIV")
    public static let eciesEncryptionStandardX963SHA1AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:ECIES:ECDH:KDFX963:SHA1:AESGCM")
    public static let eciesEncryptionStandardX963SHA224AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:ECIES:ECDH:KDFX963:SHA224:AESGCM")
    public static let eciesEncryptionStandardX963SHA256AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:ECIES:ECDH:KDFX963:SHA256:AESGCM")
    public static let eciesEncryptionStandardX963SHA384AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:ECIES:ECDH:KDFX963:SHA384:AESGCM")
    public static let eciesEncryptionStandardX963SHA512AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:ECIES:ECDH:KDFX963:SHA512:AESGCM")
    public static let rsaEncryptionOAEPSHA1 = SecKeyAlgorithm(rawValue: "algid:encrypt:RSA:OAEP:SHA1")
    public static let rsaEncryptionOAEPSHA1AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:RSA:OAEP:SHA1:AESGCM")
    public static let rsaEncryptionOAEPSHA224 = SecKeyAlgorithm(rawValue: "algid:encrypt:RSA:OAEP:SHA224")
    public static let rsaEncryptionOAEPSHA224AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:RSA:OAEP:SHA224:AESGCM")
    public static let rsaEncryptionOAEPSHA256 = SecKeyAlgorithm(rawValue: "algid:encrypt:RSA:OAEP:SHA256")
    public static let rsaEncryptionOAEPSHA256AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:RSA:OAEP:SHA256:AESGCM")
    public static let rsaEncryptionOAEPSHA384 = SecKeyAlgorithm(rawValue: "algid:encrypt:RSA:OAEP:SHA384")
    public static let rsaEncryptionOAEPSHA384AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:RSA:OAEP:SHA384:AESGCM")
    public static let rsaEncryptionOAEPSHA512 = SecKeyAlgorithm(rawValue: "algid:encrypt:RSA:OAEP:SHA512")
    public static let rsaEncryptionOAEPSHA512AESGCM = SecKeyAlgorithm(rawValue: "algid:encrypt:RSA:OAEP:SHA512:AESGCM")
    public static let rsaEncryptionPKCS1 = SecKeyAlgorithm(rawValue: "algid:encrypt:RSA:PKCS1")
    public static let rsaEncryptionRaw = SecKeyAlgorithm(rawValue: "algid:encrypt:RSA:raw")
    public static let rsaSignatureDigestPKCS1v15Raw = SecKeyAlgorithm(rawValue: "algid:sign:RSA:digest-PKCS1v15")
    public static let rsaSignatureDigestPKCS1v15SHA1 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:digest-PKCS1v15:SHA1")
    public static let rsaSignatureDigestPKCS1v15SHA224 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:digest-PKCS1v15:SHA224")
    public static let rsaSignatureDigestPKCS1v15SHA256 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:digest-PKCS1v15:SHA256")
    public static let rsaSignatureDigestPKCS1v15SHA384 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:digest-PKCS1v15:SHA384")
    public static let rsaSignatureDigestPKCS1v15SHA512 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:digest-PKCS1v15:SHA512")
    public static let rsaSignatureDigestPSSSHA1 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:digest-PSS:SHA1")
    public static let rsaSignatureDigestPSSSHA224 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:digest-PSS:SHA224")
    public static let rsaSignatureDigestPSSSHA256 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:digest-PSS:SHA256")
    public static let rsaSignatureDigestPSSSHA384 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:digest-PSS:SHA384")
    public static let rsaSignatureDigestPSSSHA512 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:digest-PSS:SHA512")
    public static let rsaSignatureMessagePKCS1v15SHA1 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:message-PKCS1v15:SHA1")
    public static let rsaSignatureMessagePKCS1v15SHA224 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:message-PKCS1v15:SHA224")
    public static let rsaSignatureMessagePKCS1v15SHA256 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:message-PKCS1v15:SHA256")
    public static let rsaSignatureMessagePKCS1v15SHA384 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:message-PKCS1v15:SHA384")
    public static let rsaSignatureMessagePKCS1v15SHA512 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:message-PKCS1v15:SHA512")
    public static let rsaSignatureMessagePSSSHA1 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:message-PSS:SHA1")
    public static let rsaSignatureMessagePSSSHA224 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:message-PSS:SHA224")
    public static let rsaSignatureMessagePSSSHA256 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:message-PSS:SHA256")
    public static let rsaSignatureMessagePSSSHA384 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:message-PSS:SHA384")
    public static let rsaSignatureMessagePSSSHA512 = SecKeyAlgorithm(rawValue: "algid:sign:RSA:message-PSS:SHA512")
    public static let rsaSignatureRaw = SecKeyAlgorithm(rawValue: "algid:sign:RSA:raw")
}

/// A parameter of `SecKeyCopyKeyExchangeResult`'s dictionary.
public struct SecKeyKeyExchangeParameter: RawRepresentable, Hashable, Sendable {
    public let rawValue: CFString
    public init(rawValue: CFString) { self.rawValue = rawValue }

    /// How many bytes to derive (a number), for the `X963` algorithms.
    public static let requestedSize = SecKeyKeyExchangeParameter(rawValue: "requestedSize")
    /// Data mixed into the derivation, for the `X963` algorithms.
    public static let sharedInfo = SecKeyKeyExchangeParameter(rawValue: "sharedInfo")
}

/// What an algorithm's name says to do.
enum KeyAlgorithm {
    enum Input { case message(HashKind), digest(HashKind?) }

    case rsaSignature(pss: Bool, Input)
    case ecdsa(raw: Bool, Input)
    case rsaEncryption(_RSA.Encryption.Padding)
    case ecies(hash: HashKind, variableIV: Bool)
    case ecdh(hash: HashKind?)
    case unsupported(String)

    init(_ algorithm: SecKeyAlgorithm) {
        let parts = algorithm.rawValue.split(separator: ":").map(String.init)
        guard parts.count >= 3, parts[0] == "algid" else {
            self = .unsupported("unknown algorithm \(algorithm.rawValue)")
            return
        }
        func hash(_ index: Int) -> HashKind?? {
            guard index < parts.count else { return .some(nil) }
            switch parts[index] {
            case "SHA1": return .some(.sha1)
            case "SHA256": return .some(.sha256)
            case "SHA384": return .some(.sha384)
            case "SHA512": return .some(.sha512)
            default: return nil
            }
        }
        let unsupported = KeyAlgorithm.unsupported("\(algorithm.rawValue) isn't supported here")
        switch (parts[1], parts.count > 2 ? parts[2] : "") {
        case ("sign", "RSA"):
            let kind = parts.count > 3 ? parts[3] : ""
            guard kind.hasSuffix("PKCS1v15") || kind.hasSuffix("PSS"), let digestHash = hash(4), parts.count <= 5 else {
                self = unsupported
                return
            }
            let pss = kind.hasSuffix("PSS")
            if kind.hasPrefix("message") {
                guard let messageHash = digestHash else { self = unsupported; return }
                self = .rsaSignature(pss: pss, .message(messageHash))
            } else {
                // A PKCS #1 v1.5 signature over a bare digest (no DigestInfo) needs raw RSA, which isn't here.
                guard let digestHash else { self = unsupported; return }
                self = .rsaSignature(pss: pss, .digest(digestHash))
            }
        case ("sign", "ECDSA"):
            let kind = parts.count > 3 ? parts[3] : ""
            let raw = kind.hasSuffix("RFC4754")
            guard let digestHash = hash(4), parts.count <= 5 else { self = unsupported; return }
            if kind.hasPrefix("message") {
                guard let messageHash = digestHash else { self = unsupported; return }
                self = .ecdsa(raw: raw, .message(messageHash))
            } else {
                self = .ecdsa(raw: raw, .digest(digestHash))
            }
        case ("encrypt", "RSA"):
            switch Array(parts.dropFirst(3)) {
            case ["PKCS1"]: self = .rsaEncryption(._WEAK_AND_INSECURE_PKCS_V1_5)
            case ["OAEP", "SHA1"]: self = .rsaEncryption(.PKCS1_OAEP)
            case ["OAEP", "SHA256"]: self = .rsaEncryption(.PKCS1_OAEP_SHA256)
            default: self = unsupported
            }
        case ("encrypt", "ECIES"):
            guard parts.count == 7, parts[4] == "KDFX963", let kdfHash = hash(5) ?? nil,
                  parts[6] == "AESGCM" || parts[6] == "AESGCM-KDFIV" else { self = unsupported; return }
            self = .ecies(hash: kdfHash, variableIV: parts[6] == "AESGCM-KDFIV")
        case ("keyexchange", "ECDH"), ("keyexchange", "ECDHC"):
            if parts.count == 3 {
                self = .ecdh(hash: nil)
            } else if parts.count == 5, parts[3] == "KDFX963", let kdfHash = hash(4) ?? nil {
                self = .ecdh(hash: kdfHash)
            } else {
                self = unsupported
            }
        default:
            self = unsupported
        }
    }

    /// Whether `operation` with this algorithm works for `key`.
    func supports(_ operation: SecKeyOperationType, _ key: SecKey) -> Bool {
        switch (self, operation) {
        case (.rsaSignature, .sign), (.rsaEncryption, .decrypt): return key.isRSA && key.isPrivate && !key.isKeystore
        case (.rsaSignature, .verify), (.rsaEncryption, .encrypt): return key.isRSA
        case (.ecdsa, .sign): return key.curve != nil && key.isPrivate
        case (.ecdsa, .verify), (.ecies, .encrypt): return key.curve != nil
        case (.ecies, .decrypt), (.ecdh, .keyExchange): return key.curve != nil && key.isPrivate
        default: return false
        }
    }
}

extension SecKey {
    var isKeystore: Bool {
        if case .keystore = material { return true }
        return false
    }

    /// The digest to sign or verify: the message's hash, or the digest itself.
    private func digest(_ input: KeyAlgorithm.Input, _ data: Data) throws -> AnyDigest {
        switch input {
        case .message(let kind): return kind.hash(data)
        case .digest(let kind?): return try AnyDigest(bytes: data, kind: kind)
        case .digest(nil):
            guard let kind = HashKind(byteCount: data.count) else {
                throw KeyError.unsupported("a digest of \(data.count) bytes")
            }
            return try AnyDigest(bytes: data, kind: kind)
        }
    }

    func sign(_ algorithm: KeyAlgorithm, _ data: Data) throws -> Data {
        guard algorithm.supports(.sign, self) else { throw KeyError.unsupported("this key can't sign with this algorithm") }
        switch (algorithm, material) {
        case (.rsaSignature(let pss, let input), .rsaPrivate(let key)):
            return try digest(input, data).rsaSign(key, padding: pss ? .PSS : .insecurePKCS1v1_5)
        case (.ecdsa(let raw, let input), .ecPrivate(let curve, let x963)):
            return try curve.sign(x963, digest: digest(input, data), raw: raw)
        case (.ecdsa(let raw, let input), .keystore(let alias, _)):
            let der = try KeystoreKeys.sign(alias: alias, digest: digest(input, data))
            return raw ? try P256.Signing.ECDSASignature(derRepresentation: der).rawRepresentation : der
        default:
            throw KeyError.unsupported("this key can't sign with this algorithm")
        }
    }

    func verify(_ algorithm: KeyAlgorithm, _ data: Data, _ signature: Data) throws -> Bool {
        guard algorithm.supports(.verify, self), let publicKey else {
            throw KeyError.unsupported("this key can't verify with this algorithm")
        }
        switch (algorithm, publicKey.material) {
        case (.rsaSignature(let pss, let input), .rsaPublic(let key)):
            return try digest(input, data).rsaVerify(key, signature: signature, padding: pss ? .PSS : .insecurePKCS1v1_5)
        case (.ecdsa(let raw, let input), .ecPublic(let curve, let x963)):
            return curve.verify(x963, digest: try digest(input, data), signature: signature, raw: raw)
        default:
            throw KeyError.unsupported("this key can't verify with this algorithm")
        }
    }

    func encrypt(_ algorithm: KeyAlgorithm, _ plaintext: Data) throws -> Data {
        guard algorithm.supports(.encrypt, self), let publicKey else {
            throw KeyError.unsupported("this key can't encrypt with this algorithm")
        }
        switch (algorithm, publicKey.material) {
        case (.rsaEncryption(let padding), .rsaPublic(let key)):
            return try _RSA.Encryption.PublicKey(unsafeDERRepresentation: key.derRepresentation).encrypt(plaintext, padding: padding)
        case (.ecies(let hash, let variableIV), .ecPublic(let curve, let recipient)):
            let ephemeral = curve.generate()
            let ephemeralPublic = ephemeral.prefix(1 + 2 * curve.coordinateBytes)
            let secret = try curve.sharedSecret(ephemeral, recipient)
            let (key, nonce) = try Self.eciesKey(secret, hash: hash, curve: curve, sharedInfo: Data(ephemeralPublic), variableIV: variableIV)
            let sealed = try AES.GCM.seal(plaintext, using: key, nonce: nonce)
            return Data(ephemeralPublic) + sealed.ciphertext + sealed.tag
        default:
            throw KeyError.unsupported("this key can't encrypt with this algorithm")
        }
    }

    func decrypt(_ algorithm: KeyAlgorithm, _ ciphertext: Data) throws -> Data {
        guard algorithm.supports(.decrypt, self) else { throw KeyError.unsupported("this key can't decrypt with this algorithm") }
        switch (algorithm, material) {
        case (.rsaEncryption(let padding), .rsaPrivate(let key)):
            return try _RSA.Encryption.PrivateKey(unsafeDERRepresentation: key.derRepresentation).decrypt(ciphertext, padding: padding)
        case (.ecies(let hash, let variableIV), _):
            guard let curve else { break }
            let publicLength = 1 + 2 * curve.coordinateBytes
            guard ciphertext.count >= publicLength + 16 else { throw KeyError.failed("the ciphertext is too short") }
            let bytes = [UInt8](ciphertext)
            let ephemeralPublic = Data(bytes[0..<publicLength])
            let body = Data(bytes[publicLength..<(bytes.count - 16)])
            let tag = Data(bytes[(bytes.count - 16)...])
            let secret = try sharedSecret(with: ephemeralPublic, curve: curve)
            let (key, nonce) = try Self.eciesKey(secret, hash: hash, curve: curve, sharedInfo: ephemeralPublic, variableIV: variableIV)
            return try AES.GCM.open(AES.GCM.SealedBox(nonce: nonce, ciphertext: body, tag: tag), using: key)
        default:
            break
        }
        throw KeyError.unsupported("this key can't decrypt with this algorithm")
    }

    func keyExchange(_ algorithm: KeyAlgorithm, _ other: SecKey, _ parameters: [AnyHashable: Any]) throws -> Data {
        guard case .ecdh(let hash) = algorithm, algorithm.supports(.keyExchange, self), let curve,
              other.curve == curve, let otherPublic = other.publicRepresentation else {
            throw KeyError.unsupported("these keys can't do this key exchange")
        }
        let secret = try sharedSecret(with: otherPublic, curve: curve)
        guard let hash else { return secret }
        let requested = parameters[SecKeyKeyExchangeParameter.requestedSize.rawValue]
            ?? parameters[AnyHashable(SecKeyKeyExchangeParameter.requestedSize)]
        guard let size = requested.flatMap({ ($0 as? NSNumber)?.intValue ?? ($0 as? Int) }), size > 0 else {
            throw KeyError.failed("the X963 key exchanges need a requestedSize")
        }
        let info = parameters[SecKeyKeyExchangeParameter.sharedInfo.rawValue]
            ?? parameters[AnyHashable(SecKeyKeyExchangeParameter.sharedInfo)]
        let sharedInfo = (info as? Data) ?? (info as? NSData).map { Data(referencing: $0) } ?? Data()
        return hash.x963Key(secret, sharedInfo: sharedInfo, count: size)
    }

    private func sharedSecret(with publicX963: Data, curve: ECCurve) throws -> Data {
        switch material {
        case .ecPrivate(_, let x963): return try curve.sharedSecret(x963, publicX963)
        case .keystore(let alias, _): return try KeystoreKeys.agree(alias: alias, publicX963: publicX963)
        default: throw KeyError.unsupported("not a private EC key")
        }
    }

    /// ECIES's AES key and nonce: X9.63 KDF over the shared secret with the ephemeral public key as shared info; the
    /// nonce is 16 zero bytes, or the next 16 derived bytes for the variable-IV algorithms.
    private static func eciesKey(_ secret: Data, hash: HashKind, curve: ECCurve, sharedInfo: Data,
                                 variableIV: Bool) throws -> (SymmetricKey, AES.GCM.Nonce) {
        let keyBytes = curve.eciesKeyBytes
        let derived = hash.x963Key(secret, sharedInfo: sharedInfo, count: keyBytes + (variableIV ? 16 : 0))
        let key = SymmetricKey(data: derived.prefix(keyBytes))
        let nonce = try AES.GCM.Nonce(data: variableIV ? Data(derived.suffix(16)) : Data(count: 16))
        return (key, nonce)
    }
}

/// A key error as iOS reports it: `errSecParam` for what isn't supported, `errSecVerifyFailed`-style failures as
/// the description says.
private func report(_ error: Error, _ pointer: UnsafeMutablePointer<Unmanaged<CFError>?>?, _ what: String) {
    switch error {
    case KeyError.unsupported(let reason): setError(pointer, errSecUnimplemented, "\(what): \(reason)")
    case KeyError.failed(let reason): setError(pointer, errSecParam, "\(what): \(reason)")
    case KeyError.invalid: setError(pointer, errSecParam, "\(what): the key data isn't valid")
    case KeyError.needsUserAuthentication:
        setError(pointer, errSecInteractionNotAllowed, "\(what): the key needs the user to authenticate first")
    default: setError(pointer, errSecParam, "\(what) failed: \(error)")
    }
}

// MARK: Calls

/// The type number of keys.
public func SecKeyGetTypeID() -> CFTypeID { SecTypeID.key }

/// Whether `key` can do `operation` with `algorithm` here.
public func SecKeyIsAlgorithmSupported(_ key: SecKey, _ operation: SecKeyOperationType, _ algorithm: SecKeyAlgorithm) -> Bool {
    KeyAlgorithm(algorithm).supports(operation, key)
}

/// Signs `dataToSign` (the message, or its digest for the `...Digest...` algorithms) with a private key.
public func SecKeyCreateSignature(_ key: SecKey, _ algorithm: SecKeyAlgorithm, _ dataToSign: CFData,
                                  _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> CFData? {
    do {
        return NSData(data: try key.sign(KeyAlgorithm(algorithm), Data(referencing: dataToSign)))
    } catch let failure {
        report(failure, error, "Signing")
        return nil
    }
}

/// Whether `signature` is `key`'s (or its public key's) signature of `signedData`. A signature that doesn't match
/// returns false and sets `error` to `errSecVerifyFailed`.
public func SecKeyVerifySignature(_ key: SecKey, _ algorithm: SecKeyAlgorithm, _ signedData: CFData, _ signature: CFData,
                                  _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Bool {
    do {
        if try key.verify(KeyAlgorithm(algorithm), Data(referencing: signedData), Data(referencing: signature)) { return true }
        setError(error, errSecVerifyFailed, "The signature doesn't match.")
        return false
    } catch let failure {
        report(failure, error, "Verifying")
        return false
    }
}

/// Encrypts `plaintext` with a public key (or a private key's public half).
public func SecKeyCreateEncryptedData(_ key: SecKey, _ algorithm: SecKeyAlgorithm, _ plaintext: CFData,
                                      _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> CFData? {
    do {
        return NSData(data: try key.encrypt(KeyAlgorithm(algorithm), Data(referencing: plaintext)))
    } catch let failure {
        report(failure, error, "Encrypting")
        return nil
    }
}

/// Decrypts `ciphertext` with a private key.
public func SecKeyCreateDecryptedData(_ key: SecKey, _ algorithm: SecKeyAlgorithm, _ ciphertext: CFData,
                                      _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> CFData? {
    do {
        return NSData(data: try key.decrypt(KeyAlgorithm(algorithm), Data(referencing: ciphertext)))
    } catch let failure {
        report(failure, error, "Decrypting")
        return nil
    }
}

/// ECDH between `privateKey` and `publicKey`: the shared secret, or for the `X963` algorithms
/// `parameters[.requestedSize]` bytes derived from it (with `parameters[.sharedInfo]`).
public func SecKeyCopyKeyExchangeResult(_ privateKey: SecKey, _ algorithm: SecKeyAlgorithm, _ publicKey: SecKey,
                                        _ parameters: CFDictionary,
                                        _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> CFData? {
    do {
        return NSData(data: try privateKey.keyExchange(KeyAlgorithm(algorithm), publicKey, parameters))
    } catch let failure {
        report(failure, error, "Key exchange")
        return nil
    }
}

/// The public half of a key (the key itself if it's public).
public func SecKeyCopyPublicKey(_ key: SecKey) -> SecKey? { key.publicKey }

/// The key's external form: PKCS #1 DER for RSA, X9.63 for EC. Keys in the Android Keystore, and keys made with
/// `kSecAttrIsExtractable` false, can't be exported.
public func SecKeyCopyExternalRepresentation(_ key: SecKey, _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> CFData? {
    guard key.isExtractable, let data = key.externalRepresentation else {
        setError(error, errSecItemNotFound, "This key can't be exported.")
        return nil
    }
    return NSData(data: data)
}

/// The key's attributes: type, class, size, application label, usage flags, and what it was made with.
public func SecKeyCopyAttributes(_ key: SecKey) -> CFDictionary? {
    var attributes: [AnyHashable: Any] = [:]
    for (name, value) in key.extraAttributes { attributes[name] = value }
    attributes[kSecClass] = kSecClassKey as String
    attributes[kSecAttrKeyType] = (key.isRSA ? kSecAttrKeyTypeRSA : kSecAttrKeyTypeECSECPrimeRandom) as String
    attributes[kSecAttrKeyClass] = (key.isPrivate ? kSecAttrKeyClassPrivate : kSecAttrKeyClassPublic) as String
    attributes[kSecAttrKeySizeInBits] = NSNumber(value: key.sizeInBits)
    attributes[kSecAttrEffectiveKeySize] = NSNumber(value: key.sizeInBits)
    attributes[kSecAttrApplicationLabel] = key.applicationLabel
    let isPrivate = key.isPrivate
    attributes[kSecAttrCanSign] = NSNumber(value: isPrivate)
    attributes[kSecAttrCanDecrypt] = NSNumber(value: isPrivate)
    attributes[kSecAttrCanDerive] = NSNumber(value: isPrivate && !key.isRSA)
    attributes[kSecAttrCanVerify] = NSNumber(value: !isPrivate)
    attributes[kSecAttrCanEncrypt] = NSNumber(value: !isPrivate)
    attributes[kSecAttrCanWrap] = NSNumber(value: false)
    attributes[kSecAttrCanUnwrap] = NSNumber(value: false)
    attributes[kSecAttrIsExtractable] = NSNumber(value: key.isExtractable)
    if attributes[kSecAttrIsPermanent] == nil { attributes[kSecAttrIsPermanent] = NSNumber(value: false) }
    if key.isKeystore { attributes[kSecAttrTokenID] = kSecAttrTokenIDSecureEnclave as String }
    if key.isExtractable, let data = key.externalRepresentation { attributes[kSecValueData] = data }
    return attributes
}

/// The key's block size in bytes: an RSA key's modulus size, or an EC key's coordinate size.
public func SecKeyGetBlockSize(_ key: SecKey) -> Int { (key.sizeInBits + 7) / 8 }

/// A key from its external form (PKCS #1 DER for RSA, X9.63 for EC). `attributes` needs `kSecAttrKeyType` and
/// `kSecAttrKeyClass` (public or private).
public func SecKeyCreateWithData(_ keyData: CFData, _ attributes: CFDictionary,
                                 _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> SecKey? {
    let options = KeyOptions(attributes)
    guard let rsa = options.isRSA, let isPrivate = options.isPrivate else {
        setError(error, errSecParam, "The attributes need kSecAttrKeyType and kSecAttrKeyClass.")
        return nil
    }
    do {
        let key = try SecKey(externalRepresentation: Data(referencing: keyData), rsa: rsa, isPrivate: isPrivate)
        if let bits = options.sizeInBits, bits != key.sizeInBits, !(rsa && bits == 0) {
            setError(error, errSecParam, "The key data is \(key.sizeInBits) bits, not \(bits).")
            return nil
        }
        key.extraAttributes = options.itemAttributes
        return key
    } catch let failure {
        report(failure, error, "Reading the key")
        return nil
    }
}

/// Makes a new private key: RSA (1024 to 8192 bits) or EC (P-256, P-384 or P-521). With `kSecAttrTokenID` set to
/// `kSecAttrTokenIDSecureEnclave`, a P-256 key in the Android Keystore; its `kSecAttrAccessControl` may then ask for
/// the user (see `KeystoreUserAuthentication`), which the Keystore enforces. With `kSecAttrIsPermanent` true (at the
/// top level or in `kSecPrivateKeyAttrs`), the key is also added to the keychain.
public func SecKeyCreateRandomKey(_ parameters: CFDictionary, _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> SecKey? {
    let options = KeyOptions(parameters)
    var privateOptions = options
    if let nested = parameters[kSecPrivateKeyAttrs] as? [AnyHashable: Any] ?? (parameters[kSecPrivateKeyAttrs] as? NSDictionary).map(bridge) {
        privateOptions.merge(KeyOptions(nested))
    }
    guard let rsa = options.isRSA else {
        setError(error, errSecParam, "kSecAttrKeyType must be kSecAttrKeyTypeRSA or kSecAttrKeyTypeECSECPrimeRandom.")
        return nil
    }
    let control = privateOptions.itemAttributes[kSecAttrAccessControl] as? SecAccessControl
    if let control, control.needsUser, options.tokenID != kSecAttrTokenIDSecureEnclave as String {
        setError(error, errSecUnimplemented, "Only keys in secure hardware (kSecAttrTokenIDSecureEnclave) can need user presence, biometry or a passcode.")
        return nil
    }
    let key: SecKey
    do {
        if options.tokenID == kSecAttrTokenIDSecureEnclave as String {
            guard !rsa, options.sizeInBits ?? 256 == 256 else {
                setError(error, errSecParam, "Keys in secure hardware are 256-bit EC keys.")
                return nil
            }
            var authentication: KeystoreUserAuthentication?
            if let control, control.needsUser {
                guard let required = KeystoreUserAuthentication(control) else {
                    setError(error, errSecUnimplemented, "The Keystore can't bind a key to a companion or an application password.")
                    return nil
                }
                authentication = required
            }
            key = try KeystoreKeys.generate(permanent: privateOptions.isPermanent, authentication: authentication)
        } else if let tokenID = options.tokenID {
            setError(error, errSecParam, "Unknown token \(tokenID).")
            return nil
        } else if rsa {
            let bits = options.sizeInBits ?? 2048
            guard (1024...8192).contains(bits), bits % 8 == 0 else {
                setError(error, errSecParam, "RSA keys are 1024 to 8192 bits.")
                return nil
            }
            key = SecKey(.rsaPrivate(try _RSA.Signing.PrivateKey(unsafeKeySize: .init(bitCount: bits))))
        } else {
            guard let curve = ECCurve(bits: options.sizeInBits ?? 256) else {
                setError(error, errSecParam, "EC keys are 256, 384 or 521 bits.")
                return nil
            }
            key = SecKey(.ecPrivate(curve, curve.generate()))
        }
    } catch let failure {
        report(failure, error, "Making the key")
        return nil
    }
    key.extraAttributes = privateOptions.itemAttributes
    if privateOptions.isPermanent {
        let status = KeychainDatabase.shared.addKey(key, attributes: privateOptions.itemAttributes)
        guard status == errSecSuccess else {
            setError(error, status, "Couldn't add the key to the keychain.")
            return nil
        }
    }
    return key
}

/// What a key dictionary says.
struct KeyOptions {
    var isRSA: Bool?
    var isPrivate: Bool?
    var sizeInBits: Int?
    var tokenID: String?
    var isPermanent = false
    /// The attributes kept with the key (label, tag, access group, extractability, permanence).
    var itemAttributes: [String: Any] = [:]

    static let keptAttributes: Set<String> = [
        kSecAttrLabel, kSecAttrApplicationTag, kSecAttrAccessGroup, kSecAttrIsExtractable, kSecAttrIsPermanent,
        kSecAttrIsSensitive, kSecAttrAccessible, kSecAttrAccessControl,
    ]

    init(_ dictionary: [AnyHashable: Any]) {
        for (rawKey, value) in dictionary {
            guard let key = rawKey.base as? String else { continue }
            switch key {
            case kSecAttrKeyType:
                let text = (value as? String) ?? (value as? NSNumber)?.stringValue
                if text == kSecAttrKeyTypeRSA as String { isRSA = true }
                if text == kSecAttrKeyTypeECSECPrimeRandom as String { isRSA = false }
            case kSecAttrKeyClass:
                let text = (value as? String) ?? (value as? NSNumber)?.stringValue
                if text == kSecAttrKeyClassPrivate as String { isPrivate = true }
                if text == kSecAttrKeyClassPublic as String { isPrivate = false }
            case kSecAttrKeySizeInBits:
                sizeInBits = (value as? NSNumber)?.intValue ?? (value as? Int) ?? (value as? String).flatMap { Int($0) }
            case kSecAttrTokenID:
                tokenID = value as? String
            default:
                break
            }
            if key == kSecAttrIsPermanent { isPermanent = ParsedQuery.bool(value) ?? false }
            if Self.keptAttributes.contains(key) { itemAttributes[key] = value }
        }
    }

    mutating func merge(_ other: KeyOptions) {
        if other.isPermanent { isPermanent = true }
        for (key, value) in other.itemAttributes { itemAttributes[key] = value }
    }
}

func bridge(_ dictionary: NSDictionary) -> [AnyHashable: Any] {
    var result: [AnyHashable: Any] = [:]
    for (key, value) in dictionary {
        if let hashable = key as? AnyHashable { result[hashable] = value }
    }
    return result
}

// MARK: The older calls

/// Makes a key pair (see `SecKeyCreateRandomKey`).
@available(*, deprecated, renamed: "SecKeyCreateRandomKey")
public func SecKeyGeneratePair(_ parameters: CFDictionary, _ publicKey: UnsafeMutablePointer<SecKey?>?,
                               _ privateKey: UnsafeMutablePointer<SecKey?>?) -> OSStatus {
    var error: Unmanaged<CFError>?
    guard let key = SecKeyCreateRandomKey(parameters, &error) else {
        return OSStatus(truncatingIfNeeded: error?.takeRetainedValue().code ?? Int(errSecParam))
    }
    privateKey?.pointee = key
    publicKey?.pointee = key.publicKey
    return errSecSuccess
}

@available(*, deprecated)
private func legacySignatureAlgorithm(_ padding: SecPadding, _ key: SecKey) -> SecKeyAlgorithm? {
    if key.isRSA {
        switch padding.rawValue {
        case 0x8002: return .rsaSignatureDigestPKCS1v15SHA1
        case 0x8004: return .rsaSignatureDigestPKCS1v15SHA256
        case 0x8005: return .rsaSignatureDigestPKCS1v15SHA384
        case 0x8006: return .rsaSignatureDigestPKCS1v15SHA512
        default: return nil
        }
    }
    return .ecdsaSignatureDigestX962
}

@available(*, deprecated)
private func legacyEncryptionAlgorithm(_ padding: SecPadding) -> SecKeyAlgorithm? {
    switch padding.rawValue {
    case 1: return .rsaEncryptionPKCS1
    case 2: return .rsaEncryptionOAEPSHA1
    default: return nil
    }
}

/// Copies `data` into a caller's buffer of `capacity` bytes, setting its length.
private func copyOut(_ data: Data, _ buffer: UnsafeMutablePointer<UInt8>, _ length: UnsafeMutablePointer<Int>) -> OSStatus {
    guard data.count <= length.pointee else { return errSecBufferTooSmall }
    data.copyBytes(to: buffer, count: data.count)
    length.pointee = data.count
    return errSecSuccess
}

/// Signs a digest (`kSecPaddingPKCS1SHA256` and the other PKCS1 paddings for RSA; any padding for EC, which signs
/// in X9.62).
@available(*, deprecated, renamed: "SecKeyCreateSignature")
public func SecKeyRawSign(_ key: SecKey, _ padding: SecPadding, _ dataToSign: UnsafePointer<UInt8>, _ dataToSignLen: Int,
                          _ sig: UnsafeMutablePointer<UInt8>, _ sigLen: UnsafeMutablePointer<Int>) -> OSStatus {
    guard let algorithm = legacySignatureAlgorithm(padding, key) else { return errSecUnimplemented }
    do {
        return copyOut(try key.sign(KeyAlgorithm(algorithm), Data(bytes: dataToSign, count: dataToSignLen)), sig, sigLen)
    } catch {
        return errSecParam
    }
}

/// Verifies a signature of a digest, as `SecKeyRawSign` makes.
@available(*, deprecated, renamed: "SecKeyVerifySignature")
public func SecKeyRawVerify(_ key: SecKey, _ padding: SecPadding, _ signedData: UnsafePointer<UInt8>, _ signedDataLen: Int,
                            _ sig: UnsafePointer<UInt8>, _ sigLen: Int) -> OSStatus {
    guard let algorithm = legacySignatureAlgorithm(padding, key) else { return errSecUnimplemented }
    do {
        let valid = try key.verify(KeyAlgorithm(algorithm), Data(bytes: signedData, count: signedDataLen), Data(bytes: sig, count: sigLen))
        return valid ? errSecSuccess : errSecVerifyFailed
    } catch {
        return errSecParam
    }
}

/// Encrypts with an RSA public key (`kSecPaddingPKCS1` or `kSecPaddingOAEP`).
@available(*, deprecated, renamed: "SecKeyCreateEncryptedData")
public func SecKeyEncrypt(_ key: SecKey, _ padding: SecPadding, _ plainText: UnsafePointer<UInt8>, _ plainTextLen: Int,
                          _ cipherText: UnsafeMutablePointer<UInt8>, _ cipherTextLen: UnsafeMutablePointer<Int>) -> OSStatus {
    guard let algorithm = legacyEncryptionAlgorithm(padding) else { return errSecUnimplemented }
    do {
        return copyOut(try key.encrypt(KeyAlgorithm(algorithm), Data(bytes: plainText, count: plainTextLen)), cipherText, cipherTextLen)
    } catch {
        return errSecParam
    }
}

/// Decrypts with an RSA private key (`kSecPaddingPKCS1` or `kSecPaddingOAEP`).
@available(*, deprecated, renamed: "SecKeyCreateDecryptedData")
public func SecKeyDecrypt(_ key: SecKey, _ padding: SecPadding, _ cipherText: UnsafePointer<UInt8>, _ cipherTextLen: Int,
                          _ plainText: UnsafeMutablePointer<UInt8>, _ plainTextLen: UnsafeMutablePointer<Int>) -> OSStatus {
    guard let algorithm = legacyEncryptionAlgorithm(padding) else { return errSecUnimplemented }
    do {
        return copyOut(try key.decrypt(KeyAlgorithm(algorithm), Data(bytes: cipherText, count: cipherTextLen)), plainText, plainTextLen)
    } catch {
        return errSecParam
    }
}
