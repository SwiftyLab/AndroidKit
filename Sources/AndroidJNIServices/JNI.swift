#if os(Android)
import Android
import CAndroidNDK

/// A thread's JNI environment, with calls that look up and cache classes and method IDs, and that log
/// and clear every Java exception (a pending exception would abort the next JNI call).
///
/// The services run on the main thread, which the VM already knows (NativeActivity's callbacks come from
/// Java there). Another thread is attached on first use and detached when it exits.
struct JNI {
    let env: UnsafeMutablePointer<JNIEnv?>
    var fns: JNINativeInterface { env.pointee!.pointee }

    nonisolated(unsafe) static var vm: UnsafeMutablePointer<JavaVM?>?
    /// Its destructor detaches a thread when it exits, as a thread that exits attached aborts the VM. A `let`, as
    /// several threads can attach at once and its first use is thread-safe. Nil if it couldn't be made.
    private static let detachKey: pthread_key_t? = {
        var key: pthread_key_t = 0
        let made = pthread_key_create(&key) { _ in
            if let vm = JNI.vm { _ = vm.pointee?.pointee.DetachCurrentThread(vm) }
        }
        return made == 0 ? key : nil
    }()

    /// The environment for the calling thread, attaching it to the VM if needed.
    static func current() -> JNI? {
        guard let vm, let invoke = vm.pointee?.pointee else { return nil }
        var raw: UnsafeMutableRawPointer?
        if invoke.GetEnv(vm, &raw, JNI_VERSION_1_6) == JNI_OK, let raw {
            return JNI(env: raw.assumingMemoryBound(to: JNIEnv?.self))
        }
        var attached: UnsafeMutablePointer<JNIEnv?>?
        guard invoke.AttachCurrentThread(vm, &attached, nil) == JNI_OK, let attached else {
            log(.error, "JNI: couldn't attach a thread to the VM")
            return nil
        }
        if let detachKey { pthread_setspecific(detachKey, UnsafeRawPointer(bitPattern: 1)) }
        return JNI(env: attached)
    }

    // MARK: Local references

    /// Runs `body` inside a local reference frame, so every local reference it makes is freed after.
    func withLocalFrame<T>(capacity: Int32 = 32, _ body: () -> T?) -> T? {
        guard fns.PushLocalFrame(env, capacity) == JNI_OK else {
            _ = check("PushLocalFrame")
            return nil
        }
        defer { _ = fns.PopLocalFrame(env, nil) }
        return body()
    }

    func newGlobalRef(_ object: jobject) -> jobject? { fns.NewGlobalRef(env, object) }
    func deleteLocalRef(_ object: jobject?) { if let object { fns.DeleteLocalRef(env, object) } }

    // MARK: Exceptions

    /// Logs and clears a pending Java exception. Returns whether there was one.
    @discardableResult
    func check(_ context: @autoclosure () -> String) -> Bool {
        guard fns.ExceptionCheck(env) != 0 else { return false }
        let throwable = fns.ExceptionOccurred(env)
        fns.ExceptionClear(env)
        var description = "an exception"
        if let throwable {
            if let text = describe(throwable) { description = text }
            fns.DeleteLocalRef(env, throwable)
        }
        log(.warning, "JNI: \(context()) threw \(description)")
        return true
    }

    /// `object.toString()`, without logging anything it throws.
    private func describe(_ object: jobject) -> String? {
        guard let cls = fns.FindClass(env, "java/lang/Object") else { fns.ExceptionClear(env); return nil }
        defer { fns.DeleteLocalRef(env, cls) }
        guard let id = fns.GetMethodID(env, cls, "toString", "()Ljava/lang/String;") else { fns.ExceptionClear(env); return nil }
        let text = fns.CallObjectMethodA(env, object, id, nil)
        if fns.ExceptionCheck(env) != 0 { fns.ExceptionClear(env); return nil }
        defer { deleteLocalRef(text) }
        return string(text)
    }

    // MARK: Strings

    /// A new Java string. UTF-16, so every character survives (JNI's "UTF" calls use modified UTF-8).
    func string(_ value: String) -> jstring? {
        var units = Array(value.utf16)
        let count = units.count
        if units.isEmpty { units = [0] }
        return units.withUnsafeBufferPointer { fns.NewString(env, $0.baseAddress, jsize(count)) }
    }

    /// A Java string's contents.
    func string(_ value: jstring?) -> String? {
        guard let value else { return nil }
        let count = fns.GetStringLength(env, value)
        guard count > 0 else { return "" }
        var units = [jchar](repeating: 0, count: Int(count))
        fns.GetStringRegion(env, value, 0, count, &units)
        if check("GetStringRegion") { return nil }
        return String(decoding: units, as: UTF16.self)
    }

    /// Any `CharSequence` (or object) as text, through `toString()`.
    func text(_ object: jobject?) -> String? {
        guard let object else { return nil }
        let str = call(object, JavaClass.object, "toString", "()Ljava/lang/String;", returning: .object)?.l
        defer { deleteLocalRef(str) }
        return string(str)
    }

    // MARK: Calls

    enum ReturnType { case void, object, boolean, int, long, float }

    /// Calls an instance method. Nil when the method doesn't exist or threw (both logged).
    @discardableResult
    func call(_ object: jobject, _ cls: JavaClass, _ name: String, _ signature: String, _ args: [jvalue] = [],
              returning type: ReturnType) -> jvalue? {
        guard let id = cls.method(self, name, signature) else { return nil }
        var result = jvalue()
        args.withUnsafeBufferPointer { a in
            let p = a.baseAddress
            switch type {
            case .void: fns.CallVoidMethodA(env, object, id, p)
            case .object: result.l = fns.CallObjectMethodA(env, object, id, p)
            case .boolean: result.z = fns.CallBooleanMethodA(env, object, id, p)
            case .int: result.i = fns.CallIntMethodA(env, object, id, p)
            case .long: result.j = fns.CallLongMethodA(env, object, id, p)
            case .float: result.f = fns.CallFloatMethodA(env, object, id, p)
            }
        }
        return check("\(cls.name).\(name)") ? nil : result
    }

    /// Calls a static method. Nil when the method doesn't exist or threw (both logged).
    @discardableResult
    func callStatic(_ cls: JavaClass, _ name: String, _ signature: String, _ args: [jvalue] = [],
                    returning type: ReturnType) -> jvalue? {
        guard let ref = cls.ref(self), let id = cls.staticMethod(self, name, signature) else { return nil }
        var result = jvalue()
        args.withUnsafeBufferPointer { a in
            let p = a.baseAddress
            switch type {
            case .void: fns.CallStaticVoidMethodA(env, ref, id, p)
            case .object: result.l = fns.CallStaticObjectMethodA(env, ref, id, p)
            case .boolean: result.z = fns.CallStaticBooleanMethodA(env, ref, id, p)
            case .int: result.i = fns.CallStaticIntMethodA(env, ref, id, p)
            case .long: result.j = fns.CallStaticLongMethodA(env, ref, id, p)
            case .float: result.f = fns.CallStaticFloatMethodA(env, ref, id, p)
            }
        }
        return check("\(cls.name).\(name)") ? nil : result
    }

    /// Makes an object with the constructor of the given signature.
    func new(_ cls: JavaClass, _ signature: String, _ args: [jvalue]) -> jobject? {
        guard let ref = cls.ref(self), let id = cls.method(self, "<init>", signature) else { return nil }
        let object = args.withUnsafeBufferPointer { fns.NewObjectA(env, ref, id, $0.baseAddress) }
        return check("new \(cls.name)") ? nil : object
    }

    func intField(_ object: jobject, _ cls: JavaClass, _ name: String) -> Int32? {
        guard let id = cls.field(self, name, "I") else { return nil }
        let value = fns.GetIntField(env, object, id)
        return check("\(cls.name).\(name)") ? nil : value
    }

    func floatField(_ object: jobject, _ cls: JavaClass, _ name: String) -> Float? {
        guard let id = cls.field(self, name, "F") else { return nil }
        let value = fns.GetFloatField(env, object, id)
        return check("\(cls.name).\(name)") ? nil : value
    }

    /// An object field, as a local reference.
    func objectField(_ object: jobject, _ cls: JavaClass, _ name: String, _ signature: String) -> jobject? {
        guard let id = cls.field(self, name, signature) else { return nil }
        let value = fns.GetObjectField(env, object, id)
        return check("\(cls.name).\(name)") ? nil : value
    }

    func isInstance(_ object: jobject, of cls: JavaClass) -> Bool {
        guard let ref = cls.ref(self) else { return false }
        return fns.IsInstanceOf(env, object, ref) != 0
    }

    func staticIntField(_ cls: JavaClass, _ name: String) -> Int32? {
        guard let ref = cls.ref(self), let id = cls.staticField(self, name, "I") else { return nil }
        let value = fns.GetStaticIntField(env, ref, id)
        return check("\(cls.name).\(name)") ? nil : value
    }
}

/// A Java class, looked up once and kept as a global reference, with its method and field IDs (which
/// stay valid while the class is loaded, which the global reference ensures).
final class JavaClass {
    let name: String
    private var global: jclass?
    private var failed = false
    private var ids: [String: OpaquePointer] = [:]
    private var missing: Set<String> = []

    init(_ name: String) { self.name = name }

    /// A class already loaded (e.g. through the app's class loader, which `FindClass` doesn't use on the
    /// main thread), kept by the global reference given.
    init(_ name: String, global: jclass) {
        self.name = name
        self.global = global
    }

    func ref(_ jni: JNI) -> jclass? {
        if let global { return global }
        guard !failed else { return nil }
        guard let local = jni.fns.FindClass(jni.env, name) else {
            jni.check("FindClass(\(name))")
            failed = true
            return nil
        }
        global = jni.newGlobalRef(local)
        jni.deleteLocalRef(local)
        return global
    }

    func method(_ jni: JNI, _ method: String, _ signature: String) -> jmethodID? {
        lookup(jni, "m" + method + signature) { cls in jni.fns.GetMethodID(jni.env, cls, method, signature) }
    }

    func staticMethod(_ jni: JNI, _ method: String, _ signature: String) -> jmethodID? {
        lookup(jni, "s" + method + signature) { cls in jni.fns.GetStaticMethodID(jni.env, cls, method, signature) }
    }

    func field(_ jni: JNI, _ field: String, _ signature: String) -> jfieldID? {
        lookup(jni, "f" + field + signature) { cls in jni.fns.GetFieldID(jni.env, cls, field, signature) }
    }

    func staticField(_ jni: JNI, _ field: String, _ signature: String) -> jfieldID? {
        lookup(jni, "S" + field + signature) { cls in jni.fns.GetStaticFieldID(jni.env, cls, field, signature) }
    }

    /// An ID from the cache, or looked up; a missing member is logged once and then answered nil at once.
    private func lookup(_ jni: JNI, _ key: String, _ find: (jclass) -> OpaquePointer?) -> OpaquePointer? {
        if let id = ids[key] { return id }
        guard !missing.contains(key), let cls = ref(jni) else { return nil }
        guard let id = find(cls) else {
            jni.check("\(name): looking up \(key.dropFirst())")
            missing.insert(key)
            return nil
        }
        ids[key] = id
        return id
    }
}

/// The framework classes the services use.
extension JavaClass {
    nonisolated(unsafe) static let object = JavaClass("java/lang/Object")
    nonisolated(unsafe) static let activity = JavaClass("android/app/Activity")
    nonisolated(unsafe) static let context = JavaClass("android/content/Context")
    nonisolated(unsafe) static let window = JavaClass("android/view/Window")
    nonisolated(unsafe) static let view = JavaClass("android/view/View")
    nonisolated(unsafe) static let viewGroup = JavaClass("android/view/ViewGroup")
    nonisolated(unsafe) static let inputMethodManager = JavaClass("android/view/inputmethod/InputMethodManager")
    nonisolated(unsafe) static let windowInsets = JavaClass("android/view/WindowInsets")
    nonisolated(unsafe) static let windowInsetsType = JavaClass("android/view/WindowInsets$Type")
    nonisolated(unsafe) static let insets = JavaClass("android/graphics/Insets")
    nonisolated(unsafe) static let keyEvent = JavaClass("android/view/KeyEvent")
    nonisolated(unsafe) static let nativeActivity = JavaClass("android/app/NativeActivity")
    nonisolated(unsafe) static let inputQueue = JavaClass("android/view/InputQueue")
    nonisolated(unsafe) static let activeInputEvent = JavaClass("android/view/InputQueue$ActiveInputEvent")
    nonisolated(unsafe) static let queuedInputEvent = JavaClass("android/view/ViewRootImpl$QueuedInputEvent")
    nonisolated(unsafe) static let longSparseArray = JavaClass("android/util/LongSparseArray")
    nonisolated(unsafe) static let clipboardManager = JavaClass("android/content/ClipboardManager")
    nonisolated(unsafe) static let clipData = JavaClass("android/content/ClipData")
    nonisolated(unsafe) static let clipDataItem = JavaClass("android/content/ClipData$Item")
    nonisolated(unsafe) static let clipDescription = JavaClass("android/content/ClipDescription")
    nonisolated(unsafe) static let uri = JavaClass("android/net/Uri")
    nonisolated(unsafe) static let accessibilityManager = JavaClass("android/view/accessibility/AccessibilityManager")
    nonisolated(unsafe) static let settingsGlobal = JavaClass("android/provider/Settings$Global")
    nonisolated(unsafe) static let resources = JavaClass("android/content/res/Resources")
    nonisolated(unsafe) static let configuration = JavaClass("android/content/res/Configuration")
    nonisolated(unsafe) static let buildVersion = JavaClass("android/os/Build$VERSION")
}

enum LogPriority: Int32 { case info = 4, warning = 5, error = 6 }

func log(_ priority: LogPriority, _ message: String) {
    auk_log(priority.rawValue, "UIKit", message)
}

extension jvalue {
    init(int value: Int32) { self.init(); i = value }
    init(long value: Int64) { self.init(); j = value }
    init(float value: Float) { self.init(); f = value }
    init(object value: jobject?) { self.init(); l = value }
}
#endif
