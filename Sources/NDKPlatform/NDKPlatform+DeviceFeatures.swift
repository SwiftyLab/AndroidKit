#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform
import AndroidJNIServices

/// Do Not Disturb's state, face detection and the system's password manager, through JNI (and AndroidKit's
/// `CredentialsBridge` for passwords), while the platform has its Java services (`servicesFactory` not nil). The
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
}
#endif
