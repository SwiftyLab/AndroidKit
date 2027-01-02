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

/// A key press: hardware keyboards' keys arrive as presses (`pressesBegan` / `pressesEnded`), as on iOS.
open class UIPress: NSObject {
    open internal(set) var phase: UIPress.Phase
    /// Arrows, select (Enter, D-pad center), menu (Escape, Menu) and play/pause have their own types;
    /// other keys report `.select` and are told apart by `key`.
    open internal(set) var type: UIPress.PressType
    open internal(set) var timestamp: TimeInterval
    open internal(set) var key: UIKey?
    open internal(set) weak var responder: UIResponder?
    open internal(set) weak var window: UIWindow?
    open var force: CGFloat { phase == .ended || phase == .cancelled ? 0 : 1 }
    open var gestureRecognizers: [UIGestureRecognizer]? { nil }

    init(phase: UIPress.Phase, type: UIPress.PressType, timestamp: TimeInterval, key: UIKey?,
         responder: UIResponder?, window: UIWindow?) {
        self.phase = phase
        self.type = type
        self.timestamp = timestamp
        self.key = key
        self.responder = responder
        self.window = window
        super.init()
    }

    // MARK: @generated stubs begin UIPress
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UIPressesEvent: UIEvent {
    var _presses: Set<UIPress> = []
    var _modifierFlags: UIKeyModifierFlags = []

    open override var type: UIEvent.EventType { .presses }
    open var allPresses: Set<UIPress> { _presses }
    open override var modifierFlags: UIKeyModifierFlags { _modifierFlags }

    /// Presses don't go to gesture recognizers on Android yet.
    @discardableResult open func presses(for gesture: UIGestureRecognizer) -> Set<UIPress> {
        _presses.filter { $0.gestureRecognizers?.contains { $0 === gesture } ?? false }
    }

    // MARK: @generated stubs begin UIPressesEvent
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UIKey: NSObject {
    open internal(set) var characters: String = ""
    open internal(set) var charactersIgnoringModifiers: String = ""
    open internal(set) var keyCode: UIKeyboardHIDUsage = .keyboardErrorUndefined
    open internal(set) var modifierFlags: UIKeyModifierFlags = []

    public override init() { super.init() }
    /// Keys aren't archived on Android.
    public required init?(coder: NSCoder) { return nil }

    init(_ key: PlatformKey) {
        characters = key.characters
        charactersIgnoringModifiers = key.charactersIgnoringModifiers
        keyCode = _KeyCodes.hidUsage(forAndroidKeyCode: key.code) ?? .keyboardErrorUndefined
        modifierFlags = _KeyCodes.modifierFlags(meta: key.modifiers, code: key.code)
        super.init()
    }

    // MARK: @generated stubs begin UIKey
    // MARK: @generated stubs end
}

/// Android key codes (`AKEYCODE_*`) and meta flags (`AMETA_*`) in UIKit's terms.
enum _KeyCodes {
    static let del: Int32 = 67, forwardDel: Int32 = 112, enter: Int32 = 66, numpadEnter: Int32 = 160

    /// Android key code → USB HID usage, which `UIKey.keyCode` reports.
    static let hidUsages: [Int32: Int] = {
        var map: [Int32: Int] = [:]
        for i in 0..<26 { map[29 + Int32(i)] = 4 + i }            // A…Z
        for i in 1...9 { map[7 + Int32(i)] = 29 + i }             // 1…9
        map[7] = 39                                               // 0
        for i in 0..<12 { map[131 + Int32(i)] = 58 + i }          // F1…F12
        for i in 1...9 { map[144 + Int32(i)] = 88 + i }           // keypad 1…9
        map[144] = 98                                             // keypad 0
        let pairs: [(Int32, Int)] = [
            (66, 40), (111, 41), (67, 42), (61, 43), (62, 44), (69, 45), (70, 46), (71, 47), (72, 48), (73, 49),
            (74, 51), (75, 52), (68, 53), (55, 54), (56, 55), (76, 56), (115, 57), (120, 70), (116, 71), (121, 72),
            (124, 73), (122, 74), (92, 75), (112, 76), (123, 77), (93, 78), (22, 79), (21, 80), (20, 81), (19, 82),
            (143, 83), (154, 84), (155, 85), (156, 86), (157, 87), (160, 88), (158, 99), (161, 103), (159, 133),
            (82, 118), (164, 127), (24, 128), (25, 129),
            (113, 224), (59, 225), (57, 226), (117, 227), (114, 228), (60, 229), (58, 230), (118, 231),
        ]
        for (code, usage) in pairs { map[code] = usage }
        return map
    }()

    static func hidUsage(forAndroidKeyCode code: Int32) -> UIKeyboardHIDUsage? {
        hidUsages[code].flatMap { UIKeyboardHIDUsage(rawValue: CFIndex($0)) }
    }

    static func isNumericPad(_ code: Int32) -> Bool { (143...161).contains(code) }

    static func modifierFlags(meta: UInt32, code: Int32) -> UIKeyModifierFlags {
        var flags: UIKeyModifierFlags = []
        if meta & KeyCodes.shiftOn != 0 { flags.insert(.shift) }
        if meta & KeyCodes.altOn != 0 { flags.insert(.alternate) }
        if meta & KeyCodes.ctrlOn != 0 { flags.insert(.control) }
        if meta & KeyCodes.metaOn != 0 { flags.insert(.command) }
        if meta & KeyCodes.capsLockOn != 0 { flags.insert(.alphaShift) }
        if isNumericPad(code) { flags.insert(.numericPad) }
        return flags
    }

    static func pressType(forAndroidKeyCode code: Int32) -> UIPress.PressType {
        switch code {
        case 19: .upArrow
        case 20: .downArrow
        case 21: .leftArrow
        case 22: .rightArrow
        case 111, 82: .menu          // ESCAPE, MENU
        case 85, 126, 127: .playPause // MEDIA_PLAY_PAUSE, MEDIA_PLAY, MEDIA_PAUSE
        default: .select              // DPAD_CENTER, ENTER, and every other key
        }
    }
}
