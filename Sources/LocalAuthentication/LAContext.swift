// LocalAuthentication: whether the device can authenticate its owner, from Android's KeyguardManager (a screen
// lock is set) and BiometricManager (strong biometrics are enrolled), which Security asks through JNI. The context
// is also what Security's and CryptoKit's key calls take.

@_exported import Foundation
import Combine
import Security

/// What a context authenticates the owner with.
public enum LAPolicy: Int, @unchecked Sendable {
    /// Strong biometrics (Android's `BIOMETRIC_STRONG`: a fingerprint, or a face or iris sensor of that class).
    case deviceOwnerAuthenticationWithBiometrics = 1
    /// Biometrics or the device's PIN, pattern or password.
    case deviceOwnerAuthentication = 2
    @available(Android, unavailable, message: "Not available on Android: there are no companion devices that unlock an Android device")
    case deviceOwnerAuthenticationWithCompanion = 3
    @available(Android, unavailable, message: "Not available on Android: there are no companion devices that unlock an Android device")
    case deviceOwnerAuthenticationWithBiometricsOrCompanion = 4
}

/// The kind of biometric sensor the device has.
public enum LABiometryType: Int, @unchecked Sendable {
    case none = 0
    /// A fingerprint sensor.
    case touchID = 1
    /// A face sensor.
    case faceID = 2
    /// An iris sensor.
    case opticID = 4

    @available(*, deprecated, renamed: "none")
    public static var LABiometryNone: LABiometryType { .none }
}

/// A credential an app can give a context.
public enum LACredentialType: Int, @unchecked Sendable {
    case applicationPassword = 0
    case smartCardPIN = -3
}

/// The domain of LocalAuthentication's errors.
public let LAErrorDomain: String = "com.apple.LocalAuthentication"

/// The longest a successful biometric authentication can be reused for, in seconds.
public let LATouchIDAuthenticationMaximumAllowableReuseDuration: TimeInterval = 300

/// A LocalAuthentication error.
public struct LAError: CustomNSError, Hashable, @unchecked Sendable {
    public enum Code: Int, @unchecked Sendable, Equatable {
        case authenticationFailed = -1
        case userCancel = -2
        case userFallback = -3
        case systemCancel = -4
        case passcodeNotSet = -5
        @available(*, deprecated, renamed: "biometryNotAvailable")
        case touchIDNotAvailable = -6
        @available(*, deprecated, renamed: "biometryNotEnrolled")
        case touchIDNotEnrolled = -7
        @available(*, deprecated, renamed: "biometryLockout")
        case touchIDLockout = -8
        case appCancel = -9
        case invalidContext = -10
        case notInteractive = -1004
        case companionNotAvailable = -11

        public static var biometryNotAvailable: LAError.Code { Code(rawValue: -6)! }
        public static var biometryNotEnrolled: LAError.Code { Code(rawValue: -7)! }
        public static var biometryLockout: LAError.Code { Code(rawValue: -8)! }

        /// Whether `error` is an `LAError` with this code.
        public static func ~= (match: Self, error: any Error) -> Bool {
            (error as? LAError)?.code == match
        }
    }

    public let code: Code
    public let userInfo: [String: Any]

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        self.code = code
        self.userInfo = userInfo
    }

    public static var errorDomain: String { LAErrorDomain }
    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { userInfo }

    public static func == (lhs: LAError, rhs: LAError) -> Bool { lhs.code == rhs.code }
    public func hash(into hasher: inout Hasher) { hasher.combine(code) }

    public static var authenticationFailed: LAError.Code { .authenticationFailed }
    public static var userCancel: LAError.Code { .userCancel }
    public static var userFallback: LAError.Code { .userFallback }
    public static var systemCancel: LAError.Code { .systemCancel }
    public static var passcodeNotSet: LAError.Code { .passcodeNotSet }
    @available(*, deprecated, renamed: "biometryNotAvailable")
    public static var touchIDNotAvailable: LAError.Code { .biometryNotAvailable }
    @available(*, deprecated, renamed: "biometryNotEnrolled")
    public static var touchIDNotEnrolled: LAError.Code { .biometryNotEnrolled }
    @available(*, deprecated, renamed: "biometryLockout")
    public static var touchIDLockout: LAError.Code { .biometryLockout }
    public static var appCancel: LAError.Code { .appCancel }
    public static var invalidContext: LAError.Code { .invalidContext }
    public static var biometryNotAvailable: LAError.Code { .biometryNotAvailable }
    public static var biometryNotEnrolled: LAError.Code { .biometryNotEnrolled }
    public static var biometryLockout: LAError.Code { .biometryLockout }
    public static var notInteractive: LAError.Code { .notInteractive }
    public static var companionNotAvailable: LAError.Code { .companionNotAvailable }
}

/// A context for authenticating the device's owner, and the reasons and titles a prompt would show.
open class LAContext: NSObject, ObservableObject, @unchecked Sendable {
    private let lock = NSLock()
    private var invalidated = false
    private var credentials: [LACredentialType: Data] = [:]
    private var measuredBiometryType: LABiometryType = .none

    /// The publisher `objectWillChange` gives, as for any `ObservableObject` class.
    public typealias ObjectWillChangePublisher = ObservableObjectPublisher

    public override init() {
        super.init()
    }

    /// The title of the fallback button; nil for the default, empty to hide it.
    open var localizedFallbackTitle: String?
    /// The title of the cancel button; nil for the default.
    open var localizedCancelTitle: String?
    /// The reason a prompt shows when an item or key asks for authentication.
    open var localizedReason: String = ""
    /// How long, in seconds, a successful biometric authentication on the device counts for; at most
    /// `LATouchIDAuthenticationMaximumAllowableReuseDuration`.
    open var touchIDAuthenticationAllowableReuseDuration: TimeInterval = 0 {
        didSet {
            touchIDAuthenticationAllowableReuseDuration = min(max(touchIDAuthenticationAllowableReuseDuration, 0),
                                                              LATouchIDAuthenticationMaximumAllowableReuseDuration)
        }
    }
    /// Whether the context may not show anything: calls that would need the user fail with `notInteractive`.
    open var interactionNotAllowed: Bool = false
    @available(*, deprecated, message: "No longer used")
    open var maxBiometryFailures: NSNumber?

    /// The device's biometric sensor, known once `canEvaluatePolicy(_:error:)` has been called (`.none` before, as
    /// on iOS). A fingerprint sensor wins over a face sensor, and a face sensor over an iris sensor.
    open var biometryType: LABiometryType {
        lock.lock()
        defer { lock.unlock() }
        return measuredBiometryType
    }

    /// Whether the policy can be evaluated now: for biometrics, that the device has a screen lock and strong
    /// biometrics enrolled; for owner authentication, that it has a screen lock. When it can't, `error` gets an
    /// `LAError` (`passcodeNotSet`, `biometryNotAvailable`, `biometryNotEnrolled` or `invalidContext`).
    open func canEvaluatePolicy(_ policy: LAPolicy, error: UnsafeMutablePointer<NSError?>?) -> Bool {
        let type = Self.deviceBiometryType()
        lock.lock()
        measuredBiometryType = type
        let isInvalid = invalidated
        lock.unlock()
        let failure: LAError.Code?
        if isInvalid {
            failure = .invalidContext
        } else {
            failure = Self.failure(evaluating: policy)
        }
        guard let failure else { return true }
        error?.pointee = NSError(domain: LAErrorDomain, code: failure.rawValue,
                                 userInfo: [NSLocalizedDescriptionKey: Self.description(of: failure)])
        return false
    }

    /// Ends the context: later evaluations fail with `invalidContext`.
    open func invalidate() {
        lock.lock()
        invalidated = true
        lock.unlock()
    }

    /// Keeps (or with nil, removes) a credential for the context's calls to use. Returns whether it was kept.
    open func setCredential(_ credential: Data?, type: LACredentialType) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !invalidated else { return false }
        credentials[type] = credential
        return true
    }

    /// Whether a credential of the type was set.
    open func isCredentialSet(_ type: LACredentialType) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return credentials[type] != nil
    }

    // MARK: Device state

    /// What stops `policy` now, or nil if nothing does.
    static func failure(evaluating policy: LAPolicy) -> LAError.Code? {
        guard DeviceOwnerAuthentication.isDeviceSecure() == true else { return .passcodeNotSet }
        if policy == .deviceOwnerAuthentication { return nil }
        switch DeviceOwnerAuthentication.canAuthenticate(DeviceOwnerAuthentication.strongBiometrics) {
        case 0?: return nil
        case 11?: return .biometryNotEnrolled  // BIOMETRIC_ERROR_NONE_ENROLLED
        default: return .biometryNotAvailable
        }
    }

    /// The device's biometric sensor, from PackageManager's features.
    static func deviceBiometryType() -> LABiometryType {
        if DeviceOwnerAuthentication.hasSystemFeature("android.hardware.fingerprint") == true { return .touchID }
        if DeviceOwnerAuthentication.hasSystemFeature("android.hardware.biometrics.face") == true { return .faceID }
        if DeviceOwnerAuthentication.hasSystemFeature("android.hardware.biometrics.iris") == true { return .opticID }
        return .none
    }

    static func description(of code: LAError.Code) -> String {
        switch code {
        case .passcodeNotSet: return "Passcode not set."
        case .biometryNotAvailable: return "Biometry is not available."
        case .biometryNotEnrolled: return "No identities are enrolled."
        case .biometryLockout: return "Biometry is locked out."
        case .invalidContext: return "Invalidated context."
        default: return "Authentication failed."
        }
    }
}
