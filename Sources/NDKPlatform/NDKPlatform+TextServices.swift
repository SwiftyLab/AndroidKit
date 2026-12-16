#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import UIKitPlatform
import AndroidJNIServices

/// The spell checker and the input method's languages, through JNI, while the platform has its Java services.
extension NDKPlatform: TextServicesProviding {
    public var textServices: (any TextServicesService)? {
        guard services != nil, let activity else { return nil }
        return JNITextServices.forActivity(activity)
    }
}
#endif
