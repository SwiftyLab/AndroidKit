// LocalAuthentication: whether the device can authenticate its owner, and the system's prompt that asks them to,
// on Android's BiometricPrompt, BiometricManager and KeyguardManager (see Authentication.swift). The context is also
// what Security's and CryptoKit's key calls take.

@_exported import Foundation
import Combine
import Security
import UIKitPlatform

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

/// What an access control is evaluated for.
public enum LAAccessControlOperation: Int, Sendable, Equatable, Hashable {
    case createItem = 0
    case useItem = 1
    case createKey = 2
    case useKeySign = 3
    case useKeyDecrypt = 4
    case useKeyKeyExchange = 5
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

/// A context for authenticating the device's owner, and the reasons and titles its prompt shows.
///
/// The prompt is Android's `BiometricPrompt`, over the app. Replies come on a queue of the context's own, not the
/// main queue, as on iOS. A successful evaluation is remembered until `invalidate()`: evaluating again with what it
/// satisfied succeeds without asking.
open class LAContext: NSObject, ObservableObject, @unchecked Sendable {
    private let lock = NSLock()
    private let authenticator: LAAuthenticator
    private let replyQueue = DispatchQueue(label: "LocalAuthentication.LAContext.reply")
    private var invalidated = false
    private var credentials: [LACredentialType: Data] = [:]
    private var measuredBiometryType: LABiometryType = .none
    private var measuredDomainState: Data?
    /// What the user has authenticated with in this context: whether they used the screen lock, per mode.
    private var satisfied: [(mode: LAAuthenticationMode, usedDeviceCredential: Bool)] = []
    private var prompts: [Int: @Sendable () -> Void] = [:]
    private var nextPrompt = 0

    /// The publisher `objectWillChange` gives, as for any `ObservableObject` class.
    public typealias ObjectWillChangePublisher = ObservableObjectPublisher

    public override init() {
        authenticator = .system
        super.init()
    }

    /// A context on another service and history (tests).
    init(authenticator: LAAuthenticator) {
        self.authenticator = authenticator
        super.init()
    }

    /// The title of the fallback button of the biometrics-only prompt: nil for the default ("Enter Password"),
    /// empty for none. Pressing it ends the evaluation with `.userFallback`.
    open var localizedFallbackTitle: String?
    /// The title of the cancel button; nil for the default. Android shows it only when there's no fallback button
    /// and the screen lock isn't accepted.
    open var localizedCancelTitle: String?
    /// The reason a prompt shows when an item or key asks for authentication.
    open var localizedReason: String = ""
    /// For how long, in seconds, unlocking the device with a biometric counts for an evaluation; at most
    /// `LATouchIDAuthenticationMaximumAllowableReuseDuration`, and 0 (the default) for never. On Android any strong
    /// biometric authentication counts, as the Keystore tells them apart no further.
    open var touchIDAuthenticationAllowableReuseDuration: TimeInterval = 0 {
        didSet {
            touchIDAuthenticationAllowableReuseDuration = min(max(touchIDAuthenticationAllowableReuseDuration, 0),
                                                              LATouchIDAuthenticationMaximumAllowableReuseDuration)
        }
    }
    /// Whether the context may not show anything: evaluations that would need the prompt fail with
    /// `notInteractive`.
    open var interactionNotAllowed: Bool = false
    @available(*, deprecated, message: "No longer used")
    open var maxBiometryFailures: NSNumber?

    /// The device's biometric sensor, known once `canEvaluatePolicy(_:error:)` has been called (`.none` before, as
    /// on iOS): a fingerprint sensor is `.touchID`, a face sensor `.faceID` and an iris sensor `.opticID`. With more
    /// than one, the first of those.
    open var biometryType: LABiometryType {
        lock.withLock { measuredBiometryType }
    }

    /// A value that changes when the set of enrolled biometrics does, known once the biometrics policy has been
    /// checked or evaluated; nil before, and with no biometrics enrolled.
    @available(*, deprecated, message: "Use domainState")
    open var evaluatedPolicyDomainState: Data? {
        lock.withLock { measuredDomainState }
    }

    /// The state of the device's authentication mechanisms now.
    open var domainState: LADomainState {
        let type = authenticator.biometryType()
        return LADomainState(biometryType: type, biometryHash: type == .none ? nil : authenticator.enrollmentHash())
    }

    /// Whether the policy can be evaluated now: for biometrics, that the device has a screen lock and strong
    /// biometrics enrolled, and that they aren't locked out; for owner authentication, that it has a screen lock.
    /// When it can't, `error` gets an `LAError`. The companion policies are unavailable.
    open func canEvaluatePolicy(_ policy: LAPolicy, error: UnsafeMutablePointer<NSError?>?) -> Bool {
        let mode = Self.mode(of: policy)
        let type = authenticator.biometryType()
        let hash = mode == .biometrics ? authenticator.enrollmentHash() : nil
        let isInvalid = lock.withLock {
            measuredBiometryType = type
            if mode == .biometrics { measuredDomainState = hash }
            return invalidated
        }
        let failure: LAError.Code? = isInvalid ? .invalidContext : (mode.map(authenticator.failure) ?? .companionNotAvailable)
        guard let failure else { return true }
        error?.pointee = LAAuthenticator.error(failure) as NSError
        return false
    }

    /// Asks the user to authenticate for `policy`, showing `localizedReason` under the app's name. `reply` is called
    /// once, on a queue of the context's own, with whether they did and the `LAError` if not: `.userCancel`,
    /// `.userFallback` (the biometrics-only prompt's fallback button), `.systemCancel`, `.appCancel` (after
    /// `invalidate()`), `.biometryLockout`, `.notInteractive`, or what `canEvaluatePolicy` would say.
    open func evaluatePolicy(_ policy: LAPolicy, localizedReason: String,
                             reply: @escaping @Sendable (Bool, (any Error)?) -> Void) {
        guard let mode = Self.mode(of: policy) else {
            return replyQueue.async { reply(false, LAAuthenticator.error(.companionNotAvailable)) }
        }
        evaluate(mode, reason: localizedReason, measuringDomainState: mode == .biometrics) { [replyQueue] result in
            replyQueue.async {
                switch result {
                case .success: reply(true, nil)
                case .failure(let error): reply(false, error)
                }
            }
        }
    }

    /// Asks the user to authenticate for `policy`; returns true, or throws the `LAError`.
    @discardableResult
    open func evaluatePolicy(_ policy: LAPolicy, localizedReason: String) async throws -> Bool {
        try await withCheckedThrowingContinuation { continuation in
            evaluatePolicy(policy, localizedReason: localizedReason) { success, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume(returning: success) }
            }
        }
    }

    /// Asks the user to authenticate for what an access control needs: a strong biometric for `.biometryAny` and
    /// `.biometryCurrentSet`, the screen lock for `.devicePasscode`, either for `.userPresence` (or biometry `.or`
    /// the passcode). An application password is satisfied by `setCredential(_:type:)`. An access control that needs
    /// nothing succeeds at once. A success also unlocks Keystore keys made with the access control for a few
    /// seconds (see Security's `KeystoreUserAuthentication`).
    open func evaluateAccessControl(_ accessControl: SecAccessControl, operation: LAAccessControlOperation,
                                    localizedReason: String, reply: @escaping @Sendable (Bool, (any Error)?) -> Void) {
        let flags = accessControl.createFlags
        let respond: @Sendable (Result<Void, LAError>) -> Void = { [replyQueue] result in
            replyQueue.async {
                switch result {
                case .success: reply(true, nil)
                case .failure(let error): reply(false, error)
                }
            }
        }
        if flags.contains(.applicationPassword) && !isCredentialSet(.applicationPassword) {
            return respond(.failure(LAAuthenticator.error(interactionNotAllowed ? .notInteractive : .authenticationFailed)))
        }
        guard let mode = accessControl.authenticationMode else {
            // `.companion`, which is unavailable on Android.
            if flags.rawValue & (1 << 5) != 0 { return respond(.failure(LAAuthenticator.error(.companionNotAvailable))) }
            if lock.withLock({ invalidated }) { return respond(.failure(LAAuthenticator.error(.invalidContext))) }
            return respond(.success(()))
        }
        evaluate(mode, reason: localizedReason, measuringDomainState: false, completion: respond)
    }

    /// Asks the user to authenticate for what an access control needs; returns true, or throws the `LAError`.
    @discardableResult
    open func evaluateAccessControl(_ accessControl: SecAccessControl, operation: LAAccessControlOperation,
                                    localizedReason: String) async throws -> Bool {
        try await withCheckedThrowingContinuation { continuation in
            evaluateAccessControl(accessControl, operation: operation, localizedReason: localizedReason) { success, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume(returning: success) }
            }
        }
    }

    /// Ends the context: a prompt it shows is dismissed and its evaluation ends with `appCancel`, and later
    /// evaluations fail with `invalidContext`.
    open func invalidate() {
        let cancels = lock.withLock { () -> [@Sendable () -> Void] in
            invalidated = true
            satisfied.removeAll()
            defer { prompts.removeAll() }
            return Array(prompts.values)
        }
        cancels.forEach { $0() }
    }

    /// Keeps (or with nil, removes) a credential for the context's calls to use. Returns whether it was kept.
    open func setCredential(_ credential: Data?, type: LACredentialType) -> Bool {
        lock.withLock {
            guard !invalidated else { return false }
            credentials[type] = credential
            return true
        }
    }

    /// Whether a credential of the type was set.
    open func isCredentialSet(_ type: LACredentialType) -> Bool {
        lock.withLock { credentials[type] != nil }
    }

    // MARK: Evaluating

    static func mode(of policy: LAPolicy) -> LAAuthenticationMode? {
        switch policy.rawValue {
        case LAPolicy.deviceOwnerAuthenticationWithBiometrics.rawValue: .biometrics
        case LAPolicy.deviceOwnerAuthentication.rawValue: .biometricsOrPasscode
        default: nil
        }
    }

    /// Evaluates `mode`: what the context already satisfied, or a recent biometric within the reuse duration, or
    /// the prompt. The completion is called once, on any thread.
    func evaluate(_ mode: LAAuthenticationMode, reason: String, measuringDomainState: Bool,
                  completion: @escaping @Sendable (Result<Void, LAError>) -> Void) {
        let type = authenticator.biometryType()
        let hash = measuringDomainState ? authenticator.enrollmentHash() : nil
        let (isInvalid, alreadySatisfied) = lock.withLock { () -> (Bool, Bool) in
            measuredBiometryType = type
            if measuringDomainState { measuredDomainState = hash }
            return (invalidated, satisfied.contains { $0.mode.satisfies(mode, usedDeviceCredential: $0.usedDeviceCredential) })
        }
        if isInvalid { return completion(.failure(LAAuthenticator.error(.invalidContext))) }
        if alreadySatisfied { return completion(.success(())) }
        if let failure = authenticator.failure(mode) { return completion(.failure(LAAuthenticator.error(failure))) }
        if mode != .passcode && authenticator.biometricUnlock(within: touchIDAuthenticationAllowableReuseDuration) {
            remember(mode, usedDeviceCredential: false)
            return completion(.success(()))
        }
        if interactionNotAllowed { return completion(.failure(LAAuthenticator.error(.notInteractive))) }

        let id = lock.withLock { () -> Int in
            nextPrompt += 1
            return nextPrompt
        }
        let cancelledByApp: @Sendable () -> Bool = { [weak self] in self?.lock.withLock { self?.invalidated ?? true } ?? true }
        let cancel = authenticator.prompt(mode, reason: reason, fallbackTitle: localizedFallbackTitle, cancelTitle: localizedCancelTitle,
                                          cancelledByApp: cancelledByApp) { [weak self] result in
            self?.lock.withLock { _ = self?.prompts.removeValue(forKey: id) }
            switch result {
            case .success(let usedDeviceCredential):
                self?.remember(mode, usedDeviceCredential: usedDeviceCredential)
                completion(.success(()))
            case .failure(let error):
                completion(.failure(error))
            }
        }
        guard let cancel else { return completion(.failure(LAAuthenticator.error(.notInteractive))) }
        // The prompt may already have ended; only one still showing is kept for `invalidate()`.
        let cancelNow = lock.withLock { () -> Bool in
            if invalidated { return true }
            prompts[id] = cancel
            return false
        }
        if cancelNow { cancel() }
    }

    private func remember(_ mode: LAAuthenticationMode, usedDeviceCredential: Bool) {
        lock.withLock { satisfied.append((mode, usedDeviceCredential)) }
    }

    /// Evaluates synchronously, for the key calls that need the user (CryptoKit's Secure Enclave keys): blocks the
    /// calling thread, which mustn't be the main thread, until the prompt ends. Returns whether the user
    /// authenticated.
    package func evaluateAndWait(_ policy: LAPolicy, localizedReason: String, operation: LAAccessControlOperation) -> Bool {
        guard let mode = Self.mode(of: policy), !Thread.isMainThread else { return false }
        let done = DispatchSemaphore(value: 0)
        let outcome = LockedFlag()
        evaluate(mode, reason: localizedReason, measuringDomainState: false) { result in
            if case .success = result { outcome.set() }
            done.signal()
        }
        done.wait()
        return outcome.value
    }
}

/// A flag set from another thread.
private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false
    var value: Bool { lock.withLock { flag } }
    func set() { lock.withLock { flag = true } }
}
