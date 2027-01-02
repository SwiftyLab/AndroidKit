[AndroidKit](../../README.md) / [Other frameworks](README.md)

# Security and LocalAuthentication

Keychain items on the Android Keystore, certificates and trust, and `LAContext` over Android's lock screen and
biometrics.

On this page:

- [Security](#security)
- [LocalAuthentication](#localauthentication)

## Security

The keychain item calls, `SecItemAdd`, `SecItemCopyMatching`, `SecItemUpdate` and `SecItemDelete`, for generic and
internet passwords, keys, certificates and identities, with the `kSec` keys and values they take, iOS's `errSec`
and `errSSL` result codes, plus `SecCopyErrorMessageString` and `SecRandomCopyBytes`. Queries are written as on iOS,
as `[String: Any]`, `[String: AnyObject]` or `[CFString: AnyObject]` dictionaries cast `as CFDictionary`, with
results read into a `CFTypeRef?`. The module also declares the CoreFoundation names these calls use (`CFString`,
`CFDictionary`, `CFArray`, `CFTypeRef`, `CFData`, `CFDate`, `CFError`, `CFBoolean`, `kCFBooleanTrue` and
`kCFBooleanFalse`), `OSStatus`, `noErr` and `DarwinBoolean`, Dispatch's C names `dispatch_queue_t` and
`dispatch_data_t` (aliases of `DispatchQueue` and `DispatchData`, where iOS's are Dispatch's object types), and re-exports `CFAllocator` and
`kCFAllocatorDefault` from CoreGraphics. `NSOSStatusErrorDomain` comes from Foundation.

<details>
<summary>More about Security</summary>

The rest of the API is written in Swift on swift-crypto, with no Apple code:

- **Keys.** `SecKey` with `SecKeyCreateRandomKey`, `SecKeyCreateWithData`, `SecKeyCopyExternalRepresentation`,
  `SecKeyCopyPublicKey`, `SecKeyCopyAttributes`, `SecKeyCreateSignature` and `SecKeyVerifySignature`,
  `SecKeyCreateEncryptedData` and `SecKeyCreateDecryptedData`, `SecKeyCopyKeyExchangeResult`,
  `SecKeyIsAlgorithmSupported` and the older `SecKeyGeneratePair`, `SecKeyRawSign`, `SecKeyRawVerify`,
  `SecKeyEncrypt` and `SecKeyDecrypt`. RSA (1024 to 4096 bits, PKCS #1 and X9.63 external forms) and EC keys on
  P-256, P-384 and P-521 (X9.63 forms) sign with PKCS #1 v1.5, PSS and ECDSA (X9.62 and RFC 4754 signatures),
  encrypt with PKCS #1, OAEP (SHA-1 and SHA-256) and the ECIES `SecKeyAlgorithm`s (standard and
  cofactor, X9.63 KDF, AES-GCM), and exchange keys with ECDH. `kSecAttrTokenIDSecureEnclave` makes a P-256 key in
  the Android Keystore: its private key never leaves the Keystore, and it signs (ECDSA) and agrees (ECDH) there.
- **Certificates.** `SecCertificate` reads DER or PEM X.509 certificates: `SecCertificateCreateWithData`,
  `SecCertificateCopyData`, `SecCertificateCopySubjectSummary`, `SecCertificateCopyCommonName`,
  `SecCertificateCopyEmailAddresses`, `SecCertificateCopyNormalizedIssuerSequence` and
  `SecCertificateCopyNormalizedSubjectSequence`, `SecCertificateCopySerialNumberData`, `SecCertificateCopyKey`
  and the older `SecCertificateCopyPublicKey` and `SecCertificateCopySerialNumber`.
- **Trust.** `SecPolicyCreateBasicX509`, `SecPolicyCreateSSL`, `SecPolicyCreateRevocation` and
  `SecPolicyCreateWithProperties`, and `SecTrust` with `SecTrustCreateWithCertificates`, `SecTrustEvaluateWithError`,
  `SecTrustEvaluateAsyncWithError`, the older `SecTrustEvaluate` and `SecTrustEvaluateAsync`, anchors
  (`SecTrustSetAnchorCertificates`, `SecTrustSetAnchorCertificatesOnly`, `SecTrustCopyAnchorCertificates`), the
  verify date, policies, `SecTrustCopyCertificateChain`, `SecTrustCopyKey`, `SecTrustCopyResult`,
  `SecTrustCopyProperties` and exceptions (`SecTrustCopyExceptions`, `SecTrustSetExceptions`). The chain is built and
  checked in Swift: signatures (RSA and ECDSA with SHA-256, SHA-384 and SHA-512), validity dates, basic
  constraints and path length, key usage, critical extensions and, for TLS, the extended key usage, the host name
  against the subject alternative names, RSA key sizes and certificate lifetimes. The system's roots are read
  from the platform's CA store (`/apex/com.android.conscrypt/cacerts` or `/system/etc/security/cacerts` on
  Android).
- **Identities.** `SecIdentity` (`SecIdentityCopyCertificate`, `SecIdentityCopyPrivateKey`), stored certificates
  and private keys found as `kSecClassIdentity` items, and `SecPKCS12Import` (on Android, through
  `java.security.KeyStore`).
- **The rest.** `SecAccessControlCreateWithFlags`, `SecCreateSharedWebCredentialPassword`, the `sec_certificate_t`,
  `sec_identity_t` and `sec_trust_t` wrappers with `sec_retain` and `sec_release`, the TLS cipher suite and
  protocol version values (`SSLCipherSuite`, `tls_protocol_version_t`, `tls_ciphersuite_t`) and the
  `kSecAttr`, `kSecPolicy`, `kSecTrust`, `kSecImport` and `kSecPropertyKey` constants.

On Android, the items are kept in one file, `androidkit/keychain.bin` in the app's files directory, encrypted with
AES-GCM under a 256-bit key that's made in the Android Keystore (`AndroidKeyStore`, alias `androidkit.keychain`)
and never leaves it. `AndroidKeystoreCipher` calls `KeyStore`, `KeyGenerator`, `KeyGenParameterSpec` and `Cipher`
through JNI, so it needs no Java in the APK, and works on any thread. The file is read once, at the first SecItem
call, and rewritten (atomically) after each change, so a call that changes an item takes one Keystore operation and
one file write. Off Android, for tests, the items are kept in memory.

`AndroidKeychain.storage` is AndroidKit's own. Set it before the first SecItem call to keep items elsewhere: it
takes any `KeychainStorage`, such as `InMemoryKeychainStorage` or `EncryptedFileKeychainStorage` with any
`KeychainCipher` (`AndroidKeystoreCipher(alias:)`, or `SoftwareKeychainCipher`, AES-GCM with a key in memory, for
tests). A backend on another library, such as Jetpack Security, fits behind the same protocols.
`AndroidKeystoreCipher.javaVM` is the Java VM the cipher uses, taken from the first activity and kept for the life
of the process; set it in a process without a NativeActivity.

`import UIKit` re-exports Security, as on iOS, so a file that imports UIKit can call the SecItem functions without
`import Security`.

</details>

<details>
<summary>Limits (20 items)</summary>

- **`import Foundation` doesn't bring in Security.** On iOS, Foundation exposes the SecItem calls and `kSec`
  constants; Android's Foundation can't. A file that imports only Foundation (or modules that don't re-export UIKit
  or Security) needs `import Security`, or one `@_exported import Security` in a module of the app that those files
  already import.

- **Keys and certificates in the keychain.** Software keys are stored in the encrypted file like passwords;
  Keystore keys (`kSecAttrTokenIDSecureEnclave`) stay in the Keystore, and the file keeps their alias. Deleting a
  Keystore key's item deletes the Keystore entry. Identities aren't stored themselves: adding one stores its
  certificate and private key, and a `kSecClassIdentity` search pairs stored certificates with the private keys
  that match their public keys.
- **Algorithms that aren't supported** (`SecKeyIsAlgorithmSupported` returns false, and the calls fail with
  `errSecParam`): raw RSA (`rsaSignatureRaw`, `rsaEncryptionRaw`, `rsaSignatureDigestPKCS1v15Raw`), SHA-224 digests, OAEP
  with SHA-224, SHA-384 or SHA-512 and the OAEP-AES-GCM algorithms. Keystore keys
  are P-256 only, and their key exchange needs Android 12 (API 31). `SecKeyAlgorithm` raw values are AndroidKit's
  own strings, not iOS's.
- **Trust isn't Apple's trust.** Revocation, certificate transparency and OCSP aren't checked
  (`kSecRevocationRequirePositiveResponse` makes evaluation fail with `errSecIncompleteCertRevocationCheck`); SHA-1
  signatures, name constraints and unknown critical extensions fail; host names match the subject alternative
  names only (no common-name fallback; `*` only as the whole leftmost label). The system's roots are the
  platform's built-in CA store; user-installed CAs and Android's network security config aren't used. Linux reads
  `/etc/ssl/certs/ca-certificates.crt` (or `/etc/pki/tls/certs/ca-bundle.crt`, `/etc/ssl/cert.pem`). Normalized
  issuer and subject sequences are an approximation (trimmed, case-folded strings). Policies other than basic
  X.509, SSL and revocation (`SecPolicyCreateWithProperties` with another OID) return nil.
- **Access control is enforced only by the Keystore.** `SecAccessControlCreateWithFlags` takes any flags. A
  `kSecAttrTokenIDSecureEnclave` key whose access control needs the user (`userPresence`, `biometryAny`,
  `biometryCurrentSet`, `devicePasscode`) is a Keystore key bound to authentication: it can be used for 10 seconds
  after the user authenticates with what the flags allow (LocalAuthentication's `evaluatePolicy` or
  `evaluateAccessControl`; Android can't take both a biometric and the passcode, so `.and` is treated as `.or`),
  and otherwise fails with `errSecInteractionNotAllowed`. Adding any other item or making any other key whose
  access control needs the user (or asks only for `applicationPassword`) returns `errSecUnimplemented` rather
  than storing it unprotected; `privateKeyUsage` is accepted.
- **`SecPKCS12Import` needs Android.** Elsewhere (tests on Linux) it returns `errSecUnimplemented`.
- **Not available on Android** (marked `@available(Android, unavailable)`, so code that uses them doesn't build):
  `kSecAttrAccessGroupToken` (no CryptoTokenKit tokens), `kSecPolicyAppleCodeSigning`,
  `kSecPolicyMacAppStoreReceipt`, `kSecPolicyAppleIDValidation`, `kSecPolicyApplePassbookSigning`,
  `kSecPolicyApplePayIssuerEncryption`, `kSecPolicyTeamIdentifier` (Apple's own certificate authorities and
  services) and `SecAccessControlCreateFlags.companion` (no paired companion device).
  `SecTrustCreateAndVerifyQWACTLSBinding` isn't implemented yet (it traps).
- **Shared web credentials are the app's passwords in Credential Manager.** `SecAddSharedWebCredential` and
  `SecRequestSharedWebCredential` save and pick password credentials with Android's `CredentialManager` (Android
  14 and later), through
  [CredentialsBridge.java](../../Android/java/com/soumyamahunt/androidkit/CredentialsBridge.java), which shows the
  system's sheet over the activity: saving asks the user to save the password, and requesting asks them to pick
  one. Android keeps passwords per app, not per website: the `fqdn` isn't stored, the returned dictionary's
  `kSecAttrServer` is the `fqdn` asked for (or an empty string), and there's always at most one credential, the one
  the user picked. With an `account`, a picked password for another account completes with `errSecItemNotFound`.
  A nil password, which deletes the credential on iOS, completes with `errSecUnimplemented`, as apps can't delete
  from Android's password manager. Before Android 14, without a password manager the user has set up, without the
  services (`hasCode="false"`, `NDKPlatform.servicesFactory = nil`) or off Android, both complete with
  `errSecNotAvailable`; a dismissed sheet completes with `errSecUserCanceled`, and having no saved password with
  `errSecItemNotFound`. Completions run on a background queue. Tests can set
  `DeviceFeatureServices.credentialsOverride` (UIKitPlatform) to a fake `CredentialService`.
- **TLS options are kept, not applied.** The `sec_protocol_options_*` calls set and read back the settings of a
  `_SecProtocolOptions` (versions, cipher suites and groups, ALPN protocols, server name, identity, the verify,
  challenge and key update blocks), and the `sec_protocol_metadata_*` calls read a `_SecProtocolMetadata`, both
  AndroidKit's own classes behind `sec_protocol_options_t` and `sec_protocol_metadata_t`; on other objects they do
  nothing and return empty values. Network's connections don't hand these objects out or read them yet.
  `sec_protocol_options_are_equal` compares the settings, and is false once either has a block set. The default
  versions are TLS 1.2 to 1.3 and DTLS 1.2.
- **Access groups are one group.** `kSecAttrAccessGroup` is stored and returned, but it's not matched and not part
  of an item's identity, so two items that differ only by group are duplicates. An Android app can't share its
  items with other apps.
- **Accessibility levels are stored, not enforced.** Any `kSecAttrAccessible` value is accepted, kept and matched,
  but every item can be read while the app runs, as with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`: the
  key has no user-authentication or unlocked-device requirement.
- **Backups and reinstalls.** Uninstalling the app deletes its items (iOS keeps them). If Android's backup restores
  the file on another device, or the Keystore loses the key, the old items can't be decrypted: the keychain starts
  again empty (logged under the tag `Security`). Exclude `androidkit/keychain.bin` from backups in the app's backup
  rules to avoid restoring it. Only a key the Keystore says it doesn't have, a failed GCM tag check or a key the
  Keystore invalidated counts as lost; any other Keystore or cipher failure returns `errSecNotAvailable` and leaves
  the file alone, so a Keystore that keeps failing (for example, a key it can't recover) leaves the keychain
  unavailable rather than empty.
- **No sync.** `kSecAttrSynchronizable` is accepted and ignored, and `kSecAttrSynchronizableAny` finds every item.
- **Ignored options.** `kSecUseDataProtectionKeychain`, `kSecUseAuthenticationUI`, `kSecUseOperationPrompt`, other
  `kSecUse` keys and the `kSecMatch` options other than `kSecMatchLimit` (matching is case-sensitive).
  `kSecReturnRef` returns nothing for passwords.
- **Before the activity exists**, the calls return `errSecNotAvailable` (no Java VM or files directory yet), as
  they do when the file can't be read; a call that can't write returns `errSecIO` and changes nothing.
- **Matching.** Strings and data match by their bytes, so an account added as `Data` is found by the same account as
  a `String`; numbers match by value. A search without `kSecReturn` keys returns `errSecSuccess` and a nil result.
- **Results.** A numeric `kSecMatchLimit` of 1 is treated as `kSecMatchLimitOne` and returns one value, not an
  array; larger numbers return arrays. An item added without `kSecValueData` returns empty data for
  `kSecReturnData`.
- **Value constants are `NSString`.** Item classes, accessibility levels and match limits are `NSString` (iOS:
  `CFString`), as Swift on Android won't put a `String` into an `AnyObject` dictionary implicitly. Keys are
  `CFString` (`String`). Code that stores one of these values in a `CFString` variable needs `as String`.
- **Name clashes.** The CoreFoundation names here alias the same types as CoreGraphics' (UIKit's), so files that
  import both compile; a module that declares `kCFBooleanTrue`, `noErr` or `OSStatus` itself would clash. Packages
  that check `#if canImport(Security)` to use Apple's trust and certificate API (Alamofire's server trust
  evaluation, for example) now find `SecTrust`, `SecPolicy` and `SecCertificate` here, but code that uses calls
  this module lacks (the `sec_protocol_*` calls, for example) fails to build. None of AndroidKit's dependencies
  check it.
- **Error messages** from `SecCopyErrorMessageString` are AndroidKit's own wording.

</details>

## LocalAuthentication

`LAContext` with its prompt (`evaluatePolicy`, `evaluateAccessControl`, `invalidate`, `domainState`), `LAPolicy`,
`LABiometryType`, `LAError` and its codes, `LACredentialType`, `LAAccessControlOperation`, `LAErrorDomain`,
`LATouchIDAuthenticationMaximumAllowableReuseDuration` and the `kLA` constants with iOS's values, the rights
(`LARight`, `LARightStore`, `LAPersistedRight`, `LASecret`, `LAPrivateKey`, `LAPublicKey`, the requirements),
`LADomainState` and `LAEnvironment`. The prompt is Android's `BiometricPrompt`, through
[BiometricBridge.java](../../Android/java/com/soumyamahunt/androidkit/BiometricBridge.java); the app's manifest needs
`<uses-permission android:name="android.permission.USE_BIOMETRIC" />` (granted at install).

<details>
<summary>More about LocalAuthentication</summary>

`canEvaluatePolicy(_:error:)` asks Android: `.deviceOwnerAuthentication` needs a screen lock
(`KeyguardManager.isDeviceSecure`), and `.deviceOwnerAuthenticationWithBiometrics` a screen lock and enrolled
strong biometrics (`BiometricManager.canAuthenticate(BIOMETRIC_STRONG)`) that aren't locked out. When it can't, the
error is an `LAError` in `LAErrorDomain`: `passcodeNotSet`, `biometryNotEnrolled`, `biometryNotAvailable` (no
sensor, the sensor unavailable, or a security update needed), `biometryLockout`, or `invalidContext` after
`invalidate()`. The call sets `biometryType` from the device's sensors (`PackageManager`'s features): a
fingerprint sensor is `.touchID`, a face sensor `.faceID` and an iris sensor `.opticID`, the first of those when
there are several. Checking the biometrics policy also sets `evaluatedPolicyDomainState`.

`evaluatePolicy(_:localizedReason:reply:)` (and its `async` form) shows `BiometricPrompt` over the app, titled with
the app's name and with the reason under it: strong biometrics only for the biometrics policy, strong biometrics
or the screen lock for `.deviceOwnerAuthentication`. The biometrics-only prompt has one button: the
`localizedFallbackTitle` ("Enter Password" when nil), which ends the evaluation with `.userFallback`, or, when the
fallback title is empty, the `localizedCancelTitle` ("Cancel" when nil), which ends it with `.userCancel`. The
prompt's other endings are `.userCancel` (the user dismissed it), `.systemCancel` (Android dismissed it, for
example when the app went to the background, or it timed out), `.biometryLockout` (too many attempts),
`.appCancel` (`invalidate()` while it shows), `.biometryNotEnrolled`, `.biometryNotAvailable`, `.passcodeNotSet`,
`.authenticationFailed` (the sensor failed) and `.notInteractive` (no activity to show it over). With
`interactionNotAllowed` nothing is shown and the evaluation fails with `.notInteractive`. A context remembers what
it was evaluated for: evaluating again with a policy the earlier success satisfies succeeds without a prompt,
until `invalidate()`. With `touchIDAuthenticationAllowableReuseDuration`, a strong biometric authentication in
that many seconds (unlocking the device, or another prompt) counts, which the Keystore says through a key that
needs one that recently. Replies come on a serial queue of the context's own, never the main queue.

`evaluateAccessControl(_:operation:localizedReason:reply:)` asks for what the access control's flags need:
`.biometryAny` and `.biometryCurrentSet` a strong biometric, `.devicePasscode` the screen lock, `.userPresence` (or
biometry `.or` the passcode) either; `.applicationPassword` needs `setCredential(_:type:)` first. One that needs
nothing succeeds at once. A success also lets Keystore keys made with such an access control be used for the next
10 seconds (see Security's access control above, and CryptoKit's Secure Enclave keys).

`domainState.biometry.stateHash` (and the deprecated `evaluatedPolicyDomainState`) is a SHA-256 digest that
changes when the enrolled strong biometrics do. Android doesn't list enrolments, so BiometricBridge keeps a
Keystore key that Android invalidates when a biometric is enrolled or all are removed, and a random identifier
replaced with it. `LAEnvironment.currentUser.state` lists the biometric sensor and the screen lock.

`LARight` asks for its `LAAuthenticationRequirement` with the same prompt (`.default` a biometric or the screen
lock, `.biometry` and `biometry(fallback: .default)` a biometric, `biometry(fallback: .devicePasscode)` either,
`.biometryCurrentSet` a biometric of the set enrolled when the right was made) and stays authorized until
`deauthorize()`. `LARightStore.shared` saves a right as a keychain item (service
`androidkit.localauthentication.rights`) with a new P-256 key in the Keystore and the secret; `right(forIdentifier:)`
and the remove calls find it by identifier, with `errSecItemNotFound` and `errSecDuplicateItem` in
`NSOSStatusErrorDomain` as the keychain gives. While the persisted right is authorized, its `key` signs, decrypts
and agrees keys through Security's key calls and its `secret` can be read; before, they fail with
`.authenticationFailed`. Completions come on a background queue.

Tests can set `DeviceFeatureServices.biometricPromptOverride` (UIKitPlatform) to a fake `BiometricPromptService`.

</details>

<details>
<summary>Limits (13 items)</summary>

- **Biometrics are strong biometrics.** Android's weaker classes (most face unlock) don't count, as iOS's
  biometrics are all strong and the Keystore accepts only strong ones; `biometryType` names a face sensor all the
  same. `BIOMETRIC_WEAK` isn't used.
- **The biometric type is the sensor, not what's enrolled.** Touch ID means a fingerprint sensor, Face ID a face
  sensor and Optic ID an iris sensor; a device with several reports the first of those even when only another is
  enrolled, as Android doesn't say which sensor has enrolments.
- **Lockout is from the prompt.** `BiometricManager` doesn't say when biometrics are locked out, so
  `canEvaluatePolicy` gives `biometryLockout` after a prompt in this process ended with Android's lockout: for 30
  seconds after a temporary one, and after a permanent one until the user authenticates with the screen lock here.
  Android keeps prompting after a failed attempt until it locks biometrics out, so `.authenticationFailed` is only
  what the sensor's own failures give. Before the first activity starts, and on Linux, the checks say
  `passcodeNotSet`.
- **The prompt's buttons.** Android's prompt has at most one button. With the screen lock allowed
  (`.deviceOwnerAuthentication`, `.userPresence`) it has none, so `localizedCancelTitle` and
  `localizedFallbackTitle` aren't shown (the user dismisses it with Back, which is `.userCancel`). The
  biometrics-only prompt shows the fallback button from the start, not after a failed attempt, and then no cancel
  button. An empty `localizedReason`, which iOS refuses, shows a prompt with the app's name only.
- **Reuse is any strong biometric.** `touchIDAuthenticationAllowableReuseDuration` counts any strong biometric
  authentication in that time, unlocking the device or a prompt of any app, as the Keystore doesn't tell them apart
  (iOS counts unlocking the device only). It's rounded up to whole seconds.
- **Keys bound to authentication use a 10-second window.** The Keystore doesn't tie a key to one `LAContext`, so a
  Secure Enclave key whose access control needs the user can be used for 10 seconds after any authentication that
  satisfies it, not for as long as the evaluated context lives; `BiometricPrompt.CryptoObject` (one prompt per use)
  isn't used, as it would need a prompt for every signature and can't carry key agreement before Android 15.
- **The domain state changes less often.** Android invalidates the Keystore key behind `stateHash` when a
  biometric is enrolled or all are removed, not when one of several is removed. The Keystore only reports that
  invalidation right after a biometric authentication, so a new enrolment shows in the domain state after the app's
  next successful biometric evaluation, not at once. It's nil with no strong biometric enrolled, and it changes when
  the app's data is cleared.
- **Environment changes are found when read.** Android doesn't say when the mechanisms change, so
  `LAEnvironment`'s observers are told when a read of `state` finds it different from the one before. Its
  mechanisms' `localizedName` is AndroidKit's English wording.
- **Rights are kept by the app.** A persisted right's secret is a keychain item and its key a Keystore key that
  isn't bound to authentication: the app, not the Keystore, refuses to use them while the right isn't authorized.
  A right's `biometryCurrentSet` binding compares the domain state, and fails with `.biometryNotEnrolled` once it
  changed. `LAPrivateKey.exchangeKeys` needs Android 12; on older versions rights' keys only sign and decrypt
  nothing (ECIES needs key agreement).
- **Without the Java helpers** (`hasCode="false"`, `NDKPlatform.servicesFactory = nil`) the checks still work, through
  Security's JNI queries, but nothing can be shown: evaluations fail with `.notInteractive`, and the domain state
  is nil.
- **Not available on Android** (a compile error that says why): the companion policies
  (`deviceOwnerAuthenticationWithCompanion`, `deviceOwnerAuthenticationWithBiometricsOrCompanion`),
  `LACompanionType`, `LADomainStateCompanion`, `LADomainState.companion` and
  `LAEnvironment.MechanismCompanion.type`, as no watch or other device unlocks an Android device (`companions` is
  always empty, and evaluating a companion access control fails with `.companionNotAvailable`).
- **The error pointer** of `canEvaluatePolicy(_:error:)` is an `UnsafeMutablePointer<NSError?>?`, as Android's
  Foundation has no `NSErrorPointer`: `&error` passes an `NSError?` variable as on iOS.
- **`LAContext` is an `ObservableObject`** that never publishes: none of its properties change on their own.

</details>
