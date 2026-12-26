#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import UIKitPlatform
import AndroidJNIServices

/// Media permissions, the photo library and video players, through JNI and AndroidKit's Java helpers, while the
/// platform has its Java services (`servicesFactory` not nil).
extension NDKPlatform: MediaServicesProviding {
    public var mediaServices: (any MediaServices)? {
        guard services != nil, let activity else { return nil }
        return JNIMedia.forActivity(activity)
    }
}
#endif
