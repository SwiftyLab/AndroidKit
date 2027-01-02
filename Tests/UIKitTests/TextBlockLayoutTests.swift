import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct TextBlockLayoutTests {
        init() { useTestFonts() }

        @Test func aPartiallyStyledTextBlockResolvesOnlyTheSpecifiedEdges() {
            let block = NSTextBlock()
            #expect(block.contentWidth == 0 && block.contentWidthValueType == .absolute)
            #expect(block.width(for: .padding, rectEdge: .maxXEdge) == 0)
            #expect(block.widthValueType(for: .padding, rectEdge: .maxXEdge) == .absolute)
            block.setContentWidth(75, type: .percentage)
            block.setWidth(5, type: .percentage, for: .padding, rectEdge: .minXEdge)
            block.setWidth(2, type: .absolute, for: .border)
            block.setWidth(3, type: .absolute, for: .margin, rectEdge: .maxYEdge)
            #expect(block._resolvedValue(.width, reference: 200) == 150)
            #expect(block._insets(reference: 200) == UIEdgeInsets(top: 2, left: 12, bottom: 5, right: 2))
            #expect(block._insets(reference: 100) == UIEdgeInsets(top: 2, left: 7, bottom: 5, right: 2))
            #expect(block.widthValueType(for: .padding, rectEdge: .minXEdge) == .percentage)
            #expect(block.width(for: .padding, rectEdge: .maxXEdge) == 0)
        }

        @Test func detachedFragmentReflowsAnExcerptWithoutChangingTheOriginalParagraph() throws {
            let paragraph = NSTextParagraph(attributedString: NSAttributedString(string: "East West"))
            let detached = NSTextLayoutFragment(textElement: paragraph, range: nil)
            #expect(detached.rangeInElement.isEmpty)
            let line = try #require(detached.textLineFragments.first)
            #expect(line.characterRange == NSRange(location: 0, length: 9))
            #expect(detached.layoutFragmentFrame.width > 0)
            #expect(detached.textAttachmentViewProviders.isEmpty)
            let start = _TextKit2Location(0)
            paragraph.elementRange = NSTextRange(location: start, end: _TextKit2Location(9))
            let range = try #require(NSTextRange(location: _TextKit2Location(5), end: _TextKit2Location(9)))
            let excerpt = NSTextLayoutFragment(textElement: paragraph, range: range)
            #expect(excerpt._text.string == "West")
            #expect(excerpt._location(at: -6).compare(range.location) == .orderedSame)
            #expect(excerpt._offset(of: start) == 0)
            #expect(excerpt.textLineFragments.first?.characterRange == NSRange(location: 0, length: 4))
            let originalSize = excerpt.layoutFragmentFrame.size
            excerpt.invalidateLayout()
            #expect(excerpt.textLineFragments.count == 1)
            #expect(excerpt.layoutFragmentFrame.size == originalSize)
            #expect(paragraph.attributedString.string == "East West")
        }

        @Test func listContainersDoNotConsumeNumbersAndWordsRespectSurroundingSpaces() throws {
            let list = NSTextList(markerFormat: .decimal, options: 0)
            let first = NSTextListElement(contents: NSAttributedString(string: "North"), textList: list, children: nil)
            let last = NSTextListElement(contents: NSAttributedString(string: "South"), textList: list, children: nil)
            let grouping = NSTextListElement(parent: nil, textList: list, contents: nil, children: nil)
            let root = try #require(NSTextListElement(children: [first, grouping, last], textList: list, nestingLevel: 0))
            #expect(root.childElements.count == 3)
            #expect(!grouping.isRepresentedElement)
            #expect(grouping._itemNumber == list.startingItemNumber)
            #expect(last._itemNumber == first._itemNumber + 1)
            #expect(!first.isRepresentedElement)
            first.elementRange = NSTextRange(location: _TextKit2Location(0), end: _TextKit2Location(5))
            #expect(first.isRepresentedElement)
            let phrase = "  3.5   miles  \r\n"
            #expect(_TK2.wordRange(in: phrase, at: 0) == NSRange(location: 0, length: 2))
            #expect(_TK2.wordRange(in: phrase, at: 3) == NSRange(location: 2, length: 3))
            #expect(_TK2.wordRange(in: phrase, at: 6) == NSRange(location: 5, length: 3))
            #expect(_TK2.wordRange(in: phrase, at: 14) == NSRange(location: 13, length: 2))
        }

        private final class ForeignLocation: NSObject, NSTextLocation {
            func compare(_ location: any NSTextLocation) -> ComparisonResult { .orderedSame }
        }

        private final class InlineBadge: NSTextAttachment {
            var offsets = [Int]()
            override func attachmentBounds(for textContainer: NSTextContainer?, proposedLineFragment lineFrag: CGRect,
                                           glyphPosition position: CGPoint, characterIndex charIndex: Int) -> CGRect {
                offsets.append(charIndex)
                return bounds
            }
            override func image(forBounds imageBounds: CGRect, textContainer: NSTextContainer?, characterIndex charIndex: Int) -> UIImage? {
                offsets.append(charIndex)
                return image
            }
        }

        @Test func attachmentsResolveForeignLocationsAtTheStartAndSurviveProviderDetachment() {
            let location = ForeignLocation()
            let badge = InlineBadge()
            badge.bounds = CGRect(x: 0, y: -2, width: 10, height: 8)
            badge.image = .checkmark
            let box = badge.attachmentBounds(for: [:], location: location, textContainer: nil,
                                             proposedLineFragment: .zero, position: .zero)
            #expect(box == badge.bounds)
            let icon = badge.image(for: box, attributes: [:], location: location, textContainer: nil)
            #expect(icon === badge.image)
            _ = badge.image(for: box, attributes: [:], location: _TextKit2Location(7), textContainer: nil)
            #expect(badge.offsets == [0, 0, 7])
            let detached = NSTextAttachmentViewProvider()
            let empty = detached.attachmentBounds(for: [:], location: location, textContainer: nil,
                                                  proposedLineFragment: box, position: .zero)
            #expect(empty == .zero)
        }
    }
}

extension SharedStateTests.TextBlockLayoutTests {
    @Test func containerlessManagerMeasuresAnUnboundedParagraphAndReturnsSelectionGeometry() throws {
        let manager = NSTextLayoutManager()
        let initial = manager.documentRange
        #expect(initial.isEmpty)
        #expect(manager.usageBoundsForTextContainer.width == 0)
        #expect(manager._documentLocation(-1).compare(initial.location) == .orderedSame)
        let storage = NSTextContentStorage()
        storage.attributedString = NSAttributedString(string: "East")
        storage.addTextLayoutManager(manager)
        let complete = storage.documentRange
        manager.ensureLayout(for: complete)
        let size = manager.usageBoundsForTextContainer.size
        #expect(size.width > 0 && size.height > 0)
        var rects = [CGRect]()
        manager.enumerateTextSegments(in: complete, type: .selection) { range, rect, _, _ in
            #expect(range?.isEqual(to: complete) == true)
            rects.append(rect)
            return true
        }
        let only = try #require(rects.first)
        #expect(rects.count == 1 && only.width > 0 && only.height > 0)
        #expect(manager.textContainer == nil)
        storage.removeTextLayoutManager(manager)
        #expect(manager.documentRange.isEmpty)
    }
}
