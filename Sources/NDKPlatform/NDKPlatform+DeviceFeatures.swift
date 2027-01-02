#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform
import AndroidJNIServices

/// Do Not Disturb's state, face detection, the system's password manager, LocalAuthentication's prompt and the
/// advertising ID, through JNI (and AndroidKit's `CredentialsBridge` for passwords, `BiometricBridge` for the prompt
/// and `AdvertisingIdBridge` for the ID), while the platform has its Java services (`servicesFactory` not nil). The
/// services are made once for the process, from any thread.
extension NDKPlatform: DeviceFeatureServicesProviding {
    public var focusStatus: (any FocusStatusService)? {
        guard let activity = javaServicesActivity else { return nil }
        return JNIDeviceFeatures.shared(activity: activity)
    }

    public var faceDetection: (any FaceDetectionService)? {
        guard let activity = javaServicesActivity else { return nil }
        return JNIDeviceFeatures.shared(activity: activity)
    }

    /// The sheet shows over the platform's activity of the moment.
    public var credentials: (any CredentialService)? {
        guard let activity = javaServicesActivity else { return nil }
        return JNICredentials.shared(activity: activity) {
            (Platforms.current as? NDKPlatform)?.activity
        }
    }

    /// AdSupport's and AppTrackingTransparency's advertising ID, from Google Play services.
    public var advertisingId: (any AdvertisingIdService)? {
        guard let activity = javaServicesActivity else { return nil }
        return JNIAdvertisingId.shared(activity: activity)
    }

    /// LocalAuthentication's prompt shows over the platform's activity of the moment.
    public var biometricPrompt: (any BiometricPromptService)? {
        guard let activity = javaServicesActivity else { return nil }
        return JNIBiometricPrompt.shared(activity: activity) {
            (Platforms.current as? NDKPlatform)?.activity
        }
    }

    /// The Play library bridges the APK has; their calls run over the platform's activity of the moment.
    public var playLibraries: (any PlayLibraryService)? {
        guard let activity = javaServicesActivity else { return nil }
        return JNIPlayLibraries.shared(activity: activity) {
            (Platforms.current as? NDKPlatform)?.activity
        }
    }
}
#endif
