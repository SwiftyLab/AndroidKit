#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// The default network and the SIM's carrier, for the Network and CoreTelephony modules: `ConnectivityManager`
/// through AndroidKit's `ConnectivityBridge` (Android/java), which reports every change of the default network
/// on the main thread, and `TelephonyManager`. One for the process, kept by the application context, so it
/// outlives activities.
///
/// The app needs `android.permission.ACCESS_NETWORK_STATE` in its manifest; without it, or without the Java
/// class (`hasCode="false"`), `currentPath()` stays nil and Network falls back to the interfaces. The data
/// network type needs `READ_PHONE_STATE`, which is only read when granted.
///
/// JNI runs on the main thread only (setup is posted there when the service is first asked for from another
/// thread); other threads read the last values.
public final class JNIConnectivity: ConnectivityService, TelephonyService, @unchecked Sendable {
    private let lock = NSLock()
    private var path: NetworkPathSnapshot?
    private var carrier: CellularProviderDetails?
    private var networkType: Int32?
    private var embeddedSubscriptions: Bool?
    private var observers: [Int: @Sendable (NetworkPathSnapshot) -> Void] = [:]
    private var nextToken = 1
    // Main thread only.
    private var appContext: jobject?
    private var bridge: jobject?
    private var bridgeClass: JavaClass?
    private var telephonyManager: jobject?

    nonisolated(unsafe) private static var instance: JNIConnectivity?
    private static let instanceLock = NSLock()

    private static let telephonyClass = JavaClass("android/telephony/TelephonyManager")
    private static let contextClass = JavaClass("android/content/Context")

    /// The process's connectivity service if it was made: any thread, and between activities.
    public static var current: JNIConnectivity? { instanceLock.withLock { instance } }

    /// The process's connectivity service, made the first time it's asked for and set up with `activity`'s Java
    /// objects. Main thread only (the activity is the main thread's).
    public static func shared(activity: UnsafeMutablePointer<ANativeActivity>) -> JNIConnectivity? {
        guard let vm = activity.pointee.vm, let object = activity.pointee.clazz else { return current }
        if JNI.vm == nil { JNI.vm = vm }
        let service = made()
        service.setUpOnce(activity: object)
        return service
    }

    /// The process's connectivity service, for a thread other than the main one: made now, without JNI, and set
    /// up on the main thread with the activity `activity` returns there. Until then it has no path, and its
    /// observers hear the first one when it comes.
    public static func shared(settingUpOnMain activity: @escaping @Sendable () -> UnsafeMutablePointer<ANativeActivity>?) -> JNIConnectivity {
        let service = made()
        if !service.lock.withLock({ service.isSetUp }) {
            DispatchQueue.main.async {
                if let activity = activity() { _ = shared(activity: activity) }
            }
        }
        return service
    }

    private static func made() -> JNIConnectivity {
        instanceLock.withLock {
            if let instance { return instance }
            let service = JNIConnectivity()
            instance = service
            return service
        }
    }

    private var isSetUp = false

    private func setUpOnce(activity: jobject) {
        let first = lock.withLock { () -> Bool in
            guard !isSetUp else { return false }
            isSetUp = true
            return true
        }
        if first { setUp(activity: activity) }
    }

    // MARK: ConnectivityService

    public func currentPath() -> NetworkPathSnapshot? { lock.withLock { path } }

    public func addObserver(_ handler: @escaping @Sendable (NetworkPathSnapshot) -> Void) -> Int {
        lock.withLock {
            let token = nextToken
            nextToken += 1
            observers[token] = handler
            return token
        }
    }

    public func removeObserver(_ token: Int) {
        _ = lock.withLock { observers.removeValue(forKey: token) }
    }

    // MARK: TelephonyService

    public func cellularProvider() -> CellularProviderDetails? {
        if Thread.isMainThread { refreshTelephony() }
        return lock.withLock { carrier }
    }

    public func dataNetworkType() -> Int32? {
        if Thread.isMainThread { refreshTelephony() }
        return lock.withLock { networkType }
    }

    /// `EuiccManager.isEnabled()` (API 28), read once on the main thread; false before that, or without an eSIM.
    public func supportsEmbeddedSubscriptions() -> Bool {
        if Thread.isMainThread, lock.withLock({ embeddedSubscriptions == nil }) {
            let enabled = readEmbeddedSubscriptions()
            lock.withLock { embeddedSubscriptions = enabled }
        }
        return lock.withLock { embeddedSubscriptions ?? false }
    }

    private static let euiccClass = JavaClass("android/telephony/euicc/EuiccManager")

    private func readEmbeddedSubscriptions() -> Bool {
        guard let appContext, let jni = JNI.current() else { return false }
        return jni.withLocalFrame { () -> Bool? in
            guard let name = jni.string("euicc"),
                  let manager = jni.call(appContext, Self.contextClass, "getSystemService", "(Ljava/lang/String;)Ljava/lang/Object;",
                                         [jvalue(object: name)], returning: .object)?.l else { return false }
            return jni.call(manager, Self.euiccClass, "isEnabled", "()Z", returning: .boolean)?.z == 1
        } ?? false
    }

    // MARK: Setup (main thread)

    private func setUp(activity: jobject) {
        guard let jni = JNI.current() else { return }
        _ = jni.withLocalFrame { () -> Void? in
            guard let app = jni.call(activity, .context, "getApplicationContext", "()Landroid/content/Context;", returning: .object)?.l,
                  let global = jni.newGlobalRef(app) else { return nil }
            appContext = global
            if let phone = jni.string("phone"),
               let manager = jni.call(global, .context, "getSystemService", "(Ljava/lang/String;)Ljava/lang/Object;",
                                      [jvalue(object: phone)], returning: .object)?.l {
                telephonyManager = jni.newGlobalRef(manager)
            }
            return ()
        }
        refreshTelephony()
        guard let appContext else { return }
        guard let cls = jni.loadAppClass("com.soumyamahunt.androidkit.ConnectivityBridge", activity: activity) else {
            log(.info, "No ConnectivityBridge in the APK (hasCode=\"false\"?): NWPathMonitor reads the interfaces instead")
            return
        }
        guard Self.register(jni, cls) else { return }
        bridgeClass = cls
        // The network now, then every change through nativePathChanged.
        let signature = "(Landroid/content/Context;)"
        if let flags = jni.callStatic(cls, "snapshot", signature + "I", [jvalue(object: appContext)], returning: .int)?.i, flags >= 0 {
            let name = jni.withLocalFrame { () -> String? in
                let text = jni.callStatic(cls, "interfaceName", signature + "Ljava/lang/String;", [jvalue(object: appContext)], returning: .object)?.l
                return jni.string(text)
            }
            update(NetworkPathSnapshot(androidFlags: .init(rawValue: flags), interfaceName: name))
        }
        _ = jni.withLocalFrame { () -> Void? in
            guard let started = jni.callStatic(cls, "start", signature + "Lcom/soumyamahunt/androidkit/ConnectivityBridge;",
                                               [jvalue(object: appContext)], returning: .object)?.l else {
                log(.warning, "Network: no connectivity updates (is ACCESS_NETWORK_STATE in the manifest?)")
                return nil
            }
            bridge = jni.newGlobalRef(started)
            return ()
        }
    }

    private static func register(_ jni: JNI, _ cls: JavaClass) -> Bool {
        guard let ref = cls.ref(jni) else { return false }
        let fn = unsafeBitCast(pathChanged, to: UnsafeMutableRawPointer.self)
        // RegisterNatives reads the names during the call only.
        let status = "nativePathChanged".withCString { name in
            "(ILjava/lang/String;)V".withCString { signature in
                let table = [JNINativeMethod(name: name, signature: signature, fnPtr: fn)]
                return table.withUnsafeBufferPointer { jni.fns.RegisterNatives(jni.env, ref, $0.baseAddress, jint($0.count)) }
            }
        }
        if status != JNI_OK || jni.check("RegisterNatives(\(cls.name))") {
            log(.error, "Couldn't register \(cls.name)'s native methods")
            return false
        }
        return true
    }

    private static let pathChanged: @convention(c) (UnsafeMutablePointer<JNIEnv?>?, jclass?, jint, jstring?) -> Void = { env, _, flags, name in
        guard let env, let service = instanceLock.withLock({ instance }) else { return }
        let interfaceName = JNI(env: env).string(name)
        // The carrier is read again only when the path changed (a SIM swap or roaming comes with a new network).
        if service.update(NetworkPathSnapshot(androidFlags: .init(rawValue: flags), interfaceName: interfaceName)) {
            service.refreshTelephony()
        }
    }

    /// Records the path and tells the observers; false when it's the one already recorded.
    @discardableResult
    private func update(_ snapshot: NetworkPathSnapshot) -> Bool {
        let handlers = lock.withLock { () -> [@Sendable (NetworkPathSnapshot) -> Void]? in
            guard path != snapshot else { return nil }
            path = snapshot
            return observers.sorted { $0.key < $1.key }.map(\.value)
        }
        guard let handlers else { return false }
        for handler in handlers { handler(snapshot) }
        return true
    }

    /// Reads the SIM's operator and the data network type (main thread).
    private func refreshTelephony() {
        guard let manager = telephonyManager, let jni = JNI.current() else { return }
        let tm = Self.telephonyClass
        let (details, type) = jni.withLocalFrame { () -> (CellularProviderDetails?, Int32?)? in
            // TelephonyManager.SIM_STATE_READY
            guard jni.call(manager, tm, "getSimState", "()I", returning: .int)?.i == 5 else { return (nil, nil) }
            func text(_ method: String) -> String? {
                jni.string(jni.call(manager, tm, method, "()Ljava/lang/String;", returning: .object)?.l)
            }
            let details = CellularProviderDetails(simOperatorName: text("getSimOperatorName"), simOperator: text("getSimOperator"),
                                                  simCountryIso: text("getSimCountryIso"))
            var type: Int32?
            if let appContext, let permission = jni.string("android.permission.READ_PHONE_STATE"),
               jni.call(appContext, Self.contextClass, "checkSelfPermission", "(Ljava/lang/String;)I",
                        [jvalue(object: permission)], returning: .int)?.i == 0,
               let value = jni.call(manager, tm, "getDataNetworkType", "()I", returning: .int)?.i, value != 0 {
                type = value
            }
            return (details, type)
        } ?? (nil, nil)
        lock.withLock {
            carrier = details
            networkType = type
        }
    }
}
#endif
