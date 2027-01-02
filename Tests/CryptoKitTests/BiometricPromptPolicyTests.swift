import Foundation
import Testing
@testable import LocalAuthentication
import Security
import UIKitPlatform

// LocalAuthentication over a fake prompt service: what the checks and evaluations report for each state of the
// device and each way a prompt ends, with iOS's error codes. The fake stands in for Android's BiometricPrompt.

/// A device and its prompt. A prompt ends with `outcome`, or, when that's nil, stays up until dismissed.
final class FakeBiometricPrompt: BiometricPromptService, @unchecked Sendable {
    private let lock = NSLock()
    private var held: [Int: @Sendable (BiometricPromptOutcome) -> Void] = [:]
    private var shown: [BiometricPromptRequest] = []

    var secure = true
    var strongStatus: Int32 = 0
    var deviceSensors: BiometricSensors = [.fingerprint]
    var enrollment: String? = "enrolled-a"
    var unlockedRecently = false
    var outcome: BiometricPromptOutcome? = .succeeded(usedDeviceCredential: false)

    var requests: [BiometricPromptRequest] { lock.withLock { shown } }
    var showing: Int { lock.withLock { held.count } }

    func isDeviceSecure() -> Bool { secure }
    func canAuthenticate(_ authenticators: Int32) -> Int32 { strongStatus }
    func sensors() -> BiometricSensors { deviceSensors }
    func enrollmentState() -> String? { enrollment }
    func authenticatedRecently(within seconds: Int32) -> Bool { unlockedRecently }

    func authenticate(_ request: BiometricPromptRequest,
                      completion: @escaping @Sendable (BiometricPromptOutcome) -> Void) -> @Sendable () -> Void {
        let id = lock.withLock { () -> Int in
            shown.append(request)
            return shown.count
        }
        if let outcome {
            DispatchQueue.global().async { completion(outcome) }
            return {}
        }
        lock.withLock { held[id] = completion }
        return { [self] in
            lock.withLock { held.removeValue(forKey: id) }?(.error(code: BiometricPromptError.canceled))
        }
    }
}

final class StepClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current = Date(timeIntervalSince1970: 1_000_000)
    var now: Date { lock.withLock { current } }
    func advance(_ seconds: TimeInterval) { lock.withLock { current.addTimeInterval(seconds) } }
}

extension LAContext {
    static func on(_ device: FakeBiometricPrompt, clock: StepClock = StepClock()) -> LAContext {
        LAContext(authenticator: LAAuthenticator(service: { device }, history: LAAuthenticationHistory(now: { clock.now })))
    }
}

/// The `LAError` code of an evaluation's error, or nil if it succeeded.
func evaluationError(_ body: () async throws -> Bool) async -> LAError.Code? {
    do {
        _ = try await body()
        return nil
    } catch let error as LAError {
        return error.code
    } catch {
        return .authenticationFailed
    }
}

/// Waits until `condition` holds, for up to ten seconds.
func waitUntil(_ condition: () -> Bool) async {
    let deadline = Date().addingTimeInterval(10)
    while !condition() && Date() < deadline { await Task.yield() }
}

@Suite struct BiometricPolicyCheckTests {
    @Test func biometryTypeFollowsTheSensorAfterTheCheck() {
        let cases: [(BiometricSensors, LABiometryType)] = [
            ([.fingerprint], .touchID), ([.face], .faceID), ([.iris], .opticID), ([.face, .fingerprint], .touchID), ([], .none),
        ]
        for (sensors, type) in cases {
            let device = FakeBiometricPrompt()
            device.deviceSensors = sensors
            let context = LAContext.on(device)
            #expect(context.biometryType == .none)
            _ = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
            #expect(context.biometryType == type)
        }
    }

    @Test func deviceStatesGiveIOSErrors() {
        func check(_ policy: LAPolicy, _ configure: (FakeBiometricPrompt) -> Void) -> Int? {
            let device = FakeBiometricPrompt()
            configure(device)
            var error: NSError?
            let can = LAContext.on(device).canEvaluatePolicy(policy, error: &error)
            #expect(can == (error == nil))
            if let error { #expect(error.domain == LAErrorDomain) }
            return error?.code
        }
        #expect(check(.deviceOwnerAuthenticationWithBiometrics) { _ in } == nil)
        #expect(check(.deviceOwnerAuthenticationWithBiometrics) { $0.secure = false } == LAError.Code.passcodeNotSet.rawValue)
        #expect(check(.deviceOwnerAuthenticationWithBiometrics) { $0.strongStatus = 11 } == LAError.Code.biometryNotEnrolled.rawValue)
        #expect(check(.deviceOwnerAuthenticationWithBiometrics) { $0.strongStatus = 12; $0.secure = false }
                == LAError.Code.biometryNotAvailable.rawValue)
        #expect(check(.deviceOwnerAuthenticationWithBiometrics) { $0.strongStatus = 1 } == LAError.Code.biometryNotAvailable.rawValue)
        #expect(check(.deviceOwnerAuthentication) { $0.strongStatus = 11 } == nil)
        #expect(check(.deviceOwnerAuthentication) { $0.secure = false } == LAError.Code.passcodeNotSet.rawValue)
    }

    @Test func lockoutHoldsForBiometricsOnlyUntilItEnds() async {
        let device = FakeBiometricPrompt()
        device.outcome = .error(code: BiometricPromptError.lockout)
        let clock = StepClock()
        let history = LAAuthenticationHistory(now: { clock.now })
        let authenticator = LAAuthenticator(service: { device }, history: history)
        let first = LAContext(authenticator: authenticator)
        #expect(await evaluationError { try await first.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Unlock notes") }
                == .biometryLockout)
        let later = LAContext(authenticator: authenticator)
        var error: NSError?
        #expect(!later.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error))
        #expect(error?.code == LAError.Code.biometryLockout.rawValue)
        #expect(later.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil))
        clock.advance(LAAuthenticationHistory.temporaryLockout + 1)
        #expect(later.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil))
    }

    @Test func permanentLockoutEndsWithAScreenLockAuthentication() async {
        let device = FakeBiometricPrompt()
        device.outcome = .error(code: BiometricPromptError.lockoutPermanent)
        let clock = StepClock()
        let authenticator = LAAuthenticator(service: { device }, history: LAAuthenticationHistory(now: { clock.now }))
        _ = await evaluationError { try await LAContext(authenticator: authenticator).evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Sign in") }
        clock.advance(3600)
        #expect(!LAContext(authenticator: authenticator).canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil))
        device.outcome = .succeeded(usedDeviceCredential: true)
        #expect(await evaluationError { try await LAContext(authenticator: authenticator).evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Sign in") }
                == nil)
        #expect(LAContext(authenticator: authenticator).canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil))
    }

    @Test func domainStateFollowsTheEnrolledSet() {
        let device = FakeBiometricPrompt()
        let context = LAContext.on(device)
        #expect(context.evaluatedPolicyDomainState == nil)
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        let first = context.evaluatedPolicyDomainState
        #expect(first?.count == 32)
        #expect(context.domainState.biometry.stateHash == first)
        #expect(context.domainState.stateHash == first)
        #expect(context.domainState.biometry.biometryType == .touchID)
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        #expect(context.evaluatedPolicyDomainState == first)
        device.enrollment = "enrolled-b"
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        #expect(context.evaluatedPolicyDomainState != first)
        device.enrollment = nil
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        #expect(context.evaluatedPolicyDomainState == nil)
    }
}

@Suite struct BiometricPromptEvaluationTests {
    @Test func biometricsPromptShowsTheReasonAndRepliesOffTheMainThread() async {
        let device = FakeBiometricPrompt()
        let context = LAContext.on(device)
        let (success, onMain) = await withCheckedContinuation { continuation in
            context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Open your vault") { success, error in
                continuation.resume(returning: (success && error == nil, Thread.isMainThread))
            }
        }
        #expect(success && !onMain)
        let request = device.requests.first
        #expect(request?.subtitle == "Open your vault")
        #expect(request?.authenticators == BiometricAuthenticators.strong)
        #expect(request?.negativeButtonTitle == "Enter Password")
    }

    @Test func ownerAuthenticationAcceptsTheScreenLock() async {
        let device = FakeBiometricPrompt()
        device.outcome = .succeeded(usedDeviceCredential: true)
        let context = LAContext.on(device)
        #expect(await evaluationError { try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Pay") } == nil)
        #expect(device.requests.first?.authenticators == BiometricAuthenticators.strong | BiometricAuthenticators.deviceCredential)
    }

    @Test func fallbackButtonGivesUserFallbackAndAnEmptyTitleLeavesCancel() async {
        let device = FakeBiometricPrompt()
        device.outcome = .negativeButton
        let withFallback = LAContext.on(device)
        withFallback.localizedFallbackTitle = "Use PIN"
        #expect(await evaluationError { try await withFallback.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Log in") }
                == .userFallback)
        #expect(device.requests.last?.negativeButtonTitle == "Use PIN")

        let cancelOnly = LAContext.on(device)
        cancelOnly.localizedFallbackTitle = ""
        cancelOnly.localizedCancelTitle = "Not now"
        #expect(await evaluationError { try await cancelOnly.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Log in") }
                == .userCancel)
        #expect(device.requests.last?.negativeButtonTitle == "Not now")
    }

    @Test func promptEndingsMapToIOSErrors() async {
        let cases: [(Int32, LAError.Code)] = [
            (BiometricPromptError.userCanceled, .userCancel), (BiometricPromptError.canceled, .systemCancel),
            (BiometricPromptError.timeout, .systemCancel), (BiometricPromptError.lockout, .biometryLockout),
            (BiometricPromptError.lockoutPermanent, .biometryLockout), (BiometricPromptError.noBiometrics, .biometryNotEnrolled),
            (BiometricPromptError.hardwareUnavailable, .biometryNotAvailable), (BiometricPromptError.noDeviceCredential, .passcodeNotSet),
            (BiometricPromptError.unableToProcess, .authenticationFailed), (BiometricPromptError.vendor, .authenticationFailed),
            (BiometricPromptError.notShown, .notInteractive),
        ]
        for (code, expected) in cases {
            let device = FakeBiometricPrompt()
            device.outcome = .error(code: code)
            let context = LAContext.on(device)
            #expect(await evaluationError { try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Check") } == expected)
        }
    }

    @Test func invalidateDismissesThePromptWithAppCancel() async {
        let device = FakeBiometricPrompt()
        device.outcome = nil
        let context = LAContext.on(device)
        async let result = evaluationError { try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Wait") }
        await waitUntil { device.showing == 1 }
        context.invalidate()
        #expect(await result == .appCancel)
        #expect(device.showing == 0)
        #expect(await evaluationError { try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Again") } == .invalidContext)
    }

    @Test func interactionNotAllowedShowsNothing() async {
        let device = FakeBiometricPrompt()
        let context = LAContext.on(device)
        context.interactionNotAllowed = true
        #expect(await evaluationError { try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Quiet") } == .notInteractive)
        #expect(device.requests.isEmpty)
    }

    @Test func checkFailuresComeBeforeThePrompt() async {
        let device = FakeBiometricPrompt()
        device.strongStatus = 11
        let context = LAContext.on(device)
        #expect(await evaluationError { try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Scan") }
                == .biometryNotEnrolled)
        #expect(device.requests.isEmpty)
    }

    @Test func anEvaluatedContextDoesNotAskAgain() async {
        let device = FakeBiometricPrompt()
        let context = LAContext.on(device)
        #expect(await evaluationError { try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "One") } == nil)
        #expect(await evaluationError { try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Two") } == nil)
        #expect(await evaluationError { try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Three") } == nil)
        #expect(device.requests.count == 1)

        device.outcome = .succeeded(usedDeviceCredential: true)
        let passcode = LAContext.on(device)
        #expect(await evaluationError { try await passcode.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "PIN") } == nil)
        #expect(await evaluationError { try await passcode.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Finger") } == nil)
        #expect(device.requests.count == 3)
    }

    @Test func recentBiometricUnlockIsReusedWithinTheDuration() async {
        let device = FakeBiometricPrompt()
        device.unlockedRecently = true
        let noReuse = LAContext.on(device)
        _ = await evaluationError { try await noReuse.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "A") }
        #expect(device.requests.count == 1)
        let reuse = LAContext.on(device)
        reuse.touchIDAuthenticationAllowableReuseDuration = 60
        #expect(await evaluationError { try await reuse.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "B") } == nil)
        #expect(device.requests.count == 1)
    }

    @Test func accessControlFlagsChooseWhatThePromptAccepts() async throws {
        let cases: [(SecAccessControlCreateFlags, Int32)] = [
            (.userPresence, BiometricAuthenticators.strong | BiometricAuthenticators.deviceCredential),
            (.biometryAny, BiometricAuthenticators.strong), (.biometryCurrentSet, BiometricAuthenticators.strong),
            (.devicePasscode, BiometricAuthenticators.deviceCredential),
            ([.biometryAny, .or, .devicePasscode], BiometricAuthenticators.strong | BiometricAuthenticators.deviceCredential),
        ]
        for (flags, authenticators) in cases {
            let device = FakeBiometricPrompt()
            let control = try #require(SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, flags, nil))
            let context = LAContext.on(device)
            #expect(await evaluationError { try await context.evaluateAccessControl(control, operation: .useItem, localizedReason: "Read token") } == nil)
            #expect(device.requests.map(\.authenticators) == [authenticators])
        }
    }

    @Test func accessControlWithoutUserFlagsSucceedsAtOnce() async throws {
        let device = FakeBiometricPrompt()
        let context = LAContext.on(device)
        let open = try #require(SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleAfterFirstUnlock, .privateKeyUsage, nil))
        #expect(await evaluationError { try await context.evaluateAccessControl(open, operation: .useKeySign, localizedReason: "Sign") } == nil)
        #expect(device.requests.isEmpty)
        let password = try #require(SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleAfterFirstUnlock, .applicationPassword, nil))
        #expect(await evaluationError { try await context.evaluateAccessControl(password, operation: .useItem, localizedReason: "Use") }
                == .authenticationFailed)
        #expect(context.setCredential(Data("pass".utf8), type: .applicationPassword))
        #expect(await evaluationError { try await context.evaluateAccessControl(password, operation: .useItem, localizedReason: "Use") } == nil)
    }

    @Test func accessControlOperationsKeepIOSValues() {
        let pairs: [(LAAccessControlOperation, Int32)] = [
            (.createItem, kLAAccessControlOperationCreateItem), (.useItem, kLAAccessControlOperationUseItem),
            (.createKey, kLAAccessControlOperationCreateKey), (.useKeySign, kLAAccessControlOperationUseKeySign),
            (.useKeyDecrypt, kLAAccessControlOperationUseKeyDecrypt), (.useKeyKeyExchange, kLAAccessControlOperationUseKeyKeyExchange),
        ]
        for (operation, value) in pairs { #expect(operation.rawValue == Int(value)) }
    }
}
