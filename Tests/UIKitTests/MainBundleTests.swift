import Foundation
import Testing
@testable import UIKitPlatform

/// The app's main bundle on Android: the localization chosen for the device's languages, the folder laid out from
/// the APK's assets, and what Foundation's `Bundle` then finds in it.
@Suite struct MainBundleTests {
    private let folder: String

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("bundle-\(UUID().uuidString)").path
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    }

    // MARK: Index

    @Test func indexRoundTripsAndDropsPathsOutsideTheBundle() throws {
        let index = MainBundle.Index(key: "abc", files: ["Info.plist", "fr.lproj/Localizable.strings"])
        #expect(MainBundle.Index(index.text) == index)
        let read = try #require(MainBundle.Index("AndroidKit bundle 1\nk\n/etc/passwd\n../up.txt\na/../b\nok.json\n./x\n"))
        #expect(read.files == ["ok.json"])
        #expect(MainBundle.Index("something else\nk\nfile") == nil)
        #expect(MainBundle.Index("AndroidKit bundle 1\n") == nil)
    }

    // MARK: Choosing a localization

    private func choose(_ preferred: [String], _ available: [String], development: String? = "en") -> String? {
        MainBundle.localization(for: preferred, in: available, development: development)
    }

    @Test func regionalLanguagesFallBackToTheirLanguage() {
        #expect(choose(["fr-CA"], ["en", "fr", "de"]) == "fr")
        #expect(choose(["fr-CA"], ["en", "fr", "fr-CA"]) == "fr-CA")
        #expect(choose(["de-AT"], ["en", "de-DE", "de"]) == "de")
        #expect(choose(["pt_BR"], ["en", "pt-BR", "pt-PT"]) == "pt-BR")
        // Unicode extensions don't change the language.
        #expect(choose(["de-DE-u-ca-gregory"], ["en", "de"]) == "de")
    }

    @Test func laterLanguagesCountWhenTheFirstIsMissing() {
        #expect(choose(["sw-KE", "fr-FR", "en-US"], ["en", "fr"]) == "fr")
    }

    @Test func chineseGoesByScript() {
        #expect(choose(["zh-TW"], ["en", "zh-Hans", "zh-Hant"]) == "zh-Hant")
        #expect(choose(["zh-HK"], ["en", "zh-Hans", "zh-Hant", "zh-HK"]) == "zh-HK")
        #expect(choose(["zh-Hant-TW"], ["en", "zh-Hans", "zh-Hant"]) == "zh-Hant")
        #expect(choose(["zh-CN"], ["en", "zh-Hans", "zh-Hant"]) == "zh-Hans")
        #expect(choose(["zh"], ["en", "zh-Hans"]) == "zh-Hans")
        // Traditional Chinese doesn't take plain `zh`, which is Simplified.
        #expect(choose(["zh-TW"], ["en", "zh"]) == "en")
    }

    @Test func spanishAndEnglishRegionsTakeTheirGroup() {
        #expect(choose(["es-MX"], ["en", "es", "es-419"]) == "es-419")
        #expect(choose(["es-ES"], ["en", "es", "es-419"]) == "es")
        #expect(choose(["en-AU"], ["en", "en-GB"]) == "en-GB")
        #expect(choose(["en-US"], ["en", "en-GB"]) == "en")
    }

    @Test func withoutAMatchTheDevelopmentRegionThenEnglish() {
        #expect(choose(["sw"], ["de", "fr"], development: "fr") == "fr")
        #expect(choose(["sw"], ["de", "en", "fr"], development: nil) == "en")
        #expect(choose(["sw"], ["fr", "de"], development: nil) == "de")
        #expect(choose(["fr"], ["Base"]) == nil)
        #expect(choose([], ["French", "English"], development: nil) == "English")
        #expect(choose(["fr-FR"], ["French", "English"]) == "French")
    }

    // MARK: Layout

    private let files = [
        "Info.plist", "data.json", "Fonts/Body.ttf",
        "Base.lproj/Main.strings", "Base.lproj/Localizable.strings",
        "en.lproj/Localizable.strings", "en.lproj/Errors.strings", "en.lproj/Plurals.stringsdict",
        "fr.lproj/Localizable.strings", "fr.lproj/Plurals.stringsdict",
        "fr-CA.lproj/Localizable.strings",
        "de.lproj/Localizable.strings",
    ]

    @Test func theBundleHasOneLocalizationFilledInFromItsFallbacks() {
        let layout = MainBundle.layout(files: files, preferred: ["fr-CA"], development: "en")
        #expect(layout.localization == "fr-CA")
        #expect(layout.links == [
            "data.json": "data.json",
            "Fonts/Body.ttf": "Fonts/Body.ttf",
            "fr-CA.lproj/Localizable.strings": "fr-CA.lproj/Localizable.strings",
            "fr-CA.lproj/Plurals.stringsdict": "fr.lproj/Plurals.stringsdict",
            "fr-CA.lproj/Errors.strings": "en.lproj/Errors.strings",
            "fr-CA.lproj/Main.strings": "Base.lproj/Main.strings",
        ].merging(files.filter { $0.contains(".lproj/") && !$0.hasPrefix("fr-CA.lproj/") }.map {
            ("fr-CA.lproj/" + $0, $0)
        }) { $1 })
    }

    @Test func aBundleWithOnlyBaseKeepsIt() {
        let layout = MainBundle.layout(files: ["Base.lproj/Main.strings", "a.txt"], preferred: ["de"], development: nil)
        #expect(layout.localization == nil)
        #expect(layout.links == ["Base.lproj/Main.strings": "Base.lproj/Main.strings", "a.txt": "a.txt"])
    }

    // MARK: Installing, and what Foundation finds

    private func strings(_ pairs: [String: String]) -> [UInt8] {
        Array(pairs.sorted { $0.key < $1.key }.map { "\"\($0.key)\" = \"\($0.value)\";\n" }.joined().utf8)
    }

    private var assets: [String: [UInt8]] {
        let info: [String: Any] = ["CFBundleIdentifier": "com.example.app", "CFBundleDevelopmentRegion": "en",
                                   "CFBundleShortVersionString": "2.1"]
        let plist = try! PropertyListSerialization.data(fromPropertyList: info, format: .binary, options: 0)
        return [
            "Info.plist": Array(plist),
            "data.json": Array("{}".utf8),
            "en.lproj/Localizable.strings": strings(["hello": "Hello", "bye": "Bye"]),
            "en.lproj/Errors.strings": strings(["oops": "Oops"]),
            "fr.lproj/Localizable.strings": strings(["hello": "Bonjour", "bye": "Au revoir"]),
            "fr.lproj/Units.strings": strings(["km": "%d kilomètres"]),
            "fr-CA.lproj/Localizable.strings": strings(["hello": "Allô"]),
            "de.lproj/Localizable.strings": strings(["hello": "Hallo"]),
        ]
    }

    private func install(_ preferred: [String], key: String = "1", reads: inout Int) throws -> String {
        let assets = self.assets
        let index = MainBundle.Index(key: key, files: assets.keys.sorted())
        return try MainBundle.install(index: index, in: folder, preferred: preferred) { path in
            reads += 1
            #expect(path.hasPrefix(MainBundle.assetFolder + "/"))
            return assets[String(path.dropFirst(MainBundle.assetFolder.count + 1))]
        }
    }

    @Test func foundationFindsTheLocalizationAndTheResources() throws {
        var reads = 0
        let path = try install(["fr-CA", "en"], reads: &reads)
        let bundle = try #require(Bundle(path: path))
        #expect(bundle.bundleIdentifier == "com.example.app")
        #expect(bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == "2.1")
        #expect(bundle.localizations == ["fr-CA"])
        #expect(bundle.preferredLocalizations == ["fr-CA"])
        #expect(bundle.developmentLocalization == "fr-CA")
        #expect(bundle.localizedString(forKey: "hello", value: nil, table: nil) == "Allô")
        // A table fr-CA lacks comes from fr, then from the development region.
        #expect(bundle.localizedString(forKey: "oops", value: nil, table: "Errors") == "Oops")
        #expect(String(format: bundle.localizedString(forKey: "km", value: nil, table: "Units"), 3) == "3 kilomètres")
        #expect(bundle.path(forResource: "data", ofType: "json") != nil)
        #expect(bundle.url(forResource: "missing", withExtension: "json") == nil)
    }

    @Test func otherLocalizationsAreFoundByNameWithoutCounting() throws {
        var reads = 0
        let path = try install(["fr-CA"], reads: &reads)
        let bundle = try #require(Bundle(path: path))
        #expect(bundle.localizations == ["fr-CA"])
        // A bundle of one language, as tests and in-app language pickers make.
        let german = try #require(bundle.path(forResource: "de", ofType: "lproj"))
        #expect(Bundle(path: german)?.localizedString(forKey: "hello", value: nil, table: nil) == "Hallo")
        let english = try #require(bundle.path(forResource: "en", ofType: "lproj"))
        #expect(Bundle(path: english)?.localizedString(forKey: "oops", value: nil, table: "Errors") == "Oops")
        #expect(bundle.path(forResource: "Errors", ofType: "strings", inDirectory: "en.lproj") != nil)
        // The localization in use is the bundle's own folder.
        #expect(bundle.path(forResource: "fr-CA", ofType: "lproj") == path + "/fr-CA.lproj")
    }

    @Test func filesAreCopiedOncePerKeyAndTheBundleFollowsTheLanguage() throws {
        var reads = 0
        let first = try install(["de-DE"], reads: &reads)
        #expect(reads == assets.count)
        #expect(Bundle(path: first)?.localizedString(forKey: "hello", value: nil, table: nil) == "Hallo")

        // Another language: the same files, laid out again. (Read from disk: Foundation keeps the `Bundle` it made
        // for a path, as it would `Bundle.main`, which a process lays out once.)
        let second = try install(["fr-FR"], reads: &reads)
        #expect(reads == assets.count)
        let manager = FileManager.default
        #expect(try manager.destinationOfSymbolicLink(atPath: second + "/fr.lproj/Localizable.strings")
            == folder + "/files/fr.lproj/Localizable.strings")
        #expect(!manager.fileExists(atPath: second + "/de.lproj"))
        let info = try #require(manager.contents(atPath: second + "/Info.plist"))
        let plist = try PropertyListSerialization.propertyList(from: info, format: nil) as? [String: Any]
        #expect(plist?["CFBundleDevelopmentRegion"] as? String == "fr")

        // A new APK (another key) copies them again.
        _ = try install(["fr-FR"], key: "2", reads: &reads)
        #expect(reads == 2 * assets.count)
    }

    @Test func aMissingAssetIsLeftOutAndTheRestInstalled() throws {
        let assets = self.assets
        let index = MainBundle.Index(key: "1", files: assets.keys.sorted() + ["gone.txt", "de.lproj/Gone.strings"])
        var missing: [String] = []
        let path = try MainBundle.install(index: index, in: folder, preferred: ["de"], read: { path in
            assets[String(path.dropFirst(MainBundle.assetFolder.count + 1))]
        }, missing: { missing.append($0) })
        #expect(missing == ["gone.txt", "de.lproj/Gone.strings"])
        let manager = FileManager.default
        #expect(!manager.fileExists(atPath: path + "/gone.txt"))
        #expect((try? manager.destinationOfSymbolicLink(atPath: path + "/de.lproj/Gone.strings")) == nil)
        #expect(Bundle(path: path)?.localizedString(forKey: "hello", value: nil, table: nil) == "Hallo")
    }
}
