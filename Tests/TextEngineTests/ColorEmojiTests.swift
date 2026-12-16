import Foundation
import Rasterizer
import Testing
import CHarfBuzz
@testable import TextEngine

/// Android's color emoji font, copied to `build/fonts` (`adb pull /system/fonts/NotoColorEmoji.ttf build/fonts/`).
/// Android 13+ ships it as COLRv1 (outlines and gradients); older versions as CBDT (PNGs). Tests skip without it.
private let emojiFontPath = [ProcessInfo.processInfo.environment["TEXTENGINE_EMOJI_FONT"], "build/fonts/NotoColorEmoji.ttf"]
    .compactMap { $0 }.first { FileManager.default.fileExists(atPath: $0) }
/// A CBDT (PNG) build of Noto Color Emoji, as Android 12 and earlier ship. Tests skip without it.
private let cbdtFontPath = [ProcessInfo.processInfo.environment["TEXTENGINE_CBDT_FONT"], "build/fonts/NotoColorEmoji-CBDT.ttf"]
    .compactMap { $0 }.first { FileManager.default.fileExists(atPath: $0) }
private let robotoPath = "build/fonts/Roboto-Regular.ttf"
private let hasRoboto = FileManager.default.fileExists(atPath: robotoPath)

@Suite struct ColorEmojiTests {
    private let wave: Unicode.Scalar = "\u{1F44B}"

    @Test(.enabled(if: emojiFontPath != nil))
    func emojiFaceHasAColorGlyphForWavingHand() throws {
        let face = try #require(FontFace(path: emojiFontPath ?? ""))
        #expect(face.hasColorGlyphs)
        #expect(face.hasGlyph(for: wave))
        // Extents in font units: roughly an em square, sitting on (a little below) the baseline.
        let e = try #require(face.glyphExtents(glyph: face.glyph(for: wave)))
        #expect(e.width > face.unitsPerEm * 0.6 && e.width < face.unitsPerEm * 1.6)
        #expect(e.height > face.unitsPerEm * 0.6 && e.height < face.unitsPerEm * 1.6)
        #expect(e.top > face.unitsPerEm * 0.5 && e.top < face.unitsPerEm * 1.2)
    }

    @Test(.enabled(if: hasRoboto))
    func outlineFontsHaveNoColorGlyphs() throws {
        let roboto = try #require(FontFace(path: robotoPath))
        #expect(!roboto.hasColorGlyphs)
        #expect(roboto.image(glyph: roboto.glyph(for: "H"), pixelSize: 40).color == nil)
    }

    @Test(.enabled(if: emojiFontPath != nil))
    func wavingHandRendersInColor() throws {
        let face = try #require(FontFace(path: emojiFontPath ?? ""))
        let image = face.image(glyph: face.glyph(for: wave), pixelSize: 40)
        let color = try #require(image.color)
        #expect(color.width == image.width && color.height == image.height)
        #expect((34...52).contains(image.width) && (34...52).contains(image.height))
        #expect(image.top > 28 && image.top < 46)
        // TEXTENGINE_DUMP=<dir> writes raw RGBA images of a few emoji there, to look at.
        if let dump = ProcessInfo.processInfo.environment["TEXTENGINE_DUMP"] {
            for scalar in ["\u{1F44B}", "\u{1F600}", "\u{1F525}", "\u{1F308}", "\u{1F680}", "\u{2764}"] as [Unicode.Scalar] {
                guard let c = face.image(glyph: face.glyph(for: scalar), pixelSize: 64).color else { continue }
                let name = String(scalar.value, radix: 16)
                FileManager.default.createFile(atPath: "\(dump)/\(name)-\(c.width)x\(c.height).rgba", contents: Data(c.pixels))
            }
        }
        // A good part of the box is opaque, and the hand is yellow: red and green well above blue.
        var opaque = 0, r = 0, g = 0, b = 0
        for i in stride(from: 0, to: color.pixels.count, by: 4) where color.pixels[i + 3] == 255 {
            opaque += 1
            r += Int(color.pixels[i]); g += Int(color.pixels[i + 1]); b += Int(color.pixels[i + 2])
        }
        #expect(opaque > image.width * image.height / 4)
        #expect(r > b * 3 / 2 && g > b * 3 / 2)
        #expect(image.coverage.count == image.width * image.height)
        // One image for every subpixel offset.
        let shifted = face.image(glyph: face.glyph(for: wave), pixelSize: 40, subpixel: 0.6)
        #expect(shifted.color?.pixels == color.pixels)
    }

    @Test(.enabled(if: emojiFontPath != nil && hasRoboto))
    func layoutFallsBackToTheEmojiFace() throws {
        let emojiPath = try #require(emojiFontPath)
        let fonts = FontCollection(sources: [FontSource(path: robotoPath, family: "Roboto"),
                                             FontSource(path: emojiPath, family: "Noto Color Emoji")])
        let roboto = try #require(fonts.face(family: "Roboto"))
        #expect(!roboto.hasGlyph(for: wave))
        let layout = TextLayout.make([TextSpan(text: "Hi \u{1F44B}", face: roboto, size: 20)], fonts: fonts)
        let runs = layout.lines.flatMap(\.runs)
        let emojiRun = try #require(runs.first { $0.face.path == emojiPath })
        #expect(emojiRun.glyphs.count == 1)
        #expect(emojiRun.glyphs.first.map { $0 != 0 } == true)
        // The emoji's advance (Noto's is about 1.2 em) runs from its pen position to the line's end.
        let pen = try #require(emojiRun.positions.first).x
        let plain = TextLayout.make([TextSpan(text: "Hi", face: roboto, size: 20)], fonts: fonts)
        #expect(pen > plain.size.x)
        let advance = layout.size.x - pen
        #expect(advance > 15 && advance < 30)
    }

    /// An emoji ZWJ sequence whose last part (U+2640 female sign) Roboto also has must stay in one run in
    /// the color font, and shape to a single glyph, not a person followed by a separate sign.
    @Test(.enabled(if: emojiFontPath != nil && hasRoboto))
    func zwjSequenceStaysInTheEmojiFace() throws {
        let emojiPath = try #require(emojiFontPath)
        let fonts = FontCollection(sources: [FontSource(path: robotoPath, family: "Roboto"),
                                             FontSource(path: emojiPath, family: "Noto Color Emoji")])
        let roboto = try #require(fonts.face(family: "Roboto"))
        for text in ["\u{1F64B}\u{1F3FD}\u{200D}\u{2640}\u{FE0F}", "\u{1F469}\u{200D}\u{1F4BB}", "\u{2640}\u{FE0F}", "1\u{FE0F}\u{20E3}"] {
            let layout = TextLayout.make([TextSpan(text: "a" + text, face: roboto, size: 20)], fonts: fonts)
            let runs = layout.lines.flatMap(\.runs)
            let emojiRuns = runs.filter { $0.face.path == emojiPath }
            #expect(emojiRuns.count == 1, "\(text.unicodeScalars.map { String($0.value, radix: 16) })")
            #expect(emojiRuns.first?.glyphs.count == 1, "\(text.unicodeScalars.map { String($0.value, radix: 16) })")
        }
        // Characters that can be emoji but default to text style (copyright sign, digits, number sign)
        // stay in Roboto without a variation selector 16.
        let plain = TextLayout.make([TextSpan(text: "a\u{00A9}1#", face: roboto, size: 20)], fonts: fonts)
        #expect(plain.lines.flatMap(\.runs).allSatisfy { $0.face.path == robotoPath })
    }

    /// FreeType reports no em size or line metrics for bitmap-only faces: they must come from the font's
    /// head and hhea tables, or CBDT emoji get huge images and integer-rounded advances.
    @Test(.enabled(if: cbdtFontPath != nil && hasRoboto))
    func bitmapEmojiFaceHasRealMetricsAndScaledImages() throws {
        let face = try #require(FontFace(path: cbdtFontPath ?? ""))
        #expect(face.unitsPerEm == 2048)
        #expect(face.ascender > 1000 && face.descender > 0)
        let e = try #require(face.glyphExtents(glyph: face.glyph(for: wave)))
        #expect(e.width > face.unitsPerEm * 0.6 && e.width < face.unitsPerEm * 1.6)
        // No PNG decoder off-device: a stub one checks the bytes and stands in for the image.
        nonisolated(unsafe) var signature: [UInt8] = []
        FontFace.pngDecoder = { bytes in
            signature = Array(bytes.prefix(8))
            var b = Bitmap(width: 136, height: 128)
            for i in stride(from: 0, to: b.pixels.count, by: 4) { b.pixels[i] = 255; b.pixels[i + 3] = 255 }
            return b
        }
        defer { FontFace.pngDecoder = nil }
        let image = face.image(glyph: face.glyph(for: wave), pixelSize: 40)
        #expect(signature == [137, 80, 78, 71, 13, 10, 26, 10])
        #expect(image.color != nil)
        #expect((34...60).contains(image.width) && (34...60).contains(image.height))
        let fonts = FontCollection(sources: [FontSource(path: robotoPath, family: "Roboto"),
                                             FontSource(path: cbdtFontPath ?? "", family: "Noto Color Emoji")])
        let roboto = try #require(fonts.face(family: "Roboto"))
        let layout = TextLayout.make([TextSpan(text: "\u{1F44B}", face: roboto, size: 20)], fonts: fonts)
        // Noto's advance is 2550/2048 em, not a whole em.
        #expect(abs(layout.size.x - 20 * 2550 / 2048) < 0.5)
    }

    @Test func resampleAveragesWhenShrinking() {
        var src = Bitmap(width: 4, height: 4)
        for y in 0..<4 {
            for x in 0..<4 where (x + y) % 2 == 0 {
                src.pixels.replaceSubrange((y * 4 + x) * 4..<(y * 4 + x) * 4 + 4, with: [255, 255, 255, 255])
            }
        }
        let out = FontFace.resample(src, width: 2, height: 2)
        #expect(out.width == 2 && out.height == 2)
        #expect(out.pixels.allSatisfy { (126...129).contains($0) })
    }

    @Test func gradientColorLineExtends() {
        let line = ColorGlyphPainter.ColorLine(offsets: [0, 1], colors: [(0, 0, 0, 1), (1, 1, 1, 1)], extend: HB_PAINT_EXTEND_PAD)
        #expect(line.color(at: -1).0 == 0 && line.color(at: 2).0 == 1 && abs(line.color(at: 0.25).0 - 0.25) < 1e-5)
        var repeating = line
        repeating.extend = HB_PAINT_EXTEND_REPEAT
        #expect(abs(repeating.color(at: 1.25).0 - 0.25) < 1e-5)
        var reflecting = line
        reflecting.extend = HB_PAINT_EXTEND_REFLECT
        #expect(abs(reflecting.color(at: 1.25).0 - 0.75) < 1e-5)
    }
}
