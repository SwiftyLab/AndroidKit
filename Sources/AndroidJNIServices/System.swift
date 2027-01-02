#if os(Android)
import Android
import CAndroidNDK
import UIKitPlatform

extension JNIServices: SystemServicesProviding {}

/// The device and app environment through the framework's Java APIs:
/// - device details from `Build`, `Build.VERSION` and `Settings.Global.DEVICE_NAME`;
/// - the battery from the sticky `ACTION_BATTERY_CHANGED` intent (`registerReceiver(null, filter)`);
/// - the display's rotation and refresh rate from `Activity.getDisplay()`;
/// - brightness and keep-screen-on through the window's `LayoutParams` and flags;
/// - the requested orientation through `Activity.setRequestedOrientation`;
/// - URLs and the app's settings page through `startActivity`, and `PackageManager.resolveActivity`;
/// - the launching intent (`getIntent()`), and dynamic launcher shortcuts through `ShortcutManager`;
/// - night mode and the layout direction from the activity's `Configuration`;
/// - the device's colors from the `android.R.color.system_*` resources.
final class JNISystem: SystemService {
    private let context: ActivityContext
    /// The last intent `takeLaunchIntent` returned (a global reference), so the same one isn't returned again.
    /// It outlives the service: a recreated activity (a configuration change the manifest doesn't handle) gets
    /// new services but the same intent object, which mustn't deliver its URL twice.
    nonisolated(unsafe) private static var lastIntent: jobject?

    /// The extra a dynamic shortcut's intent carries its type in.
    static let shortcutExtra = "com.soumyamahunt.uikit.shortcutType"

    init(_ context: ActivityContext) { self.context = context }

    // MARK: Device

    private(set) lazy var device: DeviceDetails = {
        guard let jni = JNI.current() else { return DeviceDetails(name: "Android", model: "Android", systemVersion: "", apiLevel: 0) }
        return jni.withLocalFrame {
            let model = staticString(jni, .build, "MODEL") ?? "Android"
            let manufacturer = staticString(jni, .build, "MANUFACTURER") ?? ""
            let release = staticString(jni, .buildVersion, "RELEASE") ?? ""
            var name = model
            if let resolver = contentResolver(jni), let key = jni.string("device_name"),
               let value = jni.callStatic(.settingsGlobal, "getString", "(Landroid/content/ContentResolver;Ljava/lang/String;)Ljava/lang/String;",
                                          [jvalue(object: resolver), jvalue(object: key)], returning: .object)?.l,
               let text = jni.string(value), !text.isEmpty {
                name = text
            }
            return DeviceDetails(name: name, model: model, manufacturer: manufacturer, systemVersion: release,
                                 apiLevel: Int(context.sdkLevel))
        } ?? DeviceDetails(name: "Android", model: "Android", systemVersion: "", apiLevel: Int(context.sdkLevel))
    }()

    private func staticString(_ jni: JNI, _ cls: JavaClass, _ name: String) -> String? {
        guard let ref = cls.ref(jni), let id = cls.staticField(jni, name, "Ljava/lang/String;") else { return nil }
        let value = jni.fns.GetStaticObjectField(jni.env, ref, id)
        if jni.check("\(cls.name).\(name)") { return nil }
        defer { jni.deleteLocalRef(value) }
        return jni.string(value)
    }

    private func contentResolver(_ jni: JNI) -> jobject? {
        jni.call(context.activity, .context, "getContentResolver", "()Landroid/content/ContentResolver;", returning: .object)?.l
    }

    // MARK: Appearance

    /// Night mode and the layout direction, from the activity's resources. The NDK's
    /// `AConfiguration_fromAssetManager` can't serve here: after a configuration change the activity's
    /// resources move to another asset manager, and the one NativeActivity handed out keeps the old values.
    func systemAppearance() -> SystemAppearance? {
        guard let jni = JNI.current() else { return nil }
        return jni.withLocalFrame {
            guard let resources = jni.call(context.activity, .context, "getResources", "()Landroid/content/res/Resources;", returning: .object)?.l,
                  let configuration = jni.call(resources, .resources, "getConfiguration", "()Landroid/content/res/Configuration;",
                                               returning: .object)?.l,
                  let uiMode = jni.intField(configuration, .configuration, "uiMode") else { return nil }
            let direction = jni.call(configuration, .configuration, "getLayoutDirection", "()I", returning: .int)?.i ?? 0
            // Configuration.UI_MODE_NIGHT_MASK 0x30, UI_MODE_NIGHT_YES 0x20; View.LAYOUT_DIRECTION_RTL 1.
            return SystemAppearance(isDark: uiMode & 0x30 == 0x20, isRightToLeft: direction == 1)
        }
    }

    // MARK: Colors

    /// The resource IDs of `android.R.color`'s fields, which don't change while the process runs; 0 for a missing one.
    nonisolated(unsafe) private static var colorIDs: [String: Int32] = [:]

    /// From the activity's resources, which Android replaces when the colors change.
    func deviceColors() -> DeviceColors? {
        let apiLevel = Int(context.sdkLevel)
        guard apiLevel >= 31, let jni = JNI.current() else { return nil }
        return jni.withLocalFrame {
            guard let resources = jni.call(context.activity, .context, "getResources", "()Landroid/content/res/Resources;", returning: .object)?.l
            else { return nil }
            return DeviceColorRoles.colors(apiLevel: apiLevel) { name in
                let id = Self.colorIDs[name] ?? jni.staticIntField(.color, name) ?? 0
                Self.colorIDs[name] = id
                guard id != 0, let color = jni.call(resources, .resources, "getColor", "(ILandroid/content/res/Resources$Theme;)I",
                                                    [jvalue(int: id), jvalue(object: nil)], returning: .int)?.i else { return nil }
                return UInt32(bitPattern: color)
            }
        }
    }

    // MARK: Battery

    func battery() -> BatteryStatus? {
        guard let jni = JNI.current() else { return nil }
        return jni.withLocalFrame {
            guard let action = jni.string("android.intent.action.BATTERY_CHANGED"),
                  let filter = jni.new(.intentFilter, "(Ljava/lang/String;)V", [jvalue(object: action)]),
                  let intent = jni.call(context.activity, .context, "registerReceiver",
                                        "(Landroid/content/BroadcastReceiver;Landroid/content/IntentFilter;)Landroid/content/Intent;",
                                        [jvalue(object: nil), jvalue(object: filter)], returning: .object)?.l else { return nil }
            func extra(_ name: String) -> Int32 {
                guard let key = jni.string(name) else { return -1 }
                return jni.call(intent, .intent, "getIntExtra", "(Ljava/lang/String;I)I", [jvalue(object: key), jvalue(int: -1)],
                                returning: .int)?.i ?? -1
            }
            let level = extra("level"), scale = extra("scale"), status = extra("status"), plugged = extra("plugged")
            let fraction: Float = level >= 0 && scale > 0 ? Float(level) / Float(scale) : -1
            // BatteryManager: BATTERY_STATUS_CHARGING 2, FULL 5; EXTRA_PLUGGED is 0 on battery.
            let state: BatteryChargeState
            if status < 0 && plugged < 0 { state = .unknown }
            else if plugged <= 0 && status != 2 { state = .unplugged }
            else if status == 5 || fraction >= 1 { state = .full }
            else { state = .charging }
            return BatteryStatus(level: fraction, state: state)
        }
    }

    // MARK: Display

    private func display(_ jni: JNI) -> jobject? {
        jni.call(context.activity, .activity, "getDisplay", "()Landroid/view/Display;", returning: .object)?.l
    }

    func displayRotation() -> Int? {
        guard let jni = JNI.current() else { return nil }
        return jni.withLocalFrame {
            guard let display = display(jni), let rotation = jni.call(display, .display, "getRotation", "()I", returning: .int)?.i
            else { return nil }
            return Int(rotation)
        }
    }

    func refreshRate() -> Float? {
        guard let jni = JNI.current() else { return nil }
        return jni.withLocalFrame {
            guard let display = display(jni) else { return nil }
            return jni.call(display, .display, "getRefreshRate", "()F", returning: .float)?.f
        }
    }

    // MARK: Window

    private func window(_ jni: JNI) -> jobject? {
        jni.call(context.activity, .activity, "getWindow", "()Landroid/view/Window;", returning: .object)?.l
    }

    var screenBrightness: Float? {
        guard let jni = JNI.current() else { return nil }
        return jni.withLocalFrame {
            if let window = window(jni),
               let attributes = jni.call(window, .window, "getAttributes", "()Landroid/view/WindowManager$LayoutParams;", returning: .object)?.l,
               let value = jni.floatField(attributes, .layoutParams, "screenBrightness"), value >= 0 {
                return value
            }
            // BRIGHTNESS_OVERRIDE_NONE: the system's setting, 0...255.
            guard let resolver = contentResolver(jni), let key = jni.string("screen_brightness"),
                  let value = jni.callStatic(.settingsSystem, "getInt", "(Landroid/content/ContentResolver;Ljava/lang/String;I)I",
                                             [jvalue(object: resolver), jvalue(object: key), jvalue(int: -1)], returning: .int)?.i,
                  value >= 0 else { return nil }
            return min(1, Float(value) / 255)
        }
    }

    func setScreenBrightness(_ value: Float?) {
        guard let jni = JNI.current() else { return }
        _ = jni.withLocalFrame { () -> Void? in
            guard let window = window(jni),
                  let attributes = jni.call(window, .window, "getAttributes", "()Landroid/view/WindowManager$LayoutParams;", returning: .object)?.l,
                  let id = JavaClass.layoutParams.field(jni, "screenBrightness", "F") else { return nil }
            jni.fns.SetFloatField(jni.env, attributes, id, value.map { min(max($0, 0), 1) } ?? -1)
            jni.call(window, .window, "setAttributes", "(Landroid/view/WindowManager$LayoutParams;)V", [jvalue(object: attributes)], returning: .void)
            return nil
        }
    }

    func setKeepScreenOn(_ on: Bool) {
        guard let jni = JNI.current() else { return }
        _ = jni.withLocalFrame { () -> Void? in
            guard let window = window(jni) else { return nil }
            // WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
            jni.call(window, .window, on ? "addFlags" : "clearFlags", "(I)V", [jvalue(int: 0x80)], returning: .void)
            return nil
        }
    }

    func setRequestedOrientation(_ orientation: RequestedOrientation) {
        guard let jni = JNI.current() else { return }
        jni.call(context.activity, .activity, "setRequestedOrientation", "(I)V", [jvalue(int: orientation.rawValue)], returning: .void)
    }

    // MARK: URLs

    private func parse(_ jni: JNI, _ url: String) -> jobject? {
        guard let string = jni.string(url) else { return nil }
        return jni.callStatic(.uri, "parse", "(Ljava/lang/String;)Landroid/net/Uri;", [jvalue(object: string)], returning: .object)?.l
    }

    /// The intent iOS's `open(_:)` stands for: dial for tel:, compose for mailto: and sms:, else view.
    private func viewIntent(_ jni: JNI, _ url: String) -> jobject? {
        let scheme = url.split(separator: ":", maxSplits: 1).first.map { $0.lowercased() } ?? ""
        let action: String
        switch scheme {
        case "tel": action = "android.intent.action.DIAL"
        case "mailto", "sms", "smsto": action = "android.intent.action.SENDTO"
        default: action = "android.intent.action.VIEW"
        }
        guard let uri = parse(jni, url), let name = jni.string(action) else { return nil }
        return jni.new(.intent, "(Ljava/lang/String;Landroid/net/Uri;)V", [jvalue(object: name), jvalue(object: uri)])
    }

    func open(url: String, nonBrowserOnly: Bool) -> Bool {
        guard let jni = JNI.current() else { return false }
        return jni.withLocalFrame {
            guard let intent = viewIntent(jni, url) else { return false }
            // Intent.FLAG_ACTIVITY_REQUIRE_NON_BROWSER (API 30): only an app that isn't a browser may take it.
            if nonBrowserOnly { jni.call(intent, .intent, "addFlags", "(I)Landroid/content/Intent;", [jvalue(int: 0x400)], returning: .object) }
            // ActivityNotFoundException (no app handles it) is logged and cleared, and the call reports nil.
            return jni.call(context.activity, .activity, "startActivity", "(Landroid/content/Intent;)V", [jvalue(object: intent)],
                            returning: .void) != nil
        } ?? false
    }

    func canOpen(url: String) -> Bool {
        guard let jni = JNI.current() else { return false }
        return jni.withLocalFrame {
            guard let intent = viewIntent(jni, url),
                  let manager = jni.call(context.activity, .context, "getPackageManager", "()Landroid/content/pm/PackageManager;",
                                         returning: .object)?.l else { return false }
            let component = jni.call(intent, .intent, "resolveActivity", "(Landroid/content/pm/PackageManager;)Landroid/content/ComponentName;",
                                     [jvalue(object: manager)], returning: .object)?.l
            return component != nil
        } ?? false
    }

    func openAppSettings() -> Bool {
        guard let jni = JNI.current() else { return false }
        return jni.withLocalFrame {
            guard let package = jni.call(context.activity, .context, "getPackageName", "()Ljava/lang/String;", returning: .object)?.l,
                  let scheme = jni.string("package"),
                  let uri = jni.callStatic(.uri, "fromParts", "(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)Landroid/net/Uri;",
                                           [jvalue(object: scheme), jvalue(object: package), jvalue(object: nil)], returning: .object)?.l,
                  let action = jni.string("android.settings.APPLICATION_DETAILS_SETTINGS"),
                  let intent = jni.new(.intent, "(Ljava/lang/String;Landroid/net/Uri;)V", [jvalue(object: action), jvalue(object: uri)])
            else { return false }
            return jni.call(context.activity, .activity, "startActivity", "(Landroid/content/Intent;)V", [jvalue(object: intent)],
                            returning: .void) != nil
        } ?? false
    }

    // MARK: Settings pages

    private func settingsIntent(_ jni: JNI, _ action: String) -> jobject? {
        guard let name = jni.string(action) else { return nil }
        return jni.new(.intent, "(Ljava/lang/String;)V", [jvalue(object: name)])
    }

    // MARK: Launch intent

    func takeLaunchIntent() -> LaunchIntent? {
        guard let jni = JNI.current() else { return nil }
        return jni.withLocalFrame {
            guard let intent = jni.call(context.activity, .activity, "getIntent", "()Landroid/content/Intent;", returning: .object)?.l
            else { return nil }
            if let last = Self.lastIntent, jni.fns.IsSameObject(jni.env, last, intent) != 0 { return nil }
            if let last = Self.lastIntent { jni.fns.DeleteGlobalRef(jni.env, last) }
            Self.lastIntent = jni.newGlobalRef(intent)
            var result = LaunchIntent()
            // Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY: the user came back through Recents to an activity the
            // system had destroyed, which gets its old intent again. Its URL or shortcut was handled then.
            let flags = jni.call(intent, .intent, "getFlags", "()I", returning: .int)?.i ?? 0
            if flags & 0x0010_0000 != 0 { return result }
            if let data = jni.call(intent, .intent, "getDataString", "()Ljava/lang/String;", returning: .object)?.l {
                result.url = jni.string(data)
            }
            if let key = jni.string(Self.shortcutExtra),
               let type = jni.call(intent, .intent, "getStringExtra", "(Ljava/lang/String;)Ljava/lang/String;", [jvalue(object: key)],
                                   returning: .object)?.l {
                result.shortcutType = jni.string(type)
            }
            // android-app://<package>, when the sender is known.
            if let referrer = jni.call(context.activity, .activity, "getReferrer", "()Landroid/net/Uri;", returning: .object)?.l,
               let host = jni.call(referrer, .uri, "getHost", "()Ljava/lang/String;", returning: .object)?.l {
                result.sourceApplication = jni.string(host)
            }
            return result
        }
    }

    // MARK: Shortcuts

    func setShortcuts(_ shortcuts: [AppShortcut]) {
        guard let jni = JNI.current(), let manager = context.systemService(jni, "shortcut") else { return }
        _ = jni.withLocalFrame(capacity: 64) { () -> Void? in
            guard let list = jni.new(.arrayList, "()V", []),
                  let component = jni.call(context.activity, .activity, "getComponentName", "()Landroid/content/ComponentName;",
                                           returning: .object)?.l,
                  let main = jni.string("android.intent.action.MAIN"),
                  let key = jni.string(Self.shortcutExtra) else { return nil }
            for shortcut in shortcuts.prefix(4) {
                _ = jni.withLocalFrame { () -> Void? in
                    guard let intent = jni.new(.intent, "(Ljava/lang/String;)V", [jvalue(object: main)]),
                          let type = jni.string(shortcut.type), let title = jni.string(shortcut.title),
                          let long = jni.string(shortcut.subtitle.map { "\(shortcut.title): \($0)" } ?? shortcut.title) else { return nil }
                    jni.call(intent, .intent, "setComponent", "(Landroid/content/ComponentName;)Landroid/content/Intent;",
                             [jvalue(object: component)], returning: .object)
                    jni.call(intent, .intent, "putExtra", "(Ljava/lang/String;Ljava/lang/String;)Landroid/content/Intent;",
                             [jvalue(object: key), jvalue(object: type)], returning: .object)
                    guard let builder = jni.new(.shortcutInfoBuilder, "(Landroid/content/Context;Ljava/lang/String;)V",
                                                [jvalue(object: context.activity), jvalue(object: type)]) else { return nil }
                    jni.call(builder, .shortcutInfoBuilder, "setShortLabel", "(Ljava/lang/CharSequence;)Landroid/content/pm/ShortcutInfo$Builder;",
                             [jvalue(object: title)], returning: .object)
                    jni.call(builder, .shortcutInfoBuilder, "setLongLabel", "(Ljava/lang/CharSequence;)Landroid/content/pm/ShortcutInfo$Builder;",
                             [jvalue(object: long)], returning: .object)
                    jni.call(builder, .shortcutInfoBuilder, "setIntent", "(Landroid/content/Intent;)Landroid/content/pm/ShortcutInfo$Builder;",
                             [jvalue(object: intent)], returning: .object)
                    guard let info = jni.call(builder, .shortcutInfoBuilder, "build", "()Landroid/content/pm/ShortcutInfo;", returning: .object)?.l
                    else { return nil }
                    jni.call(list, .arrayList, "add", "(Ljava/lang/Object;)Z", [jvalue(object: info)], returning: .boolean)
                    return nil
                }
            }
            jni.call(manager, .shortcutManager, "setDynamicShortcuts", "(Ljava/util/List;)Z", [jvalue(object: list)], returning: .boolean)
            return nil
        }
    }
}

extension JavaClass {
    nonisolated(unsafe) static let build = JavaClass("android/os/Build")
    nonisolated(unsafe) static let color = JavaClass("android/R$color")
    nonisolated(unsafe) static let settingsSystem = JavaClass("android/provider/Settings$System")
    nonisolated(unsafe) static let intent = JavaClass("android/content/Intent")
    nonisolated(unsafe) static let intentFilter = JavaClass("android/content/IntentFilter")
    nonisolated(unsafe) static let display = JavaClass("android/view/Display")
    nonisolated(unsafe) static let layoutParams = JavaClass("android/view/WindowManager$LayoutParams")
    nonisolated(unsafe) static let arrayList = JavaClass("java/util/ArrayList")
    nonisolated(unsafe) static let shortcutManager = JavaClass("android/content/pm/ShortcutManager")
    nonisolated(unsafe) static let shortcutInfoBuilder = JavaClass("android/content/pm/ShortcutInfo$Builder")
}

extension JNISystem: SystemSettingsService {
    /// Whether an activity handles the Settings action (`Intent.resolveActivity`).
    func canOpenSystemSettings(action: String) -> Bool {
        guard let jni = JNI.current() else { return false }
        return jni.withLocalFrame {
            guard let intent = settingsIntent(jni, action),
                  let manager = jni.call(context.activity, .context, "getPackageManager", "()Landroid/content/pm/PackageManager;",
                                         returning: .object)?.l else { return false }
            return jni.call(intent, .intent, "resolveActivity", "(Landroid/content/pm/PackageManager;)Landroid/content/ComponentName;",
                            [jvalue(object: manager)], returning: .object)?.l != nil
        } ?? false
    }

    /// Starts the Settings activity for the action.
    func openSystemSettings(action: String) -> Bool {
        guard let jni = JNI.current() else { return false }
        return jni.withLocalFrame {
            guard let intent = settingsIntent(jni, action) else { return false }
            return jni.call(context.activity, .activity, "startActivity", "(Landroid/content/Intent;)V", [jvalue(object: intent)],
                            returning: .void) != nil
        } ?? false
    }
}
#endif
