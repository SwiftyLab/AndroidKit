#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import UIKitPlatform
import AndroidJNIServices

/// The share sheet, through JNI, while the platform has its Java services (`servicesFactory` not nil).
extension NDKPlatform: SharingServiceProviding {
    public var sharing: (any SharingService)? {
        guard services != nil, let activity else { return nil }
        return JNISharing.forActivity(activity)
    }
}
#endif
