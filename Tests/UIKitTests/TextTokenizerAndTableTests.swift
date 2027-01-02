import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct TextTokenizerAndTableTests {
        @Test func inputTokenizerMovesByWordParagraphAndGraphemeAndDrivesSelectionGeometry() throws {
            useTestFonts()
            let editor = UITextView(frame: CGRect(x: 0, y: 0, width: 320, height: 220))
            editor.text = "North line\n🚆 South"
            let start = editor.beginningOfDocument
            let inside = try #require(editor.position(from: start, offset: 2))
            let second = try #require(editor.position(from: start, offset: 11))
            let forward = UITextDirection.storage(.forward)
            let backward = UITextDirection.storage(.backward)
            let tokenizer = editor.tokenizer
            #expect(tokenizer.isPosition(inside, withinTextUnit: .word, inDirection: forward))
            #expect(!tokenizer.isPosition(inside, atBoundary: .word, inDirection: forward))
            #expect(tokenizer.isPosition(start, atBoundary: .paragraph, inDirection: backward))
            #expect(tokenizer.isPosition(second, withinTextUnit: .line, inDirection: forward))
            let word = try #require(tokenizer.position(from: inside, toBoundary: .word, inDirection: forward))
            let paragraph = try #require(tokenizer.position(from: inside, toBoundary: .paragraph, inDirection: forward))
            let afterTrain = try #require(tokenizer.position(from: second, toBoundary: .character, inDirection: forward))
            #expect(editor.offset(from: start, to: word) == 5)
            #expect(editor.offset(from: start, to: paragraph) == 10)
            #expect(editor.offset(from: second, to: afterTrain) == 2)
            let range = try #require(editor.textRange(from: inside, to: afterTrain))
            editor.selectedTextRange = range
            let fragments = editor.selectionRects(for: range)
            #expect(fragments.count >= 2)
            for fragment in fragments {
                #expect(!fragment.isVertical && fragment.transform == .identity)
                #expect(fragment.writingDirection == .leftToRight)
            }
            editor.selectedRange = NSRange(location: 11, length: 0)
            #expect(editor._handleEditingKey(code: 112, modifiers: 0))
            #expect(editor.text == "North line\n South")
            #expect(editor._handleEditingKey(code: 19, modifiers: 0))
            #expect(editor.selectedRange.location < 11)
            #expect(editor._handleEditingKey(code: 20, modifiers: 0))
            #expect(editor.selectedRange.location >= 11)
        }

        @Test func aSpanningTableCellIsVerticallyCenteredBetweenTwoBorderedRows() {
            useTestFonts()
            let table = NSTextTable()
            table.numberOfColumns = 2
            let document = NSMutableAttributedString(string: "")
            var offsets: [Int] = []
            for (row, column, span, text) in [(0, 0, 2, "Local\n"), (0, 1, 1, "North\n"), (1, 1, 1, "South")] {
                let cell = NSTextTableBlock(table: table, startingRow: row, rowSpan: span, startingColumn: column, columnSpan: 1)
                cell.setWidth(2, type: .absolute, for: .border)
                cell.setWidth(4, type: .absolute, for: .padding)
                cell.verticalAlignment = .middle
                cell.backgroundColor = column == 0 ? .yellow : .white
                let paragraph = NSMutableParagraphStyle()
                paragraph.textBlocks = [cell]
                offsets.append(document.length)
                document.append(NSAttributedString(string: text, attributes: [
                    .paragraphStyle: paragraph, .font: UIFont.systemFont(ofSize: 16)
                ]))
            }
            let storage = NSTextStorage(attributedString: document)
            let layout = NSLayoutManager()
            storage.addLayoutManager(layout)
            let container = NSTextContainer(size: CGSize(width: 320, height: 200))
            layout.addTextContainer(container)
            let rects = offsets.map { layout.boundingRect(forGlyphRange: NSRange(location: $0, length: 1), in: container) }
            #expect(rects[0].minX < rects[1].minX && rects[1].minX == rects[2].minX)
            #expect(rects[1].minY < rects[0].minY && rects[0].minY < rects[2].minY)
            let range = layout.glyphRange(for: container)
            let image = UIGraphicsImageRenderer(size: container.size).image { _ in
                layout.drawBackground(forGlyphRange: range, at: .zero)
                layout.drawGlyphs(forGlyphRange: range, at: .zero)
            }
            #expect(image.size == container.size && storage.string == "Local\nNorth\nSouth")
        }

        @Test func exportingStyledRunsPreservesEmphasisAndRoundTripsUTF16() throws {
            useTestFonts()
            let title = NSMutableAttributedString(string: "East & West", attributes: [
                .font: UIFont.boldSystemFont(ofSize: 15),
                .foregroundColor: UIColor.blue,
                .underlineStyle: NSUnderlineStyle.single.rawValue
            ])
            title.append(NSAttributedString(string: "\nCafé", attributes: [.strikethroughStyle: NSUnderlineStyle.single.rawValue]))
            let range = NSRange(location: 0, length: title.length)
            let rich = try title.data(from: range, documentAttributes: [.documentType: "NSRTF"])
            let markup = String(decoding: rich, as: UTF8.self)
            #expect(markup.contains("\\fonttbl") && markup.contains("\\strike") && markup.contains("\\ul"))
            let html = try title.data(from: range, documentAttributes: [.documentType: "NSHTML"])
            #expect(String(decoding: html, as: UTF8.self).contains("East &amp; West"))
            let encoding = Int(String.Encoding.utf16LittleEndian.rawValue)
            let plain = try title.data(from: range, documentAttributes: [.documentType: "NSPlainText", .characterEncoding: encoding])
            let loaded = try NSAttributedString(data: plain, options: [.characterEncoding: encoding], documentAttributes: nil)
            #expect(loaded.string == title.string)
        }
    }
}
