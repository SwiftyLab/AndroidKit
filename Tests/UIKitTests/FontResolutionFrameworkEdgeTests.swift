@testable import CoreText
import Foundation
import Rasterizer
import Testing
import TextEngine
@testable import UIKit
import UIKitPlatform

/// Simulates a typesetter that can measure text before a platform font factory is installed.
private final class MeasurementOnlyTextEngine: _CTTextEngine {
    func lines(of string: NSAttributedString, width: CGFloat) -> [_CTLineLayout] {
        let count = string.length
        return [_CTLineLayout(range: NSRange(location: 0, length: count), origin: .zero, width: CGFloat(count * 6),
                              ascent: 8, descent: 2, leading: 0, advance: 10,
                              carets: (0...count).map { ($0, CGFloat($0 * 6)) }, runs: [])]
    }
    func drawLine(_ string: NSAttributedString, range: NSRange, at origin: CGPoint, in ctx: CGContext) {}
    func attributes(font: Any?, fontSize: CGFloat, color: CGColor?) -> [NSAttributedString.Key: Any] { [:] }
    func drawText(_ string: NSAttributedString, in bounds: CGRect, style: _CTTextBoxStyle, in ctx: CGContext) {}
}

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct FontResolutionFrameworkEdgeTests {
        @Test func noInstalledFontsStillExposeMetricsAndSafeEmptyGlyphResults() {
            let saved = _CTFontSystem._collection
            _CTFontSystem._collection = FontCollection(sources: [])
            defer { _CTFontSystem._collection = saved }
            let font = CTFont(_spec: _CTFontSpec(family: "Offline Serif", size: 20, weight: 470))
            #expect(CTFontGetSize(font) == 20 && CTFontGetAscent(font) > 0)
            #expect(CTFontGetGlyphCount(font) == 0 && CTFontGetUnitsPerEm(font) == 1000)
            #expect(CTFontGetSlantAngle(font) == 0)
            #expect(CTFontGetGlyphWithName(font, "a") == 0)
            #expect(CTFontGetLigatureCaretPositions(font, 1, nil, 0) == 0)
            #expect(!CTFontHasTable(font, CTFontTableTag(kCTFontTableHead)))
            #expect(CTFontCopyVariation(font) == nil)
            #expect(CTFontCopySupportedLanguages(font).isEmpty)
            let text: [UInt16] = [65, 0xD83D, 0xDE00, 0xD800]
            var glyphs = [CGGlyph](repeating: 99, count: text.count)
            let mapped = CTFontGetGlyphsForCharacters(font, text, &glyphs, text.count)
            #expect(!mapped && glyphs == [0, 0, 0, 0])
            #expect(font._ctSpec.styleName == "Regular")
            #expect(CTFontGetUIFontType(font) == .none)
            let unknown = CTFont(CTFontUIFontType.none, size: 0)
            #expect(CTFontGetSize(unknown) == 12 && CTFontGetUIFontType(unknown) == .system)
            #expect(_CTFontSystem.monospacedFamily == _CTFontSystem.systemFamily)
            #expect(_CTFontSystem.serifFamily == _CTFontSystem.systemFamily)
        }

        @Test func layoutOnlyEngineKeepsCoreTextFontAndUnstyledRunsUseMeasurementFallbacks() {
            let saved = _CTTextEngines.current
            _CTTextEngines.current = MeasurementOnlyTextEngine()
            defer { _CTTextEngines.current = saved }
            let font = CTFontCreateWithName(".SFUI", 15, nil)
            #expect(type(of: font) == CTFont.self)
            #expect(CTFontGetSize(font) == 15)
            let text = NSAttributedString(string: "Ticket")
            let line = CTLineCreateWithAttributedString(text)
            #expect(CTLineGetTypographicBounds(line, nil, nil, nil) == 36)
            #expect(CTLineGetOffsetForStringIndex(line, 3, nil) == 18)
            _CTTextEngines.current = nil
            let typesetter = CTTypesetterCreateWithAttributedString(text)
            let fallback = CTTypesetterCreateLine(typesetter, CFRange(location: 1, length: 4))
            #expect(CTLineGetStringRange(fallback).location == 1)
            #expect(CTLineGetStringRange(fallback).length == 4)
            #expect(CTLineGetTypographicBounds(fallback, nil, nil, nil) == 0)
            #expect(CTTypesetterSuggestLineBreak(typesetter, 1, 10) == 5)
        }

        @Test func installedFontLocaleTagsAndNamedStyleQueriesAreResolvedFromTheSameSource() throws {
            useTestFonts()
            var source = try #require(_Fonts.collection.sources.first)
            source.locales = "pt-BR,ja,zh-Hans"
            source.family = "Reading Sans"
            source.weight = 400
            source.italic = false
            let saved = _CTFontSystem._collection
            _CTFontSystem._collection = FontCollection(sources: [source], defaultFamily: source.family)
            defer { _CTFontSystem._collection = saved }
            let face = CTFont(_spec: _CTFontSpec(family: source.family, size: 18))
            #expect(CTFontGetGlyphCount(face) > 0)
            #expect(CTFontCopySupportedLanguages(face) as? [String] == ["pt", "ja", "zh"])
            let regular = CTFontDescriptorCreateWithAttributes([kCTFontNameAttribute as String: "Reading Sans"])
            let bold = CTFontDescriptorCreateWithAttributes([
                kCTFontNameAttribute as String: "Reading Sans",
                kCTFontTraitsAttribute as String: [kCTFontSymbolicTrait as String: CTFontSymbolicTraits.traitBold.rawValue],
            ])
            let matches = CTFontDescriptorCreateMatchingFontDescriptors(regular, nil) as? [CTFontDescriptor] ?? []
            #expect(matches.count == 1)
            let missing = CTFontDescriptorCreateMatchingFontDescriptors(bold, nil) as? [CTFontDescriptor] ?? []
            #expect(missing.isEmpty)
        }

        @Test func registeredFontURLUsesTheRegisteredFaceUntilUnregistration() throws {
            useTestFonts()
            let source = try #require(_Fonts.collection.sources.first)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".ttf")
            try FileManager.default.copyItem(at: URL(fileURLWithPath: source.path), to: url)
            defer { try? FileManager.default.removeItem(at: url) }
            let saved = _CTFontSystem._collection
            defer { _CTFontSystem._collection = saved }
            let byURL = CTFontDescriptorCreateWithAttributes([kCTFontURLAttribute as String: url])
            let local = CTFontCreateWithFontDescriptor(byURL, 13, nil)
            let expected = CTFontCopyPostScriptName(local)
            try #require(CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil))
            defer { _ = CTFontManagerUnregisterFontsForURL(url as CFURL, .process, nil) }
            let named = CTFontDescriptorCreateCopyWithAttributes(byURL, [kCTFontNameAttribute as String: expected])
            let registered = CTFontCreateWithFontDescriptor(named, 16, nil)
            #expect(CTFontCopyPostScriptName(registered) == expected)
            #expect(CTFontGetSize(registered) == 16)
            #expect(CTFontGetGlyphCount(registered) == CTFontGetGlyphCount(local))
        }

        @Test func collectionInstallsAnImageDecoderThatRejectsTruncatedEmojiImages() throws {
            let savedCollection = _CTFontSystem._collection
            let savedDecoder = FontFace.pngDecoder
            defer {
                FontFace.pngDecoder = savedDecoder
                _CTFontSystem._collection = savedCollection
            }
            FontFace.pngDecoder = nil
            _CTFontSystem._collection = nil
            _ = _CTFontSystem.collection
            let decoder = try #require(FontFace.pngDecoder)
            #expect(decoder([0x89, 0x50, 0x4e, 0x47]) == nil)
        }
    }
}
