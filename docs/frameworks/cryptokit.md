[AndroidKit](../../README.md) / [Other frameworks](README.md)

# CryptoKit

The `CryptoKit` module re-exports `Crypto` from Apple's [swift-crypto](https://github.com/apple/swift-crypto), which
implements CryptoKit's API on BoringSSL away from Apple's platforms. Code that imports CryptoKit compiles
unchanged: SHA-2, SHA-3, `Insecure.SHA1` and `Insecure.MD5`, HMAC, HKDF, `SymmetricKey`, `AES.GCM`, `ChaChaPoly`,
P-256, P-384, P-521, Curve25519, HPKE, ML-KEM, ML-DSA and X-Wing.

<details>
<summary>More about CryptoKit</summary>

On top of swift-crypto, the module adds what CryptoKit has and swift-crypto 4 doesn't, in Swift (it depends on
Security and LocalAuthentication for the Secure Enclave keys' `SecAccessControl` and `LAContext`):

- **The span API.** `HashFunction.update(bytes:)` and `hash(bytes:)`, `HMAC.update(bytes:)` and
  `authenticationCode(for:using:)` over a `RawSpan`, HKDF's `deriveKey(...output:)`, `extract(...salt:)` and
  `expand(...into:)` with `OutputRawSpan`, `SymmetricKey(copying:)`, `SymmetricKey(copyingWithZeroing:)` (which zeroes
  the source), `SymmetricKey(size:initializingWith:)` and `SymmetricKey.bytes`, the nonces' `init(copying:)`, `bytes`
  and `count`, and in-place `AES.GCM` and `ChaChaPoly` `seal(inPlace:...)` and `open(inPlace:...)`. They copy through
  swift-crypto's buffer API, so they give the same results with one more copy.
- **One-time KEM keys.** `KEMOneTimePrivateKey` and the noncopyable `MLKEM768.OneTimePrivateKey`,
  `MLKEM1024.OneTimePrivateKey` and `XWingMLKEM768X25519.OneTimePrivateKey`, whose `decapsulate` consumes the key.
  They wrap swift-crypto's ordinary keys.
- **Secure Enclave keys in the Android Keystore.** `SecureEnclave.P256.Signing.PrivateKey` and
  `SecureEnclave.P256.KeyAgreement.PrivateKey` make a P-256 key in the Keystore (in StrongBox where the device has
  it and can make such a key, otherwise in the TEE), through Security's JNI calls: the private key never leaves the
  Keystore, which signs (ECDSA, over the SHA-256 digest of the data or a digest given) and agrees (ECDH, from
  Android 12) there. The key's `dataRepresentation` names its Keystore alias, so `init(dataRepresentation:)` opens
  the same key in a later launch. `compactRepresentable` (true by default) makes keys until the public key has a
  compact representation, as on iOS. `SecureEnclave.isAvailable` says whether the Keystore keeps keys in secure
  hardware (asked once per process, by making a key and reading its `KeyInfo`); it's false on Linux.

</details>

<details>
<summary>Limits (4 items)</summary>

- **Secure Enclave keys.** On Android their private key is in the Keystore, not in an enclave: a device whose
  Keystore is software only (`isAvailable` false, as on many emulators) still makes them. A key stays in the
  Keystore until the app is uninstalled or its data cleared, as nothing on iOS deletes one: an app that drops a
  `dataRepresentation` leaves its key behind. An access control that asks for the user (`.userPresence`,
  `.biometryAny`, `.biometryCurrentSet`, `.devicePasscode`) makes a key bound to authentication
  (`setUserAuthenticationParameters`), which the Keystore lets be used for 10 seconds after the user
  authenticates (iOS asks for each use, or lets an evaluated context's authentication count). Evaluate a context
  first (`evaluatePolicy` or `evaluateAccessControl`) and use the key within that time, or use it off the main
  thread, where it shows the prompt with the `authenticationContext`'s `localizedReason` (or a new context's) and
  waits; on the main thread, which draws the prompt, a key used without a recent authentication throws
  `errSecInteractionNotAllowed`, as it does when the context has `interactionNotAllowed`, and a dismissed prompt
  throws `errSecAuthFailed`. `.biometryCurrentSet` keys stop working when a biometric is enrolled or all are
  removed. An access control that asks only for a companion or an application password throws
  `errSecUnimplemented`, as the Keystore can't check either. Failures are
  `CryptoKitError.underlyingCoreCryptoError` with a Security result code: `errSecParam` for a
  `dataRepresentation` that isn't one, `errSecItemNotFound` when the Keystore no longer has the key,
  `errSecInternalComponent` when the Keystore fails (key agreement before Android 12), and `errSecUnimplemented`
  on Linux. The keys' types don't conform to `DiffieHellmanKeyAgreement` or `HPKEDiffieHellmanPrivateKey`, whose
  requirements swift-crypto declares with typed throws. A shared secret is made as a software ECDH secret whose
  bytes are then replaced with the Keystore's, as swift-crypto has no way to make one from bytes.
- **Not available on Android** (a compile error that says why): `SecureEnclave.MLKEM768`, `MLKEM1024`, `MLDSA65`
  and `MLDSA87`, as the Android Keystore has no ML-KEM or ML-DSA keys (on Linux, making or opening one throws
  `errSecUnimplemented`), and `CorecryptoCurveType`, a type of Apple's corecrypto library.
- **swift-crypto 4.x.** The package takes swift-crypto from 3.0 up to, not including, 5.0. From 5.0 swift-crypto
  re-exports any `CryptoKit` module it can see, and this one is in the same build folder, so rebuilding swift-crypto
  after this module was built fails with a circular dependency between `Crypto` and `CryptoKit`.
- **swift-crypto's own behaviour.** Where swift-crypto differs from CryptoKit on iOS, it differs here too; see its
  documentation. For example, opening a `ChaChaPoly` box with a wrong tag throws BoringSSL's error
  (`CryptoKitError.underlyingCoreCryptoError`), not `.authenticationFailure`. Its extra APIs (`_CryptoExtras`) aren't
  re-exported.

</details>
