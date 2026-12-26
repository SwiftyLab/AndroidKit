import Foundation

/// A UIKit type, or an external type UIKit extends, with the members and nested types to emit.
final class TypeNode {
    let path: [String]
    /// The UIKit declaration; nil for external types UIKit only extends (e.g. `NSAttributedString.Key`).
    let symbol: Symbol?
    var members: [Symbol] = []
    var nested: [TypeNode] = []
    var superclass: String?
    var conformances: [String] = []
    /// Requirements of a protocol: USR → optional?
    var requirements: [String: Bool] = [:]
    weak var parent: TypeNode?

    init(path: [String], symbol: Symbol?) {
        self.path = path
        self.symbol = symbol
    }

    var name: String { path.last ?? "" }
    var dottedPath: String { path.joined(separator: ".") }
    var kind: String { symbol?.kindID ?? "extension" }
    var isClass: Bool { kind == "swift.class" }
    var isProtocol: Bool { kind == "swift.protocol" }
    var isStruct: Bool { kind == "swift.struct" }
    var isEnum: Bool { kind == "swift.enum" }

    /// Generic parameter names declared by this type and its parents.
    var genericParameterNames: Set<String> {
        var names = Set(symbol?.swiftGenerics?.parameters?.map(\.name) ?? [])
        if let parent { names.formUnion(parent.genericParameterNames) }
        return names
    }

    /// `init(rawValue:)`'s parameter type, for NS_ENUM/NS_OPTIONS/typed string constants.
    var rawValueType: String? {
        for m in members where m.kindID == "swift.init" && m.name == "init(rawValue:)" {
            if let type = m.functionSignature?.parameters?.first?.declarationFragments?
                .drop(while: { $0.kind != "text" || !$0.spelling.contains(":") }).dropFirst()
                .map(\.spelling).joined().trimmingCharacters(in: .whitespaces), !type.isEmpty {
                return type
            }
        }
        return nil
    }

    var isOptionSet: Bool { conformances.contains("OptionSet") }
    /// A C struct such as `UIEdgeInsets`, whose stored properties and memberwise init we emit for real.
    var isCStruct: Bool { isStruct && (symbol?.usr.hasPrefix("c:@S") ?? false) }
}

/// The whole UIKit surface, organised as types and members after filtering.
struct Model {
    var types: [String: TypeNode] = [:]           // dotted path → node (UIKit and extended external types)
    var topLevel: [TypeNode] = []                 // UIKit's top-level types
    var externalExtensions: [TypeNode] = []       // external types UIKit adds members to
    var globals: [Symbol] = []                    // free functions and variables
    var dropped: [(path: String, reason: String)] = []

    func node(_ dotted: String) -> TypeNode? { types[dotted] }
}

enum ModelBuilder {
    static let ownTypeKinds: Set<String> = ["swift.class", "swift.struct", "swift.enum", "swift.protocol", "swift.typealias"]

    /// `owns` decides which symbols the module declares itself (UIKit's by USR; a framework's are all those that
    /// aren't a protocol extension's member repeated on each conforming type). `uikit` adds UIKit's adjustments.
    static func build(graphs: [SymbolGraph], config: Config, owns: ((Symbol) -> Bool)? = nil, uikit: Bool = true) -> Model {
        let owns = owns ?? { $0.isOwnDeclaration }
        var model = Model()
        var symbolsByUSR: [String: Symbol] = [:]
        var all: [Symbol] = []
        var relationships: [Relationship] = []
        // An Objective-C method with a completion handler and its Swift `async` form share a USR. The frameworks
        // keep both (UIKit's stubs never had the async forms); an async form shows only as a protocol requirement's.
        var asyncForms: [Symbol] = []
        var seenAsync = Set<String>()
        for g in graphs {
            relationships += g.relationships
            for s in g.symbols {
                if symbolsByUSR[s.usr] == nil {
                    symbolsByUSR[s.usr] = s
                    all.append(s)
                } else if !uikit, s.usr.hasPrefix("c:"), s.path != symbolsByUSR[s.usr]!.path,
                          // Only methods: an async property can't sit beside a method of its name in Swift source.
                          [s.kindID, symbolsByUSR[s.usr]!.kindID].allSatisfy({ $0.hasSuffix("method") }),
                          s.declaration.contains(" async") != symbolsByUSR[s.usr]!.declaration.contains(" async"),
                          seenAsync.insert(s.usr + s.path).inserted {
                    asyncForms.append(s)
                }
            }
        }
        all += asyncForms

        // 1. Decide which symbols to keep.
        func keep(_ s: Symbol) -> String? {
            if s.kindID == "swift.macro" { return "macro" }
            if !owns(s) { return "inherited" }
            if s.isUnavailable { return "unavailable" }
            if s.pathComponents.contains(where: { $0.hasPrefix("_") }) { return "underscored" }
            if config.droppedPaths.contains(s.path) { return "dropped by config" }
            if s.pathComponents.indices.contains(where: { config.droppedPaths.contains(s.pathComponents[...$0].joined(separator: ".")) }) {
                return "parent dropped by config"
            }
            return nil
        }
        var kept: [Symbol] = []
        var droppedTypes = Set<String>()
        for s in all {
            if let reason = keep(s) {
                if reason != "inherited" { model.dropped.append((s.path, reason)) }
                if ownTypeKinds.contains(s.kindID) && owns(s) { droppedTypes.insert(s.path) }
            } else {
                kept.append(s)
            }
        }
        // Members and nested types of a dropped type go with it.
        kept.removeAll { s in
            let inDropped = (1..<max(s.pathComponents.count, 1)).contains {
                droppedTypes.contains(s.pathComponents[..<$0].joined(separator: "."))
            }
            if inDropped { model.dropped.append((s.path, "parent dropped")) }
            return inDropped
        }

        // 2. Types, parents first.
        let typeSymbols = kept.filter { ownTypeKinds.contains($0.kindID) }
            .sorted { $0.pathComponents.count < $1.pathComponents.count }
        for s in typeSymbols where model.types[s.path] == nil {
            let node = TypeNode(path: s.pathComponents, symbol: s)
            model.types[s.path] = node
            if s.pathComponents.count == 1 {
                model.topLevel.append(node)
            } else {
                let parentPath = s.pathComponents.dropLast().joined(separator: ".")
                let parent = model.types[parentPath] ?? externalNode(parentPath, in: &model)
                node.parent = parent
                parent.nested.append(node)
            }
        }

        // 3. Members and globals.
        for s in kept where !ownTypeKinds.contains(s.kindID) {
            if s.pathComponents.count == 1 {
                model.globals.append(s)
                continue
            }
            let parentPath = s.pathComponents.dropLast().joined(separator: ".")
            let parent = model.types[parentPath] ?? externalNode(parentPath, in: &model)
            // A protocol keeps one form of each requirement: conformers implement either.
            if parent.isProtocol, s.usr.hasPrefix("c:"), parent.members.contains(where: { $0.usr == s.usr }) { continue }
            parent.members.append(s)
        }

        // 4. Relationships: superclass, conformances, protocol requirements.
        func targetName(_ r: Relationship) -> String? {
            if let s = symbolsByUSR[r.target] { return s.path }
            guard let fallback = r.targetFallback else { return nil }
            // "Swift.Hashable" → "Hashable", "UIUtilities.UICoordinateSpace" → "UICoordinateSpace"
            return fallback.split(separator: ".").dropFirst().joined(separator: ".")
        }
        for r in relationships {
            guard let source = symbolsByUSR[r.source] else { continue }
            switch r.kind {
            case "inheritsFrom":
                if let node = model.types[source.path], node.isClass { node.superclass = targetName(r) }
            case "conformsTo":
                if let node = model.types[source.path], node.symbol?.usr == source.usr,
                   let target = targetName(r), !node.conformances.contains(target) {
                    node.conformances.append(target)
                }
            case "requirementOf", "optionalRequirementOf":
                if let target = symbolsByUSR[r.target], let node = model.types[target.path] {
                    node.requirements[source.usr] = (r.kind == "optionalRequirementOf")
                }
            default:
                break
            }
        }

        // UIKit adds accessibility and nib members to NSObject in an ObjC category, which subclasses override.
        // Swift can't override members of extensions, so they go in the classes apps subclass instead.
        if uikit, let ns = model.types["NSObject"], ns.symbol == nil {
            for target in ["UIResponder", "UIAccessibilityElement"] {
                guard let node = model.types[target] else { continue }
                // UIAccessibilityElement subclasses UIResponder in the SDK, so it inherits them from there.
                if target != "UIResponder", node.superclass == "UIResponder" { continue }
                let have = Set(node.members.map(\.name))
                node.members += ns.members.filter { !have.contains($0.name) }
            }
            ns.members = []
        }

        model.topLevel.sort { $0.name < $1.name }
        model.externalExtensions.sort { $0.dottedPath < $1.dottedPath }
        return model
    }

    private static func externalNode(_ dotted: String, in model: inout Model) -> TypeNode {
        if let node = model.types[dotted] { return node }
        let node = TypeNode(path: dotted.split(separator: ".").map(String.init), symbol: nil)
        model.types[dotted] = node
        model.externalExtensions.append(node)
        return node
    }
}
