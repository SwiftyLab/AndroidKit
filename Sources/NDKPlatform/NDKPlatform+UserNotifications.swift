#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import UIKitPlatform
import AndroidJNIServices

/// The UserNotifications module's notifications, through JNI and AndroidKit's UserNotificationBridge, while the
/// platform has its Java services.
extension NDKPlatform: UserNotificationServicesProviding {
    public var userNotifications: (any UserNotificationService)? {
        guard services != nil, let activity else { return nil }
        return JNIUserNotifications.forActivity(activity)
    }
}
#endif
