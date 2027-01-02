import Foundation
import Testing
@testable import AppSetupCore

/// The AndroidKit clone this package is in, and the made-up app in Fixtures/Lantern.
let androidKitRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().path
let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().appendingPathComponent("Fixtures/Lantern").path

/// A copy of the fixture app in a temporary folder, removed afterwards.
func withFixtureCopy(_ body: (String) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("appsetup-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let repo = folder.appendingPathComponent("Lantern").path
    try FileManager.default.copyItem(atPath: fixture, toPath: repo)
    try body(repo)
}

func lanternPlan(_ repo: String) throws -> AppPlan {
    let project = try XcodeProject.read(repo + "/Lantern.xcodeproj", repository: repo)
    return try AppPlan.make(project: project, appTarget: nil, repository: repo, androidKit: try AndroidKitInfo.read(androidKitRoot))
}

@Suite struct XcodeProjectReading {
    @Test func readsTargetsTheirFilesAndDependencies() throws {
        let project = try XcodeProject.read(fixture + "/Lantern.xcodeproj", repository: fixture)
        #expect(project.targets.map(\.name) == ["Lantern", "LanternKit", "LanternTests"])
        let app = try #require(project.targets.first { $0.name == "Lantern" })
        #expect(app.isApplication)
        #expect(app.swiftFiles == ["Lantern/AppDelegate.swift", "Lantern/ShelfViewController.swift"])
        let kit = try #require(project.targets.first { $0.name == "LanternKit" })
        #expect(app.dependencies == [kit.id])
        #expect(kit.isLibrary)
        #expect(project.closure(of: app).map(\.name) == ["LanternKit", "Lantern"])
    }

    @Test func buildSettingsComeFromTheXCConfigTheProjectAndTheTarget() throws {
        let project = try XcodeProject.read(fixture + "/Lantern.xcodeproj", repository: fixture)
        let app = try #require(project.targets.first { $0.name == "Lantern" })
        let kit = try #require(project.targets.first { $0.name == "LanternKit" })
        #expect(app.settings["PRODUCT_BUNDLE_IDENTIFIER"] == "com.example.lantern")
        #expect(app.settings["MARKETING_VERSION"] == "2.3")
        #expect(app.settings["SWIFT_VERSION"] == "5.0")
        #expect(kit.settings["SWIFT_VERSION"] == "6.0")
        // `$()` is how an .xcconfig writes `//` without starting a comment.
        #expect(app.settings["LANTERN_SERVER"] == "https://api.example.com")
        #expect(app.debugConditions == ["DEBUG", "LANTERN_APP"])
    }

    @Test func packageProductsKeepTheirRequirements() throws {
        let project = try XcodeProject.read(fixture + "/Lantern.xcodeproj", repository: fixture)
        let kit = try #require(project.targets.first { $0.name == "LanternKit" })
        #expect(kit.packageProducts.map(\.product) == ["Collections", "VendorAnalytics"])
        #expect(kit.packageProducts.first?.package == .remote(
            url: "https://github.com/apple/swift-collections.git",
            requirement: ["kind": "upToNextMajorVersion", "minimumVersion": "1.1.0"]))
    }

    @Test func synchronizedFoldersAndGeneratedInfoPlists() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("appsetup-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let repo = folder.path
        try FileManager.default.createDirectory(atPath: repo + "/Sources/Glow/Glow.xcodeproj", withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: repo + "/Sources/Glow/App", withIntermediateDirectories: true)
        try "import SwiftUI\n@main struct GlowApp: App { var body: some Scene { WindowGroup { Text(\"Hi\") } } }\n"
            .write(toFile: repo + "/Sources/Glow/App/GlowApp.swift", atomically: true, encoding: .utf8)
        try """
        { archiveVersion = 1; objectVersion = 77; rootObject = R;
          objects = {
            R = { isa = PBXProject; mainGroup = G; targets = (T); buildConfigurationList = PL; projectDirPath = ""; };
            G = { isa = PBXGroup; children = (S); sourceTree = "<group>"; };
            S = { isa = PBXFileSystemSynchronizedRootGroup; path = App; sourceTree = "<group>"; };
            T = { isa = PBXNativeTarget; name = Glow; productType = "com.apple.product-type.application";
                  buildConfigurationList = TL; buildPhases = (); dependencies = (); fileSystemSynchronizedGroups = (S); };
            PL = { isa = XCConfigurationList; buildConfigurations = (PR); };
            PR = { isa = XCBuildConfiguration; name = Release; buildSettings = { SWIFT_VERSION = 6.0; }; };
            TL = { isa = XCConfigurationList; buildConfigurations = (TR); };
            TR = { isa = XCBuildConfiguration; name = Release; buildSettings = {
                GENERATE_INFOPLIST_FILE = YES; PRODUCT_BUNDLE_IDENTIFIER = "org.example.glow";
                INFOPLIST_KEY_CFBundleDisplayName = "Glow Lamp"; INFOPLIST_KEY_NSMicrophoneUsageDescription = "Claps.";
                MARKETING_VERSION = 1.4.1; CURRENT_PROJECT_VERSION = 7; }; };
          };
        }
        """.write(toFile: repo + "/Sources/Glow/Glow.xcodeproj/project.pbxproj", atomically: true, encoding: .utf8)
        let project = try XcodeProject.read(repo + "/Sources/Glow/Glow.xcodeproj", repository: repo)
        #expect(project.projectDirectory == "Sources/Glow")
        #expect(project.targets.first?.synchronizedFolders == ["Sources/Glow/App"])
        let plan = try AppPlan.make(project: project, appTarget: nil, repository: repo, androidKit: try AndroidKitInfo.read(androidKitRoot))
        #expect(plan.app.folders == ["Sources/Glow/App"])
        #expect(plan.app.products.contains("SwiftUI"))
        #expect(plan.app.languageMode == 6)
        #expect(plan.label == "Glow Lamp")
        #expect(plan.versionName == "1.4.1")
        #expect(plan.versionCode == "7")
        #expect(plan.permissions.map(\.name).contains("android.permission.RECORD_AUDIO"))
        // Packaging fills the bundle identifier in from the manifest, so the copy keeps the reference.
        #expect(plan.generatedInfoPlist?["CFBundleIdentifier"] as? String == "$(PRODUCT_BUNDLE_IDENTIFIER)")
        #expect(plan.generatedInfoPlist?["NSMicrophoneUsageDescription"] as? String == "Claps.")
        #expect(plan.infoPlist == nil)
    }
}

@Suite struct BuildSettingValues {
    @Test func referencesExpandAndUnknownOnesStay() {
        let settings = ["A": "x", "B": "$(A)-y"]
        #expect(BuildSettings.expand("$(B)/${A}/$(C)", BuildSettings.resolve(settings)) == "x-y/x/$(C)")
        #expect(BuildSettings.expand("$(A:lower)", settings) == "x")
    }

    @Test func listsDropInherited() {
        #expect(BuildSettings.list("$(inherited) DEBUG \"FLAG_B\"") == ["DEBUG", "FLAG_B"])
    }
}

@Suite struct AndroidKitReading {
    @Test func productsAndTheModulesThatComeWithThem() throws {
        let info = try AndroidKitInfo.read(androidKitRoot)
        #expect(info.modules["UIKit"] == "UIKit")
        #expect(info.modules["os"] == "OSLog")
        #expect(info.modules["CoreGraphics"] == "UIKit")
        #expect(info.modules["UserNotificationsUI"] != nil)
    }

    @Test func playLibrariesKeepTheirCommentsAndCoordinates() {
        let text = """
        # Header.
        #
        # StoreKit: reviews.
        # bridge review com.example:review
        com.example:review:1.0
        # Push, in two
        # lines.
        # bridge messaging com.example:messaging
        com.example:messaging:2.0
        com.example:messaging-extra:2.0
        """
        let libraries = AndroidKitInfo.parsePlayLibraries(text)
        #expect(libraries["review"] == .init(bridge: "review", comment: ["StoreKit: reviews."], coordinates: ["com.example:review:1.0"]))
        #expect(libraries["messaging"]?.comment == ["Push, in two", "lines."])
        #expect(libraries["messaging"]?.coordinates == ["com.example:messaging:2.0", "com.example:messaging-extra:2.0"])
    }
}

@Suite struct PlanningTheAndroidBuild {
    @Test func modulesAreOrderedAndGetTheProductsTheyImport() throws {
        let plan = try lanternPlan(fixture)
        #expect(plan.modules.map(\.name) == ["LanternKit", "Lantern"])
        let kit = plan.modules[0]
        #expect(kit.products == ["OSLog", "ObjectiveC", "SwiftUI", "UIKit"])
        #expect(kit.standIns == ["VendorAnalytics"])
        #expect(kit.packageProducts.map(\.product) == ["Collections"])
        #expect(kit.languageMode == 6)
        #expect(plan.app.dependencies == ["LanternKit"])
        #expect(plan.app.conditions == ["LANTERN_APP"])
        #expect(plan.app.debugConditions == ["DEBUG"])
    }

    @Test func appleFrameworksAndroidKitLacksAreReportedNotStoodIn() throws {
        let plan = try lanternPlan(fixture)
        #expect(plan.missingFrameworks == ["CoreBluetooth": ["LanternKit"]])
        #expect(!plan.standIns.contains("CoreBluetooth"))
    }

    @Test func packagesThatMayNotBuildForAndroidAreCommentedOut() throws {
        let plan = try lanternPlan(fixture)
        #expect(plan.packages.map(\.identity) == ["swift-collections", "analytics-ios"])
        #expect(plan.packages.map(\.commentedOut) == [false, true])
    }

    @Test func theManifestComesFromTheInfoPlist() throws {
        let plan = try lanternPlan(fixture)
        #expect(plan.applicationID == "com.example.lantern")
        #expect(plan.versionName == "2.3")
        #expect(plan.versionCode == "41")
        #expect(plan.urlSchemes == ["lantern"])
        #expect(plan.queriedSchemes == ["maps"])
        let permissions = plan.permissions.map(\.name)
        #expect(permissions.contains("android.permission.CAMERA"))
        #expect(permissions.contains("android.permission.VIBRATE"))
        #expect(permissions.contains("android.permission.POST_NOTIFICATIONS"))
        #expect(!permissions.contains("android.permission.RECORD_AUDIO"))
        #expect(plan.infoPlistSettings.map(\.0) == ["LANTERN_SERVER"])
    }

    @Test func playLibrariesFollowWhatTheCodeUses() throws {
        let plan = try lanternPlan(fixture)
        #expect(plan.playLibraries.map(\.library.bridge) == ["review", "messaging"])
    }

    @Test func testTargetsAreLeftOut() throws {
        let plan = try lanternPlan(fixture)
        #expect(plan.skipped.map(\.target) == ["LanternTests"])
        #expect(plan.app.scan.interfaceBuilderDocuments == 1)
        #expect(plan.modules[0].scan.otherSwiftFiles == ["LanternKit/Old/Retired.swift"])
    }
}

@Suite struct WritingTheAndroidFolder {
    @Test func writesTheBuildAndLinksTheMigratedCopy() throws {
        try withFixtureCopy { repo in
            let plan = try lanternPlan(repo)
            var scaffold = Scaffold(templates: Templates(plan: plan, androidKitPath: "../../AndroidKit", repositoryName: "Lantern"),
                                    repository: repo, force: false, localSettings: [("ANDROIDKIT", "/opt/AndroidKit")])
            try scaffold.run()
            let fm = FileManager.default
            #expect(try fm.destinationOfSymbolicLink(atPath: repo + "/Android/Sources/LanternKit/Source") == "../../.generated/objc/LanternKit")
            #expect(fm.isExecutableFile(atPath: repo + "/Android/migrate.sh"))
            let package = try String(contentsOfFile: repo + "/Android/Package.swift", encoding: .utf8)
            #expect(package.contains(#".executableTarget("#))
            #expect(package.contains(#""Source/Old/Retired.swift""#))
            #expect(package.contains(#"standIn("VendorAnalytics")"#))
            #expect(package.contains(#"// .package(url: "https://example.com/vendor/analytics-ios.git", exact: "4.2.0"),"#))
            let manifest = try String(contentsOfFile: repo + "/Android/AndroidManifest.xml", encoding: .utf8)
            let xml = try XMLDocument(xmlString: manifest)
            #expect(try xml.nodes(forXPath: "/manifest/@package").first?.stringValue == "com.example.lantern")
            #expect(try xml.nodes(forXPath: "//provider/@android:authorities").first?.stringValue == "com.example.lantern.uikit.files")
            #expect(try xml.nodes(forXPath: "//activity/intent-filter/data/@android:scheme").map(\.stringValue) == ["lantern"])
            let generate = try String(contentsOfFile: repo + "/Android/generate.sh", encoding: .utf8)
            #expect(generate.contains(#"ib Lantern --swift-sources LanternKit="$here/.generated/objc/LanternKit""#))
            #expect(generate.contains("s|$(LANTERN_SERVER)|https://api.example.com|g"))
            let deps = try String(contentsOfFile: repo + "/Android/dependencies.txt", encoding: .utf8)
            #expect(deps.contains("com.google.android.play:review:"))
            #expect(try String(contentsOfFile: repo + "/Android/local.mk", encoding: .utf8).contains("ANDROIDKIT := /opt/AndroidKit"))
            #expect(fm.fileExists(atPath: repo + "/Android/StandIns/Sources/VendorAnalytics/VendorAnalytics.swift"))
            let report = try String(contentsOfFile: repo + "/Android/setup-report.md", encoding: .utf8)
            #expect(report.contains("**CoreBluetooth**, imported by LanternKit"))
        }
    }

    @Test func runningAgainKeepsEditsUnlessForced() throws {
        try withFixtureCopy { repo in
            let plan = try lanternPlan(repo)
            let templates = Templates(plan: plan, androidKitPath: "../../AndroidKit", repositoryName: "Lantern")
            var first = Scaffold(templates: templates, repository: repo, force: false)
            try first.run()
            let makefile = repo + "/Android/Makefile"
            try "# edited\n".write(toFile: makefile, atomically: true, encoding: .utf8)

            var second = Scaffold(templates: templates, repository: repo, force: false)
            try second.run()
            #expect(try String(contentsOfFile: makefile, encoding: .utf8) == "# edited\n")
            #expect(second.results.first { $0.path == "Android/Makefile" }?.outcome == .kept)
            // Only the report is written again.
            #expect(second.results.filter { $0.outcome != .kept }.map(\.path) == ["Android/setup-report.md"])

            var forced = Scaffold(templates: templates, repository: repo, force: true)
            try forced.run()
            #expect(try String(contentsOfFile: makefile, encoding: .utf8) == templates.makefile)
            #expect(forced.results.first { $0.path == "Android/Makefile" }?.outcome == .replaced)
        }
    }

    @Test func aFolderInTheWayOfALinkStopsTheSetup() throws {
        try withFixtureCopy { repo in
            let plan = try lanternPlan(repo)
            try FileManager.default.createDirectory(atPath: repo + "/Android/Sources/Lantern/Source", withIntermediateDirectories: true)
            var scaffold = Scaffold(templates: Templates(plan: plan, androidKitPath: "../../AndroidKit", repositoryName: "Lantern"),
                                    repository: repo, force: true)
            #expect(throws: SetupError.self) { try scaffold.run() }
        }
    }
}
