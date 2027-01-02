@testable import CoreText
import Foundation
@testable import QuartzCore
import Testing
import TextEngine
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct FontCatalogRenderingPathTests {
        @Test func aCustomWeightAndLanguageMetadataStayConsistentAcrossTheFontAPIs() throws {
            useTestFonts()
            var custom = try #require(_Fonts.collection.sources.first)
            custom.family = "Harbor Sans"
            custom.weight = 475
            custom.italic = false
            custom.locales = "de-DE,-,fr"
            let original = _CTFontSystem._collection
            _CTFontSystem._collection = FontCollection(sources: [custom], defaultFamily: custom.family)
            defer { _CTFontSystem._collection = original }
            #expect(UIFont.fontNames(forFamilyName: custom.family) == ["Harbor Sans-Regular"])
            let font = UIFont(_family: custom.family, size: 24, weight: 475, italic: false, isSystem: false)
            #expect(font.fontName == "Harbor Sans-Regular")
            let descriptors = font.fontDescriptor.matchingFontDescriptors(withMandatoryKeys: [.family])
            #expect(descriptors.count == 1)
            #expect(descriptors.first?.object(forKey: .face) as? String == "Regular")
            #expect(CTFontCopySupportedLanguages(font) as? [String] == ["de", "-", "fr"])
            #expect(CTFontGetGlyphCount(font) > 0)
            let copy = font.withSize(18)
            #expect(copy.familyName == font.familyName && CTFontGetSize(copy) == 18)
            let core = CTFont(_spec: _CTFontSpec(family: custom.family, size: 17, weight: 475))
            #expect((CTFontCopyFullName(core) as String).contains(custom.family))
            let resolved = try #require(core._ctFace)
            let hasSlant = resolved.axis("ital") != nil || resolved.axis("slnt") != nil
            let italic = CTFontCreateCopyWithSymbolicTraits(core, 17, nil, .traitItalic, .traitItalic)
            #expect((italic != nil) == hasSlant)
        }

        @Test func aFontWithoutAProviderCanStillApplyRequestedTraitsAndPointSize() throws {
            let saved = _CTFontSystem._collection
            _CTFontSystem._collection = FontCollection(sources: [])
            defer { _CTFontSystem._collection = saved }
            let plain = CTFont(_spec: _CTFontSpec(family: "Harbor Mono", size: 13))
            let strong = try #require(CTFontCreateCopyWithSymbolicTraits(plain, 18, nil, .traitBold, .traitBold))
            #expect(CTFontGetSize(strong) == 18 && CTFontGetSize(plain) == 13)
            #expect(CTFontGetSymbolicTraits(strong).contains(.traitBold))
            #expect(!CTFontGetSymbolicTraits(plain).contains(.traitBold))
            #expect(CTFontGetGlyphCount(strong) == 0)
        }

        @Test func aFontArchiveWithAnEmptyFamilyPreservesItsExplicitPointSize() throws {
            useTestFonts()
            let archive = NSKeyedArchiver(requiringSecureCoding: false)
            archive.encode("" as NSString, forKey: "UIFontName")
            archive.encode(22.0, forKey: "UIFontPointSize")
            archive.finishEncoding()
            let decoder = try NSKeyedUnarchiver(forReadingFrom: archive.encodedData)
            defer { decoder.finishDecoding() }
            let restored = try #require(UIFont(coder: decoder))
            #expect(restored.pointSize == 22)
            let descriptor = UIFontDescriptor(fontAttributes: [.name: "", .size: 22])
            let changed = descriptor.withFace("Italic")
            #expect(changed.object(forKey: .family) as? String == "")
            #expect(changed.object(forKey: .face) as? String == "Italic")
            let font = UIFont(descriptor: descriptor, size: 18)
            #expect(font.pointSize == 18 && restored.pointSize == 22)
        }

        @Test func attributedTextInstallsItsOwnDrawingEngineWhenNoLayerFontIsSet() {
            useTestFonts()
            let layer = CATextLayer()
            layer.bounds = CGRect(x: 0, y: 0, width: 210, height: 60)
            layer.font = nil
            layer.string = NSAttributedString(string: "Next train", attributes: [
                .font: UIFont.systemFont(ofSize: 18), .foregroundColor: UIColor.red,
                .strikethroughStyle: NSUnderlineStyle.single.rawValue
            ])
            let renderer = UIGraphicsImageRenderer(size: layer.bounds.size)
            let before = _CTTextEngines.current
            defer { _CTTextEngines.current = before }
            let image = renderer.image { context in
                _CTTextEngines.current = nil
                layer.draw(in: context.cgContext)
            }
            #expect(_CTTextEngines.current != nil)
            let clear = renderer.image { _ in }
            #expect(image.pngData() != clear.pngData())
        }

        @Test func anInsetLineTruncatedBeforeItsFirstCaretKeepsOnlyTheReplacementToken() throws {
            useTestFonts()
            let text = NSAttributedString(string: "Late", attributes: [.font: UIFont.systemFont(ofSize: 16)])
            let line = CTLine(string: text, layout: _CTLineLayout(
                range: NSRange(location: 0, length: 4), origin: .zero, width: 50, ascent: 12,
                descent: 4, leading: 0, advance: 16, carets: (0...4).map { ($0, CGFloat(10 + $0 * 10)) }, runs: []))
            let token = CTLineCreateWithAttributedString(NSAttributedString(string: "…", attributes: [.font: UIFont.systemFont(ofSize: 10)]))
            let width = CTLineGetTypographicBounds(token, nil, nil, nil) + 2
            for mode in [CTLineTruncationType.end, .middle] {
                let clipped = try #require(CTLineCreateTruncatedLine(line, width, mode, token))
                #expect(clipped.string.string == "…")
            }
        }
    }
}
