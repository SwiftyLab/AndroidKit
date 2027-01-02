import Foundation
import Testing
@testable import CryptoKit
import LocalAuthentication
import Security

// The Secure Enclave keys off Android, where there's no Keystore: they report no secure hardware and refuse to be
// made, and a data representation that names no key is refused. The shared secret helper keeps the bytes it's given.

@Suite struct SecureEnclaveTests {
    private func status(_ body: () throws -> Void) -> Int32? {
        do {
            try body()
            return nil
        } catch CryptoKitError.underlyingCoreCryptoError(let error) {
            return error
        } catch {
            return Int32.min
        }
    }

    @Test func noSecureHardwareOffAndroid() {
        #if !os(Android)
        #expect(!SecureEnclave.isAvailable)
        #expect(status { _ = try SecureEnclave.P256.Signing.PrivateKey() } == errSecUnimplemented)
        #expect(status { _ = try SecureEnclave.P256.KeyAgreement.PrivateKey(compactRepresentable: false) } == errSecUnimplemented)
        #endif
    }

    @Test func accessControlTheKeystoreCantCheckIsRefused() throws {
        // User presence, biometry and the passcode bind the key to the user on Android (LocalAuthentication's
        // tests), so what happens then depends on the device. An application password can't be checked anywhere.
        let control = try #require(SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
                                                                   .applicationPassword, nil))
        #expect(status { _ = try SecureEnclave.P256.Signing.PrivateKey(accessControl: control, authenticationContext: LAContext()) }
                == errSecUnimplemented)
    }

    @Test func dataThatNamesNoKeyIsRefused() {
        #expect(status { _ = try SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: Data("not a key".utf8)) } == errSecParam)
        let other = _KeystoreKeyReference.magic + Data("someone.else's.alias".utf8)
        #expect(status { _ = try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation: other) } == errSecParam)
    }

    @Test func sharedSecretHoldsTheGivenBytes() throws {
        let bytes = Data((0..<32).map { UInt8($0 * 7 & 0xFF) })
        let secret = try _sharedSecret(bytes)
        #expect(secret.withUnsafeBytes { Data($0) } == bytes)
        // It derives keys as a secret with those bytes does: compare with a real agreement's secret.
        let mine = P256.KeyAgreement.PrivateKey()
        let theirs = P256.KeyAgreement.PrivateKey()
        let real = try mine.sharedSecretFromKeyAgreement(with: theirs.publicKey)
        let copy = try _sharedSecret(real.withUnsafeBytes { Data($0) })
        #expect(copy == real)
        #expect(copy.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(), sharedInfo: Data(), outputByteCount: 32)
                == real.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(), sharedInfo: Data(), outputByteCount: 32))
        #expect(throws: CryptoKitError.self) { try _sharedSecret(Data(count: 16)) }
    }

    @Test func postQuantumKeysThrowOffAndroid() {
        #if !os(Android)
        #expect(status { _ = try SecureEnclave.MLKEM768.PrivateKey.generate() } == errSecUnimplemented)
        #expect(status { _ = try SecureEnclave.MLDSA65.PrivateKey() } == errSecUnimplemented)
        #endif
    }
}

@Suite struct LocalAuthenticationTests {
    @Test func noLockScreenOffAndroid() {
        #if !os(Android)
        let context = LAContext()
        var error: NSError?
        #expect(!context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error))
        #expect(error?.domain == LAErrorDomain)
        #expect(error?.code == LAError.Code.passcodeNotSet.rawValue)
        #expect(!context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil))
        #expect(context.biometryType == .none)
        #endif
    }

    @Test func invalidatedContext() {
        let context = LAContext()
        context.invalidate()
        var error: NSError?
        #expect(!context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error))
        #expect(error?.code == LAError.Code.invalidContext.rawValue)
        #expect(!context.setCredential(Data([1]), type: .applicationPassword))
    }

    @Test func credentialsAndSettings() {
        let context = LAContext()
        #expect(!context.isCredentialSet(.applicationPassword))
        #expect(context.setCredential(Data([1, 2]), type: .applicationPassword))
        #expect(context.isCredentialSet(.applicationPassword))
        #expect(context.setCredential(nil, type: .applicationPassword))
        #expect(!context.isCredentialSet(.applicationPassword))
        context.touchIDAuthenticationAllowableReuseDuration = 10_000
        #expect(context.touchIDAuthenticationAllowableReuseDuration == LATouchIDAuthenticationMaximumAllowableReuseDuration)
    }

    @Test func errorsAndConstants() {
        let error = LAError(.biometryLockout)
        #expect(error.code == .biometryLockout)
        #expect(LAError.Code.biometryLockout ~= error)
        #expect(!(LAError.Code.userCancel ~= error))
        #expect(LAError.errorDomain == kLAErrorDomain)
        #expect(Int32(LAError.Code.notInteractive.rawValue) == kLAErrorNotInteractive)
        #expect(Int32(LAError.Code.biometryNotAvailable.rawValue) == kLAErrorBiometryNotAvailable)
        #expect(Int32(LAPolicy.deviceOwnerAuthentication.rawValue) == kLAPolicyDeviceOwnerAuthentication)
        #expect(Int32(LABiometryType.faceID.rawValue) == kLABiometryTypeFaceID)
        #expect((error as NSError).domain == LAErrorDomain)
    }
}
