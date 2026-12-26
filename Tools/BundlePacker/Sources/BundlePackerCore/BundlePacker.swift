import Foundation

/// Packs an app's iOS resources into a folder of APK assets.
///
/// The output, under the assets folder:
/// - `AndroidKit/Bundle/`: the app's main bundle as iOS would have it, flattened as Xcode copies resources: the
///   `Info.plist`, every `.lproj` folder, `.bundle` folders (and SwiftPM's `.resources` bundles) and other files. AndroidKit copies it out at launch and
///   makes it `Bundle.main`. `.lproj` folders of the same name from several resource folders (an app and its
///   frameworks each have `en.lproj`) become one, and their string tables of the same name one table.
/// - `AndroidKit/Bundle.index`: the list of those files, with a key that changes when any of them does.
/// - each asset catalog, as `<Name>.xcassets/` (renamed `<Name>-2.xcassets` and so on when names repeat), listed in
///   `xcassets.txt`, where UIKit's `UIImage(named:)`, `UIColor(named:)` and `NSDataAsset` look for them.
public struct BundlePacker {
    public struct Options {
        /// The app's iOS `Info.plist`, if any.
        public var infoPlist: String?
        /// The Android application ID: the bundle identifier when the `Info.plist` has none.
        public var bundleIdentifier: String?
        /// The APK's `versionName` and `versionCode`: they replace `CFBundleShortVersionString` and `CFBundleVersion`
        /// (except a dotted `CFBundleVersion` the Info.plist gives, which a versionCode can't express).
        public var versionName: String?
        public var versionCode: String?
        /// The app's label: the bundle's name when the `Info.plist` has none.
        public var displayName: String?

        public init(infoPlist: String? = nil, bundleIdentifier: String? = nil, versionName: String? = nil,
                    versionCode: String? = nil, displayName: String? = nil) {
            self.infoPlist = infoPlist
            self.bundleIdentifier = bundleIdentifier
            self.versionName = versionName
            self.versionCode = versionCode
            self.displayName = displayName
        }
    }

    public struct PackError: Error, CustomStringConvertible {
        public var description: String
        init(_ description: String) { self.description = description }
    }

    /// What was packed.
    public struct Summary: Equatable {
        public var files = 0
        public var localizations: [String] = []
        public var catalogs: [String] = []
    }

    public let options: Options
    /// Things the app should know about: resources left out, names that clash, keys that differ between tables.
    public private(set) var warnings: [String] = []

    public init(options: Options = Options()) {
        self.options = options
    }

    static let bundleFolder = "AndroidKit/Bundle"
    static let indexFile = "AndroidKit/Bundle.index"
    static let indexHeader = "AndroidKit bundle 1"

    /// Files that are code or project files rather than resources.
    static let ignoredExtensions: Set<String> = [
        "swift", "h", "m", "mm", "c", "cc", "cpp", "hpp", "s", "md", "markdown", "xcconfig", "entitlements", "modulemap",
        "pbxproj", "xcscheme", "xctestplan", "yml", "yaml", "rb", "py", "sh", "docc", "plist-template",
    ]
    /// Folders that hold no resources (build output, projects, binary frameworks).
    static let ignoredFolderExtensions: Set<String> = [
        "xcodeproj", "xcworkspace", "framework", "xcframework", "playground", "docc", "build", "git", "swiftpm",
    ]
    /// Resources that need compiling Android doesn't have, by extension, with why they're left out.
    static let unsupported: [String: String] = [
        "storyboard": "Interface Builder files aren't loaded on Android",
        "xib": "Interface Builder files aren't loaded on Android",
        "xcstrings": "String Catalogs aren't compiled: export them to .strings and .stringsdict files",
        "intentdefinition": "intent definitions aren't compiled",
        "metal": "Metal shaders don't run on Android",
    ]

    // MARK: Collecting

    private struct Sources {
        var catalogs: [(name: String, path: String)] = []
        /// lproj name → file path within it → source files, in order.
        var localized: [String: [String: [String]]] = [:]
        /// Bundle path → source files, in order.
        var loose: [String: [String]] = [:]
    }

    private mutating func collect(_ resources: [String]) throws -> Sources {
        var sources = Sources()
        let manager = FileManager.default
        func visit(_ path: String, isTopLevel: Bool) throws {
            var isFolder: ObjCBool = false
            guard manager.fileExists(atPath: path, isDirectory: &isFolder) else {
                throw PackError("No resource at \(path)")
            }
            let name = (path as NSString).lastPathComponent
            let ext = (name as NSString).pathExtension.lowercased()
            if name.hasPrefix(".") {
                // Hidden files never reach the APK (see Android/gradle/build.gradle.kts), so they aren't listed.
                if isTopLevel && !isFolder.boolValue { warnings.append("Left out \(path): hidden files aren't packaged") }
                if !isTopLevel || !isFolder.boolValue { return }
            }
            if let reason = Self.unsupported[ext] {
                warnings.append("Left out \(path): \(reason)")
                return
            }
            if isFolder.boolValue {
                switch ext {
                case "xcassets":
                    sources.catalogs.append((String(name.dropLast(".xcassets".count)), path))
                case "lproj":
                    let lproj = String(name.dropLast(".lproj".count))
                    for file in try files(in: path) {
                        let fileExt = (file as NSString).pathExtension.lowercased()
                        if let reason = Self.unsupported[fileExt] {
                            warnings.append("Left out \(path)/\(file): \(reason)")
                            continue
                        }
                        sources.localized[lproj, default: [:]][file, default: []].append(path + "/" + file)
                    }
                // `.resources` folders are SwiftPM's resource bundles: `Bundle.module` looks for them in the main
                // bundle's folder, by name. Core Data models are copied as they are: AndroidKit's CoreData reads
                // their XML rather than a compiled `.momd`.
                case "bundle", "resources", "xcdatamodeld", "xcdatamodel":
                    for file in try files(in: path) { sources.loose[name + "/" + file, default: []].append(path + "/" + file) }
                default:
                    if !isTopLevel && Self.ignoredFolderExtensions.contains(ext) { return }
                    for child in try manager.contentsOfDirectory(atPath: path).sorted() {
                        try visit(path + "/" + child, isTopLevel: false)
                    }
                }
            } else {
                if Self.ignoredExtensions.contains(ext) { return }
                // An Info.plist found among the resources is a target's; the app's comes from Options.infoPlist.
                if !isTopLevel && name == "Info.plist" { return }
                sources.loose[name, default: []].append(path)
            }
        }
        for resource in resources { try visit(resource, isTopLevel: true) }
        return sources
    }

    /// The files under `folder`, as paths relative to it, without hidden ones.
    private func files(in folder: String) throws -> [String] {
        guard let walker = FileManager.default.enumerator(atPath: folder) else { throw PackError("Can't read \(folder)") }
        var result: [String] = []
        while let next = walker.nextObject() as? String {
            if (next as NSString).pathComponents.contains(where: { $0.hasPrefix(".") }) { continue }
            var isFolder: ObjCBool = false
            if FileManager.default.fileExists(atPath: folder + "/" + next, isDirectory: &isFolder), !isFolder.boolValue {
                result.append(next)
            }
        }
        return result.sorted()
    }

    /// Where a catalog's file goes in the packed catalog: as in the catalog Xcode compiles, a folder that isn't an
    /// asset (a group, `Tab bar/icon.imageset`) adds nothing to its assets' names unless its Contents.json says
    /// `"provides-namespace": true` (`Flags/us.imageset` is named `Flags/us`). So group folders are left out of the
    /// path, which is where UIKit looks an asset up by its name. A group's own Contents.json is dropped (nil).
    func catalogPath(_ file: String, in catalog: String) -> String? {
        let components = (file as NSString).pathComponents
        var kept: [String] = []
        var folder = catalog
        var inAsset = false, inGroup = false
        for component in components.dropLast() {
            folder += "/" + component
            if inAsset || !(component as NSString).pathExtension.isEmpty {
                inAsset = true
                kept.append(component)
            } else {
                inGroup = !providesNamespace(folder)
                if !inGroup { kept.append(component) }
            }
        }
        let name = components.last ?? file
        if !inAsset, inGroup, name == "Contents.json" { return nil }
        return (kept + [name]).joined(separator: "/")
    }

    private func providesNamespace(_ folder: String) -> Bool {
        guard let data = FileManager.default.contents(atPath: folder + "/Contents.json"),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let properties = object["properties"] as? [String: Any] else { return false }
        return properties["provides-namespace"] as? Bool == true
    }

    // MARK: Packing

    /// Packs `resources` (folders to search, `.lproj` and `.xcassets` folders, or single files; earlier ones win
    /// when names clash) into the assets folder `assets`, replacing what an earlier run put there.
    public mutating func pack(resources: [String], into assets: String) throws -> Summary {
        let manager = FileManager.default
        let sources = try collect(resources)
        let bundle = assets + "/" + Self.bundleFolder
        try? manager.removeItem(atPath: bundle)
        try manager.createDirectory(atPath: bundle, withIntermediateDirectories: true)
        var written: [String] = []
        var summary = Summary()

        func write(_ data: Data, _ path: String) throws {
            let target = bundle + "/" + path
            try manager.createDirectory(atPath: (target as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
            guard manager.createFile(atPath: target, contents: data) else { throw PackError("Can't write \(target)") }
            written.append(path)
        }
        func firstOf(_ files: [String], as path: String) throws -> Data {
            guard let first = manager.contents(atPath: files[0]) else { throw PackError("Can't read \(files[0])") }
            for other in files.dropFirst() where manager.contents(atPath: other) != first {
                warnings.append("\(path): kept \(files[0]), not \(other)")
            }
            return first
        }

        for (path, files) in sources.loose.sorted(by: { $0.key < $1.key }) {
            if path == "Info.plist" { warnings.append("Left out \(files[0]): pass the app's Info.plist as the Info.plist"); continue }
            try write(try firstOf(files, as: path), path)
        }

        for (lproj, entries) in sources.localized.sorted(by: { $0.key < $1.key }) {
            summary.localizations.append(lproj)
            // String tables: a table's .strings files and its .stringsdict files make one .strings table.
            var tables: [String: (strings: [String], dicts: [String])] = [:]
            for (file, paths) in entries {
                let ext = (file as NSString).pathExtension.lowercased()
                let table = (file as NSString).deletingPathExtension
                if ext == "strings" { tables[table, default: ([], [])].strings += paths }
                else if ext == "stringsdict" { tables[table, default: ([], [])].dicts += paths }
                else { try write(try firstOf(paths, as: "\(lproj).lproj/\(file)"), "\(lproj).lproj/\(file)") }
            }
            for (table, files) in tables.sorted(by: { $0.key < $1.key }) {
                let name = "\(lproj).lproj/\(table).strings"
                var merged: [String: String] = [:]
                var origin: [String: String] = [:]
                func add(_ entries: [String: String], from path: String, overriding: Bool) {
                    for (key, value) in entries.sorted(by: { $0.key < $1.key }) {
                        if let existing = merged[key], existing != value, !overriding {
                            warnings.append("\(name): \"\(key)\" from \(origin[key]!) kept, not the one in \(path)")
                            continue
                        }
                        merged[key] = value
                        origin[key] = path
                    }
                }
                for path in files.strings { add(try Self.readStrings(path), from: path, overriding: false) }
                // As Foundation does on iOS, a key in the .stringsdict wins over the same key in the .strings.
                var fromDicts: [String: String] = [:]
                var rules: [String: [String: Any]] = [:]
                for path in files.dicts {
                    var undefined: [String] = []
                    var entries: [String: [String: Any]] = [:]
                    for (key, value) in try Self.flattenStringsdict(path, undefined: &undefined, entries: &entries)
                    where fromDicts[key] == nil {
                        fromDicts[key] = value
                        rules[key] = entries[key]
                    }
                    for problem in undefined { warnings.append("\(path): \(problem)") }
                }
                add(fromDicts, from: files.dicts.first ?? "", overriding: true)
                try write(try PropertyListSerialization.data(fromPropertyList: merged, format: .xml, options: 0), name)
                // The table keeps each entry's "other" form, so Foundation's lookups work; the rules go beside it,
                // by that form, for AndroidKit's formatting to pick the form a number needs (see `pluralsExtension`).
                var plurals: [String: [String: Any]] = [:]
                for (key, entry) in rules.sorted(by: { $0.key < $1.key }) {
                    guard let format = merged[key] else { continue }
                    if let other = plurals[format] {
                        if !NSDictionary(dictionary: other).isEqual(to: entry) {
                            warnings.append("\(name): \"\(key)\" has the same \"other\" form as another plural entry, \"\(format)\", and different rules: the other's are used for both")
                        }
                        continue
                    }
                    plurals[format] = entry
                }
                if !plurals.isEmpty {
                    try write(try PropertyListSerialization.data(fromPropertyList: plurals, format: .xml, options: 0),
                              "\(lproj).lproj/\(table).\(Self.pluralsExtension)")
                }
            }
        }

        try write(try infoPlist(), "Info.plist")

        // Asset catalogs, each a folder of its own in the assets.
        var catalogNames: [String] = []
        for catalog in sources.catalogs {
            var name = catalog.name + ".xcassets"
            var number = 2
            while catalogNames.contains(name) {
                name = "\(catalog.name)-\(number).xcassets"
                number += 1
            }
            let target = assets + "/" + name
            try? manager.removeItem(atPath: target)
            try manager.createDirectory(atPath: target, withIntermediateDirectories: true)
            for file in try files(in: catalog.path) {
                guard let path = catalogPath(file, in: catalog.path) else { continue }
                let destination = target + "/" + path
                try manager.createDirectory(atPath: (destination as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
                try manager.copyItem(atPath: catalog.path + "/" + file, toPath: destination)
            }
            catalogNames.append(name)
        }
        if !catalogNames.isEmpty {
            try Data((catalogNames.joined(separator: "\n") + "\n").utf8).write(to: URL(fileURLWithPath: assets + "/xcassets.txt"))
        }
        summary.catalogs = catalogNames

        written.sort()
        var hash = FNV1a()
        for path in written {
            hash.add(Array(path.utf8))
            hash.add([0])
            hash.add(Array(manager.contents(atPath: bundle + "/" + path) ?? Data()))
            hash.add([0])
        }
        let index = ([Self.indexHeader, String(hash.value, radix: 16)] + written).joined(separator: "\n") + "\n"
        try Data(index.utf8).write(to: URL(fileURLWithPath: assets + "/" + Self.indexFile))
        summary.files = written.count
        return summary
    }

    // MARK: Info.plist

    /// The bundle's Info.plist: the app's, with Xcode's build settings that matter here filled in, and the APK's
    /// identity where it has none of its own.
    func infoPlist() throws -> Data {
        var info: [String: Any] = [:]
        if let path = options.infoPlist {
            guard let data = FileManager.default.contents(atPath: path),
                  let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
                throw PackError("\(path) isn't a property list of keys and values")
            }
            info = plist
        }
        let settings: [String: String] = [
            "PRODUCT_BUNDLE_IDENTIFIER": options.bundleIdentifier ?? "",
            "MARKETING_VERSION": options.versionName ?? "",
            "CURRENT_PROJECT_VERSION": options.versionCode ?? "",
            "EXECUTABLE_NAME": "main",
            "PRODUCT_NAME": options.displayName ?? "",
            "DEVELOPMENT_LANGUAGE": "en",
            "PRODUCT_BUNDLE_PACKAGE_TYPE": "APPL",
        ]
        func resolve(_ value: Any) -> Any {
            switch value {
            case let string as String:
                var result = string
                for (setting, replacement) in settings where !replacement.isEmpty {
                    result = result.replacingOccurrences(of: "$(\(setting))", with: replacement)
                        .replacingOccurrences(of: "${\(setting)}", with: replacement)
                }
                return result
            case let array as [Any]: return array.map(resolve)
            case let dictionary as [String: Any]: return dictionary.mapValues(resolve)
            default: return value
            }
        }
        info = info.mapValues(resolve)
        func isUnset(_ key: String) -> Bool { (info[key] as? String).map { $0.isEmpty || $0.contains("$(") || $0.contains("${") } ?? true }
        if isUnset("CFBundleIdentifier"), let id = options.bundleIdentifier { info["CFBundleIdentifier"] = id }
        if let name = options.versionName { info["CFBundleShortVersionString"] = name }
        // iOS's build version may be dotted (27.1.0.0), which Android's versionCode (one integer) can't be: an
        // Info.plist that gives one keeps it, as the server or the app may read it. Otherwise the versionCode wins.
        let ownBuild = isUnset("CFBundleVersion") ? nil : info["CFBundleVersion"] as? String
        if let code = options.versionCode, !(ownBuild?.contains(".") ?? false) { info["CFBundleVersion"] = code }
        if isUnset("CFBundleName"), let name = options.displayName { info["CFBundleName"] = name }
        if isUnset("CFBundleDevelopmentRegion") { info["CFBundleDevelopmentRegion"] = "en" }
        info["CFBundleExecutable"] = "main"
        if isUnset("CFBundlePackageType") { info["CFBundlePackageType"] = "APPL" }
        return try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
    }

    // MARK: String tables

    /// A `.strings` file's keys and values (in UTF-8 or UTF-16, text or a compiled property list).
    static func readStrings(_ path: String) throws -> [String: String] {
        guard let data = FileManager.default.contents(atPath: path) else { throw PackError("Can't read \(path)") }
        if data.isEmpty { return [:] }
        do {
            guard let table = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
                throw PackError("\(path) isn't a table of strings")
            }
            return table.compactMapValues { $0 as? String }
        } catch let error as PackError {
            throw error
        } catch {
            throw PackError("\(path) isn't a valid .strings file: \(error)")
        }
    }

    /// The extension of the file, beside each localization's `.strings` table, that holds the table's `.stringsdict`
    /// rules by their entries' packed format: `[format: entry]`, each entry as the `.stringsdict` had it. Foundation
    /// leaves the file alone; UIKitFoundationShims' `_LocalizedPlurals` reads it.
    public static let pluralsExtension = "androidkit-plurals"

    /// A `.stringsdict` file's entries as plain format strings, with each plural variable's "other" form, so lookups
    /// work on Android's Foundation, which doesn't apply plural rules: on Linux and Android, looking up a key of a
    /// `.stringsdict` crashes in Foundation.
    /// `undefined` gets a line for each `%#@name@` whose rule the entry lacks: those are kept as they are.
    static func flattenStringsdict(_ path: String, undefined: inout [String]) throws -> [String: String] {
        var entries: [String: [String: Any]] = [:]
        return try flattenStringsdict(path, undefined: &undefined, entries: &entries)
    }

    /// `flattenStringsdict`, adding to `entries` each entry that has rules, by key.
    static func flattenStringsdict(_ path: String, undefined: inout [String],
                                   entries: inout [String: [String: Any]]) throws -> [String: String] {
        guard let data = FileManager.default.contents(atPath: path),
              let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            throw PackError("\(path) isn't a valid .stringsdict file")
        }
        var result: [String: String] = [:]
        for (key, value) in plist {
            if let entry = value as? [String: Any] {
                var names: [String] = []
                if let flat = flatten(entry, undefined: &names) {
                    result[key] = flat
                    entries[key] = entry
                }
                for name in names { undefined.append("\"\(key)\" has no rule for %#@\(name)@, so it's kept as it is") }
            }
            else if let string = value as? String { result[key] = string }
        }
        return result
    }

    private static let variable = try! NSRegularExpression(pattern: "%(\\d+\\$)?#@([A-Za-z0-9_]+)@")
    private static let specifier = try! NSRegularExpression(pattern: "%(?!%)(\\d+\\$)?[-+ #0']*\\d*(\\.\\d+)?(hh|h|ll|l|q|z|t|j|L)?[diouxXeEfFgGcsSp@aA]")

    /// One `.stringsdict` entry as a format string: `NSStringLocalizedFormatKey` with each `%#@name@` replaced by
    /// that variable's "other" form (a width rule's widest form). A variable given a position (`%2$#@name@`) passes it
    /// on to its form's specifier.
    static func flatten(_ entry: [String: Any]) -> String? {
        var undefined: [String] = []
        return flatten(entry, undefined: &undefined)
    }

    /// `flatten`, adding to `undefined` the variables whose rule the entry lacks. Their `%#@name@` stays in the
    /// string, rather than going and moving the arguments after it.
    static func flatten(_ entry: [String: Any], depth: Int = 0, undefined: inout [String]) -> String? {
        if let widths = entry["NSStringVariableWidthRuleType"] as? [String: Any] {
            return widths.compactMap { key, value in Int(key).map { ($0, value as? String) } }.max { $0.0 < $1.0 }?.1
        }
        guard let format = entry["NSStringLocalizedFormatKey"] as? String else { return nil }
        return substitute(format, entry, depth: depth, undefined: &undefined)
    }

    private static func substitute(_ format: String, _ entry: [String: Any], depth: Int,
                                   undefined: inout [String]) -> String {
        guard depth < 4 else { return format }
        let text = format as NSString
        var result = ""
        var last = 0
        for match in variable.matches(in: format, range: NSRange(location: 0, length: text.length)) {
            result += text.substring(with: NSRange(location: last, length: match.range.location - last))
            last = match.range.location + match.range.length
            let name = text.substring(with: match.range(at: 2))
            guard let rule = entry[name] as? [String: Any] else {
                result += text.substring(with: match.range)
                if !undefined.contains(name) { undefined.append(name) }
                continue
            }
            var form = rule["other"] as? String ?? rule["many"] as? String ?? rule["few"] as? String
                ?? rule["two"] as? String ?? rule["one"] as? String ?? rule["zero"] as? String ?? ""
            form = substitute(form, entry, depth: depth + 1, undefined: &undefined)
            if match.range(at: 1).location != NSNotFound {
                let position = text.substring(with: match.range(at: 1))
                let formText = form as NSString
                if let spec = specifier.firstMatch(in: form, range: NSRange(location: 0, length: formText.length)),
                   spec.range(at: 1).location == NSNotFound {
                    form = formText.replacingCharacters(in: NSRange(location: spec.range.location + 1, length: 0), with: position)
                }
            }
            result += form
        }
        result += text.substring(from: last)
        return result
    }
}

/// 64-bit FNV-1a, for the index's key: it only needs to change when the files do.
struct FNV1a {
    private(set) var value: UInt64 = 0xcbf2_9ce4_8422_2325
    mutating func add(_ bytes: [UInt8]) {
        for byte in bytes {
            value ^= UInt64(byte)
            value = value &* 0x0000_0100_0000_01b3
        }
    }
}
