import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

@MainActor private final class Recorder: NSObject, UITextViewDelegate {
    var changes = 0
    func textViewDidChange(_ textView: UITextView) { changes += 1 }
}

private final class ScaleService: AccessibilityService {
    var settings = AccessibilitySettings()
    func currentSettings() -> AccessibilitySettings { settings }
    func announce(_ text: String) {}
}

extension SharedStateTests {
/// Formatting changes undo and redo in single steps, between the typing around them.
@MainActor @Suite(.serialized) struct FormattingUndoTests {
    private static var windows: [UIWindow] = []

    init() { useTestFonts() }

    private func show(_ view: UIView) -> UndoManager {
        for w in Self.windows { w.isHidden = true }
        let w = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        w.isHidden = false
        w.addSubview(view)
        Self.windows = [w]
        return view.undoManager!
    }

    private func editor(_ text: String, textKit2: Bool = false) -> (UITextView, UndoManager) {
        let tv = UITextView(usingTextLayoutManager: textKit2)
        tv.frame = CGRect(x: 0, y: 0, width: 300, height: 200)
        tv.font = .systemFont(ofSize: 16)
        tv.allowsEditingTextAttributes = true
        tv.text = text
        return (tv, show(tv))
    }

    /// The user's action is over: the undo manager closes the group it opened for the event, as it does on the
    /// main queue's next turn.
    private func endEvent(_ manager: UndoManager) {
        while manager.groupingLevel > 0 { manager.endUndoGrouping() }
    }

    private func isBold(_ tv: UITextView, at i: Int) -> Bool {
        (tv.textStorage.attribute(.font, at: i, effectiveRange: nil) as? UIFont)?.fontDescriptor.symbolicTraits.contains(.traitBold) == true
    }

    private func snapshot(_ tv: UITextView) -> NSAttributedString { NSAttributedString(attributedString: tv.textStorage) }

    @Test func everyChangeUndoesAndRedoesExactly() {
        typealias Change = UITextFormattingViewController.ChangeValue
        let changes: [(Change, String)] = [
            (.bold(true), "Bold"), (.italic(true), "Italic"), (.underline(true), "Underline"), (.strikethrough(true), "Strikethrough"),
            (.font(.monospacedSystemFont(ofSize: 12, weight: .regular)), "Font"), (.increaseFontSize, "Font Size"), (.decreaseFontSize, "Font Size"),
            (.fontSize(40), "Font Size"), (.textColor(.systemRed), "Text Color"), (.highlight(.mint), "Highlight"),
            (.textAlignment(.right), "Align Right"), (.lineHeightPointSize(40), "Line Height"), (.textList(.decimal), "List"),
            (.increaseIndentation, "Increase Indentation"), (.decreaseIndentation, "Decrease Indentation"),
        ]
        for textKit2 in [false, true] {
            // Mixed runs, a paragraph style, a tab and an attachment.
            let text = NSMutableAttributedString(string: "plain ", attributes: [.font: UIFont.systemFont(ofSize: 16)])
            text.append(NSAttributedString(string: "big\n", attributes: [.font: UIFont.italicSystemFont(ofSize: 30), .foregroundColor: UIColor.systemBlue]))
            let centered = NSMutableParagraphStyle()
            centered.alignment = .center
            text.append(NSAttributedString(string: "\tsecond ", attributes: [.font: UIFont.systemFont(ofSize: 10), .paragraphStyle: centered]))
            let attachment = NSTextAttachment(image: UIImage(systemName: "leaf")!)
            text.append(NSAttributedString(attachment: attachment))
            text.append(NSAttributedString(string: "\nlast"))
            for (change, name) in changes {
                let (tv, manager) = editor("", textKit2: textKit2)
                tv.attributedText = text
                let selection = NSRange(location: 3, length: text.length - 5)
                tv.selectedRange = selection
                let before = snapshot(tv)
                _TextFormatting.apply(change, to: tv, styles: [])
                endEvent(manager)
                let after = snapshot(tv), selectionAfter = tv.selectedRange
                #expect(!after.isEqual(to: before), "\(name)")
                #expect(manager.undoActionName == name)
                #expect(manager.undoCount == 1, "\(name)")
                tv.selectedRange = NSRange(location: 0, length: 0)
                manager.undo()
                #expect(snapshot(tv).isEqual(to: before), "\(name)")
                #expect(tv.selectedRange == selection, "\(name)")
                #expect(!manager.canUndo && manager.redoActionName == name)
                let found = (0..<tv.textStorage.length).compactMap { tv.textStorage.attribute(.attachment, at: $0, effectiveRange: nil) as? NSTextAttachment }
                #expect(found.count == 1 && found.first === attachment)
                manager.redo()
                #expect(snapshot(tv).isEqual(to: after), "\(name)")
                #expect(tv.selectedRange == selectionAfter, "\(name)")
                manager.undo()
                #expect(snapshot(tv).isEqual(to: before), "\(name)")
            }
        }
    }

    @Test func formattingAndTypingUndoInOrder() {
        let (tv, manager) = editor("")
        for c in ["o", "n", "e"] { tv.insertText(c); endEvent(manager) }
        tv.selectedRange = NSRange(location: 0, length: 3)
        tv.toggleBoldface(nil)
        endEvent(manager)
        #expect(isBold(tv, at: 0))
        tv.selectedRange = NSRange(location: 3, length: 0)
        for c in [" ", "t", "w", "o"] { tv.insertText(c); endEvent(manager) }
        #expect(tv.text == "one two")
        #expect(manager.undoCount == 3)
        #expect(manager.undoActionName == "Typing")
        tv.selectedRange = NSRange(location: 0, length: 7)
        _TextFormatting.apply(.textList(.disc), to: tv, styles: [])
        endEvent(manager)
        #expect(tv.text == "• one two")
        manager.undo()
        #expect(tv.text == "one two")
        manager.undo()
        #expect(tv.text == "one" && isBold(tv, at: 0))
        #expect(manager.undoActionName == "Bold")
        manager.undo()
        #expect(tv.text == "one" && !isBold(tv, at: 0))
        manager.undo()
        #expect(tv.text == "" && !manager.canUndo)
        for _ in 0..<4 { manager.redo() }
        #expect(tv.text == "• one two" && isBold(tv, at: 2) && !manager.canRedo)
        #expect(isBold(tv, at: 8))
    }

    @Test func aListChangeKeepsTheTypingBeforeItUndoable() {
        let (tv, manager) = editor("one")
        tv.insertText("!")
        endEvent(manager)
        _TextFormatting.apply(.increaseIndentation, to: tv, styles: [])
        endEvent(manager)
        #expect(tv.text == "\tone!")
        #expect(tv.selectedRange == NSRange(location: 5, length: 0))
        manager.undo()
        #expect(tv.text == "one!" && tv.selectedRange == NSRange(location: 4, length: 0))
        manager.undo()
        #expect(tv.text == "one")
    }

    @Test func standardActionsFormatOnlyTextThatAllowsIt() {
        let (tv, manager) = editor("one two")
        tv.becomeFirstResponder()
        defer { tv.resignFirstResponder() }
        tv.selectedRange = NSRange(location: 0, length: 3)
        #expect(tv.canPerformAction("toggleBoldface:", withSender: nil) && tv.canPerformAction("alignCenter:", withSender: nil))
        #expect(UIApplication._sendAction("toggleBoldface:", to: nil, from: nil))
        endEvent(manager)
        // Part bold: all of it turns bold, then none.
        tv.selectedRange = NSRange(location: 0, length: 7)
        tv.toggleBoldface(nil)
        #expect(isBold(tv, at: 0) && isBold(tv, at: 6))
        endEvent(manager)
        tv.toggleBoldface(nil)
        #expect(!isBold(tv, at: 0) && !isBold(tv, at: 6))
        endEvent(manager)
        manager.undo(); manager.undo()
        #expect(isBold(tv, at: 0) && !isBold(tv, at: 6))
        tv.alignCenter(nil)
        endEvent(manager)
        #expect(manager.undoActionName == "Center")
        tv.toggleUnderline(nil)
        endEvent(manager)
        tv.toggleUnderline(nil)
        endEvent(manager)
        #expect(tv.textStorage.attribute(.underlineStyle, at: 0, effectiveRange: nil) == nil)
        tv.increaseSize(nil)
        #expect((tv.textStorage.attribute(.font, at: 5, effectiveRange: nil) as? UIFont)?.pointSize == 17)
        endEvent(manager)

        tv.allowsEditingTextAttributes = false
        let count = manager.undoCount, before = snapshot(tv)
        #expect(!tv.canPerformAction("toggleBoldface:", withSender: nil))
        tv.toggleItalics(nil)
        tv.alignRight(nil)
        tv.updateTextAttributes { _ in [:] }
        #expect(snapshot(tv).isEqual(to: before) && manager.undoCount == count && manager.groupingLevel == 0)
        #expect(!UIView().canPerformAction("toggleBoldface:", withSender: nil))
    }

    @Test func updateTextAttributesUndoes() {
        let (tv, manager) = editor("one two")
        tv.selectedRange = NSRange(location: 4, length: 3)
        let before = snapshot(tv)
        tv.updateTextAttributes { attributes in
            var a = attributes
            a[.foregroundColor] = UIColor.systemGreen
            a[.kern] = 3
            return a
        }
        endEvent(manager)
        #expect(tv.textStorage.attribute(.kern, at: 5, effectiveRange: nil) as? Int == 3)
        #expect(tv.textStorage.attribute(.kern, at: 0, effectiveRange: nil) == nil)
        manager.undo()
        #expect(snapshot(tv).isEqual(to: before))
        manager.redo()
        #expect(tv.textStorage.attribute(.kern, at: 5, effectiveRange: nil) as? Int == 3)
    }

    @Test func theKeyboardsShortcutsFormat() {
        let (tv, manager) = editor("word")
        tv.becomeFirstResponder()
        defer { tv.resignFirstResponder() }
        tv.selectedRange = NSRange(location: 0, length: 4)
        #expect(tv._handleEditingKey(code: 30, modifiers: KeyCodes.ctrlOn)) // B
        #expect(isBold(tv, at: 0))
        endEvent(manager)
        #expect(!tv._handleEditingKey(code: 30, modifiers: KeyCodes.ctrlOn | KeyCodes.altOn))
        #expect(!tv._handleEditingKey(code: 30, modifiers: KeyCodes.ctrlOn | KeyCodes.shiftOn))
        #expect(tv._handleEditingKey(code: 54, modifiers: KeyCodes.ctrlOn)) // Z
        #expect(!isBold(tv, at: 0))
        #expect(tv._handleEditingKey(code: 54, modifiers: KeyCodes.ctrlOn | KeyCodes.shiftOn))
        #expect(isBold(tv, at: 0))
    }

    @Test func theDelegateHearsOfEachChange() {
        let (tv, manager) = editor("word")
        let recorder = Recorder()
        tv.delegate = recorder
        tv.selectedRange = NSRange(location: 0, length: 4)
        tv.toggleBoldface(nil)
        endEvent(manager)
        #expect(recorder.changes == 1)
        manager.undo()
        #expect(recorder.changes == 2)
        manager.redo()
        #expect(recorder.changes == 3)
    }

    @Test func formattingAtTheCaretChangesOnlyWhatsTypedNext() {
        let (tv, manager) = editor("")
        let recorder = Recorder()
        tv.delegate = recorder
        tv.insertText("one")
        endEvent(manager)
        recorder.changes = 0
        tv.toggleBoldface(nil)
        #expect((tv.typingAttributes[.font] as? UIFont)?.fontDescriptor.symbolicTraits.contains(.traitBold) == true)
        #expect(manager.undoCount == 1 && manager.groupingLevel == 0 && recorder.changes == 0)
        tv.insertText("two")
        endEvent(manager)
        #expect(!isBold(tv, at: 2) && isBold(tv, at: 3))
        // The bold text undoes apart from the plain text typed before it, and comes back bold.
        manager.undo()
        #expect(tv.text == "one")
        #expect((tv.typingAttributes[.font] as? UIFont)?.fontDescriptor.symbolicTraits.contains(.traitBold) == false)
        manager.redo()
        #expect(tv.text == "onetwo" && isBold(tv, at: 4))
    }

    @Test func undoingAnAlignmentAtTheCaretRestoresTheTypingAttributes() {
        let (tv, manager) = editor("one")
        tv.toggleBoldface(nil)
        tv.alignRight(nil)
        endEvent(manager)
        #expect((tv.typingAttributes[.paragraphStyle] as? NSParagraphStyle)?.alignment == .right)
        manager.undo()
        #expect(tv.textStorage.attribute(.paragraphStyle, at: 0, effectiveRange: nil) == nil)
        #expect(tv.typingAttributes[.paragraphStyle] == nil)
        #expect((tv.typingAttributes[.font] as? UIFont)?.fontDescriptor.symbolicTraits.contains(.traitBold) == true)
    }

    @Test func changesThatDoNothingAndEditsFromCodeDontRegister() {
        let (tv, manager) = editor("word")
        tv.selectedRange = NSRange(location: 0, length: 4)
        _TextFormatting.apply(.bold(false), to: tv, styles: [])
        _TextFormatting.apply(.decreaseIndentation, to: tv, styles: [])
        #expect(!manager.canUndo)
        tv.textStorage.addAttribute(.underlineStyle, value: 1, range: NSRange(location: 0, length: 2))
        tv.font = .systemFont(ofSize: 20)
        #expect(!manager.canUndo)
        // While registration is off nothing registers, and the change still applies.
        manager.disableUndoRegistration()
        tv.toggleBoldface(nil)
        manager.enableUndoRegistration()
        #expect(isBold(tv, at: 0) && !manager.canUndo)
    }

    @Test func textFieldsFormatAndSecureOnesNeverRegister() {
        let field = UITextField(frame: CGRect(x: 0, y: 0, width: 200, height: 40))
        field.allowsEditingTextAttributes = true
        field.text = "word"
        let manager = show(field)
        field.becomeFirstResponder()
        defer { field.resignFirstResponder() }
        field._editor.selectAll()
        #expect(field.canPerformAction("toggleBoldface:", withSender: nil) && !field.canPerformAction("alignCenter:", withSender: nil))
        func bold() -> Bool {
            (field.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)?.fontDescriptor.symbolicTraits.contains(.traitBold) == true
        }
        field.toggleBoldface(nil)
        endEvent(manager)
        #expect(bold())
        manager.undo()
        #expect(!bold())
        field.isSecureTextEntry = true
        manager.removeAllActions()
        #expect(!field.canPerformAction("toggleBoldface:", withSender: nil))
        field.toggleBoldface(nil)
        _TextFormatting.apply(.underline(true), to: field, styles: [])
        #expect(!manager.canUndo)
    }

    @Test func anUndoneStepsFontsFollowTheTextSize() {
        let saved = Platforms.current
        let platform = HeadlessPlatform(), service = ScaleService()
        platform.accessibility = service
        Platforms.current = platform
        _AccessibilityState.refresh(posting: false)
        // Other suites restore the settings without posting, which leaves the screen's traits behind.
        UIScreen.main._update(UIScreen.main._display)
        defer {
            service.settings = AccessibilitySettings()
            _AccessibilityState.refresh(posting: true)
            Platforms.current = saved
        }
        let (tv, manager) = editor("")
        tv.adjustsFontForContentSizeCategory = true
        tv.font = .preferredFont(forTextStyle: .body)
        tv.text = "word"
        tv.selectedRange = NSRange(location: 0, length: 4)
        func size() -> CGFloat? { (tv.textStorage.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)?.pointSize }
        #expect(size() == 17)
        tv.toggleBoldface(nil)
        endEvent(manager)
        service.settings = AccessibilitySettings(fontScale: 1.5)
        _AccessibilityState.refresh(posting: true)
        manager.undo()
        #expect(size() == 23)
    }
}
}
