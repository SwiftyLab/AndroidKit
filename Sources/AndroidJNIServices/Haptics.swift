#if os(Android)
import Android
import CAndroidNDK
import UIKitPlatform

extension JNIServices: HapticsProviding {}

/// UIKit's feedback generators on Android's haptics:
/// - `View.performHapticFeedback` on the decor view, with the `HapticFeedbackConstants` closest to each iOS
///   effect (API 30 and later have CONFIRM and REJECT; API 34 adds the segment ticks). It needs no
///   permission and follows the user's "touch feedback" setting, as iOS follows its system haptics switch.
/// - An impact with less than full intensity uses a `VibrationEffect` composition (`PRIMITIVE_CLICK`,
///   `PRIMITIVE_TICK` or `PRIMITIVE_THUD`, scaled), where the vibrator supports the primitive.
/// - When the view declines (haptic feedback off for the view, or no window yet), it falls back to
///   `Vibrator.vibrate` with a predefined `VibrationEffect` (click, tick, heavy click, double click), which
///   needs the app's manifest to request `android.permission.VIBRATE`.
final class JNIHaptics: HapticsService {
    private let context: ActivityContext

    init(_ context: ActivityContext) { self.context = context }

    // android.view.HapticFeedbackConstants
    private static let longPress: Int32 = 0, virtualKey: Int32 = 1, keyboardTap: Int32 = 3, clockTick: Int32 = 4
    private static let contextClick: Int32 = 6, textHandleMove: Int32 = 9, confirm: Int32 = 16, reject: Int32 = 17
    private static let segmentFrequentTick: Int32 = 27
    // android.os.VibrationEffect
    private static let effectClick: Int32 = 0, effectDoubleClick: Int32 = 1, effectTick: Int32 = 2, effectHeavyClick: Int32 = 5
    // android.os.VibrationEffect.Composition
    private static let primitiveClick: Int32 = 1, primitiveThud: Int32 = 3, primitiveTick: Int32 = 7

    @discardableResult
    func perform(_ feedback: HapticFeedback) -> Bool {
        guard let jni = JNI.current() else { return false }
        return jni.withLocalFrame { () -> Bool? in
            if case .impact(let style, let intensity) = feedback, intensity < 0.99, composed(jni, style: style, intensity: intensity) {
                return true
            }
            if let decor = context.decorView(jni),
               jni.call(decor, .view, "performHapticFeedback", "(I)Z", [jvalue(int: constant(for: feedback))], returning: .boolean)?.z == 1 {
                return true
            }
            return predefined(jni, effect: effect(for: feedback))
        } ?? false
    }

    private func constant(for feedback: HapticFeedback) -> Int32 {
        switch feedback {
        case .impact(let style, _):
            switch style {
            case 0: return Self.clockTick          // light
            case 3: return Self.keyboardTap        // soft
            case 4: return Self.virtualKey         // rigid
            case 2: return Self.longPress          // heavy
            default: return Self.contextClick      // medium
            }
        case .selection:
            return context.sdkLevel >= 34 ? Self.segmentFrequentTick : Self.textHandleMove
        case .notification(let type):
            switch type {
            case 0: return Self.confirm            // success
            case 2: return Self.reject             // error
            default: return Self.longPress         // warning
            }
        }
    }

    private func effect(for feedback: HapticFeedback) -> Int32 {
        switch feedback {
        case .impact(let style, _): return style == 2 || style == 4 ? Self.effectHeavyClick : style == 0 || style == 3 ? Self.effectTick : Self.effectClick
        case .selection: return Self.effectTick
        case .notification(let type): return type == 0 ? Self.effectClick : Self.effectDoubleClick
        }
    }

    /// The system vibrator (`Vibrator`), or nil when the device has none.
    private func vibrator(_ jni: JNI) -> jobject? {
        guard let vibrator = context.systemService(jni, "vibrator"),
              jni.call(vibrator, .vibrator, "hasVibrator", "()Z", returning: .boolean)?.z == 1 else { return nil }
        return vibrator
    }

    /// An impact at less than full strength, as a scaled composition primitive.
    private func composed(_ jni: JNI, style: Int, intensity: Float) -> Bool {
        guard let vibrator = vibrator(jni) else { return false }
        let primitive = style == 2 || style == 4 ? Self.primitiveThud : style == 0 || style == 3 ? Self.primitiveTick : Self.primitiveClick
        guard jni.call(vibrator, .vibrator, "areAllPrimitivesSupported", "([I)Z", [jvalue(object: intArray(jni, [primitive]))],
                       returning: .boolean)?.z == 1,
              let composition = jni.callStatic(.vibrationEffect, "startComposition", "()Landroid/os/VibrationEffect$Composition;",
                                               returning: .object)?.l,
              jni.call(composition, .vibrationComposition, "addPrimitive", "(IF)Landroid/os/VibrationEffect$Composition;",
                       [jvalue(int: primitive), jvalue(float: max(0, min(1, intensity)))], returning: .object) != nil,
              let effect = jni.call(composition, .vibrationComposition, "compose", "()Landroid/os/VibrationEffect;", returning: .object)?.l
        else { return false }
        return jni.call(vibrator, .vibrator, "vibrate", "(Landroid/os/VibrationEffect;)V", [jvalue(object: effect)], returning: .void) != nil
    }

    private func predefined(_ jni: JNI, effect id: Int32) -> Bool {
        guard let vibrator = vibrator(jni),
              let effect = jni.callStatic(.vibrationEffect, "createPredefined", "(I)Landroid/os/VibrationEffect;", [jvalue(int: id)],
                                          returning: .object)?.l else { return false }
        return jni.call(vibrator, .vibrator, "vibrate", "(Landroid/os/VibrationEffect;)V", [jvalue(object: effect)], returning: .void) != nil
    }

    private func intArray(_ jni: JNI, _ values: [Int32]) -> jobject? {
        guard let array = jni.fns.NewIntArray(jni.env, jsize(values.count)) else { return nil }
        values.withUnsafeBufferPointer { jni.fns.SetIntArrayRegion(jni.env, array, 0, jsize(values.count), $0.baseAddress) }
        return array
    }
}

extension JavaClass {
    nonisolated(unsafe) static let vibrator = JavaClass("android/os/Vibrator")
    nonisolated(unsafe) static let vibrationEffect = JavaClass("android/os/VibrationEffect")
    nonisolated(unsafe) static let vibrationComposition = JavaClass("android/os/VibrationEffect$Composition")
}
#endif
