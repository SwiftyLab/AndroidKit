import Foundation
import Testing
import TextEngine

#if os(Android)
private let layoutFontPath: String? = "/system/fonts/Roboto-Regular.ttf"
#else
private let layoutFontPath = [
    ProcessInfo.processInfo.environment["TEXTENGINE_VARIABLE_FONT"],
    "build/fonts/Roboto-Regular.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    "/usr/share/fonts/truetype/liberation2/LiberationSans-Regular.ttf"
].compactMap { $0 }.first { FileManager.default.fileExists(atPath: $0) }
#endif

@Suite struct FontLayoutJourneyTests {
    private func openFont() throws -> FontFace {
        let path = try #require(layoutFontPath)
        return try #require(FontFace(path: path))
    }

    @Test(.enabled(if: layoutFontPath != nil))
    func wrappingKeepsClosingPunctuationWithThePrecedingLetter() throws {
        let face = try openFont()
        func span(_ text: String) -> TextSpan { TextSpan(text: text, face: face, size: 20) }
        let width = TextLayout.make([span("mmmm")]).size.x + 0.5
        let word = TextLayout.make([span("mmmmm")], width: width)
        #expect(word.lines.first?.scalarRange == 0..<4)
        for suffix in ["!", ")", "…"] {
            let wrapped = TextLayout.make([span("mmmm" + suffix)], width: width)
            #expect(wrapped.lines.map(\.scalarRange) == [0..<3, 3..<5])
        }
    }

    @Test(.enabled(if: layoutFontPath != nil))
    func reopeningFontBytesPreservesNamesFeaturesAndGeometry() throws {
        let file = try openFont()
        let data = try #require(file.fileData)
        let memory = try #require(FontFace(data: data))
        #expect(memory.fileData == data)
        #expect(file.hasTrueTypeOutlines && memory.hasTrueTypeOutlines)
        #expect(memory.hasTable("head") && memory.hasTable("name") && !memory.hasTable("zzzz"))
        let languages = file.nameLanguages(id: 1)
        #expect(!languages.isEmpty && Set(languages).count == languages.count)
        for language in languages {
            let family = try #require(memory.name(id: 1, language: language))
            #expect(!family.isEmpty && family == file.name(id: 1, language: language))
        }
        #expect(memory.nameLanguages(id: 1) == languages)
        #expect(memory.nameLanguages(id: 0xFFFF).isEmpty)
        let features = file.featureTags
        #expect(!features.isEmpty && Set(features).count == features.count)
        #expect(memory.featureTags == features)
        let box = file.boundingBox
        #expect(box.width > 0 && box.height > 0)
        #expect(memory.boundingBox == box)
        let glyph = file.glyph(for: "H")
        #expect(glyph != 0 && memory.glyph(for: "H") == glyph)
        #expect(file.verticalAdvance(glyph: glyph) > 0)
        #expect(memory.verticalAdvance(glyph: glyph) == file.verticalAdvance(glyph: glyph))
        let origin = memory.verticalOrigin(glyph: glyph)
        #expect(origin == file.verticalOrigin(glyph: glyph))
        #expect(origin.x >= 0 && origin.x <= memory.advance(glyph: glyph))
        #expect(file.ligatureCarets(glyph: glyph).isEmpty)
        let height = file.metrics(size: 16).lineHeight
        #expect(height > 0 && abs(memory.metrics(size: 32).lineHeight - 2 * height) < 0.01)
    }

    @Test(.enabled(if: layoutFontPath != nil))
    func paintingTwoLinesRetainsTagsSizesAndLigatureCarets() throws {
        let face = try openFont()
        let spans = [TextSpan(text: "office\n", face: face, size: 22, tag: 7),
                     TextSpan(text: "AB", face: face, size: 14, tag: 8)]
        let layout = TextLayout.make(spans)
        try #require(layout.lines.count == 2)
        var painted: [(glyph: UInt32, position: SIMD2<Float>, tag: Int)] = []
        layout.forEachGlyph { font, size, glyph, position, tag in
            #expect(font === face && glyph > 0)
            #expect(size == (tag == 7 ? 22 : 14))
            let carets = font.ligatureCarets(glyph: glyph)
            #expect(carets == carets.sorted())
            for caret in carets { #expect(caret >= 0 && caret <= font.advance(glyph: glyph)) }
            painted.append((glyph, position, tag))
        }
        let runs = layout.lines.flatMap(\.runs)
        #expect(painted.map(\.glyph) == runs.flatMap(\.glyphs))
        #expect(painted.map(\.position) == runs.flatMap(\.positions))
        #expect(painted.first?.tag == 7 && painted.suffix(2).map(\.tag) == [8, 8])
        let first = try #require(painted.first)
        let last = try #require(painted.last)
        #expect(first.position.y < last.position.y)
        #expect(last.glyph == face.glyph(for: "B"))
    }

    @Test func breaksBetweenIdeographsExcludeClosingPunctuation() {
        let text = Array("甲乙、丙。丁".unicodeScalars)
        let offsets = text.indices.dropFirst().filter { index in
            ShapedParagraph.canBreak(after: text[index - 1], before: text[index])
                && !ShapedParagraph.noBreakBefore(text[index])
        }
        #expect(offsets == [1, 3, 5])
        for mark in "…!),.:;?]}，．」』）".unicodeScalars {
            #expect(ShapedParagraph.noBreakBefore(mark))
        }
        #expect(!ShapedParagraph.noBreakBefore("A"))
    }
}
