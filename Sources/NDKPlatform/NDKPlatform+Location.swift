#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import UIKitPlatform
import AndroidJNIServices

/// CoreLocation's location, geocoder and region monitoring, through JNI and AndroidKit's LocationBridge, while the
/// platform has its Java services (`servicesFactory` not nil).
extension NDKPlatform: LocationServicesProviding {
    private var jniLocation: JNILocation? {
        guard services != nil, let activity else { return nil }
        return JNILocation.forActivity(activity)
    }

    public var locationService: (any LocationService)? { jniLocation }
    public var geocoderService: (any GeocoderService)? { jniLocation }
    public var regionMonitoringService: (any RegionMonitoringService)? { jniLocation }
}
#endif
