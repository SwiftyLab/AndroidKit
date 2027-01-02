// A folder that mirrors the sources with their migrated text, kept up to date between runs: what a build compiles
// instead of the sources (`--output`).
import Foundation

/// The migrated copy of a source tree, in a folder of its own, with a manifest of what it holds
/// (`.objc-migrate.json`, which SwiftPM and the tool itself skip, as its name starts with a dot).
///
/// The migration reads every file before it rewrites any (a `#selector` in one file can make a class in another a
/// selector target), so when anything changed every file is migrated again. What a run saves is the writing: a file
/// whose migrated text is already there isn't written again, so a build's own up-to-date checks still hold, and
/// when no source, option or tool changed since the last run the migration doesn't run at all. Files the last run
/// wrote whose source has gone are removed; files the manifest doesn't list are left alone.
public struct OutputTree {
    public static let manifestName = ".objc-migrate.json"

    /// One source and where its migrated copy goes, relative to the folder.
    public struct Item: Sendable {
        public var source: String
        public var relative: String

        public init(source: String, relative: String) {
            self.source = source
            self.relative = relative
        }
    }

    /// What a run recorded: the key of the options and tool, each file's source and migrated hashes, and the
    /// summary and report it printed, which an up-to-date run prints again.
    public struct Manifest: Codable, Equatable, Sendable {
        public struct Entry: Codable, Equatable, Sendable {
            public var source: String
            public var sourceHash: String
            public var outputHash: String
        }

        public var key: String
        public var files: [String: Entry]
        public var messages: String
        public var report: String?
    }

    /// What a sync did, by relative path.
    public struct Changes: Equatable, Sendable {
        public var written: [String] = []
        public var unchanged: [String] = []
        public var removed: [String] = []
    }

    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    var manifestURL: URL { directory.appendingPathComponent(Self.manifestName) }

    public func loadManifest() -> Manifest? {
        guard let data = try? Data(contentsOf: manifestURL) else { return nil }
        return try? JSONDecoder().decode(Manifest.self, from: data)
    }

    /// The manifest, when it says the folder already holds the migration of these sources with these options:
    /// the same files, none changed since, and every copy as it was written.
    public func upToDate(_ items: [Item], sources: [String: Data], key: String) -> Manifest? {
        guard let manifest = loadManifest(), manifest.key == key, manifest.files.count == items.count else { return nil }
        for item in items {
            guard let entry = manifest.files[item.relative], entry.source == item.source,
                  let data = sources[item.source], entry.sourceHash == Self.hash(data),
                  let copy = try? Data(contentsOf: directory.appendingPathComponent(item.relative)),
                  Self.hash(copy) == entry.outputHash
            else { return nil }
        }
        return manifest
    }

    /// Writes each item's migrated text where it isn't already, removes what the last run wrote that's no longer
    /// listed, and records the new manifest.
    public func sync(
        _ items: [Item], migrated: [String], sources: [String: Data], key: String, messages: String, report: String?
    ) throws -> Changes {
        precondition(items.count == migrated.count)
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        var changes = Changes()
        var files: [String: Manifest.Entry] = [:]
        for (item, text) in zip(items, migrated) {
            let data = Data(text.utf8)
            let destination = directory.appendingPathComponent(item.relative)
            if (try? Data(contentsOf: destination)) == data {
                changes.unchanged.append(item.relative)
            } else {
                try manager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: destination, options: .atomic)
                changes.written.append(item.relative)
            }
            files[item.relative] = Manifest.Entry(
                source: item.source, sourceHash: Self.hash(sources[item.source] ?? Data()), outputHash: Self.hash(data)
            )
        }
        for (relative, _) in (loadManifest()?.files ?? [:]) where files[relative] == nil {
            let file = directory.appendingPathComponent(relative)
            if manager.fileExists(atPath: file.path) {
                try manager.removeItem(at: file)
                changes.removed.append(relative)
                removeEmptyFolders(from: file.deletingLastPathComponent())
            }
        }
        let manifest = Manifest(key: key, files: files, messages: messages, report: report)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(manifest).write(to: manifestURL, options: .atomic)
        changes.written.sort()
        changes.removed.sort()
        return changes
    }

    /// Removes `folder` and the folders above it, up to the output folder, while they're empty.
    private func removeEmptyFolders(from folder: URL) {
        let manager = FileManager.default
        var folder = folder.standardizedFileURL
        let root = directory.standardizedFileURL.path
        while folder.path.hasPrefix(root + "/"),
              (try? manager.contentsOfDirectory(atPath: folder.path))?.isEmpty == true {
            try? manager.removeItem(at: folder)
            folder = folder.deletingLastPathComponent()
        }
    }

    /// 64-bit FNV-1a of the bytes, in hex: enough to tell that a file changed.
    public static func hash(_ data: Data) -> String {
        var value: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in data {
            value ^= UInt64(byte)
            value = value &* 0x0000_0100_0000_01b3
        }
        let hex = String(value, radix: 16)
        return String(repeating: "0", count: 16 - hex.count) + hex
    }

    /// The part of the key that names the options: a run with other options migrates again.
    public static func key(options: MigrationOptions, tool: Data) -> String {
        "mode=\(options.mode.rawValue) preconcurrency=\(options.preconcurrencyTargets) imports=\(options.addsImports) "
            + "tool=\(hash(tool))"
    }
}
