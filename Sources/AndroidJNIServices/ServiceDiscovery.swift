#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// DNS-SD for Network's `NWBrowser`, `NWListener.service` and `.service` endpoints: `NsdManager` through
/// AndroidKit's ServiceDiscoveryBridge (Android/java). One for the process, made with an activity's class loader and
/// kept by the application context, so it outlives activities. Without the class in the APK (`hasCode="false"`),
/// `shared(activity:)` returns nil and browsers fail.
///
/// Calls may come from any thread (each attaches to the VM); NsdManager reports on a thread of its own.
public final class JNIServiceDiscovery: ServiceDiscoveryService, @unchecked Sendable {
    private let appContext: jobject
    private let bridge: JavaClass
    /// Every JNI call holds it, as `JavaClass` caches without locking. Recursive: a callback may come during a call.
    private let jniLock = NSRecursiveLock()
    private var browses: [Int: (token: Int64, listener: jobject)] = [:]
    private var registrations: [Int: (token: Int64, listener: jobject)] = [:]
    private var nextID = 1

    private static let instanceLock = NSLock()
    nonisolated(unsafe) private static var instance: JNIServiceDiscovery?
    nonisolated(unsafe) private static var unavailable = false

    private static let tableLock = NSLock()
    nonisolated(unsafe) private static var handlers: [Int64: @Sendable (Int32, String) -> Void] = [:]
    nonisolated(unsafe) private static var nextToken: Int64 = 1

    private enum Kind {
        static let started: Int32 = 0, found: Int32 = 1, lost: Int32 = 2, browseFailed: Int32 = 3, resolved: Int32 = 4
        static let resolveFailed: Int32 = 5, registered: Int32 = 6, registerFailed: Int32 = 7, unregistered: Int32 = 8
    }

    /// The process's service, made the first time with `activity`'s class loader; nil without the Java class. Any
    /// thread.
    public static func shared(activity: UnsafeMutablePointer<ANativeActivity>) -> JNIServiceDiscovery? {
        instanceLock.withLock {
            if let instance { return instance }
            guard !unavailable else { return nil }
            guard let vm = activity.pointee.vm, let object = activity.pointee.clazz else { return nil }
            if JNI.vm == nil { JNI.vm = vm }
            guard let made = JNIServiceDiscovery(activity: object) else {
                unavailable = true
                return nil
            }
            instance = made
            return made
        }
    }

    private init?(activity: jobject) {
        guard let jni = JNI.current(),
              let cls = jni.loadAppClass("com.soumyamahunt.androidkit.ServiceDiscoveryBridge", activity: activity),
              jni.registerNatives(cls, [("nativeEvent", "(JILjava/lang/String;)V", unsafeBitCast(Self.event, to: UnsafeMutableRawPointer.self))]),
              let context = jni.withLocalFrame({ () -> jobject? in
                  guard let app = jni.call(activity, .context, "getApplicationContext", "()Landroid/content/Context;", returning: .object)?.l
                  else { return nil }
                  return jni.newGlobalRef(app)
              })
        else {
            log(.info, "No ServiceDiscoveryBridge in the APK (hasCode=\"false\"?): no Bonjour browsing or advertising")
            return nil
        }
        appContext = context
        bridge = cls
    }

    // MARK: Native method

    typealias Env = UnsafeMutablePointer<JNIEnv?>?

    private static let event: @convention(c) (Env, jclass?, jlong, jint, jstring?) -> Void = { env, _, token, kind, payload in
        guard let env else { return }
        let text = JNI(env: env).string(payload) ?? "{}"
        let handler = tableLock.withLock { () -> (@Sendable (Int32, String) -> Void)? in
            switch kind {
            case Kind.resolved, Kind.resolveFailed, Kind.registerFailed, Kind.unregistered: handlers.removeValue(forKey: token)
            default: handlers[token]
            }
        }
        handler?(kind, text)
    }

    private static func token(_ handler: @escaping @Sendable (Int32, String) -> Void) -> Int64 {
        tableLock.withLock {
            let token = nextToken
            nextToken += 1
            handlers[token] = handler
            return token
        }
    }

    private static func forget(_ token: Int64) {
        _ = tableLock.withLock { handlers.removeValue(forKey: token) }
    }

    private static func object(_ payload: String) -> [String: Any] {
        ((try? JSONSerialization.jsonObject(with: Data(payload.utf8))) as? [String: Any]) ?? [:]
    }

    static func service(_ payload: String) -> DiscoveredService? {
        let fields = object(payload)
        guard let name = fields["name"] as? String, let type = fields["type"] as? String else { return nil }
        return DiscoveredService(name: name, type: type, domain: fields["domain"] as? String ?? "local.")
    }

    private static func code(_ payload: String) -> Int32 {
        ServiceDiscoveryError(androidFailure: (object(payload)["code"] as? NSNumber)?.int32Value ?? 0).code
    }

    // MARK: ServiceDiscoveryService

    public func browse(type: String, domain: String?, handler: @escaping @Sendable (ServiceBrowseEvent) -> Void) -> Int {
        let token = Self.token { kind, payload in
            switch kind {
            case Kind.started: handler(.started)
            case Kind.found: if let found = Self.service(payload) { handler(.found(found)) }
            case Kind.lost: if let lost = Self.service(payload) { handler(.lost(lost)) }
            case Kind.browseFailed: handler(.failed(Self.code(payload)))
            default: break
            }
        }
        return jniLock.withLock {
            let id = nextID
            nextID += 1
            guard let jni = JNI.current() else {
                Self.forget(token)
                handler(.failed(ServiceDiscoveryError.notInitialized.code))
                return id
            }
            let listener = jni.withLocalFrame { () -> jobject? in
                guard let jtype = jni.string(type),
                      let made = jni.callStatic(bridge, "browse", "(Landroid/content/Context;JLjava/lang/String;)Ljava/lang/Object;",
                                                [jvalue(object: appContext), jvalue(long: token), jvalue(object: jtype)], returning: .object)?.l
                else { return nil }
                return jni.newGlobalRef(made)
            }
            if let listener {
                browses[id] = (token, listener)
            } else {
                Self.forget(token)
                handler(.failed(ServiceDiscoveryError.unknown.code))
            }
            return id
        }
    }

    public func stopBrowsing(_ id: Int) {
        jniLock.withLock {
            guard let (token, listener) = browses.removeValue(forKey: id) else { return }
            Self.forget(token)
            guard let jni = JNI.current() else { return }
            jni.callStatic(bridge, "stopBrowse", "(Landroid/content/Context;Ljava/lang/Object;)V",
                           [jvalue(object: appContext), jvalue(object: listener)], returning: .void)
            jni.fns.DeleteGlobalRef(jni.env, listener)
        }
    }

    static func resolved(_ payload: String) -> Result<ResolvedService, ServiceDiscoveryError> {
        let fields = Self.object(payload)
        guard let host = fields["host"] as? String, !host.isEmpty,
              let port = (fields["port"] as? NSNumber)?.intValue, let value = UInt16(exactly: port), value > 0
        else { return .failure(.noSuchName) }
        var attributes: [String: Data?] = [:]
        for (key, encoded) in fields["attributes"] as? [String: Any] ?? [:] {
            attributes[key] = (encoded as? String).flatMap { Data(base64Encoded: $0) }
        }
        return .success(ResolvedService(host: host, port: value, attributes: attributes))
    }

    public func resolve(_ service: DiscoveredService, completion: @escaping @Sendable (Result<ResolvedService, ServiceDiscoveryError>) -> Void) {
        let token = Self.token { kind, payload in
            guard kind == Kind.resolved else { return completion(.failure(ServiceDiscoveryError(code: Self.code(payload)))) }
            completion(Self.resolved(payload))
        }
        let started = jniLock.withLock { () -> Bool in
            guard let jni = JNI.current() else { return false }
            return jni.withLocalFrame { () -> Bool? in
                guard let name = jni.string(service.name), let type = jni.string(service.type) else { return false }
                return jni.callStatic(bridge, "resolve", "(Landroid/content/Context;JLjava/lang/String;Ljava/lang/String;)V",
                                      [jvalue(object: appContext), jvalue(long: token), jvalue(object: name), jvalue(object: type)],
                                      returning: .void) != nil
            } ?? false
        }
        if !started {
            Self.forget(token)
            completion(.failure(.unknown))
        }
    }

    public func register(name: String?, type: String, domain: String?, port: UInt16, attributes: [(String, Data?)],
                         handler: @escaping @Sendable (ServiceRegistrationEvent) -> Void) -> Int {
        let token = Self.token { kind, payload in
            switch kind {
            case Kind.registered: if let found = Self.service(payload) { handler(.registered(found)) }
            case Kind.unregistered: if let found = Self.service(payload) { handler(.unregistered(found)) }
            case Kind.registerFailed: handler(.failed(Self.code(payload)))
            default: break
            }
        }
        return jniLock.withLock {
            let id = nextID
            nextID += 1
            guard let jni = JNI.current() else {
                Self.forget(token)
                handler(.failed(ServiceDiscoveryError.notInitialized.code))
                return id
            }
            let listener = jni.withLocalFrame(capacity: Int32(16 + 2 * attributes.count)) { () -> jobject? in
                guard let stringClass = jni.fns.FindClass(jni.env, "java/lang/String"),
                      let keys = jni.fns.NewObjectArray(jni.env, jsize(attributes.count), stringClass, nil),
                      let values = jni.fns.NewObjectArray(jni.env, jsize(attributes.count), stringClass, nil),
                      let jtype = jni.string(type)
                else { return nil }
                for (i, (key, value)) in attributes.enumerated() {
                    jni.fns.SetObjectArrayElement(jni.env, keys, jsize(i), jni.string(key))
                    // NsdServiceInfo takes values as strings, which it sends as UTF-8.
                    let text = value.map { String(decoding: $0, as: UTF8.self) }
                    jni.fns.SetObjectArrayElement(jni.env, values, jsize(i), text.flatMap { jni.string($0) })
                }
                let jname = name.flatMap { jni.string($0) }
                guard let made = jni.callStatic(bridge, "register",
                                                "(Landroid/content/Context;JLjava/lang/String;Ljava/lang/String;I[Ljava/lang/String;[Ljava/lang/String;)Ljava/lang/Object;",
                                                [jvalue(object: appContext), jvalue(long: token), jvalue(object: jname), jvalue(object: jtype),
                                                 jvalue(int: Int32(port)), jvalue(object: keys), jvalue(object: values)], returning: .object)?.l
                else { return nil }
                return jni.newGlobalRef(made)
            }
            if let listener {
                registrations[id] = (token, listener)
            } else {
                Self.forget(token)
                handler(.failed(ServiceDiscoveryError.badParam.code))
            }
            return id
        }
    }

    public func unregister(_ id: Int) {
        jniLock.withLock {
            guard let (_, listener) = registrations.removeValue(forKey: id), let jni = JNI.current() else { return }
            // The token stays until the unregistered event, which goes to the handler.
            jni.callStatic(bridge, "unregister", "(Landroid/content/Context;Ljava/lang/Object;)V",
                           [jvalue(object: appContext), jvalue(object: listener)], returning: .void)
            jni.fns.DeleteGlobalRef(jni.env, listener)
        }
    }
}

/// CoreTelephony's call state: `TelephonyManager` through AndroidKit's CallStateBridge (Android/java), which listens
/// on the main thread. One for the process. Android 12 and later need `READ_PHONE_STATE` granted.
public final class JNICallState: CallStateService, @unchecked Sendable {
    private let appContext: jobject
    private let bridge: JavaClass
    private let jniLock = NSRecursiveLock()
    private let lock = NSLock()
    private var observers: [Int: @Sendable (PhoneCallState) -> Void] = [:]
    private var nextToken = 1
    private var listening: jobject?

    private static let instanceLock = NSLock()
    nonisolated(unsafe) private static var instance: JNICallState?
    nonisolated(unsafe) private static var unavailable = false

    /// The process's service, made the first time with `activity`'s class loader; nil without the Java class. Any
    /// thread.
    public static func shared(activity: UnsafeMutablePointer<ANativeActivity>) -> JNICallState? {
        instanceLock.withLock {
            if let instance { return instance }
            guard !unavailable else { return nil }
            guard let vm = activity.pointee.vm, let object = activity.pointee.clazz else { return nil }
            if JNI.vm == nil { JNI.vm = vm }
            guard let made = JNICallState(activity: object) else {
                unavailable = true
                return nil
            }
            instance = made
            return made
        }
    }

    private init?(activity: jobject) {
        guard let jni = JNI.current(),
              let cls = jni.loadAppClass("com.soumyamahunt.androidkit.CallStateBridge", activity: activity),
              jni.registerNatives(cls, [("nativeCallState", "(I)V", unsafeBitCast(Self.changed, to: UnsafeMutableRawPointer.self))]),
              let context = jni.withLocalFrame({ () -> jobject? in
                  guard let app = jni.call(activity, .context, "getApplicationContext", "()Landroid/content/Context;", returning: .object)?.l
                  else { return nil }
                  return jni.newGlobalRef(app)
              })
        else {
            log(.info, "No CallStateBridge in the APK (hasCode=\"false\"?): CTCallCenter sees no calls")
            return nil
        }
        appContext = context
        bridge = cls
    }

    private static let changed: @convention(c) (UnsafeMutablePointer<JNIEnv?>?, jclass?, jint) -> Void = { _, _, state in
        guard let service = instanceLock.withLock({ instance }), let state = PhoneCallState(rawValue: state) else { return }
        for observer in service.lock.withLock({ Array(service.observers.values) }) { observer(state) }
    }

    public func currentCallState() -> PhoneCallState? {
        jniLock.withLock {
            guard let jni = JNI.current(),
                  let state = jni.callStatic(bridge, "currentState", "(Landroid/content/Context;)I", [jvalue(object: appContext)], returning: .int)?.i
            else { return nil }
            return PhoneCallState(rawValue: state)
        }
    }

    public func addObserver(_ handler: @escaping @Sendable (PhoneCallState) -> Void) -> Int? {
        let started = jniLock.withLock { () -> Bool in
            if listening != nil { return true }
            guard let jni = JNI.current() else { return false }
            let handle = jni.withLocalFrame { () -> jobject? in
                guard let made = jni.callStatic(bridge, "start", "(Landroid/content/Context;)Ljava/lang/Object;", [jvalue(object: appContext)],
                                                returning: .object)?.l else { return nil }
                return jni.newGlobalRef(made)
            }
            listening = handle
            return handle != nil
        }
        guard started else { return nil }
        return lock.withLock {
            let token = nextToken
            nextToken += 1
            observers[token] = handler
            return token
        }
    }

    public func removeObserver(_ token: Int) {
        let empty = lock.withLock { () -> Bool in
            observers[token] = nil
            return observers.isEmpty
        }
        guard empty else { return }
        jniLock.withLock {
            guard let handle = listening, let jni = JNI.current() else { return }
            listening = nil
            jni.callStatic(bridge, "stop", "(Landroid/content/Context;Ljava/lang/Object;)V", [jvalue(object: appContext), jvalue(object: handle)],
                           returning: .void)
            jni.fns.DeleteGlobalRef(jni.env, handle)
        }
    }
}
#endif
