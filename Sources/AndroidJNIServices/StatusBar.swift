#if os(Android)
import Android
import CAndroidNDK
import UIKitPlatform

/// The status bar's content color: `WindowInsetsController.setSystemBarsAppearance` with
/// `APPEARANCE_LIGHT_STATUS_BARS` (Android 11 and later), else the decor view's
/// `SYSTEM_UI_FLAG_LIGHT_STATUS_BAR`. Android's "light status bar" is one with dark content.
public final class JNIStatusBar: StatusBarService {
    private let context: ActivityContext
    nonisolated(unsafe) private static let cache = PerActivityCache<JNIStatusBar?>()

    /// The service for an activity, made once per activity.
    public static func forActivity(_ activity: UnsafeMutablePointer<ANativeActivity>) -> JNIStatusBar? {
        cache.service(for: activity) { JNIStatusBar(activity: activity) }
    }

    init?(activity: UnsafeMutablePointer<ANativeActivity>) {
        guard let vm = activity.pointee.vm, let object = activity.pointee.clazz else { return nil }
        if JNI.vm == nil { JNI.vm = vm }
        context = ActivityContext(activity: object)
    }

    public func setStatusBarContent(light: Bool) {
        guard let jni = JNI.current() else { return }
        _ = jni.withLocalFrame(capacity: 8) { () -> Bool? in
            if context.sdkLevel >= 30 {
                let lightStatusBars: Int32 = 8 // WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
                guard let window = jni.call(context.activity, .activity, "getWindow", "()Landroid/view/Window;", returning: .object)?.l,
                      let controller = jni.call(window, .window, "getInsetsController", "()Landroid/view/WindowInsetsController;",
                                                returning: .object)?.l
                else { return false }
                jni.call(controller, .windowInsetsController, "setSystemBarsAppearance", "(II)V",
                         [jvalue(int: light ? 0 : lightStatusBars), jvalue(int: lightStatusBars)], returning: .void)
                return true
            }
            let lightStatusBar: Int32 = 0x2000 // View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
            guard let decor = context.decorView(jni),
                  let flags = jni.call(decor, .view, "getSystemUiVisibility", "()I", returning: .int)?.i
            else { return false }
            let wanted = light ? flags & ~lightStatusBar : flags | lightStatusBar
            if wanted != flags { jni.call(decor, .view, "setSystemUiVisibility", "(I)V", [jvalue(int: wanted)], returning: .void) }
            return true
        }
    }
}

extension JavaClass {
    nonisolated(unsafe) static let windowInsetsController = JavaClass("android/view/WindowInsetsController")
}
#endif
