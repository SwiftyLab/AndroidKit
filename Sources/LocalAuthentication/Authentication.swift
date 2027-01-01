// What LAContext, LARight and the access control calls share: which authenticators a request accepts, whether the
// device can do it now, and the prompt, on UIKitPlatform's `BiometricPromptService` (Android's BiometricPrompt,
// BiometricManager and KeyguardManager through AndroidKit's BiometricBridge). Without the service (no Java in the
// APK, or off Android) the checks fall back to Security's JNI queries and nothing can be shown.

import Crypto
import Foundation
import Security
import UIKitPlatform

/// What a request lets the user authenticate with.
enum LAAuthenticationMode: Hashable, Sendable {
    /// A strong biometric only (`LAPolicy.deviceOwnerAuthenticationWithBiometrics`, `.biometryAny`).
    case biometrics
    /// A strong biometric or the screen lock (`LAPolicy.deviceOwnerAuthentication`, `.userPresence`).
    case biometricsOrPasscode
    /// The screen lock only (`.devicePasscode`).
    case passcode

    var authenticators: Int32 {
        switch self {
        case .biometrics: BiometricAuthenticators.strong
        case .biometricsOrPasscode: BiometricAuthenticators.strong | BiometricAuthenticators.deviceCredential
        case .passcode: BiometricAuthenticators.deviceCredential
        }
    }

    /// Whether a success of this mode, with a biometric or not, also satisfies `other`.
    func satisfies(_ other: LAAuthenticationMode, usedDeviceCredential: Bool) -> Bool {
        switch other {
        case .biometricsOrPasscode: true
        case .biometrics: !usedDeviceCredential
        case .passcode: usedDeviceCredential
        }
    }
}

/// When biometrics were locked out, which `BiometricManager` doesn't say: from the prompts' errors. One for the
/// process; tests make their own.
final class LAAuthenticationHistory: @unchecked Sendable {
    static let shared = LAAuthenticationHistory()

    /// How long Android locks biometrics out after too many failed attempts.
    static let temporaryLockout: TimeInterval = 30

    private let lock = NSLock()
    private let now: @Sendable () -> Date
    private var lockedOutUntil: Date?

    init(now: @escaping @Sendable () -> Date = { Date() }) {
        self.now = now
    }

    /// Whether a prompt ended with a lockout that still holds: Android's temporary one lasts 30 seconds, and the
    /// permanent one until the user authenticates with the screen lock.
    var isLockedOut: Bool {
        lock.withLock {
            guard let until = lockedOutUntil else { return false }
            return now() < until
        }
    }

    func recordLockout(permanent: Bool) {
        lock.withLock {
            lockedOutUntil = permanent ? .distantFuture : now().addingTimeInterval(Self.temporaryLockout)
        }
    }

    /// Any success ends a lockout: a biometric works again, or the screen lock lifted a permanent lockout.
    func recordSuccess() {
        lock.withLock { lockedOutUntil = nil }
    }
}

/// The checks and the prompt, on a service (or, without one, Security's queries).
struct LAAuthenticator: Sendable {
    let service: @Sendable () -> (any BiometricPromptService)?
    let history: LAAuthenticationHistory

    static let system = LAAuthenticator(service: { DeviceFeatureServices.biometricPrompt }, history: .shared)

    // MARK: What the device can do

    /// The device's biometric sensor: a fingerprint sensor is Touch ID, a face sensor Face ID and an iris sensor
    /// Optic ID; with more than one, the first of those.
    func biometryType() -> LABiometryType {
        guard let service = service() else { return Self.fallbackBiometryType() }
        return Self.biometryType(of: service.sensors())
    }

    static func biometryType(of sensors: BiometricSensors) -> LABiometryType {
        if sensors.contains(.fingerprint) { return .touchID }
        if sensors.contains(.face) { return .faceID }
        if sensors.contains(.iris) { return .opticID }
        return .none
    }

    /// What stops `mode` now, or nil if nothing does.
    func failure(_ mode: LAAuthenticationMode) -> LAError.Code? {
        guard let service = service() else { return Self.fallbackFailure(mode) }
        if mode != .passcode {
            let biometrics = service.canAuthenticate(BiometricAuthenticators.strong)
            if mode == .biometrics, biometrics == BiometricPromptError.hardwareNotPresent { return .biometryNotAvailable }
            guard service.isDeviceSecure() else { return .passcodeNotSet }
            guard mode == .biometrics else { return nil }
            switch biometrics {
            case 0: return history.isLockedOut ? .biometryLockout : nil
            case BiometricPromptError.noBiometrics: return .biometryNotEnrolled
            default: return .biometryNotAvailable
            }
        }
        return service.isDeviceSecure() ? nil : .passcodeNotSet
    }

    /// Whether the device was unlocked with a strong biometric (or one was used in a prompt) in the last
    /// `duration` seconds, rounded up to whole seconds.
    func biometricUnlock(within duration: TimeInterval) -> Bool {
        guard duration > 0, let service = service() else { return false }
        return service.authenticatedRecently(within: Int32(duration.rounded(.up)))
    }

    /// A SHA-256 digest of the set of enrolled strong biometrics, or nil with none (or no service).
    func enrollmentHash() -> Data? {
        guard let state = service()?.enrollmentState() else { return nil }
        return Data(SHA256.hash(data: Data(state.utf8)))
    }

    // MARK: The prompt

    /// What a prompt's button means.
    enum Button {
        case fallback, cancel
    }

    /// Shows the prompt for `mode`. The completion gets whether the user used the screen lock, or the error; it's
    /// called once, on any thread. `cancelled` tells it whether the app ended the prompt. Returns what dismisses
    /// the prompt, or nil when there's nothing to show it with.
    func prompt(_ mode: LAAuthenticationMode, reason: String, fallbackTitle: String?, cancelTitle: String?,
                cancelledByApp: @escaping @Sendable () -> Bool,
                completion: @escaping @Sendable (Result<Bool, LAError>) -> Void) -> (@Sendable () -> Void)? {
        guard let service = service() else { return nil }
        let (title, button) = Self.negativeButton(mode, fallbackTitle: fallbackTitle, cancelTitle: cancelTitle)
        let request = BiometricPromptRequest(title: "", subtitle: reason, negativeButtonTitle: title, authenticators: mode.authenticators)
        let history = history
        return service.authenticate(request) { outcome in
            switch outcome {
            case .succeeded(let usedDeviceCredential):
                history.recordSuccess()
                completion(.success(usedDeviceCredential))
            case .negativeButton:
                completion(.failure(Self.error(button == .fallback ? .userFallback : .userCancel)))
            case .error(let code):
                if code == BiometricPromptError.lockout { history.recordLockout(permanent: false) }
                if code == BiometricPromptError.lockoutPermanent { history.recordLockout(permanent: true) }
                let mapped: LAError.Code = cancelledByApp() ? .appCancel : Self.code(forPromptError: code)
                completion(.failure(Self.error(mapped)))
            }
        }
    }

    /// The prompt's one button for the biometrics-only mode: the fallback title (iOS's default when nil), which
    /// means `.userFallback`, or with an empty fallback title the cancel title, which means `.userCancel`. Android
    /// shows no button when the screen lock is accepted.
    static func negativeButton(_ mode: LAAuthenticationMode, fallbackTitle: String?, cancelTitle: String?) -> (String, Button) {
        let cancel = cancelTitle.flatMap { $0.isEmpty ? nil : $0 } ?? "Cancel"
        guard mode == .biometrics else { return (cancel, .cancel) }
        if let fallbackTitle, fallbackTitle.isEmpty { return (cancel, .cancel) }
        return (fallbackTitle ?? "Enter Password", .fallback)
    }

    /// The `LAError` code for one of `BiometricPrompt`'s `BIOMETRIC_ERROR_*` codes.
    static func code(forPromptError code: Int32) -> LAError.Code {
        switch code {
        case BiometricPromptError.userCanceled: .userCancel
        case BiometricPromptError.canceled, BiometricPromptError.timeout: .systemCancel
        case BiometricPromptError.lockout, BiometricPromptError.lockoutPermanent: .biometryLockout
        case BiometricPromptError.noBiometrics: .biometryNotEnrolled
        case BiometricPromptError.hardwareUnavailable, BiometricPromptError.hardwareNotPresent,
             BiometricPromptError.securityUpdateRequired: .biometryNotAvailable
        case BiometricPromptError.noDeviceCredential: .passcodeNotSet
        case BiometricPromptError.negativeButton: .userCancel
        case BiometricPromptError.notShown: .notInteractive
        default: .authenticationFailed
        }
    }

    static func error(_ code: LAError.Code) -> LAError {
        LAError(code, userInfo: [NSLocalizedDescriptionKey: description(of: code)])
    }

    static func description(of code: LAError.Code) -> String {
        switch code {
        case .passcodeNotSet: "Passcode not set."
        case .biometryNotAvailable: "Biometry is not available."
        case .biometryNotEnrolled: "No identities are enrolled."
        case .biometryLockout: "Biometry is locked out."
        case .invalidContext: "Invalidated context."
        case .userCancel: "Canceled by user."
        case .userFallback: "Fallback authentication mechanism selected."
        case .systemCancel: "Canceled by the system."
        case .appCancel: "Canceled by the app."
        case .notInteractive: "The user interface can't be shown."
        case .companionNotAvailable: "No companion device is available."
        default: "Authentication failed."
        }
    }

    // MARK: Without the service

    private static func fallbackFailure(_ mode: LAAuthenticationMode) -> LAError.Code? {
        guard DeviceOwnerAuthentication.isDeviceSecure() == true else { return .passcodeNotSet }
        guard mode == .biometrics else { return nil }
        switch DeviceOwnerAuthentication.canAuthenticate(DeviceOwnerAuthentication.strongBiometrics) {
        case 0?: return nil
        case 11?: return .biometryNotEnrolled  // BIOMETRIC_ERROR_NONE_ENROLLED
        default: return .biometryNotAvailable
        }
    }

    private static func fallbackBiometryType() -> LABiometryType {
        if DeviceOwnerAuthentication.hasSystemFeature("android.hardware.fingerprint") == true { return .touchID }
        if DeviceOwnerAuthentication.hasSystemFeature("android.hardware.biometrics.face") == true { return .faceID }
        if DeviceOwnerAuthentication.hasSystemFeature("android.hardware.biometrics.iris") == true { return .opticID }
        return .none
    }
}

extension SecAccessControl {
    /// What evaluating the access control asks the user for, or nil when it asks for nothing the device's prompt
    /// shows (no flags that need the user, or only an application password).
    var authenticationMode: LAAuthenticationMode? {
        let flags = createFlags
        let biometry = flags.contains(.biometryAny) || flags.contains(.biometryCurrentSet)
        let passcode = flags.contains(.devicePasscode)
        if flags.contains(.userPresence) || (biometry && passcode) { return .biometricsOrPasscode }
        if biometry { return .biometrics }
        if passcode { return .passcode }
        return nil
    }
}
