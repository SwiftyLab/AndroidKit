import AppSetupCore
import Foundation

// app-setup: writes an iOS app's Android/ folder, from its Xcode project, for AndroidKit.
//
//   app-setup --androidkit <AndroidKit folder> [--repo <app repository>] [--project <.xcodeproj>] [--app <target>]
//             [--ca-bundle <PEM file>] [--force]
//
// It reads the project's app target and the framework targets it depends on, scans their Swift for imports, and writes
// Android/: Package.swift, migrate.sh, generate.sh, AndroidManifest.xml, the Makefile, stand-ins for the modules that
// don't build for Android, and setup-report.md. Files already there are kept unless --force is given.
// Scripts/setup-app.sh runs it, after checking the toolchain.

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("app-setup: \(message)\n".utf8))
    exit(2)
}

var repository = FileManager.default.currentDirectoryPath
var androidKit: String?
var projectPath: String?
var appTarget: String?
var caBundle: String?
var force = false

var args = Array(CommandLine.arguments.dropFirst())
while !args.isEmpty {
    let option = args.removeFirst()
    func value() -> String {
        guard !args.isEmpty else { fail("\(option) needs a value") }
        return args.removeFirst()
    }
    switch option {
    case "--repo": repository = value()
    case "--androidkit": androidKit = value()
    case "--project": projectPath = value()
    case "--app": appTarget = value()
    case "--ca-bundle": caBundle = value()
    case "--force": force = true
    case "-h", "--help":
        print("usage: app-setup --androidkit <folder> [--repo <folder>] [--project <.xcodeproj>] [--app <target>] [--ca-bundle <pem>] [--force]")
        exit(0)
    default: fail("unknown option \(option)")
    }
}

func absolute(_ path: String) -> String {
    URL(fileURLWithPath: (path as NSString).expandingTildeInPath,
        relativeTo: URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)).standardizedFileURL.path
}

repository = absolute(repository)
guard let androidKit else { fail("--androidkit is needed: AndroidKit's folder") }
let kitPath = absolute(androidKit)

/// The Xcode projects in the repository, at the top or one folder down (not in dependencies' folders).
func findProjects() -> [String] {
    let fm = FileManager.default
    let skip: Set<String> = ["Pods", "Carthage", "DerivedData", ".build", "build", "Android", "node_modules", ".git"]
    var found: [String] = []
    func look(_ folder: String, depth: Int) {
        guard let items = try? fm.contentsOfDirectory(atPath: folder) else { return }
        for item in items.sorted() where !skip.contains(item) && !item.hasPrefix(".") {
            let path = (folder as NSString).appendingPathComponent(item)
            if item.hasSuffix(".xcodeproj") { found.append(path); continue }
            var isDir: ObjCBool = false
            if depth < 1, fm.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue { look(path, depth: depth + 1) }
        }
    }
    look(repository, depth: 0)
    return found
}

do {
    let info = try AndroidKitInfo.read(kitPath)
    var project: XcodeProject
    if let projectPath {
        project = try XcodeProject.read(absolute(projectPath), repository: repository)
    } else {
        let candidates = try findProjects().map { try XcodeProject.read($0, repository: repository) }
        let withApps = candidates.filter { p in p.targets.contains(where: \.isApplication) }
        guard !withApps.isEmpty else { fail("no Xcode project with an app target in \(repository): give one with --project") }
        if withApps.count > 1, appTarget == nil || withApps.filter({ $0.targets.contains { $0.name == appTarget } }).count != 1 {
            fail("more than one Xcode project has an app target (\(withApps.map(\.path).joined(separator: ", "))): pick one with --project")
        }
        project = withApps.count == 1 ? withApps[0] : withApps.first { $0.targets.contains { $0.name == appTarget } }!
    }
    let plan = try AppPlan.make(project: project, appTarget: appTarget, repository: repository, androidKit: info)
    let defaultKit = "../../AndroidKit"
    var local: [(String, String)] = []
    let resolvedDefault = URL(fileURLWithPath: defaultKit, relativeTo: URL(fileURLWithPath: repository + "/Android/", isDirectory: true)).standardizedFileURL.path
    if resolvedDefault != kitPath { local.append(("ANDROIDKIT", kitPath)) }
    if let caBundle { local.append(("CA_BUNDLE", absolute(caBundle))) }
    let templates = Templates(plan: plan, androidKitPath: defaultKit, repositoryName: (repository as NSString).lastPathComponent)
    var scaffold = Scaffold(templates: templates, repository: repository, force: force, localSettings: local)
    try scaffold.run()

    print("Android build for \(plan.app.xcodeTarget) (\(project.path)):")
    for m in plan.modules {
        let documents = m.scan.interfaceBuilderDocuments
        print("  \(m.name)\(m.isApp ? " (app)" : ""): \(m.scan.swiftFiles) Swift file\(m.scan.swiftFiles == 1 ? "" : "s"), "
              + "\(documents) storyboards and xibs")
    }
    if !plan.standIns.isEmpty { print("  stand-ins to write: \(plan.standIns.joined(separator: ", "))") }
    if !plan.missingFrameworks.isEmpty { print("  Apple frameworks AndroidKit lacks: \(plan.missingFrameworks.keys.sorted().joined(separator: ", "))") }
    let kept = scaffold.results.filter { $0.outcome == .kept }.count
    let written = scaffold.results.count - kept
    print("  \(written) written, \(kept) kept as they were\(kept > 0 && !force ? " (--force replaces them)" : "")")
    print("Report: Android/setup-report.md")
    // Scripts/setup-app.sh reads this line, for the first build.
    print("Lowest module: \(plan.modules.first!.name)")
} catch {
    fail("\(error)")
}
