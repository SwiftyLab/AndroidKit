#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import UIKitPlatform
import AndroidJNIServices

/// The mail and SMS composers, the contact picker, the calendar and runtime permissions, through JNI and
/// AndroidKit's Java helpers, while the platform has its Java services (`servicesFactory` not nil).
extension NDKPlatform: SystemAppServicesProviding {
    public var systemApps: (any SystemAppServices)? {
        guard services != nil, let activity else { return nil }
        return JNISystemApps.forActivity(activity)
    }
}
#endif
