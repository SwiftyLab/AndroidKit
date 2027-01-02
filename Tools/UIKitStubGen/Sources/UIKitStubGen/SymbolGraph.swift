import Foundation

/// The parts of the symbol graph JSON format (`swift-symbolgraph-extract` output) the generator reads.
struct SymbolGraph: Decodable {
    var symbols: [Symbol]
    var relationships: [Relationship]
}

struct Symbol: Decodable {
    struct Kind: Decodable { var identifier: String }
    struct Identifier: Decodable { var precise: String }
    struct Fragment: Decodable, Equatable {
        var kind: String
        var spelling: String
        var preciseIdentifier: String?
    }
    struct Availability: Decodable {
        var domain: String?
        var isUnconditionallyUnavailable: Bool?
        var obsoleted: Version?
        var deprecated: Version?
        var renamed: String?
        struct Version: Decodable { var major: Int }
    }
    struct FunctionSignature: Decodable {
        struct Parameter: Decodable {
            var name: String
            var internalName: String?
            var declarationFragments: [Fragment]?
        }
        var parameters: [Parameter]?
        var returns: [Fragment]?
    }
    struct Extension: Decodable {
        struct Constraint: Decodable { var kind: String; var lhs: String; var rhs: String }
        var extendedModule: String
        var typeKind: String?
        var constraints: [Constraint]?
    }
    struct Generics: Decodable {
        struct Parameter: Decodable { var name: String }
        var parameters: [Parameter]?
        var constraints: [Extension.Constraint]?
    }

    var kind: Kind
    var identifier: Identifier
    var pathComponents: [String]
    var declarationFragments: [Fragment]
    var accessLevel: String
    var availability: [Availability]?
    var functionSignature: FunctionSignature?
    var swiftExtension: Extension?
    var swiftGenerics: Generics?
}

struct Relationship: Decodable {
    var kind: String
    var source: String
    var target: String
    var targetFallback: String?
}

extension Symbol {
    var usr: String { identifier.precise }
    var kindID: String { kind.identifier }
    var name: String { pathComponents.last ?? "" }
    var path: String { pathComponents.joined(separator: ".") }
    var declaration: String { declarationFragments.map(\.spelling).joined() }

    var isType: Bool {
        ["swift.class", "swift.struct", "swift.enum", "swift.protocol", "swift.typealias"].contains(kindID)
    }

    /// Declared by UIKit itself, rather than inherited from a standard library or Foundation protocol
    /// (`!=`, `hashValue`, `union(_:)`… appear as members of every conforming UIKit type).
    var isOwnDeclaration: Bool {
        usr.hasPrefix("c:") || usr.hasPrefix("s:5UIKit") || usr.hasPrefix("s:11UIUtilities")
            || usr.hasPrefix("s:So") || usr.hasPrefix("s:SC")
    }

    /// Imported from an `NS_ERROR_ENUM`, e.g. `UIDocumentBrowserError` (a struct bridging NSError).
    var isBridgedErrorStruct: Bool { usr.hasPrefix("s:SC") && kindID == "swift.struct" }

    /// Unavailable in Swift on iOS: obsoleted or renamed-away APIs that only exist to give a fix-it.
    var isUnavailable: Bool {
        guard let availability else { return false }
        return availability.contains { a in
            (a.domain == nil || a.domain == "iOS" || a.domain == "Swift" || a.domain == "*")
                && (a.isUnconditionallyUnavailable == true || a.obsoleted != nil)
        }
    }
}

enum SymbolGraphLoader {
    static func load(_ url: URL) throws -> SymbolGraph {
        try JSONDecoder().decode(SymbolGraph.self, from: Data(contentsOf: url))
    }

    /// Every `<module>.symbols.json` and `<module>@<other>.symbols.json` for `module` in `directory`.
    static func loadModule(_ module: String, in directory: URL) throws -> [SymbolGraph] {
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0 == "\(module).symbols.json" || $0.hasPrefix("\(module)@") && $0.hasSuffix(".symbols.json") }
            .sorted()
        return try files.map { try load(directory.appendingPathComponent($0)) }
    }
}

extension SymbolGraphLoader {
    /// `Foundation` for `Foundation.symbols.json` and `Foundation@Swift.symbols.json`.
    static func moduleName(of fileName: String) -> String {
        String(fileName.prefix { $0 != "@" && $0 != "." })
    }
}
