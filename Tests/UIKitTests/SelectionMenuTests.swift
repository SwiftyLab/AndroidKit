import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct SelectionMenuTests {
        init() { useTestFonts() }

        private final class PlainInput: UITextView {
            override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool { false }
        }

        @Test func fallbackMenuSelectsTheWordThenTheWholeDocument() throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 480, height: 750))
            window.isHidden = false
            let input = PlainInput(frame: CGRect(x: 20, y: 120, width: 420, height: 140))
            input.text = "Northbound train"
            input.font = .systemFont(ofSize: 18)
            window.addSubview(input)
            let surface = UIView(frame: input.frame)
            window.addSubview(surface)
            let interaction = UITextInteraction(for: .editable)
            interaction.textInput = input
            surface.addInteraction(interaction)
            defer {
                surface.removeInteraction(interaction)
                _EditMenuView.dismissAll(animated: false)
                _ = input.resignFirstResponder()
                window.isHidden = true
            }
            window.layoutIfNeeded()
            _ = input.becomeFirstResponder()
            input.selectedRange = NSRange(location: 2, length: 0)
            let watcher = _TextInteractionInputDelegate.shared
            watcher.textWillChange(input)
            watcher.textDidChange(input)
            watcher.conversationContext(UIConversationContext(), didChange: input)
            #expect(input.selectedRange == NSRange(location: 2, length: 0))
            interaction.showMenu()
            func choose(_ title: String) throws {
                let bar = try #require(_EditMenuView.active.last { !$0.isDismissing })
                let box = try #require(bar.frameOfItem(titled: title))
                let touch = UITouch(id: 42)
                touch.window = window
                touch.view = bar
                touch._location = CGPoint(x: box.midX, y: box.midY)
                let event = UIEvent()
                bar.touchesBegan([touch], with: event)
                bar.touchesEnded([touch], with: event)
            }
            try choose("Select")
            #expect(input.selectedRange == NSRange(location: 0, length: 10))
            try choose("Select All")
            #expect(input.selectedRange == NSRange(location: 0, length: input.textStorage.length))
            #expect(input.text == "Northbound train")
        }

        @Test func tappingAnActiveCaretClosesItsSelectionMenu() throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 420, height: 720))
            window.isHidden = false
            let text = PlainInput(frame: CGRect(x: 30, y: 120, width: 360, height: 120))
            text.text = "Station"
            window.addSubview(text)
            let interaction = UITextInteraction(for: .editable)
            text.addInteraction(interaction)
            defer {
                text.removeInteraction(interaction)
                _EditMenuView.dismissAll(animated: false)
                _ = text.resignFirstResponder()
                window.isHidden = true
            }
            window.layoutIfNeeded()
            _ = text.becomeFirstResponder()
            text.selectedRange = NSRange(location: 0, length: 0)
            let recognizers = interaction.gesturesForFailureRequirements.compactMap { $0 as? UITapGestureRecognizer }
            let tap = try #require(recognizers.first { $0.numberOfTapsRequired == 1 })
            let caret = text.caretRect(for: text.beginningOfDocument)
            let touch = UITouch(id: 3)
            touch.window = window
            touch.view = text
            touch._location = text.convert(CGPoint(x: caret.midX, y: caret.midY), to: window)
            tap._lastTouches = [touch]
            interaction.showMenu()
            let menu = try #require(_EditMenuView.active.last { !$0.isDismissing })
            tap.state = .ended
            #expect(menu.isDismissing)
            #expect(text.selectedRange == NSRange(location: 0, length: 0))
        }

        @Test func aPairOfCommandsFittingWithoutChevronsStaysOnOnePage() {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 550))
            let commands = ["Insert", "Remove"].map { UIAction(title: $0) { _ in } }
            let menu = _EditMenuView(menu: UIMenu(children: commands), target: CGRect(x: 60, y: 140, width: 1, height: 20), in: window)
            menu.rebuild()
            let naturalWidth = menu.frame.width
            window.bounds.size.width = naturalWidth + 24
            menu.rebuild()
            #expect(menu.visibleTitles == ["Insert", "Remove"])
            #expect(menu.frame.width == naturalWidth)
            window.bounds.size.width = naturalWidth
            menu.rebuild()
            #expect(menu.visibleTitles == ["Insert"])
        }

        @Test func legacyRowActionsCompleteBothWithAndWithoutACustomHandler() {
            let row = IndexPath(row: 3, section: 1)
            let view = UITableViewCell(style: .default, reuseIdentifier: nil)
            let basic = UITableViewRowAction()
            basic.title = "Remove"
            let action = basic._contextualAction(for: row)
            #expect(action.style == .destructive && action.title == "Remove")
            var results = [Bool]()
            action.handler(action, view) { results.append($0) }
            var visited: [IndexPath] = []
            let edit = UITableViewRowAction(style: .normal, title: "Rename") { _, path in visited.append(path) }
            let custom = edit._contextualAction(for: row)
            custom.handler(custom, view) { results.append($0) }
            #expect(custom.style == .normal && visited == [row])
            #expect(results == [true, true])
        }
    }
}
