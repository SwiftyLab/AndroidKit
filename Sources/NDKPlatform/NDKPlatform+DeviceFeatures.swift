#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform
import AndroidJNIServices

/// Do Not Disturb's state, face detection, the system's password manager and LocalAuthentication's prompt, through
/// JNI (and AndroidKit's `CredentialsBridge` for passwords and `BiometricBridge` for the prompt), while the platform
/// has its Java services (`servicesFactory` not nil). The services are made once for the process, from any thread.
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

    /// LocalAuthentication's prompt shows over the platform's activity of the moment.
    public var biometricPrompt: (any BiometricPromptService)? {
        guard let activity = javaServicesActivity else { return nil }
        return JNIBiometricPrompt.shared(activity: activity) {
            (Platforms.current as? NDKPlatform)?.activity
        }
    }
}
#endif
