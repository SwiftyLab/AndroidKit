import Foundation

/// The Android build AppSetup writes for an app: its modules, what each depends on, and the app's manifest values.
public struct AppPlan {
    public struct Module {
        /// The Swift module name, which is also the SwiftPM target's.
        public var name: String
        /// The Xcode target it comes from.
        public var xcodeTarget: String
        public var isApp: Bool
        /// Its source folders, relative to the repository.
        public var folders: [String]
        /// The app's own modules it imports or depends on.
        public var dependencies: [String]
        /// AndroidKit's products it needs.
        public var products: [String]
        /// Stand-in modules it imports.
        public var standIns: [String]
        /// Swift packages' products: (package identity, product).
        public var packageProducts: [(package: String, product: String)]
        /// 5 or 6.
        public var languageMode: Int
        /// Compilation conditions for every configuration, and for debug builds only.
        public var conditions: [String]
        public var debugConditions: [String]
        public var scan: SourceScan
    }

    /// A Swift package the app's Xcode project depends on.
    public struct Package {
        /// The identity SwiftPM gives it (the last path component).
        public var identity: String
        /// `.package(…)`'s arguments.
        public var declaration: String
        /// Whether it's left commented out, because it may not build for Android.
        public var commentedOut: Bool
        public var reference: XcodeProject.PackageReference
    }

    public var packageName: String
    /// Dependencies first, the app last.
    public var modules: [Module]
    public var app: Module { modules.last! }
    public var standIns: [String]
    /// Imported Apple frameworks AndroidKit has no module for, with the modules that import them.
    public var missingFrameworks: [String: [String]]
    public var packages: [Package]
    public var applicationID: String
    public var versionName: String
    public var versionCode: String
    public var label: String
    public var urlSchemes: [String]
    public var queriedSchemes: [String]
    /// Android permissions, each with why it's there.
    public var permissions: [(name: String, reason: String, maxSdk: Int?)]
    /// `<queries>` intents beyond the schemes: (action, reason).
    public var queryActions: [(action: String, reason: String)]
    /// The Play library bridges to turn on, each with why.
    public var playLibraries: [(library: AndroidKitInfo.PlayLibrary, reason: String)]
    /// The app's Info.plist, relative to the repository, if it has one.
    public var infoPlist: String?
    /// The Info.plist to write when Xcode generates it from build settings (`GENERATE_INFOPLIST_FILE`).
    public var generatedInfoPlist: [String: Any]?
    /// Build settings the Info.plist refers to that BundlePacker doesn't fill in: (setting, value).
    public var infoPlistSettings: [(String, String)]
    /// Targets left out, with why.
    public var skipped: [(target: String, reason: String)]
    public var notes: [String]
}

extension AppPlan {
    /// Toolchain and Foundation modules: nothing to add for them.
    static let toolchain: Set<String> = [
        "Foundation", "Swift", "Dispatch", "Observation", "Synchronization", "XCTest", "Testing", "FoundationNetworking",
        "FoundationEssentials", "FoundationXML", "RegexBuilder", "Distributed", "_Concurrency", "_StringProcessing",
        "Darwin", "Glibc", "Android", "Bionic", "Cxx", "CxxStdlib", "simd",
    ]
    /// Apple frameworks, so an import AndroidKit lacks is reported as one rather than given a stand-in.
    static let appleFrameworks: Set<String> = [
        "ARKit", "AVFAudio", "AVRouting", "Accelerate", "AccessorySetupKit", "ActivityKit", "AdServices",
        "AppClip", "AssetsLibrary", "AudioToolbox", "AuthenticationServices", "BackgroundTasks", "BusinessChat",
        "CallKit", "CarPlay", "CloudKit", "ClockKit", "Contacts", "CoreAudio", "CoreBluetooth", "CoreHaptics",
        "CoreML", "CoreMotion", "CoreNFC", "CoreServices", "CoreVideo", "CryptoTokenKit", "ExtensionKit",
        "FamilyControls", "FileProvider", "GameController", "GameKit", "GroupActivities", "HealthKit", "HomeKit",
        "IdentityLookup", "ImageIO", "JavaScriptCore", "LiveCommunicationKit", "MediaPlayer", "Metal", "MetalKit",
        "MobileCoreServices", "ModelIO", "MultipeerConnectivity", "NaturalLanguage", "NearbyInteraction",
        "NetworkExtension", "NotificationCenter", "PDFKit", "PencilKit", "PushKit", "QuickLook",
        "QuickLookThumbnailing", "RealityKit", "ReplayKit", "SafetyKit", "SceneKit", "ScreenTime", "SensorKit",
        "ShazamKit", "SharedWithYou", "Social", "SoundAnalysis", "Speech", "SpriteKit", "SwiftData", "SystemConfiguration",
        "TipKit", "TVUIKit", "Translation", "VideoToolbox", "Vision", "VisionKit", "WatchConnectivity", "WeatherKit",
        "TabularData", "Charts", "MusicKit", "StoreKitTest", "OSLog", "os", "Combine", "UIKit", "SwiftUI", "MapKit",
    ]

    /// Works out the Android build for `appTarget` (or the project's only app) of `project`.
    public static func make(project: XcodeProject, appTarget: String?, repository: String,
                            androidKit: AndroidKitInfo) throws -> AppPlan {
        let apps = project.targets.filter(\.isApplication)
        let app: XcodeProject.Target
        if let appTarget {
            guard let found = project.targets.first(where: { $0.name == appTarget }) else {
                throw SetupError("\(project.path) has no target \(appTarget). Its targets: \(project.targets.map(\.name).joined(separator: ", "))")
            }
            app = found
        } else if apps.count == 1 {
            app = apps[0]
        } else if apps.isEmpty {
            throw SetupError("\(project.path) has no app target")
        } else {
            throw SetupError("\(project.path) has more than one app target (\(apps.map(\.name).joined(separator: ", "))): pick one with --app")
        }

        var skipped: [(String, String)] = []
        var notes: [String] = []
        var targets: [XcodeProject.Target] = []
        for t in project.closure(of: app) {
            if t == app || t.isLibrary { targets.append(t) } else { skipped.append((t.name, kind(of: t))) }
        }
        let inClosure = Set(targets.map(\.id))
        for t in project.targets where !inClosure.contains(t.id) && !skipped.contains(where: { $0.0 == t.name }) {
            skipped.append((t.name, t.isApplication ? "another app" : kind(of: t) + ", not a dependency of \(app.name)"))
        }

        // Swift packages.
        var packages: [Package] = []
        var productPackage: [String: String] = [:]
        for t in targets {
            for (reference, product) in t.packageProducts {
                let identity = reference.displayName
                productPackage[product] = identity
                guard !packages.contains(where: { $0.reference == reference }) else { continue }
                packages.append(package(reference))
            }
        }

        // Modules, and what each imports.
        let appModules = Dictionary(targets.map { ($0.moduleName, $0) }, uniquingKeysWith: { a, _ in a })
        var modules: [Module] = []
        var standIns: Set<String> = []
        var missing: [String: [String]] = [:]
        for t in targets {
            let folders = sourceFolders(t)
            if folders.isEmpty { notes.append("\(t.name) has no Swift files the setup could find: add its folder to Package.swift and migrate.sh by hand.") }
            let scan = SourceScan.scan(folders: folders, repository: repository,
                                       targetFiles: t.synchronizedFolders.isEmpty ? t.swiftFiles : nil)
            var products: Set<String> = ["UIKit", "ObjectiveC"]
            var deps: Set<String> = Set(t.dependencies.compactMap { id in targets.first { $0.id == id }?.moduleName })
            var moduleStandIns: Set<String> = []
            let packaged = Set(t.packageProducts.map(\.product))
            for module in scan.imports.keys where module != t.moduleName {
                if toolchain.contains(module) { continue }
                if appModules[module] != nil { deps.insert(module); continue }
                if let product = androidKit.modules[module] { products.insert(product); continue }
                if packaged.contains(module), let id = productPackage[module],
                   packages.first(where: { $0.identity == id })?.commentedOut == false { continue }
                if appleFrameworks.contains(module) || module.hasPrefix("_") {
                    missing[module, default: []].append(t.moduleName)
                    continue
                }
                moduleStandIns.insert(module)
            }
            standIns.formUnion(moduleStandIns)
            let settings = t.settings
            let all = BuildSettings.list(settings["SWIFT_ACTIVE_COMPILATION_CONDITIONS"])
            let swiftVersion = settings["SWIFT_VERSION"] ?? "5"
            modules.append(Module(
                name: t.moduleName, xcodeTarget: t.name, isApp: t == app, folders: folders,
                dependencies: deps.sorted(), products: products.sorted(), standIns: moduleStandIns.sorted(),
                packageProducts: t.packageProducts.compactMap { ref, product in
                    let p = packages.first { $0.reference == ref }
                    return p?.commentedOut == false ? (p!.identity, product) : nil
                },
                languageMode: swiftVersion.hasPrefix("6") ? 6 : 5,
                conditions: all, debugConditions: t.debugConditions.filter { !all.contains($0) }, scan: scan))
        }

        // The app's identity and Info.plist.
        let s = app.settings
        let infoPlistSetting = s["INFOPLIST_FILE"].map { stripSourceRoot($0) }.flatMap { $0.isEmpty ? nil : $0 }
        let infoPlistPath = infoPlistSetting.map { project.projectDirectory.isEmpty ? $0 : project.projectDirectory + "/" + $0 }
        var info: [String: Any] = [:]
        if let infoPlistPath,
           let data = FileManager.default.contents(atPath: (repository as NSString).appendingPathComponent(infoPlistPath)),
           let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            info = plist
        } else if let infoPlistPath {
            notes.append("\(infoPlistPath), the app's Info.plist, couldn't be read.")
        }
        var generated: [String: Any]?
        if s["GENERATE_INFOPLIST_FILE"] == "YES" {
            var keys: [String: Any] = [:]
            for (key, value) in s where key.hasPrefix("INFOPLIST_KEY_") {
                keys[String(key.dropFirst("INFOPLIST_KEY_".count))] = value
            }
            for (k, v) in info { keys[k] = v }
            for (k, v) in ["CFBundleIdentifier": "$(PRODUCT_BUNDLE_IDENTIFIER)", "CFBundleShortVersionString": "$(MARKETING_VERSION)",
                           "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)", "CFBundleExecutable": "$(EXECUTABLE_NAME)",
                           "CFBundleName": "$(PRODUCT_NAME)"] where keys[k] == nil { keys[k] = v }
            generated = keys.mapValues { resolvePlistValue($0, s) }
            info = keys
        }
        let filledByPacker: Set<String> = ["PRODUCT_BUNDLE_IDENTIFIER", "MARKETING_VERSION", "CURRENT_PROJECT_VERSION",
                                           "EXECUTABLE_NAME", "PRODUCT_NAME", "DEVELOPMENT_LANGUAGE", "PRODUCT_BUNDLE_PACKAGE_TYPE"]
        var infoSettings: [(String, String)] = []
        if generated == nil, let infoPlistPath,
           let text = try? String(contentsOfFile: (repository as NSString).appendingPathComponent(infoPlistPath), encoding: .utf8) {
            let reference = try! NSRegularExpression(pattern: #"\$[({]([A-Za-z_][A-Za-z0-9_]*)[)}]"#)
            var seen: Set<String> = []
            for match in reference.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let r = Range(match.range(at: 1), in: text) else { continue }
                let name = String(text[r])
                guard !filledByPacker.contains(name), seen.insert(name).inserted else { continue }
                if let value = s[name], !value.contains("$(") { infoSettings.append((name, value)) }
                else { notes.append("The Info.plist refers to $(\(name)), which the setup couldn't work out: it's left as it is.") }
            }
        }

        let applicationID = s["PRODUCT_BUNDLE_IDENTIFIER"].flatMap { $0.contains("$") ? nil : $0 } ?? "com.example.\(app.moduleName.lowercased())"
        if s["PRODUCT_BUNDLE_IDENTIFIER"] == nil || s["PRODUCT_BUNDLE_IDENTIFIER"]!.contains("$") {
            notes.append("The app's bundle identifier couldn't be worked out: the manifest uses \(applicationID). Change package= in AndroidManifest.xml and APP_ID in the Makefile.")
        }
        let versionName = plainValue(info["CFBundleShortVersionString"], s) ?? s["MARKETING_VERSION"] ?? "1.0"
        let build = plainValue(info["CFBundleVersion"], s) ?? s["CURRENT_PROJECT_VERSION"] ?? "1"
        let versionCode = build.allSatisfy(\.isNumber) && !build.isEmpty ? build : (build.split(separator: ".").first.map(String.init) ?? "1")
        let label = plainValue(info["CFBundleDisplayName"], s) ?? plainValue(info["CFBundleName"], s) ?? s["PRODUCT_NAME"] ?? app.name
        let schemes = ((info["CFBundleURLTypes"] as? [[String: Any]]) ?? []).flatMap { ($0["CFBundleURLSchemes"] as? [String]) ?? [] }
            .map { BuildSettings.expand($0, s) }.filter { !$0.contains("$") }
        let queried = (info["LSApplicationQueriesSchemes"] as? [String]) ?? []

        // Permissions and Play libraries.
        var imports: Set<String> = []
        var usage: [SourceScan.Usage: Int] = [:]
        for m in modules {
            imports.formUnion(m.scan.imports.keys)
            for (k, v) in m.scan.usage { usage[k, default: 0] += v }
        }
        let permissions = self.permissions(info: info, imports: imports, usage: usage)
        var queryActions: [(String, String)] = []
        if imports.contains("AdSupport") || imports.contains("AppTrackingTransparency") {
            queryActions.append(("com.google.android.gms.ads.identifier.service.START", "AdSupport: Google Play services' advertising ID service."))
        }
        if imports.contains("AVFoundation") {
            queryActions.append(("android.intent.action.TTS_SERVICE", "AVSpeechSynthesizer: the text-to-speech engines."))
        }
        var play: [(AndroidKitInfo.PlayLibrary, String)] = []
        func want(_ bridge: String, _ reason: String) {
            if let library = androidKit.playLibraries[bridge] { play.append((library, reason)) }
        }
        if imports.contains("StoreKit") {
            if usage[.reviewRequest] != nil { want("review", "StoreKit review requests (\(files(usage[.reviewRequest]!)))") }
            if usage[.purchases] != nil { want("billing", "StoreKit purchases (\(files(usage[.purchases]!)))") }
        }
        if imports.contains("PassKit") {
            if usage[.applePay] != nil { want("wallet", "Apple Pay (\(files(usage[.applePay]!)))") }
            if usage[.identityDocuments] != nil { want("credentials", "PassKit identity documents (\(files(usage[.identityDocuments]!)))") }
        }
        if imports.contains("DeviceCheck"), usage[.deviceCheck] != nil { want("integrity", "DeviceCheck (\(files(usage[.deviceCheck]!)))") }
        if imports.contains("DeclaredAgeRange") { want("agesignals", "DeclaredAgeRange") }
        if usage[.remoteNotifications] != nil {
            want("messaging", "remote notifications (\(files(usage[.remoteNotifications]!)))")
            notes.append("Remote notifications go through Firebase Cloud Messaging, which needs the app's Firebase project: see AndroidKit's docs/frameworks/usernotifications.md.")
        }

        for m in modules where !m.scan.otherSwiftFiles.isEmpty {
            notes.append("\(m.folders.joined(separator: ", ")) holds \(files(m.scan.otherSwiftFiles.count, "Swift file")) the \(m.xcodeTarget) target doesn't build. SwiftPM builds every file of a folder, so Package.swift excludes them.")
        }

        return AppPlan(
            packageName: XcodeProject.identifier(app.moduleName) + "Android", modules: modules, standIns: standIns.sorted(),
            missingFrameworks: missing.mapValues { Array(Set($0)).sorted() }, packages: packages,
            applicationID: applicationID, versionName: versionName, versionCode: versionCode, label: label,
            urlSchemes: Array(Set(schemes)).sorted(), queriedSchemes: queried, permissions: permissions,
            queryActions: queryActions, playLibraries: play, infoPlist: generated == nil ? infoPlistPath : nil,
            generatedInfoPlist: generated, infoPlistSettings: infoSettings, skipped: skipped, notes: notes)
    }

    static func files(_ n: Int, _ noun: String = "file") -> String { "\(n) \(noun)\(n == 1 ? "" : "s")" }

    static func kind(of t: XcodeProject.Target) -> String {
        let type = t.productType.replacingOccurrences(of: "com.apple.product-type.", with: "")
        switch type {
        case "bundle.unit-test", "bundle.ui-testing": return "a test target"
        case let x where x.hasPrefix("app-extension") || x.hasSuffix("extension"): return "an app extension"
        case let x where x.contains("watch"): return "a watchOS target"
        case "application.on-demand-install-capable": return "an App Clip"
        default: return "a \(type.isEmpty ? "target" : type) target"
        }
    }

    /// A target's source folders: its synchronized groups, or the folders that hold its Swift files.
    static func sourceFolders(_ t: XcodeProject.Target) -> [String] {
        if !t.synchronizedFolders.isEmpty { return t.synchronizedFolders }
        let dirs = t.swiftFiles.map { ($0 as NSString).deletingLastPathComponent }
        guard !dirs.isEmpty else { return [] }
        let common = commonFolder(dirs)
        if !common.isEmpty { return [common] }
        // Spread over the repository's top level: one folder per top-level folder.
        let groups = Dictionary(grouping: dirs) { $0.split(separator: "/").first.map(String.init) ?? "" }
        return groups.keys.sorted().compactMap { key in key.isEmpty ? nil : commonFolder(groups[key]!) }
    }

    static func commonFolder(_ paths: [String]) -> String {
        var common = paths[0].split(separator: "/").map(String.init)
        for path in paths.dropFirst() {
            let parts = path.split(separator: "/").map(String.init)
            var n = 0
            while n < common.count, n < parts.count, common[n] == parts[n] { n += 1 }
            common = Array(common.prefix(n))
        }
        return common.joined(separator: "/")
    }

    static func stripSourceRoot(_ path: String) -> String {
        for prefix in ["$(SRCROOT)/", "${SRCROOT}/", "$(PROJECT_DIR)/", "${PROJECT_DIR}/"] where path.hasPrefix(prefix) {
            return String(path.dropFirst(prefix.count))
        }
        return path
    }

    static func plainValue(_ value: Any?, _ settings: [String: String]) -> String? {
        guard let string = value as? String else { return nil }
        let expanded = BuildSettings.expand(string, settings)
        return expanded.isEmpty || expanded.contains("$") ? nil : expanded
    }

    static func resolvePlistValue(_ value: Any, _ settings: [String: String]) -> Any {
        let keep: Set<String> = ["PRODUCT_BUNDLE_IDENTIFIER", "MARKETING_VERSION", "CURRENT_PROJECT_VERSION", "EXECUTABLE_NAME", "PRODUCT_NAME"]
        switch value {
        case let string as String:
            // BundlePacker fills these in from the manifest, so they stay references.
            return BuildSettings.expand(string, settings.filter { !keep.contains($0.key) })
        case let array as [Any]: return array.map { resolvePlistValue($0, settings) }
        case let dictionary as [String: Any]: return dictionary.mapValues { resolvePlistValue($0, settings) }
        default: return value
        }
    }

    static func package(_ reference: XcodeProject.PackageReference) -> Package {
        switch reference {
        case .local(let path):
            return Package(identity: reference.displayName, declaration: #"path: "../\#(path)""#, commentedOut: false, reference: reference)
        case .remote(let url, let requirement):
            let version: String
            switch requirement["kind"] {
            case "upToNextMajorVersion": version = #"from: "\#(requirement["minimumVersion"] ?? "1.0.0")""#
            case "upToNextMinorVersion": version = #".upToNextMinor(from: "\#(requirement["minimumVersion"] ?? "1.0.0")")"#
            case "exactVersion": version = #"exact: "\#(requirement["version"] ?? "1.0.0")""#
            case "versionRange": version = #""\#(requirement["minimumVersion"] ?? "1.0.0")"..<"\#(requirement["maximumVersion"] ?? "2.0.0")""#
            case "branch": version = #"branch: "\#(requirement["branch"] ?? "main")""#
            case "revision": version = #"revision: "\#(requirement["revision"] ?? "")""#
            default: version = #"branch: "main""#
            }
            // Swift's own packages build for Android. Anything else may be an iOS SDK: it's left for the port to try.
            let known = ["github.com/apple/", "github.com/swiftlang/"].contains { url.lowercased().contains($0) }
            return Package(identity: reference.displayName, declaration: #"url: "\#(url)", \#(version)"#,
                           commentedOut: !known, reference: reference)
        }
    }

    static func permissions(info: [String: Any], imports: Set<String>, usage: [SourceScan.Usage: Int])
        -> [(name: String, reason: String, maxSdk: Int?)] {
        var result: [(String, String, Int?)] = []
        func add(_ names: [String], _ reason: String, maxSdk: Int? = nil) {
            for name in names where !result.contains(where: { $0.0 == name }) { result.append((name, reason, maxSdk)) }
        }
        add(["android.permission.INTERNET", "android.permission.ACCESS_NETWORK_STATE"], "The network: URLSession, web views, and NWPathMonitor.")
        if usage[.haptics] != nil { add(["android.permission.VIBRATE"], "UIFeedbackGenerator falls back to the vibrator.") }
        let keys = Set(info.keys)
        let location = ["NSLocationWhenInUseUsageDescription", "NSLocationAlwaysAndWhenInUseUsageDescription", "NSLocationAlwaysUsageDescription"]
        if !keys.isDisjoint(with: location) || imports.contains("CoreLocation") {
            add(["android.permission.ACCESS_COARSE_LOCATION", "android.permission.ACCESS_FINE_LOCATION"], "CoreLocation (NSLocationWhenInUseUsageDescription).")
        }
        if keys.contains("NSLocationAlwaysAndWhenInUseUsageDescription") || keys.contains("NSLocationAlwaysUsageDescription") {
            add(["android.permission.ACCESS_BACKGROUND_LOCATION"], "CoreLocation's Always authorization.")
        }
        if keys.contains("NSCameraUsageDescription") { add(["android.permission.CAMERA"], "The camera (NSCameraUsageDescription).") }
        if keys.contains("NSMicrophoneUsageDescription") { add(["android.permission.RECORD_AUDIO"], "The microphone (NSMicrophoneUsageDescription).") }
        if keys.contains("NSContactsUsageDescription") {
            add(["android.permission.READ_CONTACTS", "android.permission.WRITE_CONTACTS"], "Contacts (NSContactsUsageDescription).")
        }
        if !keys.isDisjoint(with: ["NSCalendarsUsageDescription", "NSCalendarsFullAccessUsageDescription", "NSCalendarsWriteOnlyAccessUsageDescription"]) {
            add(["android.permission.READ_CALENDAR", "android.permission.WRITE_CALENDAR"], "EventKit (NSCalendarsUsageDescription).")
        }
        if keys.contains("NSPhotoLibraryUsageDescription") {
            add(["android.permission.READ_MEDIA_IMAGES", "android.permission.READ_MEDIA_VIDEO",
                 "android.permission.READ_MEDIA_VISUAL_USER_SELECTED"], "The photo library (NSPhotoLibraryUsageDescription).")
            add(["android.permission.READ_EXTERNAL_STORAGE"], "The photo library, before Android 13.", maxSdk: 32)
        }
        if keys.contains("NSFaceIDUsageDescription") || imports.contains("LocalAuthentication") {
            add(["android.permission.USE_BIOMETRIC"], "LocalAuthentication's prompt (BiometricPrompt).")
        }
        if imports.contains("UserNotifications") || usage[.remoteNotifications] != nil {
            add(["android.permission.POST_NOTIFICATIONS"], "Posting notifications (asked for at run time).")
        }
        if keys.contains("NSUserTrackingUsageDescription") || imports.contains("AdSupport") || imports.contains("AppTrackingTransparency") {
            add(["com.google.android.gms.permission.AD_ID"], "AdSupport: Google Play services' advertising ID.")
        }
        if imports.contains("CoreTelephony") { add(["android.permission.READ_PHONE_STATE"], "CoreTelephony's call state.") }
        return result.map { (name: $0.0, reason: $0.1, maxSdk: $0.2) }
    }
}
