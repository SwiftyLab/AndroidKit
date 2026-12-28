import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

extension SharedStateTests {
    @MainActor @Suite struct InputConnectionCompositionTests {
        @Test func inputConnectionEditsAnExistingCompositionAndDeletesOneCodePoint() throws {
            useTestFonts()
            let view = UITextView(frame: CGRect(x: 0, y: 0, width: 350, height: 180))
            view.text = "Meet at gate"
            #expect(view.becomeFirstResponder())
            let connection = _InputConnection.shared
            defer {
                _ = view.resignFirstResponder()
                _ = connection.inputConfiguration()
            }
            _ = try #require(connection.inputConfiguration())
            #expect(connection.setSelection(start: 0, end: 0))
            let sentences = AndroidInputType.textFlagCapSentences
            #expect(connection.cursorCapsMode(sentences) == sentences)
            #expect(connection.setSelection(start: 8, end: 12))
            #expect(connection.textBeforeCursor(8) == "Meet at ")
            #expect(connection.textAfterCursor(4) == "")
            #expect(connection.setComposingRegion(start: 8, end: 12))
            #expect(connection.setComposingText("Plat", newCursorPosition: 1))
            #expect(view.markedTextRange != nil)
            #expect(connection.commitText("Platform", newCursorPosition: 1))
            #expect(view.text == "Meet at Platform" && view.markedTextRange == nil)
            #expect(connection.replaceText(start: 8, end: 16, with: "🚆", newCursorPosition: 1))
            #expect(view.text == "Meet at 🚆" && view.selectedRange.location == 10)
            #expect(connection.deleteSurroundingText(before: 1, after: 0, inCodePoints: true))
            #expect(view.text == "Meet at ")
            #expect(connection.performContextMenuAction(AndroidInputType.menuSelectAll))
            #expect(view.selectedRange == NSRange(location: 0, length: 8))
            #expect(connection.commitText("", newCursorPosition: 1))
            #expect(view.text.isEmpty)
        }

        @Test func customKeyboardProxyFollowsTheResponderAndReportsItsSelection() throws {
            useTestFonts()
            let keyboard = UIInputViewController()
            let editor = UITextView()
            editor.text = "Oak street"
            #expect(editor.becomeFirstResponder())
            defer { _ = editor.resignFirstResponder() }
            let proxy = keyboard.textDocumentProxy
            let identifier = proxy.documentIdentifier
            editor.selectedRange = NSRange(location: 0, length: 3)
            #expect(proxy.hasText && proxy.selectedText == "Oak")
            #expect(proxy.documentContextAfterInput == " street")
            proxy.setMarkedText("Pine", selectedRange: NSRange(location: 4, length: 0))
            #expect(editor.markedTextRange != nil)
            proxy.unmarkText()
            #expect(editor.markedTextRange == nil && editor.text == "Pine street")
            proxy.adjustTextPosition(byCharacterOffset: 1)
            #expect(proxy.documentContextAfterInput == "street")
            proxy.deleteBackward()
            #expect(editor.text == "Pinestreet")
            proxy.insertText(" ")
            #expect(proxy.documentContextBeforeInput == "Pine ")
            #expect(proxy.documentIdentifier == identifier)
            #expect(proxy.documentInputMode?.primaryLanguage == editor.textInputMode?.primaryLanguage)
            keyboard.dismissKeyboard()
            #expect(!editor.isFirstResponder && !proxy.hasText)
            #expect(proxy.selectedText == nil && proxy.documentContextAfterInput == nil)
        }
    }
}
