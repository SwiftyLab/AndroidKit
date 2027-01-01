#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// LocalAuthentication's prompt: `BiometricPrompt`, `BiometricManager` and `KeyguardManager` through AndroidKit's
/// BiometricBridge (Android/java). The prompt shows over the activity `activity` returns on the main thread; the
/// queries use the application context. One for the process; calls may come from any thread.
public final class JNIBiometricPrompt: BiometricPromptService, @unchecked Sendable {
    private let bridge: JavaClass
    private let appContext: jobject
    private let activity: @Sendable () -> UnsafeMutablePointer<ANativeActivity>?
    /// Every blocking JNI call holds it, as `JavaClass` caches without locking.
    private let jniLock = NSLock()

    private static let instanceLock = NSLock()
    nonisolated(unsafe) private static var instance: JNIBiometricPrompt?
    nonisolated(unsafe) private static var unavailable = false

    private static let tableLock = NSLock()
    nonisolated(unsafe) private static var handlers: [Int64: @Sendable (Int32, Int32) -> Void] = [:]
    nonisolated(unsafe) private static var nextToken: Int64 = 1

    /// The process's service, made the first time with `current`'s class loader and application context; nil
    /// without the Java class. Any thread.
    public static func shared(activity current: UnsafeMutablePointer<ANativeActivity>,
                              presentingOver activity: @escaping @Sendable () -> UnsafeMutablePointer<ANativeActivity>?) -> JNIBiometricPrompt? {
        instanceLock.withLock {
            if let instance { return instance }
            guard !unavailable else { return nil }
            guard let vm = current.pointee.vm, let object = current.pointee.clazz else { return nil }
            if JNI.vm == nil { JNI.vm = vm }
            guard let jni = JNI.current(),
                  let cls = jni.loadAppClass("com.soumyamahunt.androidkit.BiometricBridge", activity: object),
                  jni.registerNatives(cls, [("nativeResult", "(JII)V", unsafeBitCast(Self.result, to: UnsafeMutableRawPointer.self))]),
                  let app = jni.withLocalFrame({ () -> jobject? in
                      guard let app = jni.call(object, .context, "getApplicationContext", "()Landroid/content/Context;", returning: .object)?.l
                      else { return nil }
                      return jni.newGlobalRef(app)
                  })
            else {
                log(.info, "No BiometricBridge in the APK (hasCode=\"false\"?): no authentication prompt")
                unavailable = true
                return nil
            }
            let made = JNIBiometricPrompt(bridge: cls, appContext: app, activity: activity)
            instance = made
            return made
        }
    }

    private init(bridge: JavaClass, appContext: jobject, activity: @escaping @Sendable () -> UnsafeMutablePointer<ANativeActivity>?) {
        self.bridge = bridge
        self.appContext = appContext
        self.activity = activity
    }

    private static let result: @convention(c) (UnsafeMutablePointer<JNIEnv?>?, jclass?, jlong, jint, jint) -> Void = {
        _, _, token, code, type in
        tableLock.withLock { handlers.removeValue(forKey: token) }?(code, type)
    }

    private func query<T>(_ fallback: T, _ body: (JNI) -> T?) -> T {
        jniLock.withLock {
            guard let jni = JNI.current() else { return fallback }
            return jni.withLocalFrame { body(jni) } ?? fallback
        }
    }

    public func isDeviceSecure() -> Bool {
        query(false) { jni in
            jni.callStatic(bridge, "isDeviceSecure", "(Landroid/content/Context;)Z", [jvalue(object: appContext)], returning: .boolean)
                .map { $0.z != 0 }
        }
    }

    public func canAuthenticate(_ authenticators: Int32) -> Int32 {
        query(BiometricPromptError.hardwareUnavailable) { jni in
            jni.callStatic(bridge, "canAuthenticate", "(Landroid/content/Context;I)I",
                           [jvalue(object: appContext), jvalue(int: authenticators)], returning: .int)?.i
        }
    }

    public func sensors() -> BiometricSensors {
        query([]) { jni in
            jni.callStatic(bridge, "sensors", "(Landroid/content/Context;)I", [jvalue(object: appContext)], returning: .int)
                .map { BiometricSensors(rawValue: $0.i) }
        }
    }

    public func enrollmentState() -> String? {
        query(nil) { jni -> String?? in
            guard let value = jni.callStatic(bridge, "enrollmentState", "(Landroid/content/Context;)Ljava/lang/String;",
                                             [jvalue(object: appContext)], returning: .object) else { return nil }
            return .some(jni.string(value.l))
        }
    }

    public func authenticatedRecently(within seconds: Int32) -> Bool {
        query(false) { jni in
            jni.callStatic(bridge, "authenticatedRecently", "(Landroid/content/Context;I)Z",
                           [jvalue(object: appContext), jvalue(int: seconds)], returning: .boolean)
                .map { $0.z != 0 }
        }
    }

    public func authenticate(_ request: BiometricPromptRequest,
                             completion: @escaping @Sendable (BiometricPromptOutcome) -> Void) -> @Sendable () -> Void {
        let token = Self.tableLock.withLock {
            let token = Self.nextToken
            Self.nextToken += 1
            Self.handlers[token] = { code, type in
                switch code {
                case 0: completion(.succeeded(usedDeviceCredential: type == 1))
                case BiometricPromptError.negativeButton: completion(.negativeButton)
                default: completion(.error(code: code))
                }
            }
            return token
        }
        let fail: @Sendable () -> Void = {
            Self.tableLock.withLock { Self.handlers.removeValue(forKey: token) }?(BiometricPromptError.notShown, 0)
        }
        DispatchQueue.main.async { [self] in
            guard let current = activity(), let object = current.pointee.clazz, let jni = JNI.current() else { return fail() }
            let called = jni.withLocalFrame { () -> Bool? in
                guard let title = jni.string(request.title), let subtitle = jni.string(request.subtitle),
                      let negative = jni.string(request.negativeButtonTitle) else { return false }
                return jni.callStatic(bridge, "authenticate",
                                      "(Landroid/app/Activity;JLjava/lang/String;Ljava/lang/String;Ljava/lang/String;I)V",
                                      [jvalue(object: object), jvalue(long: token), jvalue(object: title), jvalue(object: subtitle),
                                       jvalue(object: negative), jvalue(int: request.authenticators)],
                                      returning: .void) != nil
            } ?? false
            if !called { fail() }
        }
        return { [bridge] in
            DispatchQueue.main.async {
                guard let jni = JNI.current() else { return }
                jni.callStatic(bridge, "cancel", "(J)V", [jvalue(long: token)], returning: .void)
            }
        }
    }
}
#endif
