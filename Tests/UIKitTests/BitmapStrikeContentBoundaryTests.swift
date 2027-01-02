@testable import CoreText
import Foundation
import Testing
import TextEngine
import UIKit

extension SharedStateTests {
    @MainActor @Suite struct BitmapStrikeContentBoundaryTests {
        // A self-contained bitmap-only font. The sole mapped character is the sun, with a
        // 16 ppem PNG strike and independent French and Japanese metadata records.
        private func strikeFont() -> Data {
            func words(_ values: Int...) -> [UInt8] {
                values.flatMap { [UInt8(truncatingIfNeeded: $0 >> 8), UInt8(truncatingIfNeeded: $0)] }
            }
            func long(_ value: Int) -> [UInt8] { words(value >> 16, value) }
            func padding(_ count: Int) -> [UInt8] { [UInt8](repeating: 0, count: count) }

            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 16), format: format)
            let png = renderer.pngData { context in
                context.cgContext.setFillColor(UIColor.orange.cgColor)
                context.cgContext.fillEllipse(in: CGRect(x: 1, y: 1, width: 14, height: 14))
            }

            var sbix = words(1, 1) + long(1) + long(12) // One strike at offset 12.
            sbix += words(16, 72)
            sbix += long(16) + long(16) + long(24 + png.count) // No image for .notdef.
            sbix += words(0, 0) + Array("png ".utf8)
            sbix += png

            let records = [(0x0409, 1, "Solar"), (0x0409, 2, "Regular"), (0x0409, 4, "Solar Regular"),
                           (0x0409, 6, "Solar-Regular"), (0x040C, 0, "Soleil"), (0x0411, 7, "Hikari")]
            var name = words(0, records.count, 6 + records.count * 12)
            var strings = [UInt8]()
            for (language, id, text) in records {
                name += words(3, 1, language, id, text.utf16.count * 2, strings.count)
                for unit in text.utf16 { strings += words(Int(unit)) }
            }
            name += strings

            var cmap = words(0, 1, 3, 1) + long(12)
            cmap += words(4, 32, 0, 4, 4, 1, 0, 0x2600, 0xFFFF, 0, 0x2600, 0xFFFF, 1 - 0x2600, 1, 0, 0)
            var head = long(0x10000) + long(0x10000) + long(0) + long(0x5F0F3CF5)
            head += words(3, 1000) + padding(16)
            head += words(0, 0, 1000, 1000, 0, 8, 2, 0, 0)
            var hhea = long(0x10000) + words(800, -200, 0, 1000, 0, 0, 1000, 1, 0, 0)
            hhea += padding(8) + words(0, 2)
            // USE_TYPO_METRICS with zero typographic ascent and nonzero Windows ascent.
            var metrics = words(4, 1000, 400, 5) + padding(54)
            metrics += words(0xC0, 0x2600, 0x2600, 0, -220, 60, 800, 200) + padding(18)

            let tables: [(String, [UInt8])] = [
                ("OS/2", metrics), ("cmap", cmap), ("head", head), ("hhea", hhea),
                ("hmtx", words(1000, 0, 1000, 0)), ("maxp", long(0x10000) + words(2) + padding(26)),
                ("name", name), ("post", long(0x30000) + padding(28)), ("sbix", sbix)
            ]
            var directory = long(0x10000) + words(tables.count, 128, 3, tables.count * 16 - 128)
            var body = [UInt8]()
            for (tag, bytes) in tables {
                directory += tag.utf8
                directory += long(0) + long(12 + 16 * tables.count + body.count) + long(bytes.count)
                body += bytes
                while body.count % 4 != 0 { body.append(0) }
            }
            return Data(directory + body)
        }

        @Test func localizedNamesAndBitmapFormatSurviveDescriptorCreation() throws {
            let descriptor = try #require(CTFontManagerCreateFontDescriptorFromData(strikeFont() as NSData))
            let font = CTFont(_spec: descriptor._ctResolvedSpec(size: 16, matrix: nil))
            #expect(CTFontGetGlyphCount(font) == 2)
            let format = CTFontCopyAttribute(font, kCTFontFormatAttribute) as? NSNumber
            #expect(format?.uint32Value == CTFontFormat.bitmap.rawValue)
            for (key, label, prefix) in [(kCTFontCopyrightNameKey, "Soleil", "fr"),
                                         (kCTFontTrademarkNameKey, "Hikari", "ja")] {
                var language: Unmanaged<NSString>?
                let name = CTFontCopyLocalizedName(font, key, &language)
                let actual = try #require(language?.takeRetainedValue())
                #expect(name == label)
                #expect((actual as String).hasPrefix(prefix))
            }
        }

        @Test func aColorStrikeKeepsThePresentationSelectorWithItsBase() throws {
            let face = try #require(FontFace(data: Array(strikeFont())))
            #expect(face.hasColorGlyphs && face.glyph(for: "\u{2600}") == 1)
            #expect(face.ascender == 0 && face.descender == 220 && face.lineGap == 60)
            let span = TextSpan(text: "\u{2600}\u{FE0F}", face: face, size: 16)
            let paragraph = ShapedParagraph(spans: [span], fonts: FontCollection(sources: []))
            #expect(paragraph.clusterStarts == [true, false])
            #expect(paragraph.runs.count == 1 && paragraph.runs.first?.face === face)
            #expect(paragraph.runs.first?.glyphs.first?.glyph == 1)
            let strike = try #require(face.tableData(FontVariation("sbix", 0).tag))
            #expect(Array(strike.dropFirst(36).prefix(8)) == [137, 80, 78, 71, 13, 10, 26, 10])
            let bounds = try #require(face.glyphExtents(glyph: 1))
            #expect(bounds.width == 1000 && bounds.height == 1000)
        }

        @Test func cachedFaceStillShapesWhenTheInstalledFileIsRemovedBeforeVariantLookup() throws {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".ttf")
            try strikeFont().write(to: file)
            defer { try? FileManager.default.removeItem(at: file) }
            let regular = FontSource(path: file.path, family: "Solar")
            let bold = FontSource(path: file.path, family: "Solar", weight: 700)
            let fonts = FontCollection(sources: [regular, bold], defaultFamily: "Solar")
            let cached = try #require(fonts.open(regular))
            try FileManager.default.removeItem(at: file)
            #expect(fonts.fallback(for: "\u{2600}", weight: 700) === cached)
            #expect(fonts.open(bold) == nil)
            let previous = _CTFontSystem._collection
            _CTFontSystem._collection = fonts
            defer { _CTFontSystem._collection = previous }
            var spec = _CTFontSpec(family: "Solar", size: 16)
            spec.variations[FontVariation("wght", 625).tag] = 625
            let font = CTFont(_spec: spec)
            #expect(font._ctFace === cached)
            #expect(CTFontCopyPostScriptName(font) == "Solar-Regular")
            let paragraph = ShapedParagraph(spans: [TextSpan(text: "\u{2600}", face: cached, size: 16)], fonts: fonts)
            #expect(paragraph.runs.first?.glyphs.first?.glyph == 1)
        }
    }
}
