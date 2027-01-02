import Foundation

/// What AppSetup needs to know about an AndroidKit clone: its products, and its Play library bridges.
public struct AndroidKitInfo {
    /// Where the clone is.
    public var path: String
    /// Module name → the product that brings it.
    public var modules: [String: String]
    /// The Play and Firebase library bridges (Android/java-play/dependencies.txt), by folder name.
    public var playLibraries: [String: PlayLibrary]

    public struct PlayLibrary: Equatable {
        public var bridge: String
        /// The comment lines above it, without `#`.
        public var comment: [String]
        /// The `group:name:version` lines.
        public var coordinates: [String]
    }

    /// Modules that come with UIKit's product rather than one of their own.
    static let withUIKit = ["CoreGraphics", "QuartzCore", "CoreText", "CoreData", "LinkPresentation",
                            "UniformTypeIdentifiers", "Symbols", "DeveloperToolsSupport", "CoreFoundation"]

    public init(path: String, modules: [String: String], playLibraries: [String: PlayLibrary]) {
        self.path = path
        self.modules = modules
        self.playLibraries = playLibraries
    }

    /// Reads the clone's Package.swift and dependencies list.
    public static func read(_ path: String) throws -> AndroidKitInfo {
        let manifest = (path as NSString).appendingPathComponent("Package.swift")
        guard let text = try? String(contentsOfFile: manifest, encoding: .utf8) else {
            throw SetupError("\(path) isn't an AndroidKit clone: no Package.swift")
        }
        let pattern = try! NSRegularExpression(pattern: #"\.library\(name:\s*"([A-Za-z0-9_]+)",\s*targets:\s*\[([^\]]*)\]"#)
        var modules: [String: String] = [:]
        for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let name = Range(match.range(at: 1), in: text), let targets = Range(match.range(at: 2), in: text) else { continue }
            let product = String(text[name])
            for target in text[targets].split(separator: ",") {
                let module = target.trimmingCharacters(in: CharacterSet(charactersIn: " \"\n"))
                if !module.isEmpty, modules[module] == nil { modules[module] = product }
            }
            modules[product] = product
        }
        guard modules["UIKit"] != nil else { throw SetupError("\(manifest) has no UIKit product: is it AndroidKit's?") }
        for module in withUIKit where modules[module] == nil { modules[module] = "UIKit" }
        let deps = (path as NSString).appendingPathComponent("Android/java-play/dependencies.txt")
        let play = (try? String(contentsOfFile: deps, encoding: .utf8)).map(parsePlayLibraries) ?? [:]
        return AndroidKitInfo(path: path, modules: modules, playLibraries: play)
    }

    /// The bridges of a dependencies.txt: each `# bridge <folder> <group:name>` line, the comment lines just above it,
    /// and the coordinate lines below it.
    static func parsePlayLibraries(_ text: String) -> [String: PlayLibrary] {
        var result: [String: PlayLibrary] = [:]
        var comment: [String] = []
        var current: PlayLibrary?
        func finish() { if let c = current { result[c.bridge] = c }; current = nil }
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#") {
                let body = line.dropFirst().trimmingCharacters(in: .whitespaces)
                let words = body.split(separator: " ")
                if words.count >= 3, words[0] == "bridge" {
                    finish()
                    current = PlayLibrary(bridge: String(words[1]), comment: comment, coordinates: [])
                    comment = []
                } else {
                    if current != nil { finish() }
                    comment = body.isEmpty ? [] : comment + [body]
                }
            } else if !line.isEmpty, current != nil {
                current?.coordinates.append(line)
            }
        }
        finish()
        return result
    }
}
