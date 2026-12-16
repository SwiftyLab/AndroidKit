#if os(Android)
import Android
import CAndroidNDK
import UIKitPlatform

/// The window's insets from `decorView.getRootWindowInsets()` (API 30's `WindowInsets.Type`): system bars
/// plus the display cutout for the safe area, and the input method for the keyboard. They're the raw
/// insets, not what views consumed, so they're right whether or not the app is drawn edge to edge.
final class JNIWindowInsets: WindowInsetsService {
    private let context: ActivityContext
    private var masks: (safe: Int32, ime: Int32)?

    init(_ context: ActivityContext) { self.context = context }

    func currentInsets() -> SystemInsets? {
        guard let jni = JNI.current(), let masks = typeMasks(jni), let decor = context.decorView(jni) else { return nil }
        return jni.withLocalFrame {
            guard let insets = jni.call(decor, .view, "getRootWindowInsets", "()Landroid/view/WindowInsets;", returning: .object)?.l,
                  let safe = edges(jni, insets, masks.safe), let ime = edges(jni, insets, masks.ime)
            else { return nil }
            let visible = jni.call(insets, .windowInsets, "isVisible", "(I)Z", [jvalue(int: masks.ime)], returning: .boolean)?.z ?? 0
            return SystemInsets(safeArea: safe, keyboard: ime, isKeyboardVisible: visible != 0)
        }
    }

    /// `systemBars() | displayCutout()` and `ime()`.
    private func typeMasks(_ jni: JNI) -> (safe: Int32, ime: Int32)? {
        if let masks { return masks }
        let type = JavaClass.windowInsetsType
        guard let bars = jni.callStatic(type, "systemBars", "()I", returning: .int)?.i,
              let cutout = jni.callStatic(type, "displayCutout", "()I", returning: .int)?.i,
              let ime = jni.callStatic(type, "ime", "()I", returning: .int)?.i else { return nil }
        masks = (bars | cutout, ime)
        return masks
    }

    /// `insets.getInsets(mask)` as top, left, bottom, right.
    private func edges(_ jni: JNI, _ insets: jobject, _ mask: Int32) -> SIMD4<Float>? {
        guard let value = jni.call(insets, .windowInsets, "getInsets", "(I)Landroid/graphics/Insets;", [jvalue(int: mask)],
                                   returning: .object)?.l,
              let top = jni.intField(value, .insets, "top"), let left = jni.intField(value, .insets, "left"),
              let bottom = jni.intField(value, .insets, "bottom"), let right = jni.intField(value, .insets, "right")
        else { return nil }
        return SIMD4(Float(top), Float(left), Float(bottom), Float(right))
    }
}
#endif
