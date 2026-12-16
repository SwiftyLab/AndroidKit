import Foundation
import Testing
@testable import TextEngine

/// A text font: Android's Roboto in `build/fonts`, or a Linux system font.
private let textFontPath = [ProcessInfo.processInfo.environment["TEXTENGINE_VARIABLE_FONT"], "build/fonts/Roboto-Regular.ttf",
                            "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", "/System/Library/Fonts/SFNS.ttf"]
    .compactMap { $0 }.first { FileManager.default.fileExists(atPath: $0) }

/// Where carets can stand, which text fields and text views place and hit-test with.
@Suite struct CaretStopTests {
    @Test(.enabled(if: textFontPath != nil))
    func everyCharacterAndTheLineEndHaveAStop() throws {
        let path = try #require(textFontPath)
        let face = try #require(FontFace(path: path))
        let layout = TextLayout.make([TextSpan(text: "ab\ncd", face: face, size: 20)])
        #expect(layout.lines.count == 2)
        #expect(layout.lines[0].carets.map(\.utf16Offset) == [0, 1, 2])
        #expect(layout.lines[1].carets.map(\.utf16Offset) == [3, 4, 5])
        let xs = layout.lines[0].carets.map(\.x)
        #expect(xs[0] == 0 && xs[1] > 0 && xs[2] > xs[1])
        #expect(abs(xs[2] - layout.lines[0].width) < 0.01)
    }

    @Test(.enabled(if: textFontPath != nil))
    func emptyParagraphsKnowWhereTheyAre() throws {
        let path = try #require(textFontPath)
        let face = try #require(FontFace(path: path))
        let layout = TextLayout.make([TextSpan(text: "a\n\nb\n", face: face, size: 20)])
        #expect(layout.lines.map(\.utf16Range) == [0..<1, 2..<2, 3..<4, 5..<5])
        #expect(layout.lines[1].carets == [CaretStop(utf16Offset: 2, x: 0)])
        #expect(layout.lines[3].carets.map(\.utf16Offset) == [5])
    }

    @Test(.enabled(if: textFontPath != nil))
    func alignmentMovesTheStops() throws {
        let path = try #require(textFontPath)
        let face = try #require(FontFace(path: path))
        var style = ParagraphStyle()
        style.alignment = .right
        let layout = TextLayout.make([TextSpan(text: "abc", face: face, size: 20)], width: 200, style: style)
        let line = try #require(layout.lines.first)
        #expect(abs((line.carets.last?.x ?? 0) - 200) < 0.01)
        #expect(line.carets.first?.x == line.origin.x)
    }

    @Test(.enabled(if: textFontPath != nil))
    func wrappedLinesShareTheirBoundary() throws {
        let path = try #require(textFontPath)
        let face = try #require(FontFace(path: path))
        let layout = TextLayout.make([TextSpan(text: "one two three four", face: face, size: 20)], width: 80)
        #expect(layout.lines.count > 1)
        for (a, b) in zip(layout.lines, layout.lines.dropFirst()) {
            #expect(a.carets.last?.utf16Offset == b.carets.first?.utf16Offset)
        }
        // A combining mark has no width of its own: the stop inside the character sits at its end.
        let accented = TextLayout.make([TextSpan(text: "e\u{301}x", face: face, size: 20)])
        let stops = try #require(accented.lines.first?.carets)
        #expect(stops.map(\.utf16Offset) == [0, 1, 2, 3])
        #expect(stops[1].x == stops[2].x)
    }
}
