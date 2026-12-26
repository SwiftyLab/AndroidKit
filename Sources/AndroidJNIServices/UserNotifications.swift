#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// The UserNotifications module's notifications, through AndroidKit's UserNotificationBridge.java (posting,
/// alarms, proximity alerts, actions and the delivered list) and its receiver. Nil without the class in the APK.
/// Permission requests go through DocumentsBridge's result path (JNIDocuments).
public final class JNIUserNotifications: UserNotificationService {
    private let context: ActivityContext
    private let bridge: JavaClass
    nonisolated(unsafe) private static let cache = PerActivityCache<JNIUserNotifications?>()
    nonisolated(unsafe) private static var loaded: JavaClass?
    nonisolated(unsafe) static weak var instance: JNIUserNotifications?

    public var onDeliverWhileActive: ((String) -> Void)?
    public var onResponse: ((String) -> Void)?

    /// The service for an activity, made once per activity; nil without the Java helper.
    public static func forActivity(_ activity: UnsafeMutablePointer<ANativeActivity>) -> JNIUserNotifications? {
        cache.service(for: activity) { JNIUserNotifications(activity: activity) }
    }

    init?(activity: UnsafeMutablePointer<ANativeActivity>) {
        guard let vm = activity.pointee.vm, let object = activity.pointee.clazz else { return nil }
        if JNI.vm == nil { JNI.vm = vm }
        // DocumentsBridge's native result method carries the permission answer.
        _ = JNIDocuments.forActivity(activity)
        guard let jni = JNI.current() else { return nil }
        if Self.loaded == nil {
            guard let cls = jni.loadAppClass("com.soumyamahunt.androidkit.UserNotificationBridge", activity: object),
                  Self.register(jni, cls, [
                      ("nativeDeliver", "(Ljava/lang/String;)V", unsafeBitCast(Self.deliver, to: UnsafeMutableRawPointer.self)),
                      ("nativeRespond", "(Ljava/lang/String;)V", unsafeBitCast(Self.respond, to: UnsafeMutableRawPointer.self)),
                  ])
            else {
                log(.info, "No UserNotificationBridge in the APK (hasCode=\"false\"?): UNUserNotificationCenter can't post")
                return nil
            }
            Self.loaded = cls
        }
        guard let loaded = Self.loaded else { return nil }
        context = ActivityContext(activity: object)
        bridge = loaded
        Self.instance = self
    }

    typealias Env = UnsafeMutablePointer<JNIEnv?>?

    private static let deliver: @convention(c) (Env, jclass?, jstring?) -> Void = { env, _, text in
        guard let env, let json = JNI(env: env).string(text) else { return }
        JNIUserNotifications.instance?.onDeliverWhileActive?(json)
    }

    private static let respond: @convention(c) (Env, jclass?, jstring?) -> Void = { env, _, text in
        guard let env, let json = JNI(env: env).string(text) else { return }
        JNIUserNotifications.instance?.onResponse?(json)
    }

    private static func register(_ jni: JNI, _ cls: JavaClass, _ methods: [(String, String, UnsafeMutableRawPointer)]) -> Bool {
        guard let ref = cls.ref(jni) else { return false }
        // The names stay allocated: the VM may keep pointing at them.
        let table = methods.map { name, signature, fn in
            JNINativeMethod(name: UnsafePointer(strdup(name)), signature: UnsafePointer(strdup(signature)), fnPtr: fn)
        }
        let status = table.withUnsafeBufferPointer { jni.fns.RegisterNatives(jni.env, ref, $0.baseAddress, jint($0.count)) }
        if status != JNI_OK || jni.check("RegisterNatives(\(cls.name))") {
            log(.error, "Couldn't register \(cls.name)'s native methods")
            return false
        }
        return true
    }

    /// `UserNotificationBridge.call(activity, method, argument)`.
    @discardableResult
    private func call(_ method: String, _ argument: String?) -> String? {
        guard let jni = JNI.current() else { return nil }
        return jni.withLocalFrame { () -> String? in
            guard let name = jni.string(method) else { return nil }
            let arg = argument.flatMap { jni.string($0) }
            return jni.string(jni.callStatic(bridge, "call", "(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;",
                                             [jvalue(object: context.activity), jvalue(object: name), jvalue(object: arg)], returning: .object)?.l)
        }
    }

    private static func json(_ strings: [String]) -> String {
        String(decoding: (try? JSONSerialization.data(withJSONObject: strings)) ?? Data("[]".utf8), as: UTF8.self)
    }

    // MARK: UserNotificationService

    public func schedule(spec: String) -> Bool { call("schedule", spec) == "true" }

    public func cancelScheduled(identifiers: [String]) { call("cancel", Self.json(identifiers)) }

    public func present(spec: String) { call("present", spec) }

    public func deliveredNotifications() -> String { call("delivered", nil) ?? "[]" }

    public func removeDelivered(identifiers: [String]?) { call("removeDelivered", identifiers.map(Self.json)) }

    public func setCategories(_ json: String) { call("categories", json) }

    public var authorizationStatus: Int { call("status", nil).flatMap(Int.init) ?? 1 }

    public func requestAuthorization(completion: @escaping (Bool) -> Void) {
        guard let jni = JNI.current() else { completion(false); return }
        let token = JNIDocuments.token { _, payload in completion(payload == "true") }
        let started = jni.callStatic(bridge, "requestPermission", "(Landroid/app/Activity;J)Z",
                                     [jvalue(object: context.activity), jvalue(long: token)], returning: .boolean)?.z == 1
        if !started {
            JNIDocuments.pending[token] = nil
            completion(authorizationStatus == 2)
        }
    }

    public func setAppActive(_ active: Bool) { call("active", active ? "true" : "false") }

    public func takeFired() -> [String] {
        guard let text = call("fired", nil),
              let array = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String] else { return [] }
        return array
    }

    public func takeResponses() -> [String] {
        guard let text = call("responses", nil),
              let array = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String] else { return [] }
        return array
    }
}
#endif
