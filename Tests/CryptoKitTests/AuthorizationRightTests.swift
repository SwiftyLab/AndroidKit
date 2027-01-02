import Foundation
import Testing
@testable import LocalAuthentication
import Security
import UIKitPlatform

// Rights over the fake prompt: authorizing, the requirement's authenticators, the rights store's records with a
// software key in place of the Keystore's, and the environment's mechanisms.

/// Records in memory, with software P-256 keys.
final class MemoryRightRecords: LARightRecords, @unchecked Sendable {
    private let lock = NSLock()
    private var records: [String: LARightRecord] = [:]
    private var keys: [String: SecKey] = [:]

    var keyCount: Int { lock.withLock { keys.count } }

    func load(_ identifier: String) throws -> LARightRecord? { lock.withLock { records[identifier] } }
    func save(_ record: LARightRecord) throws { lock.withLock { records[record.identifier] = record } }
    func remove(_ identifier: String) throws { lock.withLock { _ = records.removeValue(forKey: identifier) } }
    func identifiers() throws -> [String] { lock.withLock { Array(records.keys) } }

    func makeKey() throws -> (alias: String, key: SecKey) {
        let attributes: [String: Any] = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits: 256]
        guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, nil) else { throw NSError(domain: NSOSStatusErrorDomain, code: -1) }
        let alias = UUID().uuidString
        lock.withLock { keys[alias] = key }
        return (alias, key)
    }

    func key(alias: String) -> SecKey? { lock.withLock { keys[alias] } }
    func deleteKey(alias: String) { lock.withLock { _ = keys.removeValue(forKey: alias) } }
}

private func status(_ body: () async throws -> Void) async -> Int? {
    do {
        try await body()
        return nil
    } catch let error as LAError {
        return error.code.rawValue
    } catch {
        return (error as NSError).code
    }
}

@Suite struct AuthorizationRightTests {
    private func authenticator(_ device: FakeBiometricPrompt) -> LAAuthenticator {
        LAAuthenticator(service: { device }, history: LAAuthenticationHistory())
    }

    @Test func authorizingMovesTheRightsState() async {
        let device = FakeBiometricPrompt()
        let right = LARight(requirement: .biometry, authenticator: authenticator(device))
        #expect(right.state == .notAuthorized)
        #expect(await status { try await right.authorize(localizedReason: "Open the safe") } == nil)
        #expect(right.state == .authorized)
        #expect(device.requests.map(\.authenticators) == [BiometricAuthenticators.strong])
        #expect(await status { try await right.authorize(localizedReason: "Again") } == nil)
        #expect(device.requests.count == 1)
        await right.deauthorize()
        #expect(right.state == .notAuthorized)

        device.outcome = .error(code: BiometricPromptError.userCanceled)
        #expect(await status { try await right.authorize(localizedReason: "Once more") } == LAError.Code.userCancel.rawValue)
        #expect(right.state == .notAuthorized)
    }

    @Test func requirementsChooseTheAuthenticators() async {
        let cases: [(LAAuthenticationRequirement, Int32)] = [
            (.default, BiometricAuthenticators.strong | BiometricAuthenticators.deviceCredential),
            (.biometry(fallback: .devicePasscode), BiometricAuthenticators.strong | BiometricAuthenticators.deviceCredential),
            (.biometry(fallback: .default), BiometricAuthenticators.strong),
        ]
        for (requirement, authenticators) in cases {
            let device = FakeBiometricPrompt()
            let right = LARight(requirement: requirement, authenticator: authenticator(device))
            _ = await status { try await right.authorize(localizedReason: "Check") }
            #expect(device.requests.map(\.authenticators) == [authenticators])
        }
        #expect(LARight().state == .notAuthorized)
    }

    @Test func checkCanAuthorizeReportsWhatWouldStopIt() async {
        let device = FakeBiometricPrompt()
        device.strongStatus = 11
        let right = LARight(requirement: .biometry, authenticator: authenticator(device))
        #expect(await status { try await right.checkCanAuthorize() } == LAError.Code.biometryNotEnrolled.rawValue)
        let either = LARight(requirement: .default, authenticator: authenticator(device))
        #expect(await status { try await either.checkCanAuthorize() } == nil)
        #expect(device.requests.isEmpty)
    }

    @Test func currentSetRightStopsWorkingWhenEnrolmentChanges() async {
        let device = FakeBiometricPrompt()
        let right = LARight(requirement: .biometryCurrentSet, authenticator: authenticator(device))
        #expect(await status { try await right.checkCanAuthorize() } == nil)
        device.enrollment = "enrolled-b"
        #expect(await status { try await right.checkCanAuthorize() } == LAError.Code.biometryNotEnrolled.rawValue)
        #expect(await status { try await right.authorize(localizedReason: "Scan") } == LAError.Code.biometryNotEnrolled.rawValue)
        #expect(device.requests.isEmpty)
    }

    @Test func rightStateKeepsIOSValues() {
        #expect([LARight.State.unknown, .authorizing, .authorized, .notAuthorized].map(\.rawValue) == [0, 1, 2, 3])
    }
}

@Suite struct RightStoreTests {
    private func store(_ device: FakeBiometricPrompt, _ records: MemoryRightRecords) -> LARightStore {
        LARightStore(records: records, authenticator: LAAuthenticator(service: { device }, history: LAAuthenticationHistory()))
    }

    @Test func savedRightsComeBackByIdentifierOnce() async throws {
        let records = MemoryRightRecords()
        let store = store(FakeBiometricPrompt(), records)
        let saved = try await store.saveRight(LARight(), identifier: "vault", secret: Data("s3cret".utf8))
        #expect(saved.state == .notAuthorized)
        #expect(await status { _ = try await store.saveRight(LARight(), identifier: "vault") } == Int(errSecDuplicateItem))
        let found = try await store.right(forIdentifier: "vault")
        #expect(await status { _ = try await store.right(forIdentifier: "other") } == Int(errSecItemNotFound))
        #expect(try await found.key.publicKey.bytes == saved.key.publicKey.bytes)
        try await store.removeRight(found)
        #expect(records.keyCount == 0)
        #expect(await status { _ = try await store.right(forIdentifier: "vault") } == Int(errSecItemNotFound))
        #expect(await status { try await store.removeRight(forIdentifier: "vault") } == Int(errSecItemNotFound))
    }

    @Test func secretAndKeyNeedTheRightAuthorized() async throws {
        let device = FakeBiometricPrompt()
        let store = store(device, MemoryRightRecords())
        let right = try await store.saveRight(LARight(requirement: .biometry), identifier: "notes", secret: Data([1, 2, 3]))
        let message = Data("hello".utf8)
        #expect(await status { _ = try await right.secret.rawData } == LAError.Code.authenticationFailed.rawValue)
        #expect(await status { _ = try await right.key.sign(message, algorithm: .ecdsaSignatureMessageX962SHA256) }
                == LAError.Code.authenticationFailed.rawValue)

        try await right.authorize(localizedReason: "Read notes")
        #expect(try await right.secret.rawData == Data([1, 2, 3]))
        #expect(right.key.canSign(using: .ecdsaSignatureMessageX962SHA256))
        let signature = try await right.key.sign(message, algorithm: .ecdsaSignatureMessageX962SHA256)
        try await right.key.publicKey.verify(message, signature: signature, algorithm: .ecdsaSignatureMessageX962SHA256)
        #expect(await status { try await right.key.publicKey.verify(Data("other".utf8), signature: signature, algorithm: .ecdsaSignatureMessageX962SHA256) }
                == Int(errSecVerifyFailed))

        let sealed = try await right.key.publicKey.encrypt(message, algorithm: .eciesEncryptionCofactorVariableIVX963SHA256AESGCM)
        #expect(try await right.key.decrypt(sealed, algorithm: .eciesEncryptionCofactorVariableIVX963SHA256AESGCM) == message)
        await right.deauthorize()
        #expect(await status { _ = try await right.secret.rawData } == LAError.Code.authenticationFailed.rawValue)
    }

    @Test func aRightWithoutASecretHasNone() async throws {
        let store = store(FakeBiometricPrompt(), MemoryRightRecords())
        let right = try await store.saveRight(LARight(), identifier: "plain")
        try await right.authorize(localizedReason: "Open")
        #expect(await status { _ = try await right.secret.rawData } == Int(errSecItemNotFound))
    }

    @Test func removeAllRightsEmptiesTheStore() async throws {
        let records = MemoryRightRecords()
        let store = store(FakeBiometricPrompt(), records)
        _ = try await store.saveRight(LARight(), identifier: "a")
        _ = try await store.saveRight(LARight(), identifier: "b")
        try await store.removeAllRights()
        #expect(records.keyCount == 0)
        #expect(await status { _ = try await store.right(forIdentifier: "a") } == Int(errSecItemNotFound))
    }
}

@Suite struct AuthenticationEnvironmentTests {
    private final class Watcher: NSObject, LAEnvironment.Observer, @unchecked Sendable {
        var changes = 0
        func environment(_ environment: LAEnvironment, stateDidChangeFromOldState oldState: LAEnvironment.State) { changes += 1 }
    }

    @Test func stateListsTheMechanisms() {
        let device = FakeBiometricPrompt()
        let environment = LAEnvironment(authenticator: LAAuthenticator(service: { device }, history: LAAuthenticationHistory()))
        let state = environment.state
        #expect(state.biometry?.biometryType == .touchID)
        #expect(state.biometry?.isEnrolled == true)
        #expect(state.biometry?.isLockedOut == false)
        #expect(state.biometry?.isUsable == true)
        #expect(state.biometry?.stateHash.count == 32)
        #expect(state.userPassword?.isSet == true)
        #expect(state.companions.isEmpty)
        #expect(state.allMechanisms.count == 2)

        device.strongStatus = 11
        #expect(environment.state.biometry?.isEnrolled == false)
        device.deviceSensors = []
        device.secure = false
        #expect(environment.state.biometry == nil)
        #expect(environment.state.userPassword?.isSet == false)
    }

    @Test func observersHearOfChanges() {
        let device = FakeBiometricPrompt()
        let environment = LAEnvironment(authenticator: LAAuthenticator(service: { device }, history: LAAuthenticationHistory()))
        let watcher = Watcher()
        environment.addObserver(watcher)
        _ = environment.state
        _ = environment.state
        #expect(watcher.changes == 0)
        device.enrollment = "enrolled-b"
        _ = environment.state
        #expect(watcher.changes == 1)
        environment.removeObserver(watcher)
        device.enrollment = "enrolled-c"
        _ = environment.state
        #expect(watcher.changes == 1)
    }
}
