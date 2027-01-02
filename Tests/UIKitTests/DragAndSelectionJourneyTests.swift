import Foundation
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct DragAndSelectionJourneyTests {
        private final class Delegate: NSObject, UITextSelectionDisplayInteractionDelegate, UITextInteractionDelegate {}

        @Test func textSelectionDelegatesFollowTheInput() throws {
            let field = UITextField()
            let delegate = Delegate()
            let display = UITextSelectionDisplayInteraction(textInput: field, delegate: delegate)
            #expect(display.textInput === field && display.delegate === delegate)
            let selection = UITextInteraction(for: .editable)
            selection.textInput = field
            selection.delegate = delegate
            field.addInteraction(selection)
            #expect(selection.textInput === field && selection.delegate === delegate)
            #expect(selection.gesturesForFailureRequirements.allSatisfy { $0 is UITapGestureRecognizer })
            field.removeInteraction(selection)
            selection.textInput = nil
            #expect(selection.textInput == nil)
            let cursor = try #require(UIStandardTextCursorView(coder: NSCoder()))
            #expect(!cursor.isUserInteractionEnabled)
            let rect = UITextSelectionRect()
            #expect(rect.rect == .zero && rect.transform == .identity && rect.writingDirection == .natural)
            #expect(!rect.isVertical && !rect.containsStart && !rect.containsEnd)
            let range = UITextRange()
            #expect(range.isEmpty && range.start === range.end && UITextPlaceholder().rects.isEmpty)
            let animator = UITextCursorDropPositionAnimator()
            #expect(animator.textInput == nil)
            var changes = 0
            UIView.performWithoutAnimation {
                animator.animate(alongsideChanges: { changes += 1 })
            }
            #expect(changes == 1)
        }

        @Test func previewIncludesAllThreeSelectedLines() {
            let text = UITextView(frame: CGRect(x: 0, y: 0, width: 240, height: 160))
            text.text = "First row\nSecond row\nThird row"
            let range = NSRange(location: 0, length: text.text.utf16.count)
            let manager = text.layoutManager
            let preview = UITextDragPreviewRenderer(layoutManager: manager, range: range)
            let raw = UITextDragPreviewRenderer(layoutManager: manager, range: range, unifyRects: false)
            #expect(preview.layoutManager === manager && !preview.firstLineRect.isEmpty)
            #expect(!preview.bodyRect.isEmpty && !preview.lastLineRect.isEmpty)
            var first = raw.firstLineRect
            var body = raw.bodyRect
            var last = raw.lastLineRect
            preview.adjust(firstLineRect: &first, bodyRect: &body, lastLineRect: &last, textOrigin: .zero)
            #expect(first == preview.firstLineRect && body == preview.bodyRect && last == preview.lastLineRect)
            #expect(preview.image.size.width > 0 && UITextDragPreviewRenderer().firstLineRect.isEmpty)
        }

        @Test func dragPreviewsPreserveTheDropDestination() throws {
            let host = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 160))
            let item = UIDragItem()
            item.setNeedsDropPreviewUpdate()
            #expect(item.itemProvider.registeredTypeIdentifiers.isEmpty)
            let target = UIDragPreviewTarget(container: host, center: host.center, transform: .identity)
            let url = try #require(URL(string: "https://example.org/tile"))
            let plain = UIDragPreview(for: url)
            let preview = UITargetedDragPreview(for: url, target: target)
            let titled = UITargetedDragPreview(for: url, title: "Tile", target: target)
            #expect(plain.view.bounds.width > 0 && UIDragPreview().view.bounds.isEmpty)
            #expect(preview.target.container === host && titled.target.center == host.center)
            #expect(UIDropProposal().operation == .cancel)
            let interactions: [any UIInteraction] = [UIDragInteraction(), UIDropInteraction(), UISpringLoadedInteraction()]
            for interaction in interactions {
                host.addInteraction(interaction)
                #expect(interaction.view === host)
                host.removeInteraction(interaction)
                #expect(interaction.view == nil)
            }
        }

        @Test func positionFeedbackAttachesToTheNotifyingView() {
            let view = UIView()
            let feedback = UIFeedbackGenerator(view: view)
            let impact = UIImpactFeedbackGenerator(style: .light, view: view)
            #expect(feedback.view === view && impact.view === view)
            let point = CGPoint(x: 14, y: 10)
            UIImpactFeedbackGenerator().impactOccurred(at: point)
            impact.impactOccurred(intensity: 0.5, at: point)
            UISelectionFeedbackGenerator().selectionChanged(at: point)
            UINotificationFeedbackGenerator().notificationOccurred(.success, at: point)
            let canvas = UICanvasFeedbackGenerator()
            canvas.alignmentOccurred(at: point)
            canvas.pathCompleted(at: point)
            view.removeInteraction(feedback)
            view.removeInteraction(impact)
            #expect(feedback.view == nil && impact.view == nil)
        }
    }
}
