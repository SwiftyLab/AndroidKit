#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform
import AndroidJNIServices

/// The default network and the SIM's carrier, through JNI and AndroidKit's `ConnectivityBridge`, while the
/// platform has its Java services (`servicesFactory` not nil).
///
/// Network asks from any thread, but the platform's activity and services are the main thread's: once the
/// process's `JNIConnectivity` exists it's returned as is (it outlives activities). Before that, the main thread
/// makes it with the activity, and another thread gets one that is set up on the main thread soon after.
extension NDKPlatform: NetworkServicesProviding {
    private var jniConnectivity: JNIConnectivity? {
        if let existing = JNIConnectivity.current { return existing }
        guard Thread.isMainThread else {
            guard NDKPlatform.servicesFactory != nil else { return nil }
            return JNIConnectivity.shared(settingUpOnMain: {
                guard let platform = Platforms.current as? NDKPlatform, platform.services != nil else { return nil }
                return platform.activity
            })
        }
        guard services != nil, let activity else { return nil }
        return JNIConnectivity.shared(activity: activity)
    }

    public var connectivity: (any ConnectivityService)? { jniConnectivity }
    public var telephony: (any TelephonyService)? { jniConnectivity }
    /// `SSLSocket` through JNI, for `NWConnection`s with TLS. Framework classes only, so no Java helper is needed.
    /// Its `open` fails until the platform's JNI services have started (they find the Java VM).
    public var tls: (any TLSService)? { JNITLSService.shared }
    /// `NsdManager` through AndroidKit's `ServiceDiscoveryBridge`, made once for the process from any thread.
    public var serviceDiscovery: (any ServiceDiscoveryService)? {
        guard let activity = javaServicesActivity else { return nil }
        return JNIServiceDiscovery.shared(activity: activity)
    }
    /// `TelephonyManager`'s call state through AndroidKit's `CallStateBridge`, made once for the process.
    public var callState: (any CallStateService)? {
        guard let activity = javaServicesActivity else { return nil }
        return JNICallState.shared(activity: activity)
    }

    /// Prioritized cellular networks through AndroidKit's `NetworkSlicingBridge`, made once for the process.
    public var slicing: (any NetworkSlicingService)? {
        guard let activity = javaServicesActivity else { return nil }
        return JNINetworkSlicing.shared(activity: activity)
    }

    /// The activity, while the platform has its Java services: on the main thread once they've started, on another
    /// as last set (the process-wide services only take its class loader and application context).
    var javaServicesActivity: UnsafeMutablePointer<ANativeActivity>? {
        guard NDKPlatform.servicesFactory != nil else { return nil }
        if Thread.isMainThread { return services != nil ? activity : nil }
        return activity
    }
}
#endif
