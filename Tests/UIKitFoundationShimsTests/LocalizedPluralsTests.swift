import Foundation
import Testing
@testable import UIKitFoundationShims

/// A bundle laid out as BundlePacker packs one: each `.stringsdict` entry's "other" form in the `.strings` table, and
/// its rules in `<Table>.androidkit-plurals` beside it.
private struct PackedBundle {
    let bundle: Bundle
    let folder: String

    init(language: String = "en", strings: [String: String], plurals: [String: [String: Any]]) throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("plurals-\(UUID().uuidString).bundle").path
        let lproj = folder + "/\(language).lproj"
        try FileManager.default.createDirectory(atPath: lproj, withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleIdentifier": "com.example.plurals", "CFBundleDevelopmentRegion": language]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: URL(fileURLWithPath: folder + "/Info.plist"))
        try PropertyListSerialization.data(fromPropertyList: strings, format: .xml, options: 0)
            .write(to: URL(fileURLWithPath: lproj + "/Localizable.strings"))
        try PropertyListSerialization.data(fromPropertyList: plurals, format: .xml, options: 0)
            .write(to: URL(fileURLWithPath: lproj + "/Localizable.\(_LocalizedPlurals.fileExtension)"))
        bundle = try #require(Bundle(path: folder))
    }

    func remove() { try? FileManager.default.removeItem(atPath: folder) }
}

private func rule(_ forms: [String: String], format: String = "%#@count@", value: String = "d") -> [String: Any] {
    var variable: [String: Any] = ["NSStringFormatSpecTypeKey": "NSStringPluralRuleType", "NSStringFormatValueTypeKey": value]
    for (key, form) in forms { variable[key] = form }
    return ["NSStringLocalizedFormatKey": format, "count": variable]
}

@Suite(.serialized) struct LocalizedPluralsTests {
    @Test func localizedStringWithFormatPicksTheEnglishForm() throws {
        let photos = rule(["one": "%d photo", "other": "%d photos"])
        let packed = try PackedBundle(strings: ["%d photos": "%d photos"], plurals: ["%d photos": photos])
        defer { packed.remove(); _LocalizedPlurals._mainBundle = nil; _LocalizedPlurals._reset() }
        _LocalizedPlurals._mainBundle = packed.bundle
        _LocalizedPlurals._reset()
        let format = packed.bundle.localizedString(forKey: "%d photos", value: nil, table: nil)
        #expect(format == "%d photos")
        // What iOS gives for String.localizedStringWithFormat(NSLocalizedString("%d photos", comment: ""), n).
        #expect(String.localizedStringWithFormat(format, 1) == "1 photo")
        #expect(String.localizedStringWithFormat(format, 2) == "2 photos")
        #expect(String.localizedStringWithFormat(format, 0) == "0 photos")
        let count = 1
        #expect(String.localizedStringWithFormat(format, count) == "1 photo")
        let small: Int32 = 1
        #expect(String.localizedStringWithFormat(format, small) == "1 photo")
        #expect(String(format: format, 1) == "1 photo")
        #expect(String(format: format, locale: Locale(identifier: "en_US"), 21) == "21 photos")
        let english = Locale(identifier: "en_US")
        #expect(String(format: format, locale: english, small) == "1 photo")
        #expect(String(format: "%@ and %@", "ink", "paper") == "ink and paper")
        let countAndItem: (String, Int, String) -> String = String.init(format:_:_:)
        #expect(countAndItem("%d %@", 3, "pens") == "3 pens")
        #expect(String(format: "%@: %.1f", locale: english, "length", 2.5) == "length: 2.5")
        // Formats without rules format as Foundation does.
        #expect(String.localizedStringWithFormat("%d items", 1) == "1 items")
        #expect(String(format: "%.2f", 1.5) == "1.50")
        #expect(String(format: "%@ and %d", "x", 3) == "x and 3")
    }

    @Test func zeroAndFormsWithoutTheNumber() throws {
        let photos = rule(["zero": "No photos", "one": "A photo", "other": "%d photos"])
        let packed = try PackedBundle(strings: ["photos": "%d photos"], plurals: ["%d photos": photos])
        defer { packed.remove() }
        func text(_ n: Int) -> String? { _LocalizedPlurals.format("%d photos", locale: nil, arguments: [n], bundle: packed.bundle) }
        #expect(text(0) == "No photos")
        #expect(text(1) == "A photo")
        #expect(text(7) == "7 photos")
        #expect(_LocalizedPlurals.format("%d other", locale: nil, arguments: [1], bundle: packed.bundle) == nil)
    }

    @Test func variablesTakeTheirArgumentsInOrderOrByPosition() throws {
        let entry: [String: Any] = [
            "NSStringLocalizedFormatKey": "%@ took %#@photos@ in %#@days@",
            "photos": ["NSStringFormatSpecTypeKey": "NSStringPluralRuleType", "NSStringFormatValueTypeKey": "d",
                       "one": "a photo", "other": "%d photos"],
            "days": ["NSStringFormatSpecTypeKey": "NSStringPluralRuleType", "NSStringFormatValueTypeKey": "ld",
                     "one": "%ld day", "other": "%ld days"],
        ]
        let reordered: [String: Any] = [
            "NSStringLocalizedFormatKey": "%2$#@days@: %1$#@photos@",
            "photos": ["one": "%d photo", "other": "%d photos"],
            "days": ["one": "%d day", "other": "%d days"],
        ]
        let packed = try PackedBundle(strings: [:], plurals: ["%@ took %d photos in %ld days": entry,
                                                              "%2$d days: %1$d photos": reordered])
        defer { packed.remove() }
        func text(_ format: String, _ arguments: [any CVarArg]) -> String? {
            _LocalizedPlurals.format(format, locale: nil, arguments: arguments, bundle: packed.bundle)
        }
        #expect(text("%@ took %d photos in %ld days", ["Sam", 1, 1]) == "Sam took a photo in 1 day")
        #expect(text("%@ took %d photos in %ld days", ["Sam", 3, 1]) == "Sam took 3 photos in 1 day")
        #expect(text("%@ took %d photos in %ld days", ["Sam", 1, 4]) == "Sam took a photo in 4 days")
        #expect(text("%2$d days: %1$d photos", [1, 2]) == "2 days: 1 photo")
        // SwiftUI's Text keeps its values as text.
        let resolved = _LocalizedPlurals.resolvedFormat("%2$d days: %1$d photos", bundle: packed.bundle) { ["5", "1"][$0] }
        #expect(resolved == "%2$d day: %1$d photos")
    }

    @Test func otherLanguagesUseTheirRules() throws {
        let files = rule(["one": "%d файл", "few": "%d файла", "many": "%d файлов", "other": "%d файла"])
        let packed = try PackedBundle(language: "ru", strings: [:], plurals: ["%d файла": files])
        defer { packed.remove() }
        func text(_ n: any CVarArg) -> String? { _LocalizedPlurals.format("%d файла", locale: nil, arguments: [n], bundle: packed.bundle) }
        #expect(text(1) == "1 файл")
        #expect(text(21) == "21 файл")
        #expect(text(3) == "3 файла")
        #expect(text(12) == "12 файлов")
        #expect(text(5) == "5 файлов")
    }

    @Test func cldrCategories() {
        typealias P = _LocalizedPlurals
        func category(_ value: Any, _ language: String) -> String? {
            P.operands(value).map { P.category($0, language: language).rawValue }
        }
        #expect(category(1, "en") == "one")
        #expect(category(1.5, "en") == "other")
        #expect(category("1.0", "en") == "other")
        #expect(category(0, "fr") == "one")
        #expect(category(1.5, "fr") == "one")
        #expect(category(2, "fr") == "other")
        #expect(category(1_000_000, "fr") == "many")
        #expect(category(0, "pt-BR") == "one")
        #expect(category(0, "pt-PT") == "other")
        #expect(category(2, "pl") == "few")
        #expect(category(22, "pl") == "few")
        #expect(category(5, "pl") == "many")
        #expect(category(3, "cs") == "few")
        #expect(category(2, "ar") == "two")
        #expect(category(11, "ar") == "many")
        #expect(category(100, "ar") == "other")
        #expect(category(1, "ja") == "other")
        #expect(category(2, "he") == "two")
        #expect(category(0, "lv") == "zero")
        #expect(category(1, "zh-Hant") == "other")
        #expect(category(1, "de") == "one")
    }
}
