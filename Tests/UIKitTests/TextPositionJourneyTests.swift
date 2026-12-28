import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct TextPositionJourneyTests {
        private let frame = CGRect(x: 0, y: 0, width: 240, height: 88)

        private final class Transfer: NSObject, UITextDragDelegate, UITextDropDelegate {
            func textDraggableView(_ view: any UIView & UITextDraggable, itemsForDrag request: any UITextDragRequest) -> [UIDragItem] {
                request.suggestedItems
            }
        }

        @Test func movingAndReplacingAWordWorksInBothEditors() throws {
            useTestFonts()
            let field = UITextField(frame: frame)
            let note = UITextView(frame: frame)
            field.text = "Red line"
            note.text = field.text
            let inputs: [any UITextInput] = [field, note]
            for input in inputs {
                input.textInputView.layoutIfNeeded()
                #expect(input.isEditable && input.inputDelegate == nil)
                let start = input.beginningOfDocument
                let afterWord = try #require(input.position(from: start, in: .right, offset: 3))
                let prefix = try #require(input.characterRange(byExtending: afterWord, in: .left))
                let suffix = try #require(input.characterRange(byExtending: afterWord, in: .right))
                #expect(input.text(in: prefix) == "Red" && input.text(in: suffix) == " line")
                let right = try #require(input.position(within: prefix, farthestIn: .right))
                #expect(input.offset(from: start, to: right) == 3)
                let clipped = try #require(input.closestPosition(to: .zero, within: suffix))
                #expect(input.compare(clipped, to: afterWord) == .orderedSame)
                #expect(input.characterRange(at: .zero) != nil)
                input.setBaseWritingDirection(.leftToRight, for: prefix)
                #expect(input.baseWritingDirection(for: start, in: .forward) == .leftToRight)
                input.selectedTextRange = prefix
                input.markedTextStyle = [.underlineStyle: 1]
                #expect(input.markedTextStyle?[.underlineStyle] as? Int == 1)
                input.setMarkedText("Blue", selectedRange: NSRange(location: 4, length: 0))
                let marked = try #require(input.markedTextRange)
                #expect(input.text(in: marked) == "Blue")
                input.unmarkText()
                #expect(input.markedTextRange == nil)
            }
            #expect(field.text == "Blue line" && note.text == "Blue line")
            #expect(field.tokenizer === field.tokenizer)
        }

        @Test func formattingSelectedTextAndDeletingTheWordRetainsTheRestOfTheLine() throws {
            useTestFonts()
            let field = UITextField(frame: frame)
            field.defaultTextAttributes = [.font: UIFont.systemFont(ofSize: 16), .foregroundColor: UIColor.blue]
            field.placeholder = "Route"
            #expect(field.placeholderRect(forBounds: field.bounds).width > 0)
            field.allowsEditingTextAttributes = true
            field.text = "Fast train"
            let inside = try #require(field.position(from: field.beginningOfDocument, offset: 2))
            field.selectedTextRange = field.textRange(from: inside, to: inside)
            field.select(nil)
            let selected = try #require(field.selectedTextRange)
            #expect(field.text(in: selected) == "Fast")
            field.toggleItalics(nil)
            field.toggleUnderline(nil)
            field.increaseSize(nil)
            field.decreaseSize(nil)
            field.updateTextAttributes { original in
                var attributes = original
                attributes[.kern] = 2
                return attributes
            }
            let kern = field.attributedText?.attribute(.kern, at: 0, effectiveRange: nil) as? Int
            #expect(kern == 2)
            field.delete(nil)
            #expect(field.text == " train")
        }

        @Test func replacingSearchResultsAndEditingSelectionsKeepsTheCustomInputViews() throws {
            useTestFonts()
            let note = UITextView(frame: frame)
            let keys = UIView()
            let toolbar = UIView()
            note.inputView = keys
            note.inputAccessoryView = toolbar
            note.allowsEditingTextAttributes = true
            note.text = "East bound"
            #expect(note.hasText)
            note.selectedRanges = [NSRange(location: 2, length: 0)]
            note.select(nil)
            let found = try #require(note.selectedTextRange)
            #expect(note.text(in: found) == "East")
            note.replace(foundTextRange: found, document: nil, withText: "West")
            #expect(note.text == "West bound")
            note.selectAll(nil)
            defer { _ = note.resignFirstResponder() }
            note.alignJustified(nil)
            note.alignLeft(nil)
            note.decreaseSize(nil)
            #expect(note.selectedRange.length == 10)
            note.delete(nil)
            #expect(!note.hasText && note.inputView === keys && note.inputAccessoryView === toolbar)
        }

        @Test func dragAndDropCanShareAnEditorPolicyWithoutSharingTheAccessory() {
            let transfer = Transfer()
            let field = UITextField(frame: frame)
            let note = UITextView(frame: frame)
            field.inputAccessoryView = UIView()
            field.textDropDelegate = transfer
            note.textDropDelegate = transfer
            field.textDragDelegate = transfer
            note.textDragDelegate = transfer
            field.textDragOptions = [.stripTextColorFromPreviews]
            note.textDragOptions = field.textDragOptions
            #expect(note.textDragOptions.contains(.stripTextColorFromPreviews))
            #expect(field.textDragDelegate === transfer && note.textDragDelegate === transfer)
            #expect(field.textDropDelegate === transfer && note.textDropDelegate === transfer)
            #expect(field.inputAccessoryView != nil && note.inputAccessoryView == nil)
        }
    }
}
