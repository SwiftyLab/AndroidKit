import Foundation
import Testing
import UIKit

/// `AttributedString(markdown:)`, which UIKitFoundationShims adds where Foundation lacks it.
@Suite struct MarkdownAttributedStringTests {
    /// The runs as `text|tags`, for comparing with what Apple's parser gives.
    private func runs(_ markdown: String, _ syntax: AttributedString.MarkdownParsingOptions.InterpretedSyntax =
        .inlineOnlyPreservingWhitespace) throws -> [String]
    {
        let text = try AttributedString(markdown: markdown, options: .init(interpretedSyntax: syntax))
        return text.runs.map { run in
            var tags: [String] = []
            if let intent = run.inlinePresentationIntent {
                if intent.contains(.emphasized) { tags.append("em") }
                if intent.contains(.stronglyEmphasized) { tags.append("strong") }
                if intent.contains(.code) { tags.append("code") }
                if intent.contains(.strikethrough) { tags.append("del") }
            }
            if let link = run.link { tags.append(link.absoluteString) }
            let string = String(text[run.range].characters)
            return tags.isEmpty ? string : string + "|" + tags.joined(separator: ",")
        }
    }

    @Test func emphasisAndStrongEmphasis() throws {
        #expect(try runs("Hello **world**") == ["Hello ", "world|strong"])
        #expect(try runs("*a* _b_ __c__ ***d***") == ["a|em", " ", "b|em", " ", "c|strong", " ", "d|em,strong"])
        #expect(try runs("a **b *c* d** e") == ["a ", "b |strong", "c|em,strong", " d|strong", " e"])
    }

    @Test func delimitersFollowTheFlankingRules() throws {
        #expect(try runs("snake_case_name") == ["snake_case_name"])
        #expect(try runs("2*3*4") == ["2", "3|em", "4"])
        #expect(try runs("unclosed **bold") == ["unclosed **bold"])
    }

    @Test func codeSpansEscapesAndStrikethrough() throws {
        #expect(try runs("`code *x*` and \\*not\\*") == ["code *x*|code", " and *not*"])
        #expect(try runs("~~gone~~ and ~one~") == ["gone|del", " and ", "one|del"])
    }

    @Test func linksAutolinksAndImages() throws {
        #expect(try runs("[Site](https://example.com/a?b=1) end") == ["Site|https://example.com/a?b=1", " end"])
        #expect(try runs("**bold [link](http://x.y)**") == ["bold |strong", "link|strong,http://x.y"])
        #expect(try runs("See <https://example.com> now") == ["See ", "https://example.com|https://example.com", " now"])
        #expect(try runs("![alt text](image.png)") == ["alt text"])
        #expect(try runs("[not a link] (x)") == ["[not a link] (x)"])
    }

    @Test func whitespaceDependsOnTheInterpretedSyntax() throws {
        #expect(try runs("**A**: yes\n**B**: no") == ["A|strong", ": yes\n", "B|strong", ": no"])
        #expect(try runs("Line one\n  line two", .inlineOnly) == ["Line one line two"])
    }

    @Test func intentsCanBeReadAndCleared() throws {
        var text = try AttributedString(markdown: "**x**")
        let range = try #require(text.runs.first?.range)
        #expect(text[range].inlinePresentationIntent == .stronglyEmphasized)
        text[range].inlinePresentationIntent = nil
        #expect(text.runs.first?.inlinePresentationIntent == nil)
    }
}

/// Core Graphics geometry that Foundation and CoreGraphics both could declare: one of them, so calls aren't ambiguous.
@Suite struct GeometryOverlapTests {
    @Test func rectContainsRect() {
        let outer = CGRect(x: 0, y: 0, width: 100, height: 100)
        let candidates = [CGVector(dx: 10, dy: 10), CGVector(dx: 95, dy: 0)]
        let inside = candidates.filter { outer.contains(CGRect(x: 0, y: 0, width: 10, height: 10).offsetBy(dx: $0.dx, dy: $0.dy)) }
        #expect(inside == [CGVector(dx: 10, dy: 10)])
        #expect(!outer.contains(CGRect(x: 50, y: 50, width: 60, height: 10)))
    }
}
