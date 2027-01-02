#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import UIKitPlatform
import AndroidJNIServices

/// The surfaces GLKit's views draw into, through JNI and AndroidKit's `GLSurfaceBridge` Java helper, while the
/// platform has its Java services (`servicesFactory` not nil).
extension NDKPlatform: GLSurfaceServicesProviding {
    public var glSurfaceServices: (any GLSurfaceServices)? {
        guard services != nil, let activity else { return nil }
        return JNIGLSurfaces.forActivity(activity)
    }
}
#endif
