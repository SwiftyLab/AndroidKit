import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct LayoutManagerHitTestingTests {
        @Test func rangesTrackTextAcrossContainersAndInvisibleGlyphsOnlyChangeTheDrawing() throws {
            useTestFonts()
            let content = String(repeating: "Red\tgreen blue\n", count: 5)
            let storage = NSTextStorage(string: content, attributes: [.font: UIFont.systemFont(ofSize: 15)])
            let manager = NSLayoutManager()
            storage.addLayoutManager(manager)
            let first = NSTextContainer(size: CGSize(width: 180, height: 48))
            let last = NSTextContainer(size: CGSize(width: 180, height: 600))
            manager.addTextContainer(first)
            manager.addTextContainer(last)
            var effective = NSRange()
            let before = manager.textContainer(forGlyphAt: 0, effectiveRange: &effective, withoutAdditionalLayout: true)
            #expect(before == nil && effective.location == NSNotFound)
            let firstRange = manager.glyphRange(for: first)
            let lastRange = manager.glyphRange(for: last)
            #expect(firstRange.length > 0 && lastRange.length > 0)
            #expect(NSMaxRange(firstRange) == lastRange.location)
            let found = manager.textContainer(forGlyphAt: firstRange.length, effectiveRange: &effective)
            #expect(found === last && effective == lastRange)
            let bounds = manager.boundingRect(forGlyphRange: lastRange, in: last)
            #expect(bounds.width > 0 && bounds.height > 0)
            let lower = manager.glyphIndex(for: CGPoint(x: 2, y: 900), in: last)
            #expect(NSLocationInRange(lower, lastRange))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let renderer = UIGraphicsImageRenderer(size: first.size, format: format)
            let plain = renderer.pngData { _ in manager.drawGlyphs(forGlyphRange: firstRange, at: .zero) }
            manager.showsInvisibleCharacters = true
            let marked = renderer.pngData { _ in manager.drawGlyphs(forGlyphRange: firstRange, at: .zero) }
            #expect(!marked.isEmpty && marked != plain)
            #expect(manager.glyphRange(for: first) == firstRange)
            #expect(storage.string == content)
            storage.replaceCharacters(in: NSRange(location: 0, length: storage.length), with: "Short")
            #expect(manager.glyphRange(for: last).length == 0)
            #expect(manager.glyphRange(for: first).length == 5)
        }

        @Test func aCentralExclusionRoutesHitsToTheClosestFragmentOnEitherSide() {
            useTestFonts()
            let storage = NSTextStorage(string: String(repeating: "ab cd ef gh ", count: 20),
                                        attributes: [.font: UIFont.systemFont(ofSize: 14)])
            let manager = NSLayoutManager()
            let column = NSTextContainer(size: CGSize(width: 260, height: 600))
            column.exclusionPaths = [UIBezierPath(rect: CGRect(x: 90, y: 0, width: 70, height: 54))]
            storage.addLayoutManager(manager)
            manager.addTextContainer(column)
            let left = manager.glyphIndex(for: CGPoint(x: 45, y: 8), in: column)
            let right = manager.glyphIndex(for: CGPoint(x: 200, y: 8), in: column)
            #expect(right > left)
            let leftLine = manager.lineFragmentRect(forGlyphAt: left, effectiveRange: nil)
            let rightLine = manager.lineFragmentRect(forGlyphAt: right, effectiveRange: nil)
            #expect(leftLine.minY == rightLine.minY && leftLine.maxX <= rightLine.minX)
            let span = NSRange(location: left, length: right - left + 1)
            #expect(manager.boundingRect(forGlyphRange: span, in: column).width > 70)
            withExtendedLifetime(storage) {}
        }

        @MainActor private final class ItemDelegate: NSObject, UITextViewDelegate {
            var links: [URL] = []
            var attachments: [NSTextAttachment] = []
            func textView(_ textView: UITextView, shouldInteractWith url: URL, in characterRange: NSRange) -> Bool {
                links.append(url)
                return false
            }
            func textView(_ textView: UITextView, shouldInteractWith attachment: NSTextAttachment, in characterRange: NSRange) -> Bool {
                attachments.append(attachment)
                return true
            }
        }

        @Test func attachmentAndLinkActionsReachLegacyDelegateMethodsWithoutOpeningTheLink() throws {
            useTestFonts()
            let delegate = ItemDelegate()
            let editor = UITextView(frame: CGRect(x: 0, y: 0, width: 320, height: 150))
            editor.isEditable = false
            editor.delegate = delegate
            let url = try #require(URL(string: "https://example.invalid/details"))
            let attachment = NSTextAttachment()
            attachment.bounds = CGRect(x: 0, y: 0, width: 20, height: 20)
            let text = NSMutableAttributedString(string: "Details", attributes: [.link: url])
            text.append(NSAttributedString(attachment: attachment))
            editor.attributedText = text
            let link = try #require(UITextItem._item(in: editor.textStorage, at: 2))
            let file = try #require(UITextItem._item(in: editor.textStorage, at: 7))
            editor._interact(with: link)
            editor._interact(with: file)
            #expect(delegate.links == [url])
            #expect(delegate.attachments.first === attachment)
            #expect(link.range == NSRange(location: 0, length: 7) && file.range.length == 1)
        }
    }
}
