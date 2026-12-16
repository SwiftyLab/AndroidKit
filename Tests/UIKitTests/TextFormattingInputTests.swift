import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

private final class ConnectedService: TextInputService, InputConnectionService {
    var hasInputConnection = true
    weak var inputConnectionClient: (any InputConnectionClient)?
    func restartInput(editing: Bool) {}
    func updateSelection(_ selection: TextInputSelection) {}
    func setKeyboardVisible(_ visible: Bool) -> Bool { true }
    func characters(for event: KeyEventDetails) -> KeyCharacters { KeyCharacters(characters: "", charactersIgnoringModifiers: "") }
}

@MainActor private final class ChangeRecorder: NSObject, UITextViewDelegate {
    var asked: [(NSRange, String)] = []
    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        asked.append((range, text))
        return true
    }
}

/// A screen with a command on Ctrl+B.
@MainActor private final class BoldCommands: UIViewController, SelectorPerforming {
    var performed: [String] = []
    var hasPriority = false
    func perform(_ selector: Selector, with sender: Any?) { performed.append(selector.name) }
    override var keyCommands: [UIKeyCommand]? {
        let command = UIKeyCommand(input: "b", modifierFlags: .command, action: "bookmark:")
        command.wantsPriorityOverSystemBehavior = hasPriority
        return [command]
    }
}

/// Disables its commands when they can't run, and never turns them back on.
@MainActor private final class Disabler: UIViewController, SelectorPerforming {
    var canSave = true
    var performed = 0
    func perform(_ selector: Selector, with sender: Any?) { performed += 1 }
    override func validate(_ command: UICommand) { if !canSave { command.attributes.insert(.disabled) } }
}

@MainActor private final class SaveApp: UIApplication {
    override func buildMenu(with builder: any UIMenuBuilder) {
        let save = UIKeyCommand(title: "Save", action: "save:", input: "s", modifierFlags: .command)
        builder.insertChild(UIMenu(title: "", identifier: UIMenu.Identifier("review.save"), options: .displayInline, children: [save]), atStartOfMenu: .file)
    }
}

extension SharedStateTests {
/// Formatting while the input method composes, its keys among the app's, and attachments and colors around it.
@MainActor @Suite(.serialized) struct TextFormattingInputTests {
    init() { useTestFonts() }

    private func withWindow(_ root: UIViewController? = nil, app: UIApplication? = nil, _ body: @MainActor (UIWindow, UITextView) throws -> Void) rethrows {
        let root = root ?? UIViewController(), app = app ?? UIApplication()
        let savedApp = UIApplication._shared, savedPlatform = Platforms.current
        let platform = HeadlessPlatform(), service = ConnectedService()
        platform.textInput = service
        Platforms.current = platform
        UIApplication._shared = app
        _ = UIResponder._firstResponder?.resignFirstResponder()
        UIResponder._firstResponder = nil
        let w = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        w.rootViewController = root
        w.makeKeyAndVisible()
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
        tv.font = .systemFont(ofSize: 16)
        tv.allowsEditingTextAttributes = true
        root.view.addSubview(tv)
        defer {
            _ = UIResponder._firstResponder?.resignFirstResponder()
            w.isHidden = true
            UIApplication._shared = savedApp
            Platforms.current = savedPlatform
        }
        try body(w, tv)
    }

    private func endEvent(_ manager: UndoManager) { while manager.groupingLevel > 0 { manager.endUndoGrouping() } }

    /// A letter for each character: B where it's bold.
    private func bold(_ tv: UITextView) -> String {
        (0..<tv.textStorage.length).map { i in
            (tv.textStorage.attribute(.font, at: i, effectiveRange: nil) as? UIFont)?.fontDescriptor.symbolicTraits.contains(.traitBold) == true ? "B" : "-"
        }.joined()
    }

    // MARK: Composing

    @Test func boldTurnedOnWhileComposingAppliesToWhatsTypedNext() {
        withWindow { _, tv in
            let delegate = ChangeRecorder()
            tv.delegate = delegate
            tv.becomeFirstResponder()
            let connection = _InputConnection.shared, manager = tv.undoManager!
            connection.restart()
            #expect(connection.compose("hel", cursor: 1))
            endEvent(manager)
            tv.toggleBoldface(nil)
            delegate.asked = []
            // The input method sends the whole word each time.
            #expect(connection.compose("hell", cursor: 1))
            #expect(connection.compose("hello", cursor: 1))
            #expect(tv.text == "hello" && bold(tv) == "---BB")
            #expect(tv.selectedRange == NSRange(location: 5, length: 0) && tv._editor.markedRange == NSRange(location: 0, length: 5))
            // The delegate still hears the edits as the input method makes them.
            #expect(delegate.asked.map(\.0) == [NSRange(location: 0, length: 3), NSRange(location: 0, length: 4)])
            #expect(connection.commit("hello", cursor: 1))
            endEvent(manager)
            #expect(tv.text == "hello" && bold(tv) == "---BB" && tv._editor.markedRange == nil)
            manager.undo()
            #expect(tv.text == "hel" && bold(tv) == "---")
            manager.redo()
            #expect(tv.text == "hello" && bold(tv) == "---BB")
            manager.undo(); manager.undo()
            #expect(tv.text == "" && !manager.canUndo)
        }
    }

    @Test func theComposingRegionKeepsTheTypingAttributes() {
        withWindow { _, tv in
            tv.text = "word"
            tv.becomeFirstResponder()
            let connection = _InputConnection.shared
            connection.restart()
            tv.toggleBoldface(nil)
            // What the input method does about a key it didn't make: the caret hasn't moved.
            #expect(connection.composeRegion(start: 0, end: 4))
            #expect(connection.finishComposing())
            tv.insertText("s")
            #expect(tv.text == "words" && bold(tv) == "----B")
        }
    }

    @Test func composingAgainKeepsAMixedWordsStyles() {
        withWindow { _, tv in
            tv.text = "a👍🏽word"
            tv.becomeFirstResponder()
            let connection = _InputConnection.shared
            connection.restart()
            let length = tv.textStorage.length
            tv.selectedRange = NSRange(location: length - 2, length: 2)
            tv.toggleBoldface(nil)
            tv.selectedRange = NSRange(location: length, length: 0)
            #expect(connection.composeRegion(start: 0, end: length))
            // Emoji that share their first half differ as a whole.
            #expect(connection.compose("a👍🏿word", cursor: 1))
            #expect(tv.text == "a👍🏿word" && bold(tv) == "-BBBB--BB")
            #expect(connection.compose("a👍🏿words", cursor: 1))
            #expect(tv.text == "a👍🏿words" && bold(tv) == "-BBBB--BBB")
            // Deleting from the end, then a wholly different word.
            #expect(connection.compose("a👍🏿wor", cursor: 1))
            #expect(tv.text == "a👍🏿wor" && bold(tv).hasSuffix("--B"))
            #expect(connection.commit("x", cursor: 1))
            #expect(tv.text == "x" && tv.selectedRange == NSRange(location: 1, length: 0))
        }
    }

    // MARK: Keys

    @Test func formattableTextKeepsItsFormattingKeysFromTheApp() {
        let screen = BoldCommands()
        withWindow(screen) { _, tv in
            tv.text = "word"
            tv.becomeFirstResponder()
            tv.selectedRange = NSRange(location: 0, length: 4)
            let key = PlatformKey(code: 30, isDown: true, characters: "b", modifiers: KeyCodes.ctrlOn, timestamp: 1)
            #expect(!_KeyCommandRouter.perform(key))
            #expect(screen.performed.isEmpty)
            screen.hasPriority = true
            #expect(_KeyCommandRouter.perform(key))
            screen.hasPriority = false
            // Text that can't be formatted has no use for the key.
            tv.allowsEditingTextAttributes = false
            #expect(_KeyCommandRouter.perform(key))
            #expect(screen.performed == ["bookmark:", "bookmark:"])
        }
    }

    @Test func aCommandDisabledOnceRunsWhenItCanAgain() {
        let screen = Disabler()
        withWindow(screen, app: SaveApp()) { _, _ in
            UIMainMenuSystem.shared.setNeedsRebuild()
            defer { UIMainMenuSystem.shared.setNeedsRebuild() }
            let added = UIKeyCommand(title: "Other", action: "other:", input: "o", modifierFlags: .command)
            screen.addKeyCommand(added)
            let save = PlatformKey(code: 47, isDown: true, characters: "s", modifiers: KeyCodes.ctrlOn, timestamp: 1)
            let other = PlatformKey(code: 43, isDown: true, characters: "o", modifiers: KeyCodes.ctrlOn, timestamp: 1)
            screen.canSave = false
            #expect(!_KeyCommandRouter.perform(save) && !_KeyCommandRouter.perform(other))
            #expect(_ShortcutsOverlay.commands().isEmpty)
            screen.canSave = true
            #expect(_ShortcutsOverlay.commands().count == 2)
            #expect(_KeyCommandRouter.perform(save) && _KeyCommandRouter.perform(other))
            #expect(screen.performed == 2)
        }
    }

    // MARK: Attachments

    @Test func textNextToAnAttachmentIsNotOne() {
        withWindow { _, tv in
            let text = NSMutableAttributedString(attachment: NSTextAttachment(image: UIImage(systemName: "leaf")!))
            text.append(NSAttributedString(string: "x", attributes: [.font: UIFont.systemFont(ofSize: 16)]))
            tv.attributedText = text
            let before = NSAttributedString(attributedString: tv.textStorage), manager = tv.undoManager!
            @MainActor func attachments() -> [Int] {
                let storage = tv.textStorage
                return (0..<storage.length).filter { storage.attribute(.attachment, at: $0, effectiveRange: nil) != nil }
            }
            tv.selectedRange = NSRange(location: 0, length: 2)
            _TextFormatting.apply(.textList(.disc), to: tv, styles: [])
            endEvent(manager)
            #expect(attachments() == [2])
            manager.undo()
            #expect(tv.textStorage.isEqual(to: before))
            tv.selectedRange = NSRange(location: 1, length: 0)
            #expect(tv.typingAttributes[.attachment] == nil)
            tv.insertText("y")
            #expect(attachments() == [0])
        }
    }

    // MARK: Printing

    @Test func labelColoredTextPrintsDarkInDarkMode() throws {
        try withWindow { w, tv in
            w.overrideUserInterfaceStyle = .dark
            tv.text = "Printed"
            tv.textColor = .label
            for styled in [false, true] {
                if styled {
                    tv.selectedRange = NSRange(location: 0, length: 7)
                    tv.alignCenter(nil)
                }
                let renderer = UIPrintPageRenderer(), formatter = tv.viewPrintFormatter()
                renderer.addPrintFormatter(formatter, startingAtPageAt: 0)
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                var image: UIImage!
                UITraitCollection(userInterfaceStyle: .dark).performAsCurrent {
                    #expect(formatter.pageCount == 1)
                    image = UIGraphicsImageRenderer(size: renderer.paperRect.size, format: format).image { _ in renderer.drawPage(at: 0, in: renderer.printableRect) }
                }
                let pixels = try #require(image.cgImage?.bitmap).pixels
                let ink = stride(from: 0, to: pixels.count, by: 4).filter { pixels[$0 + 3] > 200 }
                #expect(!ink.isEmpty && ink.allSatisfy { pixels[$0] < 60 }, "styled: \(styled)")
            }
        }
    }
}
}
