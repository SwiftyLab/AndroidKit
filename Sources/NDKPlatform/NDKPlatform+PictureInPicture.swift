#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import UIKitPlatform
import AndroidJNIServices

/// AVKit's Picture in Picture, through JNI and AndroidKit's PictureInPictureBridge, while the platform has its Java
/// services.
extension NDKPlatform: PictureInPictureProviding {
    public var pictureInPicture: (any PictureInPictureService)? {
        guard services != nil, let activity else { return nil }
        return JNIPictureInPicture.forActivity(activity)
    }
}
#endif
