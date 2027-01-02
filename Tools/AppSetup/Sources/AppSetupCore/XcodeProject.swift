import Foundation

/// What AppSetup reads from an Xcode project: its targets, their build settings, source folders and dependencies.
public struct XcodeProject {
    /// One native target.
    public struct Target: Equatable {
        public var id: String
        public var name: String
        /// `com.apple.product-type.application`, `.framework`, `.library.static`, …
        public var productType: String
        /// The Release configuration's build settings (the Debug one's where Release has none), with the project's and
        /// the `.xcconfig` files' under them, and `$(…)` references resolved where they can be.
        public var settings: [String: String]
        /// The Debug configuration's `SWIFT_ACTIVE_COMPILATION_CONDITIONS`, which usually add `DEBUG`.
        public var debugConditions: [String]
        /// The targets it depends on, by ID.
        public var dependencies: [String]
        /// Its Swift files, as paths relative to the repository.
        public var swiftFiles: [String]
        /// The folders Xcode 16's synchronized groups give it, relative to the repository.
        public var synchronizedFolders: [String]
        /// The Swift packages' products it links: (package, product).
        public var packageProducts: [(package: PackageReference, product: String)]

        public static func == (a: Target, b: Target) -> Bool { a.id == b.id }

        public var isApplication: Bool { productType == "com.apple.product-type.application" }
        public var isLibrary: Bool {
            ["com.apple.product-type.framework", "com.apple.product-type.library.static",
             "com.apple.product-type.library.dynamic"].contains(productType)
        }
        /// The module name Swift code imports it by.
        public var moduleName: String {
            XcodeProject.identifier(settings["PRODUCT_MODULE_NAME"] ?? settings["PRODUCT_NAME"] ?? name)
        }
    }

    /// A Swift package the project depends on.
    public enum PackageReference: Equatable, Hashable {
        /// A folder, relative to the repository.
        case local(path: String)
        /// A repository URL and its version requirement, as the project gives it.
        case remote(url: String, requirement: [String: String])

        public var displayName: String {
            switch self {
            case .local(let path): return (path as NSString).lastPathComponent
            case .remote(let url, _):
                var name = (url as NSString).lastPathComponent
                if name.hasSuffix(".git") { name.removeLast(4) }
                return name
            }
        }
    }

    public var path: String
    /// The folder the project's paths are relative to (the one holding the `.xcodeproj`), relative to the repository.
    public var projectDirectory: String
    public var targets: [Target]

    public func target(id: String) -> Target? { targets.first { $0.id == id } }

    /// The target and every target it depends on, directly or not, dependencies first.
    public func closure(of target: Target) -> [Target] {
        var seen: Set<String> = []
        var order: [Target] = []
        func visit(_ t: Target) {
            guard seen.insert(t.id).inserted else { return }
            for dep in t.dependencies { if let d = self.target(id: dep) { visit(d) } }
            order.append(t)
        }
        visit(target)
        return order
    }

    static func identifier(_ name: String) -> String {
        var result = String(name.map { $0.isLetter || $0.isNumber || $0 == "_" ? $0 : "_" })
        if let first = result.first, first.isNumber { result = "_" + result }
        return result.isEmpty ? "_" : result
    }
}

public struct SetupError: Error, CustomStringConvertible {
    public var description: String
    public init(_ description: String) { self.description = description }
}

extension XcodeProject {
    /// Reads `<project>.xcodeproj/project.pbxproj`. `repository` is the folder paths are reported relative to.
    public static func read(_ xcodeproj: String, repository: String) throws -> XcodeProject {
        let pbxproj = (xcodeproj as NSString).appendingPathComponent("project.pbxproj")
        guard let data = FileManager.default.contents(atPath: pbxproj) else { throw SetupError("Can't read \(pbxproj)") }
        guard let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let objects = plist["objects"] as? [String: [String: Any]],
              let rootID = plist["rootObject"] as? String, let root = objects[rootID] else {
            throw SetupError("\(pbxproj) isn't an Xcode project")
        }
        let repo = URL(fileURLWithPath: repository).standardizedFileURL.path
        let projectFolder = ((xcodeproj as NSString).deletingLastPathComponent as NSString)
            .appendingPathComponent(root["projectDirPath"] as? String ?? "")
        let projectDir = relative(URL(fileURLWithPath: projectFolder).standardizedFileURL.path, to: repo)
        let reader = Reader(objects: objects, repository: repo, projectDirectory: projectDir)
        let projectSettings = reader.configurations(root["buildConfigurationList"] as? String)
        var targets: [Target] = []
        for id in root["targets"] as? [String] ?? [] {
            guard let object = objects[id], object["isa"] as? String == "PBXNativeTarget" else { continue }
            targets.append(reader.target(id: id, object, projectSettings: projectSettings))
        }
        return XcodeProject(path: relative(xcodeproj, to: repo), projectDirectory: projectDir, targets: targets)
    }

    static func relative(_ path: String, to base: String) -> String {
        let full = URL(fileURLWithPath: path, relativeTo: URL(fileURLWithPath: base, isDirectory: true)).standardizedFileURL.path
        if full == base { return "" }
        if full.hasPrefix(base + "/") { return String(full.dropFirst(base.count + 1)) }
        return full
    }
}

/// Walks the objects of a project.pbxproj.
private struct Reader {
    let objects: [String: [String: Any]]
    let repository: String
    let projectDirectory: String
    /// Each group or file's parent group.
    let parents: [String: String]

    init(objects: [String: [String: Any]], repository: String, projectDirectory: String) {
        self.objects = objects
        self.repository = repository
        self.projectDirectory = projectDirectory
        var parents: [String: String] = [:]
        for (id, object) in objects {
            for child in object["children"] as? [String] ?? [] { parents[child] = id }
        }
        self.parents = parents
    }

    /// A file or group's path relative to the repository, or nil when it's outside the source tree Xcode resolves.
    func path(of id: String) -> String? {
        guard let object = objects[id] else { return nil }
        let own = object["path"] as? String ?? ""
        let base: String?
        switch object["sourceTree"] as? String ?? "<group>" {
        case "<group>": base = parents[id].map { path(of: $0) } ?? projectDirectory
        case "SOURCE_ROOT": base = projectDirectory
        case "<absolute>": return XcodeProject.relative(own, to: repository)
        default: return nil
        }
        guard let base else { return nil }
        let joined = base.isEmpty ? own : own.isEmpty ? base : base + "/" + own
        return joined.isEmpty ? "" : (joined as NSString).standardizingPath
    }

    /// The build settings of a configuration list's Release and Debug configurations.
    func configurations(_ listID: String?) -> (release: [String: Any], debug: [String: Any]) {
        guard let listID, let list = objects[listID] else { return ([:], [:]) }
        var byName: [String: [String: Any]] = [:]
        for id in list["buildConfigurations"] as? [String] ?? [] {
            guard let config = objects[id], let name = config["name"] as? String else { continue }
            var settings: [String: Any] = [:]
            if let ref = config["baseConfigurationReference"] as? String, let file = path(of: ref) {
                settings = XCConfig.read((repository as NSString).appendingPathComponent(file))
            }
            for (key, value) in config["buildSettings"] as? [String: Any] ?? [:] { settings[key] = value }
            byName[name] = settings
        }
        let release = byName["Release"] ?? byName[list["defaultConfigurationName"] as? String ?? ""] ?? byName.values.first ?? [:]
        return (release, byName["Debug"] ?? release)
    }

    func target(id: String, _ object: [String: Any],
                projectSettings: (release: [String: Any], debug: [String: Any])) -> XcodeProject.Target {
        let name = object["name"] as? String ?? id
        let own = configurations(object["buildConfigurationList"] as? String)
        let builtIn = ["TARGET_NAME": name, "PROJECT_DIR": "$(SRCROOT)", "SRCROOT": "$(SRCROOT)",
                       "PRODUCT_NAME": "$(TARGET_NAME)"]
        func merged(_ project: [String: Any], _ target: [String: Any]) -> [String: String] {
            var raw: [String: Any] = builtIn
            for (k, v) in project { raw[k] = v }
            for (k, v) in target { raw[k] = v }
            return BuildSettings.resolve(raw)
        }
        let release = merged(projectSettings.release, own.release)
        let debug = merged(projectSettings.debug, own.debug)

        var swiftFiles: [String] = []
        for phaseID in object["buildPhases"] as? [String] ?? [] {
            guard let phase = objects[phaseID], phase["isa"] as? String == "PBXSourcesBuildPhase" else { continue }
            for buildFile in phase["files"] as? [String] ?? [] {
                guard let ref = objects[buildFile]?["fileRef"] as? String, let file = path(of: ref),
                      file.hasSuffix(".swift") else { continue }
                swiftFiles.append(file)
            }
        }
        let synchronized = (object["fileSystemSynchronizedGroups"] as? [String] ?? []).compactMap { path(of: $0) }
        let dependencies = (object["dependencies"] as? [String] ?? []).compactMap { objects[$0]?["target"] as? String }
        var products: [(XcodeProject.PackageReference, String)] = []
        for id in object["packageProductDependencies"] as? [String] ?? [] {
            guard let dep = objects[id], let product = dep["productName"] as? String else { continue }
            guard let packageID = dep["package"] as? String, let package = objects[packageID] else { continue }
            switch package["isa"] as? String {
            case "XCLocalSwiftPackageReference":
                let rel = package["relativePath"] as? String ?? ""
                let full = projectDirectory.isEmpty ? rel : projectDirectory + "/" + rel
                products.append((.local(path: (full as NSString).standardizingPath), product))
            case "XCRemoteSwiftPackageReference":
                let requirement = (package["requirement"] as? [String: Any] ?? [:]).compactMapValues { $0 as? String }
                products.append((.remote(url: package["repositoryURL"] as? String ?? "", requirement: requirement), product))
            default: continue
            }
        }
        return XcodeProject.Target(
            id: id, name: name, productType: object["productType"] as? String ?? "",
            settings: release, debugConditions: BuildSettings.list(debug["SWIFT_ACTIVE_COMPILATION_CONDITIONS"]),
            dependencies: dependencies, swiftFiles: swiftFiles, synchronizedFolders: synchronized,
            packageProducts: products)
    }
}

/// Build settings: flattening lists, and resolving `$(NAME)` references among themselves.
public enum BuildSettings {
    static func resolve(_ raw: [String: Any]) -> [String: String] {
        var settings: [String: String] = [:]
        for (key, value) in raw {
            // A conditional setting (`KEY[sdk=iphoneos*]`) is left out: the unconditional one is what's wanted.
            guard !key.contains("[") else { continue }
            settings[key] = (value as? String) ?? (value as? [String])?.joined(separator: " ") ?? ""
        }
        for _ in 0..<4 {  // references to references, a few levels deep
            for (key, value) in settings where value.contains("$") {
                settings[key] = expand(value, settings, excluding: key)
            }
        }
        return settings
    }

    /// Replaces `$(NAME)` and `${NAME}` (with an optional `:modifier`, which is ignored) by their values.
    public static func expand(_ value: String, _ settings: [String: String], excluding: String? = nil) -> String {
        var result = ""
        var rest = Substring(value)
        while let dollar = rest.firstIndex(of: "$") {
            result += rest[..<dollar]
            let after = rest.index(after: dollar)
            guard after < rest.endIndex, rest[after] == "(" || rest[after] == "{" else {
                result.append("$"); rest = rest[after...]; continue
            }
            let close: Character = rest[after] == "(" ? ")" : "}"
            guard let end = rest[after...].firstIndex(of: close) else { result += rest[dollar...]; rest = ""; break }
            var name = String(rest[rest.index(after: after)..<end])
            if let colon = name.firstIndex(of: ":") { name = String(name[..<colon]) }
            if name == "inherited" || name.isEmpty {
                // Nothing under it to inherit once settings are merged; `$()` is xcconfig's way of writing `//`.
            } else if name != excluding, let replacement = settings[name] {
                result += replacement
            } else {
                result += rest[dollar...end]
            }
            rest = rest[rest.index(after: end)...]
        }
        result += rest
        return result.trimmingCharacters(in: .whitespaces)
    }

    /// A setting that holds a list: `A B "C D"`, without `$(inherited)`.
    public static func list(_ value: String?) -> [String] {
        guard let value else { return [] }
        return value.split(separator: " ").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\"")) }
            .filter { !$0.isEmpty && $0 != "$(inherited)" && !$0.hasPrefix("$(") }
    }
}

/// `.xcconfig` files: `KEY = VALUE` lines and `#include`s. Conditional keys and comments are left out.
enum XCConfig {
    static func read(_ path: String, depth: Int = 0) -> [String: Any] {
        guard depth < 8, let text = try? String(contentsOfFile: path, encoding: .utf8) else { return [:] }
        var settings: [String: Any] = [:]
        for rawLine in text.components(separatedBy: .newlines) {
            var line = rawLine
            if let comment = line.range(of: "//") { line = String(line[..<comment.lowerBound]) }
            line = line.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#include") {
                guard let open = line.firstIndex(of: "\""), let close = line.lastIndex(of: "\""), open < close else { continue }
                let name = String(line[line.index(after: open)..<close])
                let included = ((path as NSString).deletingLastPathComponent as NSString).appendingPathComponent(name)
                for (k, v) in read(included, depth: depth + 1) { settings[k] = v }
                continue
            }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = line[..<eq].trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty, !key.contains("[") else { continue }
            settings[key] = line[line.index(after: eq)...].trimmingCharacters(in: CharacterSet(charactersIn: " \t;"))
        }
        return settings
    }
}
