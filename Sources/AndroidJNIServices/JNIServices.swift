#if os(Android)
import Android
import CAndroidNDK
import UIKitPlatform

/// The platform services that need Android's framework (Java) APIs, called through JNI on the
/// activity object that NativeActivity hands to native code (`ANativeActivity.clazz`). The exceptions are
/// two small Java classes an app packages: the accessibility bridge, which shows UIKit's elements to TalkBack
/// (see AccessibilityBridge.swift), and the text input bridge, which gives the input method an input
/// connection (see TextInputBridge.swift). Without them everything else still works with
/// `android:hasCode="false"`, and the input method sends key events only.
///
/// Everything runs on the main thread, as NativeActivity's callbacks and UIKit do.
public final class JNIServices: PlatformServices {
    public let windowInsets: (any WindowInsetsService)?
    public let textInput: (any TextInputService)?
    public let pasteboard: (any PasteboardService)?
    public let accessibility: (any AccessibilityService)?
    public let haptics: (any HapticsService)?
    /// Device, battery, display, URLs and the launching intent (System.swift).
    public let system: (any SystemService)?

    /// Connects to the activity's VM; nil when JNI or the framework classes aren't reachable.
    public init?(activity: UnsafeMutablePointer<ANativeActivity>) {
        guard let vm = activity.pointee.vm, let object = activity.pointee.clazz else { return nil }
        JNI.vm = vm
        guard let jni = JNI.current(), JavaClass.activity.ref(jni) != nil else {
            log(.error, "JNI services unavailable: no JNI environment or no android.app.Activity")
            return nil
        }
        let context = ActivityContext(activity: object)
        windowInsets = JNIWindowInsets(context)
        textInput = JNITextInput(context)
        pasteboard = JNIClipboard(context)
        accessibility = JNIAccessibility(context)
        haptics = JNIHaptics(context)
        system = JNISystem(context)
        log(.info, "JNI services: insets, keyboard and key characters, clipboard, accessibility, haptics, system (API \(context.sdkLevel))")
    }

    /// Forgets the services made for an activity that is gone (those outside `PlatformServices`, which are made
    /// on first use and kept by the activity's address).
    public static func activityDestroyed() {
        PerActivityCaches.activityDestroyed()
    }
}

/// The activity and the framework objects the services share, kept as global references.
final class ActivityContext {
    /// NativeActivity's global reference to the activity, valid while it lives.
    let activity: jobject
    private var decor: jobject?
    private var services: [String: jobject] = [:]
    private(set) lazy var sdkLevel: Int32 = {
        guard let jni = JNI.current() else { return 30 }
        return jni.staticIntField(JavaClass.buildVersion, "SDK_INT") ?? 30
    }()

    init(activity: jobject) { self.activity = activity }

    deinit {
        guard let jni = JNI.current() else { return }
        for ref in [decor] + services.values.map(Optional.some) { if let ref { jni.fns.DeleteGlobalRef(jni.env, ref) } }
    }

    /// `activity.getWindow().getDecorView()`, the view the window's insets and announcements go through.
    func decorView(_ jni: JNI) -> jobject? {
        if let decor { return decor }
        return jni.withLocalFrame {
            guard let window = jni.call(activity, .activity, "getWindow", "()Landroid/view/Window;", returning: .object)?.l,
                  let view = jni.call(window, .window, "getDecorView", "()Landroid/view/View;", returning: .object)?.l
            else { return nil }
            decor = jni.newGlobalRef(view)
            return decor
        }
    }

    /// `activity.getSystemService(name)`, e.g. "clipboard".
    func systemService(_ jni: JNI, _ name: String) -> jobject? {
        if let service = services[name] { return service }
        return jni.withLocalFrame {
            guard let jname = jni.string(name),
                  let service = jni.call(activity, .context, "getSystemService", "(Ljava/lang/String;)Ljava/lang/Object;",
                                         [jvalue(object: jname)], returning: .object)?.l,
                  let global = jni.newGlobalRef(service) else { return nil }
            services[name] = global
            return global
        }
    }
}
#endif
