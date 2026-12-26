// One-time KEM private keys: noncopyable keys that decapsulate a single shared secret and are then gone. They wrap
// swift-crypto's ordinary ML-KEM and X-Wing keys.
import Foundation
import Crypto

/// A KEM private key that can decapsulate once: `decapsulate(_:)` consumes it.
@preconcurrency public protocol KEMOneTimePrivateKey: Sendable, ~Copyable {
    associatedtype PublicKey: KEMPublicKey
    /// A new random key.
    static func generate() throws -> Self
    /// Decapsulates the shared secret, using up the key.
    consuming func decapsulate(_ encapsulated: Data) throws -> SymmetricKey
    /// The public key that encapsulates secrets for this key.
    var publicKey: Self.PublicKey { get }
}

extension MLKEM768 {
    /// An ML-KEM-768 private key for a single decapsulation.
    public struct OneTimePrivateKey: KEMOneTimePrivateKey, ~Copyable {
        private let key: MLKEM768.PrivateKey

        public typealias PublicKey = MLKEM768.PublicKey

        private init(key: MLKEM768.PrivateKey) { self.key = key }

        /// A new random key.
        public static func generate() throws -> MLKEM768.OneTimePrivateKey {
            OneTimePrivateKey(key: try MLKEM768.PrivateKey.generate())
        }

        /// A new random key.
        public init() throws { self.init(key: try MLKEM768.PrivateKey.generate()) }

        /// Decapsulates the shared secret, using up the key.
        public consuming func decapsulate<D>(_ encapsulated: D) throws -> SymmetricKey where D: DataProtocol {
            try key.decapsulate(encapsulated)
        }

        public var publicKey: MLKEM768.PublicKey { key.publicKey }
    }
}

extension MLKEM1024 {
    /// An ML-KEM-1024 private key for a single decapsulation.
    public struct OneTimePrivateKey: KEMOneTimePrivateKey, ~Copyable {
        private let key: MLKEM1024.PrivateKey

        public typealias PublicKey = MLKEM1024.PublicKey

        private init(key: MLKEM1024.PrivateKey) { self.key = key }

        /// A new random key.
        public static func generate() throws -> MLKEM1024.OneTimePrivateKey {
            OneTimePrivateKey(key: try MLKEM1024.PrivateKey.generate())
        }

        /// A new random key.
        public init() throws { self.init(key: try MLKEM1024.PrivateKey.generate()) }

        /// Decapsulates the shared secret, using up the key.
        public consuming func decapsulate<D>(_ encapsulated: D) throws -> SymmetricKey where D: DataProtocol {
            try key.decapsulate(encapsulated)
        }

        public var publicKey: MLKEM1024.PublicKey { key.publicKey }
    }
}

extension XWingMLKEM768X25519 {
    /// An X-Wing private key for a single decapsulation.
    public struct OneTimePrivateKey: KEMOneTimePrivateKey, ~Copyable {
        private let key: XWingMLKEM768X25519.PrivateKey

        public typealias PublicKey = XWingMLKEM768X25519.PublicKey

        private init(key: XWingMLKEM768X25519.PrivateKey) { self.key = key }

        /// A new random key.
        public static func generate() throws -> XWingMLKEM768X25519.OneTimePrivateKey {
            OneTimePrivateKey(key: try XWingMLKEM768X25519.PrivateKey.generate())
        }

        /// Decapsulates the shared secret, using up the key.
        public consuming func decapsulate(_ encapsulated: Data) throws -> SymmetricKey {
            try key.decapsulate(encapsulated)
        }

        public var publicKey: XWingMLKEM768X25519.PublicKey { key.publicKey }
    }
}
