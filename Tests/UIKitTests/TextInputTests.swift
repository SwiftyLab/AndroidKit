import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

/// A view that takes typed text through `UIKeyInput`.
@MainActor private final class TypingView: UIView, UIKeyInput {
    var text = ""
    var hasText: Bool { !text.isEmpty }
    func insertText(_ string: String) { text += string }
    func deleteBackward() { if !text.isEmpty { text.removeLast() } }
    override var canBecomeFirstResponder: Bool { true }
}

/// A view that handles presses itself.
@MainActor private final class PressCatcher: UIView {
    var began: [UIPress] = []
    var ended: [UIPress] = []
    override var canBecomeFirstResponder: Bool { true }
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) { began += presses }
    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) { ended += presses }
}

private func key(_ code: Int32, down: Bool = true, _ characters: String = "", soft: Bool = false,
                 modifiers: UInt32 = 0, repeatCount: Int = 0) -> PlatformKey {
    PlatformKey(code: code, isDown: down, characters: characters, modifiers: modifiers, timestamp: 1,
                isFromSoftKeyboard: soft, repeatCount: repeatCount)
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct TextInputTests {
    let platform: HeadlessPlatform
    let app = UIApplication()

    init() {
        platform = HeadlessPlatform()
    }

    /// Makes this test's platform the current one. Other suites leave their own, so each
    /// test that uses the platform calls this first.
    private func install() {
        Platforms.current = platform
        _ = UIResponder._firstResponder?.resignFirstResponder()
        platform.softKeyboardRequests = []
    }

    // MARK: Key codes

    @Test func androidKeyCodesMapToHIDUsages() {
        #expect(_KeyCodes.hidUsage(forAndroidKeyCode: 29) == .keyboardA)
        #expect(_KeyCodes.hidUsage(forAndroidKeyCode: 54) == .keyboardZ)
        #expect(_KeyCodes.hidUsage(forAndroidKeyCode: 7) == .keyboard0)
        #expect(_KeyCodes.hidUsage(forAndroidKeyCode: 8) == .keyboard1)
        #expect(_KeyCodes.hidUsage(forAndroidKeyCode: 66) == .keyboardReturnOrEnter)
        #expect(_KeyCodes.hidUsage(forAndroidKeyCode: 67) == .keyboardDeleteOrBackspace)
        #expect(_KeyCodes.hidUsage(forAndroidKeyCode: 112) == .keyboardDeleteForward)
        #expect(_KeyCodes.hidUsage(forAndroidKeyCode: 62) == .keyboardSpacebar)
        #expect(_KeyCodes.hidUsage(forAndroidKeyCode: 19) == .keyboardUpArrow)
        #expect(_KeyCodes.hidUsage(forAndroidKeyCode: 22) == .keyboardRightArrow)
        #expect(_KeyCodes.hidUsage(forAndroidKeyCode: 131) == .keyboardF1)
        #expect(_KeyCodes.hidUsage(forAndroidKeyCode: 142) == .keyboardF12)
        #expect(_KeyCodes.hidUsage(forAndroidKeyCode: 144) == .keypad0)
        #expect(_KeyCodes.hidUsage(forAndroidKeyCode: 145) == .keypad1)
        #expect(_KeyCodes.hidUsage(forAndroidKeyCode: 59) == .keyboardLeftShift)
        #expect(_KeyCodes.hidUsage(forAndroidKeyCode: 4) == nil) // BACK has no HID usage
    }

    @Test func metaStateMapsToModifierFlags() {
        let flags = _KeyCodes.modifierFlags(meta: KeyCodes.shiftOn | KeyCodes.ctrlOn | KeyCodes.capsLockOn, code: 29)
        #expect(flags == [.shift, .control, .alphaShift])
        #expect(_KeyCodes.modifierFlags(meta: KeyCodes.altOn | KeyCodes.metaOn, code: 29) == [.alternate, .command])
        #expect(_KeyCodes.modifierFlags(meta: 0, code: 145) == .numericPad)
        #expect(_KeyCodes.pressType(forAndroidKeyCode: 19) == .upArrow)
        #expect(_KeyCodes.pressType(forAndroidKeyCode: 21) == .leftArrow)
        #expect(_KeyCodes.pressType(forAndroidKeyCode: 23) == .select)
    }

    @Test func basicCharactersFollowAUSLayout() {
        #expect(KeyCodes.basicCharacters(code: 29, modifiers: 0) == "a")
        #expect(KeyCodes.basicCharacters(code: 29, modifiers: KeyCodes.shiftOn) == "A")
        #expect(KeyCodes.basicCharacters(code: 29, modifiers: KeyCodes.capsLockOn) == "A")
        #expect(KeyCodes.basicCharacters(code: 29, modifiers: KeyCodes.capsLockOn | KeyCodes.shiftOn) == "a")
        #expect(KeyCodes.basicCharacters(code: 7, modifiers: 0) == "0")
        #expect(KeyCodes.basicCharacters(code: 8, modifiers: KeyCodes.shiftOn) == "!")
        #expect(KeyCodes.basicCharacters(code: 55, modifiers: KeyCodes.shiftOn) == "<")
        #expect(KeyCodes.basicCharacters(code: 62, modifiers: 0) == " ")
        #expect(KeyCodes.basicCharacters(code: 19, modifiers: 0) == nil)
        #expect(_TextInputSession.typedText("a\u{7F}\u{1B}b\n") == "ab\n")
    }

    // MARK: First responder and the keyboard

    @Test func textResponderShowsAndHidesTheKeyboard() {
        install()
        let first = TypingView(frame: .zero), second = TypingView(frame: .zero)
        #expect(first.becomeFirstResponder())
        #expect(platform.softKeyboardRequests == [true])
        // Moving between text responders keeps the keyboard up, with no hide in between (the new responder
        // asks again, in case the user hid it).
        #expect(second.becomeFirstResponder())
        #expect(platform.softKeyboardRequests == [true, true])
        #expect(second.resignFirstResponder())
        #expect(platform.softKeyboardRequests == [true, true, false])
        // A responder that doesn't take text hides it too.
        #expect(first.becomeFirstResponder())
        #expect(PressCatcher(frame: .zero).becomeFirstResponder())
        #expect(platform.softKeyboardRequests == [true, true, false, true, false])
    }

    @Test func aNewTextResponderShowsTheKeyboardTheUserHid() {
        install()
        let first = TypingView(frame: .zero), second = TypingView(frame: .zero)
        first.becomeFirstResponder()
        // The user hides the keyboard with the back key, which the platform handles without UIKit.
        Platforms.current?.setSoftKeyboardVisible(false)
        second.becomeFirstResponder()
        #expect(platform.softKeyboardRequests == [true, false, true])
        second.resignFirstResponder()
    }

    @Test func autoRepeatDoesNotTypeAPressAResponderTook() {
        install()
        final class Consuming: UIView, UIKeyInput {
            var text = ""
            var hasText: Bool { !text.isEmpty }
            func insertText(_ string: String) { text += string }
            func deleteBackward() {}
            override var canBecomeFirstResponder: Bool { true }
            override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {}
        }
        let view = Consuming(frame: .zero)
        view.becomeFirstResponder()
        #expect(_KeyRouter.handle(key(29, "a"), app: app))
        #expect(_KeyRouter.handle(key(29, "a", repeatCount: 1), app: app))
        #expect(_KeyRouter.handle(key(29, "a", repeatCount: 2), app: app))
        _ = _KeyRouter.handle(key(29, down: false, "a"), app: app)
        #expect(view.text == "")
        view.resignFirstResponder()
    }

    @Test func askingAgainShowsTheKeyboardAgain() {
        install()
        let view = TypingView(frame: .zero)
        view.becomeFirstResponder()
        // The user hid it with the back gesture; tapping the view asks again.
        view.becomeFirstResponder()
        view.reloadInputViews()
        #expect(platform.softKeyboardRequests == [true, true, true])
        view.resignFirstResponder()
    }

    // MARK: Typing

    @Test func softKeyboardKeysTypeIntoTheFirstResponder() {
        install()
        let view = TypingView(frame: .zero)
        view.becomeFirstResponder()
        for c in "hi" {
            let code = Int32(c.asciiValue! - 97 + 29)
            #expect(_KeyRouter.handle(key(code, String(c), soft: true), app: app))
            #expect(_KeyRouter.handle(key(code, down: false, String(c), soft: true), app: app))
        }
        #expect(view.text == "hi")
        #expect(_KeyRouter.handle(key(_KeyCodes.del, soft: true), app: app))
        #expect(view.text == "h")
        #expect(_KeyRouter.handle(key(_KeyCodes.enter, "\n", soft: true), app: app))
        #expect(view.text == "h\n")
        view.resignFirstResponder()
    }

    @Test func hardwareKeysTypeWhenNoResponderTakesThePress() {
        install()
        let view = TypingView(frame: .zero)
        view.becomeFirstResponder()
        #expect(_KeyRouter.handle(key(29, "a"), app: app))
        #expect(_KeyRouter.handle(key(29, down: false, "a"), app: app) == false)
        // Auto-repeat types again.
        #expect(_KeyRouter.handle(key(29, "a", repeatCount: 1), app: app))
        // Shortcuts and keys that type nothing don't.
        #expect(_KeyRouter.handle(key(29, "a", modifiers: KeyCodes.ctrlOn), app: app) == false)
        #expect(_KeyRouter.handle(key(19), app: app) == false)
        #expect(view.text == "aa")
        view.resignFirstResponder()
    }

    @Test func pressesGoToTheFirstResponder() throws {
        install()
        let view = PressCatcher(frame: .zero)
        view.becomeFirstResponder()
        #expect(_KeyRouter.handle(key(29, "A", modifiers: KeyCodes.shiftOn), app: app))
        #expect(_KeyRouter.handle(key(29, down: false, "A", modifiers: KeyCodes.shiftOn), app: app))
        let press = try #require(view.began.first)
        #expect(view.ended.first === press)
        #expect(press.phase == .ended)
        #expect(press.responder === view)
        #expect(press.key?.keyCode == .keyboardA)
        #expect(press.key?.characters == "A")
        #expect(press.key?.modifierFlags == .shift)
        view.resignFirstResponder()
    }

    @Test func aResponderThatTakesThePressStopsTyping() {
        install()
        final class Consuming: UIView, UIKeyInput {
            var text = ""
            var hasText: Bool { !text.isEmpty }
            func insertText(_ string: String) { text += string }
            func deleteBackward() {}
            override var canBecomeFirstResponder: Bool { true }
            override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {}
        }
        let view = Consuming(frame: .zero)
        view.becomeFirstResponder()
        #expect(_KeyRouter.handle(key(29, "a"), app: app))
        #expect(view.text == "")
        view.resignFirstResponder()
    }

    @Test func unhandledKeysGoBackToTheSystem() {
        install()
        // Volume up, with no responder: the system should change the volume.
        #expect(_KeyRouter.handle(key(24), app: app) == false)
        #expect(_KeyRouter.handle(key(24, down: false), app: app) == false)
    }

    // MARK: Keyboard notifications

    @Test func keyboardNotificationsCarryFrames() throws {
        install()
        let screen = CGRect(x: 0, y: 0, width: 400, height: 800)
        let shown = _KeyboardFrames.notifications(from: 0, to: 300, in: screen)
        #expect(shown.map(\.0) == [UIResponder.keyboardWillShowNotification, UIResponder.keyboardWillChangeFrameNotification,
                                   UIResponder.keyboardDidShowNotification, UIResponder.keyboardDidChangeFrameNotification])
        let info = try #require(shown.first?.1)
        let end = try #require(info[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)
        let begin = try #require(info[UIResponder.keyboardFrameBeginUserInfoKey] as? NSValue)
        #expect(end.cgRectValue == CGRect(x: 0, y: 500, width: 400, height: 300))
        #expect(begin.cgRectValue == CGRect(x: 0, y: 800, width: 400, height: 300))
        #expect((info[UIResponder.keyboardAnimationDurationUserInfoKey] as? NSNumber)?.doubleValue == 0.25)
        #expect((info[UIResponder.keyboardIsLocalUserInfoKey] as? NSNumber)?.boolValue == true)

        let hidden = _KeyboardFrames.notifications(from: 300, to: 0, in: screen)
        #expect(hidden.map(\.0).first == UIResponder.keyboardWillHideNotification)
        #expect(hidden.map(\.0)[2] == UIResponder.keyboardDidHideNotification)
        let hideEnd = try #require(hidden.first?.1[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)
        #expect(hideEnd.cgRectValue == CGRect(x: 0, y: 800, width: 400, height: 300))
        #expect(_KeyboardFrames.notifications(from: 300, to: 300, in: screen).isEmpty)
    }

    /// The whole path: the platform reports the keyboard's height in pixels, and keys, through the app host.
    @Test func appHostRoutesKeysAndKeyboardHeight() {
        install()
        platform.display = DisplayInfo(width: 800, height: 1600, scale: 2)
        _UIApplicationRun(delegateType: nil)
        let window = UIWindow(frame: UIScreen.main.bounds)
        let view = TypingView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        window.addSubview(view)
        window.makeKeyAndVisible()
        view.becomeFirstResponder()
        #expect(platform.key(key(36, "h")))
        #expect(view.text == "h")

        var received: [(NSNotification.Name, CGRect)] = []
        let names = [UIResponder.keyboardDidShowNotification, UIResponder.keyboardDidHideNotification]
        let observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { note in
                let frame = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue ?? .null
                received.append((note.name, frame))
            }
        }
        defer { for o in observers { NotificationCenter.default.removeObserver(o) } }
        platform.client?.platformWindowDidChange(DisplayInfo(width: 800, height: 1600, scale: 2, keyboardHeight: 600))
        platform.client?.platformWindowDidChange(DisplayInfo(width: 800, height: 1600, scale: 2, keyboardHeight: 0))
        #expect(received.map(\.0) == names)
        #expect(received.first?.1 == CGRect(x: 0, y: 500, width: 400, height: 300))
        // The keyboard isn't part of the safe area, as on iOS.
        #expect(window.safeAreaInsets == .zero)
        view.resignFirstResponder()
        window.isHidden = true
    }
}
}
