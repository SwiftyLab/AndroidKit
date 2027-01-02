@testable import CoreText
import Foundation
import Testing

extension SharedStateTests {
    @MainActor @Suite struct TruncatedCaretFallbackTests {
        @Test func unavailableEndCaretKeepsTheAttributedTokenUntilTheSuffixCanBeMeasured() throws {
            useTestFonts()
            let marker = NSAttributedString.Key("replacement")
            let ellipsis = NSAttributedString(string: "…", attributes: [marker: "omitted"])
            let token = CTLine(string: ellipsis, layout: _CTLineLayout(
                range: NSRange(location: 0, length: 1), origin: .zero, width: 8, ascent: 10,
                descent: 2, leading: 0, advance: 12, carets: [(0, 0), (1, 8)], runs: []))
            let text = NSAttributedString(string: "Cafe\u{301}")

            // The final character occupies two UTF-16 positions but has a single advance.
            func caption(endOffset: CGFloat) -> CTLine {
                CTLine(string: text, layout: _CTLineLayout(
                    range: NSRange(location: 0, length: text.length), origin: .zero, width: 40, ascent: 10,
                    descent: 2, leading: 0, advance: 12,
                    carets: [(0, 0), (1, 10), (2, 20), (3, 30), (text.length, endOffset)], runs: []))
            }

            let pending = caption(endOffset: .nan)
            let replacement = try #require(CTLineCreateTruncatedLine(pending, 19, .start, token))
            #expect(replacement.string.isEqual(to: ellipsis))
            #expect(CTLineCreateTruncatedLine(pending, 7, .start, token) == nil)

            let measured = caption(endOffset: 40)
            let clipped = try #require(CTLineCreateTruncatedLine(measured, 19, .start, token))
            #expect(clipped.string.string == "…e\u{301}")
            try #require(clipped.string.length == 3)
            #expect(clipped.string.attribute(marker, at: 0, effectiveRange: nil) as? String == "omitted")
            #expect(clipped.string.attribute(marker, at: 1, effectiveRange: nil) == nil)
            #expect(text.string == "Cafe\u{301}")
        }
    }
}
