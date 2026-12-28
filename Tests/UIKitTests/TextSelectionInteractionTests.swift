import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct TextSelectionInteractionTests {
        private final class SelectionDelegate: NSObject, UITextInteractionDelegate, UITextSelectionDisplayInteractionDelegate {
            var changes: [String] = []
            let background = UIView(frame: CGRect(x: 2, y: 8, width: 340, height: 200))

            func interactionShouldBegin(_ interaction: UITextInteraction, at point: CGPoint) -> Bool { point.x >= 0 }
            func interactionWillBegin(_ interaction: UITextInteraction) { changes.append("begin") }
            func interactionDidEnd(_ interaction: UITextInteraction) { changes.append("end") }
            func selectionContainerViewBelowText(for interaction: UITextSelectionDisplayInteraction) -> UIView? { background }
        }

        @Test func tappingPressingAndDraggingUseTheSameTextInput() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 350, height: 600))
            window.isHidden = false
            let text = UITextView(frame: CGRect(x: 0, y: 110, width: 350, height: 140))
            text.text = "North platform"
            text.font = .systemFont(ofSize: 20)
            window.addSubview(text)
            let surface = UIView(frame: text.frame)
            window.addSubview(surface)
            let interaction = UITextInteraction(for: .editable)
            let observer = SelectionDelegate()
            interaction.delegate = observer
            interaction.textInput = text
            surface.addInteraction(interaction)
            defer {
                surface.removeInteraction(interaction)
                _ = text.resignFirstResponder()
                window.isHidden = true
            }
            window.layoutIfNeeded()
            let taps = interaction.gesturesForFailureRequirements.compactMap { $0 as? UITapGestureRecognizer }
            let tap = try #require(taps.first { $0.numberOfTapsRequired == 1 })
            let twice = try #require(taps.first { $0.numberOfTapsRequired == 2 })
            let press = try #require(surface.gestureRecognizers?.compactMap { $0 as? UILongPressGestureRecognizer }.first)
            let pan = try #require(surface.gestureRecognizers?.compactMap { $0 as? UIPanGestureRecognizer }.first)
            let touch = UITouch(id: 9)
            touch.window = window
            touch.view = surface
            for gesture in [tap, twice, press, pan] as [UIGestureRecognizer] { gesture._lastTouches = [touch] }
            func move(to offset: Int) throws {
                let position = try #require(text.position(from: text.beginningOfDocument, offset: offset))
                let caret = text.caretRect(for: position)
                touch._location = text.convert(CGPoint(x: caret.midX, y: caret.midY), to: window)
            }
            try move(to: 1)
            tap.state = .ended
            #expect(text.isFirstResponder && text.selectedRange.length == 0)
            try move(to: 2)
            twice.state = .ended
            #expect(text.selectedRange == NSRange(location: 0, length: 5))
            #expect(observer.changes == ["begin", "end", "begin", "end"])
            let display = interaction._display
            display.layoutManagedSubviews()
            let end = try #require(display.handleViews.last)
            touch._location = end.convert(CGPoint(x: end.bounds.midX, y: end.bounds.midY), to: window)
            #expect(pan._shouldReceive(touch))
            #expect(pan.delegate?.gestureRecognizer(pan, shouldRecognizeSimultaneouslyWith: tap) == false)
            pan.state = .began
            touch._location.x += 65
            pan.state = .changed
            #expect(text.selectedRange.location == 0 && text.selectedRange.length > 5)
            pan.state = .ended
            try move(to: 1)
            press.state = .began
            let start = text.selectedRange
            try move(to: 10)
            press.state = .changed
            #expect(text.selectedRange.location > start.location && text.selectedRange.length == 0)
            press.state = .ended
            #expect(observer.changes.suffix(2) == ["begin", "end"])
        }

        @Test func selectionOverlayConvertsHighlightsIntoTheBackgroundAndRendersHandles() throws {
            useTestFonts()
            let host = UIView(frame: CGRect(x: 0, y: 0, width: 360, height: 240))
            let delegate = SelectionDelegate()
            host.addSubview(delegate.background)
            let input = UITextView(frame: CGRect(x: 10, y: 15, width: 300, height: 130))
            host.addSubview(input)
            input.text = "Station\nDirection"
            input.selectedRange = NSRange(location: 0, length: 13)
            let display = UITextSelectionDisplayInteraction(textInput: input, delegate: delegate)
            input.addInteraction(display)
            defer { input.removeInteraction(display) }
            display.isActivated = true
            display.layoutManagedSubviews()
            #expect(display.highlightView.superview === delegate.background)
            let original = try #require(input.selectedTextRange)
            let first = try #require(input.selectionRects(for: original).first)
            let converted = try #require(display.highlightView.selectionRects.first)
            #expect(converted.rect == input.convert(first.rect, to: delegate.background))
            let handle = try #require(display.handleViews.first as? _TextSelectionHandleView)
            #expect(!handle.isVertical)
            handle.direction = .top
            let regular = UIGraphicsImageRenderer(size: host.bounds.size).image { _ in
                display.highlightView.draw(display.highlightView.bounds)
                handle.draw(handle.bounds)
            }
            handle.customShape = UIBezierPath(ovalIn: handle.bounds)
            let custom = UIGraphicsImageRenderer(size: handle.bounds.size).image { _ in handle.draw(handle.bounds) }
            #expect(regular.size == host.bounds.size)
            #expect(abs(custom.size.width - handle.bounds.width) <= 1 / custom.scale)
            #expect(abs(custom.size.height - handle.bounds.height) <= 1 / custom.scale)
            let decoded = try #require(_TextSelectionHandleView(coder: NSCoder()))
            #expect(decoded.direction == .leading)
            let restored = try #require(_TextSelectionHighlightView(coder: NSCoder()))
            #expect(restored.selectionRects.isEmpty)
        }
    }
}
