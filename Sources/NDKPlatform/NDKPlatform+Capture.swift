#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import UIKitPlatform
import AndroidJNIServices

/// The cameras, through JNI and AndroidKit's `CaptureBridge` Java helper, while the platform has its Java services
/// (`servicesFactory` not nil).
extension NDKPlatform: CaptureServicesProviding {
    public var captureServices: (any CaptureServices)? {
        guard services != nil, let activity else { return nil }
        return JNICapture.forActivity(activity)
    }
}
#endif
