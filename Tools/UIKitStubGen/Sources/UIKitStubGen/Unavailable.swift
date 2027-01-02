import Foundation

/// API with no Android counterpart, listed in `Tools/UIKitStubGen/Unavailable/<Module>.tsv`: one
/// `<iOS path>\t<reason>` per line, the path being the symbol graph's path components joined with `/`
/// (`GLKView`, `CLLocationManager/startMonitoringVisits()`). A type's path covers its members and nested types.
/// The generator marks the matching declarations `@available(Android, unavailable, message: "Not available on
/// Android: <reason>")`, so using them is a compile error on Android (Linux ignores the attribute).
struct UnavailableList {
    /// Slash-joined path → reason.
    var entries: [String: String] = [:]
    /// Entries some declaration matched, across every list loaded: `make stubs` reports the others.
    static var matched: Set<String> {
        get { matchedLock.withLock { _matched } }
        set { matchedLock.withLock { _matched = newValue } }
    }
    private static func noteMatch(_ key: String) { matchedLock.withLock { _ = _matched.insert(key) } }
    private static let matchedLock = NSLock()
    nonisolated(unsafe) private static var _matched = Set<String>()

    init(entries: [String: String] = [:]) { self.entries = entries }

    init(contentsOf url: URL) throws {
        try self.init(text: String(contentsOf: url, encoding: .utf8))
    }

    init(text: String) {
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            let parts = line.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
            let path = parts[0].trimmingCharacters(in: .whitespaces)
            guard !path.isEmpty else { continue }
            let reason = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
            entries[path] = reason.isEmpty ? "no Android counterpart" : reason
        }
    }

    /// Reads `<directory>/<module>.tsv`, or an empty list when there's none.
    static func load(module: String, directory: URL) throws -> UnavailableList {
        let url = directory.appendingPathComponent("\(module).tsv")
        guard FileManager.default.fileExists(atPath: url.path) else { return UnavailableList() }
        return try UnavailableList(contentsOf: url)
    }

    var isEmpty: Bool { entries.isEmpty }

    /// The reason `pathComponents` (or the type it's in) is unavailable.
    func reason(for pathComponents: [String]) -> String? {
        guard !entries.isEmpty else { return nil }
        for n in stride(from: pathComponents.count, through: 1, by: -1) {
            let key = pathComponents[..<n].joined(separator: "/")
            if let r = entries[key] {
                Self.noteMatch(key)
                return r
            }
        }
        return nil
    }

    /// Whether `pathComponents` (or the type it's in) is listed, without counting it as matched.
    func lists(_ pathComponents: [String]) -> Bool {
        guard !entries.isEmpty, !pathComponents.isEmpty else { return false }
        return (1...pathComponents.count).contains { entries[pathComponents[..<$0].joined(separator: "/")] != nil }
    }

    /// Entries a type's entry already covers (`T/member` beside `T`): they never match anything themselves.
    var redundant: [String] {
        entries.keys.filter { key in
            let parts = key.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            return parts.count > 1 && (1..<parts.count).contains { entries[parts[..<$0].joined(separator: "/")] != nil }
        }.sorted()
    }

    /// The reason listed for exactly this path, not inherited from its type.
    func ownReason(for pathComponents: [String]) -> String? {
        let key = pathComponents.joined(separator: "/")
        guard let r = entries[key] else { return nil }
        Self.noteMatch(key)
        return r
    }

    /// Entries no declaration matched yet.
    var unmatched: [String] {
        let matched = Self.matched
        return entries.keys.filter { !matched.contains($0) }.sorted()
    }

    static func attribute(_ reason: String) -> String {
        "@available(Android, unavailable, message: \(("Not available on Android: " + reason).swiftStringLiteral))"
    }
}
