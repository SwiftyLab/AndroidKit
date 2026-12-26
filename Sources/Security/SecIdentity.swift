#if os(Android)
@_implementationOnly import CAndroidNDK
#endif
import Crypto
import Foundation

// MARK: Identities

/// A certificate with its private key.
public final class SecIdentity: Hashable, @unchecked Sendable {
    let certificate: SecCertificate
    let privateKey: SecKey

    init(certificate: SecCertificate, privateKey: SecKey) {
        self.certificate = certificate
        self.privateKey = privateKey
    }

    public static func == (lhs: SecIdentity, rhs: SecIdentity) -> Bool {
        lhs.certificate == rhs.certificate && lhs.privateKey == rhs.privateKey
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(certificate)
    }
}

public typealias SecIdentityRef = SecIdentity

/// The type number of identities.
public func SecIdentityGetTypeID() -> CFTypeID { SecTypeID.identity }

/// An identity from a certificate and the private key of its public key; nil if the key isn't that certificate's.
public func SecIdentityCreate(_ allocator: CFAllocator?, _ certificate: SecCertificate, _ privateKey: SecKey) -> SecIdentity? {
    guard privateKey.isPrivate, let certificateKey = SecCertificateCopyKey(certificate),
          certificateKey.publicRepresentation == privateKey.publicRepresentation else { return nil }
    return SecIdentity(certificate: certificate, privateKey: privateKey)
}

/// Sets `certificateRef` to the identity's certificate. Returns `errSecSuccess`.
public func SecIdentityCopyCertificate(_ identityRef: SecIdentity, _ certificateRef: UnsafeMutablePointer<SecCertificate?>) -> OSStatus {
    certificateRef.pointee = identityRef.certificate
    return errSecSuccess
}

/// Sets `privateKeyRef` to the identity's private key. Returns `errSecSuccess`.
public func SecIdentityCopyPrivateKey(_ identityRef: SecIdentity, _ privateKeyRef: UnsafeMutablePointer<SecKey?>) -> OSStatus {
    privateKeyRef.pointee = identityRef.privateKey
    return errSecSuccess
}

// MARK: Access control

/// When an item may be used (`protection`, one of the `kSecAttrAccessible` values) and what the user must do
/// first (`flags`). Only the protection and `.privateKeyUsage` are honored: items and keys whose flags ask for user
/// presence, biometry, the passcode or an application password are refused (`errSecUnimplemented`) when added, as
/// nothing here would ask the user.
public final class SecAccessControl: Hashable, @unchecked Sendable {
    let protection: String
    let flags: SecAccessControlCreateFlags

    init(protection: String, flags: SecAccessControlCreateFlags) {
        self.protection = protection
        self.flags = flags
    }

    public static func == (lhs: SecAccessControl, rhs: SecAccessControl) -> Bool {
        lhs.protection == rhs.protection && lhs.flags == rhs.flags
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(protection)
        hasher.combine(flags.rawValue)
    }

    /// The flags that need the user, which aren't enforced here.
    static let userFlags: CFOptionFlags = (1 << 0) | (1 << 1) | (1 << 3) | (1 << 4) | (1 << 5) | (1 << 31)

    var needsUser: Bool { flags.rawValue & Self.userFlags != 0 }
}

public typealias SecAccessControlRef = SecAccessControl

/// The type number of access controls.
public func SecAccessControlGetTypeID() -> CFTypeID { SecTypeID.accessControl }

/// An access control with an accessibility level and flags (see `SecAccessControl` for what's enforced).
public func SecAccessControlCreateWithFlags(_ allocator: CFAllocator?, _ protection: CFTypeRef, _ flags: SecAccessControlCreateFlags,
                                            _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> SecAccessControl? {
    let level = (protection as? String) ?? (protection as? NSString).map { $0 as String }
    guard let level, KeychainDatabase.accessibilityLevels.contains(level) else {
        setError(error, errSecParam, "The protection must be one of the kSecAttrAccessible values.")
        return nil
    }
    return SecAccessControl(protection: level, flags: flags)
}

// MARK: Shared web credentials

/// A random password in iOS's suggested form: four groups of three letters and digits, joined by hyphens
/// (`abc-d3f-gh1-jkm`), from the system's secure random generator.
public func SecCreateSharedWebCredentialPassword() -> CFString? {
    let alphabet = Array("abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789")
    var generator = SystemRandomNumberGenerator()
    var groups: [String] = []
    for _ in 0..<4 {
        groups.append(String((0..<3).map { _ in alphabet[Int.random(in: 0..<alphabet.count, using: &generator)] }))
    }
    return groups.joined(separator: "-")
}

// MARK: PKCS #12

/// Reads a PKCS #12 file (`.p12`/`.pfx`) with the password in `options[kSecImportExportPassphrase]`, and sets
/// `items` to one dictionary per identity: `kSecImportItemIdentity`, `kSecImportItemCertChain`,
/// `kSecImportItemTrust`, `kSecImportItemKeyID` and `kSecImportItemLabel`. Nothing is added to the keychain. On
/// Android the file is opened by `java.security.KeyStore` ("PKCS12") through JNI; elsewhere this returns
/// `errSecUnimplemented`. A wrong password returns `errSecAuthFailed`, a file that can't be read `errSecDecode`.
public func SecPKCS12Import(_ pkcs12_data: CFData, _ options: CFDictionary, _ items: UnsafeMutablePointer<CFArray?>) -> OSStatus {
    let passphrase = (options[kSecImportExportPassphrase] as? String)
        ?? (options[kSecImportExportPassphrase] as? NSString).map { $0 as String } ?? ""
    let entries: [PKCS12Entry]
    do {
        entries = try PKCS12.read(Data(referencing: pkcs12_data), passphrase: passphrase)
    } catch let failure as PKCS12.Failure {
        return failure.status
    } catch {
        return errSecDecode
    }
    var result: [Any] = []
    for entry in entries {
        guard let first = entry.chain.first, let leaf = SecCertificateCreateWithData(nil, NSData(data: first)) else { continue }
        let chain = entry.chain.compactMap { SecCertificateCreateWithData(nil, NSData(data: $0)) }
        guard let key = PKCS12.privateKey(pkcs8: entry.privateKey), let identity = SecIdentityCreate(nil, leaf, key) else {
            continue
        }
        var item: [AnyHashable: Any] = [
            kSecImportItemIdentity: identity,
            kSecImportItemCertChain: chain,
            kSecImportItemKeyID: key.applicationLabel,
            kSecImportItemLabel: entry.alias,
        ]
        var trust: SecTrust?
        if SecTrustCreateWithCertificates(chain, SecPolicyCreateBasicX509(), &trust) == errSecSuccess, let trust {
            item[kSecImportItemTrust] = trust
        }
        result.append(item)
    }
    items.pointee = result
    return errSecSuccess
}

struct PKCS12Entry {
    let alias: String
    let privateKey: Data
    let chain: [Data]
}

enum PKCS12 {
    struct Failure: Error { let status: OSStatus }

    /// A private key from its PKCS #8 encoding (RSA or EC on P-256, P-384 or P-521).
    static func privateKey(pkcs8: Data) -> SecKey? {
        guard let info = try? DERReader.single(ArraySlice([UInt8](pkcs8))), info.tag == DERTag.sequence else { return nil }
        var reader = DERReader(info.contents)
        guard (try? reader.next(DERTag.integer)) != nil,
              let algorithm = try? reader.next(DERTag.sequence),
              let keyOctets = try? reader.next(DERTag.octetString) else { return nil }
        var algorithmReader = DERReader(algorithm.contents)
        guard let oid = try? algorithmReader.next().objectIdentifier() else { return nil }
        if oid == OID.rsaEncryption {
            return try? SecKey(externalRepresentation: Data(keyOctets.contents), rsa: true, isPrivate: true)
        }
        guard oid == OID.ecPublicKey, let curveOID = try? algorithmReader.next().objectIdentifier(),
              let curve = ECCurve(oid: curveOID) else { return nil }
        // ECPrivateKey: version, the private scalar, then the optional parameters and public key.
        guard let ecKey = try? DERReader.single(keyOctets.contents), let fields = try? ecKey.children(), fields.count >= 2,
              fields[1].tag == DERTag.octetString else { return nil }
        let scalar = Data(fields[1].contents)
        guard scalar.count <= curve.coordinateBytes else { return nil }
        let padded = Data(count: curve.coordinateBytes - scalar.count) + scalar
        return ECPrivateScalar.key(curve: curve, scalar: padded)
    }

    static func read(_ data: Data, passphrase: String) throws -> [PKCS12Entry] {
        #if os(Android)
        do {
            return try JavaCall.run({ jni in try readJava(jni, data, passphrase) }) { failure in
                .unavailable(failure.description)
            }
        } catch KeychainStorageError.unavailable(let reason) {
            if reason.contains("UnrecoverableKeyException") || reason.contains("password") || reason.contains("mac check") {
                throw Failure(status: errSecAuthFailed)
            }
            throw Failure(status: reason.contains("no Java VM") ? errSecNotAvailable : errSecDecode)
        }
        #else
        throw Failure(status: errSecUnimplemented)
        #endif
    }

    #if os(Android)
    private static func readJava(_ jni: JavaCall, _ data: Data, _ passphrase: String) throws -> [PKCS12Entry] {
        let storeClass = try jni.findClass("java/security/KeyStore")
        let store = try jni.callStaticObject(storeClass, "getInstance", "(Ljava/lang/String;)Ljava/security/KeyStore;",
                                             [jvalue(object: jni.string("PKCS12"))])
        let streamClass = try jni.findClass("java/io/ByteArrayInputStream")
        let stream = try jni.new(streamClass, "([B)V", [jvalue(object: jni.byteArray(data))])
        let stringClass = try jni.findClass("java/lang/String")
        let password = try jni.callObject(jni.string(passphrase), stringClass, "toCharArray", "()[C")
        try jni.callVoid(store, storeClass, "load", "(Ljava/io/InputStream;[C)V", [jvalue(object: stream), jvalue(object: password)])
        let aliases = try jni.callObject(store, storeClass, "aliases", "()Ljava/util/Enumeration;")
        let listClass = try jni.findClass("java/util/Collections")
        let list = try jni.callStaticObject(listClass, "list", "(Ljava/util/Enumeration;)Ljava/util/ArrayList;", [jvalue(object: aliases)])
        let arrayListClass = try jni.findClass("java/util/ArrayList")
        let count = try jni.callInt(list, arrayListClass, "size", "()I")
        let certificateClass = try jni.findClass("java/security/cert/Certificate")
        let keyClass = try jni.findClass("java/security/Key")
        var entries: [PKCS12Entry] = []
        for index in 0..<count {
            let alias = try jni.callObject(list, arrayListClass, "get", "(I)Ljava/lang/Object;", [jvalue(int: index)])
            guard try jni.callBool(store, storeClass, "isKeyEntry", "(Ljava/lang/String;)Z", [jvalue(object: alias)]) else { continue }
            guard let key = try jni.callObjectOrNull(store, storeClass, "getKey", "(Ljava/lang/String;[C)Ljava/security/Key;",
                                                     [jvalue(object: alias), jvalue(object: password)]),
                  let encoded = try jni.callObjectOrNull(key, keyClass, "getEncoded", "()[B"),
                  let chainArray = try jni.callObjectOrNull(store, storeClass, "getCertificateChain",
                                                            "(Ljava/lang/String;)[Ljava/security/cert/Certificate;",
                                                            [jvalue(object: alias)]) else { continue }
            var chain: [Data] = []
            for position in 0..<jni.arrayLength(chainArray) {
                guard let certificate = jni.element(chainArray, position) else { continue }
                chain.append(jni.data(try jni.callObject(certificate, certificateClass, "getEncoded", "()[B")))
            }
            entries.append(PKCS12Entry(alias: jni.text(alias), privateKey: jni.data(encoded), chain: chain))
        }
        return entries
    }
    #endif
}

/// EC private keys from a bare scalar (as PKCS #8 holds them): swift-crypto computes the public point.
enum ECPrivateScalar {
    static func key(curve: ECCurve, scalar: Data) -> SecKey? {
        let x963: Data?
        switch curve {
        case .p256: x963 = (try? P256.Signing.PrivateKey(rawRepresentation: scalar))?.x963Representation
        case .p384: x963 = (try? P384.Signing.PrivateKey(rawRepresentation: scalar))?.x963Representation
        case .p521: x963 = (try? P521.Signing.PrivateKey(rawRepresentation: scalar))?.x963Representation
        }
        return x963.map { SecKey(.ecPrivate(curve, $0)) }
    }
}
