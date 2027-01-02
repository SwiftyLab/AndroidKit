import Foundation
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct TextDragLiftTests {
        @MainActor private final class Recorder: NSObject, UITextDragDelegate {
            var selectedText: String?
            var previewRequests = 0
            var willAnimate = false
            var didBegin = false
            var operations: [UIDropOperation] = []

            func textDraggableView(_ view: any UIView & UITextDraggable, itemsForDrag request: any UITextDragRequest) -> [UIDragItem] {
                guard request.isSelected, request.existingItems.isEmpty else { return [] }
                selectedText = (view as? UITextView)?.text(in: request.dragRange)
                return request.suggestedItems
            }
            func textDraggableView(_ view: any UIView & UITextDraggable, dragPreviewForLiftingItem item: UIDragItem,
                                   session: any UIDragSession) -> UITargetedDragPreview? {
                previewRequests += 1
                return nil
            }
            func textDraggableView(_ view: any UIView & UITextDraggable, willAnimateLiftWith animator: any UIDragAnimating,
                                   session: any UIDragSession) {
                willAnimate = true
            }
            func textDraggableView(_ view: any UIView & UITextDraggable, dragSessionWillBegin session: any UIDragSession) {
                didBegin = true
            }
            func textDraggableView(_ view: any UIView & UITextDraggable, dragSessionDidEnd session: any UIDragSession,
                                   with operation: UIDropOperation) {
                operations.append(operation)
            }
        }

        @Test func cancellingAMultilineLiftKeepsEveryCharacterInTheEditor() async throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 380, height: 650))
            window.isHidden = false
            defer { window.isHidden = true }
            let source = UITextView(frame: CGRect(x: 20, y: 60, width: 320, height: 180))
            let original = "Line one\nLine two\nLine three"
            let delegate = Recorder()
            source.text = original
            source.textDragDelegate = delegate
            source.textDragOptions = [.stripTextColorFromPreviews]
            window.addSubview(source)
            window.layoutIfNeeded()
            source.selectedRange = NSRange(location: 5, length: 12)
            let range = try #require(source.selectedTextRange)
            let regions = source.selectionRects(for: range).filter { !$0.rect.isEmpty }
            try #require(regions.count >= 2)
            let start = regions[0].rect
            let drag = try #require(source.textDragInteraction)
            defer { if drag._session != nil { drag._lift.state = .cancelled } }
            let finger = UITouch(id: ScrollTouchDriver.newID())
            finger.window = window
            finger.view = source
            finger._location = source.convert(CGPoint(x: start.midX, y: start.midY), to: window)
            drag._lift._lastTouches = [finger]
            drag._lift.state = .began
            let session = try #require(drag._session)
            let item = try #require(session.items.first)
            #expect(delegate.selectedText == "one\nLine two")
            #expect(delegate.previewRequests > 0 && delegate.willAnimate)
            let lifted = try #require(session.overlay.view(for: item))
            #expect(lifted.bounds.height > start.height)
            finger._location = CGPoint(x: 160, y: 430)
            drag._lift.state = .changed
            #expect(delegate.didBegin && source.isTextDragActive)
            #expect(session.dropSession.allowsMoveOperation)
            drag._lift.state = .cancelled
            #expect(session.isEnded)
            // The drag delegate is notified when the preview has settled back in the editor.
            CALayer._advanceAnimations(to: CACurrentMediaTime() + 1)
            CATransaction._runCompletions()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            #expect(delegate.operations == [.cancel])
            #expect(!source.isTextDragActive)
            #expect(source.text == original)
        }
    }
}
