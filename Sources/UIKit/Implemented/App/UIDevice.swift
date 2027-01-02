import Foundation
import CoreGraphics
import UIKitFoundationShims
import UIKitPlatform
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// The system environment UIKit reads: the platform's `SystemService` (JNI on Android), the appearance and
/// the app's files directory. Everything has a fallback, so UIKit runs without the services (and in tests).
enum _SystemEnvironment {
    static var platform: (any SystemPlatform)? { SystemPlatforms.current }
    static var service: (any SystemService)? { platform?.system }
    static var appearance: SystemAppearance { platform?.appearance ?? SystemAppearance() }

    /// The device's colors once they've been read, with a list by role, as every themed color looks one up when it's
    /// drawn.
    private final class KnownColors: Sendable {
        /// Nil when the device has none.
        let colors: DeviceColors?
        /// By the role's raw value.
        let light, dark: [UInt32?]

        init(_ colors: DeviceColors?) {
            self.colors = colors
            light = UITheme.Role.allCases.map { colors?.light[$0.name] }
            dark = UITheme.Role.allCases.map { colors?.dark[$0.name] }
        }
    }
    private static let colors = _Locked<KnownColors?>(nil)

    /// They're read when first asked for, on the main thread as the system service needs; another thread gets nil
    /// until then.
    private static var knownColors: KnownColors? {
        if let known = colors.value { return known }
        guard _MainQueue.isCurrent, let service else { return nil }
        let read = KnownColors(service.deviceColors())
        colors.value = read
        return read
    }

    /// Has the device's colors ready for other threads. Call it on the main thread.
    static func readDeviceColors() { _ = knownColors }

    /// The device's own color for a role (Android 12's wallpaper colors), as 0xAARRGGBB, or nil when it has none.
    static func deviceColor(_ role: UITheme.Role, isDark: Bool) -> UInt32? {
        guard let known = knownColors else { return nil }
        return (isDark ? known.dark : known.light)[role.rawValue]
    }

    /// Looks for new colors after the system's settings changed. Costs nothing until something uses the colors.
    @MainActor static func checkDeviceColors() {
        guard let known = colors.value, let service, service.deviceColors() != known.colors else { return }
        deviceColorsDidChange()
    }

    /// How often the device's colors have changed (see `_UITraitDeviceColors`).
    static var deviceColorChanges: Int { colorChanges.value }
    private static let colorChanges = _Locked(0)

    /// The device's colors changed: `deviceColor` gives the new ones from here on, and what's on screen takes them.
    @MainActor static func deviceColorsDidChange() {
        colors.value = service.map { KnownColors($0.deviceColors()) }
        colorChanges.withLock { $0 += 1 }
        UITheme._screenLookDidChange()
    }

    /// `<files>/uikit`, where UIKit keeps what it persists (the vendor identifier, scene state), made on first use.
    static var directory: URL {
        let base = platform?.filesDirectory ?? (NSTemporaryDirectory() as NSString).appendingPathComponent("AndroidKit")
        let url = URL(fileURLWithPath: base).appendingPathComponent("uikit", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// The interface orientation the display's rotation stands for (Android's `ROTATION_90` is the device
    /// turned counterclockwise, which iOS calls interface `landscapeRight`), from the window's shape without one.
    @MainActor static var interfaceOrientation: UIInterfaceOrientation {
        let bounds = UIScreen.main.bounds
        let landscape = bounds.width > bounds.height
        guard let rotation = service?.displayRotation() else { return landscape ? .landscapeRight : .portrait }
        // A device whose natural orientation is landscape (most tablets) is a quarter turn further on.
        // The window is landscape at an even rotation, or portrait at an odd one.
        let naturalLandscape = rotation % 2 == 0 ? landscape : !landscape
        switch (rotation + (naturalLandscape ? 3 : 0)) % 4 {
        case 1: return .landscapeRight
        case 2: return .portraitUpsideDown
        case 3: return .landscapeLeft
        default: return .portrait
        }
    }
}

/// The device: what it is, its battery, and its orientation (from the display's rotation, so it follows the
/// interface while the system rotates it; without a sensor it doesn't report face up or down, or orientations
/// the app's interface doesn't rotate to).
@preconcurrency @MainActor open class UIDevice: NSObject {
    static let _current = UIDevice()
    open class var current: UIDevice { _current }

    public override init() { super.init() }

    private var _details: DeviceDetails {
        _SystemEnvironment.service?.device ?? DeviceDetails(name: "Android", model: "Android", systemVersion: "", apiLevel: 0)
    }

    /// The name the user gave the device (Settings › About › Device name), else its model.
    open var name: String { _details.name }
    /// Android's model name (`Build.MODEL`), e.g. "Pixel 8", where iOS says "iPhone".
    open var model: String { _details.model }
    open var localizedModel: String { model }
    open var systemName: String { "Android" }
    /// Android's version (`Build.VERSION.RELEASE`), e.g. "15".
    open var systemVersion: String { _details.systemVersion }
    /// `.pad` when the screen's shorter side is at least 600 points, else `.phone`.
    open var userInterfaceIdiom: UIUserInterfaceIdiom { UIScreen.main.traitCollection.userInterfaceIdiom }
    open var isMultitaskingSupported: Bool { true }

    /// A UUID made on first use and kept in the app's files directory, so it stays the same until the app is
    /// uninstalled (or its data cleared), as iOS's does for a vendor's apps.
    open var identifierForVendor: UUID? {
        if let _vendorIdentifier { return _vendorIdentifier }
        let file = _SystemEnvironment.directory.appendingPathComponent("identifierForVendor")
        if let text = try? String(contentsOf: file, encoding: .utf8),
           let uuid = UUID(uuidString: text.trimmingCharacters(in: .whitespacesAndNewlines)) {
            _vendorIdentifier = uuid
            return uuid
        }
        let uuid = UUID()
        try? uuid.uuidString.write(to: file, atomically: true, encoding: .utf8)
        _vendorIdentifier = uuid
        return uuid
    }
    private var _vendorIdentifier: UUID?

    open func playInputClick() { _InputClick.play() }

    // MARK: Orientation

    private var _orientationObservers = 0
    private var _orientation: UIDeviceOrientation = .unknown

    open var isGeneratingDeviceOrientationNotifications: Bool { _orientationObservers > 0 }

    /// `.unknown` until `beginGeneratingDeviceOrientationNotifications()`, as on iOS.
    open var orientation: UIDeviceOrientation { isGeneratingDeviceOrientationNotifications ? _orientation : .unknown }

    open func beginGeneratingDeviceOrientationNotifications() {
        _orientationObservers += 1
        if _orientationObservers == 1 { _orientation = Self._deviceOrientation(_SystemEnvironment.interfaceOrientation) }
    }

    open func endGeneratingDeviceOrientationNotifications() {
        _orientationObservers = max(0, _orientationObservers - 1)
    }

    static func _deviceOrientation(_ interface: UIInterfaceOrientation) -> UIDeviceOrientation {
        switch interface {
        case .portrait: return .portrait
        case .portraitUpsideDown: return .portraitUpsideDown
        // The interface turns the other way from the device.
        case .landscapeLeft: return .landscapeRight
        case .landscapeRight: return .landscapeLeft
        case .unknown: return .unknown
        }
    }

    /// The display may have rotated (UIKit calls it when the window changes).
    func _displayDidChange() {
        guard isGeneratingDeviceOrientationNotifications else { return }
        let new = Self._deviceOrientation(_SystemEnvironment.interfaceOrientation)
        guard new != _orientation else { return }
        _orientation = new
        NotificationCenter.default.post(name: UIDevice.orientationDidChangeNotification, object: self)
    }

    // MARK: Proximity

    /// Android exposes the proximity sensor only to the system's call handling: monitoring stays off, as on
    /// iOS devices without the sensor.
    open var isProximityMonitoringEnabled: Bool {
        get { false }
        set {}
    }
    open var proximityState: Bool { false }

    // MARK: Battery

    private var _batteryMonitoring = false
    private var _battery = BatteryStatus(level: -1, state: .unknown)
    private var _batteryTimer: DispatchSourceTimer?

    /// While on, the level and state are read from the battery broadcast once a minute and whenever the app
    /// comes back to the foreground, and changes post the battery notifications.
    open var isBatteryMonitoringEnabled: Bool {
        get { _batteryMonitoring }
        set {
            guard newValue != _batteryMonitoring else { return }
            _batteryMonitoring = newValue
            _batteryTimer?.cancel()
            _batteryTimer = nil
            guard newValue else { return }
            _battery = _SystemEnvironment.service?.battery() ?? BatteryStatus(level: -1, state: .unknown)
            let timer = DispatchSource.makeTimerSource(queue: .main)
            timer.schedule(deadline: .now() + 60, repeating: 60)
            timer.setEventHandler { [weak self] in MainActor.assumeIsolated { self?._refreshBattery() } }
            timer.resume()
            _batteryTimer = timer
        }
    }

    /// 0...1 in steps of 0.01, or -1 when monitoring is off or the level is unknown.
    open var batteryLevel: Float {
        guard _batteryMonitoring, _battery.level >= 0 else { return -1 }
        return (_battery.level * 100).rounded() / 100
    }

    open var batteryState: UIDevice.BatteryState {
        guard _batteryMonitoring else { return .unknown }
        switch _battery.state {
        case .unknown: return .unknown
        case .unplugged: return .unplugged
        case .charging: return .charging
        case .full: return .full
        }
    }

    /// Reads the battery again, posting a notification for what changed.
    func _refreshBattery() {
        guard _batteryMonitoring, let new = _SystemEnvironment.service?.battery() else { return }
        let old = _battery
        _battery = new
        if new.state != old.state { NotificationCenter.default.post(name: UIDevice.batteryStateDidChangeNotification, object: self) }
        if (new.level * 100).rounded() != (old.level * 100).rounded() {
            NotificationCenter.default.post(name: UIDevice.batteryLevelDidChangeNotification, object: self)
        }
    }

    nonisolated public static let batteryLevelDidChangeNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIDeviceBatteryLevelDidChangeNotification")
    nonisolated public static let batteryStateDidChangeNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIDeviceBatteryStateDidChangeNotification")
    nonisolated public static let orientationDidChangeNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIDeviceOrientationDidChangeNotification")
    nonisolated public static let proximityStateDidChangeNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIDeviceProximityStateDidChangeNotification")

    // MARK: @generated stubs begin UIDevice
    // MARK: @generated stubs end
}

extension UIDeviceOrientation {
    public var isPortrait: Bool { self == .portrait || self == .portraitUpsideDown }
    public var isLandscape: Bool { self == .landscapeLeft || self == .landscapeRight }
    public var isFlat: Bool { self == .faceUp || self == .faceDown }
    public var isValidInterfaceOrientation: Bool { isPortrait || isLandscape }
}

extension UIInterfaceOrientation {
    public var isPortrait: Bool { self == .portrait || self == .portraitUpsideDown }
    public var isLandscape: Bool { self == .landscapeLeft || self == .landscapeRight }
}

extension UIInterfaceOrientationMask {
    /// The mask holding just this orientation (empty for `.unknown`).
    init(_orientation orientation: UIInterfaceOrientation) {
        switch orientation {
        case .portrait: self = .portrait
        case .portraitUpsideDown: self = .portraitUpsideDown
        case .landscapeLeft: self = .landscapeLeft
        case .landscapeRight: self = .landscapeRight
        default: self = []
        }
    }
}
