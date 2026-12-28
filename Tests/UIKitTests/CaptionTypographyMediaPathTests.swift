@testable import CoreText
import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @Suite(.serialized) @MainActor struct CaptionTypographyMediaPathTests {
        init() { useTestFonts() }

        @Test func truncatingLongCaptionsKeepsCompleteClustersAroundTheToken() throws {
            let font = UIFont.systemFont(ofSize: 16)
            func line(_ text: String) -> CTLine {
                CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
            }
            let original = "Cafe\u{301} by the river on a bright morning"
            let caption = line(original)
            let token = line("…")
            let width = CTLineGetTypographicBounds(caption, nil, nil, nil) * 0.52
            let start = try #require(CTLineCreateTruncatedLine(caption, width, .start, token))
            let middle = try #require(CTLineCreateTruncatedLine(caption, width, .middle, token))
            let suffix = start.string.string
            #expect(suffix.hasPrefix("…") && suffix.hasSuffix("morning"))
            #expect(original.hasSuffix(String(suffix.dropFirst())))
            let parts = middle.string.string.components(separatedBy: "…")
            try #require(parts.count == 2)
            #expect(!parts[0].isEmpty && !parts[1].isEmpty)
            #expect(original.hasPrefix(parts[0]) && original.hasSuffix(parts[1]))
            #expect(parts.joined().count < original.count)
            #expect(caption.string.string == original)
        }

        @Test func justificationAddsToExistingKerningWithoutChangingTheSource() throws {
            let text = NSAttributedString(string: "A B C", attributes: [.font: UIFont.systemFont(ofSize: 16),
                                                                         .kern: NSNumber(value: 2)])
            let line = CTLineCreateWithAttributedString(text)
            let width = CTLineGetTypographicBounds(line, nil, nil, nil)
            let justified = try #require(CTLineCreateJustifiedLine(line, 0.5, width + 40))
            for index in [1, 3] {
                let value = try #require(justified.string.attribute(.kern, at: index, effectiveRange: nil) as? NSNumber)
                #expect(abs(value.doubleValue - 12) < 0.01)
                #expect((text.attribute(.kern, at: index, effectiveRange: nil) as? NSNumber)?.intValue == 2)
            }
            let unchanged = try #require(CTLineCreateJustifiedLine(line, 0, width + 40))
            #expect(unchanged.string.isEqual(to: text))
        }

        @Test func captionCanDiscoverItsTextEngineAndJoinMultipleParagraphs() throws {
            let font = UIFont.systemFont(ofSize: 17)
            let text = NSAttributedString(string: "First\nSecond", attributes: [.font: font])
            let saved = _CTTextEngines.current
            _CTTextEngines.current = nil
            defer { _CTTextEngines.current = saved }
            let caption = CTLineCreateWithAttributedString(text)
            #expect(_CTTextEngines.current != nil)
            #expect(CTLineGetStringRange(caption).length == text.length)
            try #require(caption.layout.runs.count >= 2)
            let first = try #require(caption.layout.runs.first)
            let last = try #require(caption.layout.runs.last)
            #expect(last.x > first.x)
            #expect(CTLineGetOffsetForStringIndex(caption, 6, nil) > 0)
            let end = CTLineGetOffsetForStringIndex(caption, text.length, nil)
            #expect(CTLineGetOffsetForStringIndex(caption, text.length + 4, nil) == end)
        }

        @Test func selectingBoldAndItalicUsesInstalledFamilyAndWeight() throws {
            let sources = _Fonts.collection.sources
            let family = try #require(sources.first(where: { $0.family == "Roboto" })?.family ?? sources.first?.family)
            let installed = sources.filter { $0.family == family }
            for trait in [CTFontSymbolicTraits.traitBold, .traitItalic] {
                let filter = CTFontDescriptorCreateWithAttributes([
                    kCTFontFamilyNameAttribute as String: family,
                    kCTFontTraitsAttribute as String: [kCTFontSymbolicTrait as String: trait.rawValue],
                ])
                let matching = CTFontDescriptorCreateMatchingFontDescriptors(filter, nil) as? [CTFontDescriptor] ?? []
                let expected = installed.filter { trait == .traitBold ? $0.weight >= 600 : $0.italic }
                #expect(matching.isEmpty == expected.isEmpty)
                for descriptor in matching {
                    #expect(CTFontDescriptorCopyAttribute(descriptor, kCTFontFamilyNameAttribute) as? String == family)
                }
            }
            let regular = CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute as String: family])
            let font = CTFontCreateWithFontDescriptor(regular, 17, nil)
            let slanted = CTFontCreateCopyWithSymbolicTraits(font, 18, nil, .traitItalic, .traitItalic)
            if installed.contains(where: { $0.italic }) { #expect(slanted != nil) }
            if let slanted {
                #expect(CTFontGetSize(slanted) == 18)
                #expect(CTFontGetSymbolicTraits(slanted).contains(.traitItalic))
            }
            let named = CTFontCopyFontDescriptor(font)
            #expect(CTFontDescriptorCopyAttribute(named, kCTFontDisplayNameAttribute) as? String == CTFontCopyDisplayName(font))
            let path = try #require(CTFontCopyAttribute(font, kCTFontURLAttribute) as? URL)
            #expect(FileManager.default.fileExists(atPath: path.path))
        }

        @Test func textualAxisTagsAndNumericTagsSurviveDescriptorReplacement() throws {
            let source = try #require(_Fonts.collection.sources.first)
            let key = kCTFontVariationAttribute as String
            let weight: UInt32 = 0x77676874
            let width: UInt32 = 0x77647468
            let base = CTFontDescriptorCreateWithAttributes([
                kCTFontFamilyNameAttribute as String: source.family, kCTFontSizeAttribute as String: 12,
            ])
            let axes: [AnyHashable: Any] = ["wght": 580.0, NSNumber(value: width): 93.0]
            let changed = CTFontDescriptorCreateCopyWithAttributes(base, [key: axes, kCTFontSizeAttribute as String: 24])
            let face = CTFontCreateWithFontDescriptor(changed, 0, nil)
            #expect(CTFontGetSize(face) == 24)
            let descriptor = CTFontCopyFontDescriptor(face)
            let values = try #require(CTFontDescriptorCopyAttribute(descriptor, kCTFontVariationAttribute) as? [AnyHashable: Any])
            #expect((values[NSNumber(value: weight)] as? NSNumber)?.intValue == 580)
            #expect((values[NSNumber(value: width)] as? NSNumber)?.intValue == 93)
            #expect(CTFontGetGlyphCount(face) > 0)
            #expect(CTFontGetSize(CTFontCreateWithFontDescriptor(base, 0, nil)) == 12)
        }

        @Test func fontDataDescriptorsRoundTripNamesAndFileLookups() throws {
            let source = try #require(_Fonts.collection.sources.first)
            let file = URL(fileURLWithPath: source.path)
            let data = try Data(contentsOf: file)
            let memory = try #require(CTFontManagerCreateFontDescriptorsFromData(data as CFData) as? [CTFontDescriptor])
            let onDisk = try #require(CTFontManagerCreateFontDescriptorsFromURL(file as CFURL) as? [CTFontDescriptor])
            func names(_ entries: [CTFontDescriptor]) -> [String] {
                entries.compactMap { CTFontDescriptorCopyAttribute($0, kCTFontNameAttribute) as? String }
            }
            #expect(!memory.isEmpty && names(memory) == names(onDisk))
            let descriptor = try #require(memory.first)
            let font = CTFontCreateWithFontDescriptor(descriptor, 20, nil)
            #expect(CTFontCopyPostScriptName(font) == names(memory).first)
            var language: Unmanaged<NSString>?
            let localized = CTFontCopyLocalizedName(font, kCTFontFamilyNameKey, &language)
            let actual = language?.takeRetainedValue()
            #expect(localized?.isEmpty == false)
            if let actual { #expect(actual.length > 0) }
            #expect(CTFontGetGlyphCount(font) > 0)
        }
    }
}
