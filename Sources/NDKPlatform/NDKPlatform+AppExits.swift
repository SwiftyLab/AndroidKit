#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import UIKitPlatform
import AndroidJNIServices

/// Why the app's earlier processes ended, through JNI, while the platform has its Java services.
extension NDKPlatform: AppExitServicesProviding {
    public var appExits: (any AppExitService)? {
        guard services != nil, let activity else { return nil }
        return JNIAppExits.forActivity(activity)
    }
}
#endif
