#if os(Android)
import Android
import CAndroidNDK
import UIKitPlatform

/// Accessibility settings and announcements. What JNI alone can reach:
/// - the screen reader: `AccessibilityManager.isTouchExplorationEnabled()` (TalkBack explores by touch);
/// - reduce motion: `Settings.Global.ANIMATOR_DURATION_SCALE` is 0 ("Remove animations");
/// - text size and bold text: `Configuration.fontScale` and, from API 31, `fontWeightAdjustment`;
/// - announcements: `View.announceForAccessibility` on the decor view.
/// Darker colors and invert colors have no public API apps may read, so they're reported off.
/// UIKit's elements reach TalkBack through `JNIAccessibilityBridge`, when the APK has its Java class.
final class JNIAccessibility: AccessibilityService {
    let context: ActivityContext
    private let bridge: JNIAccessibilityBridge?

    init(_ context: ActivityContext) {
        self.context = context
        bridge = JNIAccessibilityBridge.make(activity: context.activity)
    }

    var exposesElements: Bool { bridge?.isEnabled ?? false }

    var treeClient: (any AccessibilityTreeClient)? {
        get { bridge?.client }
        set { bridge?.client = newValue }
    }

    func update(_ tree: AccessibilityTree) { bridge?.update(tree) }
    func send(_ event: AccessibilityEvent) { bridge?.send(event) }

    func currentSettings() -> AccessibilitySettings {
        var settings = AccessibilitySettings()
        guard let jni = JNI.current() else { return settings }
        _ = jni.withLocalFrame { () -> Void? in
            if let manager = context.systemService(jni, "accessibility") {
                settings.isScreenReaderRunning = jni.call(manager, .accessibilityManager, "isTouchExplorationEnabled", "()Z",
                                                          returning: .boolean)?.z == 1
            }
            if let resolver = jni.call(context.activity, .context, "getContentResolver", "()Landroid/content/ContentResolver;",
                                       returning: .object)?.l,
               let name = jni.string("animator_duration_scale"),
               let scale = jni.callStatic(.settingsGlobal, "getFloat", "(Landroid/content/ContentResolver;Ljava/lang/String;F)F",
                                          [jvalue(object: resolver), jvalue(object: name), jvalue(float: 1)], returning: .float)?.f {
                settings.isReduceMotionEnabled = scale == 0
            }
            if let resources = jni.call(context.activity, .context, "getResources", "()Landroid/content/res/Resources;",
                                        returning: .object)?.l,
               let configuration = jni.call(resources, .resources, "getConfiguration", "()Landroid/content/res/Configuration;",
                                            returning: .object)?.l {
                if let scale = jni.floatField(configuration, .configuration, "fontScale"), scale > 0 { settings.fontScale = scale }
                if context.sdkLevel >= 31, let weight = jni.intField(configuration, .configuration, "fontWeightAdjustment") {
                    // The bold text setting adds 300. Devices can add less on their own, which isn't bold text.
                    // Configuration.FONT_WEIGHT_ADJUSTMENT_UNDEFINED is Integer.MAX_VALUE.
                    settings.isBoldTextEnabled = weight >= 300 && weight != Int32.max
                }
            }
            return nil
        }
        return settings
    }

    func announce(_ text: String) {
        guard let jni = JNI.current(), let decor = context.decorView(jni) else { return }
        _ = jni.withLocalFrame { () -> Void? in
            guard let string = jni.string(text) else { return nil }
            jni.call(decor, .view, "announceForAccessibility", "(Ljava/lang/CharSequence;)V", [jvalue(object: string)], returning: .void)
            return nil
        }
    }
}
#endif
