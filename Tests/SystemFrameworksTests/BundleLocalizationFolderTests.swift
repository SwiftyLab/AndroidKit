import Foundation
import Testing
import UIKitPlatform

@Suite struct BundleLocalizationFolderTests {
    @Test func regionalLanguageTagsChooseTheMostSpecificFolder() {
        let available = ["es", "es_419", "zh-Hant", "zh-Hant-HK"]
        #expect(MainBundle.localization(for: ["es_419"], in: available, development: nil) == "es_419")
        #expect(MainBundle.localization(for: ["zh_Hant_HK-u-ca-chinese"], in: available, development: nil) == "zh-Hant-HK")
        #expect(MainBundle.localization(for: ["es-zzz"], in: available, development: nil) == "es")
    }

    @Test func unlocalizedBundlesKeepOnlyInstalledResourcesAcrossLaunches() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let index = MainBundle.Index(key: "one", files: ["menu.txt", "missing.txt"])
        let path = try MainBundle.install(index: index, in: folder.path, preferred: ["de"]) {
            $0.hasSuffix("/menu.txt") ? Array("Today".utf8) : nil
        }
        let bundle = URL(fileURLWithPath: path)
        #expect(try String(contentsOf: bundle.appendingPathComponent("menu.txt"), encoding: .utf8) == "Today")
        #expect(!FileManager.default.fileExists(atPath: bundle.appendingPathComponent("missing.txt").path))
        let relaunched = try MainBundle.install(index: index, in: folder.path, preferred: ["fr"]) { _ in
            Issue.record("Unexpected second read of unchanged bundle")
            return nil
        }
        #expect(relaunched == path)
    }
}
