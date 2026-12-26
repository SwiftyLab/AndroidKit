#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// Do Not Disturb's state (`NotificationManager.getCurrentInterruptionFilter()`) for Intents' `INFocusStatusCenter`,
/// and faces (`android.media.FaceDetector`) for Core Image's `CIDetector`. Framework classes only, so no Java helper
/// is needed. One for the process, kept by the application context; calls may come from any thread.
public final class JNIDeviceFeatures: FocusStatusService, FaceDetectionService, @unchecked Sendable {
    private let appContext: jobject
    /// Every JNI call holds it, as `JavaClass` caches without locking.
    private let jniLock = NSLock()
    private let notificationManager = JavaClass("android/app/NotificationManager")
    private let bitmap = JavaClass("android/graphics/Bitmap")
    private let bitmapConfig = JavaClass("android/graphics/Bitmap$Config")
    private let faceDetector = JavaClass("android/media/FaceDetector")
    private let face = JavaClass("android/media/FaceDetector$Face")
    private let pointF = JavaClass("android/graphics/PointF")
    private let context = JavaClass("android/content/Context")

    private static let instanceLock = NSLock()
    nonisolated(unsafe) private static var instance: JNIDeviceFeatures?

    /// The process's service, made the first time with `activity`'s application context. Any thread.
    public static func shared(activity: UnsafeMutablePointer<ANativeActivity>) -> JNIDeviceFeatures? {
        instanceLock.withLock {
            if let instance { return instance }
            guard let vm = activity.pointee.vm, let object = activity.pointee.clazz else { return nil }
            if JNI.vm == nil { JNI.vm = vm }
            guard let jni = JNI.current(),
                  let app = jni.withLocalFrame({ () -> jobject? in
                      guard let app = jni.call(object, .context, "getApplicationContext", "()Landroid/content/Context;", returning: .object)?.l
                      else { return nil }
                      return jni.newGlobalRef(app)
                  })
            else { return nil }
            let made = JNIDeviceFeatures(appContext: app)
            instance = made
            return made
        }
    }

    private init(appContext: jobject) {
        self.appContext = appContext
    }

    // MARK: FocusStatusService

    /// `INTERRUPTION_FILTER_ALL` (1) lets everything through; priority only (2), none (3) and alarms only (4) hold
    /// notifications back; unknown (0) is nil.
    public func isFocused() -> Bool? {
        jniLock.withLock {
            guard let jni = JNI.current() else { return nil }
            let filter = jni.withLocalFrame { () -> Int32? in
                guard let name = jni.string("notification"),
                      let manager = jni.call(appContext, context, "getSystemService", "(Ljava/lang/String;)Ljava/lang/Object;",
                                             [jvalue(object: name)], returning: .object)?.l
                else { return nil }
                return jni.call(manager, notificationManager, "getCurrentInterruptionFilter", "()I", returning: .int)?.i
            }
            guard let filter, filter > 0 else { return nil }
            return filter > 1
        }
    }

    // MARK: FaceDetectionService

    public func detectFaces(argb: [UInt32], width: Int, height: Int, maximumCount: Int) -> [DetectedFace] {
        guard width >= 2, width % 2 == 0, height >= 1, argb.count >= width * height, maximumCount > 0 else { return [] }
        return jniLock.withLock {
            guard let jni = JNI.current() else { return [] }
            return jni.withLocalFrame(capacity: Int32(16 + 2 * maximumCount)) { () -> [DetectedFace]? in
                let count = width * height
                guard let colors = jni.fns.NewIntArray(jni.env, jsize(count)) else { return nil }
                argb.withUnsafeBufferPointer { buffer in
                    buffer.baseAddress!.withMemoryRebound(to: jint.self, capacity: count) {
                        jni.fns.SetIntArrayRegion(jni.env, colors, 0, jsize(count), $0)
                    }
                }
                // RGB_565, the one format FaceDetector reads.
                guard let configClass = bitmapConfig.ref(jni),
                      let configField = bitmapConfig.staticField(jni, "RGB_565", "Landroid/graphics/Bitmap$Config;"),
                      let config = jni.fns.GetStaticObjectField(jni.env, configClass, configField),
                      let image = jni.callStatic(bitmap, "createBitmap", "([IIILandroid/graphics/Bitmap$Config;)Landroid/graphics/Bitmap;",
                                                 [jvalue(object: colors), jvalue(int: Int32(width)), jvalue(int: Int32(height)), jvalue(object: config)],
                                                 returning: .object)?.l
                else { return nil }
                defer { jni.call(image, bitmap, "recycle", "()V", returning: .void) }
                guard let detector = jni.new(faceDetector, "(III)V", [jvalue(int: Int32(width)), jvalue(int: Int32(height)), jvalue(int: Int32(maximumCount))]),
                      let faceClass = face.ref(jni),
                      let faces = jni.fns.NewObjectArray(jni.env, jsize(maximumCount), faceClass, nil),
                      let found = jni.call(detector, faceDetector, "findFaces", "(Landroid/graphics/Bitmap;[Landroid/media/FaceDetector$Face;)I",
                                           [jvalue(object: image), jvalue(object: faces)], returning: .int)?.i,
                      let point = jni.new(pointF, "()V", [])
                else { return nil }
                var result: [DetectedFace] = []
                for i in 0..<Int(min(found, Int32(maximumCount))) {
                    guard let entry = jni.fns.GetObjectArrayElement(jni.env, faces, jsize(i)) else { continue }
                    defer { jni.deleteLocalRef(entry) }
                    guard jni.call(entry, face, "getMidPoint", "(Landroid/graphics/PointF;)V", [jvalue(object: point)], returning: .void) != nil,
                          let x = jni.floatField(point, pointF, "x"), let y = jni.floatField(point, pointF, "y"),
                          let distance = jni.call(entry, face, "eyesDistance", "()F", returning: .float)?.f,
                          let confidence = jni.call(entry, face, "confidence", "()F", returning: .float)?.f
                    else { continue }
                    result.append(DetectedFace(midpointX: Double(x), midpointY: Double(y), eyesDistance: Double(distance),
                                               confidence: Double(confidence)))
                }
                return result
            } ?? []
        }
    }
}

/// The system's password manager for Security's shared web credentials: `CredentialManager` (Android 14 and later)
/// through AndroidKit's CredentialsBridge (Android/java), which shows the system's sheet over the activity
/// `activity` returns on the main thread. One for the process; calls may come from any thread.
public final class JNICredentials: CredentialService, @unchecked Sendable {
    private let bridge: JavaClass
    private let activity: @Sendable () -> UnsafeMutablePointer<ANativeActivity>?

    private static let instanceLock = NSLock()
    nonisolated(unsafe) private static var instance: JNICredentials?
    nonisolated(unsafe) private static var unavailable = false

    private static let tableLock = NSLock()
    nonisolated(unsafe) private static var handlers: [Int64: @Sendable (Int32, String?, String?) -> Void] = [:]
    nonisolated(unsafe) private static var nextToken: Int64 = 1

    private enum Outcome {
        static let ok: Int32 = 0, unavailable: Int32 = 1, canceled: Int32 = 2, noCredential: Int32 = 3
    }

    /// The process's service, made the first time with `current`'s class loader; nil without the Java class. The
    /// sheet is shown over the activity `activity` returns, which is called on the main thread. Any thread.
    public static func shared(activity current: UnsafeMutablePointer<ANativeActivity>,
                              presentingOver activity: @escaping @Sendable () -> UnsafeMutablePointer<ANativeActivity>?) -> JNICredentials? {
        instanceLock.withLock {
            if let instance { return instance }
            guard !unavailable else { return nil }
            guard let vm = current.pointee.vm, let object = current.pointee.clazz else { return nil }
            if JNI.vm == nil { JNI.vm = vm }
            guard let jni = JNI.current(),
                  let cls = jni.loadAppClass("com.soumyamahunt.androidkit.CredentialsBridge", activity: object),
                  jni.registerNatives(cls, [("nativeResult", "(JILjava/lang/String;Ljava/lang/String;)V",
                                             unsafeBitCast(Self.result, to: UnsafeMutableRawPointer.self))])
            else {
                log(.info, "No CredentialsBridge in the APK (hasCode=\"false\"?): no shared web credentials")
                unavailable = true
                return nil
            }
            let made = JNICredentials(bridge: cls, activity: activity)
            instance = made
            return made
        }
    }

    private init(bridge: JavaClass, activity: @escaping @Sendable () -> UnsafeMutablePointer<ANativeActivity>?) {
        self.bridge = bridge
        self.activity = activity
    }

    private static let result: @convention(c) (UnsafeMutablePointer<JNIEnv?>?, jclass?, jlong, jint, jstring?, jstring?) -> Void = {
        env, _, token, outcome, first, second in
        guard let env else { return }
        let jni = JNI(env: env)
        let a = jni.string(first), b = jni.string(second)
        tableLock.withLock { handlers.removeValue(forKey: token) }?(outcome, a, b)
    }

    private static func token(_ handler: @escaping @Sendable (Int32, String?, String?) -> Void) -> Int64 {
        tableLock.withLock {
            let token = nextToken
            nextToken += 1
            handlers[token] = handler
            return token
        }
    }

    private static func error(_ outcome: Int32, _ message: String?) -> CredentialServiceError {
        switch outcome {
        case Outcome.unavailable: .unavailable
        case Outcome.canceled: .canceled
        case Outcome.noCredential: .noCredential
        default: .failed(message ?? "The password manager failed.")
        }
    }

    /// Calls the bridge's `method` (of `signature`) on the main thread with the activity, the token and `strings`; reports
    /// `.unavailable` when there's no activity.
    private func start(_ method: String, _ signature: String, _ strings: [String], token: Int64) {
        DispatchQueue.main.async { [self] in
            guard let current = activity(), let object = current.pointee.clazz, let jni = JNI.current() else {
                Self.tableLock.withLock { Self.handlers.removeValue(forKey: token) }?(Outcome.unavailable, nil, nil)
                return
            }
            let called = jni.withLocalFrame { () -> Bool? in
                var args = [jvalue(object: object), jvalue(long: token)]
                for text in strings {
                    guard let value = jni.string(text) else { return false }
                    args.append(jvalue(object: value))
                }
                return jni.callStatic(bridge, method, signature, args, returning: .void) != nil
            } ?? false
            if !called {
                Self.tableLock.withLock { Self.handlers.removeValue(forKey: token) }?(-1, "The password manager couldn't be asked.", nil)
            }
        }
    }

    public func savePassword(_ credential: PasswordCredential, completion: @escaping @Sendable (Result<Void, CredentialServiceError>) -> Void) {
        let token = Self.token { outcome, message, _ in
            completion(outcome == Outcome.ok ? .success(()) : .failure(Self.error(outcome, message)))
        }
        start("save", "(Landroid/app/Activity;JLjava/lang/String;Ljava/lang/String;)V", [credential.account, credential.password], token: token)
    }

    public func requestPassword(completion: @escaping @Sendable (Result<PasswordCredential, CredentialServiceError>) -> Void) {
        let token = Self.token { outcome, account, password in
            if outcome == Outcome.ok, let account, let password {
                completion(.success(PasswordCredential(account: account, password: password)))
            } else {
                completion(.failure(Self.error(outcome, account)))
            }
        }
        start("request", "(Landroid/app/Activity;J)V", [], token: token)
    }
}
#endif
