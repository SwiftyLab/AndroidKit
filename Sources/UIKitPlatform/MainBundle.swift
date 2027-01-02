// The app's main bundle on Android. An Android app runs inside the system's `app_process`, so Foundation takes
// `/system/bin` for the main bundle and finds none of the app's resources there. The packaging scripts put the
// bundle the app had on iOS (its Info.plist, `.lproj` folders and other resources) in the APK's assets, under
// `AndroidKit/Bundle/`, listed in `AndroidKit/Bundle.index`. At launch, before the app's `main()`, NDKPlatform copies
// those files to the app's files directory, once for each APK, lays out a bundle folder for the device's languages
// and points `Bundle.main` at it.

import Foundation
#if canImport(Android)
import Android
#elseif canImport(Glibc)
import Glibc
#endif

/// Lays out the app's main bundle from the APK's assets and makes it `Bundle.main` (see the file's header).
///
/// Foundation's bundles on Linux and Android always take the user's language to be English, and there's no way to
/// tell them otherwise. So the bundle folder holds one localization, the best for the device's languages, and its
/// `Info.plist` names it as the development region: `Bundle.main.preferredLocalizations`, `NSLocalizedString` and
/// `path(forResource:ofType:)` then all use it. That localization's folder also holds, for each file it lacks, the
/// file from the localization it falls back to (`fr-CA` to `fr`), then from the development region, then from
/// `Base.lproj`, as iOS would look them up.
public enum MainBundle {
    /// Where in the APK's assets the bundle's files are.
    public static let assetFolder = "AndroidKit/Bundle"
    /// The asset listing them (an `Index`), which the packaging scripts write.
    public static let indexAsset = "AndroidKit/Bundle.index"

    /// The list of the bundle's files, with a key that changes whenever any of them does.
    public struct Index: Equatable, Sendable {
        static let header = "AndroidKit bundle 1"
        public var key: String
        /// Paths relative to the bundle, e.g. `Info.plist`, `fr.lproj/Localizable.strings`.
        public var files: [String]

        public init(key: String, files: [String]) {
            self.key = key
            self.files = files
        }

        /// Reads an index: its header line, the key, then one path a line. Paths that would leave the bundle
        /// (absolute, or with `..`) are dropped.
        public init?(_ text: String) {
            let lines = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
            guard lines.count >= 2, lines[0] == Self.header, !lines[1].isEmpty else { return nil }
            key = lines[1]
            files = lines.dropFirst(2).filter { path in
                !path.hasPrefix("/") && !path.split(separator: "/").contains { $0 == ".." || $0 == "." }
            }
        }

        public var text: String { ([Self.header, key] + files).joined(separator: "\n") + "\n" }
    }

    // MARK: Choosing a localization

    /// Old `.lproj` names Xcode still accepts, by language code.
    private static let legacyNames = [
        "english": "en", "french": "fr", "german": "de", "japanese": "ja", "spanish": "es", "italian": "it",
        "dutch": "nl", "portuguese": "pt", "swedish": "sv", "danish": "da", "finnish": "fi", "norwegian": "nb",
        "korean": "ko", "chinese": "zh-Hans", "russian": "ru", "polish": "pl",
    ]
    /// Regions whose Spanish falls back to Latin American Spanish (`es-419`) before Spain's.
    private static let latinAmerica: Set<String> = [
        "419", "AR", "BO", "BR", "BZ", "CL", "CO", "CR", "CU", "DO", "EC", "GT", "HN", "MX", "NI", "PA", "PE", "PR",
        "PY", "SV", "US", "UY", "VE",
    ]
    /// Regions whose English falls back to British English (`en-GB`) before American.
    private static let britishEnglish: Set<String> = [
        "AU", "BE", "HK", "IE", "IL", "IN", "MT", "MY", "NZ", "PK", "SG", "ZA",
    ]

    /// A language tag's language, script and region: `zh-Hant-TW`, `pt_BR`, `es-419`.
    struct Tag: Equatable {
        var language: String
        var script: String?
        var region: String?

        init?(_ identifier: String) {
            let name = MainBundle.legacyNames[identifier.lowercased()] ?? identifier
            var parts = name.split(whereSeparator: { $0 == "-" || $0 == "_" }).map(String.init)[...]
            guard let first = parts.popFirst(), (2...3).contains(first.count), first.allSatisfy(\.isLetter) else { return nil }
            language = first.lowercased()
            for part in parts {
                // A singleton starts extensions (`-u-ca-gregory`), which say nothing about the language.
                if part.count == 1 { break }
                if part.count == 4, part.allSatisfy(\.isLetter), script == nil, region == nil {
                    script = part.prefix(1).uppercased() + part.dropFirst().lowercased()
                } else if region == nil, (part.count == 2 && part.allSatisfy(\.isLetter)) || (part.count == 3 && part.allSatisfy(\.isNumber)) {
                    region = part.uppercased()
                }
            }
        }

        /// The tags to look for, most specific first: `fr-CA` then `fr`; `zh-TW` as `zh-Hant-TW`, `zh-TW`, `zh-Hant`;
        /// `es-MX` through `es-419`; `en-AU` through `en-GB`.
        var fallbacks: [String] {
            var script = self.script
            if script == nil, language == "zh" {
                script = ["TW", "HK", "MO"].contains(region ?? "") ? "Hant" : "Hans"
            }
            var tags: [String] = []
            if let script, let region { tags.append("\(language)-\(script)-\(region)") }
            if let region { tags.append("\(language)-\(region)") }
            if let script { tags.append("\(language)-\(script)") }
            if let region, region != "419", language == "es", MainBundle.latinAmerica.contains(region) { tags.append("es-419") }
            if let region, region != "GB", language == "en", MainBundle.britishEnglish.contains(region) { tags.append("en-GB") }
            // Plain `zh` means Simplified Chinese, so Traditional doesn't fall back to it.
            if !(language == "zh" && script == "Hant") { tags.append(language) }
            var seen: Set<String> = []
            return tags.filter { seen.insert($0.lowercased()).inserted }
        }
    }

    /// The localization (one of `available`, the bundle's `.lproj` names without the extension) to use for the
    /// user's `preferred` languages, in order of preference: the first language any localization serves, else the
    /// development region, else English, else the first in alphabetical order. Nil if there are none (`Base` doesn't
    /// count).
    public static func localization(for preferred: [String], in available: [String], development: String?) -> String? {
        let available = available.filter { $0 != "Base" }
        guard !available.isEmpty else { return nil }
        func find(_ tag: String) -> String? {
            available.first { candidate in
                candidate.caseInsensitiveCompare(tag) == .orderedSame
                    || (legacyNames[candidate.lowercased()].map { $0.caseInsensitiveCompare(tag) == .orderedSame } ?? false)
                    || candidate.replacingOccurrences(of: "_", with: "-").caseInsensitiveCompare(tag) == .orderedSame
            }
        }
        for language in preferred {
            guard let tag = Tag(language) else { continue }
            for fallback in tag.fallbacks {
                if let found = find(fallback) { return found }
            }
        }
        if let development, let found = find(development) { return found }
        return find("en") ?? available.sorted().first
    }

    /// The localizations `localization` falls back to, in order, ending with the development region and `Base`: the
    /// folders whose files the bundle's one localization folder holds.
    static func searchOrder(for localization: String, in available: [String], development: String?) -> [String] {
        var order = [localization]
        func add(_ tag: String) {
            if let found = available.first(where: { $0.caseInsensitiveCompare(tag) == .orderedSame || $0.replacingOccurrences(of: "_", with: "-").caseInsensitiveCompare(tag) == .orderedSame }),
               !order.contains(found) { order.append(found) }
        }
        Tag(localization)?.fallbacks.forEach(add)
        if let development { Tag(development)?.fallbacks.forEach(add) }
        add("Base")
        return order
    }

    // MARK: Laying out the bundle

    /// The bundle folder to make: which localization it has, and which stored file each of its paths links to.
    public struct Layout: Equatable, Sendable {
        /// The one localization the folder has; nil when the bundle has none.
        public var localization: String?
        /// Bundle path to the path of the file it is, both relative. `Info.plist` isn't in it: it's written.
        public var links: [String: String]
    }

    /// Lays out a bundle of `files` (paths relative to the bundle) for the `preferred` languages. `development` is
    /// the bundle's development region, from its `Info.plist`.
    public static func layout(files: [String], preferred: [String], development: String?) -> Layout {
        var localized: [String: [String]] = [:]
        var links: [String: String] = [:]
        for file in files where file != "Info.plist" {
            let parts = file.split(separator: "/", maxSplits: 1).map(String.init)
            if parts.count == 2, parts[0].hasSuffix(".lproj") {
                localized[String(parts[0].dropLast(".lproj".count)), default: []].append(parts[1])
            } else {
                links[file] = file
            }
        }
        let available = Array(localized.keys)
        let chosen = localization(for: preferred, in: available, development: development)
        let folder = chosen ?? (localized["Base"] != nil ? "Base" : nil)
        if let folder {
            for source in searchOrder(for: folder, in: available, development: development) {
                for file in localized[source] ?? [] where links["\(folder).lproj/\(file)"] == nil {
                    links["\(folder).lproj/\(file)"] = "\(source).lproj/\(file)"
                }
            }
            // Every other localization's folder as it is, inside the one Foundation uses: there `Foundation` doesn't
            // count it as a localization, but `path(forResource: "de", ofType: "lproj")` and
            // `inDirectory: "Base.lproj"` lookups search it and find it, for a bundle of one language.
            for (other, files) in localized where other != folder {
                for file in files { links["\(folder).lproj/\(other).lproj/\(file)"] = "\(other).lproj/\(file)" }
            }
        }
        return Layout(localization: chosen, links: links)
    }

    // MARK: Installing

    public enum InstallError: Error, Equatable {
        /// A file or folder couldn't be written.
        case couldNotWrite(String)
    }

    /// Makes the bundle folder in `root` (a folder of the app's own, e.g. in its files directory) and returns its
    /// path. The files the index lists are read with `read` (by their path in the APK's assets) and kept in
    /// `root/files`, read again only when the index's key changes. The bundle folder, `root/Main.bundle`, links to
    /// them, laid out for the `preferred` languages; it's made again when they or the key change.
    ///
    /// A listed file that `read` can't find (the APK's packager left it out) is left out of the bundle, and passed
    /// to `missing`, so one stray file doesn't cost the app its other resources.
    public static func install(index: Index, in root: String, preferred: [String],
                               read: (String) -> [UInt8]?, missing: (String) -> Void = { _ in }) throws -> String {
        let manager = FileManager.default
        let store = root + "/files", storeKey = root + "/files.key"
        let bundle = bundlePath(in: root), bundleKey = bundle + ".key"
        func contents(_ path: String) -> String? { manager.contents(atPath: path).map { String(decoding: $0, as: UTF8.self) } }
        func write(_ data: Data, to path: String) throws {
            guard manager.createFile(atPath: path, contents: data) else { throw InstallError.couldNotWrite(path) }
        }
        func makeFolder(_ path: String) throws {
            do { try manager.createDirectory(atPath: path, withIntermediateDirectories: true) } catch { throw InstallError.couldNotWrite(path) }
        }

        try makeFolder(root)
        if contents(storeKey) != index.key {
            try? manager.removeItem(atPath: storeKey)
            try? manager.removeItem(atPath: store)
            for file in index.files {
                guard let bytes = read("\(assetFolder)/\(file)") else {
                    missing(file)
                    continue
                }
                try makeFolder((store + "/" + file as NSString).deletingLastPathComponent)
                try write(Data(bytes), to: store + "/" + file)
            }
            try makeFolder(store)
            // Written last, so files cut off by a crash are copied again next time.
            try write(Data(index.key.utf8), to: storeKey)
        }

        var info: [String: Any] = [:]
        if let data = manager.contents(atPath: store + "/Info.plist"),
           let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            info = plist
        }
        // Only the files that were there to copy (see `missing`).
        let files = index.files.filter { manager.fileExists(atPath: store + "/" + $0) }
        let layout = layout(files: files, preferred: preferred, development: info["CFBundleDevelopmentRegion"] as? String)
        let key = "\(index.key)\n\(layout.localization ?? "")\n"
        if contents(bundleKey) == key, manager.fileExists(atPath: bundle) { return bundle }

        try? manager.removeItem(atPath: bundleKey)
        try? manager.removeItem(atPath: bundle)
        let staging = root + "/Main.bundle.new"
        try? manager.removeItem(atPath: staging)
        try makeFolder(staging)
        for (path, source) in layout.links.sorted(by: { $0.key < $1.key }) {
            let link = staging + "/" + path
            try makeFolder((link as NSString).deletingLastPathComponent)
            guard symlink(store + "/" + source, link) == 0 else { throw InstallError.couldNotWrite(link) }
        }
        if let localization = layout.localization { info["CFBundleDevelopmentRegion"] = localization }
        if info["CFBundleExecutable"] == nil { info["CFBundleExecutable"] = "main" }
        guard let plist = try? PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0) else {
            throw InstallError.couldNotWrite(staging + "/Info.plist")
        }
        try write(plist, to: staging + "/Info.plist")
        do { try manager.moveItem(atPath: staging, toPath: bundle) } catch { throw InstallError.couldNotWrite(bundle) }
        try write(Data(key.utf8), to: bundleKey)
        return bundle
    }

    /// `key`'s value in `bundle`'s `Info.plist`. On Android, Foundation's `object(forInfoDictionaryKey:)` gives nil
    /// for every key of the main bundle, though its `infoDictionary` has them all; this looks in `infoDictionary`
    /// next, then in the `Info.plist` file at the top of the bundle's folder.
    public static func infoValue(_ key: String, in bundle: Bundle = .main) -> Any? {
        if let value = bundle.object(forInfoDictionaryKey: key) ?? bundle.infoDictionary?[key] { return value }
        let path = (bundle.bundlePath as NSString).appendingPathComponent("Info.plist")
        guard let data = FileManager.default.contents(atPath: path),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return nil
        }
        return plist[key]
    }

    /// The bundle folder `install` makes in `root`.
    public static func bundlePath(in root: String) -> String { root + "/Main.bundle" }

    /// Makes `Bundle.main` the bundle folder at `path`, and returns whether it is. Android's Foundation takes the
    /// main bundle's folder from the `CFFIXED_USER_HOME` environment variable (which is also the home folder, so it's
    /// set back afterwards), and keeps the bundle it makes for the rest of the process: this works only before
    /// anything has asked for `Bundle.main` (NDKPlatform does it before the app's `main()`). Elsewhere it does nothing
    /// and returns false.
    @discardableResult
    public static func makeMain(_ path: String) -> Bool {
        #if os(Android)
        let home = getenv("CFFIXED_USER_HOME").map { String(cString: $0) }
        setenv("CFFIXED_USER_HOME", path, 1)
        let made = Bundle.main.bundleURL.standardizedFileURL.path
        if let home { setenv("CFFIXED_USER_HOME", home, 1) } else { unsetenv("CFFIXED_USER_HOME") }
        return made == URL(fileURLWithPath: path).standardizedFileURL.path
        #else
        return false
        #endif
    }
}
