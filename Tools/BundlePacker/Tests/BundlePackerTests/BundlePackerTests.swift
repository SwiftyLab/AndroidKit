import Foundation
import Testing
@testable import BundlePackerCore

/// Packing an app's iOS resources (from an app folder and a framework folder) into APK assets.
@Suite struct BundlePackerTests {
    private let root: String
    private var assets: String { root + "/assets" }
    private var bundle: String { assets + "/AndroidKit/Bundle" }

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("packer-\(UUID().uuidString)").path
        try FileManager.default.createDirectory(atPath: root, withIntermediateDirectories: true)
    }

    private func write(_ text: String, _ path: String, encoding: String.Encoding = .utf8) throws {
        let full = root + "/" + path
        try FileManager.default.createDirectory(atPath: (full as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try text.write(toFile: full, atomically: true, encoding: encoding)
    }

    private func plist(_ value: Any, _ path: String) throws {
        let full = root + "/" + path
        try FileManager.default.createDirectory(atPath: (full as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: value, format: .xml, options: 0).write(to: URL(fileURLWithPath: full))
    }

    private func table(_ path: String) throws -> [String: String] {
        let data = try #require(FileManager.default.contents(atPath: bundle + "/" + path))
        return try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String])
    }

    /// An app folder and a framework folder, as an Xcode project lays them out.
    private func makeSources() throws {
        try write("\"title\" = \"Welcome\";\n/* a comment */\n\"ok\" = \"OK\";\n", "App/Resources/en.lproj/Localizable.strings")
        try write("\"title\" = \"Bienvenue\";\n", "App/Resources/fr.lproj/Localizable.strings", encoding: .utf16)
        try write("\"app.name\" = \"Sample\";\n", "App/Resources/en.lproj/InfoPlist.strings")
        try write("{}", "App/Resources/config.json")
        try write("import Foundation\n", "App/Sources/App.swift")
        try write("<document/>", "App/Resources/Main.storyboard")
        try plist(["CFBundleIdentifier": "wrong"], "App/Sources/Info.plist")
        try write("{\"info\":{\"version\":1}}", "App/Resources/Assets.xcassets/Contents.json")
        try write("{\"images\":[{\"filename\":\"a.png\",\"scale\":\"1x\"}]}", "App/Resources/Assets.xcassets/logo.imageset/Contents.json")
        try write("PNG", "App/Resources/Assets.xcassets/logo.imageset/a.png")
        try write("\"ok\" = \"Okay\";\n\"retry\" = \"Retry\";\n", "Kit/en.lproj/Localizable.strings")
        try write("{\"info\":{\"version\":1}}", "Kit/Assets.xcassets/Contents.json")
        try write("x", "Kit/Settings.bundle/Root.plist")
        try plist(["items": [
            "NSStringLocalizedFormatKey": "%#@count@",
            "count": ["NSStringFormatSpecTypeKey": "NSStringPluralRuleType", "NSStringFormatValueTypeKey": "d",
                      "one": "%d item", "other": "%d items"],
        ]], "Kit/en.lproj/Localizable.stringsdict")
    }

    @Test func packsTheBundleTheIndexAndTheCatalogs() throws {
        try makeSources()
        try plist(["CFBundleIdentifier": "$(PRODUCT_BUNDLE_IDENTIFIER)", "CFBundleShortVersionString": "$(MARKETING_VERSION)",
                   "CFBundleDisplayName": "Sample", "NSCameraUsageDescription": "For photos"], "App/Info.plist")
        var packer = BundlePacker(options: .init(infoPlist: root + "/App/Info.plist", bundleIdentifier: "com.example.sample",
                                                 versionName: "3.2", versionCode: "41"))
        let summary = try packer.pack(resources: [root + "/App", root + "/Kit"], into: assets)
        #expect(summary.localizations == ["en", "fr"])
        #expect(summary.catalogs == ["Assets.xcassets", "Assets-2.xcassets"])

        // Tables of the same name from both folders become one; the app's (first) values win.
        #expect(try table("en.lproj/Localizable.strings") == ["title": "Welcome", "ok": "OK", "retry": "Retry", "items": "%d items"])
        #expect(try table("fr.lproj/Localizable.strings") == ["title": "Bienvenue"])
        // The .stringsdict rules go beside the table, by the form the table has, for AndroidKit to apply.
        let rules = try #require(FileManager.default.contents(atPath: bundle + "/en.lproj/Localizable.androidkit-plurals"))
        let plurals = try #require(try PropertyListSerialization.propertyList(from: rules, format: nil) as? [String: [String: Any]])
        #expect(Array(plurals.keys) == ["%d items"])
        #expect(plurals["%d items"]?["NSStringLocalizedFormatKey"] as? String == "%#@count@")
        #expect((plurals["%d items"]?["count"] as? [String: Any])?["one"] as? String == "%d item")
        #expect(!FileManager.default.fileExists(atPath: bundle + "/fr.lproj/Localizable.androidkit-plurals"))
        #expect(packer.warnings.contains { $0.contains("\"ok\"") })
        #expect(packer.warnings.contains { $0.contains("Main.storyboard") })

        let manager = FileManager.default
        #expect(manager.fileExists(atPath: bundle + "/config.json"))
        #expect(manager.fileExists(atPath: bundle + "/Settings.bundle/Root.plist"))
        #expect(!manager.fileExists(atPath: bundle + "/App.swift"))
        #expect(manager.fileExists(atPath: assets + "/Assets.xcassets/logo.imageset/a.png"))
        #expect(manager.fileExists(atPath: assets + "/Assets-2.xcassets/Contents.json"))
        #expect(String(decoding: manager.contents(atPath: assets + "/xcassets.txt")!, as: UTF8.self) == "Assets.xcassets\nAssets-2.xcassets\n")

        let info = try #require(try PropertyListSerialization.propertyList(
            from: manager.contents(atPath: bundle + "/Info.plist")!, format: nil) as? [String: Any])
        #expect(info["CFBundleIdentifier"] as? String == "com.example.sample")
        #expect(info["CFBundleShortVersionString"] as? String == "3.2")
        #expect(info["CFBundleVersion"] as? String == "41")
        #expect(info["CFBundleDevelopmentRegion"] as? String == "en")
        #expect(info["NSCameraUsageDescription"] as? String == "For photos")

        let index = String(decoding: manager.contents(atPath: assets + "/AndroidKit/Bundle.index")!, as: UTF8.self)
        let lines = index.split(separator: "\n").map(String.init)
        #expect(lines[0] == "AndroidKit bundle 1")
        #expect(Array(lines.dropFirst(2)) == [
            "Info.plist", "Settings.bundle/Root.plist", "config.json", "en.lproj/InfoPlist.strings",
            "en.lproj/Localizable.androidkit-plurals", "en.lproj/Localizable.strings", "fr.lproj/Localizable.strings",
        ])
    }

    @Test func coreDataModelsAreCopiedWhole() throws {
        try write("<model/>", "M/Model.xcdatamodeld/Model.xcdatamodel/contents")
        try write("<model/>", "M/Model.xcdatamodeld/Model 2.xcdatamodel/contents")
        try write("<model/>", "M/Plain.xcdatamodel/contents")
        var packer = BundlePacker(options: .init())
        _ = try packer.pack(resources: [root + "/M"], into: assets)
        let manager = FileManager.default
        #expect(manager.fileExists(atPath: bundle + "/Model.xcdatamodeld/Model.xcdatamodel/contents"))
        #expect(manager.fileExists(atPath: bundle + "/Model.xcdatamodeld/Model 2.xcdatamodel/contents"))
        #expect(manager.fileExists(atPath: bundle + "/Plain.xcdatamodel/contents"))
        #expect(!packer.warnings.contains { $0.contains("xcdatamodel") })
    }

    @Test func aDottedBuildVersionIsKept() throws {
        func build(_ own: String?) throws -> String? {
            var plistValue: [String: Any] = ["CFBundleIdentifier": "com.example.sample"]
            if let own { plistValue["CFBundleVersion"] = own }
            try plist(plistValue, "V/Info.plist")
            var packer = BundlePacker(options: .init(infoPlist: root + "/V/Info.plist", versionName: "3.2", versionCode: "3020100"))
            _ = try packer.pack(resources: [], into: assets)
            let info = try PropertyListSerialization.propertyList(from: FileManager.default.contents(atPath: bundle + "/Info.plist")!, format: nil) as? [String: Any]
            return info?["CFBundleVersion"] as? String
        }
        // Android's versionCode is one integer; iOS's build version may be dotted, and then the Info.plist's stays.
        #expect(try build("3.2.1.0") == "3.2.1.0")
        #expect(try build("17") == "3020100")
        #expect(try build("$(CURRENT_PROJECT_VERSION)") == "3020100")
        #expect(try build(nil) == "3020100")
    }

    @Test func catalogGroupsAreFlattenedAndNamespacesKept() throws {
        try write("{\"info\":{\"version\":1}}", "R/Assets.xcassets/Contents.json")
        try write("{\"info\":{\"version\":1}}", "R/Assets.xcassets/Tab bar/Contents.json")
        try write("{\"images\":[]}", "R/Assets.xcassets/Tab bar/search.imageset/Contents.json")
        try write("PNG", "R/Assets.xcassets/Tab bar/search.imageset/a@2x.png")
        try write("{\"images\":[]}", "R/Assets.xcassets/Tab bar/More/gem.imageset/Contents.json")
        try write("{\"info\":{\"version\":1},\"properties\":{\"provides-namespace\":true}}", "R/Assets.xcassets/Flags/Contents.json")
        try write("{\"colors\":[]}", "R/Assets.xcassets/Flags/us.colorset/Contents.json")
        var packer = BundlePacker()
        _ = try packer.pack(resources: [root + "/R"], into: assets)
        let manager = FileManager.default, catalog = assets + "/Assets.xcassets"
        // A group adds nothing to its assets' names (UIImage(named: "search")); a namespace does ("Flags/us").
        #expect(manager.fileExists(atPath: catalog + "/search.imageset/a@2x.png"))
        #expect(manager.fileExists(atPath: catalog + "/search.imageset/Contents.json"))
        #expect(manager.fileExists(atPath: catalog + "/gem.imageset/Contents.json"))
        #expect(manager.fileExists(atPath: catalog + "/Flags/us.colorset/Contents.json"))
        #expect(manager.fileExists(atPath: catalog + "/Contents.json"))
        #expect(!manager.fileExists(atPath: catalog + "/Tab bar"))
    }

    @Test func theIndexKeyChangesWithTheFiles() throws {
        try write("\"a\" = \"1\";", "R/en.lproj/Localizable.strings")
        func key() throws -> String {
            var packer = BundlePacker()
            _ = try packer.pack(resources: [root + "/R"], into: assets)
            return String(String(decoding: FileManager.default.contents(atPath: assets + "/AndroidKit/Bundle.index")!, as: UTF8.self)
                .split(separator: "\n")[1])
        }
        let first = try key()
        #expect(try key() == first)
        try write("\"a\" = \"2\";", "R/en.lproj/Localizable.strings")
        #expect(try key() != first)
    }

    @Test func withoutAnInfoPlistTheAPKGivesTheIdentity() throws {
        try write("x", "R/a.txt")
        var packer = BundlePacker(options: .init(bundleIdentifier: "com.example.x", versionName: "1.0", versionCode: "7", displayName: "X"))
        _ = try packer.pack(resources: [root + "/R/a.txt"], into: assets)
        let info = try #require(try PropertyListSerialization.propertyList(
            from: FileManager.default.contents(atPath: bundle + "/Info.plist")!, format: nil) as? [String: Any])
        #expect(info["CFBundleIdentifier"] as? String == "com.example.x")
        #expect(info["CFBundleName"] as? String == "X")
        #expect(info["CFBundleExecutable"] as? String == "main")
        #expect(FileManager.default.fileExists(atPath: bundle + "/a.txt"))
    }

    @Test func aBrokenTableIsAnError() throws {
        try write("\"a\" = ", "R/en.lproj/Localizable.strings")
        var packer = BundlePacker()
        #expect(throws: BundlePacker.PackError.self) { try packer.pack(resources: [root + "/R"], into: assets) }
        #expect(throws: BundlePacker.PackError.self) { try packer.pack(resources: [root + "/missing"], into: assets) }
    }

    @Test func bundlesKeepEveryNameTheAndroidPluginWouldDrop() throws {
        // Names the Android Gradle plugin's default pattern leaves out; Android/gradle/build.gradle.kts keeps them.
        try write("x", "R/Vendor.bundle/_CodeSignature/CodeResources")
        try write("x", "R/backup~")
        try write("x", "R/thumbs.db")
        try write("x", "R/.hidden")
        try write("x", "R/Kit_Kit.resources/data.json")
        try write("\"a\" = \"b\";", "R/Kit_Kit.resources/en.lproj/Localizable.strings")
        try write("x", "top.txt")
        try write("x", ".top-hidden")
        var packer = BundlePacker()
        _ = try packer.pack(resources: [root + "/R", root + "/top.txt", root + "/.top-hidden"], into: assets)
        let index = String(decoding: FileManager.default.contents(atPath: assets + "/AndroidKit/Bundle.index")!, as: UTF8.self)
        #expect(Array(index.split(separator: "\n").dropFirst(2).map(String.init)) == [
            "Info.plist", "Kit_Kit.resources/data.json", "Kit_Kit.resources/en.lproj/Localizable.strings",
            "Vendor.bundle/_CodeSignature/CodeResources", "backup~", "thumbs.db", "top.txt",
        ])
        #expect(packer.warnings.contains { $0.contains(".top-hidden") })
    }

    // MARK: Plural rules

    @Test func pluralVariablesBecomeTheirOtherForm() {
        let entry: [String: Any] = [
            "NSStringLocalizedFormatKey": "%#@files@ in %#@folders@",
            "files": ["NSStringFormatSpecTypeKey": "NSStringPluralRuleType", "one": "%d file", "other": "%d files"],
            "folders": ["NSStringFormatSpecTypeKey": "NSStringPluralRuleType", "one": "one folder", "other": "%d folders"],
        ]
        #expect(BundlePacker.flatten(entry) == "%d files in %d folders")
    }

    @Test func positionsPassToTheForm() {
        let entry: [String: Any] = [
            "NSStringLocalizedFormatKey": "%2$#@b@ / %1$#@a@",
            "a": ["other": "%ld apples"],
            "b": ["other": "%@ and %d pears"],
        ]
        #expect(BundlePacker.flatten(entry) == "%2$@ and %d pears / %1$ld apples")
        #expect(BundlePacker.flatten(["NSStringVariableWidthRuleType": ["20": "Short", "100": "A longer one"]]) == "A longer one")
        #expect(BundlePacker.flatten(["nothing": "here"]) == nil)
    }

    @Test func aVariableWithoutARuleIsKeptAndReported() throws {
        try plist(["files": [
            "NSStringLocalizedFormatKey": "%#@count@ in %@",
            "count2": ["other": "%d files"],
        ]], "R/en.lproj/Localizable.stringsdict")
        var packer = BundlePacker()
        _ = try packer.pack(resources: [root + "/R"], into: assets)
        #expect(try table("en.lproj/Localizable.strings") == ["files": "%#@count@ in %@"])
        #expect(packer.warnings.contains { $0.contains("no rule for %#@count@") })
    }

    @Test func entriesWithTheSameOtherFormShareTheFirstRules() throws {
        try plist([
            "a": ["NSStringLocalizedFormatKey": "%#@n@", "n": ["one": "%d thing", "other": "%d things"]],
            "b": ["NSStringLocalizedFormatKey": "%#@n@", "n": ["one": "%d stuff", "other": "%d things"]],
        ], "S/en.lproj/Localizable.stringsdict")
        var packer = BundlePacker()
        _ = try packer.pack(resources: [root + "/S"], into: assets)
        let rules = try #require(FileManager.default.contents(atPath: bundle + "/en.lproj/Localizable.androidkit-plurals"))
        let plurals = try #require(try PropertyListSerialization.propertyList(from: rules, format: nil) as? [String: [String: Any]])
        #expect((plurals["%d things"]?["n"] as? [String: Any])?["one"] as? String == "%d thing")
        #expect(packer.warnings.contains { $0.contains("\"b\" has the same \"other\" form") })
    }
}
