import Foundation
import SwiftParser
import SwiftSyntax

/// Everything AndroidKit's modules declare, read from their Swift sources: which module declares each type,
/// the members each type has (in its body or in any extension, in any module), protocols' requirements and
/// associated types, and which conformances `extension X: P` adds. The framework generator uses it to leave out
/// what's written by hand and to never declare a type twice.
struct SourceIndex {
    struct TypeDecl {
        enum Kind: String { case `class`, `struct`, `enum`, `protocol`, `typealias`, actor }
        var module: String
        var kind: Kind
        var isPublic: Bool
        var isOpen: Bool
        var isFinal: Bool
        var inherits: [String]
        /// `@available(Android, unavailable)` on the declaration.
        var unavailableOnAndroid: Bool
        var designatedInits: Set<String> = []
        var requiredInits: Set<String> = []
        /// Generic parameter names, in order.
        var genericParameters: [String] = []
        /// Protocols each generic parameter must conform to, from `<T: P>` and the where clause.
        var genericConstraints: [String: Set<String>] = [:]
        /// Stored instance properties in declaration order: a struct's memberwise initializer takes them.
        var storedProperties: [String] = []
    }

    struct ProtocolInfo {
        /// Members declared in the protocol's body: its requirements.
        var requirements: Set<String> = []
        /// Associated types, and whether each has a default.
        var associatedTypes: [String: Bool] = [:]
        /// Protocols each associated type must conform to.
        var associatedTypeConstraints: [String: [String]] = [:]
    }

    /// Type path → its declarations (normally one).
    var types: [String: [TypeDecl]] = [:]
    /// Type path → member titles in symbol-graph form (`layoutIfNeeded()`, `init(frame:)`, `frame`).
    var members: [String: Set<String>] = [:]
    /// Type path → base names of its members (`frame`, `layoutIfNeeded`), for spotting a property and a
    /// method of the same name.
    var memberBaseNames: [String: Set<String>] = [:]
    var protocols: [String: ProtocolInfo] = [:]
    /// Type path → members declared in its unconstrained extensions (a protocol's default implementations).
    var unconstrainedExtensionMembers: [String: Set<String>] = [:]
    /// Type path → protocols it conforms to (declaration and extensions).
    var conformances: [String: Set<String>] = [:]
    /// Module → titles of its global functions and variables.
    var globals: [String: Set<String>] = [:]
    /// Module → type names declared at its top level (any access level).
    var topLevelNames: [String: Set<String>] = [:]
    /// Typealias path → what it aliases, e.g. `CFString` → `String`.
    var typealiasTargets: [String: String] = [:]
    /// File base names (lowercased) per module, so generated files don't share one.
    var fileNames: [String: Set<String>] = [:]
    /// Paths of types declared `@propertyWrapper`.
    var propertyWrappers: Set<String> = []

    func declaringModules(_ path: String) -> [String] { (types[path] ?? []).map(\.module) }

    func hasMember(_ typePath: String, _ title: String) -> Bool {
        members[typePath]?.contains(title.replacingOccurrences(of: "`", with: "")) ?? false
    }

    /// Adds the declarations of the Swift files under `directory` as `module`'s. `Generated` folders are skipped
    /// unless `includeGenerated`.
    mutating func scan(module: String, directory: URL, includeGenerated: Bool = false) throws {
        guard let walker = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil) else { return }
        for case let url as URL in walker {
            if url.lastPathComponent == "Generated" && !includeGenerated { walker.skipDescendants(); continue }
            guard url.pathExtension == "swift" else { continue }
            fileNames[module, default: []].insert(url.lastPathComponent.lowercased())
            try scan(module: module, source: String(contentsOf: url, encoding: .utf8))
        }
    }

    mutating func scan(module: String, source: String) throws {
        let tree = Parser.parse(source: source)
        let visitor = Visitor(module: module)
        visitor.walk(tree)
        merge(visitor.result, module: module)
    }

    mutating func merge(_ other: SourceIndex, module: String) {
        for (k, v) in other.types { types[k, default: []] += v }
        for (k, v) in other.members { members[k, default: []].formUnion(v) }
        for (k, v) in other.memberBaseNames { memberBaseNames[k, default: []].formUnion(v) }
        for (k, v) in other.unconstrainedExtensionMembers { unconstrainedExtensionMembers[k, default: []].formUnion(v) }
        for (k, v) in other.conformances { conformances[k, default: []].formUnion(v) }
        for (k, v) in other.protocols {
            var p = protocols[k] ?? ProtocolInfo()
            p.requirements.formUnion(v.requirements)
            p.associatedTypes.merge(v.associatedTypes) { $0 || $1 }
            p.associatedTypeConstraints.merge(v.associatedTypeConstraints) { a, _ in a }
            protocols[k] = p
        }
        for (k, v) in other.globals { globals[k, default: []].formUnion(v) }
        typealiasTargets.merge(other.typealiasTargets) { a, _ in a }
        for (k, v) in other.topLevelNames { topLevelNames[k, default: []].formUnion(v) }
        propertyWrappers.formUnion(other.propertyWrappers)
    }

    /// The base name of a member title: `frame` for `frame`, `layout` for `layout(in:)`.
    static func baseName(_ title: String) -> String {
        String(title.prefix { $0 != "(" })
    }

    private final class Visitor: SyntaxVisitor {
        let module: String
        var result = SourceIndex()
        /// Type path for each scope on the stack, whether it's an extension, and whether it's constrained.
        var scopes: [(path: String, isExtension: Bool, isConstrained: Bool, isProtocol: Bool)] = []
        /// Nesting depth of function bodies and the like, where declarations are local.
        var localDepth = 0

        init(module: String) {
            self.module = module
            super.init(viewMode: .sourceAccurate)
        }

        private func names(_ clause: InheritanceClauseSyntax?) -> [String] {
            clause?.inheritedTypes.map {
                var t = $0.type.trimmedDescription
                for prefix in ["@retroactive ", "@unchecked ", "@preconcurrency ", "@MainActor ", "~"] where t.hasPrefix(prefix) {
                    t = String(t.dropFirst(prefix.count))
                }
                return t.components(separatedBy: "<").first ?? t
            } ?? []
        }

        private func isAndroidUnavailable(_ attributes: AttributeListSyntax) -> Bool {
            attributes.contains { element in
                guard case .attribute(let a) = element, a.attributeName.trimmedDescription == "available" else { return false }
                let args = a.arguments?.trimmedDescription.replacingOccurrences(of: " ", with: "") ?? ""
                return args.hasPrefix("Android,unavailable")
            }
        }

        private func enterType(_ name: String, kind: TypeDecl.Kind, modifiers: DeclModifierListSyntax,
                               attributes: AttributeListSyntax, inheritance: InheritanceClauseSyntax?,
                               generics: GenericParameterClauseSyntax? = nil, whereClause: GenericWhereClauseSyntax? = nil) {
            let parent = scopes.last
            let path = (parent.map { $0.path + "." } ?? "") + name
            let mods = Set(modifiers.map(\.name.text))
            var decl = TypeDecl(module: module, kind: kind, isPublic: mods.contains("public") || mods.contains("open"),
                                isOpen: mods.contains("open"), isFinal: mods.contains("final"), inherits: names(inheritance),
                                unavailableOnAndroid: isAndroidUnavailable(attributes))
            decl.genericParameters = generics?.parameters.map(\.name.text) ?? []
            for p in generics?.parameters ?? [] {
                if let inherited = p.inheritedType {
                    for t in inherited.trimmedDescription.components(separatedBy: "&") {
                        decl.genericConstraints[p.name.text, default: []].insert(t.trimmingCharacters(in: .whitespaces))
                    }
                }
            }
            for r in whereClause?.requirements ?? [] {
                if case .conformanceRequirement(let c) = r.requirement {
                    for t in c.rightType.trimmedDescription.components(separatedBy: "&") {
                        decl.genericConstraints[c.leftType.trimmedDescription, default: []].insert(t.trimmingCharacters(in: .whitespaces))
                    }
                }
            }
            let isWrapper = attributes.contains { element in
                if case .attribute(let a) = element { return a.attributeName.trimmedDescription == "propertyWrapper" }
                return false
            }
            if isWrapper { result.propertyWrappers.insert(path) }
            result.types[path, default: []].append(decl)
            if parent == nil { result.topLevelNames[module, default: []].insert(name) } else { record(name) }
            result.conformances[path, default: []].formUnion(decl.inherits)
            if kind == .protocol { result.protocols[path] = result.protocols[path] ?? ProtocolInfo() }
            scopes.append((path, false, false, kind == .protocol))
        }

        private func record(_ rawTitle: String, designatedInit: Bool = false, requiredInit: Bool = false) {
            let title = rawTitle.replacingOccurrences(of: "`", with: "")
            guard let scope = scopes.last else {
                result.globals[module, default: []].insert(title)
                return
            }
            result.members[scope.path, default: []].insert(title)
            result.memberBaseNames[scope.path, default: []].insert(SourceIndex.baseName(title))
            if scope.isProtocol && !scope.isExtension {
                result.protocols[scope.path, default: ProtocolInfo()].requirements.insert(title)
            } else if scope.isExtension && !scope.isConstrained {
                result.unconstrainedExtensionMembers[scope.path, default: []].insert(title)
            }
            if !scope.isExtension, let i = result.types[scope.path]?.indices.last {
                if designatedInit { result.types[scope.path]![i].designatedInits.insert(title) }
                if requiredInit { result.types[scope.path]![i].requiredInits.insert(title) }
            }
        }

        // Declarations inside function bodies, closures and accessors are local: not API.
        override func visit(_ node: CodeBlockSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
        override func visit(_ node: AccessorBlockSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

        override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
            enterType(node.name.bareName, kind: .class, modifiers: node.modifiers, attributes: node.attributes, inheritance: node.inheritanceClause,
                      generics: node.genericParameterClause, whereClause: node.genericWhereClause)
            return .visitChildren
        }
        override func visitPost(_ node: ClassDeclSyntax) { scopes.removeLast() }
        override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
            enterType(node.name.bareName, kind: .actor, modifiers: node.modifiers, attributes: node.attributes, inheritance: node.inheritanceClause,
                      generics: node.genericParameterClause, whereClause: node.genericWhereClause)
            return .visitChildren
        }
        override func visitPost(_ node: ActorDeclSyntax) { scopes.removeLast() }
        override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
            enterType(node.name.bareName, kind: .struct, modifiers: node.modifiers, attributes: node.attributes, inheritance: node.inheritanceClause,
                      generics: node.genericParameterClause, whereClause: node.genericWhereClause)
            return .visitChildren
        }
        override func visitPost(_ node: StructDeclSyntax) { scopes.removeLast() }
        override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
            enterType(node.name.bareName, kind: .enum, modifiers: node.modifiers, attributes: node.attributes, inheritance: node.inheritanceClause,
                      generics: node.genericParameterClause, whereClause: node.genericWhereClause)
            return .visitChildren
        }
        override func visitPost(_ node: EnumDeclSyntax) { scopes.removeLast() }
        override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
            enterType(node.name.bareName, kind: .protocol, modifiers: node.modifiers, attributes: node.attributes, inheritance: node.inheritanceClause)
            return .visitChildren
        }
        override func visitPost(_ node: ProtocolDeclSyntax) { scopes.removeLast() }
        override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
            let parent = scopes.last?.path
            let path = (parent.map { $0 + "." } ?? "") + node.name.bareName
            let mods = Set(node.modifiers.map(\.name.text))
            result.types[path, default: []].append(TypeDecl(
                module: module, kind: .typealias, isPublic: mods.contains("public"), isOpen: false, isFinal: false,
                inherits: [], unavailableOnAndroid: isAndroidUnavailable(node.attributes)))
            if parent == nil { result.topLevelNames[module, default: []].insert(node.name.bareName) } else { record(node.name.bareName) }
            result.typealiasTargets[path] = node.initializer.value.trimmedDescription
            return .skipChildren
        }
        override func visit(_ node: AssociatedTypeDeclSyntax) -> SyntaxVisitorContinueKind {
            if let scope = scopes.last {
                result.protocols[scope.path, default: ProtocolInfo()].associatedTypes[node.name.bareName] = node.initializer != nil
                if let inherited = node.inheritanceClause {
                    result.protocols[scope.path]!.associatedTypeConstraints[node.name.bareName] = names(inherited)
                }
                record(node.name.bareName)
            }
            return .skipChildren
        }
        override func visit(_ node: MacroDeclSyntax) -> SyntaxVisitorContinueKind {
            result.globals[module, default: []].insert(node.name.bareName)
            return .skipChildren
        }
        override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
            var name = node.extendedType.trimmedDescription.replacingOccurrences(of: " ", with: "")
            // `extension Swift.Duration` extends `Duration`, as the symbol graphs spell it.
            for prefix in ["Swift.", "Foundation.", "FoundationEssentials."] where name.hasPrefix(prefix) { name.removeFirst(prefix.count) }
            let base = name.components(separatedBy: "<").first ?? name
            scopes.append((base, true, node.genericWhereClause != nil, false))
            result.conformances[base, default: []].formUnion(names(node.inheritanceClause))
            return .visitChildren
        }
        override func visitPost(_ node: ExtensionDeclSyntax) { scopes.removeLast() }

        override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
            let name = node.name.bareName
            let isOperator = name.first.map { !($0.isLetter || $0 == "_" || $0 == "`") } ?? false
            let params = node.signature.parameterClause.parameters
            record(name + (isOperator ? "(" + String(repeating: "_:", count: params.count) + ")" : Self.labels(params)))
            return .skipChildren
        }
        override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
            let mods = Set(node.modifiers.map(\.name.text))
            record("init" + Self.labels(node.signature.parameterClause.parameters),
                   designatedInit: !mods.contains("convenience"), requiredInit: mods.contains("required"))
            return .skipChildren
        }
        override func visit(_ node: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind {
            let labels = node.parameterClause.parameters.map { p in p.secondName != nil ? p.firstName.text + ":" : "_:" }
            record("subscript(" + labels.joined() + ")")
            return .skipChildren
        }
        override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
            let isStatic = node.modifiers.contains { ["static", "class"].contains($0.name.text) }
            if let scope = scopes.last, !scope.isExtension, !isStatic, let i = result.types[scope.path]?.indices.last {
                for binding in node.bindings where binding.accessorBlock == nil {
                    if let id = binding.pattern.as(IdentifierPatternSyntax.self) { result.types[scope.path]![i].storedProperties.append(id.identifier.bareName) }
                }
            }
            for binding in node.bindings {
                if let id = binding.pattern.as(IdentifierPatternSyntax.self) { record(id.identifier.bareName) }
                if let tuple = binding.pattern.as(TuplePatternSyntax.self) {
                    for e in tuple.elements { if let id = e.pattern.as(IdentifierPatternSyntax.self) { record(id.identifier.bareName) } }
                }
            }
            return .skipChildren
        }
        override func visit(_ node: EnumCaseDeclSyntax) -> SyntaxVisitorContinueKind {
            for element in node.elements {
                var title = element.name.bareName
                if let params = element.parameterClause?.parameters {
                    title += "(" + params.map { ($0.firstName?.text ?? "_") + ":" }.joined() + ")"
                }
                record(title)
            }
            return .skipChildren
        }

        static func labels(_ params: FunctionParameterListSyntax) -> String {
            "(" + params.map { $0.firstName.text + ":" }.joined() + ")"
        }
    }
}

extension TokenSyntax {
    /// The identifier without backticks: `` `Type` `` declares `Type`, as the symbol graphs spell it.
    var bareName: String { text.replacingOccurrences(of: "`", with: "") }
}
