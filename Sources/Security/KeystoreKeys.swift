#if os(Android)
@_implementationOnly import CAndroidNDK
#endif
import Foundation

/// P-256 private keys made in the Android Keystore, for `kSecAttrTokenIDSecureEnclave`: the private part never
/// leaves it (the TEE, or StrongBox where the device has one). Signing goes through `java.security.Signature`
/// (`NONEwithECDSA` over the digest) and key agreement through `javax.crypto.KeyAgreement` (`ECDH`, Android 12 and
/// later). Off Android there's no Keystore, and making such a key fails.
enum KeystoreKeys {
    static let aliasPrefix = "androidkit.seckey."

    /// A new key. One that isn't permanent is deleted from the Keystore when its `SecKey` goes.
    static func generate(permanent: Bool, authentication: KeystoreUserAuthentication? = nil) throws -> SecKey {
        #if os(Android)
        let alias = aliasPrefix + UUID().uuidString
        let publicX963 = try call { jni in try generate(jni, alias: alias, authentication: authentication) }
        let key = SecKey(.keystore(alias, publicX963))
        if !permanent { key.onRelease = { delete(alias: alias) } }
        return key
        #else
        throw KeyError.unsupported("there's no Android Keystore on this platform")
        #endif
    }

    /// The key under `alias` (one the keychain kept), or nil if the Keystore no longer has it.
    static func existing(alias: String) -> SecKey? {
        #if os(Android)
        guard let publicX963 = try? call({ jni in try publicKey(jni, alias: alias) }) else { return nil }
        return SecKey(.keystore(alias, publicX963))
        #else
        return nil
        #endif
    }

    static func sign(alias: String, digest: AnyDigest) throws -> Data {
        #if os(Android)
        return try call { jni in
            let key = try privateKey(jni, alias: alias)
            let signatureClass = try jni.findClass("java/security/Signature")
            let signature = try jni.callStaticObject(signatureClass, "getInstance", "(Ljava/lang/String;)Ljava/security/Signature;",
                                                     [jvalue(object: jni.string("NONEwithECDSA"))])
            try jni.callVoid(signature, signatureClass, "initSign", "(Ljava/security/PrivateKey;)V", [jvalue(object: key)])
            try jni.callVoid(signature, signatureClass, "update", "([B)V", [jvalue(object: jni.byteArray(digest.bytes))])
            return jni.data(try jni.callObject(signature, signatureClass, "sign", "()[B"))
        }
        #else
        throw KeyError.unsupported("there's no Android Keystore on this platform")
        #endif
    }

    /// The ECDH shared secret of the key under `alias` and a P-256 public key.
    static func agree(alias: String, publicX963: Data) throws -> Data {
        #if os(Android)
        return try call { jni in
            let key = try privateKey(jni, alias: alias)
            let factoryClass = try jni.findClass("java/security/KeyFactory")
            let factory = try jni.callStaticObject(factoryClass, "getInstance", "(Ljava/lang/String;)Ljava/security/KeyFactory;",
                                                   [jvalue(object: jni.string("EC"))])
            let specClass = try jni.findClass("java/security/spec/X509EncodedKeySpec")
            let spec = try jni.new(specClass, "([B)V", [jvalue(object: jni.byteArray(p256PublicKeyInfo(publicX963)))])
            let other = try jni.callObject(factory, factoryClass, "generatePublic",
                                           "(Ljava/security/spec/KeySpec;)Ljava/security/PublicKey;", [jvalue(object: spec)])
            let agreementClass = try jni.findClass("javax/crypto/KeyAgreement")
            let agreement = try jni.callStaticObject(agreementClass, "getInstance",
                                                     "(Ljava/lang/String;Ljava/lang/String;)Ljavax/crypto/KeyAgreement;",
                                                     [jvalue(object: jni.string("ECDH")), jvalue(object: jni.string("AndroidKeyStore"))])
            try jni.callVoid(agreement, agreementClass, "init", "(Ljava/security/Key;)V", [jvalue(object: key)])
            _ = try jni.callObjectOrNull(agreement, agreementClass, "doPhase", "(Ljava/security/Key;Z)Ljava/security/Key;",
                                         [jvalue(object: other), jvalue(bool: true)])
            return jni.data(try jni.callObject(agreement, agreementClass, "generateSecret", "()[B"))
        }
        #else
        throw KeyError.unsupported("there's no Android Keystore on this platform")
        #endif
    }

    /// Removes the key under `alias` from the Keystore; nothing happens if it isn't there.
    static func delete(alias: String) {
        #if os(Android)
        _ = try? call { jni in
            let (store, storeClass) = try keyStore(jni)
            try jni.callVoid(store, storeClass, "deleteEntry", "(Ljava/lang/String;)V", [jvalue(object: jni.string(alias))])
        }
        #endif
    }

    /// A P-256 SubjectPublicKeyInfo around X9.63 public key bytes.
    static func p256PublicKeyInfo(_ x963: Data) -> Data {
        Data(DER.sequence([
            DER.sequence([DER.objectIdentifier(OID.ecPublicKey), DER.objectIdentifier(OID.p256)]),
            DER.bitString([UInt8](x963)),
        ]))
    }

    /// The X9.63 bytes of a P-256 SubjectPublicKeyInfo.
    static func x963(fromPublicKeyInfo der: Data) throws -> Data {
        let info = try DERReader.single(ArraySlice([UInt8](der)))
        var reader = DERReader(info.contents)
        _ = try reader.next(DERTag.sequence)
        return Data(try reader.next(DERTag.bitString).bitStringBytes())
    }

    #if os(Android)
    fileprivate static func call<T>(_ body: (JavaCall) throws -> T) throws -> T {
        do {
            return try JavaCall.run({ jni in
                do {
                    return try body(jni)
                } catch let failure as JavaFailure where failure.needsUserAuthentication {
                    throw KeyError.needsUserAuthentication
                }
            }) { .unavailable($0.description) }
        } catch KeychainStorageError.unavailable(let reason) {
            throw KeyError.failed("the Android Keystore failed: \(reason)")
        }
    }

    fileprivate static func keyStore(_ jni: JavaCall) throws -> (jobject, jclass) {
        let storeClass = try jni.findClass("java/security/KeyStore")
        let store = try jni.callStaticObject(storeClass, "getInstance", "(Ljava/lang/String;)Ljava/security/KeyStore;",
                                             [jvalue(object: jni.string("AndroidKeyStore"))])
        try jni.callVoid(store, storeClass, "load", "(Ljava/security/KeyStore$LoadStoreParameter;)V", [jvalue(object: nil)])
        return (store, storeClass)
    }

    fileprivate static func privateKey(_ jni: JavaCall, alias: String) throws -> jobject {
        let (store, storeClass) = try keyStore(jni)
        guard let key = try jni.callObjectOrNull(store, storeClass, "getKey", "(Ljava/lang/String;[C)Ljava/security/Key;",
                                                 [jvalue(object: jni.string(alias)), jvalue(object: nil)]) else {
            throw JavaFailure(description: "the Keystore has no key \(alias)")
        }
        return key
    }

    fileprivate static func publicKey(_ jni: JavaCall, alias: String) throws -> Data {
        let (store, storeClass) = try keyStore(jni)
        guard let certificate = try jni.callObjectOrNull(store, storeClass, "getCertificate",
                                                         "(Ljava/lang/String;)Ljava/security/cert/Certificate;",
                                                         [jvalue(object: jni.string(alias))]) else {
            throw JavaFailure(description: "the Keystore has no key \(alias)")
        }
        let certificateClass = try jni.findClass("java/security/cert/Certificate")
        let key = try jni.callObject(certificate, certificateClass, "getPublicKey", "()Ljava/security/PublicKey;")
        let keyClass = try jni.findClass("java/security/Key")
        let encoded = jni.data(try jni.callObject(key, keyClass, "getEncoded", "()[B"))
        do {
            return try x963(fromPublicKeyInfo: encoded)
        } catch {
            throw JavaFailure(description: "the Keystore's public key can't be read")
        }
    }

    /// Makes the key pair and returns its public key's X9.63 bytes. Key agreement is asked for where the Keystore
    /// has it (Android 12); on older versions the key only signs.
    private static func generate(_ jni: JavaCall, alias: String, authentication: KeystoreUserAuthentication?) throws -> Data {
        do {
            try generatePair(jni, alias: alias, purposes: 4 | 8 | 64, authentication: authentication)
        } catch is JavaFailure {
            try generatePair(jni, alias: alias, purposes: 4 | 8, authentication: authentication)
        }
        return try publicKey(jni, alias: alias)
    }

    fileprivate static func generatePair(_ jni: JavaCall, alias: String, purposes: Int32, strongBox: Bool = false,
                                         authentication: KeystoreUserAuthentication? = nil,
                                         attestationChallenge: Data? = nil) throws {
        let builderClass = try jni.findClass("android/security/keystore/KeyGenParameterSpec$Builder")
        let builderType = "Landroid/security/keystore/KeyGenParameterSpec$Builder;"
        var builder = try jni.new(builderClass, "(Ljava/lang/String;I)V", [jvalue(object: jni.string(alias)), jvalue(int: purposes)])
        let curveClass = try jni.findClass("java/security/spec/ECGenParameterSpec")
        let curve = try jni.new(curveClass, "(Ljava/lang/String;)V", [jvalue(object: jni.string("secp256r1"))])
        builder = try jni.callObject(builder, builderClass, "setAlgorithmParameterSpec",
                                     "(Ljava/security/spec/AlgorithmParameterSpec;)" + builderType, [jvalue(object: curve)])
        builder = try jni.callObject(builder, builderClass, "setDigests", "([Ljava/lang/String;)" + builderType,
                                     [jvalue(object: jni.stringArray(strongBox ? ["NONE", "SHA-256"] : ["NONE", "SHA-256", "SHA-384", "SHA-512"]))])
        if strongBox {
            // Android 9 and later; older versions have no such method, and the caller falls back.
            builder = try jni.callObject(builder, builderClass, "setIsStrongBoxBacked", "(Z)" + builderType, [jvalue(bool: true)])
        }
        if let authentication {
            builder = try jni.callObject(builder, builderClass, "setUserAuthenticationRequired", "(Z)" + builderType, [jvalue(bool: true)])
            builder = try jni.callObject(builder, builderClass, "setUserAuthenticationParameters", "(II)" + builderType,
                                         [jvalue(int: authentication.timeoutSeconds), jvalue(int: authentication.keystoreTypes)])
            builder = try jni.callObject(builder, builderClass, "setInvalidatedByBiometricEnrollment", "(Z)" + builderType,
                                         [jvalue(bool: authentication.invalidatedByEnrollment)])
        }
        if let attestationChallenge {
            builder = try jni.callObject(builder, builderClass, "setAttestationChallenge", "([B)" + builderType,
                                         [jvalue(object: jni.byteArray(attestationChallenge))])
        }
        let spec = try jni.callObject(builder, builderClass, "build", "()Landroid/security/keystore/KeyGenParameterSpec;")
        let generatorClass = try jni.findClass("java/security/KeyPairGenerator")
        let generator = try jni.callStaticObject(generatorClass, "getInstance",
                                                 "(Ljava/lang/String;Ljava/lang/String;)Ljava/security/KeyPairGenerator;",
                                                 [jvalue(object: jni.string("EC")), jvalue(object: jni.string("AndroidKeyStore"))])
        try jni.callVoid(generator, generatorClass, "initialize", "(Ljava/security/spec/AlgorithmParameterSpec;)V", [jvalue(object: spec)])
        _ = try jni.callObject(generator, generatorClass, "generateKeyPair", "()Ljava/security/KeyPair;")
    }
    #endif
}

#if os(Android)
extension jvalue {
    init(bool value: Bool) { self.init(); z = value ? 1 : 0 }
}
#endif

/// P-256 keys in the Android Keystore for other AndroidKit modules (CryptoKit's `SecureEnclave.P256`): made in
/// StrongBox where the device has it and the key's use allows, otherwise in the TEE, and kept under their alias until
/// deleted. Off Android every call fails with `errSecUnimplemented`; a failure inside the Keystore is
/// `errSecInternalComponent`, and an alias the Keystore doesn't have is `errSecItemNotFound`.
package enum SecureHardwareKeys {
    /// What a key is for: the Keystore fixes a key's purposes when it's made.
    package enum Use: Sendable {
        case signing
        case keyAgreement
        /// Signing, and key agreement where the Keystore has it (Android 12 and later).
        case signingAndKeyAgreement
    }

    package struct Failure: Error, Sendable {
        package let status: OSStatus
        package let reason: String

        init(status: OSStatus, reason: String) {
            self.status = status
            self.reason = reason
        }

        /// `errSecInteractionNotAllowed` for a key that needs the user to authenticate first, otherwise
        /// `errSecInternalComponent`.
        init(_ error: any Error) {
            if case KeyError.needsUserAuthentication = error {
                self.init(status: errSecInteractionNotAllowed, reason: "the key needs the user to authenticate first")
            } else {
                self.init(status: errSecInternalComponent, reason: "\(error)")
            }
        }
    }

    package static let aliasPrefix = "androidkit.secureenclave."

    /// Whether the Keystore keeps its keys in secure hardware (a TEE or StrongBox), found out once per process by
    /// making a key and asking the Keystore where it is. False off Android and on devices whose Keystore is software.
    package static var isAvailable: Bool { availability }

    private static let availability: Bool = {
        #if os(Android)
        let alias = aliasPrefix + "probe." + UUID().uuidString
        defer { KeystoreKeys.delete(alias: alias) }
        return (try? KeystoreKeys.call { jni -> Bool in
            try KeystoreKeys.generatePair(jni, alias: alias, purposes: 4 | 8)
            let key = try KeystoreKeys.privateKey(jni, alias: alias)
            let factoryClass = try jni.findClass("java/security/KeyFactory")
            let factory = try jni.callStaticObject(factoryClass, "getInstance",
                                                   "(Ljava/lang/String;Ljava/lang/String;)Ljava/security/KeyFactory;",
                                                   [jvalue(object: jni.string("EC")), jvalue(object: jni.string("AndroidKeyStore"))])
            let infoClass = try jni.findClass("android/security/keystore/KeyInfo")
            let info = try jni.callObject(factory, factoryClass, "getKeySpec",
                                          "(Ljava/security/Key;Ljava/lang/Class;)Ljava/security/spec/KeySpec;",
                                          [jvalue(object: key), jvalue(object: infoClass)])
            // Deprecated in Android 12 for getSecurityLevel(), but still answers on every version.
            return try jni.callBool(info, infoClass, "isInsideSecureHardware", "()Z")
        }) ?? false
        #else
        return false
        #endif
    }()

    /// Makes a permanent key and returns its alias and its public key's X9.63 bytes. StrongBox is tried first; a
    /// device without it, or whose StrongBox can't make such a key, gets one in its TEE. With `authentication`, the
    /// Keystore refuses to use the key until the user has authenticated recently enough. With `attestationChallenge`,
    /// the key's certificate chain (`certificateChain(alias:)`) is the Keystore's attestation of it, with the
    /// challenge in its leaf.
    package static func generate(for use: Use, authentication: KeystoreUserAuthentication? = nil,
                                 attestationChallenge: Data? = nil, aliasPrefix prefix: String = aliasPrefix,
                                 alias chosen: String? = nil) throws(Failure) -> (alias: String, publicX963: Data) {
        #if os(Android)
        let alias = chosen ?? prefix + UUID().uuidString
        let purposes: Int32 = switch use {
        case .signing: 4 | 8
        case .keyAgreement: 64
        case .signingAndKeyAgreement: 4 | 8 | 64
        }
        do {
            let publicX963 = try KeystoreKeys.call { jni -> Data in
                let challenge = attestationChallenge
                do {
                    try KeystoreKeys.generatePair(jni, alias: alias, purposes: purposes, strongBox: true, authentication: authentication,
                                                  attestationChallenge: challenge)
                } catch is JavaFailure {
                    do {
                        try KeystoreKeys.generatePair(jni, alias: alias, purposes: purposes, authentication: authentication,
                                                      attestationChallenge: challenge)
                    } catch is JavaFailure where use == .signingAndKeyAgreement {
                        try KeystoreKeys.generatePair(jni, alias: alias, purposes: 4 | 8, authentication: authentication,
                                                      attestationChallenge: challenge)
                    }
                }
                return try KeystoreKeys.publicKey(jni, alias: alias)
            }
            return (alias, publicX963)
        } catch {
            KeystoreKeys.delete(alias: alias)
            throw Failure(status: errSecInternalComponent, reason: "\(error)")
        }
        #else
        throw unsupported
        #endif
    }

    /// The X9.63 public key of the key under `alias`.
    package static func publicKey(alias: String) throws(Failure) -> Data {
        #if os(Android)
        do {
            return try KeystoreKeys.call { jni in try KeystoreKeys.publicKey(jni, alias: alias) }
        } catch {
            throw Failure(status: errSecItemNotFound, reason: "the Keystore has no key \(alias)")
        }
        #else
        throw unsupported
        #endif
    }

    /// The DER certificates of the key under `alias`, leaf first: for a key made with an attestation challenge, the
    /// Keystore's attestation, which chains to Google's hardware attestation root on a device that passes it.
    package static func certificateChain(alias: String) throws(Failure) -> [Data] {
        #if os(Android)
        do {
            return try KeystoreKeys.call { jni in
                let (store, storeClass) = try KeystoreKeys.keyStore(jni)
                guard let chain = try jni.callObjectOrNull(store, storeClass, "getCertificateChain",
                                                           "(Ljava/lang/String;)[Ljava/security/cert/Certificate;",
                                                           [jvalue(object: jni.string(alias))]) else {
                    throw JavaFailure(description: "the Keystore has no key \(alias)")
                }
                let certificateClass = try jni.findClass("java/security/cert/Certificate")
                return try (0..<jni.arrayLength(chain)).map { index in
                    guard let certificate = jni.element(chain, index) else {
                        throw JavaFailure(description: "the Keystore's certificate chain can't be read")
                    }
                    return jni.data(try jni.callObject(certificate, certificateClass, "getEncoded", "()[B"))
                }
            }
        } catch {
            throw Failure(status: errSecItemNotFound, reason: "\(error)")
        }
        #else
        throw unsupported
        #endif
    }

    /// An ECDSA signature (DER) over a digest the caller made, with the key under `alias`.
    package static func sign(alias: String, digest: Data) throws(Failure) -> Data {
        #if os(Android)
        do {
            return try KeystoreKeys.call { jni in
                let key = try KeystoreKeys.privateKey(jni, alias: alias)
                let signatureClass = try jni.findClass("java/security/Signature")
                let signature = try jni.callStaticObject(signatureClass, "getInstance", "(Ljava/lang/String;)Ljava/security/Signature;",
                                                         [jvalue(object: jni.string("NONEwithECDSA"))])
                try jni.callVoid(signature, signatureClass, "initSign", "(Ljava/security/PrivateKey;)V", [jvalue(object: key)])
                try jni.callVoid(signature, signatureClass, "update", "([B)V", [jvalue(object: jni.byteArray(digest))])
                return jni.data(try jni.callObject(signature, signatureClass, "sign", "()[B"))
            }
        } catch {
            throw Failure(error)
        }
        #else
        throw unsupported
        #endif
    }

    /// The ECDH shared secret (the X coordinate) of the key under `alias` and an X9.63 P-256 public key.
    package static func agree(alias: String, publicX963: Data) throws(Failure) -> Data {
        do {
            return try KeystoreKeys.agree(alias: alias, publicX963: publicX963)
        } catch {
            throw Failure(error)
        }
    }

    /// Removes the key under `alias`; nothing happens if there's none.
    package static func delete(alias: String) {
        KeystoreKeys.delete(alias: alias)
    }

    /// The key under `alias` as a `SecKey`, for Security's key calls; nil when the Keystore doesn't have it.
    package static func secKey(alias: String) -> SecKey? {
        KeystoreKeys.existing(alias: alias)
    }

    private static var unsupported: Failure {
        Failure(status: errSecUnimplemented, reason: "there's no Android Keystore on this platform")
    }
}

extension SecAccessControl {
    /// Whether the access control asks for the user (presence, biometry, the passcode or an application password).
    package var requiresUserAuthentication: Bool { needsUser }
    /// The flags it was made with.
    package var createFlags: SecAccessControlCreateFlags { flags }
}

/// What a Keystore key bound to user authentication accepts (`KeyGenParameterSpec`'s
/// `setUserAuthenticationParameters` and `setInvalidatedByBiometricEnrollment`), from a `SecAccessControl`'s flags:
/// `.biometryAny` and `.biometryCurrentSet` a strong biometric, `.devicePasscode` the screen lock, `.userPresence`
/// (or biometry `.or` the passcode) either. The Keystore doesn't ask the user itself: an authentication in the last
/// `timeoutSeconds` (LocalAuthentication's `evaluatePolicy` or `evaluateAccessControl`) lets the key be used.
package struct KeystoreUserAuthentication: Equatable, Sendable {
    /// `KeyProperties.AUTH_DEVICE_CREDENTIAL`.
    package static let deviceCredential: Int32 = 1
    /// `KeyProperties.AUTH_BIOMETRIC_STRONG`.
    package static let biometricStrong: Int32 = 2
    /// How long after an authentication the key can be used.
    package static let defaultTimeout: Int32 = 10

    package var keystoreTypes: Int32
    package var timeoutSeconds: Int32
    package var invalidatedByEnrollment: Bool

    package init(keystoreTypes: Int32, timeoutSeconds: Int32 = defaultTimeout, invalidatedByEnrollment: Bool) {
        self.keystoreTypes = keystoreTypes
        self.timeoutSeconds = timeoutSeconds
        self.invalidatedByEnrollment = invalidatedByEnrollment
    }

    /// Nil for an access control that needs no user, or only what the Keystore can't check (a companion, an
    /// application password).
    package init?(_ control: SecAccessControl) {
        let flags = control.flags
        var types: Int32 = 0
        if flags.contains(.userPresence) { types |= Self.biometricStrong | Self.deviceCredential }
        if flags.contains(.biometryAny) || flags.contains(.biometryCurrentSet) { types |= Self.biometricStrong }
        if flags.contains(.devicePasscode) { types |= Self.deviceCredential }
        // `.and` of biometry and the passcode can't be asked for at once: Android takes either, as with `.or`.
        guard types != 0 else { return nil }
        self.init(keystoreTypes: types, invalidatedByEnrollment: flags.contains(.biometryCurrentSet))
    }
}

/// What the device can authenticate its owner with, for LocalAuthentication: whether a screen lock is set
/// (`KeyguardManager.isDeviceSecure`), what `BiometricManager.canAuthenticate` says, and the biometric hardware
/// `PackageManager` reports. Every answer is nil off Android or before the first activity starts.
package enum DeviceOwnerAuthentication {
    /// `BiometricManager.Authenticators.BIOMETRIC_STRONG`.
    package static let strongBiometrics: Int32 = 0x000F
    /// `BiometricManager.Authenticators.DEVICE_CREDENTIAL`.
    package static let deviceCredential: Int32 = 0x8000

    /// Whether the device has a PIN, pattern or password.
    package static func isDeviceSecure() -> Bool? {
        #if os(Android)
        return try? withContext { jni, context, contextClass in
            let manager = try jni.callObject(context, contextClass, "getSystemService", "(Ljava/lang/String;)Ljava/lang/Object;",
                                             [jvalue(object: jni.string("keyguard"))])
            let managerClass = try jni.findClass("android/app/KeyguardManager")
            return try jni.callBool(manager, managerClass, "isDeviceSecure", "()Z")
        }
        #else
        return nil
        #endif
    }

    /// `BiometricManager.canAuthenticate(authenticators)` (Android 11 and later): 0 when the authenticators can be
    /// used, otherwise its error code. On Android 10 it's `canAuthenticate()`, for any biometric; nil before.
    package static func canAuthenticate(_ authenticators: Int32) -> Int32? {
        #if os(Android)
        return try? withContext { jni, context, contextClass in
            let manager = try jni.callObject(context, contextClass, "getSystemService", "(Ljava/lang/String;)Ljava/lang/Object;",
                                             [jvalue(object: jni.string("biometric"))])
            let managerClass = try jni.findClass("android/hardware/biometrics/BiometricManager")
            do {
                return try jni.callInt(manager, managerClass, "canAuthenticate", "(I)I", [jvalue(int: authenticators)])
            } catch is JavaFailure {
                return try jni.callInt(manager, managerClass, "canAuthenticate", "()I")
            }
        }
        #else
        return nil
        #endif
    }

    /// Whether `PackageManager.hasSystemFeature(name)`.
    package static func hasSystemFeature(_ name: String) -> Bool? {
        #if os(Android)
        return try? withContext { jni, context, contextClass in
            let packages = try jni.callObject(context, contextClass, "getPackageManager", "()Landroid/content/pm/PackageManager;")
            let packagesClass = try jni.findClass("android/content/pm/PackageManager")
            return try jni.callBool(packages, packagesClass, "hasSystemFeature", "(Ljava/lang/String;)Z",
                                    [jvalue(object: jni.string(name))])
        }
        #else
        return nil
        #endif
    }

    #if os(Android)
    private static func withContext<T>(_ body: (JavaCall, jobject, jclass) throws -> T) throws -> T {
        guard let activity = auk_activity, let context = activity.pointee.clazz else {
            throw KeyError.unsupported("the activity hasn't started")
        }
        return try KeystoreKeys.call { jni in
            let contextClass = try jni.findClass("android/content/Context")
            return try body(jni, context, contextClass)
        }
    }
    #endif
}
