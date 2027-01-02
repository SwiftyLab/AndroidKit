#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// Google's Play and Firebase libraries, through AndroidKit's PlayLibraries class (Android/java), which finds the
/// bridges in `Android/java-play` that the app's Gradle dependencies brought into the APK. A call runs on the main
/// thread over the activity `activity` returns, and ends with one `nativeResult`; events come with `nativeEvent`.
/// One for the process; calls may come from any thread.
public final class JNIPlayLibraries: PlayLibraryService, @unchecked Sendable {
    private let bridge: JavaClass
    private let appContext: jobject
    private let activity: @Sendable () -> UnsafeMutablePointer<ANativeActivity>?
    /// Every JNI call holds it, as `JavaClass` caches without locking.
    private let jniLock = NSLock()

    private static let instanceLock = NSLock()
    nonisolated(unsafe) private static var instance: JNIPlayLibraries?
    nonisolated(unsafe) private static var unavailable = false

    private static let tableLock = NSLock()
    nonisolated(unsafe) private static var handlers: [Int64: @Sendable (PlayLibraryOutcome) -> Void] = [:]
    nonisolated(unsafe) private static var observers: [String: [@Sendable ([String: PlayJSON]) -> Void]] = [:]
    nonisolated(unsafe) private static var nextToken: Int64 = 1
    nonisolated(unsafe) private static var availability: [String: Bool] = [:]
    nonisolated(unsafe) private static var attached = false

    /// The process's service, made the first time with `current`'s class loader and application context; nil
    /// without the Java class. Any thread.
    public static func shared(activity current: UnsafeMutablePointer<ANativeActivity>,
                              presentingOver activity: @escaping @Sendable () -> UnsafeMutablePointer<ANativeActivity>?) -> JNIPlayLibraries? {
        instanceLock.withLock {
            if let instance { return instance }
            guard !unavailable else { return nil }
            guard let vm = current.pointee.vm, let object = current.pointee.clazz else { return nil }
            if JNI.vm == nil { JNI.vm = vm }
            guard let jni = JNI.current(),
                  let cls = jni.loadAppClass("com.soumyamahunt.androidkit.PlayLibraries", activity: object),
                  jni.registerNatives(cls, [
                      ("nativeResult", "(JILjava/lang/String;)V", unsafeBitCast(Self.result, to: UnsafeMutableRawPointer.self)),
                      ("nativeEvent", "(Ljava/lang/String;Ljava/lang/String;)V", unsafeBitCast(Self.event, to: UnsafeMutableRawPointer.self)),
                  ]),
                  let app = jni.withLocalFrame({ () -> jobject? in
                      guard let app = jni.call(object, .context, "getApplicationContext", "()Landroid/content/Context;", returning: .object)?.l
                      else { return nil }
                      return jni.newGlobalRef(app)
                  })
            else {
                log(.info, "No PlayLibraries in the APK (hasCode=\"false\"?): no Play library bridges")
                unavailable = true
                return nil
            }
            let made = JNIPlayLibraries(bridge: cls, appContext: app, activity: activity)
            instance = made
            return made
        }
    }

    private init(bridge: JavaClass, appContext: jobject, activity: @escaping @Sendable () -> UnsafeMutablePointer<ANativeActivity>?) {
        self.bridge = bridge
        self.appContext = appContext
        self.activity = activity
    }

    private static let result: @convention(c) (UnsafeMutablePointer<JNIEnv?>?, jclass?, jlong, jint, jstring?) -> Void = {
        _, _, token, code, payload in
        let text = JNI.current()?.string(payload) ?? "{}"
        let handler = tableLock.withLock { handlers.removeValue(forKey: token) }
        handler?(outcome(code: code, payload: text))
    }

    private static let event: @convention(c) (UnsafeMutablePointer<JNIEnv?>?, jclass?, jstring?, jstring?) -> Void = {
        _, _, name, payload in
        guard let jni = JNI.current(), let name = jni.string(name) else { return }
        let fields = PlayJSON(text: jni.string(payload) ?? "{}")?.object ?? [:]
        for observer in tableLock.withLock({ observers[name] ?? [] }) { observer(fields) }
    }

    /// `PlayLibraries`' result code and payload as an outcome.
    static func outcome(code: Int32, payload: String) -> PlayLibraryOutcome {
        let fields = PlayJSON(text: payload)?.object ?? [:]
        switch code {
        case 0: return .succeeded(fields)
        case 1: return .cancelled
        case 3: return .unavailable(fields["message"]?.string ?? "")
        default: return .failed(code: fields["code"]?.int ?? 0, message: fields["message"]?.string ?? "")
        }
    }

    public func isAvailable(_ name: String) -> Bool {
        if let known = Self.tableLock.withLock({ Self.availability[name] }) { return known }
        let available: Bool = jniLock.withLock {
            guard let jni = JNI.current() else { return false }
            return jni.withLocalFrame { () -> Bool? in
                guard let jname = jni.string(name) else { return nil }
                return jni.callStatic(bridge, "isAvailable", "(Landroid/content/Context;Ljava/lang/String;)Z",
                                      [jvalue(object: appContext), jvalue(object: jname)], returning: .boolean).map { $0.z != 0 }
            } ?? false
        }
        Self.tableLock.withLock { Self.availability[name] = available }
        return available
    }

    public func call(_ name: String, _ operation: String, arguments: [String: PlayJSON],
                     completion: @escaping @Sendable (PlayLibraryOutcome) -> Void) {
        guard let object = activity()?.pointee.clazz else {
            completion(.unavailable("no activity"))
            return
        }
        let token = Self.tableLock.withLock { () -> Int64 in
            let token = Self.nextToken
            Self.nextToken += 1
            Self.handlers[token] = completion
            return token
        }
        let posted: Bool = jniLock.withLock {
            guard let jni = JNI.current() else { return false }
            return jni.withLocalFrame { () -> Bool? in
                guard let jname = jni.string(name), let joperation = jni.string(operation),
                      let jarguments = jni.string(PlayJSON.object(arguments).text) else { return nil }
                return jni.callStatic(bridge, "call", "(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;JLjava/lang/String;)V",
                                      [jvalue(object: object), jvalue(object: jname), jvalue(object: joperation),
                                       jvalue(long: token), jvalue(object: jarguments)], returning: .void) != nil
            } ?? false
        }
        if !posted, let handler = Self.tableLock.withLock({ Self.handlers.removeValue(forKey: token) }) {
            handler(.unavailable("PlayLibraries.call failed"))
        }
    }

    public func observe(_ name: String, _ handler: @escaping @Sendable ([String: PlayJSON]) -> Void) {
        Self.tableLock.withLock { Self.observers[name, default: []].append(handler) }
        // The first observer lets PlayLibraries deliver the events that came before it.
        guard !Self.attached else { return }
        Self.attached = true
        jniLock.withLock {
            guard let jni = JNI.current() else { return }
            _ = jni.withLocalFrame { () -> Bool? in jni.callStatic(bridge, "attach", "()V", returning: .void).map { _ in true } }
        }
    }
}
#endif
