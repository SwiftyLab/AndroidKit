import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct GlyphLayoutJourneyTests {
        @Test func layingOutAndRedrawingAnEditedLabelKeepsCaretAndGlyphCoordinatesConsistent() throws {
            useTestFonts()
            let font = UIFont.systemFont(ofSize: 16)
            let storage = NSTextStorage(string: "Metro", attributes: [.font: font])
            let manager = try #require(NSLayoutManager(coder: NSCoder()))
            storage.addLayoutManager(manager)
            let bounds = CGRect(x: 0, y: 0, width: 200, height: 100)
            let container = NSTextContainer(size: bounds.size)
            manager.addTextContainer(container)
            let all = NSRange(location: 0, length: storage.length)
            manager.ensureGlyphs(forCharacterRange: all)
            manager.ensureGlyphs(forGlyphRange: all)
            manager.ensureLayout(forCharacterRange: all)
            manager.ensureLayout(forGlyphRange: all)
            manager.ensureLayout(forBoundingRect: bounds, in: container)
            var characterIndex = 0, glyphIndex = 0
            manager.getFirstUnlaidCharacterIndex(&characterIndex, glyphIndex: &glyphIndex)
            #expect(characterIndex == all.length && glyphIndex == manager.firstUnlaidGlyphIndex())
            #expect(!manager.hasNonContiguousLayout && manager.firstUnlaidCharacterIndex() == all.length)

            var glyphs = [CGGlyph](repeating: 0, count: all.length)
            var indices = [Int](repeating: -1, count: all.length)
            var levels = [UInt8](repeating: 1, count: all.length)
            var properties = [NSLayoutManager.GlyphProperty](repeating: [], count: all.length)
            let count = manager.getGlyphs(in: all, glyphs: &glyphs, properties: &properties,
                                          characterIndexes: &indices, bidiLevels: &levels)
            #expect(count == all.length && indices == Array(0..<all.length))
            #expect(levels.allSatisfy { $0 == 0 })
            var valid: ObjCBool = false
            let first = manager.cgGlyph(at: 0, isValidIndex: &valid)
            #expect(valid.boolValue && first == glyphs[0])
            #expect(manager.glyph(at: 0) == first && manager.cgGlyph(at: 0) == first)
            _ = manager.cgGlyph(at: count, isValidIndex: &valid)
            #expect(!valid.boolValue && !manager.isValidGlyphIndex(count))
            #expect(manager.propertyForGlyph(at: 0) == properties[0])
            #expect(manager.characterIndexForGlyph(at: manager.glyphIndexForCharacter(at: 3)) == 3)
            var actual = NSRange(location: 0, length: 0)
            let range = manager.glyphRange(forCharacterRange: all, actualCharacterRange: &actual)
            #expect(actual == all && range == all)
            let characters = manager.characterRange(forGlyphRange: range, actualGlyphRange: &actual)
            #expect(characters == all && actual == all)

            manager.setTextContainer(container, forGlyphRange: all)
            var line = NSRange(location: 0, length: 0)
            let used = manager.lineFragmentUsedRect(forGlyphAt: 0, effectiveRange: &line)
            let fragment = manager.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil)
            #expect(line == all && used.width > 0)
            manager.setLineFragmentRect(fragment, forGlyphRange: line, usedRect: used)
            manager.setLocation(manager.location(forGlyphAt: 0), forStartOfGlyphRange: line)
            #expect(manager.lineFragmentUsedRect(forGlyphAt: 0, effectiveRange: nil, withoutAdditionalLayout: true) == used)
            #expect(manager.glyphRange(forBoundingRectWithoutAdditionalLayout: bounds, in: container) == all)
            #expect(NSLocationInRange(0, manager.range(ofNominallySpacedGlyphsContaining: 0)))
            var selection = CGRect.null
            manager.enumerateEnclosingRects(forGlyphRange: all, withinSelectedGlyphRange: all, in: container) {
                rect, _ in selection = selection.union(rect)
            }
            #expect(selection.intersects(used))
            let point = CGPoint(x: used.midX, y: used.midY)
            let fraction = manager.fractionOfDistanceThroughGlyph(for: point, in: container)
            #expect((0...1).contains(fraction))
            let stops = manager.getLineFragmentInsertionPoints(forCharacterAt: 0, alternatePositions: false,
                                                               inDisplayOrder: true, positions: nil, characterIndexes: nil)
            #expect(stops > 1)
            manager.setExtraLineFragmentRect(fragment, usedRect: used, textContainer: container)
            #expect(manager.extraLineFragmentRect == fragment && manager.extraLineFragmentUsedRect == used)
            #expect(manager.extraLineFragmentTextContainer === container)

            manager.invalidateDisplay(forCharacterRange: all)
            manager.invalidateDisplay(forGlyphRange: all)
            let image = UIGraphicsImageRenderer(size: bounds.size).image { context in
                manager.strikethroughGlyphRange(all, strikethroughType: .single, lineFragmentRect: fragment,
                                                lineFragmentGlyphRange: line, containerOrigin: .zero)
                manager.showCGGlyphs(glyphs, positions: [CGPoint(x: 0, y: 18)], count: 1, font: font,
                                     matrix: .identity, attributes: [:], in: context.cgContext)
            }
            #expect(image.cgImage != nil)
            manager.setNotShownAttribute(true, forGlyphAt: 0)
            manager.setDrawsOutsideLineFragment(true, forGlyphAt: 0)
            #expect(manager.notShownAttribute(forGlyphAt: 0) && manager.drawsOutsideLineFragment(forGlyphAt: 0))
            manager.setAttachmentSize(CGSize(width: 14, height: 14), forGlyphRange: NSRange(location: 0, length: 1))
            storage.replaceCharacters(in: all, with: "Train station")
            manager.ensureLayout(for: container)
            #expect(manager.firstUnlaidGlyphIndex() == storage.length)
            manager.removeTextContainer(at: 0)
            #expect(manager.textContainers.isEmpty && container.layoutManager == nil)
        }
    }
}
