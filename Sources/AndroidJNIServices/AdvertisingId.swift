#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// The advertising ID from Google Play services, through AndroidKit's AdvertisingIdBridge (Android/java), which
/// binds Play services' advertising ID service without its client library. One for the process; blocking calls
/// from any thread but the main one.
public final class JNIAdvertisingId: AdvertisingIdService, @unchecked Sendable {
    private let bridge: JavaClass
    private let appContext: jobject
    /// Every JNI call holds it, as `JavaClass` caches without locking; the calls come one at a time anyway.
    private let jniLock = NSLock()

    private static let instanceLock = NSLock()
    nonisolated(unsafe) private static var instance: JNIAdvertisingId?
    nonisolated(unsafe) private static var unavailable = false

    /// The process's service, made the first time with `current`'s class loader and application context; nil
    /// without the Java class. Any thread.
    public static func shared(activity current: UnsafeMutablePointer<ANativeActivity>) -> JNIAdvertisingId? {
        instanceLock.withLock {
            if let instance { return instance }
            guard !unavailable else { return nil }
            guard let vm = current.pointee.vm, let object = current.pointee.clazz else { return nil }
            if JNI.vm == nil { JNI.vm = vm }
            guard let jni = JNI.current(),
                  let cls = jni.loadAppClass("com.soumyamahunt.androidkit.AdvertisingIdBridge", activity: object),
                  let app = jni.withLocalFrame({ () -> jobject? in
                      guard let app = jni.call(object, .context, "getApplicationContext", "()Landroid/content/Context;", returning: .object)?.l
                      else { return nil }
                      return jni.newGlobalRef(app)
                  })
            else {
                log(.info, "No AdvertisingIdBridge in the APK (hasCode=\"false\"?): no advertising ID")
                unavailable = true
                return nil
            }
            let made = JNIAdvertisingId(bridge: cls, appContext: app)
            instance = made
            return made
        }
    }

    private init(bridge: JavaClass, appContext: jobject) {
        self.bridge = bridge
        self.appContext = appContext
    }

    public func advertisingInfo() -> AdvertisingIdInfo? {
        let answer: String? = jniLock.withLock {
            guard let jni = JNI.current() else { return nil }
            return jni.withLocalFrame { () -> String? in
                guard let value = jni.callStatic(bridge, "fetch", "(Landroid/content/Context;)Ljava/lang/String;",
                                                 [jvalue(object: appContext)], returning: .object) else { return nil }
                return jni.string(value.l)
            }
        }
        return answer.flatMap(AdvertisingIdInfo.init(bridgeAnswer:))
    }
}
#endif
