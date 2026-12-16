// Services that need Android's framework (Java) APIs. The NDK has no C API for them, so an optional
// module provides them through JNI (AndroidJNIServices, which NDKPlatform installs by default). Every
// service is optional: without one, the platform and UIKit fall back to what the NDK alone can do.

/// The services a platform module adds. NDKPlatform makes one at start through
/// `NDKPlatform.servicesFactory`; each member is nil when that service isn't available.
public protocol PlatformServices: AnyObject {
    /// System bar, display cutout and soft keyboard insets. Without it NDKPlatform derives the safe area
    /// from the activity's content rect, which has no cutout or keyboard information and is empty when the
    /// app is drawn edge to edge (targetSdk 35 and later).
    var windowInsets: (any WindowInsetsService)? { get }
    /// Showing the soft keyboard, and what keys type, from the device's key character map. Without it the
    /// keyboard is requested through `ANativeActivity_showSoftInput` (which Android 13 and later ignore, as
    /// NativeActivity's view never takes focus), and `KeyCodes.basicCharacters` maps a US keyboard's
    /// letters, digits and punctuation.
    var textInput: (any TextInputService)? { get }
    /// The system clipboard. Without it UIKit keeps a pasteboard inside the process.
    var pasteboard: (any PasteboardService)? { get }
    /// Accessibility and font-scale settings, and announcements. Without it UIKit reports defaults.
    var accessibility: (any AccessibilityService)? { get }
}

// MARK: Window insets

/// What covers the window's edges. Lengths are window pixels: top, left, bottom, right.
public struct SystemInsets: Equatable, Sendable {
    /// System bars (status, navigation, caption) and the display cutout.
    public var safeArea: SIMD4<Float>
    /// The soft keyboard (input method); zero while it's hidden.
    public var keyboard: SIMD4<Float>
    public var isKeyboardVisible: Bool

    public init(safeArea: SIMD4<Float>, keyboard: SIMD4<Float> = .zero, isKeyboardVisible: Bool = false) {
        self.safeArea = safeArea
        self.keyboard = keyboard
        self.isKeyboardVisible = isKeyboardVisible
    }
}

public protocol WindowInsetsService: AnyObject {
    /// The window's insets now, or nil while the window isn't attached (or the system can't say).
    func currentInsets() -> SystemInsets?
}

// MARK: Text input

/// The fields of an Android key event (`AKeyEvent_*`), enough to rebuild an `android.view.KeyEvent`.
public struct KeyEventDetails: Sendable {
    /// Nanoseconds since boot.
    public var downTime: Int64
    public var eventTime: Int64
    /// `AKEY_EVENT_ACTION_*`.
    public var action: Int32
    public var keyCode: Int32
    public var repeatCount: Int32
    /// `AMETA_*` flags.
    public var metaState: Int32
    public var deviceId: Int32
    public var scanCode: Int32
    /// `AKEY_EVENT_FLAG_*`.
    public var flags: Int32
    /// `AINPUT_SOURCE_*`.
    public var source: Int32

    public init(downTime: Int64, eventTime: Int64, action: Int32, keyCode: Int32, repeatCount: Int32, metaState: Int32,
                deviceId: Int32, scanCode: Int32, flags: Int32, source: Int32) {
        self.downTime = downTime
        self.eventTime = eventTime
        self.action = action
        self.keyCode = keyCode
        self.repeatCount = repeatCount
        self.metaState = metaState
        self.deviceId = deviceId
        self.scanCode = scanCode
        self.flags = flags
        self.source = source
    }
}

/// The text a key types.
public struct KeyCharacters: Equatable, Sendable {
    public var characters: String
    /// With only Shift and Caps Lock applied.
    public var charactersIgnoringModifiers: String

    public init(characters: String, charactersIgnoringModifiers: String) {
        self.characters = characters
        self.charactersIgnoringModifiers = charactersIgnoringModifiers
    }
}

public protocol TextInputService: AnyObject {
    /// Shows or hides the soft keyboard. Returns false when the service can't, and the platform should try
    /// another way.
    func setKeyboardVisible(_ visible: Bool) -> Bool
    /// The text a key press types, from the key character map of the device that sent it. A dead key (an
    /// accent) types nothing and combines with the next key. Called for key presses (`AKEY_EVENT_ACTION_DOWN`).
    func characters(for event: KeyEventDetails) -> KeyCharacters
    /// The text of an `AKEY_EVENT_ACTION_MULTIPLE` event with `AKEYCODE_UNKNOWN`, which an input method sends
    /// for committed text that no key types (emoji, accented letters, a picked suggestion). The native
    /// event doesn't carry it; `nativeEvent` is the `AInputEvent` pointer, while the event is being handled.
    /// Nil when the text can't be read.
    func committedText(nativeEvent: UInt) -> String?
}

extension TextInputService {
    public func committedText(nativeEvent: UInt) -> String? { nil }
}

/// Android key codes and meta flags, and a fallback for what keys type.
public enum KeyCodes {
    public static let shiftOn: UInt32 = 0x1          // AMETA_SHIFT_ON
    public static let altOn: UInt32 = 0x2            // AMETA_ALT_ON
    public static let ctrlOn: UInt32 = 0x1000        // AMETA_CTRL_ON
    public static let metaOn: UInt32 = 0x10000       // AMETA_META_ON
    public static let capsLockOn: UInt32 = 0x100000  // AMETA_CAPS_LOCK_ON

    /// What a US keyboard's key types, for when there's no `TextInputService`: letters, digits, space,
    /// tab, Enter and punctuation, with Shift and Caps Lock. Nil for keys that type nothing.
    public static func basicCharacters(code: Int32, modifiers: UInt32) -> String? {
        let shift = modifiers & shiftOn != 0
        switch code {
        case 29...54: // AKEYCODE_A...Z
            let upper = shift != (modifiers & capsLockOn != 0)
            let scalar = UnicodeScalar(UInt8((upper ? 65 : 97) + code - 29))
            return String(Character(scalar))
        case 7...16: // AKEYCODE_0...9
            let digit = Int(code - 7)
            return shift ? String(Array(")!@#$%^&*(")[digit]) : String(digit)
        case 144...153: return String(code - 144) // AKEYCODE_NUMPAD_0...9
        case 62: return " "                         // SPACE
        case 61: return "\t"                        // TAB
        case 66, 160: return "\n"                   // ENTER, NUMPAD_ENTER
        default: break
        }
        let pairs: [Int32: (String, String)] = [
            55: (",", "<"), 56: (".", ">"), 68: ("`", "~"), 69: ("-", "_"), 70: ("=", "+"), 71: ("[", "{"),
            72: ("]", "}"), 73: ("\\", "|"), 74: (";", ":"), 75: ("'", "\""), 76: ("/", "?"), 77: ("@", "@"),
            81: ("+", "+"), 17: ("*", "*"), 18: ("#", "#"),
            154: ("/", "/"), 155: ("*", "*"), 156: ("-", "-"), 157: ("+", "+"), 158: (".", "."), 159: (",", ","),
            161: ("=", "="),
        ]
        guard let pair = pairs[code] else { return nil }
        return shift ? pair.1 : pair.0
    }
}

// MARK: Pasteboard

/// One clipboard item, as text or a URL.
public enum PasteboardItem: Equatable, Sendable {
    case text(String)
    case url(String)

    /// The item as text: a URL's string for URLs.
    public var text: String {
        switch self {
        case .text(let s), .url(let s): s
        }
    }
}

public protocol PasteboardService: AnyObject {
    /// The clipboard's items, or [] when it's empty or the app may not read it (Android lets only the
    /// focused app read the clipboard).
    func items() -> [PasteboardItem]
    /// Replaces the clipboard's contents; [] clears it.
    func setItems(_ items: [PasteboardItem])
    /// Whether the clipboard holds text, without reading it.
    var hasText: Bool { get }
    /// Identifies the current contents (Android: when they were copied), so a change made by another app
    /// can be noticed. Nil when unknown.
    var contentsVersion: Int64? { get }
}

// MARK: Accessibility

/// The user's accessibility and text-size settings.
public struct AccessibilitySettings: Equatable, Sendable {
    /// A screen reader (TalkBack) explores by touch.
    public var isScreenReaderRunning: Bool
    /// Animations are off (Android's animator duration scale is 0, as "Remove animations" sets it).
    public var isReduceMotionEnabled: Bool
    public var isBoldTextEnabled: Bool
    public var isDarkerSystemColorsEnabled: Bool
    public var isInvertColorsEnabled: Bool
    /// The system font scale (Android's `Configuration.fontScale`): 1 by default.
    public var fontScale: Float

    public init(isScreenReaderRunning: Bool = false, isReduceMotionEnabled: Bool = false, isBoldTextEnabled: Bool = false,
                isDarkerSystemColorsEnabled: Bool = false, isInvertColorsEnabled: Bool = false, fontScale: Float = 1) {
        self.isScreenReaderRunning = isScreenReaderRunning
        self.isReduceMotionEnabled = isReduceMotionEnabled
        self.isBoldTextEnabled = isBoldTextEnabled
        self.isDarkerSystemColorsEnabled = isDarkerSystemColorsEnabled
        self.isInvertColorsEnabled = isInvertColorsEnabled
        self.fontScale = fontScale
    }
}

public protocol AccessibilityService: AnyObject {
    /// The settings now.
    func currentSettings() -> AccessibilitySettings
    /// Has the screen reader speak `text`.
    func announce(_ text: String)

    // The element tree (see AccessibilityTree.swift); a service without one keeps the defaults there.
    /// Whether accessibility services read the app's elements now, so UIKit should keep the tree up to date.
    var exposesElements: Bool { get }
    /// Where actions and focus changes from the services go. UIKit sets it.
    var treeClient: (any AccessibilityTreeClient)? { get set }
    /// The latest tree, made after a frame whose elements changed.
    func update(_ tree: AccessibilityTree)
    func send(_ event: AccessibilityEvent)
}
