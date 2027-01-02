#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import UIKitPlatform
import AndroidJNIServices

/// The contacts provider, through JNI and AndroidKit's Java helper, while the platform has its Java services
/// (`servicesFactory` not nil).
extension NDKPlatform: ContactsProviderProviding {
    public var contactsProvider: (any ContactsProviderServices)? {
        guard services != nil, let activity else { return nil }
        return JNIContacts.forActivity(activity)
    }
}
#endif
