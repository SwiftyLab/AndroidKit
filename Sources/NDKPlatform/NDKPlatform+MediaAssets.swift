#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import UIKitPlatform
import AndroidJNIServices

/// Media files for AVFoundation's assets (tracks, tags, frames and sample copies) through JNI and AndroidKit's
/// `AssetBridge` Java helper, while the platform has its Java services (`servicesFactory` not nil).
extension NDKPlatform: MediaAssetServicesProviding {
    public var mediaAssetServices: (any MediaAssetServices)? {
        guard services != nil, let activity else { return nil }
        return JNIMediaAssets.forActivity(activity)
    }
}
#endif
