import Foundation
import Testing
@testable import TextEngine

/// A variable font with a `wght` axis: `TEXTENGINE_VARIABLE_FONT`, or Android's Roboto copied to `build/fonts`
/// (`adb pull /system/fonts/Roboto-Regular.ttf build/fonts/`). Tests that need one skip without it.
private let variableFontPath = [ProcessInfo.processInfo.environment["TEXTENGINE_VARIABLE_FONT"],
                                "build/fonts/Roboto-Regular.ttf", "/System/Library/Fonts/SFNS.ttf"]
    .compactMap { $0 }.first { FileManager.default.fileExists(atPath: $0) }

@Suite struct FontFaceTests {
    private func ink(_ face: FontFace, _ scalar: Unicode.Scalar, size: Float = 48) -> Int {
        face.image(glyph: face.glyph(for: scalar), pixelSize: size).coverage.reduce(0) { $0 + Int($1) }
    }

    @Test(.enabled(if: variableFontPath != nil))
    func weightAxisMakesGlyphsHeavier() throws {
        let path = try #require(variableFontPath)
        let regular = try #require(FontFace(path: path, variations: [FontVariation("wght", 400)]))
        let bold = try #require(FontFace(path: path, variations: [FontVariation("wght", 700)]))
        #expect(ink(bold, "H") > ink(regular, "H") * 5 / 4)
    }

    @Test(.enabled(if: variableFontPath != nil))
    func collectionPicksTheVariationForTheWeight() throws {
        let path = try #require(variableFontPath)
        let sources = [400, 700].map {
            FontSource(path: path, family: "Test", weight: $0, variations: [FontVariation("wght", Float($0))])
        }
        let fonts = FontCollection(sources: sources, defaultFamily: "Test")
        let regular = try #require(fonts.face(weight: 400))
        let bold = try #require(fonts.face(weight: 700))
        #expect(regular !== bold)
        #expect(ink(bold, "H") > ink(regular, "H") * 5 / 4)
    }

    /// Android's font iterator lists a variable font once, at its default instance.
    @Test(.enabled(if: variableFontPath != nil))
    func collectionVariesASingleSourceToTheRequestedWeight() throws {
        let path = try #require(variableFontPath)
        let fonts = FontCollection(sources: [FontSource(path: path, family: "Test", weight: 400,
                                                        variations: [FontVariation("wdth", 100)])], defaultFamily: "Test")
        let regular = try #require(fonts.face(weight: 400)), bold = try #require(fonts.face(weight: 700))
        #expect(regular !== bold)
        #expect(bold.variations.contains(FontVariation("wght", 700)))
        #expect(bold.variations.contains(FontVariation("wdth", 100)))
        #expect(ink(bold, "H") > ink(regular, "H") * 5 / 4)
        #expect(fonts.face(weight: 700) === bold)
        let face = try #require(fonts.face(weight: 400))
        #expect(face.axis("wght")?.maximum ?? 0 >= 700)
    }

    /// Android's fonts.xml gives every Roboto weight all three axes.
    @Test(.enabled(if: variableFontPath != nil))
    func androidAxisSetKeepsWidthAndWeight() throws {
        let path = try #require(variableFontPath)
        func face(_ weight: Float) -> FontFace? {
            FontFace(path: path, variations: [FontVariation("ital", 0), FontVariation("wdth", 100), FontVariation("wght", weight)])
        }
        let plain = try #require(FontFace(path: path))
        let regular = try #require(face(400)), bold = try #require(face(700))
        let w = { (f: FontFace) in f.image(glyph: f.glyph(for: "H"), pixelSize: 48).width }
        #expect(abs(w(regular) - w(plain)) <= 1)
        #expect(ink(bold, "H") > ink(regular, "H") * 5 / 4)
    }

    @Test func variationTagPacksFourCharacters() {
        #expect(FontVariation("wght", 1).tag == 0x7767_6874)
    }

    /// FreeType keeps one list of open fonts, which threads opening and closing their own must not corrupt.
    @Test(.enabled(if: variableFontPath != nil))
    func fontsOpenAndCloseOnSeveralThreads() async throws {
        let path = try #require(variableFontPath)
        let opened = await withTaskGroup(of: Int.self) { group in
            for _ in 0..<8 {
                group.addTask { (0..<300).reduce(0) { n, _ in n + (FontFace(path: path) == nil ? 0 : 1) } }
            }
            return await group.reduce(0, +)
        }
        #expect(opened == 2400)
    }
}
