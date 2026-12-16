#if os(Android)
import Android
import CAndroidNDK
import UIKitPlatform

/// The system bars a view controller's preferences reach (see `SystemBarsService`):
///
/// - The status and navigation bars: `WindowInsetsController.hide`/`show` with `statusBars()` and
///   `navigationBars()` (Android 11 and later; a hidden bar comes back for a moment on a swipe,
///   `BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE`), else the decor view's `SYSTEM_UI_FLAG_FULLSCREEN`,
///   `SYSTEM_UI_FLAG_HIDE_NAVIGATION` and `SYSTEM_UI_FLAG_IMMERSIVE_STICKY`.
/// - Gesture exclusion: `View.setSystemGestureExclusionRects` on the decor view (Android 10 and later), a
///   48 dp strip along each excluded side. Android honours at most 200 dp of each edge, from the bottom.
/// - The input click: `AudioManager.playSoundEffect(FX_KEY_CLICK)`, which follows the touch sounds setting.
public final class JNISystemBars: SystemBarsService {
    private let context: ActivityContext
    private var statusHidden = false
    private var navigationHidden = false
    nonisolated(unsafe) private static let cache = PerActivityCache<JNISystemBars?>()

    /// The service for an activity, made once per activity.
    public static func forActivity(_ activity: UnsafeMutablePointer<ANativeActivity>) -> JNISystemBars? {
        cache.service(for: activity) { JNISystemBars(activity: activity) }
    }

    init?(activity: UnsafeMutablePointer<ANativeActivity>) {
        guard let vm = activity.pointee.vm, let object = activity.pointee.clazz else { return nil }
        if JNI.vm == nil { JNI.vm = vm }
        context = ActivityContext(activity: object)
    }

    public func setStatusBarHidden(_ hidden: Bool) {
        statusHidden = hidden
        apply(types: 1 /* WindowInsets.Type.statusBars() */, hidden: hidden)
    }

    public func setNavigationBarHidden(_ hidden: Bool) {
        navigationHidden = hidden
        apply(types: 2 /* WindowInsets.Type.navigationBars() */, hidden: hidden)
    }

    private func apply(types: Int32, hidden: Bool) {
        guard let jni = JNI.current() else { return }
        _ = jni.withLocalFrame(capacity: 8) { () -> Bool? in
            if context.sdkLevel >= 30 {
                guard let window = jni.call(context.activity, .activity, "getWindow", "()Landroid/view/Window;", returning: .object)?.l,
                      let controller = jni.call(window, .window, "getInsetsController", "()Landroid/view/WindowInsetsController;",
                                                returning: .object)?.l
                else { return false }
                // BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE while either bar is hidden, so a swipe shows the bars for a
                // moment and they hide again (with the default behavior a swipe would bring a hidden status bar
                // back for good, against the app's preference); the default behavior otherwise.
                let behavior: Int32 = statusHidden || navigationHidden ? 2 : 1
                jni.call(controller, .windowInsetsControllerBars, "setSystemBarsBehavior", "(I)V", [jvalue(int: behavior)], returning: .void)
                jni.call(controller, .windowInsetsControllerBars, hidden ? "hide" : "show", "(I)V", [jvalue(int: types)], returning: .void)
                return true
            }
            guard let decor = context.decorView(jni),
                  let flags = jni.call(decor, .view, "getSystemUiVisibility", "()I", returning: .int)?.i
            else { return false }
            let fullscreen: Int32 = 0x4, hideNavigation: Int32 = 0x2, immersiveSticky: Int32 = 0x1000
            var wanted = flags & ~(fullscreen | hideNavigation | immersiveSticky)
            if statusHidden { wanted |= fullscreen | immersiveSticky }
            if navigationHidden { wanted |= hideNavigation | immersiveSticky }
            if wanted != flags { jni.call(decor, .view, "setSystemUiVisibility", "(I)V", [jvalue(int: wanted)], returning: .void) }
            return true
        }
    }

    public func setSystemGestureExclusion(left: Bool, right: Bool) {
        guard context.sdkLevel >= 29, let jni = JNI.current() else { return }
        _ = jni.withLocalFrame(capacity: 16) { () -> Bool? in
            guard let decor = context.decorView(jni),
                  let list = jni.new(.arrayListBars, "()V", []),
                  let width = jni.call(decor, .view, "getWidth", "()I", returning: .int)?.i,
                  let height = jni.call(decor, .view, "getHeight", "()I", returning: .int)?.i
            else { return false }
            var strip: Int32 = 144
            if let resources = jni.call(context.activity, .context, "getResources", "()Landroid/content/res/Resources;", returning: .object)?.l,
               let metrics = jni.call(resources, .resources, "getDisplayMetrics", "()Landroid/util/DisplayMetrics;", returning: .object)?.l,
               let density = jni.floatField(metrics, .displayMetricsBars, "density") {
                strip = Int32((48 * density).rounded())
            }
            var rects: [(Int32, Int32, Int32, Int32)] = []
            if left { rects.append((0, 0, strip, height)) }
            if right { rects.append((width - strip, 0, width, height)) }
            for (l, t, r, b) in rects {
                guard let rect = jni.new(.rectBars, "(IIII)V", [jvalue(int: l), jvalue(int: t), jvalue(int: r), jvalue(int: b)]) else { continue }
                jni.call(list, .arrayListBars, "add", "(Ljava/lang/Object;)Z", [jvalue(object: rect)], returning: .boolean)
            }
            jni.call(decor, .view, "setSystemGestureExclusionRects", "(Ljava/util/List;)V", [jvalue(object: list)], returning: .void)
            return true
        }
    }

    public func playInputClick() {
        guard let jni = JNI.current() else { return }
        _ = jni.withLocalFrame(capacity: 4) { () -> Bool? in
            guard let audio = context.systemService(jni, "audio") else { return false }
            jni.call(audio, .audioManager, "playSoundEffect", "(I)V", [jvalue(int: 0 /* FX_KEY_CLICK */)], returning: .void)
            return true
        }
    }
}

extension JavaClass {
    nonisolated(unsafe) static let windowInsetsControllerBars = JavaClass("android/view/WindowInsetsController")
    nonisolated(unsafe) static let arrayListBars = JavaClass("java/util/ArrayList")
    nonisolated(unsafe) static let rectBars = JavaClass("android/graphics/Rect")
    nonisolated(unsafe) static let displayMetricsBars = JavaClass("android/util/DisplayMetrics")
    nonisolated(unsafe) static let audioManager = JavaClass("android/media/AudioManager")
}
#endif
