import Foundation
import Rasterizer
import Testing
@testable import UIKit
import UIKitPlatform

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct InlineTextContentTests {
        init() { useTestFonts() }

        @Test func inlineAttachmentUsesViewSizeUntilTheDocumentProvidesExplicitBounds() {
            let attachment = NSTextAttachment()
            let storage = NSTextContentStorage()
            let origin = storage.documentRange.location
            let provider = NSTextAttachmentViewProvider(textAttachment: attachment, parentView: nil,
                                                         textLayoutManager: nil, location: origin)
            let view = UIView(frame: CGRect(x: 5, y: 4, width: 23, height: 17))
            provider.view = view
            func measured() -> CGRect {
                provider.attachmentBounds(for: [:], location: origin, textContainer: nil,
                                          proposedLineFragment: CGRect(x: 0, y: 0, width: 200, height: 30), position: .zero)
            }
            #expect(measured() == view.bounds)
            attachment.bounds = CGRect(x: 0, y: -2, width: 18, height: 18)
            #expect(measured() == attachment.bounds)
            provider.tracksTextAttachmentViewBounds = true
            view.bounds.size = CGSize(width: 32, height: 21)
            #expect(measured().size == view.bounds.size)
            provider.view = nil
            #expect(measured() == attachment.bounds)
        }

        @Test func repeatedAdaptiveGlyphDrawingDecodesOnceAndCachesAFailedDecode() throws {
            let previous = Platforms.current
            let platform = HeadlessPlatform()
            var requests = [[UInt8]]()
            platform.imageDecoder = { bytes in
                requests.append(bytes)
                guard bytes == [4, 7] else { return nil }
                return Bitmap(width: 4, height: 7, pixels: Array(repeating: 255, count: 4 * 7 * 4))
            }
            Platforms.current = platform
            defer { Platforms.current = previous }
            let glyph = NSAdaptiveImageGlyph(imageContent: Data([4, 7]))
            let missing = NSAdaptiveImageGlyph(imageContent: Data([0]))
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20))
            func draw(_ object: NSAdaptiveImageGlyph) throws -> [UInt8] {
                let rendered = renderer.image { _ in
                    _Text.drawAttachment(object, index: 0, frame: CGRect(x: 2, y: 2, width: 12, height: 14), container: nil)
                }
                return try #require(rendered.cgImage?.bitmap.pixels)
            }
            let first = try draw(glyph)
            let again = try draw(glyph)
            #expect(first == again && first.contains(255))
            let blank = try draw(missing)
            let stillBlank = try draw(missing)
            #expect(blank == stillBlank && blank.allSatisfy { $0 == 0 })
            #expect(requests == [[4, 7], [0]])
        }

        @Test func sceneFormattingPreservesIndependentSelectionsAndDeduplicatesColors() {
            let body = NSMutableAttributedString(string: "ABA", attributes: [.foregroundColor: UIColor.blue])
            body.addAttribute(.foregroundColor, value: UIColor.red, range: NSRange(location: 1, length: 1))
            let descriptor = UITextFormattingViewController.FormattingDescriptor(string: body, range: NSRange(location: 0, length: 3))
            #expect(descriptor.textColors == [.blue, .red])
            let left = UIWindowScene(session: UISceneSession(), connectionOptions: .init())
            let right = UIWindowScene(session: UISceneSession(), connectionOptions: .init())
            let first = UITextFormattingCoordinator._coordinator(for: left)
            let second = UITextFormattingCoordinator._coordinator(for: right)
            defer {
                first.setSelectedAttributes([:], isMultiple: false)
                second.setSelectedAttributes([:], isMultiple: false)
            }
            first.setSelectedAttributes([.foregroundColor: UIColor.blue], isMultiple: false)
            second.setSelectedAttributes([.foregroundColor: UIColor.red], isMultiple: false)
            #expect(first === UITextFormattingCoordinator._coordinator(for: left))
            #expect(first !== second)
            #expect(first._selectedAttributes[.foregroundColor] as? UIColor == .blue)
            #expect(second._selectedAttributes[.foregroundColor] as? UIColor == .red)
        }

        @Test func accessoryWindowCannotTakeFocusFromEditorAndContextDoesNotChangeItsSelection() {
            let editor = UITextField()
            editor.text = "Note"
            editor.selectedTextRange = editor.textRange(from: editor.beginningOfDocument, to: editor.endOfDocument)
            let before = editor.selectedTextRange
            let accessory = _InputViewsWindow(frame: CGRect(x: 0, y: 480, width: 360, height: 50))
            #expect(!accessory.canBecomeKey)
            let watcher = _InputConnectionWatcher(_InputConnection.shared)
            watcher.conversationContext(UIConversationContext(), didChange: editor)
            watcher.conversationContext(nil, didChange: editor)
            #expect(editor.text == "Note")
            #expect(editor.selectedTextRange?.isEmpty == before?.isEmpty)
            #expect(!accessory.isKeyWindow)
        }

        private final class DictionaryPanel: UIReferenceLibraryViewController {
            var dismissals = [Bool]()
            override func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {
                dismissals.append(flag)
                super.dismiss(animated: flag, completion: completion)
            }
        }

        @Test func referencePanelCanBeDismissedAfterAnUnsuccessfulLookup() throws {
            let panel = DictionaryPanel(term: "esplanade")
            panel.loadViewIfNeeded()
            let done = try #require(panel.view.subviews.compactMap { $0 as? UIButton }.first { $0.currentTitle == "Done" })
            #expect(panel.title == "esplanade")
            done.sendActions(for: .touchUpInside)
            #expect(panel.dismissals == [true])
        }
    }
}
