// The system's authentication prompt, for LocalAuthentication: on Android `BiometricPrompt`, `BiometricManager` and
// `KeyguardManager`, which only Java has, so AndroidJNIServices provides it through AndroidKit's BiometricBridge and
// NDKPlatform hands it out as `DeviceFeatureServices.biometricPrompt`.

import Foundation

/// `BiometricManager.Authenticators`' values, which the service's calls take as a bit set.
public enum BiometricAuthenticators {
    /// `BIOMETRIC_STRONG`: class 3 biometrics, the ones the Keystore accepts.
    public static let strong: Int32 = 0x000F
    /// `BIOMETRIC_WEAK`: class 2 biometrics and better.
    public static let weak: Int32 = 0x00FF
    /// `DEVICE_CREDENTIAL`: the screen lock's PIN, pattern or password.
    public static let deviceCredential: Int32 = 0x8000
}

/// The biometric sensors a device has.
public struct BiometricSensors: OptionSet, Sendable, Hashable {
    public let rawValue: Int32
    public init(rawValue: Int32) { self.rawValue = rawValue }

    public static let fingerprint = BiometricSensors(rawValue: 1)
    public static let face = BiometricSensors(rawValue: 2)
    public static let iris = BiometricSensors(rawValue: 4)
}

/// What a prompt shows and accepts.
public struct BiometricPromptRequest: Equatable, Sendable {
    /// The prompt's title.
    public var title: String
    /// The line under it: why the app asks.
    public var subtitle: String
    /// The title of the one button, which ends the prompt with `BiometricPromptOutcome.negativeButton`. Ignored
    /// when `authenticators` include `deviceCredential`, where Android shows no such button.
    public var negativeButtonTitle: String
    /// What the user may authenticate with (`BiometricAuthenticators`).
    public var authenticators: Int32

    public init(title: String, subtitle: String, negativeButtonTitle: String, authenticators: Int32) {
        self.title = title
        self.subtitle = subtitle
        self.negativeButtonTitle = negativeButtonTitle
        self.authenticators = authenticators
    }
}

/// How a prompt ended.
public enum BiometricPromptOutcome: Equatable, Sendable {
    /// The user authenticated: with the screen lock's credential, or with a biometric.
    case succeeded(usedDeviceCredential: Bool)
    /// The user pressed the prompt's button.
    case negativeButton
    /// `BiometricPrompt`'s `BIOMETRIC_ERROR_*` code (`canceled` is 5, `userCanceled` 10, `lockout` 7, …), or -1
    /// when the prompt couldn't be shown.
    case error(code: Int32)
}

/// `BiometricPrompt`'s error codes that the service reports.
public enum BiometricPromptError {
    public static let notShown: Int32 = -1
    public static let hardwareUnavailable: Int32 = 1
    public static let unableToProcess: Int32 = 2
    public static let timeout: Int32 = 3
    public static let noSpace: Int32 = 4
    public static let canceled: Int32 = 5
    public static let lockout: Int32 = 7
    public static let vendor: Int32 = 8
    public static let lockoutPermanent: Int32 = 9
    public static let userCanceled: Int32 = 10
    public static let noBiometrics: Int32 = 11
    public static let hardwareNotPresent: Int32 = 12
    public static let negativeButton: Int32 = 13
    public static let noDeviceCredential: Int32 = 14
    public static let securityUpdateRequired: Int32 = 15
}

/// The system's authentication prompt and what the device can authenticate with. Calls other than `authenticate`
/// block while Android answers; all may come from any thread, and completions are called on any thread.
public protocol BiometricPromptService: AnyObject, Sendable {
    /// Whether the device has a PIN, pattern or password.
    func isDeviceSecure() -> Bool
    /// `BiometricManager.canAuthenticate(authenticators)`: 0 when they can be used, otherwise its
    /// `BIOMETRIC_ERROR_*` code (11 none enrolled, 12 no hardware, 1 hardware unavailable, 15 update required).
    func canAuthenticate(_ authenticators: Int32) -> Int32
    /// The biometric sensors the device has, enrolled or not.
    func sensors() -> BiometricSensors
    /// A value that stays the same while the set of enrolled strong biometrics does; nil with none enrolled.
    func enrollmentState() -> String?
    /// Whether the user authenticated with a strong biometric (unlocking the device, or in a prompt) in the last
    /// `seconds`.
    func authenticatedRecently(within seconds: Int32) -> Bool
    /// Shows the prompt over the app. The returned closure dismisses it, and the completion then gets
    /// `BiometricPromptError.canceled`. The completion is called once.
    func authenticate(_ request: BiometricPromptRequest,
                      completion: @escaping @Sendable (BiometricPromptOutcome) -> Void) -> @Sendable () -> Void
}
