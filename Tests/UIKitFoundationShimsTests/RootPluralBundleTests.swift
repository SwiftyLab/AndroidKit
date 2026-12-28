import CoreFoundation
import Foundation
import Testing
import UIKitFoundationShims

@Suite struct RootPluralBundleTests {
    /// This bundle exposes its localization folders only under bundlePath.
    private final class RootBundle: Bundle, @unchecked Sendable {
        override var resourcePath: String? { nil }
        override func urls(forResourcesWithExtension ext: String?, subdirectory subpath: String?) -> [NSURL]? { nil }
    }

    @Test func developmentLanguageRulesRemainAvailableWithoutAResourceIndex() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).bundle")
        let localization = root.appendingPathComponent("fr.lproj")
        try FileManager.default.createDirectory(at: localization, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let info = ["CFBundleIdentifier": "org.example.drafts", "CFBundleDevelopmentRegion": "fr"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: root.appendingPathComponent("Info.plist"))
        let key = "%d brouillons"
        let entry: [String: Any] = [
            "NSStringLocalizedFormatKey": "%#@count@",
            "count": ["NSStringFormatSpecTypeKey": "NSStringPluralRuleType", "NSStringFormatValueTypeKey": "d",
                      "one": "%d brouillon", "other": key]
        ]
        let file = localization.appendingPathComponent("Editor.\(_LocalizedPlurals.fileExtension)")
        try PropertyListSerialization.data(fromPropertyList: [key: entry], format: .binary, options: 0).write(to: file)

        let bundle = try #require(RootBundle(path: root.path))
        func summary(_ count: Int) -> String? {
            _LocalizedPlurals.format(key, locale: nil, arguments: [count], bundle: bundle)
        }
        #expect(summary(0) == "0 brouillon")
        #expect(summary(1) == "1 brouillon")
        #expect(summary(2) == "2 brouillons")
        #expect(_LocalizedPlurals.resolvedFormat(key, bundle: bundle) { _ in "0" } == "%1$d brouillon")
        #expect(_LocalizedPlurals.format("%d unknown", locale: nil, arguments: [1], bundle: bundle) == nil)
    }
}
