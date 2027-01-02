import CoreText
import Foundation
import Testing
import UIKit

// The host runner can install the same variable font with make test-fonts.
#if os(Android)
private let tableFixture = "/system/fonts/Roboto-Regular.ttf"
#else
private let tableFixture = "build/fonts/Roboto-Regular.ttf"
#endif

extension SharedStateTests {
    @MainActor @Suite struct CoreTextTableInteractionTests {
        private struct Typeface {
            var data: Data
            let records: [String: Int]

            init() throws {
                let bytes = try Data(contentsOf: URL(fileURLWithPath: tableFixture))
                try #require(bytes.count >= 12)
                let count = Int(bytes[4]) * 256 + Int(bytes[5])
                try #require(bytes.count >= 12 + 16 * count)
                var directory = [String: Int]()
                for index in 0..<count {
                    let entry = 12 + 16 * index
                    directory[String(decoding: bytes[entry..<(entry + 4)], as: UTF8.self)] = entry
                }
                data = bytes
                records = directory
            }

            func font() throws -> CTFont {
                let descriptor = try #require(CTFontManagerCreateFontDescriptorFromData(data as NSData))
                return CTFontCreateWithFontDescriptor(descriptor, 20, nil)
            }

            // Change only the final byte so the table directory stays sorted.
            mutating func hide(_ table: String) throws {
                let entry = try #require(records[table])
                data[entry + 3] = 0x58 // X
            }
        }

        @Test(.enabled(if: FileManager.default.fileExists(atPath: tableFixture)))
        func positioningWithoutSubstitutionStillIdentifiesAnOpenTypeFace() throws {
            useTestFonts()
            var source = try Typeface()
            try source.hide("GSUB")
            let positioned = try source.font()
            try source.hide("GPOS")
            let plain = try source.font()
            let format = kCTFontFormatAttribute
            #expect((CTFontCopyAttribute(positioned, format) as? NSNumber)?.uint32Value == CTFontFormat.openTypeTrueType.rawValue)
            #expect((CTFontCopyAttribute(plain, format) as? NSNumber)?.uint32Value == CTFontFormat.trueType.rawValue)
            #expect(CTFontCopyTable(positioned, CTFontTableTag(kCTFontTableGSUB), []) == nil)
            #expect(CTFontCopyTable(positioned, CTFontTableTag(kCTFontTableGPOS), []) != nil)
            #expect(CTFontCopyTable(plain, CTFontTableTag(kCTFontTableGPOS), []) == nil)
            #expect(CTFontGetGlyphCount(positioned) == CTFontGetGlyphCount(plain))
            let characters = Array("Stop".utf16)
            var glyphs = [CGGlyph](repeating: 0, count: characters.count)
            let mapped = CTFontGetGlyphsForCharacters(plain, characters, &glyphs, characters.count)
            #expect(mapped)
            let advance = CTFontGetAdvancesForGlyphs(plain, .horizontal, glyphs, nil, glyphs.count)
            #expect(advance > 0)
        }

        @Test(.enabled(if: FileManager.default.fileExists(atPath: tableFixture)))
        func aPrivateVariationAxisUsesItsFourCharacterNameAndPreservesTheDesignRange() throws {
            useTestFonts()
            var source = try Typeface()
            let original = try source.font()
            // Older system images ship static Roboto with no variation axes.
            guard let entry = source.records["fvar"] else { return }
            let table = source.data[(entry + 8)..<(entry + 12)].reduce(0) { $0 * 256 + Int($1) }
            try #require(table + 16 <= source.data.count)
            let first = table + Int(source.data[table + 4]) * 256 + Int(source.data[table + 5])
            try #require(first + 20 <= source.data.count)
            source.data.replaceSubrange(first..<(first + 4), with: "TEST".utf8)
            let renamed = try source.font()
            let axes = try #require(CTFontCopyVariationAxes(renamed) as? [[String: Any]])
            let before = try #require(CTFontCopyVariationAxes(original) as? [[String: Any]])
            let axis = try #require(axes.first)
            let standard = try #require(before.first)
            #expect(axes.count == before.count)
            #expect(axis[kCTFontVariationAxisNameKey as String] as? String == "TEST")
            #expect((axis[kCTFontVariationAxisIdentifierKey as String] as? NSNumber)?.uint32Value == 0x54455354)
            #expect(standard[kCTFontVariationAxisNameKey as String] as? String != "TEST")
            for key in [kCTFontVariationAxisMinimumValueKey, kCTFontVariationAxisDefaultValueKey, kCTFontVariationAxisMaximumValueKey] {
                let expected = try #require(standard[key as String] as? NSNumber)
                #expect(axis[key as String] as? NSNumber == expected)
            }
        }
    }
}
