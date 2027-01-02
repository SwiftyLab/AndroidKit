#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import UIKitPlatform
import AndroidJNIServices

/// The browser's in-app tab (SafariServices), through JNI, while the platform has its Java services.
extension NDKPlatform: BrowserServicesProviding {
    public var browser: (any BrowserService)? {
        guard services != nil, let activity else { return nil }
        return JNIBrowser.forActivity(activity)
    }
}
#endif
