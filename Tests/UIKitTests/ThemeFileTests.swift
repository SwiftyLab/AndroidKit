import Foundation
import Testing
@testable import UIKit
@testable import UIKitPlatform

extension SharedStateTests {
@MainActor @Suite struct ThemeFileTests {
    /// Launches an app that has `file` as its packaged theme, then runs `body` with the errors logged about themes.
    private func launch(_ file: String?, delegate: (any UIApplicationDelegate.Type)? = nil, _ body: ([String]) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("uikit-theme-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("AndroidKit"), withIntermediateDirectories: true)
        if let file { try Data(file.utf8).write(to: folder.appendingPathComponent("AndroidKit/theme.json")) }
        let previous = Platforms.current, shared = UIApplication._shared, host = _AppHost.current
        let platform = HeadlessPlatform(assetDirectory: folder.path)
        Platforms.current = platform
        SystemPlatforms.override = HeadlessSystem()
        UITheme.current = .iOSCompatible
        UITheme._source.value = .none
        defer {
            UITheme.current = .iOSCompatible
            Platforms.current = previous
            SystemPlatforms.override = nil
            UIApplication._shared = shared
            _AppHost.current = host
            try? FileManager.default.removeItem(at: folder)
        }
        _UIApplicationRun(delegateType: delegate)
        try body(platform.logs.filter { $0.0 == .error && $0.1.contains("theme") }.map(\.1))
    }

    private func decode(_ json: String) throws -> UITheme { try JSONDecoder().decode(UITheme.self, from: Data(json.utf8)) }

    @Test func materialIsTheDefault() {
        #expect(UITheme._default == .material)
    }

    @Test func noFileLeavesTheDefault() throws {
        try launch(nil) { errors in
            #expect(UITheme.current == .iOSCompatible && errors.isEmpty)
        }
    }

    @Test func aNameIsEnough() throws {
        try launch(#"{"base": "material"}"#) { errors in
            #expect(UITheme.current == .material && errors.isEmpty)
            #expect(UIScreen.main.traitCollection.theme == .material)
        }
    }

    @Test func aFileChangesSomeValues() throws {
        try launch("""
        {"base": "iOS", "name": "Brand",
         "colors": {"primary": {"light": "#FF0000", "dark": "#00ff0080"}, "separator": "#0000FF", "label": {"light": "#112233"},
                    "systemBackground": {"dark": "#101010"}},
         "typography": {"headline": {"size": 18, "weight": "bold"}, "body": {"size": 20}}}
        """) { errors in
            #expect(errors.isEmpty)
            var expected = UITheme.iOS
            expected.name = "Brand"
            expected.colors.primary = .init((255, 0, 0, 1), (0, 255, 0, 128 / 255))
            expected.colors.separator = .init((0, 0, 255, 1), (0, 0, 255, 1))
            expected.colors.label.light = .init((0x11, 0x22, 0x33, 1))
            expected.colors.systemBackground.dark = .init((16, 16, 16, 1))
            expected.colors.systemBackground.elevatedDark = nil
            expected.typography[.headline] = .init(size: 18, weight: .bold)
            expected.typography[.body] = .init(size: 20)
            #expect(UITheme.current == expected)
        }
    }

    @Test func aSeedMakesMaterialColors() throws {
        let seeded = UITheme.material(seed: UIColor(red: 52 / 255, green: 199 / 255, blue: 89 / 255, alpha: 1))
        #expect(try decode(##"{"seed": "#34C759"}"##) == seeded)
        #expect(try decode(##"{"seed": "#34C759", "base": "Material"}"##) == seeded)
        try launch(##"{"base": "iOS", "seed": "#34C759"}"##) { errors in
            #expect(UITheme.current == .iOS)
            #expect(errors.count == 1 && errors[0].contains("seed needs the base"))
        }
    }

    @Test func badPartsAreLoggedByKeyAndSkipped() throws {
        try launch("""
        {"base": "iOS", "shape": {}, "name": 3,
         "colors": {"primry": "#FF0000", "link": "red", "label": {"dark": "#12345", "middle": "#000000"}, "separator": 4, "systemFill": "#0000FF"},
         "typography": {"Headline": {"size": 18}, "body": {"size": "big", "weight": "fat"}, "callout": {"size": -1, "weight": "bold"}}}
        """) { errors in
            for key in ["shape", "name", "colors.primry", "colors.link", "colors.label.dark", "colors.label.middle", "colors.separator",
                        "typography.Headline", "typography.body.size", "typography.body.weight", "typography.callout.size"] {
                #expect(errors.contains { $0.contains("theme: \(key) ") }, "\(key)")
            }
            #expect(errors.count == 11)
            var expected = UITheme.iOS
            expected.colors.systemFill = .init((0, 0, 255, 1), (0, 0, 255, 1))
            expected.typography[.callout].weight = .bold
            #expect(UITheme.current == expected)
        }
    }

    @Test(arguments: ["{", "[]", "\"material\"", #"{"base": "nope"}"#]) func badFilesFallBackToTheDefault(_ file: String) throws {
        try launch(file) { errors in
            #expect(UITheme.current == .iOSCompatible)
            #expect(errors.count == 1 && errors[0].contains("assets/AndroidKit/theme.json"))
        }
    }

    @Test func wholeThemesWorkAsFilesAndWithABase() throws {
        var theme = UITheme.material
        theme.name = "Whole"
        theme.colors.primary = .init(.brown)
        let json = String(decoding: try JSONEncoder().encode(theme), as: UTF8.self)
        try launch(json) { errors in
            #expect(UITheme.current == theme && errors.isEmpty)
        }
        #expect(throws: DecodingError.self) { try decode(#"{"name": "Partial", "colors": {}}"#) }
        #expect(throws: UITheme._UnknownBase.self) { try decode(#"{"base": "nope"}"#) }
    }

    // MARK: Launch order

    private final class ReadingDelegate: UIResponder, UIApplicationDelegate {
        static var seen: [String] = []
        override init() {
            super.init()
            Self.seen.append(UITheme.current.name)
        }
        required init?(coder: NSCoder) {
            super.init(coder: coder)
            Self.seen.append(UITheme.current.name)
        }
        func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
            UITheme.current = .material(seed: .red)
            return true
        }
    }

    @Test func theFileIsReadBeforeTheDelegateWhichWins() throws {
        ReadingDelegate.seen = []
        try launch(#"{"base": "Material"}"#, delegate: ReadingDelegate.self) { errors in
            #expect(ReadingDelegate.seen == ["Material"])
            #expect(UITheme.current == .material(seed: .red) && errors.isEmpty)
        }
    }

    private final class RegisteringDelegate: UIResponder, UIApplicationDelegate {
        func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
            var theme = UITheme.material
            theme.name = "Registered At Launch"
            UITheme.register(theme)
            return true
        }
    }

    @Test func aRegisteredThemeCanBePackagedByName() throws {
        try launch(#"{"base": "registered at launch", "typography": {"body": {"size": 21}}}"#, delegate: RegisteringDelegate.self) { errors in
            #expect(errors.isEmpty)
            #expect(UITheme.current.name == "Registered At Launch" && UITheme.current.typography[.body].size == 21)
        }
    }

    private final class ThreadedDelegate: UIResponder, UIApplicationDelegate {
        func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
            DispatchQueue.concurrentPerform(iterations: 64) { index in
                var theme = UITheme.material
                theme.name = index % 8 == 5 ? "Threaded" : "Threaded \(index)"
                if index == 20 { UITheme.current = .material(seed: .red) } else { UITheme.register(theme) }
                _ = UITheme.named("threaded")
            }
            return true
        }
    }

    @Test func codeWinsOverAThemeRegisteredMeanwhile() throws {
        for _ in 0..<10 {
            UITheme._forget("Threaded")
            try launch(#"{"base": "Threaded"}"#, delegate: ThreadedDelegate.self) { errors in
                #expect(UITheme.current == .material(seed: .red) && errors.isEmpty)
            }
        }
    }

    /// Values that JSON allows and no theme should have must not stop the app when it draws with them.
    @Test func extremeNumbersAreSkippedOrDrawn() throws {
        let color = #"{"red": 1e300, "green": -1e300, "blue": 0, "alpha": 1e300}"#
        var whole = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(UITheme.iOS)) as? [String: Any])
        whole["typography"] = ["styles": [UIFont.TextStyle.body.rawValue: ["size": 1e300, "weight": 1e300]]]
        var files = [1e300, 1e9, 1e-300].map { #"{"base": "iOS", "typography": {"body": {"size": \#($0)}}}"# }
        files.append(##"{"base": "iOS", "colors": {"label": {"light": \##(color), "dark": \##(color)}}}"##)
        files.append(String(decoding: try JSONSerialization.data(withJSONObject: whole), as: UTF8.self))
        files.append(#"{"base": "iOS", "typography": {"body": {"size": 1e999}}}"#)
        for file in files {
            try launch(file) { _ in
                let label = UILabel(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
                label.text = "Text"
                label.numberOfLines = 0
                label.font = .preferredFont(forTextStyle: .body)
                _ = label.sizeThatFits(CGSize(width: 50, height: 1000))
                _ = UIGraphicsImageRenderer(size: label.bounds.size).image { label.layer.render(in: $0.cgContext) }
            }
        }
    }

    // MARK: Names

    @Test func themesGoByName() {
        #expect(UITheme.named("ios") == .iOS && UITheme.named("MATERIAL") == .material && UITheme.named("missing") == nil)
        var theme = UITheme.iOS
        theme.name = "Named Test"
        #expect(UITheme.named("Named Test") == nil)
        UITheme.register(theme)
        #expect(UITheme.named("named test") == theme)
    }

    @Test func presetsComeThroughTheExportedFunction() {
        let lookup: UITheme._PresetLookup = { name, theme in
            guard String(cString: name) == "preset" else { return false }
            theme.initializeMemory(as: UITheme.self, to: UITheme.material)
            return true
        }
        #expect(UITheme._preset(named: "preset", from: lookup) == .material)
        #expect(UITheme._preset(named: "other", from: lookup) == nil)
    }
}
}
