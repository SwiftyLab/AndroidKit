// The device and app environment UIKit's `UIDevice`, `UIScreen`, `UIApplication` and `UIWindowScene` report and
// control: device details, battery, display rotation and refresh rate, brightness, keeping the screen on, the
// requested orientation, opening URLs and settings, the launching intent, app shortcuts, the system's
// appearance (dark mode, layout direction) and the colors it takes from the wallpaper. Android offers most of it
// only in Java, so AndroidJNIServices provides the `SystemService` through JNI; the files directory comes from the
// NDK.

import Foundation
import Rasterizer

/// The system's appearance settings (Android's configuration).
public struct SystemAppearance: Equatable, Sendable {
    /// Night mode (the dark theme) is on.
    public var isDark: Bool
    /// The locale's layout direction is right to left.
    public var isRightToLeft: Bool

    public init(isDark: Bool = false, isRightToLeft: Bool = false) {
        self.isDark = isDark
        self.isRightToLeft = isRightToLeft
    }
}

/// The colors Android makes from the wallpaper or the user's choice (Material You), as 0xAARRGGBB by Material role
/// (`primary`, `onSurfaceVariant`, `surfaceContainerHigh`, …). A role the device has no color for is absent.
public struct DeviceColors: Equatable, Sendable {
    public var light: [String: UInt32]
    public var dark: [String: UInt32]

    public init(light: [String: UInt32] = [:], dark: [String: UInt32] = [:]) {
        self.light = light
        self.dark = dark
    }
}

/// What the device is and runs.
public struct DeviceDetails: Equatable, Sendable {
    /// The name the user gave the device (Settings.Global `device_name`), else the model.
    public var name: String
    /// `Build.MODEL`, e.g. "Pixel 8".
    public var model: String
    /// `Build.MANUFACTURER`.
    public var manufacturer: String
    /// `Build.VERSION.RELEASE`, e.g. "15".
    public var systemVersion: String
    /// `Build.VERSION.SDK_INT`.
    public var apiLevel: Int

    public init(name: String, model: String, manufacturer: String = "", systemVersion: String, apiLevel: Int) {
        self.name = name
        self.model = model
        self.manufacturer = manufacturer
        self.systemVersion = systemVersion
        self.apiLevel = apiLevel
    }
}

public enum BatteryChargeState: Sendable { case unknown, unplugged, charging, full }

/// The battery, from the sticky `ACTION_BATTERY_CHANGED` broadcast.
public struct BatteryStatus: Equatable, Sendable {
    /// 0...1, or -1 when unknown.
    public var level: Float
    public var state: BatteryChargeState

    public init(level: Float, state: BatteryChargeState) {
        self.level = level
        self.state = state
    }
}

/// What the activity was started with: the intent's data URI (a deep link), an app shortcut's type, and the
/// app that sent it when Android says.
public struct LaunchIntent: Equatable, Sendable {
    public var url: String?
    public var shortcutType: String?
    public var sourceApplication: String?

    public init(url: String? = nil, shortcutType: String? = nil, sourceApplication: String? = nil) {
        self.url = url
        self.shortcutType = shortcutType
        self.sourceApplication = sourceApplication
    }
}

/// A dynamic app shortcut (Android's launcher shortcuts, iOS's Home Screen quick actions).
public struct AppShortcut: Equatable, Sendable {
    public var type: String
    public var title: String
    public var subtitle: String?

    public init(type: String, title: String, subtitle: String? = nil) {
        self.type = type
        self.title = title
        self.subtitle = subtitle
    }
}

/// Android's `ActivityInfo.SCREEN_ORIENTATION_*` values.
public enum RequestedOrientation: Int32, Sendable {
    case unspecified = -1, landscape = 0, portrait = 1, user = 2, sensorLandscape = 6, sensorPortrait = 7
    case reverseLandscape = 8, reversePortrait = 9, fullSensor = 10, userLandscape = 11, userPortrait = 12
    case fullUser = 13, locked = 14
}

public protocol SystemService: AnyObject {
    var device: DeviceDetails { get }
    /// Nil when the system can't say.
    func battery() -> BatteryStatus?
    /// The display's rotation from its natural orientation in quarter turns (`Surface.ROTATION_*`: 1 is 90°,
    /// the device turned counterclockwise), or nil when unknown.
    func displayRotation() -> Int?
    /// The display's refresh rate in Hz.
    func refreshRate() -> Float?
    /// The window's brightness, 0...1: its override, else the system setting. Nil when unknown.
    var screenBrightness: Float? { get }
    /// Overrides the window's brightness (0...1); nil goes back to the system's.
    func setScreenBrightness(_ value: Float?)
    /// `FLAG_KEEP_SCREEN_ON`.
    func setKeepScreenOn(_ on: Bool)
    func setRequestedOrientation(_ orientation: RequestedOrientation)
    /// Starts an activity for the URL (`ACTION_VIEW`, `ACTION_DIAL` for tel:, `ACTION_SENDTO` for mailto: and
    /// sms:). With `nonBrowserOnly`, only an app other than a browser may take it. Returns whether one started.
    func open(url: String, nonBrowserOnly: Bool) -> Bool
    /// Whether an installed app handles the URL. Android 11 and later only see apps the manifest's `<queries>`
    /// lists (or that handle the URL by default for the scheme).
    func canOpen(url: String) -> Bool
    /// Shows the app's page in Settings (`ACTION_APPLICATION_DETAILS_SETTINGS`).
    func openAppSettings() -> Bool
    /// The activity's intent, once per intent: nil when it was already returned, so a recreated activity with
    /// the same intent doesn't deliver its URL again.
    func takeLaunchIntent() -> LaunchIntent?
    /// Replaces the app's dynamic launcher shortcuts.
    func setShortcuts(_ shortcuts: [AppShortcut])
    /// The activity's current configuration (night mode, layout direction), or nil when it can't be read.
    func systemAppearance() -> SystemAppearance?
    /// The device's own colors as they are now, or nil when it has none (before Android 12).
    func deviceColors() -> DeviceColors?
}

extension SystemService {
    public func systemAppearance() -> SystemAppearance? { nil }
    public func deviceColors() -> DeviceColors? { nil }
}

/// A system service that also shows the system's own Settings pages, by intent action
/// (`android.settings.ACCESSIBILITY_SETTINGS`, `android.settings.CAPTIONING_SETTINGS`, …).
public protocol SystemSettingsService: AnyObject {
    /// Whether some activity shows the page.
    func canOpenSystemSettings(action: String) -> Bool
    /// Shows the page; returns whether an activity started.
    func openSystemSettings(action: String) -> Bool
}

/// Platform services (`PlatformServices`) that include the system service. `JNIServices` adopts it.
public protocol SystemServicesProviding: AnyObject {
    var system: (any SystemService)? { get }
}

/// A platform that offers the system service, the system's appearance and the app's files directory.
/// `NDKPlatform` adopts it.
public protocol SystemPlatform: AnyObject {
    var system: (any SystemService)? { get }
    var appearance: SystemAppearance { get }
    /// The app's private files directory (`Context.getFilesDir()`), where UIKit keeps what it persists.
    var filesDirectory: String? { get }
    /// The bitmap as a PNG or JPEG file (quality 0...100 for JPEG), or nil if the system can't encode it.
    func encodeImage(_ bitmap: Bitmap, format: ImageFileFormat, quality: Int) -> [UInt8]?
}

public enum ImageFileFormat: Sendable {
    case png, jpeg
}

/// Where UIKit finds the system platform: `override` (tests), else `Platforms.current` when it adopts
/// `SystemPlatform`.
public enum SystemPlatforms {
    /// Locked like `Platforms.current`, as image encoding reads it on any thread.
    public static var override: (any SystemPlatform)? {
        get { lock.withLock { installed } }
        set { lock.withLock { installed = newValue } }
    }
    nonisolated(unsafe) private static var installed: (any SystemPlatform)?
    private static let lock = NSLock()

    public static var current: (any SystemPlatform)? {
        override ?? (Platforms.current as? any SystemPlatform)
    }
}

/// A system for tests: every value is settable, and requests are recorded.
public final class HeadlessSystem: SystemService, SystemPlatform {
    public var device = DeviceDetails(name: "Headless", model: "Headless", manufacturer: "AndroidKit", systemVersion: "15", apiLevel: 35)
    public var batteryStatus: BatteryStatus? = BatteryStatus(level: 0.5, state: .unplugged)
    public var rotation: Int? = 0
    public var rate: Float? = 60
    public var brightness: Float? = 0.5
    public var keepScreenOn = false
    public var requestedOrientations: [RequestedOrientation] = []
    public var openedURLs: [String] = []
    /// URLs `open` and `canOpen` succeed for (by scheme, or the whole URL).
    public var openableSchemes: Set<String> = ["http", "https", "mailto", "tel", "sms", "geo"]
    public var openedSettings = 0
    public var launchIntent: LaunchIntent?
    public var shortcuts: [AppShortcut] = []
    public var filesDirectory: String?
    /// No system encoder: UIKit's own PNG encoder takes over, and JPEG is unavailable.
    public func encodeImage(_ bitmap: Bitmap, format: ImageFileFormat, quality: Int) -> [UInt8]? { nil }
    public var appearance = SystemAppearance()
    public var colors: DeviceColors?

    public init() {}

    public var system: (any SystemService)? { self }
    public func deviceColors() -> DeviceColors? { colors }
    public func battery() -> BatteryStatus? { batteryStatus }
    public func displayRotation() -> Int? { rotation }
    public func refreshRate() -> Float? { rate }
    public var screenBrightness: Float? { brightness }
    public func setScreenBrightness(_ value: Float?) { brightness = value ?? 0.5 }
    public func setKeepScreenOn(_ on: Bool) { keepScreenOn = on }
    public func setRequestedOrientation(_ orientation: RequestedOrientation) { requestedOrientations.append(orientation) }

    public func open(url: String, nonBrowserOnly: Bool) -> Bool {
        guard canOpen(url: url) else { return false }
        openedURLs.append(url)
        return true
    }

    public func canOpen(url: String) -> Bool {
        let scheme = url.split(separator: ":", maxSplits: 1).first.map { $0.lowercased() } ?? ""
        return openableSchemes.contains(scheme) || openableSchemes.contains(url)
    }

    public func openAppSettings() -> Bool { openedSettings += 1; return true }

    /// The Settings pages `openSystemSettings(action:)` showed, by action.
    public var openedSystemSettings: [String] = []
    /// The Settings pages that can be shown, by action.
    public var openableSystemSettings: Set<String> = ["android.settings.ACCESSIBILITY_SETTINGS", "android.settings.CAPTIONING_SETTINGS"]

    public func takeLaunchIntent() -> LaunchIntent? {
        defer { launchIntent = nil }
        return launchIntent
    }

    public func setShortcuts(_ shortcuts: [AppShortcut]) { self.shortcuts = shortcuts }
}

extension HeadlessSystem: SystemSettingsService {
    public func canOpenSystemSettings(action: String) -> Bool { openableSystemSettings.contains(action) }

    public func openSystemSettings(action: String) -> Bool {
        guard canOpenSystemSettings(action: action) else { return false }
        openedSystemSettings.append(action)
        return true
    }
}
