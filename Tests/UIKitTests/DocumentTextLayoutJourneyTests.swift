import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct DocumentTextLayoutJourneyTests {
        @Test func replacementTransfersTheStorageAndAllOfItsContainers() {
            let storage = NSTextStorage(string: "fare")
            let old = NSLayoutManager()
            storage.addLayoutManager(old)
            let first = NSTextContainer(), second = NSTextContainer(coder: NSCoder())
            old.addTextContainer(first)
            old.addTextContainer(second)
            let replacement = NSLayoutManager()
            second.replaceLayoutManager(replacement)
            #expect(old.textContainers.isEmpty && replacement.textStorage === storage)
            #expect(replacement.textContainers == [first, second] && first.layoutOrientation == .horizontal)
            let range = NSRange(location: 0, length: 4)
            storage.beginEditing()
            storage.addAttributes([.kern: 2], range: range)
            storage.replaceCharacters(in: NSRange(location: 4, length: 0), with: "s")
            #expect(storage.changeInLength == 1)
            storage.endEditing()
            storage.invalidateAttributes(in: range)
            storage.ensureAttributesAreFixed(in: range)
            #expect(!storage.fixesAttributesLazily && storage.string == "fares")
            #expect(storage.attribute(.kern, at: 0, effectiveRange: nil) as? Int == 2)
        }

        @Test func attachmentBoundsAndImageGlyphsSurviveAttributedStorage() throws {
            let box = CGRect(x: 1, y: -3, width: 40, height: 20)
            let attachment = try #require(NSTextAttachment(coder: NSCoder()))
            attachment.bounds = box
            attachment.adjustsImageSizeForAccessibilityContentSizeCategory = true
            let empty = NSTextAttachmentViewProvider()
            empty.loadView()
            #expect(empty.view == nil && empty.textAttachment == nil)
            let layout = NSTextLayoutManager()
            let provider = NSTextAttachmentViewProvider(textAttachment: attachment, parentView: nil,
                                                        textLayoutManager: layout, location: empty.location)
            #expect(provider.textAttachment === attachment && provider.textLayoutManager === layout)
            let bounds = attachment.attachmentBounds(for: [:], location: provider.location, textContainer: nil,
                                                      proposedLineFragment: box, position: .zero)
            #expect(attachment.adjustsImageSizeForAccessibilityContentSizeCategory && bounds == box)
            let text = NSAttributedString(attachment: attachment)
            #expect(text.prefersRTFD(in: NSRange(location: 0, length: 1)))
            let glyph = NSAdaptiveImageGlyph(imageContent: Data([5, 6, 7]))
            let copy = NSAdaptiveImageGlyph(imageContent: glyph.imageContent)
            #expect(copy.isEqual(glyph) && copy.hash == glyph.hash)
            #expect(copy.contentIdentifier == glyph.contentIdentifier && glyph.contentDescription.isEmpty)
            #expect(NSAdaptiveImageGlyph.contentType == .heic)
            #expect(NSAdaptiveImageGlyph(coder: NSCoder()).isEqual(NSAdaptiveImageGlyph()))
            let sticker = NSAttributedString(adaptiveImageGlyph: glyph, attributes: [.kern: 2])
            #expect(sticker.string == text.string && (sticker.string as NSString).character(at: 0) == UInt16(NSTextAttachment.character))
            #expect(sticker.attribute(.adaptiveImageGlyph, at: 0, effectiveRange: nil) as? NSAdaptiveImageGlyph === glyph)
        }

        @Test func decimalColumnsAndCellBordersKeepIndependentUnits() throws {
            let tab = try #require(NSTextTab(coder: NSCoder()))
            #expect(tab.location == 0 && tab.alignment == .left)
            let stops = NSTextTab.columnTerminators(for: Locale(identifier: "en_US"))
            let price = NSTextTab(textAlignment: .right, location: 120, options: [.columnTerminators: stops])
            #expect(price.options[.columnTerminators] as? CharacterSet == CharacterSet(charactersIn: "."))
            let block = try #require(NSTextBlock(coder: NSCoder()))
            let cell = try #require(NSTextTableBlock(coder: NSCoder()))
            #expect(cell.columnSpan == NSTextTableBlock().columnSpan)
            block.setContentWidth(60, type: .percentage)
            #expect(block.contentWidth == 60 && block.contentWidthValueType == .percentage)
            cell.setValue(90, type: .absolute, for: .width)
            cell.setWidth(2, type: .absolute, for: .border)
            cell.setBorderColor(.blue)
            cell.setBorderColor(nil, rectEdge: .minYEdge)
            #expect(cell.value(for: .width) == 90 && cell.valueType(for: .width) == .absolute)
            #expect(cell.widthValueType(for: .border, rectEdge: .minXEdge) == .absolute)
            #expect(cell.borderColor(for: .minYEdge) == nil && cell.borderColor(for: .maxYEdge) == .blue)
        }

        @Test func paragraphReplacementReachesTheSelectedBackingStore() {
            let manager = NSTextContentStorage()
            let storage = NSTextStorage(string: "one")
            manager.textStorage = storage
            manager.includesTextListMarkers = true
            manager.automaticallySynchronizesToBackingStore = true
            let layout = NSTextLayoutManager()
            manager.addTextLayoutManager(layout)
            let queue = OperationQueue()
            layout.layoutQueue = queue
            layout.limitsLayoutForSuspiciousContents = true
            layout.usesFontLeading = false
            layout.textContainer = NSTextContainer()
            #expect(layout.textContainer != nil && layout.layoutQueue === queue && layout.limitsLayoutForSuspiciousContents)
            #expect(!layout.usesFontLeading && layout.renderingAttributesValidator == nil && layout.delegate == nil)
            let item = NSTextListElement(attributedString: NSAttributedString(string: "two"))
            manager.performEditingTransaction(for: storage) {
                layout.replaceContents(in: manager.documentRange, with: [item])
            }
            layout.invalidateLayout(for: manager.documentRange)
            #expect(storage.string == item.attributedString.string && manager.includesTextListMarkers)
            let navigation = NSTextSelectionNavigation()
            navigation.rotatesCoordinateSystemForLayoutOrientation = true
            layout.textSelectionNavigation = navigation
            #expect(!layout.textSelectionNavigation.allowsNonContiguousRanges && navigation.rotatesCoordinateSystemForLayoutOrientation)
            let selection = NSTextSelection()
            selection.secondarySelectionLocation = manager.documentRange.endLocation
            selection.isLogical = true
            #expect(selection.isLogical && selection.secondarySelectionLocation != nil)
            let list = NSTextList()
            list.startingItemNumber = 3
            #expect(list.startingItemNumber == 3)
            let detached: [NSTextElement] = [NSTextElement(), NSTextParagraph(), NSTextListElement(),
                                            NSTextParagraph(textContentManager: manager), NSTextListElement(textContentManager: manager)]
            #expect(detached.allSatisfy { !$0.isRepresentedElement })
            let range = NSTextRange()
            let base = NSTextContentManager()
            base.replaceContents(in: range, with: detached)
            base.recordEditAction(in: range, newTextRange: range)
            #expect(range.isEmpty)
            let fragment = NSTextLayoutFragment()
            fragment.layoutQueue = queue
            #expect(fragment.layoutQueue === queue)
            #expect(NSTextViewportLayoutController().delegate == nil)
        }

        @Test func emptyArchivesCannotReconstructLayoutWithoutADocument() {
            let coder = NSCoder()
            #expect(NSTextContentManager(coder: coder) == nil && NSTextContentStorage(coder: coder) == nil)
            #expect(NSTextLayoutManager(coder: coder) == nil && NSTextLayoutFragment(coder: coder) == nil)
            #expect(NSTextLineFragment(coder: coder) == nil && NSTextList(coder: coder) == nil)
            #expect(NSTextSelection(coder: coder) == nil)
        }

        @Test func keyboardGeometryAndLegacyActionsBridgeToTextKitValues() {
            let point = CGPoint(x: 4, y: 9), size = CGSize(width: 144, height: 90)
            #expect(NSValue(cgPoint: point).cgPointValue == point && NSValue(cgSize: size).cgSizeValue == size)
            #expect(UITextDirection.layout(.left).rawValue == UITextLayoutDirection.left.rawValue)
            let actions = [NSControlCharacterZeroAdvancementAction, NSControlCharacterWhitespaceAction,
                           NSControlCharacterHorizontalTabAction, NSControlCharacterLineBreakAction,
                           NSControlCharacterParagraphBreakAction, NSControlCharacterContainerBreakAction]
            let expected: [NSLayoutManager.ControlCharacterAction] = [.zeroAdvancement, .whitespace, .horizontalTab,
                                                                     .lineBreak, .paragraphBreak, .containerBreak]
            #expect(actions == expected.map(\.rawValue))
            let keys: [NSAttributedString.Key] = [.backgroundColor, .foregroundColor, .font]
            #expect([UITextInputTextBackgroundColorKey, UITextInputTextColorKey, UITextInputTextFontKey] == keys.map(\.rawValue))
        }
    }
}
