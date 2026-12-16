#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import UIKitPlatform
import AndroidJNIServices

/// The status bar's content color, through JNI, while the platform has its Java services.
extension NDKPlatform: StatusBarServiceProviding {
    public var statusBar: (any StatusBarService)? {
        guard services != nil, let activity else { return nil }
        return JNIStatusBar.forActivity(activity)
    }
}
#endif
