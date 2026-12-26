#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// CoreTelephony's network slices: prioritized cellular networks through AndroidKit's NetworkSlicingBridge
/// (Android/java), which asks `ConnectivityManager` for the network, binds the process to it, and on Android 14 and
/// later buys a latency slice the carrier sells first. One for the process; without the Java class
/// (`hasCode="false"`), `shared(activity:)` returns nil and there are no slices.
public final class JNINetworkSlicing: NetworkSlicingService, @unchecked Sendable {
    private let appContext: jobject
    private let bridge: JavaClass
    private let jniLock = NSRecursiveLock()
    /// The bridge of the slice asked for or held.
    private var handle: jobject?

    private static let instanceLock = NSLock()
    nonisolated(unsafe) private static var instance: JNINetworkSlicing?
    nonisolated(unsafe) private static var unavailable = false

    private static let tableLock = NSLock()
    nonisolated(unsafe) private static var handlers: [Int64: @Sendable (Int32, String?) -> Void] = [:]
    nonisolated(unsafe) private static var nextToken: Int64 = 1

    private enum Status {
        static let ok: Int32 = 0, unsupported: Int32 = 1, unavailable: Int32 = 2, notPermitted: Int32 = 3, declined: Int32 = 4
    }

    /// The process's service, made the first time with `activity`'s class loader; nil without the Java class. Any
    /// thread.
    public static func shared(activity: UnsafeMutablePointer<ANativeActivity>) -> JNINetworkSlicing? {
        instanceLock.withLock {
            if let instance { return instance }
            guard !unavailable else { return nil }
            guard let vm = activity.pointee.vm, let object = activity.pointee.clazz else { return nil }
            if JNI.vm == nil { JNI.vm = vm }
            guard let made = JNINetworkSlicing(activity: object) else {
                unavailable = true
                return nil
            }
            instance = made
            return made
        }
    }

    private init?(activity: jobject) {
        guard let jni = JNI.current(),
              let cls = jni.loadAppClass("com.soumyamahunt.androidkit.NetworkSlicingBridge", activity: activity),
              jni.registerNatives(cls, [("nativeSliceResult", "(JILjava/lang/String;)V", unsafeBitCast(Self.result, to: UnsafeMutableRawPointer.self))]),
              let context = jni.withLocalFrame({ () -> jobject? in
                  guard let app = jni.call(activity, .context, "getApplicationContext", "()Landroid/content/Context;", returning: .object)?.l
                  else { return nil }
                  return jni.newGlobalRef(app)
              })
        else {
            log(.info, "No NetworkSlicingBridge in the APK (hasCode=\"false\"?): CTSlicingManager has no slices")
            return nil
        }
        appContext = context
        bridge = cls
    }

    private static let result: @convention(c) (UnsafeMutablePointer<JNIEnv?>?, jclass?, jlong, jint, jstring?) -> Void = { env, _, token, status, name in
        guard let env else { return }
        let interfaceName = JNI(env: env).string(name)
        let handler = tableLock.withLock { handlers.removeValue(forKey: token) }
        handler?(status, interfaceName)
    }

    public func availableSlices() -> Set<NetworkSliceKind>? {
        jniLock.withLock {
            guard let jni = JNI.current(),
                  let flags = jni.callStatic(bridge, "available", "(Landroid/content/Context;)I", [jvalue(object: appContext)], returning: .int)?.i,
                  flags >= 0
            else { return nil }
            var kinds = Set<NetworkSliceKind>()
            if flags & 1 != 0 { kinds.insert(.lowLatency) }
            if flags & 2 != 0 { kinds.insert(.highBandwidth) }
            return kinds
        }
    }

    public func activate(_ kind: NetworkSliceKind, completion: @escaping @Sendable (Result<String, NetworkSliceFailure>) -> Void) {
        deactivate()
        let token = Self.tableLock.withLock { () -> Int64 in
            let token = Self.nextToken
            Self.nextToken += 1
            Self.handlers[token] = { status, name in
                switch status {
                case Status.ok: completion(.success(name ?? ""))
                case Status.unsupported: completion(.failure(.unsupported))
                case Status.notPermitted: completion(.failure(.notPermitted))
                case Status.declined: completion(.failure(.declined))
                default: completion(.failure(.unavailable))
                }
            }
            return token
        }
        jniLock.withLock {
            guard let jni = JNI.current() else {
                let handler = Self.tableLock.withLock { Self.handlers.removeValue(forKey: token) }
                handler?(Status.unavailable, nil)
                return
            }
            handle = jni.withLocalFrame { () -> jobject? in
                guard let made = jni.callStatic(bridge, "activate", "(Landroid/content/Context;IJ)Ljava/lang/Object;",
                                                [jvalue(object: appContext), jvalue(int: kind == .highBandwidth ? 2 : 1), jvalue(long: token)],
                                                returning: .object)?.l
                else { return nil }
                return jni.newGlobalRef(made)
            }
        }
    }

    public func deactivate() {
        jniLock.withLock {
            guard let held = handle, let jni = JNI.current() else { return }
            handle = nil
            jni.callStatic(bridge, "stop", "(Ljava/lang/Object;)V", [jvalue(object: held)], returning: .void)
            jni.fns.DeleteGlobalRef(jni.env, held)
        }
    }
}
#endif
