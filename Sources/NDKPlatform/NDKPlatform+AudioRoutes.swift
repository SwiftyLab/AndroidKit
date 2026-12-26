#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import UIKitPlatform
import AndroidJNIServices

/// AVAudioSession's routes, through JNI and AndroidKit's AudioRouteBridge, while the platform has its Java services.
extension NDKPlatform: AudioRouteProviding {
    public var audioRoutes: (any AudioRouteService)? {
        guard services != nil, let activity else { return nil }
        return JNIAudioRoutes.forActivity(activity)
    }
}
#endif
