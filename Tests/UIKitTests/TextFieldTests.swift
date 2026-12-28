import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

/// Records what a text field's delegate is asked, and answers as told.
@MainActor private final class FieldDelegate: NSObject, UITextFieldDelegate {
    var calls: [String] = []
    var allowBegin = true
    var allowChange = true
    var allowReturn = true
    var allowClear = true
    var changes: [(NSRange, String)] = []

    func textFieldShouldBeginEditing(_ textField: UITextField) -> Bool { calls.append("shouldBegin"); return allowBegin }
    func textFieldDidBeginEditing(_ textField: UITextField) { calls.append("didBegin") }
    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        changes.append((range, string))
        return allowChange
    }
    func textFieldShouldReturn(_ textField: UITextField) -> Bool { calls.append("shouldReturn"); return allowReturn }
    func textFieldShouldClear(_ textField: UITextField) -> Bool { calls.append("shouldClear"); return allowClear }
    func textFieldDidEndEditing(_ textField: UITextField) { calls.append("didEnd") }
}

/// A delegate with none of the optional methods: every edit is allowed.
@MainActor private final class EmptyFieldDelegate: NSObject, UITextFieldDelegate {}

/// A delegate that sets the text itself, shorter, and still allows the edit.
@MainActor private final class TrimmingFieldDelegate: NSObject, UITextFieldDelegate {
    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        textField.text = String((textField.text ?? "").prefix(1))
        return true
    }
}

@MainActor private func softKey(_ characters: String, code: Int32 = 0) -> PlatformKey {
    PlatformKey(code: code, isDown: true, characters: characters, modifiers: 0, timestamp: 1, isFromSoftKeyboard: true)
}

@MainActor private func hardKey(_ code: Int32, modifiers: UInt32 = 0) -> PlatformKey {
    PlatformKey(code: code, isDown: true, characters: "", modifiers: modifiers, timestamp: 1)
}

/// Whether the test fonts are there: geometry checks need laid-out text.
@MainActor func hasTestFonts() -> Bool { UIFont.systemFont(ofSize: 17)._face != nil }

extension SharedStateTests {
@MainActor @Suite(.serialized) struct TextFieldTests {
    let platform = HeadlessPlatform()
    let app = UIApplication()

    /// Delivers a key as the platform would; returns whether UIKit handled it.
    private func send(_ key: PlatformKey) -> Bool { _KeyRouter.handle(key, app: app) }

    private func install() {
        Platforms.current = platform
        _Fonts._collection = nil
        _ = UIResponder._firstResponder?.resignFirstResponder()
        platform.softKeyboardRequests = []
    }

    private func field(_ text: String = "") -> UITextField {
        let f = UITextField(frame: CGRect(x: 0, y: 0, width: 200, height: 34))
        f.borderStyle = .roundedRect
        f.text = text
        f.layoutIfNeeded()
        return f
    }

    // MARK: Text and editing

    @Test func typingEditsTheTextAndSendsEvents() {
        install()
        let f = field()
        var events: [String] = []
        f.addAction(UIAction { _ in events.append("begin") }, for: .editingDidBegin)
        f.addAction(UIAction { _ in events.append("changed") }, for: .editingChanged)
        f.addAction(UIAction { _ in events.append("end") }, for: .editingDidEnd)
        var notified = 0
        let observer = NotificationCenter.default.addObserver(forName: UITextField.textDidChangeNotification, object: f, queue: nil) { _ in notified += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }

        #expect(f.becomeFirstResponder())
        #expect(f.isEditing)
        #expect(platform.softKeyboardRequests == [true])
        #expect(send(softKey("h")))
        #expect(send(softKey("i")))
        #expect(f.text == "hi")
        #expect(f.hasText)
        f.deleteBackward()
        #expect(f.text == "h")
        #expect(f.resignFirstResponder())
        #expect(!f.isEditing)
        #expect(platform.softKeyboardRequests == [true, false])
        #expect(events == ["begin", "changed", "changed", "changed", "end"])
        #expect(notified == 3)
    }

    /// A delegate that sets the text while it's asked about an edit, and allows it, doesn't make the edit reach
    /// past the text: it applies to what's there.
    @Test func anEditAfterTheDelegateShortensTheTextStaysInside() {
        install()
        let f = field("stone")
        let delegate = TrimmingFieldDelegate()
        f.delegate = delegate
        #expect(f.becomeFirstResponder())
        f.deleteBackward()
        #expect(f.text == "s")
        f.deleteBackward()
        #expect(f.text?.isEmpty == true)
        #expect(f.resignFirstResponder())
    }

    @Test func textAndPlaceholderProperties() {
        install()
        let f = field("abc")
        #expect(f.text == "abc")
        #expect(f.attributedText?.string == "abc")
        #expect((f.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont) == f.font)
        f.placeholder = "Name"
        #expect(f.placeholder == "Name")
        #expect(f.attributedPlaceholder?.string == "Name")
        f.text = nil
        #expect(f.text == "")
        #expect(!f.hasText)
        // A field is one line: newlines become spaces.
        f.text = "a\nb"
        #expect(f.text == "a b")
        f.attributedText = NSAttributedString(string: "styled", attributes: [.foregroundColor: UIColor.red])
        #expect(f.text == "styled")
    }

    @Test func delegateControlsEditing() {
        install()
        let f = field("ab")
        let d = FieldDelegate()
        f.delegate = d
        d.allowBegin = false
        #expect(!f.becomeFirstResponder())
        #expect(!f.isFirstResponder)
        d.allowBegin = true
        #expect(f.becomeFirstResponder())
        f.insertText("c")
        #expect(d.changes.count == 1)
        #expect(d.changes[0].0 == NSRange(location: 2, length: 0))
        #expect(d.changes[0].1 == "c")
        d.allowChange = false
        f.insertText("d")
        f.deleteBackward()
        #expect(f.text == "abc")
        #expect(d.changes.last?.0 == NSRange(location: 2, length: 1))
        #expect(d.changes.last?.1 == "")
        #expect(f.resignFirstResponder())
        #expect(d.calls == ["shouldBegin", "shouldBegin", "didBegin", "didEnd"])
    }

    @Test func aDelegateWithoutOptionalMethodsAllowsEverything() {
        install()
        let f = field()
        let d = EmptyFieldDelegate()
        f.delegate = d
        #expect(f.becomeFirstResponder())
        f.insertText("ok")
        #expect(f.text == "ok")
        f.insertText("\n")
        #expect(f.text == "ok")
    }

    @Test func returnAsksTheDelegateAndEndsEditingOnExit() {
        install()
        let f = field("x")
        let d = FieldDelegate()
        f.delegate = d
        var events: [String] = []
        f.addAction(UIAction { _ in events.append("primary") }, for: .primaryActionTriggered)
        f.becomeFirstResponder()
        // Enter from the soft keyboard: no newline in a field.
        #expect(send(softKey("\n", code: 66)))
        #expect(f.text == "x")
        #expect(events == ["primary"])
        #expect(f.isFirstResponder)
        f.addAction(UIAction { _ in events.append("exit") }, for: .editingDidEndOnExit)
        d.allowReturn = false
        f.insertText("\n")
        #expect(events == ["primary"])
        d.allowReturn = true
        f.insertText("\n")
        #expect(events == ["primary", "exit", "primary"])
        #expect(!f.isFirstResponder)
        #expect(d.calls.filter { $0 == "shouldReturn" }.count == 3)
    }

    @Test func committedTextWithoutKeyCodesTypes() {
        install()
        let f = field()
        f.becomeFirstResponder()
        // An input method's ACTION_MULTIPLE text arrives as a soft key with no key code.
        #expect(send(softKey("héllo 👋🏽")))
        #expect(f.text == "héllo 👋🏽")
        // Delete takes the whole emoji, modifier and all.
        f.deleteBackward()
        #expect(f.text == "héllo ")
    }

    // MARK: Selection and keys

    @Test func selectionKeysAndUITextInput() throws {
        install()
        let f = field("hello world")
        f.becomeFirstResponder()
        let range = try #require(f.selectedTextRange)
        #expect(f.offset(from: f.beginningOfDocument, to: range.start) == 11)
        #expect(f.offset(from: f.beginningOfDocument, to: f.endOfDocument) == 11)

        // Arrows move the caret; Shift extends the selection.
        #expect(send(hardKey(21)))
        #expect(f.offset(from: f.beginningOfDocument, to: f.selectedTextRange!.start) == 10)
        #expect(send(hardKey(21, modifiers: KeyCodes.shiftOn)))
        #expect(send(hardKey(21, modifiers: KeyCodes.shiftOn)))
        let selected = try #require(f.selectedTextRange)
        #expect(f.text(in: selected) == "rl")
        // Typing replaces the selection.
        f.insertText("RL")
        #expect(f.text == "hello woRLd")

        // Ctrl+A selects everything; positions and replace work on it.
        #expect(send(hardKey(29, modifiers: KeyCodes.ctrlOn)))
        let all = try #require(f.selectedTextRange)
        #expect(f.text(in: all) == "hello woRLd")
        let start = try #require(f.position(from: f.beginningOfDocument, offset: 6))
        let end = try #require(f.position(from: start, offset: 5))
        let word = try #require(f.textRange(from: start, to: end))
        #expect(f.text(in: word) == "woRLd")
        #expect(f.compare(start, to: end) == .orderedAscending)
        f.replace(word, withText: "there")
        #expect(f.text == "hello there")
        #expect(f.position(from: f.endOfDocument, offset: 1) == nil)
        // Home and End.
        #expect(send(hardKey(122)))
        #expect(f.offset(from: f.beginningOfDocument, to: f.selectedTextRange!.start) == 0)
        #expect(send(hardKey(123)))
        #expect(f.offset(from: f.beginningOfDocument, to: f.selectedTextRange!.start) == 11)

        // Setting the selected range, then deleting it.
        f.selectedTextRange = f.textRange(from: f.beginningOfDocument, to: f.position(from: f.beginningOfDocument, offset: 6)!)
        f.deleteBackward()
        #expect(f.text == "there")
    }

    @Test func copyCutAndPaste() {
        install()
        let f = field("copy me")
        f.becomeFirstResponder()
        f.selectAll(nil)
        f.copy(nil)
        #expect(UIPasteboard.general.string == "copy me")
        f.cut(nil)
        #expect(f.text == "")
        UIPasteboard.general.string = "two\nlines"
        #expect(send(hardKey(50, modifiers: KeyCodes.ctrlOn)))
        #expect(f.text == "two lines")
    }

    @Test func secureEntryShowsBulletsAndWontCopy() {
        install()
        let f = field()
        f.isSecureTextEntry = true
        f.becomeFirstResponder()
        f.insertText("pa😀s")
        #expect(f.text == "pa😀s")
        f.layoutIfNeeded()
        // One bullet per character; offsets map back to the text.
        #expect(f._editor.secureBoundaries == [0, 1, 2, 4, 5])
        #expect(f._editor.displayOffset(4) == 3)
        #expect(f._editor.textOffset(3) == 4)
        UIPasteboard.general.string = "unchanged"
        f.selectAll(nil)
        f.copy(nil)
        #expect(UIPasteboard.general.string == "unchanged")
    }

    // MARK: Clear button and side views

    @Test func clearButtonShowsWhileEditingAndClears() throws {
        install()
        let f = field("some text")
        let d = FieldDelegate()
        f.delegate = d
        f.clearButtonMode = .whileEditing
        f.layoutIfNeeded()
        let clear = try #require(f.subviews.first { $0 is _TextFieldClearButton } as? UIControl)
        #expect(clear.isHidden)
        f.becomeFirstResponder()
        f.layoutIfNeeded()
        #expect(!clear.isHidden)
        #expect(f.clearButtonRect(forBounds: f.bounds).maxX <= f.bounds.maxX)
        #expect(f.textRect(forBounds: f.bounds).maxX <= clear.frame.minX)
        var changed = 0
        f.addAction(UIAction { _ in changed += 1 }, for: .editingChanged)
        d.allowClear = false
        clear.sendActions(for: .touchUpInside)
        #expect(f.text == "some text")
        d.allowClear = true
        clear.sendActions(for: .touchUpInside)
        #expect(f.text == "")
        #expect(changed == 1)
        f.layoutIfNeeded()
        #expect(clear.isHidden)
    }

    @Test func sideViewsAndRects() {
        install()
        let f = field()
        let left = UIView(frame: CGRect(x: 0, y: 0, width: 30, height: 20))
        let right = UIView(frame: CGRect(x: 0, y: 0, width: 24, height: 24))
        f.leftView = left
        f.leftViewMode = .always
        f.rightView = right
        f.rightViewMode = .unlessEditing
        f.layoutIfNeeded()
        #expect(left.superview === f)
        #expect(left.frame == CGRect(x: 0, y: 7, width: 30, height: 20))
        #expect(right.frame == CGRect(x: 176, y: 5, width: 24, height: 24))
        #expect(!right.isHidden)
        let text = f.textRect(forBounds: f.bounds)
        #expect(text.minX == 30)
        #expect(text.maxX == 176)
        f.becomeFirstResponder()
        f.layoutIfNeeded()
        #expect(right.isHidden)
        #expect(f.editingRect(forBounds: f.bounds).maxX == 193)
    }

    @Test func intrinsicSizeFollowsFontAndBorder() {
        install()
        let f = UITextField()
        f.font = .systemFont(ofSize: 17)
        let plain = f.intrinsicContentSize.height
        #expect(plain == UIFont.systemFont(ofSize: 17).lineHeight.rounded(.up))
        f.borderStyle = .roundedRect
        #expect(f.intrinsicContentSize.height == (UIFont.systemFont(ofSize: 17).lineHeight + 13.5).rounded(.up))
    }

    @Test func endEditingResignsEvenWhenTheDelegateRefuses() {
        install()
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        let f = field()
        container.addSubview(f)
        final class Stubborn: NSObject, UITextFieldDelegate {
            func textFieldShouldEndEditing(_ textField: UITextField) -> Bool { false }
        }
        let d = Stubborn()
        f.delegate = d
        f.becomeFirstResponder()
        #expect(!container.endEditing(false))
        #expect(f.isFirstResponder)
        #expect(container.endEditing(true))
        #expect(!f.isFirstResponder)
    }

    @Test func removingTheFieldsContainerEndsEditing() {
        install()
        let root = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        let container = UIView(frame: root.bounds)
        root.addSubview(container)
        let f = field("abc")
        container.addSubview(f)
        final class Stubborn: NSObject, UITextFieldDelegate {
            func textFieldShouldEndEditing(_ textField: UITextField) -> Bool { false }
        }
        let d = Stubborn()
        f.delegate = d
        #expect(f.becomeFirstResponder())
        container.removeFromSuperview()
        #expect(!f.isFirstResponder)
        #expect(!f.isEditing)
        #expect(platform.softKeyboardRequests == [true, false])
    }

    @Test func endEditingAndTheKeyboardGuideCanBeOverridden() {
        final class Custom: UIView {
            var ended = false
            override func endEditing(_ force: Bool) -> Bool { ended = true; return super.endEditing(force) }
        }
        let v = Custom()
        let base: UIView = v
        #expect(base.endEditing(true))
        #expect(v.ended)
        #expect(v.keyboardLayoutGuide === v.keyboardLayoutGuide)
    }

    @Test func emptyingASecureFieldForgetsItsBullets() {
        install()
        let f = field("pw")
        f.isSecureTextEntry = true
        #expect(f._editor.secureBoundaries != nil)
        f.text = ""
        #expect(f._editor.secureBoundaries == nil)
    }

    // MARK: Geometry (needs fonts)

    @Test func caretFollowsTheTextAndTapsPlaceIt() throws {
        install()
        guard hasTestFonts() else { return }
        let f = field()
        f.becomeFirstResponder()
        f.layoutIfNeeded()
        let empty = f.caretRect(for: f.beginningOfDocument)
        f.insertText("Hello")
        let end = f.caretRect(for: f.endOfDocument)
        #expect(end.minX > empty.minX + 20)
        #expect(end.height > 15)
        #expect(f._editor.caretView.frame.minX == f._canvas.convert(end, from: f).minX)
        // The caret blinks only while editing with nothing selected.
        #expect(!f._editor.caretView.isHidden)
        f.selectAll(nil)
        #expect(f._editor.caretView.isHidden)
        let rects = f.selectionRects(for: try #require(f.selectedTextRange))
        #expect(rects.count == 1)
        #expect(close(rects[0].rect.maxX, end.midX, 1))
        // The position closest to a point inside the text, and past its end.
        let second = try #require(f.position(from: f.beginningOfDocument, offset: 1))
        let point = CGPoint(x: f.caretRect(for: second).midX + 1, y: f.bounds.midY)
        #expect(f.offset(from: f.beginningOfDocument, to: try #require(f.closestPosition(to: point))) == 1)
        let past = try #require(f.closestPosition(to: CGPoint(x: f.bounds.maxX - 5, y: f.bounds.midY)))
        #expect(f.offset(from: f.beginningOfDocument, to: past) == 5)
    }

    @Test func longTextScrollsToKeepTheCaretInView() {
        install()
        guard hasTestFonts() else { return }
        let f = field()
        f.becomeFirstResponder()
        f.insertText(String(repeating: "wide text ", count: 10))
        f.layoutIfNeeded()
        let caret = f.caretRect(for: f.endOfDocument)
        #expect(caret.maxX <= f.bounds.maxX)
        #expect(caret.minX > f.bounds.midX)
        #expect(f._editor.origin.x < 0)
    }

    @Test func spacesTypedAtTheEndOfLongTextScrollTheCaretToo() {
        install()
        guard hasTestFonts() else { return }
        let f = field()
        f.becomeFirstResponder()
        f.insertText(String(repeating: "wide text", count: 10))
        f.layoutIfNeeded()
        let before = f._editor.origin.x
        // Trailing spaces have no width in the line's layout, but the caret moves past each one.
        f.insertText("    ")
        f.layoutIfNeeded()
        let caret = f.caretRect(for: f.endOfDocument)
        #expect(caret.maxX <= f.bounds.maxX)
        #expect(f._editor.origin.x < before)
    }

    @Test func manySpacesAfterShortTextScrollTheCaretIntoView() {
        install()
        guard hasTestFonts() else { return }
        let f = field()
        f.becomeFirstResponder()
        f.insertText("short")
        f.layoutIfNeeded()
        #expect(f._editor.origin.x >= 0)
        // The glyphs fit, but the spaces after them run the caret past the field's edge.
        f.insertText(String(repeating: " ", count: 80))
        f.layoutIfNeeded()
        let caret = f.caretRect(for: f.endOfDocument)
        #expect(caret.maxX <= f.bounds.maxX)
        #expect(caret.minX > f.bounds.midX)
        #expect(f._editor.origin.x < 0)
    }
}
}
