import Foundation
import CoreGraphics
import UIKitFoundationShims
import UIKitPlatform

// Keyboard input: hardware keys become presses on the responder chain, and keys that type text go to the
// first responder when it adopts UIKeyInput. A UIKeyInput responder shows the soft keyboard while it's
// first responder, and the keyboard's frame is announced with UIResponder's keyboard notifications.
//
// When the platform gives the input method an input connection (`InputConnectionService`), the input
// method edits the first responder through UITextInput (see InputConnection.swift): composing text,
// suggestions and the keyboard's traits. Without one, the soft keyboard reaches NativeActivity as key events
// only; text an input method commits without key codes arrives as a soft key whose characters the JNI
// service reads (see `TextInputService.committedText`).

/// The text session: which responder receives typed text, and the soft keyboard it needs.
@MainActor final class _TextInputSession {
    static let shared = _TextInputSession()

    /// What UIKit last asked the platform for.
    private(set) var isKeyboardRequested = false
    /// Set while `becomeFirstResponder` resigns the previous responder, so the keyboard isn't hidden
    /// between two text responders.
    var isSwitchingResponders = false

    /// The first responder, when it takes text.
    var keyInput: (any UIKeyInput)? { UIResponder._firstResponder as? any UIKeyInput }

    /// The first responder changed: show the keyboard for a text responder, hide it otherwise. A new text
    /// responder always asks, as the user may have hidden the keyboard (back gesture, the keyboard's own
    /// button) without UIKit knowing.
    func firstResponderDidChange() {
        guard !isSwitchingResponders else { return }
        _InputConnection.shared.responderDidChange()
        _TextInteractions.firstResponderDidChange()
        _FocusEngine.firstResponderDidChange(to: UIResponder._firstResponder)
        if wantsInput { _InputViews.shared.hiddenByUser = false }
        setKeyboard(wantsInput, again: true)
    }

    /// A presentation came or went: the keyboard hides while a sheet or a full-screen controller covers the
    /// first responder's screen, which stays first responder, and comes back after, as on iOS.
    func presentationDidChange() {
        guard wantsInput else { return }
        let covered = isCovered
        guard covered != isHiddenByPresentation else { return }
        setKeyboard(true)
    }

    /// The keyboard is hidden because the first responder's screen is covered.
    private var isHiddenByPresentation = false

    /// Whether a presented controller covers the first responder's screen. Popovers and alerts leave the keyboard.
    private var isCovered: Bool {
        guard let view = UIResponder._firstResponder as? UIView, let root = view.window?.rootViewController else { return false }
        var top = root._topmostPresentedInHierarchy
        while let controller = top, let content = controller.viewIfLoaded, !view.isDescendant(of: content) {
            let presentation = controller._presentation.active
            if !controller.isBeingDismissed, !(presentation is UIPopoverPresentationController), !(controller is UIAlertController) { return true }
            top = controller.presentingViewController.flatMap { $0._presentation.presenting == nil ? nil : $0 }
        }
        return false
    }

    /// The first responder takes text, or shows input views of its own (InputViews.swift).
    var wantsInput: Bool { keyInput != nil || _InputViews.wantsViews(UIResponder._firstResponder) }

    /// A text responder that is already first responder was asked again (e.g. tapped after the user hid the
    /// keyboard with the back gesture), or reloaded its input views: show the keyboard again.
    func reshowKeyboard() {
        guard wantsInput else { return }
        _InputConnection.shared.keyboardRequested()
        _InputViews.shared.hiddenByUser = false
        setKeyboard(true, again: true)
    }

    /// The platform's window appeared: back from the background, or in an activity the system recreated,
    /// whose input connection service is new. A text responder that is still first responder starts input on
    /// a service that hasn't met it, before the platform shows the keyboard again for it.
    func platformWindowDidAppear() {
        guard keyInput != nil else { return }
        _InputConnection.shared.keyboardRequested()
    }

    /// `reloadInputViews()`: the input method takes the responder's traits again, and the keyboard shows.
    func reloadInputViews() {
        _InputConnection.shared.responderDidChange()
        reshowKeyboard()
    }

    /// Shows or hides the keyboard or the responder's input views. With `again` it asks for the system keyboard
    /// even if it did before.
    private func setKeyboard(_ wanted: Bool, again: Bool = false) {
        isHiddenByPresentation = wanted && isCovered
        let visible = wanted && !isHiddenByPresentation
        // A responder with its own input view gets that instead of the system keyboard.
        _InputViews.shared.update(visible: visible)
        let system = visible && keyInput != nil && !_InputViews.replacesKeyboard(UIResponder._firstResponder)
        guard system != isKeyboardRequested || system && again else { return }
        isKeyboardRequested = system
        Platforms.current?.setSoftKeyboardVisible(system)
    }

    /// Types a key into the text responder. Returns whether the key edited text.
    func insert(_ key: PlatformKey) -> Bool {
        guard key.isDown, let input = keyInput else { return false }
        // Text controls move the caret and select with arrows, Home and End, and take Ctrl shortcuts.
        if let editing = input as? any _TextKeyCommands, editing._handleEditingKey(code: key.code, modifiers: key.modifiers) { return true }
        // Shortcuts (Ctrl, Meta) don't type.
        guard key.modifiers & (KeyCodes.ctrlOn | KeyCodes.metaOn) == 0 else { return false }
        switch key.code {
        case _KeyCodes.del:
            input.deleteBackward()
            return true
        case _KeyCodes.enter, _KeyCodes.numpadEnter:
            input.insertText("\n")
            return true
        case _KeyCodes.forwardDel:
            return false
        default:
            let text = Self.typedText(key.characters)
            guard !text.isEmpty else { return false }
            input.insertText(text)
            return true
        }
    }

    /// The printable part of what a key typed: no control characters but tab and newline.
    static func typedText(_ characters: String) -> String {
        String(String.UnicodeScalarView(characters.unicodeScalars.filter {
            $0 == "\t" || $0 == "\n" || ($0.value >= 0x20 && $0.value != 0x7F && !(0x80...0x9F).contains($0.value))
        }))
    }
}

/// Delivers keys: as presses up the responder chain from the first responder (or the key window), then,
/// if no responder handled the press, as text to a UIKeyInput first responder. Soft keyboard keys only type.
@MainActor enum _KeyRouter {
    /// Set when a press reaches the end of the responder chain unhandled (UIResponder's default
    /// implementations pass presses on to `next`).
    static var pressReachedEnd = false
    /// Keys held down, who got their press (so the release goes there too), and whether a responder
    /// handled it (so auto-repeat types only when the first press did).
    private static var held: [Int32: (press: UIPress, responder: UIResponder, handled: Bool)] = [:]

    /// Returns whether UIKit handled the key; unhandled keys (e.g. volume) go back to the system.
    static func handle(_ key: PlatformKey, app: UIApplication) -> Bool {
        let session = _TextInputSession.shared
        if key.isFromSoftKeyboard {
            return key.isDown ? session.insert(key) : session.keyInput != nil
        }
        // Key commands (and Tab between text fields) come first (Interaction/KeyCommands.swift).
        if _KeyCommandRouter.handle(key) { return true }
        if key.isDown, key.repeatCount > 0 {
            // Auto-repeat types again, unless a responder took the press; the press itself stays down.
            if let down = held[key.code], down.handled { return true }
            return session.insert(key) || held[key.code] != nil
        }
        let handledAsPress = deliverPress(key, app: app)
        if !handledAsPress, session.insert(key) { return true }
        // Tab, the arrows and select keys nobody took move or use focus (Interaction/Focus).
        if !handledAsPress, key.isDown, _FocusEngine.handleKey(code: key.code, shift: key.modifiers & KeyCodes.shiftOn != 0) { return true }
        return handledAsPress
    }

    /// Sends `pressesBegan` or `pressesEnded`; returns whether a responder handled it.
    private static func deliverPress(_ key: PlatformKey, app: UIApplication) -> Bool {
        let target: UIResponder
        let press: UIPress
        if key.isDown {
            target = UIResponder._firstResponder ?? app.keyWindow ?? app
            press = UIPress(phase: .began, type: _KeyCodes.pressType(forAndroidKeyCode: key.code), timestamp: key.timestamp,
                            key: UIKey(key), responder: target, window: (target as? UIView)?.window ?? app.keyWindow)
            held[key.code] = (press, target, false)
        } else if let down = held.removeValue(forKey: key.code) {
            target = down.responder
            press = down.press
            press.phase = .ended
            press.timestamp = key.timestamp
            press.key = UIKey(key)
        } else {
            return false
        }
        let event = UIPressesEvent()
        event.timestamp = key.timestamp
        event._presses = [press]
        event._modifierFlags = press.key?.modifierFlags ?? []
        pressReachedEnd = false
        if key.isDown { target.pressesBegan([press], with: event) } else { target.pressesEnded([press], with: event) }
        if key.isDown, !pressReachedEnd { held[key.code]?.handled = true }
        return !pressReachedEnd
    }
}

/// Posts UIResponder's keyboard notifications when the soft keyboard's height changes.
@MainActor enum _KeyboardFrames {
    /// The input or accessory views changed: works the height out again from the system keyboard's.
    static func refresh() {
        update(height: _InputViews.shared.systemHeight, screen: UIScreen.main.bounds)
    }

    /// The keyboard's current height, in points; 0 while hidden.
    static var height: CGFloat = 0
    static let animationDuration = 0.25
    /// UIView.AnimationCurve 7, the keyboard's curve on iOS.
    static let animationCurve = 7

    /// The notifications a change from `old` to `new` points tall posts, in order, with their userInfo.
    /// Frames are in screen coordinates: the keyboard along the bottom, or just below the screen when hidden.
    static func notifications(from old: CGFloat, to new: CGFloat, in screen: CGRect) -> [(NSNotification.Name, [AnyHashable: Any])] {
        guard old != new else { return [] }
        func frame(_ height: CGFloat, shown: Bool) -> CGRect {
            CGRect(x: screen.minX, y: shown ? screen.maxY - height : screen.maxY, width: screen.width, height: height)
        }
        let begin = old > 0 ? frame(old, shown: true) : frame(new, shown: false)
        let end = new > 0 ? frame(new, shown: true) : frame(old, shown: false)
        let info: [AnyHashable: Any] = [
            UIResponder.keyboardFrameBeginUserInfoKey: NSValue(cgRect: begin),
            UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: end),
            UIResponder.keyboardAnimationDurationUserInfoKey: NSNumber(value: animationDuration),
            UIResponder.keyboardAnimationCurveUserInfoKey: NSNumber(value: animationCurve),
            UIResponder.keyboardIsLocalUserInfoKey: NSNumber(value: true),
        ]
        let will = new > 0 ? UIResponder.keyboardWillShowNotification : UIResponder.keyboardWillHideNotification
        let did = new > 0 ? UIResponder.keyboardDidShowNotification : UIResponder.keyboardDidHideNotification
        return [(will, info), (UIResponder.keyboardWillChangeFrameNotification, info),
                (did, info), (UIResponder.keyboardDidChangeFrameNotification, info)]
    }

    /// The platform reported the keyboard's height (points). The keyboard has already moved by then, so the
    /// "will" and "did" notifications are posted together.
    static func update(height system: CGFloat, screen: CGRect) {
        // The system keyboard's height, or a custom input view's, plus an accessory view (InputViews.swift).
        let new = _InputViews.shared.keyboardHeight(system: system, screen: screen)
        let old = height
        height = new
        if old == 0, new > 0 { _InputModes.refresh() }
        if old != new { keyboardGuidesNeedUpdate() }
        for (name, info) in notifications(from: old, to: new, in: screen) {
            NotificationCenter.default.post(name: name, object: nil, userInfo: info)
        }
        // Once the layout has made room for a bigger keyboard, the text being edited scrolls back into view.
        if new > old {
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let responder = UIResponder._firstResponder as? UIView else { return }
                    responder.window?.layoutIfNeeded()
                    if let field = responder as? UITextField { field._scrollIntoView(animated: true) }
                    if let view = responder as? UITextView {
                        // The caret in the text view's own content first: the view may have shrunk.
                        view._scrollToCaret()
                        view._scrollIntoView(animated: true)
                    }
                }
            }
        }
    }
}

// NSValue's CGRect, CGPoint and CGSize boxes, which keyboard notifications use.
extension NSValue {
    public convenience init(cgRect rect: CGRect) { self.init(rect: rect) }
    public convenience init(cgPoint point: CGPoint) { self.init(point: point) }
    public convenience init(cgSize size: CGSize) { self.init(size: size) }
    public var cgRectValue: CGRect { rectValue }
    public var cgPointValue: CGPoint { pointValue }
    public var cgSizeValue: CGSize { sizeValue }
}
