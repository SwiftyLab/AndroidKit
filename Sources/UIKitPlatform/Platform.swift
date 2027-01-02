import Compositor
import Foundation
import Rasterizer

/// The window's geometry. Lengths are in device pixels.
public struct DisplayInfo: Equatable, Sendable {
    public var width: Int
    public var height: Int
    /// Device pixels per point (Android's density in dpi / 160).
    public var scale: Float
    /// Where system bars and cutouts cover the window: top, left, bottom, right.
    public var safeArea: SIMD4<Float>
    public var refreshRate: Float
    /// How far the soft keyboard covers the bottom of the window; 0 while it's hidden or unknown.
    /// It isn't part of `safeArea`, as on iOS.
    public var keyboardHeight: Float

    public init(width: Int, height: Int, scale: Float, safeArea: SIMD4<Float> = .zero, refreshRate: Float = 60,
                keyboardHeight: Float = 0) {
        self.width = width
        self.height = height
        self.scale = scale
        self.safeArea = safeArea
        self.refreshRate = refreshRate
        self.keyboardHeight = keyboardHeight
    }
}

public enum TouchPhase: Sendable { case began, moved, stationary, ended, cancelled }

public enum TouchTool: Sendable { case finger, stylus, mouse }

/// A pointer's position at an earlier moment of a batched move, in window pixels and seconds since boot.
public struct PlatformTouchSample: Sendable, Equatable {
    public var x: Float
    public var y: Float
    public var timestamp: Double
    public var pressure: Float
    public var majorRadius: Float

    public init(x: Float, y: Float, timestamp: Double, pressure: Float = 1, majorRadius: Float = 0) {
        self.x = x
        self.y = y
        self.timestamp = timestamp
        self.pressure = pressure
        self.majorRadius = majorRadius
    }
}

/// One pointer of a touch event. Positions are in window pixels; time is seconds since boot.
public struct PlatformTouch: Sendable {
    public var id: Int
    public var phase: TouchPhase
    public var x: Float
    public var y: Float
    public var timestamp: Double
    public var pressure: Float
    public var majorRadius: Float
    public var tool: TouchTool
    /// A stylus's tilt from the screen's normal and its orientation (0 points to the top of the screen, positive
    /// clockwise), in radians (`AXIS_TILT`, `AXIS_ORIENTATION`); 0 for fingers and mice.
    public var tilt: Float = 0
    public var orientation: Float = 0
    /// Earlier positions of a move, oldest first, that the platform batched into this one (Android's history).
    public var history: [PlatformTouchSample] = []

    public init(id: Int, phase: TouchPhase, x: Float, y: Float, timestamp: Double, pressure: Float = 1,
                majorRadius: Float = 0, tool: TouchTool = .finger) {
        self.id = id
        self.phase = phase
        self.x = x
        self.y = y
        self.timestamp = timestamp
        self.pressure = pressure
        self.majorRadius = majorRadius
        self.tool = tool
    }
}

/// A key press or release, from a hardware keyboard or the soft keyboard. `code` is an Android
/// `AKEYCODE_*` value.
public struct PlatformKey: Sendable {
    public var code: Int32
    public var isDown: Bool
    /// The text the key types with its modifiers, or "" (e.g. arrows, or a dead accent key waiting for
    /// the next key).
    public var characters: String
    /// The text the key types with only Shift and Caps Lock applied.
    public var charactersIgnoringModifiers: String
    /// Android `AMETA_*` flags.
    public var modifiers: UInt32
    public var timestamp: Double
    /// Whether the soft keyboard (an input method) sent the key rather than a keyboard device.
    public var isFromSoftKeyboard: Bool
    /// How many times the key has auto-repeated (0 for the first press).
    public var repeatCount: Int

    public init(code: Int32, isDown: Bool, characters: String, modifiers: UInt32, timestamp: Double,
                charactersIgnoringModifiers: String? = nil, isFromSoftKeyboard: Bool = false, repeatCount: Int = 0) {
        self.code = code
        self.isDown = isDown
        self.characters = characters
        self.charactersIgnoringModifiers = charactersIgnoringModifiers ?? characters
        self.modifiers = modifiers
        self.timestamp = timestamp
        self.isFromSoftKeyboard = isFromSoftKeyboard
        self.repeatCount = repeatCount
    }
}

public enum PlatformLifecycle: Sendable {
    case willEnterForeground, didBecomeActive, willResignActive, didEnterBackground, willTerminate
}

public enum LogLevel: Int32, Sendable { case verbose = 2, debug, info, warning, error, fatal }

/// A font file the system offers.
public struct FontFile: Hashable, Sendable {
    public var path: String
    /// The index of the face within a collection (`.ttc`).
    public var index: Int
    /// 100–900.
    public var weight: Int
    public var italic: Bool
    /// BCP 47 locales the font is meant for, if the system says (e.g. `ja-Jpan`).
    public var locales: String?
    /// Variable-font axis settings for this instance: (tag, value), e.g. (`wght`, 700).
    public var axes: [Axis]

    public struct Axis: Hashable, Sendable {
        public var tag: UInt32
        public var value: Float
        public init(tag: UInt32, value: Float) { self.tag = tag; self.value = value }
    }

    public init(path: String, index: Int = 0, weight: Int = 400, italic: Bool = false, locales: String? = nil, axes: [Axis] = []) {
        self.path = path
        self.index = index
        self.weight = weight
        self.italic = italic
        self.locales = locales
        self.axes = axes
    }

    /// The family, from the file name: `Roboto-Regular.ttf` → `Roboto`. Variable fonts serve several families
    /// from one file (Android's `sans-serif-condensed` is Roboto at `wdth` 75), so an instance off the normal
    /// width gets its own family: `Roboto Condensed`, `Roboto Expanded`.
    public var family: String {
        let file = path.split(separator: "/").last.map(String.init) ?? path
        let stem = file.split(separator: ".").first.map(String.init) ?? file
        let base = stem.split(separator: "-").first.map(String.init) ?? stem
        guard let width = axes.first(where: { $0.tag == 0x7764_7468 /* wdth */ })?.value, width != 100 else { return base }
        return base + (width < 100 ? " Condensed" : " Expanded")
    }
}

/// What UIKit receives from the platform. UIKit's application object implements it; every call
/// arrives on the main thread.
public protocol PlatformClient: AnyObject {
    func platformWindowDidAppear(_ display: DisplayInfo)
    func platformWindowDidChange(_ display: DisplayInfo)
    func platformWindowDidDisappear()
    /// A vsync the client asked for with `requestFrame()`. Times are seconds since boot.
    func platformFrame(timestamp: Double, targetTimestamp: Double)
    func platformTouches(_ touches: [PlatformTouch])
    /// Returns whether UIKit handled the key.
    func platformKey(_ key: PlatformKey) -> Bool
    func platformLifecycle(_ event: PlatformLifecycle)
    func platformMemoryWarning()
    /// The system back gesture or key. Return false to let the system close the activity.
    func platformBack() -> Bool
    /// System settings the services report may have changed (font scale, accessibility): read them again.
    func platformSettingsDidChange()
}

extension PlatformClient {
    public func platformSettingsDidChange() {}
}

/// The host UIKit runs on: Android's NativeActivity, or a headless host in tests.
public protocol Platform: AnyObject {
    /// Connects the client and attaches the platform's event sources to the main thread's run loop.
    /// Returns at once; events then arrive through the client.
    func start(client: any PlatformClient)
    /// The current window, or nil while there's none.
    var display: DisplayInfo? { get }
    /// Asks for one `platformFrame` at the next vsync.
    func requestFrame()
    /// Puts a frame on screen. Lengths in the items are device pixels.
    func present(_ items: [DrawItem], clear: Color)
    /// Seconds since boot, the clock touches and frames use.
    func now() -> Double

    func fontFiles() -> [FontFile]
    /// The font file behind the system's default sans-serif at regular weight, or nil when the system can't say.
    func systemFontFile() -> FontFile?
    /// A file from the app's assets (the APK's `assets/` folder), by relative path.
    func asset(named path: String) -> [UInt8]?
    /// Decodes PNG, JPEG, WebP, GIF (first frame) or HEIF into premultiplied RGBA.
    func decodeImage(_ data: [UInt8]) -> Bitmap?
    func log(_ level: LogLevel, _ message: String)

    /// Shows or hides the soft keyboard. Its height arrives later in `DisplayInfo.keyboardHeight`, when the
    /// platform can tell (see `WindowInsetsService`).
    func setSoftKeyboardVisible(_ visible: Bool)
    /// Closes the activity.
    func finish()

    /// The services of `PlatformServices` that UIKit uses directly; nil when the platform has none (see
    /// Services.swift for what UIKit falls back to).
    var accessibility: (any AccessibilityService)? { get }
    var textInput: (any TextInputService)? { get }
    var pasteboard: (any PasteboardService)? { get }
}

extension Platform {
    public func systemFontFile() -> FontFile? { nil }
    public var accessibility: (any AccessibilityService)? { nil }
    public var textInput: (any TextInputService)? { nil }
    public var pasteboard: (any PasteboardService)? { nil }
}

/// The platform this process runs on. On Android, UIKit installs the NDK host at launch; tests install
/// a `HeadlessPlatform`.
public enum Platforms {
    /// Set on the main thread; image decoding, assets and fonts read it on any.
    public static var current: (any Platform)? {
        get { lock.withLock { installed } }
        set { lock.withLock { installed = newValue } }
    }
    nonisolated(unsafe) private static var installed: (any Platform)?
    private static let lock = NSLock()
}
