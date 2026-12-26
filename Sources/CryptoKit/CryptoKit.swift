// The CryptoKit module: Apple's swift-crypto, which implements CryptoKit's API on BoringSSL off Apple platforms.
// Code that imports CryptoKit compiles unchanged: hashes (SHA256, SHA384, SHA512, Insecure.SHA1 and MD5),
// HMAC, HKDF, SymmetricKey, AES.GCM, ChaChaPoly, P256/P384/P521 and Curve25519 all come from swift-crypto.
@_exported import Crypto
