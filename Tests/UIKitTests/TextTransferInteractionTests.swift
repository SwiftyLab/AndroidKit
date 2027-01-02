import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct TextTransferInteractionTests {
        init() { useTestFonts() }

        private final class UnstyledField: UITextField {
            override var font: UIFont? {
                get { nil }
                set { super.font = newValue }
            }
            override var textColor: UIColor? {
                get { nil }
                set { super.textColor = newValue }
            }
        }

        @MainActor private final class Observer: NSObject, UITextDragDelegate, UITextDropDelegate {
            var entered = false
            var updates = 0
            var ended = false
            func textDroppableView(_ view: any UIView & UITextDroppable, dropSessionDidEnter session: any UIDropSession) {
                entered = true
            }
            func textDroppableView(_ view: any UIView & UITextDroppable, dropSessionDidUpdate session: any UIDropSession) {
                updates += 1
            }
            func textDroppableView(_ view: any UIView & UITextDroppable, dropSessionDidEnd session: any UIDropSession) {
                ended = true
            }
        }

        @Test func observingDragAndDropDoesNotReplaceTheDefaultTextItemOrCopyProposal() throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 350, height: 450))
            let field = UnstyledField(frame: CGRect(x: 10, y: 30, width: 300, height: 48))
            let destination = UITextView(frame: CGRect(x: 10, y: 110, width: 300, height: 120))
            window.addSubview(field)
            window.addSubview(destination)
            let observer = Observer()
            field.textDragDelegate = observer
            destination.textDropDelegate = observer
            field.attributedText = NSAttributedString(string: "Coast")
            destination.text = "Route"
            destination.font = nil
            #expect(field._formattingFont.pointSize == UIFont.systemFontSize)
            #expect(destination._formattingFont.pointSize == UIFont.systemFontSize)
            window.layoutIfNeeded()
            let range = try #require(field.textRange(from: field.beginningOfDocument, to: field.endOfDocument))
            field.selectedTextRange = range
            let selection = try #require(field.selectionRects(for: range).first?.rect)
            let point = field.convert(CGPoint(x: selection.midX, y: selection.midY), to: window)
            let drag = try #require(field.textDragInteraction)
            let source = try #require(drag.delegate)
            let session = _DragSession(interaction: drag, window: window, location: point)
            defer { session.markEnded() }
            let items = source.dragInteraction(drag, itemsForBeginning: session)
            let item = try #require(items.first)
            session.add(items, from: field)
            let preview = try #require(source.dragInteraction(drag, previewForLifting: item, session: session))
            #expect(preview.view.bounds.size == selection.size)
            #expect((preview.view as? UIImageView)?.image != nil)
            let drop = _DropSession(drag: session)
            let interaction = try #require(destination.textDropInteraction)
            let target = try #require(interaction.delegate)
            session.windowLocation = destination.center
            target.dropInteraction(interaction, sessionDidEnter: drop)
            #expect(destination.isTextDropActive && observer.entered)
            let proposal = target.dropInteraction(interaction, sessionDidUpdate: drop)
            #expect(proposal.operation == .copy && observer.updates == 1)
            target.dropInteraction(interaction, sessionDidExit: drop)
            target.dropInteraction(interaction, sessionDidEnd: drop)
            #expect(!destination.isTextDropActive && observer.ended)
            #expect(field.text == "Coast" && destination.text == "Route")
        }

        @Test func removingTextTransferInteractionsResetsOptionsAndLeavesSelectionEditable() throws {
            let field = UITextField()
            let view = UITextView()
            field.text = "A"
            view.text = "B"
            field.textDragOptions = .stripTextColorFromPreviews
            view.textDragOptions = .stripTextColorFromPreviews
            let fieldDrag = try #require(field.textDragInteraction)
            let fieldDrop = try #require(field.textDropInteraction)
            let viewDrag = try #require(view.textDragInteraction)
            let viewDrop = try #require(view.textDropInteraction)
            field.removeInteraction(fieldDrag)
            field.removeInteraction(fieldDrop)
            view.removeInteraction(viewDrag)
            view.removeInteraction(viewDrop)
            #expect(field.textDragInteraction == nil && field.textDropInteraction == nil)
            #expect(view.textDragInteraction == nil && view.textDropInteraction == nil)
            #expect(field.textDragOptions.isEmpty && view.textDragOptions.isEmpty)
            #expect(!view.isTextDragActive && !view.isTextDropActive)
            #expect(!field.isTextDragActive && !field.isTextDropActive)
            view.selectedRanges = []
            #expect(view.selectedRange == NSRange(location: 0, length: 0))
            view.insertText("Next ")
            #expect(view.text == "Next B")
            view.text = nil
            #expect(view.textStorage.length == 0)
            view.text = "Again"
            view.attributedText = nil
            #expect(view.text == "" && view.selectedRange.length == 0)
        }

        @Test func clearingLinkStylingDoesNotRemoveTheLinkOrItsAction() throws {
            let previous = UIApplication._shared
            UIApplication._shared = UIApplication()
            defer { UIApplication._shared = previous }
            let saved = SystemPlatforms.override
            let system = HeadlessSystem()
            SystemPlatforms.override = system
            defer { SystemPlatforms.override = saved }
            let editor = UITextView(frame: CGRect(x: 0, y: 0, width: 260, height: 100))
            let link = try #require(URL(string: "https://example.org/timetables"))
            editor.isEditable = false
            editor.linkTextAttributes = nil
            editor.attributedText = NSAttributedString(string: "Map", attributes: [.link: link])
            editor.layoutIfNeeded()
            let range = try #require(editor.textRange(from: editor.beginningOfDocument, to: editor.endOfDocument))
            let rect = editor.firstRect(for: range)
            let item = try #require(editor._textItem(at: CGPoint(x: rect.midX, y: rect.midY)))
            #expect(item.range == NSRange(location: 0, length: 3))
            editor._interact(with: item)
            #expect(system.openedURLs == [link.absoluteString])
            #expect(editor.attributedText.attribute(.link, at: 0, effectiveRange: nil) as? URL == link)
        }
    }
}
