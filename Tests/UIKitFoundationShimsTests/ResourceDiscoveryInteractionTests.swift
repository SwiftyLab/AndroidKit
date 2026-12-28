// lint-allow: internals: the Decimal plural lookup has no public entry point of its own.
import Foundation
import Testing
@testable import UIKitFoundationShims

@Suite struct ResourceDiscoveryInteractionTests {
    @Test func baseTranslationUsesTheDevelopmentRegionForDecimalQuantities() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).bundle")
        let folder = root.appendingPathComponent("Base.lproj")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let info = ["CFBundleIdentifier": "com.example.seating", "CFBundleDevelopmentRegion": "en"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: root.appendingPathComponent("Info.plist"))
        let entry: [String: Any] = [
            "NSStringLocalizedFormatKey": "%#@count@",
            "count": ["NSStringFormatSpecTypeKey": "NSStringPluralRuleType", "NSStringFormatValueTypeKey": "d",
                      "one": "single seat", "other": "multiple seats"]
        ]
        let rules = ["%d seats": entry]
        try PropertyListSerialization.data(fromPropertyList: rules, format: .xml, options: 0)
            .write(to: folder.appendingPathComponent("Localizable.\(_LocalizedPlurals.fileExtension)"))
        let bundle = try #require(Bundle(path: root.path))
        #expect(_LocalizedPlurals.resolvedFormat("%d seats", bundle: bundle) { _ in Decimal(1) } == "single seat")
        #expect(_LocalizedPlurals.resolvedFormat("%d seats", bundle: bundle) { _ in Decimal(15) / Decimal(10) } == "multiple seats")
        #expect(_LocalizedPlurals.resolvedFormat("%d missing", bundle: bundle) { _ in 1 } == nil)
    }
}
