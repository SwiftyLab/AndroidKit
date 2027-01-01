// The Secure Enclave keys, in the Android Keystore: P-256 signing and key agreement keys whose private part is made
// in, and never leaves, the device's StrongBox or TEE (Security's `SecureHardwareKeys` does the JNI). A key's
// `dataRepresentation` names its Keystore alias, so it opens the same key in a later launch, as a Secure Enclave
// blob does on iOS. The ML-KEM and ML-DSA keys have no Keystore counterpart and are generated unavailable.

import Foundation
import LocalAuthentication
import Security

/// Keys kept in secure hardware.
public enum SecureEnclave: Sendable {
    /// Whether the device's Keystore keeps keys in secure hardware (a TEE or StrongBox). False on Linux, and on
    /// devices and emulators whose Keystore is software only, where keys can still be made.
    public static var isAvailable: Bool { SecureHardwareKeys.isAvailable }

    /// The P-256 keys.
    public enum P256: Sendable {
        /// P-256 signing keys.
        public enum Signing: Sendable {}
        /// P-256 key agreement keys.
        public enum KeyAgreement: Sendable {}
    }
}

/// A curve type of Apple's corecrypto library.
@available(Android, unavailable, message: "Not available on Android: corecrypto is Apple's library; swift-crypto runs on BoringSSL")
public struct CorecryptoCurveType {}

/// A Secure Enclave key's identity: its Keystore alias and its public key, and the context that authenticates its
/// use when its access control asks for the user. Such a key's alias says what the Keystore accepts
/// (`<prefix>auth<types>.<uuid>`), so a key opened from its `dataRepresentation` asks for the same.
struct _KeystoreKeyReference: Sendable {
    /// What a `dataRepresentation` starts with, then the alias in UTF-8.
    static let magic = Data("androidkit.keystore.p256:".utf8)

    let alias: String
    let publicX963: Data
    var authenticationContext: LAContext?

    /// The Keystore's `AUTH_*` types the key needs, or nil for a key that needs no user.
    var authenticationTypes: Int32? {
        let rest = alias.dropFirst(SecureHardwareKeys.aliasPrefix.count)
        guard rest.hasPrefix("auth"), let dot = rest.firstIndex(of: ".") else { return nil }
        return Int32(rest[rest.index(rest.startIndex, offsetBy: 4)..<dot])
    }

    var dataRepresentation: Data { Self.magic + Data(alias.utf8) }

    /// A new key. With `compactRepresentable`, keys are made until one's public key has a compact representation
    /// (half of them do), as on iOS.
    static func generate(
        _ use: SecureHardwareKeys.Use, compactRepresentable: Bool, accessControl: SecAccessControl, context: LAContext?
    ) throws -> _KeystoreKeyReference {
        var authentication: KeystoreUserAuthentication?
        var prefix = SecureHardwareKeys.aliasPrefix
        if accessControl.requiresUserAuthentication {
            // A companion or an application password is all it asks for: the Keystore can't check either.
            guard let required = KeystoreUserAuthentication(accessControl) else {
                throw CryptoKitError.underlyingCoreCryptoError(error: errSecUnimplemented)
            }
            authentication = required
            prefix += "auth\(required.keystoreTypes)."
        }
        for _ in 0..<32 {
            let made = try keystore { () throws(SecureHardwareKeys.Failure) in
                try SecureHardwareKeys.generate(for: use, authentication: authentication, aliasPrefix: prefix)
            }
            let publicKey = try? Crypto.P256.KeyAgreement.PublicKey(x963Representation: made.publicX963)
            if !compactRepresentable || publicKey?.compactRepresentation != nil {
                return _KeystoreKeyReference(alias: made.alias, publicX963: made.publicX963, authenticationContext: context)
            }
            SecureHardwareKeys.delete(alias: made.alias)
        }
        throw CryptoKitError.underlyingCoreCryptoError(error: errSecInternalComponent)
    }

    /// The key a `dataRepresentation` names. Throws `errSecParam` for data that isn't one, and `errSecItemNotFound`
    /// when the Keystore doesn't have the key.
    init(dataRepresentation: Data, authenticationContext: LAContext?) throws {
        let bytes = Data(dataRepresentation)
        guard bytes.starts(with: Self.magic),
              let alias = String(data: bytes.dropFirst(Self.magic.count), encoding: .utf8),
              alias.hasPrefix(SecureHardwareKeys.aliasPrefix) else {
            throw CryptoKitError.underlyingCoreCryptoError(error: errSecParam)
        }
        self.alias = alias
        self.authenticationContext = authenticationContext
        publicX963 = try Self.keystore { () throws(SecureHardwareKeys.Failure) in try SecureHardwareKeys.publicKey(alias: alias) }
    }

    private init(alias: String, publicX963: Data, authenticationContext: LAContext?) {
        self.alias = alias
        self.publicX963 = publicX963
        self.authenticationContext = authenticationContext
    }

    func signature(digest: Data) throws -> Crypto.P256.Signing.ECDSASignature {
        let der = try authenticated(.useKeySign) { () throws(SecureHardwareKeys.Failure) in
            try SecureHardwareKeys.sign(alias: alias, digest: digest)
        }
        return try Crypto.P256.Signing.ECDSASignature(derRepresentation: der)
    }

    func sharedSecret(with publicKeyShare: Crypto.P256.KeyAgreement.PublicKey) throws -> SharedSecret {
        let secret = try authenticated(.useKeyKeyExchange) { () throws(SecureHardwareKeys.Failure) in
            try SecureHardwareKeys.agree(alias: alias, publicX963: publicKeyShare.x963Representation)
        }
        return try _sharedSecret(secret)
    }

    /// Runs a Keystore call. When the key needs the user and they haven't authenticated recently, and the call isn't
    /// on the main thread (where the prompt is drawn) and the context allows interaction, this shows the prompt
    /// with the context's `localizedReason`, waits for it and tries once more, as iOS asks before using such a key.
    private func authenticated<T>(_ operation: LAAccessControlOperation,
                                  _ body: () throws(SecureHardwareKeys.Failure) -> T) throws -> T {
        do throws(SecureHardwareKeys.Failure) {
            return try body()
        } catch {
            guard error.status == errSecInteractionNotAllowed, let types = authenticationTypes, !Thread.isMainThread else {
                throw CryptoKitError.underlyingCoreCryptoError(error: error.status)
            }
            let context = authenticationContext ?? LAContext()
            guard !context.interactionNotAllowed else { throw CryptoKitError.underlyingCoreCryptoError(error: error.status) }
            let policy: LAPolicy = types & KeystoreUserAuthentication.deviceCredential != 0
                ? .deviceOwnerAuthentication : .deviceOwnerAuthenticationWithBiometrics
            let reason = context.localizedReason.isEmpty ? "Use a key" : context.localizedReason
            guard context.evaluateAndWait(policy, localizedReason: reason, operation: operation) else {
                throw CryptoKitError.underlyingCoreCryptoError(error: errSecAuthFailed)
            }
            return try Self.keystore(body)
        }
    }

    private static func keystore<T>(_ body: () throws(SecureHardwareKeys.Failure) -> T) throws -> T {
        do {
            return try body()
        } catch {
            throw CryptoKitError.underlyingCoreCryptoError(error: error.status)
        }
    }
}

/// A `SharedSecret` holding `bytes`, a P-256 ECDH result. swift-crypto makes shared secrets only from its own key
/// agreement, so this agrees two throwaway software keys (which gives a secret of the same 32 bytes) and copies the
/// Keystore's bytes over that fresh buffer, which nothing else holds.
func _sharedSecret(_ bytes: Data) throws -> SharedSecret {
    let mine = Crypto.P256.KeyAgreement.PrivateKey()
    let theirs = Crypto.P256.KeyAgreement.PrivateKey()
    let secret = try mine.sharedSecretFromKeyAgreement(with: theirs.publicKey)
    try secret.withUnsafeBytes { buffer in
        guard buffer.count == bytes.count, let base = buffer.baseAddress else {
            throw CryptoKitError.underlyingCoreCryptoError(error: errSecInternalComponent)
        }
        bytes.copyBytes(to: UnsafeMutableRawBufferPointer(start: UnsafeMutableRawPointer(mutating: base), count: buffer.count))
    }
    return secret
}

extension SecureEnclave.P256.Signing {
    /// A P-256 signing key in the Android Keystore.
    public struct PrivateKey: Sendable {
        let reference: _KeystoreKeyReference
        public let publicKey: Crypto.P256.Signing.PublicKey

        /// The key's Keystore reference: give it to `init(dataRepresentation:)` to use the key again.
        public var dataRepresentation: Data { reference.dataRepresentation }

        /// A new key. An access control that asks for the user (presence, biometry, the passcode) makes a key the
        /// Keystore lets be used only within seconds of an authentication (see LocalAuthentication); one that asks
        /// only for a companion or an application password throws `errSecUnimplemented`. `authenticationContext`
        /// shows the prompt when the key is used off the main thread without a recent authentication.
        public init(
            compactRepresentable: Bool = true,
            accessControl: SecAccessControl = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, [], nil)!,
            authenticationContext: LAContext? = nil
        ) throws {
            try self.init(_KeystoreKeyReference.generate(.signing, compactRepresentable: compactRepresentable, accessControl: accessControl,
                                                         context: authenticationContext))
        }

        /// The key a `dataRepresentation` names.
        public init(dataRepresentation: Data, authenticationContext: LAContext? = nil) throws {
            try self.init(_KeystoreKeyReference(dataRepresentation: dataRepresentation, authenticationContext: authenticationContext))
        }

        private init(_ reference: _KeystoreKeyReference) throws {
            self.reference = reference
            publicKey = try Crypto.P256.Signing.PublicKey(x963Representation: reference.publicX963)
        }

        /// Signs a digest the caller made, such as a SHA-256 digest.
        public func signature<D: Digest>(for digest: D) throws -> Crypto.P256.Signing.ECDSASignature {
            try reference.signature(digest: Data(digest))
        }

        /// Signs the SHA-256 digest of `data`.
        public func signature<D: DataProtocol>(for data: D) throws -> Crypto.P256.Signing.ECDSASignature {
            try signature(for: SHA256.hash(data: data))
        }
    }
}

extension SecureEnclave.P256.KeyAgreement {
    /// A P-256 key agreement key in the Android Keystore, which has key agreement from Android 12.
    public struct PrivateKey: Sendable {
        public typealias PublicKey = Crypto.P256.KeyAgreement.PublicKey

        let reference: _KeystoreKeyReference
        public let publicKey: Crypto.P256.KeyAgreement.PublicKey

        /// The key's Keystore reference: give it to `init(dataRepresentation:)` to use the key again.
        public var dataRepresentation: Data { reference.dataRepresentation }

        /// A new key. An access control that asks for the user (presence, biometry, the passcode) makes a key the
        /// Keystore lets be used only within seconds of an authentication (see LocalAuthentication); one that asks
        /// only for a companion or an application password throws `errSecUnimplemented`. `authenticationContext`
        /// shows the prompt when the key is used off the main thread without a recent authentication.
        public init(
            compactRepresentable: Bool = true,
            accessControl: SecAccessControl = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, [], nil)!,
            authenticationContext: LAContext? = nil
        ) throws {
            try self.init(_KeystoreKeyReference.generate(.keyAgreement, compactRepresentable: compactRepresentable, accessControl: accessControl,
                                                         context: authenticationContext))
        }

        /// The key a `dataRepresentation` names.
        public init(dataRepresentation: Data, authenticationContext: LAContext? = nil) throws {
            try self.init(_KeystoreKeyReference(dataRepresentation: dataRepresentation, authenticationContext: authenticationContext))
        }

        private init(_ reference: _KeystoreKeyReference) throws {
            self.reference = reference
            publicKey = try Crypto.P256.KeyAgreement.PublicKey(x963Representation: reference.publicX963)
        }

        /// The ECDH shared secret with another party's public key, computed in the Keystore.
        public func sharedSecretFromKeyAgreement(with publicKeyShare: Crypto.P256.KeyAgreement.PublicKey) throws -> SharedSecret {
            try reference.sharedSecret(with: publicKeyShare)
        }
    }
}

// MARK: Post-quantum keys

/// What the post-quantum Secure Enclave keys throw: no Keystore holds such keys.
private var _noKeystoreKey: CryptoKitError { .underlyingCoreCryptoError(error: errSecUnimplemented) }

@available(Android, unavailable, message: "Not available on Android: the Android Keystore has no ML-DSA keys")
extension SecureEnclave {
    public enum MLDSA65: Sendable {
        /// An ML-DSA key in secure hardware, which no Android Keystore has: making or opening one throws
        /// `errSecUnimplemented` (on Linux, which has no Keystore either).
        public struct PrivateKey: Sendable {
            public let publicKey: Crypto.MLDSA65.PublicKey
            public let dataRepresentation: Data

            public init(
                accessControl: SecAccessControl = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, [], nil)!,
                authenticationContext: LAContext? = nil
            ) throws {
                throw _noKeystoreKey
            }

            public init<D: DataProtocol>(dataRepresentation: D, authenticationContext: LAContext? = nil) throws {
                throw _noKeystoreKey
            }

            public func signature<D: DataProtocol>(for data: D) throws -> Data { throw _noKeystoreKey }

            public func signature<D: DataProtocol, C: DataProtocol>(for data: D, context: C) throws -> Data {
                throw _noKeystoreKey
            }
        }
    }
}

@available(Android, unavailable, message: "Not available on Android: the Android Keystore has no ML-DSA keys")
extension SecureEnclave {
    public enum MLDSA87: Sendable {
        /// An ML-DSA key in secure hardware, which no Android Keystore has: making or opening one throws
        /// `errSecUnimplemented` (on Linux, which has no Keystore either).
        public struct PrivateKey: Sendable {
            public let publicKey: Crypto.MLDSA87.PublicKey
            public let dataRepresentation: Data

            public init(
                accessControl: SecAccessControl = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, [], nil)!,
                authenticationContext: LAContext? = nil
            ) throws {
                throw _noKeystoreKey
            }

            public init<D: DataProtocol>(dataRepresentation: D, authenticationContext: LAContext? = nil) throws {
                throw _noKeystoreKey
            }

            public func signature<D: DataProtocol>(for data: D) throws -> Data { throw _noKeystoreKey }

            public func signature<D: DataProtocol, C: DataProtocol>(for data: D, context: C) throws -> Data {
                throw _noKeystoreKey
            }
        }
    }
}

@available(Android, unavailable, message: "Not available on Android: the Android Keystore has no ML-KEM keys")
extension SecureEnclave {
    public enum MLKEM768: Sendable {
        /// An ML-KEM key in secure hardware, which no Android Keystore has: making or opening one throws
        /// `errSecUnimplemented` (on Linux, which has no Keystore either).
        public struct PrivateKey: Sendable {
            public typealias PublicKey = Crypto.MLKEM768.PublicKey

            public let publicKey: Crypto.MLKEM768.PublicKey
            public let dataRepresentation: Data

            public static func generate() throws -> SecureEnclave.MLKEM768.PrivateKey { throw _noKeystoreKey }

            public init(
                accessControl: SecAccessControl = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, [], nil)!,
                authenticationContext: LAContext? = nil
            ) throws {
                throw _noKeystoreKey
            }

            public init<D: DataProtocol>(dataRepresentation: D, authenticationContext: LAContext? = nil) throws {
                throw _noKeystoreKey
            }

            public func decapsulate<D: DataProtocol>(_ encapsulated: D) throws -> SymmetricKey { throw _noKeystoreKey }
        }
    }
}

@available(Android, unavailable, message: "Not available on Android: the Android Keystore has no ML-KEM keys")
extension SecureEnclave {
    public enum MLKEM1024: Sendable {
        /// An ML-KEM key in secure hardware, which no Android Keystore has: making or opening one throws
        /// `errSecUnimplemented` (on Linux, which has no Keystore either).
        public struct PrivateKey: Sendable {
            public typealias PublicKey = Crypto.MLKEM1024.PublicKey

            public let publicKey: Crypto.MLKEM1024.PublicKey
            public let dataRepresentation: Data

            public static func generate() throws -> SecureEnclave.MLKEM1024.PrivateKey { throw _noKeystoreKey }

            public init(
                accessControl: SecAccessControl = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, [], nil)!,
                authenticationContext: LAContext? = nil
            ) throws {
                throw _noKeystoreKey
            }

            public init<D: DataProtocol>(dataRepresentation: D, authenticationContext: LAContext? = nil) throws {
                throw _noKeystoreKey
            }

            public func decapsulate<D: DataProtocol>(_ encapsulated: D) throws -> SymmetricKey { throw _noKeystoreKey }
        }
    }
}
