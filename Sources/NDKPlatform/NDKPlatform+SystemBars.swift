#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import UIKitPlatform
import AndroidJNIServices

/// The status and navigation bars, gesture exclusion and the input click, through JNI, while the platform
/// has its Java services.
extension NDKPlatform: SystemBarsServiceProviding {
    public var systemBars: (any SystemBarsService)? {
        guard services != nil, let activity else { return nil }
        return JNISystemBars.forActivity(activity)
    }
}
#endif
