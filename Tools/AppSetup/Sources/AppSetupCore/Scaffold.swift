import Foundation

/// Writes the app's `Android/` folder. Files that are already there are kept unless `force` is set, so running the
/// setup again only adds what's missing.
public struct Scaffold {
    public var templates: Templates
    public var repository: String
    public var force: Bool
    /// Machine-specific Makefile settings for local.mk (ANDROIDKIT, CA_BUNDLE), written only when it's missing.
    public var localSettings: [(String, String)]

    public init(templates: Templates, repository: String, force: Bool, localSettings: [(String, String)] = []) {
        self.templates = templates
        self.repository = repository
        self.force = force
        self.localSettings = localSettings
    }

    public enum Outcome: String { case written, kept, replaced }

    /// What happened to each path, relative to the repository, in the order they were written.
    public private(set) var results: [(path: String, outcome: Outcome)] = []

    var android: String { (repository as NSString).appendingPathComponent("Android") }

    public mutating func run() throws {
        let plan = templates.plan
        try write(".gitignore", templates.gitignore)
        try write("Package.swift", templates.packageSwift)
        try write("migrate.sh", templates.migrateScript, executable: true)
        try write("generate.sh", templates.generateScript, executable: true)
        try write("AndroidManifest.xml", templates.manifest)
        try write("Makefile", templates.makefile)
        if let deps = templates.dependencies { try write("dependencies.txt", deps) }
        if let info = templates.generatedInfoPlist { try write("Info.plist", String(decoding: info, as: UTF8.self)) }
        if !plan.standIns.isEmpty {
            try write("StandIns/Package.swift", templates.standInsPackage)
            for s in plan.standIns { try write("StandIns/Sources/\(s)/\(s).swift", templates.standInSource(s)) }
        }
        for m in plan.modules {
            for link in templates.links(m) {
                let target = "../../.generated/objc" + (link.folder.isEmpty ? "" : "/" + link.folder)
                try symlink("Sources/\(m.name)/\(link.name)", to: target)
            }
        }
        if !localSettings.isEmpty {
            let text = "# This machine's settings for the Makefile. Git ignores this file.\n"
                + localSettings.map { "\($0.0) := \($0.1)" }.joined(separator: "\n") + "\n"
            try write("local.mk", text, overwrite: false)
        }
        try write("setup-report.md", Report(plan: plan, results: results).markdown, overwrite: true)
    }

    mutating func write(_ relative: String, _ text: String, executable: Bool = false, overwrite: Bool? = nil) throws {
        let path = (android as NSString).appendingPathComponent(relative)
        let fm = FileManager.default
        let exists = fm.fileExists(atPath: path)
        if exists, !(overwrite ?? force) {
            results.append(("Android/" + relative, .kept))
            return
        }
        try fm.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: URL(fileURLWithPath: path))
        if executable { try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path) }
        results.append(("Android/" + relative, exists ? .replaced : .written))
    }

    mutating func symlink(_ relative: String, to destination: String) throws {
        let path = (android as NSString).appendingPathComponent(relative)
        let fm = FileManager.default
        if let current = try? fm.destinationOfSymbolicLink(atPath: path) {
            if current == destination || !force { results.append(("Android/" + relative, .kept)); return }
            try fm.removeItem(atPath: path)
        } else if fm.fileExists(atPath: path) {
            throw SetupError("Android/\(relative) is there and isn't a symbolic link: move it away, and run the setup again")
        }
        try fm.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: path, withDestinationPath: destination)
        results.append(("Android/" + relative, .written))
    }
}

/// `Android/setup-report.md`: what the setup found and did, and what's left for the port, for the person and for
/// the porting skill, which starts from it.
public struct Report {
    public var plan: AppPlan
    public var results: [(path: String, outcome: Scaffold.Outcome)]

    public var markdown: String {
        var out: [String] = []
        out.append("# Android setup report")
        out.append("")
        out.append("Written by AndroidKit's app setup (Scripts/setup-app.sh) each time it runs. The porting skill")
        out.append("(port-ios-app-to-android) starts from it: phase 3's build setup is done, so the port goes on with phase 4.")
        out.append("")
        out.append("## App")
        out.append("")
        out.append("| | |")
        out.append("| --- | --- |")
        out.append("| Xcode target | \(plan.app.xcodeTarget) |")
        out.append("| Application ID | \(plan.applicationID) |")
        out.append("| Version | \(plan.versionName) (\(plan.versionCode)) |")
        out.append("| Label | \(plan.label) |")
        out.append("| URL schemes | \(plan.urlSchemes.isEmpty ? "none" : plan.urlSchemes.joined(separator: ", ")) |")
        out.append("| Info.plist | \(plan.infoPlist ?? (plan.generatedInfoPlist != nil ? "generated by Xcode: Android/Info.plist is a copy" : "none")) |")
        out.append("")
        out.append("## Modules")
        out.append("")
        out.append("Lowest first: build them in this order (`make build TARGET=<module>`).")
        out.append("")
        out.append("| Module | Folders | Swift files | Storyboards and xibs | Depends on | AndroidKit products | Stand-ins |")
        out.append("| --- | --- | --- | --- | --- | --- | --- |")
        for m in plan.modules {
            out.append("| \(m.name)\(m.isApp ? " (app)" : "") | \(m.folders.map { $0.isEmpty ? "." : $0 }.joined(separator: ", ")) | \(m.scan.swiftFiles) | \(m.scan.interfaceBuilderDocuments) | \(list(m.dependencies)) | \(list(m.products)) | \(list(m.standIns)) |")
        }
        out.append("")
        if !plan.standIns.isEmpty {
            out.append("## Stand-ins to write")
            out.append("")
            out.append("These modules don't build for Android. Each has an empty stand-in in Android/StandIns: declare the API the app")
            out.append("uses from it (the skill's references/third-party-sdks.md).")
            out.append("")
            for s in plan.standIns {
                let users = plan.modules.filter { $0.standIns.contains(s) }.map(\.name)
                out.append("- **\(s)**, imported by \(users.joined(separator: ", "))")
            }
            out.append("")
        }
        if !plan.missingFrameworks.isEmpty {
            out.append("## Apple frameworks AndroidKit doesn't have")
            out.append("")
            out.append("Put their use in `#if !os(Android)` with a fallback, or leave the feature out on Android.")
            out.append("")
            for (framework, users) in plan.missingFrameworks.sorted(by: { $0.key < $1.key }) {
                out.append("- **\(framework)**, imported by \(users.joined(separator: ", "))")
            }
            out.append("")
        }
        if !plan.packages.isEmpty {
            out.append("## Swift packages")
            out.append("")
            for p in plan.packages {
                out.append("- **\(p.identity)**: " + (p.commentedOut
                    ? "commented out in Package.swift, because it may not build for Android. Try it; if it doesn't build, its products need stand-ins."
                    : "in Package.swift."))
            }
            out.append("")
        }
        if !plan.playLibraries.isEmpty {
            out.append("## Google libraries")
            out.append("")
            out.append("Android/dependencies.txt lists them, and `make apk` packages them with AndroidKit's bridges:")
            out.append("")
            for (library, reason) in plan.playLibraries { out.append("- \(library.coordinates.joined(separator: ", ")): \(reason)") }
            out.append("")
        }
        out.append("## Manifest")
        out.append("")
        out.append("Permissions, from the Info.plist's usage descriptions and the frameworks the app imports:")
        out.append("")
        for p in plan.permissions { out.append("- `\(p.name)`: \(p.reason)") }
        out.append("")
        if !plan.skipped.isEmpty {
            out.append("## Targets left out")
            out.append("")
            for (target, reason) in plan.skipped { out.append("- \(target): \(reason)") }
            out.append("")
        }
        out.append("## Next steps")
        out.append("")
        out.append("1. `make -C Android generate`: migrates the Swift and compiles the storyboards and xibs. Read the findings in")
        out.append("   Android/.generated/objc-migrate.log (phase 4 of the skill).")
        if plan.modules.contains(where: { $0.scan.interfaceBuilderDocuments > 0 }) {
            out.append("2. Call `AndroidInterfaceBuilder.registerAll()` once, under `#if os(Android)`, at the top of the app delegate's")
            out.append("   `application(_:willFinishLaunchingWithOptions:)`: before anything loads a nib or storyboard, the main one")
            out.append("   included, which loads just after it (phase 5).")
        }
        out.append("\(plan.modules.contains(where: { $0.scan.interfaceBuilderDocuments > 0 }) ? 3 : 2). `make -C Android build TARGET=\(plan.modules.first!.name)`, then each module above in order (phase 6).")
        out.append("")
        if !plan.notes.isEmpty {
            out.append("## Notes")
            out.append("")
            for n in plan.notes { out.append("- \(n)") }
            out.append("")
        }
        out.append("## Files")
        out.append("")
        for (path, outcome) in results { out.append("- \(path): \(outcome.rawValue)") }
        out.append("")
        return out.joined(separator: "\n")
    }

    func list(_ items: [String]) -> String { items.isEmpty ? "" : items.joined(separator: ", ") }
}
