import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

/// The platform side of an input connection: records what UIKit tells the input method, and starts a
/// connection on restart the way Android's input method manager does (asking for the configuration).
private final class FakeConnectionService: TextInputService, InputConnectionService {
    var hasInputConnection = true
    weak var inputConnectionClient: (any InputConnectionClient)?
    var restarts: [TextInputConfiguration?] = []
    var selections: [TextInputSelection] = []

    func restartInput(editing: Bool) { restarts.append(editing ? inputConnectionClient?.inputConfiguration() : nil) }
    func updateSelection(_ selection: TextInputSelection) { selections.append(selection) }
    func setKeyboardVisible(_ visible: Bool) -> Bool { true }
    func characters(for event: KeyEventDetails) -> KeyCharacters { KeyCharacters(characters: "", charactersIgnoringModifiers: "") }
}

/// A view that only adopts UIKeyInput.
@MainActor private final class KeysView: UIView, UIKeyInput {
    var text = ""
    var hasText: Bool { !text.isEmpty }
    func insertText(_ string: String) { text += string }
    func deleteBackward() { if !text.isEmpty { text.removeLast() } }
    override var canBecomeFirstResponder: Bool { true }
}

/// A PIN view: UIKeyInput with a number pad.
@MainActor private final class PINView: UIView, UIKeyInput {
    var keyboardType: UIKeyboardType = .numberPad
    var hasText: Bool { false }
    func insertText(_ string: String) {}
    func deleteBackward() {}
    override var canBecomeFirstResponder: Bool { true }
}

@MainActor private final class VetoingDelegate: NSObject, UITextFieldDelegate {
    var allowChange = true
    var changes: [(NSRange, String)] = []
    var returns = 0
    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        changes.append((range, string))
        return allowChange
    }
    func textFieldShouldReturn(_ textField: UITextField) -> Bool { returns += 1; return true }
}

private typealias A = AndroidInputType

extension SharedStateTests {
@MainActor @Suite(.serialized) struct InputConnectionTests {
    let platform = HeadlessPlatform()
    private let service = FakeConnectionService()
    let app = UIApplication()
    var connection: _InputConnection { .shared }

    private func install() {
        platform.textInput = service
        Platforms.current = platform
        _ = UIResponder._firstResponder?.resignFirstResponder()
        connection.restart()
        service.restarts = []
        service.selections = []
    }

    /// Makes `responder` first responder and starts the connection, as the next main-queue turn would.
    private func focus(_ responder: UIResponder) {
        #expect(responder.becomeFirstResponder())
        connection.restart()
    }

    private func field(_ text: String = "") -> UITextField {
        let f = UITextField(frame: CGRect(x: 0, y: 0, width: 200, height: 34))
        f.text = text
        return f
    }

    private func marked(_ f: UITextField) -> NSRange? { f.markedTextRange.map { f._icNSRange($0) } }
    private func selection(_ f: UITextField) -> NSRange { f._icSelection }

    // MARK: Traits

    @Test func traitsPickTheInputTypeAndAction() {
        let base = A.flagNoExtractUI | A.flagNoFullscreen
        func info(_ traits: _InputTraits, composes: Bool = true) -> (Int32, Int32) {
            let i = traits.editorInfo(composes: composes)
            return (i.inputType, i.imeOptions)
        }
        // A text field's defaults: sentence caps, autocorrection, Enter as Return.
        #expect(info(_InputTraits()) == (A.classText | A.textFlagCapSentences | A.textFlagAutoCorrect, base | A.actionNone))
        #expect(info(_InputTraits(autocapitalization: .words, autocorrection: .no))
                == (A.classText | A.textFlagCapWords | A.textFlagNoSuggestions, base | A.actionNone))
        #expect(info(_InputTraits(autocapitalization: .allCharacters)).0 & A.textFlagCapCharacters != 0)
        #expect(info(_InputTraits(keyboardType: .emailAddress, returnKeyType: .next))
                == (A.classText | A.textVariationEmailAddress | A.textFlagAutoCorrect, base | A.actionNext))
        #expect(info(_InputTraits(keyboardType: .URL, returnKeyType: .go)).0 == A.classText | A.textVariationURI | A.textFlagAutoCorrect)
        #expect(info(_InputTraits(keyboardType: .URL, returnKeyType: .go)).1 == base | A.actionGo)
        #expect(info(_InputTraits(keyboardType: .numberPad)).0 == A.classNumber)
        #expect(info(_InputTraits(keyboardType: .decimalPad)).0 == A.classNumber | A.numberFlagDecimal)
        #expect(info(_InputTraits(keyboardType: .phonePad)).0 == A.classPhone)
        #expect(info(_InputTraits(keyboardType: .asciiCapable)).1 & A.flagForceASCII != 0)
        #expect(info(_InputTraits(returnKeyType: .search)).1 == base | A.actionSearch)
        #expect(info(_InputTraits(returnKeyType: .google)).1 == base | A.actionSearch)
        #expect(info(_InputTraits(returnKeyType: .send)).1 == base | A.actionSend)
        #expect(info(_InputTraits(returnKeyType: .done)).1 == base | A.actionDone)
        // Secure entry: a password, without caps or suggestions; a secure number pad is a number password.
        #expect(info(_InputTraits(isSecure: true)) == (A.classText | A.textVariationPassword | A.textFlagNoSuggestions, base | A.actionNone))
        #expect(info(_InputTraits(keyboardType: .numberPad, isSecure: true)).0 == A.classNumber | A.numberVariationPassword)
        // The content type picks the keyboard when the keyboard type is the default.
        #expect(info(_InputTraits(contentType: .emailAddress)).0 & A.variationMask == A.textVariationEmailAddress)
        #expect(info(_InputTraits(contentType: .telephoneNumber)).0 == A.classPhone)
        #expect(info(_InputTraits(contentType: .oneTimeCode)).0 == A.classNumber)
        #expect(info(_InputTraits(contentType: .givenName)).0 & A.variationMask == A.textVariationPersonName)
        #expect(info(_InputTraits(keyboardType: .numberPad, contentType: .emailAddress)).0 == A.classNumber)
        // A text view: multi-line, and Enter types a newline unless a return key type is set.
        #expect(info(_InputTraits(isMultiline: true))
                == (A.classText | A.textFlagCapSentences | A.textFlagAutoCorrect | A.textFlagMultiLine, base | A.flagNoEnterAction))
        #expect(info(_InputTraits(returnKeyType: .done, isMultiline: true)).1 == base | A.actionDone)
        // UIKeyInput alone: key events, unless its traits ask for a keyboard; then no composing.
        #expect(info(_InputTraits(), composes: false) == (A.null, base | A.actionNone))
        #expect(info(_InputTraits(keyboardType: .numberPad), composes: false).0 == A.classNumber)
        #expect(info(_InputTraits(keyboardType: .emailAddress), composes: false).0
                == A.classText | A.textVariationEmailAddress | A.textFlagNoSuggestions)
    }

    @Test func aConnectionStartsWithTheRespondersTraitsAndText() throws {
        install()
        let f = field("Hi there")
        f.autocapitalizationType = .words
        f.returnKeyType = .done
        focus(f)
        let config = try #require(service.restarts.last.flatMap { $0 })
        #expect(config.inputType == A.classText | A.textFlagCapWords | A.textFlagAutoCorrect)
        #expect(config.imeOptions & A.actionMask == A.actionDone)
        #expect(config.selectionStart == 8 && config.selectionEnd == 8)
        #expect(config.surroundingText == "Hi there" && config.surroundingTextOffset == 0)
        #expect(config.capsMode == 0) // after a word
        f.insertText(" ")
        connection.restart()
        #expect(service.restarts.last??.capsMode == A.capModeWords)
        // Traits change with reloadInputViews(), as on iOS.
        f.keyboardType = .emailAddress
        f.reloadInputViews()
        #expect(connection.restartPending)
        connection.restart()
        #expect(service.restarts.last??.inputType == A.classText | A.textVariationEmailAddress | A.textFlagAutoCorrect)
        // Resigning ends input.
        f.resignFirstResponder()
        connection.restart()
        #expect(service.restarts.last! == nil)
        let pin = PINView()
        focus(pin)
        #expect(service.restarts.last??.inputType == A.classNumber)
        pin.resignFirstResponder()
    }

    // MARK: Composing

    @Test func composingIsMarkedTextAndCommittingReplacesIt() {
        install()
        let f = field("Say ")
        var changes = 0
        f.addAction(UIAction { _ in changes += 1 }, for: .editingChanged)
        focus(f)
        #expect(connection.compose("hel", cursor: 1))
        #expect(f.text == "Say hel")
        #expect(marked(f) == NSRange(location: 4, length: 3))
        #expect(selection(f) == NSRange(location: 7, length: 0))
        #expect(service.selections.last == TextInputSelection(selectionStart: 7, selectionEnd: 7, composingStart: 4, composingEnd: 7))
        #expect(connection.compose("hello", cursor: 1))
        #expect(f.text == "Say hello")
        #expect(marked(f) == NSRange(location: 4, length: 5))
        #expect(connection.commit("hello ", cursor: 1))
        #expect(f.text == "Say hello ")
        #expect(marked(f) == nil)
        #expect(service.selections.last == TextInputSelection(selectionStart: 10, selectionEnd: 10))
        #expect(changes == 3)
        // Cursor positions: 0 puts the caret before the text, 2 one past its end.
        #expect(connection.compose("ab", cursor: 0))
        #expect(selection(f) == NSRange(location: 10, length: 0))
        #expect(connection.commit("xy", cursor: 0))
        #expect(f.text == "Say hello xy")
        #expect(selection(f) == NSRange(location: 10, length: 0))
        // An empty composition removes the composing text.
        #expect(connection.compose("zz", cursor: 1))
        #expect(connection.compose("", cursor: 1))
        #expect(f.text == "Say hello xy")
        #expect(marked(f) == nil)
        f.resignFirstResponder()
    }

    @Test func composingRegionMarksExistingText() {
        install()
        let f = field("hello wrold")
        focus(f)
        f.selectedTextRange = f._icRange(NSRange(location: 8, length: 0))
        #expect(connection.composeRegion(start: 6, end: 11))
        #expect(f.text == "hello wrold")
        #expect(marked(f) == NSRange(location: 6, length: 5))
        #expect(selection(f) == NSRange(location: 8, length: 0))
        #expect(service.selections.last == TextInputSelection(selectionStart: 8, selectionEnd: 8, composingStart: 6, composingEnd: 11))
        // A suggestion commits over the region.
        #expect(connection.commit("world", cursor: 1))
        #expect(f.text == "hello world")
        #expect(selection(f) == NSRange(location: 11, length: 0))
        // Finishing keeps the caret where it is.
        #expect(connection.composeRegion(start: 0, end: 5))
        f.selectedTextRange = f._icRange(NSRange(location: 2, length: 0))
        #expect(connection.finishComposing())
        #expect(marked(f) == nil)
        #expect(selection(f) == NSRange(location: 2, length: 0))
        f.resignFirstResponder()
    }

    @Test func aDelegateCanRefuseTheInputMethodsEdits() {
        install()
        let f = field("ab")
        let d = VetoingDelegate()
        f.delegate = d
        focus(f)
        d.allowChange = false
        #expect(connection.compose("c", cursor: 1))
        #expect(connection.commit("cd", cursor: 1))
        #expect(f.text == "ab")
        #expect(marked(f) == nil)
        #expect(connection.deleteSurrounding(before: 1, after: 0, inCodePoints: false))
        #expect(f.text == "ab")
        #expect(selection(f) == NSRange(location: 2, length: 0))
        d.allowChange = true
        #expect(connection.commit("c", cursor: 1))
        #expect(f.text == "abc")
        #expect(d.changes.last.map { $0.0 } == NSRange(location: 2, length: 0))
        #expect(d.changes.last?.1 == "c")
        f.resignFirstResponder()
    }

    // MARK: Deleting and reading

    @Test func deletingAroundTheSelectionKeepsSurrogatePairsWhole() {
        install()
        let f = field("a😀b😀c")
        focus(f)
        // a 😀 b 😀 c: units 1, 2, 1, 2, 1.
        f.selectedTextRange = f._icRange(NSRange(location: 4, length: 0)) // after b
        // Two units before would split the first 😀, one after the second: whole code points go.
        #expect(connection.deleteSurrounding(before: 2, after: 1, inCodePoints: false))
        #expect(f.text == "ac")
        #expect(selection(f) == NSRange(location: 1, length: 0))
        f.text = "😀😀😀"
        connection.restart()
        f.selectedTextRange = f._icRange(NSRange(location: 4, length: 0))
        #expect(connection.deleteSurrounding(before: 1, after: 1, inCodePoints: true))
        #expect(f.text == "😀")
        #expect(selection(f) == NSRange(location: 2, length: 0))
        // The selection itself stays, and so does composing text outside the deleted range.
        f.text = "one two three"
        connection.restart()
        f.selectedTextRange = f._icRange(NSRange(location: 4, length: 3))
        #expect(connection.composeRegion(start: 8, end: 13))
        #expect(connection.deleteSurrounding(before: 4, after: 1, inCodePoints: false))
        #expect(f.text == "twothree")
        #expect(selection(f) == NSRange(location: 0, length: 3))
        #expect(marked(f) == NSRange(location: 3, length: 5))
        let units = Array("x😀".utf16)
        let ranges = _InputConnection.surroundingRanges(units, selection: NSRange(location: 3, length: 0), before: 1, after: 0, inCodePoints: false)
        #expect(ranges.before == NSRange(location: 1, length: 2))
        f.resignFirstResponder()
    }

    @Test func readingTextAroundTheCursor() {
        install()
        let f = field("ab😀cd")
        focus(f)
        f.selectedTextRange = f._icRange(NSRange(location: 4, length: 1)) // c
        #expect(connection.text(before: 1) == "") // half of 😀
        #expect(connection.text(before: 2) == "😀")
        #expect(connection.text(before: 100) == "ab😀")
        #expect(connection.text(after: 5) == "d")
        #expect(connection.selectedText() == "c")
        let s = connection.surroundingText(before: 1, after: 1)
        #expect(s == TextInputSnapshot(text: "cd", selectionStart: 0, selectionEnd: 1, offset: 4))
        let e = connection.extractedText()
        #expect(e == TextInputSnapshot(text: "ab😀cd", selectionStart: 4, selectionEnd: 5, isSingleLine: true))
        f.resignFirstResponder()
    }

    @Test func capsModeFollowsAndroid() {
        let all = A.capModeCharacters | A.capModeWords | A.capModeSentences
        func caps(_ text: String, _ requested: Int32 = all) -> Int32 {
            _InputConnection.capsMode(Array(text.utf16), at: text.utf16.count, requested: requested)
        }
        #expect(caps("") == all)
        #expect(caps("Hello. ", A.capModeSentences) == A.capModeSentences)
        #expect(caps("Hello ", A.capModeSentences) == 0)
        #expect(caps("Hello", A.capModeWords | A.capModeSentences) == 0)
        #expect(caps("Hello ", A.capModeWords) == A.capModeWords)
        #expect(caps("Is it? (", A.capModeSentences) == A.capModeSentences)
        #expect(caps("e.g. ", A.capModeSentences) == 0)
        #expect(caps("Line\n", A.capModeSentences) == A.capModeSentences)
        #expect(caps("abc", A.capModeCharacters) == A.capModeCharacters)
    }

    // MARK: Selection sync

    @Test func changesTheInputMethodDidntMakeAreReported() {
        install()
        let f = field("hello")
        focus(f)
        // Typing on a hardware keyboard: reported on the next turn.
        f.insertText("!")
        #expect(connection.syncPending)
        connection.sync()
        #expect(service.selections.last == TextInputSelection(selectionStart: 6, selectionEnd: 6))
        let count = service.selections.count
        connection.sync()
        #expect(service.selections.count == count)
        f.selectedTextRange = f._icRange(NSRange(location: 1, length: 2))
        connection.sync()
        #expect(service.selections.last == TextInputSelection(selectionStart: 1, selectionEnd: 3))
        // The input method's own edits in a batch are reported once, when it ends.
        #expect(connection.beginBatchEdit())
        #expect(connection.select(start: 0, end: 0))
        #expect(connection.commit("Oh, ", cursor: 1))
        #expect(service.selections.count == count + 1)
        #expect(!connection.endBatchEdit())
        #expect(service.selections.count == count + 2)
        #expect(service.selections.last == TextInputSelection(selectionStart: 4, selectionEnd: 4))
        // Setting the whole text restarts input.
        let restarts = service.restarts.count
        f.text = "new"
        connection.sync()
        #expect(service.restarts.count == restarts + 1)
        #expect(service.restarts.last??.surroundingText == "new")
        f.resignFirstResponder()
    }

    @Test func secureFieldsAreAPasswordAndCantBeCopied() {
        install()
        let f = field("secret")
        f.isSecureTextEntry = true
        focus(f)
        #expect(service.restarts.last??.inputType == A.classText | A.textVariationPassword | A.textFlagNoSuggestions)
        UIPasteboard.general.string = "before"
        #expect(connection.contextMenuAction(A.menuSelectAll))
        #expect(selection(f) == NSRange(location: 0, length: 6))
        #expect(connection.contextMenuAction(A.menuCopy))
        #expect(UIPasteboard.general.string == "before")
        #expect(connection.contextMenuAction(A.menuPaste))
        #expect(f.text == "before")
        f.resignFirstResponder()
    }

    // MARK: Actions and keys

    @Test func theActionKeyIsReturn() {
        install()
        let f = field("x")
        let d = VetoingDelegate()
        f.delegate = d
        var events: [String] = []
        f.addAction(UIAction { _ in events.append("primary") }, for: .primaryActionTriggered)
        f.addAction(UIAction { _ in events.append("exit") }, for: .editingDidEndOnExit)
        focus(f)
        #expect(connection.compose("yz", cursor: 1))
        #expect(connection.performEditorAction(A.actionDone))
        #expect(d.returns == 1)
        #expect(events == ["exit", "primary"])
        #expect(f.text == "xyz")
        #expect(!f.isFirstResponder)

        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        tv.text = "a"
        focus(tv)
        #expect(((service.restarts.last ?? nil)?.inputType ?? 0) & A.textFlagMultiLine != 0)
        #expect(connection.performEditorAction(A.actionUnspecified))
        #expect(connection.commit("\n", cursor: 1))
        #expect(tv.text == "a\n\n")
        tv.resignFirstResponder()
    }

    @Test func keysFromTheInputMethodTypeLikeSoftKeys() {
        install()
        let f = field("ab")
        focus(f)
        let del = PlatformKey(code: 67, isDown: true, characters: "", modifiers: 0, timestamp: 1, isFromSoftKeyboard: true)
        #expect(connection.sendKey(del))
        #expect(f.text == "a")
        var up = del
        up.isDown = false
        #expect(connection.sendKey(up))
        let digit = PlatformKey(code: 8, isDown: true, characters: "1", modifiers: 0, timestamp: 1, isFromSoftKeyboard: true)
        #expect(connection.sendKey(digit))
        #expect(f.text == "a1")
        #expect(service.selections.last == TextInputSelection(selectionStart: 2, selectionEnd: 2))
        f.resignFirstResponder()
    }

    @Test func aKeyInputOnlyResponderTypesAndDeletes() {
        install()
        let v = KeysView()
        focus(v)
        #expect(service.restarts.last??.inputType == A.null)
        #expect(connection.commit("hi", cursor: 1))
        #expect(connection.compose("ab", cursor: 1))
        #expect(v.text == "hiab")
        #expect(connection.compose("abc", cursor: 1))
        #expect(v.text == "hiabc")
        #expect(connection.commit("abd", cursor: 1))
        #expect(v.text == "hiabd")
        #expect(connection.deleteSurrounding(before: 2, after: 0, inCodePoints: false))
        #expect(v.text == "hia")
        #expect(connection.text(before: 5) == "")
        v.resignFirstResponder()
    }

    @Test func callsForAnotherResponderAreIgnored() {
        install()
        let f = field("one")
        focus(f)
        let g = field("two")
        #expect(g.becomeFirstResponder())
        // Until input restarts for the new responder, the old connection's calls do nothing.
        #expect(!connection.commit("x", cursor: 1))
        #expect(f.text == "one" && g.text == "two")
        connection.restart()
        #expect(connection.commit("x", cursor: 1))
        #expect(g.text == "twox")
        g.resignFirstResponder()
    }

    @Test func rangesFromTheInputMethodNeverSplitASurrogatePair() {
        install()
        let f = field("😀x")
        focus(f)
        // A caret inside 😀 moves before it; a selection widens to the whole pair.
        #expect(connection.select(start: 1, end: 1))
        #expect(selection(f) == NSRange(location: 0, length: 0))
        #expect(connection.select(start: 1, end: 2))
        #expect(selection(f) == NSRange(location: 0, length: 2))
        #expect(connection.select(start: 3, end: 1))
        #expect(selection(f) == NSRange(location: 0, length: 3))
        // Out of range: ignored.
        #expect(connection.select(start: -1, end: 99))
        #expect(selection(f) == NSRange(location: 0, length: 3))
        // A composing region or replacement that cuts 😀 takes all of it, and nothing more.
        #expect(connection.composeRegion(start: 1, end: 3))
        #expect(marked(f) == NSRange(location: 0, length: 3))
        #expect(connection.commit("b", cursor: 1))
        #expect(f.text == "b")
        f.text = "😀x"
        connection.restart()
        #expect(connection.replace(start: 1, end: 2, with: "c", cursor: 1))
        #expect(f.text == "cx")
        f.text = "y😀x"
        connection.restart()
        #expect(connection.replace(start: 2, end: 2, with: "c", cursor: 1))
        #expect(f.text == "yc😀x")
        // Garbage counts and cursor positions clamp.
        f.text = "a😀"
        connection.restart()
        #expect(connection.compose("ab", cursor: Int(Int32.min)))
        #expect(selection(f) == NSRange(location: 0, length: 0))
        #expect(connection.compose("abc", cursor: Int(Int32.max)))
        #expect(selection(f) == NSRange(location: 6, length: 0))
        #expect(connection.deleteSurrounding(before: Int(Int32.max), after: Int(Int32.max), inCodePoints: true))
        #expect(f.text == "")
        #expect(connection.text(before: Int(Int32.max)) == "")
        f.resignFirstResponder()
    }

    @Test func aKeyEndsComposingInsteadOfReplacingIt() {
        install()
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        tv.text = "Hi "
        focus(tv)
        #expect(connection.compose("there", cursor: 1))
        let enter = PlatformKey(code: 66, isDown: true, characters: "\n", modifiers: 0, timestamp: 1, isFromSoftKeyboard: true)
        #expect(connection.sendKey(enter))
        #expect(tv.text == "Hi there\n")
        #expect(tv.markedTextRange == nil)
        #expect(connection.compose("yo", cursor: 1))
        let del = PlatformKey(code: 67, isDown: true, characters: "", modifiers: 0, timestamp: 1, isFromSoftKeyboard: true)
        #expect(connection.sendKey(del))
        #expect(tv.text == "Hi there\ny")
        tv.resignFirstResponder()
    }

    @Test func aHugeDeleteOnAKeyInputStopsWhenTheTextRunsOut() {
        install()
        let v = KeysView()
        v.text = "abc"
        focus(v)
        #expect(connection.deleteSurrounding(before: Int(Int32.max), after: 0, inCodePoints: false))
        #expect(v.text == "")
        v.resignFirstResponder()
    }

    @Test func secureFieldsHandOutNoTextWhole() throws {
        install()
        let f = field("secret")
        f.isSecureTextEntry = true
        focus(f)
        let config = try #require(service.restarts.last.flatMap { $0 })
        #expect(config.surroundingText == "")
        #expect(connection.select(start: 0, end: 6))
        #expect(connection.selectedText() == nil)
        #expect(connection.extractedText() == nil)
        f.resignFirstResponder()
    }

    @Test func anAccessibilitySetTextRestartsInput() {
        install()
        let f = field("Say ")
        focus(f)
        #expect(connection.compose("hel", cursor: 1))
        let restarts = service.restarts.count
        // TalkBack or voice access replaces the text: the input method starts over with it, as EditText does.
        _AccessibilityActions.perform(.setText("Goodbye"), on: f)
        #expect(f.text == "Goodbye" && marked(f) == nil)
        connection.sync()
        #expect(service.restarts.count == restarts + 1)
        #expect(service.restarts.last??.surroundingText == "Goodbye")
        #expect(service.restarts.last??.selectionStart == 7)
        // A refused change doesn't restart.
        let delegate = VetoingDelegate()
        delegate.allowChange = false
        f.delegate = delegate
        _AccessibilityActions.perform(.setText("No"), on: f)
        connection.sync()
        #expect(f.text == "Goodbye" && service.restarts.count == restarts + 1)
        f.delegate = nil
        f.resignFirstResponder()
    }

    @Test func aRecreatedActivitysServiceGetsTheConnectionWhenTheWindowAppears() throws {
        install()
        let f = field("kept")
        f.keyboardType = .emailAddress
        focus(f)
        // The activity was recreated: its services are new, and nothing has started input on them.
        let fresh = FakeConnectionService()
        platform.textInput = fresh
        _TextInputSession.shared.platformWindowDidAppear()
        #expect(fresh.inputConnectionClient === connection)
        #expect(connection.restartPending)
        connection.restart()
        let config = try #require(fresh.restarts.last.flatMap { $0 })
        #expect(config.surroundingText == "kept")
        #expect(config.inputType & A.variationMask == A.textVariationEmailAddress)
        // The same service again (back from the background): nothing restarts.
        _TextInputSession.shared.platformWindowDidAppear()
        #expect(!connection.restartPending)
        f.resignFirstResponder()
    }
}
}
