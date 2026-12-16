#if os(Android)
import Android
import CAndroidNDK
import UIKitPlatform

/// The rest of `UIAccessibility`'s status, as far as an app may read it:
/// - running services: `Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES` names Switch Access, the
///   Accessibility Menu (Android's AssistiveTouch) and Select to Speak (Speak Screen and Speak Selection);
/// - color correction (`accessibility_display_daltonizer_enabled`, grayscale when its mode is 0), color
///   inversion, high contrast text and mono audio, from the secure and system settings that hold them
///   (a setting the system won't let the app read counts as off);
/// - captions: `CaptioningManager.isEnabled()`;
/// - screen pinning: `ActivityManager.getLockTaskModeState()`, and `Activity.startLockTask()` when
///   `DevicePolicyManager.isLockTaskPermitted` allows it without asking the user.
extension JNIAccessibility: AccessibilityStatusService {
    func currentStatus() -> AccessibilityStatus {
        var status = AccessibilityStatus()
        guard let jni = JNI.current() else { return status }
        _ = jni.withLocalFrame { () -> Void? in
            guard let resolver = jni.call(context.activity, .context, "getContentResolver", "()Landroid/content/ContentResolver;",
                                          returning: .object)?.l else { return nil }
            let services = (secureString(jni, resolver, "enabled_accessibility_services") ?? "").lowercased()
            status.isSwitchControlRunning = services.contains("switchaccess")
            status.isAssistiveTouchRunning = services.contains("accessibilitymenu")
            status.isSpeakScreenEnabled = services.contains("selecttospeak")
            if secureInt(jni, resolver, "accessibility_display_daltonizer_enabled") == 1 {
                // AccessibilityManager.DALTONIZER_SIMULATE_MONOCHROMACY is 0; the others correct a color deficiency.
                // Until the user picks a mode the key is unset (read as -1), and Android uses deuteranomaly (12).
                let mode = Self.daltonizerMode(secureInt(jni, resolver, "accessibility_display_daltonizer"))
                status.isGrayscaleEnabled = mode == 0
                status.isDifferentiateWithoutColorEnabled = mode > 0
            }
            status.isInvertColorsEnabled = secureInt(jni, resolver, "accessibility_display_inversion_enabled") == 1
            status.isHighContrastTextEnabled = secureInt(jni, resolver, "high_text_contrast_enabled") == 1
            if let name = jni.string("master_mono"),
               let mono = jni.callStatic(.axSettingsSystem, "getInt", "(Landroid/content/ContentResolver;Ljava/lang/String;I)I",
                                         [jvalue(object: resolver), jvalue(object: name), jvalue(int: 0)], returning: .int)?.i {
                status.isMonoAudioEnabled = mono == 1
            }
            if let captioning = context.systemService(jni, "captioning") {
                status.isClosedCaptioningEnabled = jni.call(captioning, .axCaptioningManager, "isEnabled", "()Z", returning: .boolean)?.z == 1
            }
            if let activity = context.systemService(jni, "activity") {
                // ActivityManager.LOCK_TASK_MODE_NONE is 0; pinned (2) and locked (1) both count.
                status.isScreenPinned = (jni.call(activity, .axActivityManager, "getLockTaskModeState", "()I", returning: .int)?.i ?? 0) != 0
            }
            return nil
        }
        return status
    }

    func setScreenPinned(_ pinned: Bool) -> Bool {
        guard let jni = JNI.current() else { return false }
        return jni.withLocalFrame { () -> Bool? in
            if pinned {
                // Only a task a device owner allowed pins without asking the user, as Guided Access starts on
                // a supervised iPhone only.
                guard let policy = context.systemService(jni, "device_policy"),
                      let package = jni.call(context.activity, .context, "getPackageName", "()Ljava/lang/String;", returning: .object)?.l,
                      jni.call(policy, .axDevicePolicyManager, "isLockTaskPermitted", "(Ljava/lang/String;)Z",
                               [jvalue(object: package)], returning: .boolean)?.z == 1 else { return false }
                return jni.call(context.activity, .activity, "startLockTask", "()V", returning: .void) != nil
            }
            guard currentStatus().isScreenPinned else { return false }
            return jni.call(context.activity, .activity, "stopLockTask", "()V", returning: .void) != nil
        } ?? false
    }

    /// The color correction mode, with Android's default (deuteranomaly) for an unset or unreadable key.
    static func daltonizerMode(_ raw: Int32?) -> Int32 {
        guard let raw, raw >= 0 else { return 12 }
        return raw
    }

    private func secureString(_ jni: JNI, _ resolver: jobject, _ key: String) -> String? {
        guard let name = jni.string(key),
              let value = jni.callStatic(.axSettingsSecure, "getString", "(Landroid/content/ContentResolver;Ljava/lang/String;)Ljava/lang/String;",
                                         [jvalue(object: resolver), jvalue(object: name)], returning: .object)?.l else { return nil }
        return jni.string(value)
    }

    private func secureInt(_ jni: JNI, _ resolver: jobject, _ key: String) -> Int32? {
        guard let name = jni.string(key) else { return nil }
        return jni.callStatic(.axSettingsSecure, "getInt", "(Landroid/content/ContentResolver;Ljava/lang/String;I)I",
                              [jvalue(object: resolver), jvalue(object: name), jvalue(int: -1)], returning: .int)?.i
    }
}

extension JavaClass {
    nonisolated(unsafe) static let axSettingsSecure = JavaClass("android/provider/Settings$Secure")
    nonisolated(unsafe) static let axSettingsSystem = JavaClass("android/provider/Settings$System")
    nonisolated(unsafe) static let axCaptioningManager = JavaClass("android/view/accessibility/CaptioningManager")
    nonisolated(unsafe) static let axActivityManager = JavaClass("android/app/ActivityManager")
    nonisolated(unsafe) static let axDevicePolicyManager = JavaClass("android/app/admin/DevicePolicyManager")
}
#endif
