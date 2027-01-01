// Smaller services other frameworks use: whether Do Not Disturb is on (Intents' `INFocusStatusCenter`), the
// system's password manager (Security's shared web credentials) and face detection (Core Image's `CIDetector`).
// LocalAuthentication's prompt is in BiometricPromptService.swift, the advertising ID in AdvertisingIdServices.swift,
// and the Play library bridges in PlayLibraryServices.swift.
// Android has them only in Java (`NotificationManager`, `CredentialManager`, `android.media.FaceDetector`), so
// AndroidJNIServices provides them through JNI and NDKPlatform adopts `DeviceFeatureServicesProviding`.

import Foundation

/// Whether the user has Do Not Disturb (or a mode that silences notifications) on: on Android
/// `NotificationManager.getCurrentInterruptionFilter()`. Any thread.
public protocol FocusStatusService: AnyObject, Sendable {
    /// True while notifications are held back, false while they aren't; nil when the system doesn't say.
    func isFocused() -> Bool?
}

/// A saved password and the account it's for.
public struct PasswordCredential: Equatable, Sendable {
    public var account: String
    public var password: String

    public init(account: String, password: String) {
        self.account = account
        self.password = password
    }
}

/// Why the password manager didn't save or return a password.
public enum CredentialServiceError: Error, Equatable, Sendable {
    /// The device has no password manager the app can use (Android before 14, or no provider set up).
    case unavailable
    /// The user dismissed the system's sheet.
    case canceled
    /// There's no saved password for the app.
    case noCredential
    /// Another failure, with the system's description.
    case failed(String)
}

/// The system's password manager: on Android 14 and later `CredentialManager`'s password credentials, which show
/// the system's sheet over the app. The completions are called on any thread.
public protocol CredentialService: AnyObject, Sendable {
    /// Asks the user to save `credential`.
    func savePassword(_ credential: PasswordCredential, completion: @escaping @Sendable (Result<Void, CredentialServiceError>) -> Void)
    /// Asks the user to pick one of the app's saved passwords.
    func requestPassword(completion: @escaping @Sendable (Result<PasswordCredential, CredentialServiceError>) -> Void)
}

/// A face found in an image, in pixels with the origin at the top left.
public struct DetectedFace: Equatable, Sendable {
    /// The point between the eyes.
    public var midpointX: Double
    public var midpointY: Double
    /// The distance between the eyes' centers.
    public var eyesDistance: Double
    /// How sure the detector is, 0 to 1.
    public var confidence: Double

    public init(midpointX: Double, midpointY: Double, eyesDistance: Double, confidence: Double) {
        self.midpointX = midpointX
        self.midpointY = midpointY
        self.eyesDistance = eyesDistance
        self.confidence = confidence
    }
}

/// Finds upright faces in an image: on Android `android.media.FaceDetector`. Blocking; any thread.
public protocol FaceDetectionService: AnyObject, Sendable {
    /// The faces in an image of `width`×`height` pixels given as 0xAARRGGBB, row by row from the top; at most
    /// `maximumCount`.
    func detectFaces(argb: [UInt32], width: Int, height: Int, maximumCount: Int) -> [DetectedFace]
}

/// A platform with these services. `NDKPlatform` adopts it.
public protocol DeviceFeatureServicesProviding: AnyObject {
    var focusStatus: (any FocusStatusService)? { get }
    var credentials: (any CredentialService)? { get }
    var faceDetection: (any FaceDetectionService)? { get }
    var biometricPrompt: (any BiometricPromptService)? { get }
    /// Google's Play and Firebase libraries, through AndroidKit's bridges to them.
    var playLibraries: (any PlayLibraryService)? { get }
    var advertisingId: (any AdvertisingIdService)? { get }
}

extension DeviceFeatureServicesProviding {
    public var focusStatus: (any FocusStatusService)? { nil }
    public var credentials: (any CredentialService)? { nil }
    public var faceDetection: (any FaceDetectionService)? { nil }
    public var biometricPrompt: (any BiometricPromptService)? { nil }
    public var playLibraries: (any PlayLibraryService)? { nil }
    public var advertisingId: (any AdvertisingIdService)? { nil }
}

/// Where Intents, Security, Core Image, LocalAuthentication, AdSupport and AppTrackingTransparency find these services: the overrides (tests), else `Platforms.current` when
/// it adopts `DeviceFeatureServicesProviding`.
public enum DeviceFeatureServices {
    public static var focusStatusOverride: (any FocusStatusService)? {
        get { lock.withLock { focusStorage } }
        set { lock.withLock { focusStorage = newValue } }
    }

    public static var credentialsOverride: (any CredentialService)? {
        get { lock.withLock { credentialStorage } }
        set { lock.withLock { credentialStorage = newValue } }
    }

    public static var faceDetectionOverride: (any FaceDetectionService)? {
        get { lock.withLock { faceStorage } }
        set { lock.withLock { faceStorage = newValue } }
    }

    public static var biometricPromptOverride: (any BiometricPromptService)? {
        get { lock.withLock { biometricStorage } }
        set { lock.withLock { biometricStorage = newValue } }
    }

    public static var advertisingIdOverride: (any AdvertisingIdService)? {
        get { lock.withLock { advertisingStorage } }
        set { lock.withLock { advertisingStorage = newValue } }
    }

    public static var focusStatus: (any FocusStatusService)? {
        focusStatusOverride ?? (Platforms.current as? any DeviceFeatureServicesProviding)?.focusStatus
    }

    public static var credentials: (any CredentialService)? {
        credentialsOverride ?? (Platforms.current as? any DeviceFeatureServicesProviding)?.credentials
    }

    public static var faceDetection: (any FaceDetectionService)? {
        faceDetectionOverride ?? (Platforms.current as? any DeviceFeatureServicesProviding)?.faceDetection
    }

    /// LocalAuthentication's prompt (`BiometricPrompt`).
    public static var biometricPrompt: (any BiometricPromptService)? {
        biometricPromptOverride ?? (Platforms.current as? any DeviceFeatureServicesProviding)?.biometricPrompt
    }

    /// AdSupport's and AppTrackingTransparency's advertising ID (Google Play services).
    public static var advertisingId: (any AdvertisingIdService)? {
        advertisingIdOverride ?? (Platforms.current as? any DeviceFeatureServicesProviding)?.advertisingId
    }

    nonisolated(unsafe) private static var focusStorage: (any FocusStatusService)?
    nonisolated(unsafe) private static var credentialStorage: (any CredentialService)?
    nonisolated(unsafe) private static var faceStorage: (any FaceDetectionService)?
    nonisolated(unsafe) private static var biometricStorage: (any BiometricPromptService)?
    nonisolated(unsafe) private static var advertisingStorage: (any AdvertisingIdService)?
    private static let lock = NSLock()
}
