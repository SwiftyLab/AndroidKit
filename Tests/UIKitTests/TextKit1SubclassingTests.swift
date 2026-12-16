import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

/// The documented way to subclass NSTextStorage: a backing string and the four primitives, each reporting
/// its edit.
private final class BackedStorage: NSTextStorage {
    let backing = NSMutableAttributedString(string: "")
    override var string: String { backing.string }
    override func attributes(at location: Int, effectiveRange range: NSRangePointer?) -> [NSAttributedString.Key: Any] {
        backing.attributes(at: location, effectiveRange: range)
    }
    override func replaceCharacters(in range: NSRange, with str: String) {
        beginEditing()
        backing.replaceCharacters(in: range, with: str)
        edited(.editedCharacters, range: range, changeInLength: (str as NSString).length - range.length)
        endEditing()
    }
    override func setAttributes(_ attrs: [NSAttributedString.Key: Any]?, range: NSRange) {
        beginEditing()
        backing.setAttributes(attrs, range: range)
        edited(.editedAttributes, range: range, changeInLength: 0)
        endEditing()
    }
}

/// A highlighter: colors every "x" in `processEditing` before calling `super`, as apps do.
private final class HighlightingStorage: NSTextStorage {
    var rounds = 0
    override func processEditing() {
        rounds += 1
        let ns = string as NSString
        removeAttribute(.foregroundColor, range: NSRange(location: 0, length: ns.length))
        var r = ns.range(of: "x")
        while r.location != NSNotFound {
            addAttribute(.foregroundColor, value: UIColor.red, range: r)
            let next = NSMaxRange(r)
            r = ns.range(of: "x", options: [], range: NSRange(location: next, length: ns.length - next))
        }
        super.processEditing()
    }
}

/// Hides every "#" while `hiding` is on, through `shouldGenerateGlyphs`.
private final class HidingDelegate: NSObject, NSLayoutManagerDelegate {
    var hiding = true
    func layoutManager(_ layoutManager: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
                       properties props: UnsafePointer<NSLayoutManager.GlyphProperty>, characterIndexes charIndexes: UnsafePointer<Int>,
                       font aFont: UIFont, forGlyphRange glyphRange: NSRange) -> Int {
        guard hiding, let storage = layoutManager.textStorage else { return 0 }
        let ns = storage.string as NSString
        var newProps = (0..<glyphRange.length).map { props[$0] }
        for k in 0..<glyphRange.length where ns.character(at: charIndexes[k]) == 0x23 { newProps[k] = .null }
        newProps.withUnsafeBufferPointer { p in
            layoutManager.setGlyphs(glyphs, properties: p.baseAddress!, characterIndexes: charIndexes, font: aFont, forGlyphRange: glyphRange)
        }
        return glyphRange.length
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct TextKit1SubclassingTests {
    init() { useTestFonts() }

    private let font = UIFont.systemFont(ofSize: 16)

    @Test func subclassesWithTheirOwnBackingStoreWork() {
        let storage = BackedStorage()
        let lm = NSLayoutManager()
        storage.addLayoutManager(lm)
        let container = NSTextContainer(size: CGSize(width: 200, height: 0))
        lm.addTextContainer(container)
        storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "hello world")
        #expect(storage.length == 11)
        storage.addAttribute(.foregroundColor, value: UIColor.red, range: NSRange(location: 0, length: 5))
        #expect(storage.backing.attribute(.foregroundColor, at: 1, effectiveRange: nil) as? UIColor == .red)
        #expect(storage.attribute(.foregroundColor, at: 1, effectiveRange: nil) as? UIColor == .red)
        #expect(storage.attribute(.foregroundColor, at: 6, effectiveRange: nil) == nil)
        storage.append(NSAttributedString(string: "!", attributes: [.font: font]))
        storage.deleteCharacters(in: NSRange(location: 0, length: 6))
        #expect(storage.backing.string == "world!")
        #expect(storage.length == 6)
        #expect(storage.attributedSubstring(from: NSRange(location: 0, length: 5)).string == "world")
        #expect(storage.attribute(.font, at: 5, effectiveRange: nil) as? UIFont == font)
        #expect(lm.numberOfGlyphs == 6)
        #expect(lm.usedRect(for: container).width > 0)

        // A text view on it edits the subclass's text.
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100), textContainer: container)
        tv.selectedRange = NSRange(location: 6, length: 0)
        tv.insertText(" ok")
        #expect(storage.backing.string == "world! ok")
        #expect(tv.text == "world! ok")
        #expect(tv.attributedText.length == 9)
    }

    @Test func aSubclassCanChangeAttributesInProcessEditing() {
        let storage = HighlightingStorage()
        storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "axbx")
        #expect(storage.attribute(.foregroundColor, at: 1, effectiveRange: nil) as? UIColor == .red)
        #expect(storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) == nil)
        #expect(storage.rounds == 1)
        #expect(storage.editedRange.location == NSNotFound)
    }

    @Test func glyphsADelegateHidesComeBackWhenItStops() {
        let storage = NSTextStorage(string: "a#b", attributes: [.font: font])
        let lm = NSLayoutManager()
        storage.addLayoutManager(lm)
        let container = NSTextContainer(size: CGSize(width: 200, height: 0))
        lm.addTextContainer(container)
        let delegate = HidingDelegate()
        lm.delegate = delegate
        #expect(lm.propertyForGlyph(at: 1).contains(.null))
        delegate.hiding = false
        // An attribute edit regenerates the glyphs.
        storage.addAttribute(.foregroundColor, value: UIColor.blue, range: NSRange(location: 0, length: 3))
        #expect(!lm.propertyForGlyph(at: 1).contains(.null))
        #expect(lm.boundingRect(forGlyphRange: NSRange(location: 1, length: 1), in: container).width > 0)
    }

    @Test func tableCellsWithNegativePositionsDontCrash() {
        let table = NSTextTable()
        table.numberOfColumns = 1
        let block = NSTextTableBlock(table: table, startingRow: -1, rowSpan: 1, startingColumn: -2, columnSpan: 1)
        #expect(block.startingRow == 0 && block.startingColumn == 0)
        let style = NSMutableParagraphStyle()
        style.textBlocks = [block]
        let text = NSAttributedString(string: "cell", attributes: [.font: font, .paragraphStyle: style])
        let size = text.boundingRect(with: CGSize(width: 200, height: 0), options: [.usesLineFragmentOrigin], context: nil).size
        #expect(size.height > 0)
    }

    @Test func attachmentsMeasureOffTheMainThread() async {
        let attachment = NSTextAttachment(image: UIImage())
        attachment.bounds = CGRect(x: 0, y: 0, width: 40, height: 20)
        let plain = NSTextAttachment()
        let text = NSMutableAttributedString(attachment: attachment)
        text.append(NSAttributedString(attachment: plain))
        nonisolated(unsafe) let shared = text
        let width = await Task.detached {
            shared.boundingRect(with: CGSize(width: 300, height: 0), options: [.usesLineFragmentOrigin], context: nil).width
        }.value
        #expect(width >= 40)
    }

    @Test func plainLabelsKeepTheUnderlineStyleAndColor() {
        let style = NSUnderlineStyle.double.rawValue | NSUnderlineStyle.patternDash.rawValue
        let text = NSAttributedString(string: "under", attributes: [.font: font, .underlineStyle: style, .underlineColor: UIColor.green])
        let block = _Text.layout(text, width: 200)
        #expect(block.styles.first?.underlineStyle == style)
        #expect(block.styles.first?.underlineColor == .green)
    }
}
}
