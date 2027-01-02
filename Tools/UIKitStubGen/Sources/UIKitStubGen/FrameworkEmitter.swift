import Foundation

/// What the generator learned about one framework module, for build/stubgen-report.txt and `make coverage`.
struct FrameworkReport {
    var module: String
    var iosModules: [String]
    /// iOS symbols considered (types, members and globals, after dropping macros, unavailable and underscored API).
    var iosSymbols = 0
    var handWritten = 0
    var real = 0
    var stubs = 0
    var unavailable = 0
    var skipped: [(path: String, reason: String)] = []
    /// Things worth knowing that aren't skips: unavailable attributes left off protocol witnesses, conformances
    /// dropped, initializers that became convenience ones.
    var notes: [(path: String, note: String)] = []
    /// Unavailable/<Module>.tsv entries that matched no iOS declaration the generator looked at.
    var unmatchedUnavailable: [String] = []
    /// Unavailable entries a type's entry already covers.
    var redundantUnavailable: [String] = []

    var generatedFiles = 0
}

/// A protocol's requirements as iOS declares them, from any module's graphs.
struct ProtocolSummary {
    var path: String
    var requirements: [Symbol] = []
    var optionalRequirements: Set<String> = []
    /// Associated type name → has a default.
    var associatedTypes: [String: Bool] = [:]
    /// Titles of members declared in unconstrained extensions (default implementations).
    var defaults: Set<String> = []
    var inherits: [String] = []

    static func from(_ node: TypeNode) -> ProtocolSummary {
        var p = ProtocolSummary(path: node.dottedPath)
        for m in node.members {
            if m.kindID == "swift.associatedtype" {
                p.associatedTypes[m.name] = m.declaration.contains(" = ")
                continue
            }
            if let optional = node.requirements[m.usr] {
                p.requirements.append(m)
                if optional { p.optionalRequirements.insert(m.name) }
            } else if Emitter.whereClause(m) == nil {
                p.defaults.insert(m.name)
            }
        }
        p.inherits = node.conformances
        return p
    }
}

/// Context shared by every framework module's generation.
struct FrameworkWorld {
    var config: Config
    var package: PackageGraph
    /// Hand-written declarations of every module, plus the generated code of the modules done so far.
    var index: SourceIndex
    var androidPaths: Set<String>
    var androidTypeNames: Set<String>
    var androidClasses: Set<String>
    var androidNSObjectMembers: Set<String>
    /// Protocols from every iOS graph read: path → summary.
    var protocols: [String: ProtocolSummary] = [:]
    /// Associated type names from every graph, which resolve inside conforming types.
    var associatedTypeNames: Set<String> = []
    /// Protocols iOS makes `Never` conform to.
    var neverConformances: Set<String> = []
    /// Modules a generated file may import (libraries, not implementation details).
    var apiModules: Set<String>
    /// Every iOS class's superclass and conformances, from every graph read.
    var superclasses: [String: String] = [:]
    var classConformances: [String: [String]] = [:]

    mutating func addClasses(of model: Model) {
        for node in model.types.values where node.isClass && node.symbol != nil {
            if let s = node.superclass { superclasses[node.dottedPath] = s }
            classConformances[node.dottedPath] = node.conformances
        }
    }
}

/// Writes one framework module's missing API as stubs that trap, in `Sources/<Module>/Generated`.
struct FrameworkEmitter {
    let module: String
    var model: Model
    var world: FrameworkWorld
    let values: ConstantValues
    let unavailable: UnavailableList
    var report: FrameworkReport
    let trapName: String
    let visible: Set<String>

    /// Types to generate: dotted path → node.
    private(set) var generated: [String: TypeNode] = [:]
    /// Types that exist elsewhere (visible) whose missing members go in extensions.
    private(set) var extended: [String: TypeNode] = [:]
    private var knownNames: Set<String> = []
    /// Dotted paths of every type that will exist: visible, Android's and generated.
    private var knownTypePaths: Set<String> = []
    /// Type path → names of the types generated inside it.
    private var nestedNames: [String: Set<String>] = [:]

    /// Names visible unqualified inside the type at `path` and its parents: their nested types, here or elsewhere.
    private func scopeNames(_ pathComponents: ArraySlice<String>) -> Set<String> {
        var names = Set<String>()
        var prefix: [String] = []
        for c in pathComponents {
            prefix.append(c)
            let dotted = prefix.joined(separator: ".")
            names.formUnion(nestedNames[dotted] ?? [])
            if let node = model.types[dotted], extended[dotted] != nil || generated[dotted] != nil {
                for n in node.nested where generated[n.dottedPath] != nil { names.insert(n.name) }
                if let sup = node.superclass { names.formUnion(nestedTypeNames(of: sup)) }
            }
            names.formUnion(nestedTypeNames(of: dotted))
        }
        return names
    }

    /// Nested types declared by hand or by Android in the type at `path`.
    private func nestedTypeNames(of path: String) -> Set<String> {
        var names = Set<String>()
        for title in world.index.members[path] ?? [] where world.index.types[path + "." + title] != nil { names.insert(title) }
        if let cached = androidNested[path] { names.formUnion(cached) }
        return names
    }

    private var androidNested: [String: Set<String>] = [:]
    /// Type name → reason, for types that are unavailable on Android.
    private var unavailableNames: [String: String] = [:]
    /// Final conformances of generated types.
    private var conformances: [String: [String]] = [:]
    var emittedConformances: [String: [String]] { conformances }
    /// Titles each generated type ends up with (members, nested types, generic parameters).
    private var emittedTitles: [String: Set<String>] = [:]
    private var usedImports = Set<String>()
    /// Names of protocol requirements declared with a result builder over `Self` or its associated types.
    private let selfBuilderRequirements: Set<String>

    init(module: String, iosModules: [String], model: Model, world: FrameworkWorld, values: ConstantValues,
         unavailable: UnavailableList, trapName: String) {
        self.module = module
        self.model = model
        self.world = world
        self.values = values
        self.unavailable = unavailable
        self.trapName = trapName
        report = FrameworkReport(module: module, iosModules: iosModules)
        // What generated code can name: the library modules this one depends on (and so imports), not their
        // implementation details.
        var v = world.package.closure(of: module).filter { world.apiModules.contains($0) }
        v.insert(module)
        for p in world.package.products(of: module) where world.apiModules.contains(p.product) { v.insert(p.product) }
        visible = v
        var builders = Set<String>()
        for p in world.protocols.values {
            for r in p.requirements where r.declaration.contains("Builder<Self") { builders.insert(r.name) }
        }
        selfBuilderRequirements = builders
    }

    // MARK: - Unavailable shells

    /// What an empty stand-in for another framework's type is declared as.
    enum ShellKind: Equatable {
        case `class`
        case `protocol`(classBound: Bool)
        case `struct`
        case `typealias`(String)
    }

    /// Other frameworks' types the module's unavailable list names, which Android doesn't have (`MTLTexture` for
    /// Core Image's Metal API, `WorkGroup` for the workgroups `os` extends): the module declares each as an empty
    /// type marked unavailable, so the API that names it is generated, unavailable, rather than left out.
    private(set) var shells: [(name: String, kind: ShellKind, reason: String)] = []
    /// Shell name → the nested types declarations here name in it (`CKAsset.ExportedAssetID`), and their kinds.
    private var shellNested: [String: [String: ShellKind]] = [:]
    /// Reasons of the listed types that are shells here or in a module this one depends on.
    private var shellReasons: [String: String] = [:]

    /// The kind of the type a symbol graph USR names: `c:objc(cs)X` a class, `c:objc(pl)X` an Objective-C
    /// protocol, `s:…P` a Swift protocol, `s:…C` a Swift class; anything else (C typedefs, enums and structs,
    /// Swift structs, enums and typealiases) a struct.
    static func shellKind(usr: String) -> ShellKind {
        if usr.hasPrefix("c:objc(cs)") { return .class }
        if usr.hasPrefix("c:objc(pl)") { return .protocol(classBound: true) }
        if usr.hasPrefix("s:") {
            if usr.hasSuffix("P") { return .protocol(classBound: false) }
            if usr.hasSuffix("C") { return .class }
        }
        return .struct
    }

    /// Finds the list's top-level entries that name no type of this module but another framework's, which some
    /// declaration here names or extends (and never with generic arguments).
    private mutating func findShells() {
        var wanted: [String: String] = [:]
        for (path, reason) in unavailable.entries where !path.contains("/") && !path.contains("(") {
            if model.types[path]?.symbol != nil { continue }
            wanted[path] = reason
        }
        guard !wanted.isEmpty else { return }
        var kinds: [String: ShellKind] = [:]
        var generic = Set<String>()
        func scan(_ s: Symbol) {
            let fragments = s.declarationFragments
            for (i, f) in fragments.enumerated() where f.kind == "typeIdentifier" && wanted[f.spelling] != nil {
                if i + 1 < fragments.count, fragments[i + 1].spelling.hasPrefix("<") { generic.insert(f.spelling) }
                if i >= 1, fragments[i - 1].spelling.hasSuffix(".") { continue }
                if kinds[f.spelling] == nil { kinds[f.spelling] = Self.shellKind(usr: f.preciseIdentifier ?? "") }
                // `Shell.Nested`, one level deep.
                if i + 2 < fragments.count, fragments[i + 1].spelling == ".", fragments[i + 2].kind == "typeIdentifier" {
                    let nested = fragments[i + 2]
                    if i + 3 < fragments.count, fragments[i + 3].spelling.hasPrefix("<") || fragments[i + 3].spelling == "." {
                        generic.insert(f.spelling)
                    } else {
                        shellNested[f.spelling, default: [:]][nested.spelling] = Self.shellKind(usr: nested.preciseIdentifier ?? "")
                    }
                }
            }
        }
        for node in model.types.values.sorted(by: { $0.dottedPath < $1.dottedPath }) {
            if node.symbol == nil, wanted[node.dottedPath] != nil, let k = node.members.lazy.compactMap({ $0.swiftExtension?.typeKind }).first {
                kinds[node.dottedPath] = k == "swift.class" ? .class : k == "swift.protocol" ? .protocol(classBound: false) : .struct
            }
            if let symbol = node.symbol { scan(symbol) }
            node.members.forEach(scan)
        }
        model.globals.forEach(scan)
        for (name, kind) in kinds.sorted(by: { $0.key < $1.key }) where !generic.contains(name) {
            guard let reason = unavailable.ownReason(for: [name]) else { continue }
            shellReasons[name] = reason
            // A module this one depends on declares it already (its own shell, or the real type).
            if isVisible(name) { continue }
            if let other = world.index.types[name]?.first {
                // Another module's typealias of that name can be repeated: aliases of one type don't clash. Any
                // other type of that name would make the name ambiguous where both modules are imported.
                guard other.kind == .typealias, let target = world.index.typealiasTargets[name] else { shellReasons[name] = nil; continue }
                shells.append((name, .typealias(target), reason))
                continue
            }
            shells.append((name, kind, reason))
        }
    }

    /// `_UnavailableTypes.swift`: the shells.
    private func shellSource() -> String {
        func declaration(_ name: String, _ kind: ShellKind, body: String) -> String {
            switch kind {
            case .class: return "public final class \(name) {\(body)}"
            case .protocol(let classBound): return "public protocol \(name)\(classBound ? ": AnyObject" : "") {}"
            case .struct: return "public struct \(name): Sendable {\(body)}"
            case .typealias(let target): return "public typealias \(name) = \(target)"
            }
        }
        var out = ""
        for shell in shells {
            var body = ""
            if let nested = shellNested[shell.name], !nested.isEmpty {
                body = "\n" + nested.sorted(by: { $0.key < $1.key }).map { n, k in
                    // A protocol can't be nested in a protocol; a nested one stands in as a struct.
                    "    " + declaration(n, k == .protocol(classBound: true) || k == .protocol(classBound: false) ? .struct : k, body: "")
                }.joined(separator: "\n") + "\n"
            }
            out += UnavailableList.attribute(shell.reason) + "\n" + declaration(shell.name, shell.kind, body: body) + "\n\n"
        }
        return out
    }

    // MARK: - Classification

    private func isVisible(_ path: String) -> Bool {
        (world.index.types[path] ?? []).contains { visible.contains($0.module) && ($0.isPublic || $0.module == module) } || isAndroidType(path)
    }

    private func isAndroidType(_ path: String) -> Bool {
        world.androidPaths.contains(path) && (world.androidTypeNames.contains(path.components(separatedBy: ".").last ?? path))
    }

    /// Decides, for every type in the model, whether it's generated, extended or left out.
    mutating func classify() {
        for p in world.androidPaths {
            let parts = p.components(separatedBy: ".")
            if parts.count >= 2, world.androidTypeNames.contains(parts.last!), world.androidTypeNames.contains(parts[parts.count - 2]) {
                androidNested[parts.dropLast().joined(separator: "."), default: []].insert(parts.last!)
            }
        }
        var candidates: [String: TypeNode] = [:]
        // Parents first.
        let nodes = model.types.values.sorted { ($0.path.count, $0.dottedPath) < ($1.path.count, $1.dottedPath) }
        for node in nodes {
            let path = node.dottedPath
            if let parent = node.parent?.dottedPath, candidates[parent] == nil && extended[parent] == nil {
                if node.symbol != nil { skip(path, "its parent type isn't generated") }
                continue
            }
            let declared = world.index.declaringModules(path)
            if !declared.isEmpty || isAndroidType(path) {
                if isVisible(path) {
                    if declared.contains(where: { m in world.index.types[path]?.contains { $0.module == m && $0.kind == .protocol } == true })
                        || world.index.types[path]?.first?.kind != .typealias {
                        extended[path] = node
                    }
                } else {
                    skip(path, "declared in \(declared.sorted().joined(separator: ", ")), which \(module) doesn't depend on")
                }
                continue
            }
            guard node.symbol != nil else {
                // An external type this module extends, which doesn't exist on Android.
                for m in node.members { skip(m.path, "extends \(path), which Android doesn't have") }
                continue
            }
            if node.path.count == 1 {
                let clashing = world.index.topLevelNames.filter { $0.key != module && $0.value.contains(node.name) }.map(\.key)
                if !clashing.isEmpty {
                    skip(path, "a type of that name is declared in \(clashing.sorted().joined(separator: ", "))")
                    continue
                }
            }
            if node.parent?.isProtocol == true || (node.parent.map { extended[$0.dottedPath] != nil } ?? false
                && world.index.types[node.parent!.dottedPath]?.first?.kind == .protocol) {
                skip(path, "nested in a protocol")
                continue
            }
            if node.kind == "swift.typealias", let parent = node.parent, Self.sequenceAssociatedTypes.contains(node.name),
               parent.conformances.contains(where: { Self.sequenceProtocols.contains($0) }) {
                skip(path, "a Sequence or Collection typealias, and the conformance isn't generated")
                continue
            }
            if node.kind == "swift.typealias", let s = node.symbol, Self.isOpaqueTypealias(s) {
                skip(path, "an opaque typealias, which only the compiler can infer")
                continue
            }
            if let s = node.symbol, s.declaration.contains("@resultBuilder"),
               !node.members.contains(where: { ["buildBlock", "buildPartialBlock"].contains(SourceIndex.baseName($0.name)) && opaqueResultProblem($0) == nil }) {
                skip(path, "a result builder whose build methods return opaque types Never can't stand in for")
                continue
            }
            candidates[path] = node
        }

        // Drop candidates whose declaration names a type that won't exist, until nothing changes.
        // Names an unqualified reference can mean: top-level types, plus (per declaration) the nested types of the
        // types it's in, which `scopeNames` adds.
        var base = config.builtinNames.union(world.associatedTypeNames)
        for p in world.androidPaths where !p.contains(".") && world.androidTypeNames.contains(p) { base.insert(p) }
        findShells()
        for shell in shells { base.insert(shell.name) }
        var shellPaths = Set<String>()
        for shell in shells {
            shellPaths.insert(shell.name)
            guard shell.kind == .class || shell.kind == .struct else { shellNested[shell.name] = nil; continue }
            for nested in (shellNested[shell.name] ?? [:]).keys { shellPaths.insert(shell.name + "." + nested) }
        }
        for (path, decls) in world.index.types where !path.contains(".") && decls.contains(where: { visible.contains($0.module) && ($0.isPublic || $0.module == module) }) {
            base.insert(path)
        }
        var baseTypePaths = shellPaths
        for (path, decls) in world.index.types where decls.contains(where: { visible.contains($0.module) }) { baseTypePaths.insert(path) }
        for p in world.androidPaths where world.androidTypeNames.contains(p.components(separatedBy: ".").last ?? p) { baseTypePaths.insert(p) }
        var changed = true
        while changed {
            changed = false
            knownNames = base
            knownTypePaths = baseTypePaths.union(candidates.keys).union(extended.keys)
            for node in candidates.values where node.path.count == 1 { knownNames.insert(node.name) }
            for node in extended.values where node.path.count == 1 { knownNames.insert(node.name) }
            nestedNames = [:]
            for node in candidates.values { if let parent = node.parent { nestedNames[parent.dottedPath, default: []].insert(node.name) } }
            for (path, node) in candidates.sorted(by: { $0.key < $1.key }) {
                guard let symbol = node.symbol else { continue }
                var reason: String?
                if let missing = unresolved(symbol, generics: node.parent?.genericParameterNames ?? []) {
                    reason = "names \(missing), which doesn't exist on Android"
                } else if node.isClass, let sup = node.superclass, sup != "NSObject",
                          !(knownNames.contains(sup) || candidates[sup] != nil || isVisible(sup)) {
                    reason = "its superclass \(sup) doesn't exist here"
                } else if let parent = node.parent?.dottedPath, candidates[parent] == nil && extended[parent] == nil {
                    reason = "its parent type isn't generated"
                } else if let raw = node.rawValueType, let missing = unresolvedType(raw) {
                    reason = "its raw value type names \(missing), which doesn't exist on Android"
                } else if node.isCStruct, let field = node.members.first(where: { $0.kindID == "swift.property" && unresolved($0, generics: []) != nil }) {
                    reason = "its field \(field.name) names \(unresolved(field, generics: []) ?? "?"), which doesn't exist on Android"
                } else if node.isClass, let sup = node.superclass, let s = model.types[sup], !ownGenericParameters(s).isEmpty,
                          ownGenericParameters(s).count != ownGenericParameters(node).count {
                    reason = "its superclass \(sup) is generic, and the graph doesn't say with which arguments"
                } else if node.isClass, let sup = node.superclass, sup != "NSObject", world.androidClasses.contains(sup) {
                    reason = "it subclasses Foundation's \(sup), whose required initializers it would need"
                } else if let why = Self.unsupported(symbol) {
                    reason = why
                } else if let parent = node.parent?.dottedPath, let why = memberProblem(symbol, existing: extended[parent] != nil ? parent : nil) {
                    reason = why
                } else if node.kind == "swift.typealias", node.parent != nil, Emitter.whereClause(symbol) != nil {
                    reason = "a typealias of a constrained extension"
                } else if node.kind == "swift.typealias", let parent = node.parent?.dottedPath, world.index.types[parent] != nil,
                          world.associatedTypeNames.contains(node.name) {
                    reason = "it binds an associated type the hand-written type already binds"
                } else if symbol.declaration.contains("@resultBuilder"),
                          !node.members.contains(where: { ["buildBlock", "buildPartialBlock"].contains(SourceIndex.baseName($0.name))
                              && opaqueResultProblem($0) == nil && unresolved($0, generics: node.genericParameterNames) == nil }) {
                    reason = "a result builder none of whose build methods can be generated"
                } else if symbol.isBridgedErrorStruct, candidates[path + ".Code"] == nil {
                    reason = "its Code enum isn't in the graph"
                }
                if let reason {
                    skip(path, reason)
                    candidates[path] = nil
                    changed = true
                }
            }
        }
        generated = candidates
        knownTypePaths = baseTypePaths.union(generated.keys).union(extended.keys)

        // Unavailable types: listed ones, hand-written ones, and generated subclasses of either.
        // Top-level types by name; nested ones by path, as a bare name could be anything (a generic parameter).
        for (path, decls) in world.index.types where decls.contains(where: \.unavailableOnAndroid) {
            if path.contains(".") { unavailableNestedPaths[path] = "see its declaration" } else { unavailableNames[path] = "see its declaration" }
        }
        for (path, node) in generated {
            guard let r = unavailable.reason(for: node.path) else { continue }
            if node.path.count == 1 { unavailableNames[node.name] = r } else { unavailableNestedPaths[path] = r }
        }
        for (name, reason) in shellReasons { unavailableNames[name] = reason }
        memberNames = computeMemberNames()
        wrapperNames = Set(world.index.propertyWrappers.map { String($0.split(separator: ".").last!) })
        for node in model.types.values where node.symbol?.declaration.contains("@propertyWrapper") == true && generated[node.dottedPath] != nil {
            wrapperNames.insert(node.name)
        }
        var more = true
        while more {
            more = false
            for node in generated.values where node.path.count == 1 && unavailableNames[node.name] == nil {
                if let sup = node.superclass, let r = unavailableNames[sup] { unavailableNames[node.name] = r; more = true }
            }
        }
    }

    private var config: Config { world.config }

    private mutating func skip(_ path: String, _ reason: String) {
        report.skipped.append((path, reason))
        skippedPaths.insert(path)
    }
    private var skippedPaths: Set<String> = []

    /// The first type name in `symbol`'s declaration (or a custom attribute such as a result builder) that won't exist.
    func unresolved(_ symbol: Symbol, generics: Set<String>) -> String? {
        var local = generics
        local.formUnion(symbol.swiftGenerics?.parameters?.map(\.name) ?? [])
        local.formUnion(scopeNames(symbol.pathComponents[...]))
        var previousWasAt = false
        let fragments = symbol.declarationFragments
        for (i, f) in fragments.enumerated() {
            defer { previousWasAt = f.kind == "attribute" && f.spelling.trimmingCharacters(in: .whitespaces) == "@" }
            if f.kind == "typeIdentifier" {
                let name = f.spelling
                // `Self.Assoc` in a protocol: the associated type must be there.
                if i >= 2, fragments[i - 1].spelling == ".", fragments[i - 2].spelling == "Self", fragments[i - 2].kind != "typeIdentifier" {
                    let owner = symbol.pathComponents.dropLast().joined(separator: ".")
                    if model.types[owner]?.isProtocol == true || world.index.protocols[owner] != nil,
                       !protocolHas(owner, associatedType: name), !knownTypePaths.contains(owner + "." + name) {
                        return "Self." + name
                    }
                    continue
                }
                // `Outer<A, B>.Inner`
                if i >= 1, fragments[i - 1].kind == "text", fragments[i - 1].spelling.hasSuffix(">."), let owner = genericOwner(fragments, before: i - 1),
                   !local.contains(owner), owner != "Self" {
                    if let missing = qualifiedProblem([owner, name]) { return missing }
                    continue
                }
                // `Outer.Inner`: the nested type must exist, not just some type of that name.
                if i >= 2, fragments[i - 1].kind == "text", fragments[i - 1].spelling == ".", fragments[i - 2].kind == "typeIdentifier" {
                    var chain = [name]
                    var j = i - 2
                    while j >= 0, fragments[j].kind == "typeIdentifier" {
                        chain.insert(fragments[j].spelling, at: 0)
                        if j >= 2, fragments[j - 1].kind == "text", fragments[j - 1].spelling == ".", fragments[j - 2].kind == "typeIdentifier" { j -= 2 } else { break }
                    }
                    if local.contains(chain[0]) {
                        if chain[0] == "Self" {
                            // `Self.X` in a protocol: one of its associated types.
                            let owner = symbol.pathComponents.dropLast().joined(separator: ".")
                            if protocolHas(owner, associatedType: chain[1]) || knownTypePaths.contains(owner + "." + chain[1]) { continue }
                        }
                        if !dependentMemberExists(chain[0], chain[1], in: symbol) { return chain.joined(separator: ".") }
                        continue
                    }
                    if chain[0] == "Self" || ["Swift", "Foundation", "Dispatch", "_Concurrency"].contains(chain[0]) || world.package.targets[chain[0]] != nil { continue }
                    if let missing = qualifiedProblem(chain) { return missing }
                    continue
                }
                if knownNames.contains(name) || local.contains(name) { continue }
                return name
            }
            if f.kind == "attribute" {
                var name = f.spelling.trimmingCharacters(in: .whitespaces)
                if name.hasPrefix("@") { name.removeFirst() } else if !previousWasAt { continue }
                name = String(name.prefix { $0.isLetter || $0.isNumber || $0 == "_" })
                guard let first = name.first, first.isUppercase, !Self.builtinAttributes.contains(name) else { continue }
                if knownNames.contains(name) || local.contains(name) { continue }
                return name
            }
        }
        return nil
    }

    /// `Owner.Name` that won't exist: neither a known nested type nor an associated type the owner surely has.
    private func qualifiedProblem(_ chain: [String]) -> String? {
        let dotted = chain.joined(separator: ".")
        guard !knownTypePaths.isEmpty, !knownTypePaths.contains(dotted) else { return nil }
        let name = chain.last!
        let ownerPath = chain.dropLast().joined(separator: ".")
        // A generated type has exactly the nested types generated in it.
        guard world.associatedTypeNames.contains(name), world.index.types[ownerPath] != nil || model.types[ownerPath] == nil else { return dotted }
        if world.index.types[ownerPath] != nil {
            if world.index.hasMember(ownerPath, name) { return nil }
            // Only a defaulted associated type is sure to be there without the type naming it.
            let protos = (world.index.conformances[ownerPath] ?? []).union(world.index.types[ownerPath]?.flatMap(\.inherits) ?? [])
            if !protos.contains(where: { protocolDefaults($0, associatedType: name) }) { return dotted }
        }
        return nil
    }

    private func protocolDefaults(_ proto: String, associatedType name: String, depth: Int = 0) -> Bool {
        guard depth < 8 else { return false }
        if let hand = world.index.protocols[proto] {
            if hand.associatedTypes[name] == true { return true }
            return (world.index.types[proto]?.first?.inherits ?? []).contains { protocolDefaults($0, associatedType: name, depth: depth + 1) }
        }
        return world.protocols[proto]?.associatedTypes[name] == true
    }

    /// The type before the generic arguments that end at `fragments[end]` (`Outer` of `Outer<A, B>.`).
    private func genericOwner(_ fragments: [Symbol.Fragment], before end: Int) -> String? {
        var depth = 0
        var j = end
        while j >= 0 {
            let f = fragments[j]
            if f.kind == "text" {
                for c in f.spelling.reversed() {
                    if c == ">" { depth += 1 }
                    if c == "<" { depth -= 1 }
                }
                if depth <= 0 {
                    guard f.spelling.hasPrefix("<"), j >= 1, fragments[j - 1].kind == "typeIdentifier" else { return nil }
                    return fragments[j - 1].spelling
                }
            }
            j -= 1
        }
        return nil
    }

    /// A member's signature with typealiases resolved (`CFString` is `String` here), so overloads that differ only
    /// by an alias count as one.
    func signature(_ m: Symbol) -> String {
        var sig = Signature.of(m)
        for f in m.declarationFragments where f.kind == "typeIdentifier" {
            if let target = world.index.typealiasTargets[f.spelling], !target.contains(" ") || target.hasPrefix("[") {
                sig = sig.replacingOccurrences(of: #"\b\#(f.spelling)\b"#, with: target.replacingOccurrences(of: " ", with: ""), options: .regularExpression)
            }
        }
        return sig
    }

    /// Whether `Param.Member` names something: the generic parameter is constrained to a protocol with that
    /// associated type, or made equal to a type with that nested type.
    private func dependentMemberExists(_ param: String, _ member: String, in s: Symbol) -> Bool {
        let constraints = (s.swiftGenerics?.constraints ?? []) + (s.swiftExtension?.constraints ?? [])
        for c in constraints where c.lhs == param {
            switch c.kind {
            case "sameType":
                if knownTypePaths.contains(c.rhs + "." + member) { return true }
            default:
                if protocolHas(c.rhs, associatedType: member) { return true }
            }
        }
        return false
    }

    private func protocolHas(_ proto: String, associatedType name: String, depth: Int = 0) -> Bool {
        guard depth < 8 else { return false }
        if let hand = world.index.protocols[proto] {
            // The protocol that exists decides.
            if hand.associatedTypes[name] != nil { return true }
            return (world.index.types[proto]?.first?.inherits ?? []).contains { protocolHas($0, associatedType: name, depth: depth + 1) }
        }
        if let node = model.types[proto], node.isProtocol {
            // This module's protocol: what gets generated decides.
            if node.members.contains(where: { $0.kindID == "swift.associatedtype" && $0.name == name && assocResolves($0, in: node) }) { return true }
            return node.conformances.contains { protocolHas($0, associatedType: name, depth: depth + 1) }
        }
        if world.protocols[proto]?.associatedTypes[name] != nil { return true }
        if world.index.protocols[proto]?.associatedTypes[name] != nil { return true }
        let inherited = (world.protocols[proto]?.inherits ?? []) + (world.index.types[proto]?.first?.inherits ?? [])
        return inherited.contains { protocolHas($0, associatedType: name, depth: depth + 1) }
    }

    /// Constraints Swift rejects for a stub: `T == Never` where `T` has to conform to a protocol Never doesn't.
    private func constraintProblem(_ s: Symbol) -> String? {
        for c in s.swiftExtension?.constraints ?? [] where c.kind == "sameType" && c.rhs == "Never" {
            return "a \(c.lhs) == Never extension"
        }
        return nil
    }

    /// Protocols in `some P` results: a trapping body returns `Never`, which must conform.
    private func opaqueResultProblem(_ s: Symbol) -> String? {
        guard let problem = rawOpaqueResultProblem(s) else { return nil }
        // API marked unavailable never runs: returning a value of the right type is enough.
        if unavailable.lists(s.pathComponents), opaqueStandIn(s) != nil { return nil }
        return problem
    }

    /// For a declaration returning `some P` or `X<some P>`, an expression of such a type it can return without
    /// computing anything: `self` in an extension of `P`, or a parameter of generic type `T: P` (or `X<T>`).
    func opaqueStandIn(_ s: Symbol) -> String? {
        let text = Declaration(s).text
        guard let arrow = Self.resultArrow(text) else { return nil }
        var result = String(text[arrow...]).trimmingCharacters(in: .whitespaces)
        if result.hasPrefix("->") { result = String(result.dropFirst(2)).trimmingCharacters(in: .whitespaces) }
        if let w = result.range(of: " where ") { result = String(result[..<w.lowerBound]) }
        result = result.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let some = result.range(of: "some ") else { return nil }
        let proto = String(result[some.upperBound...].prefix { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." })
        guard !proto.isEmpty, result[some.upperBound...].dropFirst(proto.count).allSatisfy({ $0 == ">" }) else { return nil }
        let wrapper = String(result[..<some.lowerBound])
        guard wrapper.isEmpty || wrapper.hasSuffix("<") else { return nil }
        if wrapper.isEmpty, s.pathComponents.dropLast().joined(separator: ".") == proto, !Declaration(s).isStatic { return "self" }
        let constraints = (s.swiftGenerics?.constraints ?? []) + (s.swiftExtension?.constraints ?? [])
        for p in s.functionSignature?.parameters ?? [] {
            let type = (p.declarationFragments ?? []).drop(while: { $0.kind != "text" || !$0.spelling.contains(":") }).dropFirst()
                .map(\.spelling).joined().trimmingCharacters(in: .whitespaces)
            var generic = type
            if !wrapper.isEmpty {
                guard type.hasPrefix(wrapper), type.hasSuffix(">") else { continue }
                generic = String(type.dropFirst(wrapper.count).dropLast())
            }
            guard Self.isTypeSpelling(generic), constraints.contains(where: { $0.kind == "conformance" && $0.lhs == generic && $0.rhs == proto }) else { continue }
            let name = p.internalName ?? p.name
            return name == "_" ? nil : name
        }
        return nil
    }

    private func rawOpaqueResultProblem(_ s: Symbol) -> String? {
        let text = Declaration(s).text
        var result = ""
        if let arrow = Self.resultArrow(text) {
            result = String(text[arrow...])
        } else if s.kindID.hasSuffix("property") || s.kindID == "swift.var", let colon = text.firstIndex(of: ":") {
            result = String(text[text.index(after: colon)...])
        }
        if let w = result.range(of: " where ") { result = String(result[..<w.lowerBound]) }
        guard let r = result.range(of: "some ") else { return nil }
        let head = result[..<r.lowerBound].trimmingCharacters(in: .whitespaces)
        if !head.isEmpty && head != "(" && head != "sending" { return "an opaque type inside \(result.trimmingCharacters(in: .whitespaces)), which a stub can't return" }
        var rest = Substring(result[r.upperBound...])
        // `some P & Q`: Never has to conform to each.
        while true {
            let name = String(rest.prefix { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." })
            let afterName = rest.dropFirst(name.count)
            if afterName.hasPrefix("<") { return "an opaque \(name)<…> result, which a stub can't return" }
            let bare = name.hasPrefix("Swift.") ? String(name.dropFirst(6)) : name
            if !(Self.neverStandardConformances.contains(bare) || world.index.conformances["Never"]?.contains(bare) == true) {
                return "an opaque \(name) result, and Never doesn't conform to \(name) here"
            }
            let trimmed = afterName.drop { $0 == " " }
            guard trimmed.hasPrefix("&") else { return nil }
            rest = trimmed.dropFirst().drop { $0 == " " }
        }
    }

    /// Where a function's result type starts: after the `->` that follows its parameter list.
    static func resultArrow(_ text: String) -> String.Index? {
        guard let open = text.firstIndex(of: "(") else { return nil }
        var depth = 0
        var i = open
        while i < text.endIndex {
            let c = text[i]
            if c == "(" { depth += 1 }
            if c == ")" { depth -= 1; if depth == 0 { break } }
            i = text.index(after: i)
        }
        guard i < text.endIndex, let arrow = text[i...].range(of: "-> ") else { return nil }
        // Only effects may stand between the parameters and the arrow.
        let between = text[text.index(after: i)..<arrow.lowerBound]
            .replacingOccurrences(of: #"throws\([^)]*\)"#, with: "throws", options: .regularExpression)
        guard between.split(separator: " ").allSatisfy({ ["async", "throws", "rethrows"].contains($0) }) else { return nil }
        return arrow.upperBound
    }

    /// Standard-library protocols `Never` conforms to on every platform.
    static let neverStandardConformances: Set<String> = [
        "Error", "Sendable", "SendableMetatype", "Equatable", "Hashable", "Comparable", "Identifiable", "Codable",
        "Encodable", "Decodable", "Copyable", "Escapable", "BitwiseCopyable",
    ]

    /// The first name in a type's spelling that won't exist.
    func unresolvedType(_ text: String) -> String? {
        var name = ""
        for c in text + " " {
            if c.isLetter || c.isNumber || c == "_" { name.append(c); continue }
            if !name.isEmpty, name.first!.isUppercase || name.first == "_", !knownNames.contains(name) { return name }
            name = ""
        }
        return nil
    }

    /// Declarations Swift can't write as a stub: lifetime-dependent spans, and ObjC protocols used as generic
    /// arguments (they conform to themselves only in Objective-C).
    static func unsupported(_ s: Symbol) -> String? {
        let text = s.declaration
        for span in ["RawSpan", "MutableRawSpan", "OutputRawSpan", "Span", "MutableSpan", "OutputSpan", "UTF8Span"] {
            if s.declarationFragments.contains(where: { $0.kind == "typeIdentifier" && $0.spelling == span }) {
                return "lifetime-dependent \(span)"
            }
        }
        if text.contains("@_lifetime") || text.contains("~Escapable") { return "lifetime dependence" }
        if existentialGenericArgument(text) { return "an Objective-C protocol as a generic argument" }
        if text.contains("Unmanaged<") { return "Unmanaged CoreFoundation references" }
        if text.hasPrefix("typealias ") || text.contains(" typealias ") {
            if !text.contains(" = ") { return "a typealias inferred from a conformance" }
        }
        return nil
    }

    /// Whether `any P` appears as a generic argument for a protocol other than `Error` (which conforms to itself).
    static func existentialGenericArgument(_ text: String) -> Bool {
        let chars = Array(text)
        var depth = 0
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "<" { depth += 1 }
            if c == ">" && (i == 0 || chars[i - 1] != "-") { depth -= 1 }
            if depth > 0, c == "a", i + 4 < chars.count, String(chars[i..<(i + 4)]) == "any ",
               i == 0 || !(chars[i - 1].isLetter || chars[i - 1].isNumber) {
                let name = String(chars[(i + 4)...].prefix { $0.isLetter || $0.isNumber || $0 == "_" })
                if !["Error", "Sendable"].contains(name) { return true }
            }
            i += 1
        }
        return false
    }

    static let builtinAttributes: Set<String> = ["MainActor", "Sendable", "Published", "State", "Binding", "ObservedObject",
                                                 "Environment", "IBOutlet", "IBAction", "IBInspectable", "NSCopying",
                                                 "NSManaged", "GKInspectable"]

    /// The reason a declaration is unavailable: listed itself, or naming an unavailable type.
    private func unavailableReason(_ s: Symbol) -> String? {
        if let r = unavailable.reason(for: s.pathComponents) { return r }
        let fragments = s.declarationFragments
        for (i, f) in fragments.enumerated() where f.kind == "typeIdentifier" {
            if let r = unavailableNames[f.spelling] { return r }
            // `Outer.Inner`
            if !unavailableNestedPaths.isEmpty, i >= 2, fragments[i - 1].spelling == ".", fragments[i - 2].kind == "typeIdentifier" {
                var chain = [f.spelling]
                var j = i - 2
                while j >= 0, fragments[j].kind == "typeIdentifier" {
                    chain.insert(fragments[j].spelling, at: 0)
                    if j >= 2, fragments[j - 1].spelling == ".", fragments[j - 2].kind == "typeIdentifier" { j -= 2 } else { break }
                }
                for n in 2...chain.count {
                    if let r = unavailableNestedPaths[chain.suffix(n).joined(separator: ".")] { return r }
                }
            }
        }
        return nil
    }

    /// The attribute for a constrained extension: the type's own, or, when the where clause names a type
    /// unavailable on Android, that type's (Swift rejects the clause otherwise, whatever its members say).
    private func constrainedAttribute(_ clause: String, _ own: String) -> String {
        if !own.isEmpty { return own }
        let words = clause.split(whereSeparator: { !($0.isLetter || $0.isNumber || $0 == "_") }).map(String.init)
        for w in words { if let r = unavailableNames[w] { return UnavailableList.attribute(r) + "\n" } }
        return ""
    }

    /// Whether a declaration names a type that's unavailable on Android (rather than being listed itself).
    private func namesUnavailableType(_ s: Symbol) -> Bool {
        var copy = s
        copy.pathComponents = ["_"]
        return unavailableReason(copy) != nil
    }

    /// Unavailable nested types, by dotted path.
    private var unavailableNestedPaths: [String: String] = [:]

    // MARK: - Files

    /// File name → contents.
    mutating func files() -> [String: String] {
        var files: [String: String] = [:]
        // Members and conformances first: conformances depend on which members are emitted.
        for node in generated.values.sorted(by: { $0.dottedPath < $1.dottedPath }) { prepare(node) }
        for node in model.topLevel where generated[node.dottedPath] != nil {
            var out = ""
            var fileScope = ""
            emitGenerated(node, into: &out, fileScope: &fileScope, indent: "")
            emitNested(of: node, into: &out, fileScope: &fileScope)
            out += fileScope
            if !out.isEmpty { files["\(node.name).swift"] = out }
        }
        // Extensions of existing types, grouped by their top-level type.
        var byTopLevel: [String: String] = [:]
        for node in extended.values.sorted(by: { $0.dottedPath < $1.dottedPath }) {
            var out = ""
            emitExtension(node, into: &out)
            if !out.isEmpty { byTopLevel[node.path[0], default: ""] += out }
        }
        for (name, text) in byTopLevel { files["\(name)+Extensions.swift"] = text }
        var globals = ""
        var seen = Set<String>()
        for s in model.globals.sorted(by: { ($0.path, $0.declaration) < ($1.path, $1.declaration) }) {
            report.iosSymbols += 1
            if world.index.globals.contains(where: { visible.contains($0.key) && $0.value.contains(s.name) })
                || world.androidPaths.contains(s.name) || world.androidPaths.contains(SourceIndex.baseName(s.name)) && s.kindID == "swift.var" {
                report.handWritten += 1
                continue
            }
            if world.index.globals.contains(where: { $0.key != module && $0.value.contains(s.name) }) {
                skip(s.path, "declared in another module")
                continue
            }
            if s.kindID == "swift.func.op", !Self.standardOperators.contains(SourceIndex.baseName(s.name)) {
                skip(s.path, "custom operator")
                continue
            }
            guard seen.insert(s.kindID + Signature.of(s)).inserted else { continue }
            if let missing = unresolved(s, generics: []) { skip(s.path, "names \(missing), which doesn't exist on Android"); continue }
            if let why = Self.unsupported(s) ?? opaqueResultProblem(s) { skip(s.path, why); continue }
            if let text = member(s, owner: .global, indent: "") { globals += text + "\n" }
        }
        if !globals.isEmpty { files["_Globals.swift"] = globals }
        if !shells.isEmpty { files["_UnavailableTypes.swift"] = shellSource() }
        report.generatedFiles = files.count
        return files
    }

    /// The file header: what it is, and the modules it imports.
    /// The file header: Foundation, FoundationNetworking where there is one, the platform module when the file
    /// names one of its types (Android's Foundation doesn't re-export it), and the libraries this module sees.
    func header(imports: [String], platformModule: Bool = false) -> String {
        "// Generated by Tools/UIKitStubGen from the iOS SDK's symbol graphs. Do not edit: implement members by hand\n"
            + "// in Sources/\(module) and run `make stubs`, which then leaves them out of here.\n\n"
            + "import Foundation\n#if canImport(FoundationNetworking)\nimport FoundationNetworking\n#endif\n"
            + (platformModule ? "#if canImport(Android)\nimport Android\n#endif\n" : "")
            + imports.map { "import \($0)\n" }.joined() + "\n"
    }

    /// Every library module this one can see.
    var imports: [String] {
        visible.subtracting([module]).filter { world.apiModules.contains($0) }.sorted()
    }

    // MARK: - Generated types

    private enum Owner {
        case global
        case generated(TypeNode)
        /// An existing type: its path and kind.
        case existing(TypeNode, SourceIndex.TypeDecl.Kind)

        var node: TypeNode? {
            switch self {
            case .global: return nil
            case .generated(let n), .existing(let n, _): return n
            }
        }
    }

    /// Unconstrained members, constrained members (by where clause) and requirement stubs of each generated type.
    private var prepared: [String: (body: [String], constrained: [String: [String]], requirements: [String])] = [:]

    private mutating func prepare(_ node: TypeNode) {
        let owner = Owner.generated(node)
        var body: [String] = []
        var constrained: [String: [String]] = [:]
        var titles = Set(node.nested.filter { generated[$0.dottedPath] != nil }.map(\.name))
        titles.formUnion(node.symbol?.swiftGenerics?.parameters?.map(\.name) ?? [])
        let generics = node.genericParameterNames.union(node.isProtocol ? Set(["Self"]).union(assocNames(node)) : [])
        var seen = Set<String>()
        // A property and a method without arguments can't share a name: the property wins.
        let propertyNames = Set(node.members.filter { $0.kindID.hasSuffix("property") || $0.kindID == "swift.enum.case" }.map { SourceIndex.baseName($0.name) })
        for m in sortedMembers(node) {
            if (m.kindID.hasSuffix("method") || m.kindID == "swift.func") && m.name.hasSuffix("()") && propertyNames.contains(SourceIndex.baseName(m.name)) {
                report.iosSymbols += 1
                skip(m.path, "a property of the same name exists")
                continue
            }
            if m.kindID == "swift.typealias", Self.sequenceAssociatedTypes.contains(m.name),
               node.conformances.contains(where: { Self.sequenceProtocols.contains($0) }), !keepsSequenceConformance(node) {
                report.iosSymbols += 1
                skip(m.path, "a Sequence or Collection typealias, and the conformance isn't generated")
                continue
            }
            if node.symbol?.isBridgedErrorStruct == true && ["errorDomain", "code", "init(_:)", "errorCode", "errorUserInfo"].contains(m.name) {
                report.iosSymbols += 1
                report.real += 1
                continue
            }
            report.iosSymbols += 1
            if node.isProtocol && node.requirements[m.usr] != nil && m.kindID != "swift.associatedtype" { continue }
            if m.kindID == "swift.associatedtype" { continue }
            guard seen.insert(m.kindID + " " + signature(m).replacingOccurrences(of: node.dottedPath, with: "Self")).inserted else { continue }
            if let missing = unresolved(m, generics: generics) { skip(m.path, "names \(missing), which doesn't exist on Android"); continue }
            if let why = Self.unsupported(m) ?? opaqueResultProblem(m) ?? constraintProblem(m) ?? memberProblem(m, existing: nil) ?? sameTypeProblem(m, owner: node.dottedPath) { skip(m.path, why); continue }
            if node.isClass, let reason = superclassHas(node, m) {
                report.handWritten += 1
                _ = reason
                continue
            }
            // An extension that repeats the type's own constraints is the type itself.
            let ownConstraints = Set((node.symbol?.swiftGenerics?.constraints ?? []).map { "\($0.kind) \($0.lhs) \($0.rhs)" })
            let redundant = (m.swiftExtension?.constraints ?? []).allSatisfy { ownConstraints.contains("\($0.kind) \($0.lhs) \($0.rhs)") }
            if let clause = Emitter.whereClause(m), !redundant {
                guard constraintsResolve(m, generics: generics) else { skip(m.path, "its constraints name a missing type"); continue }
                if let text = member(m, owner: owner, indent: "    ") { constrained[clause, default: []].append(text) }
                continue
            }
            if let text = member(m, owner: owner, indent: "    ") {
                body.append(text)
                titles.insert(m.name)
            }
        }
        emittedTitles[node.dottedPath] = titles
        prepared[node.dottedPath] = (body, constrained, [])
    }

    /// Generated types never conform to Sequence, Collection or AsyncSequence: their associated types can't be stubbed.
    private func keepsSequenceConformance(_ node: TypeNode) -> Bool { false }

    private func assocNames(_ node: TypeNode) -> Set<String> {
        Set(node.members.filter { $0.kindID == "swift.associatedtype" && assocResolves($0, in: node) }.map(\.name))
    }

    /// Whether an associated type's constraints name only types that exist (checked shallowly: no recursion).
    private func assocResolves(_ m: Symbol, in node: TypeNode) -> Bool {
        let own = Set(node.members.filter { $0.kindID == "swift.associatedtype" }.map(\.name)).union(["Self"])
        for f in m.declarationFragments where f.kind == "typeIdentifier" {
            if own.contains(f.spelling) || knownNames.contains(f.spelling) || world.associatedTypeNames.contains(f.spelling) { continue }
            return false
        }
        return true
    }

    private func constraintsResolve(_ m: Symbol, generics: Set<String>) -> Bool {
        for c in m.swiftExtension?.constraints ?? [] {
            for name in [c.rhs] {
                let base = name.components(separatedBy: "<").first!.components(separatedBy: ".").last!
                    .trimmingCharacters(in: .whitespaces)
                if base.isEmpty || knownNames.contains(base) || generics.contains(base) || base == "Self" { continue }
                return false
            }
        }
        return true
    }

    /// Members in a stable order, minus what Swift synthesizes or conformances provide.
    private func sortedMembers(_ node: TypeNode) -> [Symbol] {
        node.members.filter { m in
            if m.kindID == "swift.func.op" && (m.name.hasPrefix("==") || m.name.hasPrefix("!=")) { return false }
            if ["hashValue", "hash(into:)"].contains(m.name) { return false }
            // An actor's executor comes from the compiler; a stub would replace it with a trap.
            if m.name == "unownedExecutor", node.symbol?.declaration.contains("actor ") == true { return false }
            if node.isStruct || node.isEnum {
                let writtenOut = node.isEnum && node.rawValueType.map { !isLiteralRawType($0) || node.members.contains { $0.kindID == "swift.enum.case" && $0.declaration.contains("(") } } == true
                if Emitter.synthesizedMembers.contains(m.name) && (node.rawValueType != nil || m.name == "allCases") && !(writtenOut && (m.name == "init(rawValue:)" || m.name == "rawValue")) { return false }
                if node.isOptionSet && Emitter.setAlgebraMembers.contains(m.name) { return false }
                if node.rawValueType != nil && m.name == "init(_:)" && node.isStruct { return false }
            }
            if node.isCStruct && (m.kindID == "swift.property" || m.name == "init()" || (m.kindID == "swift.init" && isMemberwiseInit(m, of: node))) {
                return false
            }
            if node.isClass && ["hash", "isEqual(_:)", "copy()", "mutableCopy()", "copy(with:)", "mutableCopy(with:)"].contains(m.name) { return false }
            if node.isClass && m.declaration.contains("Self.") { return false }
            if m.kindID == "swift.macro" { return false }
            return true
        }.sorted { ($0.kindID == "swift.enum.case" ? 0 : 1, $0.path, $0.declaration) < ($1.kindID == "swift.enum.case" ? 0 : 1, $1.path, $1.declaration) }
    }

    /// Whether a superclass (generated, hand-written or NSObject) already has a member of this title: the
    /// subclass inherits it, and Swift can't override in an extension.
    private func superclassHas(_ node: TypeNode, _ m: Symbol) -> String? {
        // Every class chain has `init()`: declared, NSObject's, or the implicit one of a root class without initializers.
        if m.name == "init()", let sup = node.superclass { return sup }
        var current = node.superclass
        var depth = 0
        while let sup = current, depth < 32 {
            depth += 1
            if world.index.hasMember(sup, m.name) { return sup }
            if let n = model.types[sup], n.members.contains(where: { $0.name == m.name }) { return sup }
            if world.androidPaths.contains(sup + "." + m.name) { return sup }
            if sup == "NSObject" { return world.androidNSObjectMembers.contains(m.name) ? sup : nil }
            current = model.types[sup]?.superclass ?? world.index.types[sup]?.first(where: { $0.kind == .class })?.inherits.first
        }
        return nil
    }

    private mutating func emitGenerated(_ node: TypeNode, into out: inout String, fileScope: inout String, indent: String) {
        guard let symbol = node.symbol else { return }
        report.iosSymbols += 1
        let decl = Declaration(symbol)
        let attr = availability(for: symbol, inUnavailableParent: parentUnavailable(node))
        let attrLine = attr.map { indent + $0 + "\n" } ?? ""
        let extAttr = typeUnavailable(node).map { UnavailableList.attribute($0) + " " } ?? ""
        let prep = prepared[node.dottedPath] ?? ([], [:], [])
        switch node.kind {
        case "swift.typealias":
            var text = decl.withModifiers("public").replacingOccurrences(of: "@preconcurrency @MainActor ", with: "")
                .replacingOccurrences(of: "@MainActor ", with: "")
            text = rewriteDefaults(text, for: symbol)
            if text.hasSuffix("= \(node.name)") { return }
            if !aliasEmittable(node) { skip(node.path.joined(separator: "."), "its generic arguments don't meet their requirements here"); return }
            report.real += 1
            out += attrLine + indent + text + "\n\n"
        case "swift.protocol":
            report.real += 1
            var reqs = ""
            var defaults = ""
            let generics = Set(["Self"]).union(assocNames(node)).union(node.genericParameterNames)
            for m in node.members.sorted(by: { ($0.path, $0.declaration) < ($1.path, $1.declaration) }) {
                guard let optional = node.requirements[m.usr] else { continue }
                report.iosSymbols += 1
                if let missing = unresolved(m, generics: generics) { skip(m.path, "names \(missing), which doesn't exist on Android"); continue }
                if let why = Self.unsupported(m) { skip(m.path, why); continue }
                if !parentUnavailable(node), typeUnavailable(node) == nil, namesUnavailableType(m) {
                    // A requirement can't be marked unavailable, and mustn't use what is.
                    skip(m.path, "it names a type unavailable on Android, and a protocol requirement can't be marked unavailable")
                    continue
                }
                report.real += 1
                reqs += indent + "    " + requirementText(m) + "\n"
                if optional {
                    defaults += optionalDefault(m, in: node) + "\n"
                } else if defaultable(m, in: node) {
                    defaults += optionalDefault(m, in: node, trapping: true) + "\n"
                    report.stubs += 1
                }
            }
            out += attrLine + indent + protocolHeader(node, decl) + " {\n" + reqs + indent + "}\n\n"
            let ext = defaults + prep.body.joined(separator: "\n") + (prep.body.isEmpty ? "" : "\n")
            if !ext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                fileScope += extAttr + "extension \(node.dottedPath) {\n" + ext + "}\n\n"
            }
            for (clause, members) in prep.constrained.sorted(by: { $0.key < $1.key }) {
                if let missing = selfConstraintTarget(clause), !conforms(missing, to: node.dottedPath) {
                    for _ in members { report.stubs -= 1 }
                    for _ in members { skip(node.dottedPath + " where " + clause, "\(missing) doesn't conform to \(node.dottedPath) here") }
                    continue
                }
                fileScope += constrainedAttribute(clause, extAttr) + "extension \(node.dottedPath) where \(clause) {\n" + members.joined(separator: "\n") + "\n}\n\n"
            }
            return
        default:
            report.real += 1
            let header = typeHeader(node, decl)
            var body = ""
            body += storage(node, indent: "    ")
            body += prep.body.joined(separator: "\n")
            if !prep.body.isEmpty { body += "\n" }
            body += conformanceStubs(node, indent: "    ")
            out += attrLine + indent + header + " {\n" + reindent(body, indent) + indent + "}\n\n"
            for (clause, members) in prep.constrained.sorted(by: { $0.key < $1.key }) {
                fileScope += constrainedAttribute(clause, extAttr) + "extension \(node.dottedPath) where \(clause) {\n" + members.joined(separator: "\n") + "\n}\n\n"
            }
        }
    }

    private func reindent(_ body: String, _ indent: String) -> String {
        guard !indent.isEmpty else { return body }
        return body.split(separator: "\n", omittingEmptySubsequences: false).map { $0.isEmpty ? "" : indent + $0 }.joined(separator: "\n")
    }

    /// `X` for a `Self == X` clause.
    private func selfConstraintTarget(_ clause: String) -> String? {
        guard clause.hasPrefix("Self == ") else { return nil }
        let rest = String(clause.dropFirst(8))
        return rest.contains(",") ? nil : rest.trimmingCharacters(in: .whitespaces)
    }

    /// Every generated type's conformances, from an earlier pass: what a `T == X` constraint can rely on.
    var knownConformances: [String: [String]]?

    /// Whether `type` conforms to `proto` here; nil when that's unknown (a type from Swift or Foundation).
    private func typeConforms(_ type: String, _ proto: String) -> Bool? {
        let base = type.components(separatedBy: "<").first!.trimmingCharacters(in: .whitespaces)
        if base == "Never" { return Self.neverStandardConformances.contains(proto) || world.index.conformances["Never"]?.contains(proto) == true }
        var protos: [String]
        if let known = knownConformances?[base], world.index.types[base] == nil {
            protos = known.map { $0.replacingOccurrences(of: "@unchecked ", with: "") }
        } else if let decls = world.index.types[base]?.filter({ $0.kind != .typealias }), !decls.isEmpty {
            protos = Array(world.index.conformances[base] ?? []) + decls.flatMap(\.inherits)
            protos += knownConformances?[base] ?? []
        } else if world.index.protocols[proto] != nil || model.types[proto]?.isProtocol == true,
                  world.androidPaths.contains(base) || world.androidTypeNames.contains(base) {
            // A Swift or Foundation type conforms to an AndroidKit protocol only through an extension here.
            protos = Array(world.index.conformances[base] ?? []) + (knownConformances?[base] ?? [])
        } else {
            return nil
        }
        if Self.freeProtocols.contains(proto) || proto == "AnyObject" { return true }
        return protos.contains { protocolRefines($0, proto) }
    }

    /// `T == X` where X doesn't meet what T requires.
    private func sameTypeProblem(_ m: Symbol, owner: String) -> String? {
        guard knownConformances != nil else { return nil }
        let constraints = (m.swiftGenerics?.constraints ?? []) + (m.swiftExtension?.constraints ?? [])
        if let target = constraints.first(where: { $0.kind == "sameType" && $0.lhs == "Self" })?.rhs, typeConforms(target, owner) == false {
            return "\(target) doesn't conform to \(owner) here"
        }
        let params: [String]
        if let hand = world.index.types[owner]?.first(where: { $0.kind != .typealias && !$0.genericParameters.isEmpty }) {
            params = hand.genericParameters
        } else if let n = model.types[owner] {
            params = ownGenericParameters(n)
        } else {
            return nil
        }
        let reqs = parameterRequirements(owner).flatMap { $0.count == params.count ? $0 : nil } ?? params.map { _ in [] }
        for c in constraints where c.kind == "sameType" {
            var needed: [String] = []
            if let i = params.firstIndex(of: c.lhs) {
                needed = reqs[i]
            } else if c.lhs.contains(".") {
                // `T.Assoc == X`: what the associated type of T's protocols requires.
                let parts = c.lhs.split(separator: ".").map(String.init)
                for t in constraints where t.kind != "sameType" && t.lhs == parts[0] {
                    needed += world.index.protocols[t.rhs]?.associatedTypeConstraints[parts[1]] ?? associatedTypeConstraints(t.rhs, parts[1])
                }
            }
            for p in needed where typeConforms(c.rhs, p) == false {
                return "\(c.rhs) doesn't conform to \(p) here, which \(c.lhs) needs"
            }
        }
        return nil
    }

    private func conforms(_ type: String, to proto: String) -> Bool {
        let base = type.components(separatedBy: "<").first!
        if let known = knownConformances, world.index.types[base] == nil { return known[base]?.contains(proto) == true }
        if conformances[base]?.contains(proto) == true { return true }
        if world.index.conformances[base]?.contains(proto) == true { return true }
        return false
    }

    private mutating func emitNested(of node: TypeNode, into out: inout String, fileScope: inout String) {
        let nested = node.nested.filter { generated[$0.dottedPath] != nil }
        guard !nested.isEmpty, !node.isProtocol else { return }
        var body = ""
        for n in nested.sorted(by: { $0.name < $1.name }) {
            emitGenerated(n, into: &body, fileScope: &fileScope, indent: "    ")
        }
        if !body.isEmpty {
            let extAttr = typeUnavailable(node).map { UnavailableList.attribute($0) + "\n" } ?? ""
            out += extAttr + "extension \(node.dottedPath) {\n" + body + "}\n\n"
        }
        for n in nested.sorted(by: { $0.name < $1.name }) { emitNested(of: n, into: &out, fileScope: &fileScope) }
    }

    /// The reason a generated type, or one it's nested in, is unavailable.
    private func typeUnavailable(_ node: TypeNode) -> String? {
        var current: TypeNode? = node
        while let c = current {
            let byName = c.path.count == 1 ? unavailableNames[c.name] : unavailableNestedPaths[c.dottedPath]
            if let r = unavailable.ownReason(for: c.path) ?? byName.flatMap({ generated[c.dottedPath] != nil ? $0 : nil }) {
                return r
            }
            current = c.parent
        }
        return nil
    }

    private func parentUnavailable(_ node: TypeNode) -> Bool {
        node.parent.map { typeUnavailable($0) != nil } ?? false
    }

    /// The attribute line for a declaration, or nil.
    private mutating func availability(for s: Symbol, inUnavailableParent: Bool) -> String? {
        guard !inUnavailableParent, let r = unavailableReason(s) else { return nil }
        report.unavailable += 1
        return UnavailableList.attribute(r)
    }

    // MARK: - Headers

    private func protocolHeader(_ node: TypeNode, _ decl: Declaration) -> String {
        var text = decl.withModifiers("public")
        if let colon = text.range(of: " : ") ?? text.range(of: ": ") {
            var rest = String(text[colon.upperBound...])
            var whereClause = ""
            if let w = rest.range(of: " where ") {
                whereClause = String(rest[w.lowerBound...])
                rest = String(rest[..<w.lowerBound])
            }
            // A protocol that is itself unavailable on Android may refine unavailable ones.
            let selfUnavailable = typeUnavailable(node) != nil
            let kept = splitTopLevel(rest).filter { name in
                let base = name.trimmingCharacters(in: .whitespaces).components(separatedBy: "<").first!.components(separatedBy: ".").last ?? name
                return knownNames.contains(base) && !["NSCoding", "NSSecureCoding", "NSCopying", "NSMutableCopying"].contains(base)
                    && (unavailableNames[base] == nil || selfUnavailable)
            }
            text = String(text[..<colon.lowerBound]) + (kept.isEmpty ? "" : ": " + kept.joined(separator: ", ")) + whereClause
        }
        return text
    }

    private func splitTopLevel(_ text: String) -> [String] {
        var parts: [String] = []
        var depth = 0
        var current = ""
        for c in text {
            if c == "<" || c == "(" || c == "[" { depth += 1 }
            if c == ">" || c == ")" || c == "]" { depth -= 1 }
            if c == "," && depth == 0 {
                parts.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
                continue
            }
            current.append(c)
        }
        if !current.trimmingCharacters(in: .whitespaces).isEmpty { parts.append(current.trimmingCharacters(in: .whitespaces)) }
        return parts
    }

    private mutating func typeHeader(_ node: TypeNode, _ decl: Declaration) -> String {
        var inherits: [String] = []
        var text = decl.text
        let kept = keptConformances(node)
        if node.isClass {
            if let sup = node.superclass, generated[sup] != nil || isVisible(sup) || sup == "NSObject" {
                inherits.append(config.genericSuperclasses[node.dottedPath] ?? genericSuperclass(node, sup))
            }
            let isFinal = text.contains("final class") || text.hasPrefix("actor ") || text.contains(" actor ")
            text = decl.withModifiers(isFinal || !(node.symbol?.accessLevel == "open" || node.symbol?.usr.hasPrefix("c:") == true) ? "public" : "open")
            if text.contains("open actor") { text = text.replacingOccurrences(of: "open actor", with: "public actor") }
        } else {
            if let raw = node.rawValueType, node.isEnum {
                // A raw type no literal spells (a C enum) can't be declared: the conformance is written out.
                let literal = isLiteralRawType(raw) && !node.members.contains { $0.kindID == "swift.enum.case" && $0.declaration.contains("(") }
                // `init(rawValue:) throws` doesn't satisfy RawRepresentable's failable one.
                let failable = node.members.contains { $0.name == "init(rawValue:)" && $0.declaration.contains("init?(") }
                if literal { inherits.append(raw) } else if failable { inherits.append("RawRepresentable") }
            }
            if let symbol = node.symbol, symbol.isBridgedErrorStruct {
                inherits += ["Error", "Hashable"]
            } else if node.isOptionSet {
                inherits += ["OptionSet"]
            } else if node.rawValueType != nil && node.isStruct {
                inherits += ["RawRepresentable", "Hashable"]
            }
            text = decl.withModifiers("public")
        }
        inherits += kept
        inherits = inherits.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        // A standard protocol named like a type in scope (an `Error` enum nested in it) needs its module.
        let inScope = scopeNames(node.path[...]).union(node.path)
        inherits = inherits.map { name in
            let bare = name.replacingOccurrences(of: "@unchecked ", with: "")
            guard inScope.contains(bare) else { return name }
            if Self.standardProtocols.contains(bare) { return name.replacingOccurrences(of: bare, with: "Swift." + bare) }
            // A protocol of this or another module named like the type itself (`AttributedTextFormatting.Transferable`).
            let owner = generated[bare] != nil ? module
                : (world.index.types[bare] ?? []).first { visible.contains($0.module) && ($0.isPublic || $0.module == module) }?.module
            guard let owner else { return name }
            return name.replacingOccurrences(of: bare, with: owner + "." + bare)
        }
        conformances[node.dottedPath] = inherits
        guard !inherits.isEmpty else { return text }
        let clause = ": " + inherits.joined(separator: ", ")
        if let whereRange = text.range(of: " where ") {
            return text[..<whereRange.lowerBound] + clause + text[whereRange.lowerBound...]
        }
        return text + clause
    }

    // MARK: - Conformances

    /// Standard library protocols and what a conforming stub needs.
    static let sequenceProtocols: Set<String> = [
        "Sequence", "Collection", "BidirectionalCollection", "RandomAccessCollection", "MutableCollection",
        "RangeReplaceableCollection", "AsyncSequence", "IteratorProtocol", "AsyncIteratorProtocol",
    ]
    static let sequenceAssociatedTypes: Set<String> = ["SubSequence", "Indices", "Iterator", "Index", "Element", "AsyncIterator", "ArrayLiteralElement"]

    static let standardProtocols: Set<String> = [
        "Error", "Equatable", "Hashable", "Sendable", "Comparable", "Codable", "Encodable", "Decodable", "CaseIterable",
        "Identifiable", "CustomStringConvertible", "CustomDebugStringConvertible", "RawRepresentable", "OptionSet",
    ]

    /// Members Swift synthesizes for an existing type's raw value or conformances.
    static let providedByConformance: Set<String> = [
        "init(rawValue:)", "rawValue", "hashValue", "hash(into:)", "allCases", "init(from:)", "encode(to:)",
    ]
    static let freeProtocols: Set<String> = [
        "Sendable", "Error", "LocalizedError", "CustomNSError", "BitwiseCopyable", "Copyable", "Escapable",
        "SendableMetatype", "AnyObject",
    ]
    static let standardOperators: Set<String> = [
        "+", "-", "*", "/", "%", "==", "!=", "<", ">", "<=", ">=", "&&", "||", "!", "&", "|", "^", "~", "<<", ">>",
        "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<=", ">>=", "~=", "..<", "...", "&+", "&-", "&*", "===", "!==", "??",
        "prefix -", "prefix +", "prefix !",
    ]

    /// The protocols a generated type keeps, in iOS's order: those it can satisfy here.
    private mutating func keptConformances(_ node: TypeNode) -> [String] {
        var result: [String] = []
        let titles = emittedTitles[node.dottedPath] ?? []
        let isStubStruct = node.isStruct && !node.isCStruct
        let hasPayloads = node.isEnum && node.members.contains { $0.kindID == "swift.enum.case" && $0.declaration.contains("(") }
        let inherited = node.isClass ? inheritedConformances(node) : []
        let nsObject = node.isClass && superclassIsNSObjectDescendant(node)
        for name in node.conformances where !inherited.contains(name) {
            let base = name.components(separatedBy: ".").last ?? name
            if nsObject && ["CustomStringConvertible", "CustomDebugStringConvertible", "Equatable", "Hashable", "NSObjectProtocol"].contains(base) { continue }
            if unavailableNames[base] != nil && typeUnavailable(node) == nil { note(node.dottedPath, "dropped conformance to unavailable \(name)"); continue }
            switch base {
            case _ where Self.freeProtocols.contains(base):
                if base == "Sendable" {
                    result.append(node.isClass || hasPayloads || world.package.targets[module]?.isSwift6 == true && !node.isStruct ? "@unchecked Sendable" : "Sendable")
                } else if base == "AnyObject" || base == "BitwiseCopyable" {
                    continue
                } else {
                    result.append(base)
                }
            case "Equatable", "Hashable":
                if node.isClass && node.superclass == "NSObject" { continue }
                if node.isClass && superclassIsNSObjectDescendant(node) { continue }
                result.append(base)
            case "Comparable":
                result.append(base)
            case "Codable", "Encodable", "Decodable":
                result.append(base)
            case "CaseIterable":
                if node.isEnum && !hasPayloads { result.append(base) }
            case "CustomStringConvertible", "CustomDebugStringConvertible", "Identifiable":
                result.append(base)
            case "ExpressibleByStringLiteral", "ExpressibleByIntegerLiteral", "ExpressibleByFloatLiteral",
                 "ExpressibleByBooleanLiteral", "ExpressibleByUnicodeScalarLiteral", "ExpressibleByExtendedGraphemeClusterLiteral",
                 "ExpressibleByNilLiteral":
                if titles.contains(where: { $0.hasPrefix("init(") && $0.contains("Literal:") }) { result.append(base) }
                else { note(node.dottedPath, "dropped \(base): no literal initializer") }
            case "RawRepresentable", "OptionSet":
                continue  // from the raw value type
            case "NSObjectProtocol":
                if node.isClass { continue }
                note(node.dottedPath, "dropped NSObjectProtocol")
            case "NSCopying", "NSMutableCopying", "NSCoding", "NSSecureCoding":
                if nsObject { result.append(base) } else { note(node.dottedPath, "dropped \(base): not an NSObject subclass") }
            default:
                let protoBase = name.components(separatedBy: "<").first!
                let exists = generated[protoBase]?.isProtocol == true
                    || world.index.types[protoBase]?.contains(where: { $0.kind == .protocol && visible.contains($0.module) }) == true
                if exists && canConform(node, to: name) {
                    result.append(name)
                } else {
                    note(node.dottedPath, "dropped conformance to \(name)")
                }
            }
            _ = isStubStruct
        }
        return result
    }

    /// Protocols a class's superclasses conform to, on iOS or here.
    private func inheritedConformances(_ node: TypeNode) -> Set<String> {
        var result = Set<String>()
        var current = node.superclass
        var depth = 0
        while let c = current, depth < 32 {
            depth += 1
            result.formUnion(model.types[c]?.conformances ?? world.classConformances[c] ?? [])
            result.formUnion(world.index.conformances[c] ?? [])
            current = model.types[c]?.superclass ?? world.superclasses[c]
                ?? world.index.types[c]?.first(where: { $0.kind == .class })?.inherits.first
        }
        return result
    }

    /// The graph records a generic superclass without its arguments: a subclass with as many generic parameters
    /// passes its own (`NetworkConnection<P>: NetworkChannel<P>`).
    private func genericSuperclass(_ node: TypeNode, _ sup: String) -> String {
        guard let s = model.types[sup], let params = s.symbol?.swiftGenerics?.parameters, !params.isEmpty else { return sup }
        let own = ownGenericParameters(node)
        let theirs = ownGenericParameters(s)
        guard !theirs.isEmpty else { return sup }
        if own.count == theirs.count { return sup + "<" + own.joined(separator: ", ") + ">" }
        return sup
    }

    /// Generic parameters a type declares itself, not those of the types it's nested in.
    func ownGenericParameters(_ node: TypeNode) -> [String] {
        let inherited = node.parent?.genericParameterNames ?? []
        return (node.symbol?.swiftGenerics?.parameters?.map(\.name) ?? []).filter { !inherited.contains($0) }
    }

    private func superclassIsNSObjectDescendant(_ node: TypeNode) -> Bool {
        var current = node.superclass
        var depth = 0
        while let c = current, depth < 32 {
            depth += 1
            if c == "NSObject" { return true }
            current = model.types[c]?.superclass ?? world.index.types[c]?.first(where: { $0.kind == .class })?.inherits.first
            if current == nil && (world.androidClasses.contains(c) || world.index.types[c] != nil) { return true }
        }
        return false
    }

    private mutating func note(_ path: String, _ text: String) { report.notes.append((path, text)) }

    /// The requirements of a protocol and those it inherits: (requirement symbols, associated types, defaults,
    /// requirement titles we know nothing about).
    private func requirements(of proto: String, depth: Int = 0) -> (reqs: [Symbol], assoc: [String: Bool], defaults: Set<String>, unknown: Set<String>, ok: Bool) {
        guard depth < 8 else { return ([], [:], [], [], false) }
        let local = model.types[proto].flatMap { $0.isProtocol ? ProtocolSummary.from($0) : nil }
        let ios = local ?? world.protocols[proto]
        let hand = world.index.protocols[proto]
        guard ios != nil || hand != nil else { return ([], [:], [], [], false) }
        var reqs = ios?.requirements.filter { !(ios?.optionalRequirements.contains($0.name) ?? false) } ?? []
        var assoc = ios?.associatedTypes ?? [:]
        var defaults = ios?.defaults ?? []
        var unknown = Set<String>()
        if let hand {
            // The hand-written protocol decides what's required.
            reqs = reqs.filter { hand.requirements.contains($0.name) }
            assoc = hand.associatedTypes
            defaults.formUnion(world.index.unconstrainedExtensionMembers[proto] ?? [])
            let iosTitles = Set(ios?.requirements.map(\.name) ?? [])
            unknown = hand.requirements.subtracting(iosTitles).subtracting(hand.associatedTypes.keys).subtracting(defaults)
        }
        let inherited = (hand != nil ? (world.index.types[proto]?.first?.inherits ?? []) : (ios?.inherits ?? []))
        for p in inherited where !Self.freeProtocols.contains(p) && !["Equatable", "Hashable", "NSObjectProtocol", "Identifiable"].contains(p) {
            let sub = requirements(of: p, depth: depth + 1)
            if !sub.ok {
                if world.index.types[p] == nil && model.types[p] == nil && world.protocols[p] == nil { continue }
                return ([], [:], [], [], false)
            }
            reqs += sub.reqs
            assoc.merge(sub.assoc) { $0 || $1 }
            defaults.formUnion(sub.defaults)
            unknown.formUnion(sub.unknown)
        }
        return (reqs, assoc, defaults, unknown, true)
    }

    /// The protocols an associated type must conform to: `associatedtype Decoder : NetworkDecoder`.
    private func associatedTypeConstraints(_ proto: String, _ name: String) -> [String] {
        let decl = model.types[proto]?.members.first { $0.kindID == "swift.associatedtype" && $0.name == name }?.declaration ?? ""
        guard let colon = decl.range(of: " : ") ?? decl.range(of: ": ") else { return [] }
        var rest = String(decl[colon.upperBound...])
        if let w = rest.range(of: " where ") { rest = String(rest[..<w.lowerBound]) }
        if let e = rest.range(of: " = ") { rest = String(rest[..<e.lowerBound]) }
        return rest.components(separatedBy: CharacterSet(charactersIn: ",&")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// Whether a generated type can conform to `proto` here, given the members it emits and the stubs we can add.
    private func canConform(_ node: TypeNode, to proto: String) -> Bool {
        let base = proto.components(separatedBy: "<").first!
        // A conformance over a parameter pack needs every element to conform, which a stub can't say.
        if node.symbol?.declaration.contains("each ") == true { return false }
        guard generated[base] != nil || isVisible(base) else { return false }
        if world.index.types[base] == nil && generated[base] == nil && model.types[base] == nil && world.protocols[base] == nil {
            return false
        }
        if let g = model.types[base], generated[base] == nil, extended[base] == nil, g.isProtocol { return false }
        let r = requirements(of: base)
        guard r.ok, r.unknown.isEmpty else { return false }
        let titles = emittedTitles[node.dottedPath] ?? []
        let generics = node.genericParameterNames
        for (name, hasDefault) in r.assoc where !hasDefault {
            if let alias = node.nested.first(where: { $0.name == name && $0.kind == "swift.typealias" && generated[$0.dottedPath] != nil && aliasEmittable($0) }), let s = alias.symbol {
                // `typealias Decoder = JSONDecoder` must meet `associatedtype Decoder: NetworkDecoder`.
                let target = Declaration(s).text.components(separatedBy: " = ").last?.trimmingCharacters(in: .whitespaces) ?? ""
                for p in associatedTypeConstraints(base, name) where !Self.freeProtocols.contains(p) && !Self.standardProtocols.contains(p) {
                    // `typealias IdentityType = Self` meets the very conformance being decided.
                    if p == base && (target == node.dottedPath || target == node.name) { continue }
                    if !conforms(target, to: p) { return false }
                }
                continue
            }
            if titles.contains(name) || generics.contains(name) { continue }
            // Inferred from a member that uses it.
            let inferable = r.reqs.contains { req in
                titles.contains(req.name) && req.declarationFragments.contains { $0.kind == "typeIdentifier" && $0.spelling == name }
            }
            if !inferable { return false }
            // Inferred from a property's type, which must meet the associated type's constraints (`body: Never`).
            if let prop = node.members.first(where: { m in m.kindID.hasSuffix("property") && titles.contains(m.name)
                && r.reqs.contains { $0.name == m.name && $0.declarationFragments.contains { $0.kind == "typeIdentifier" && $0.spelling == name } } }) {
                let decl = Declaration(prop).text
                if let colon = decl.range(of: ": ") {
                    let type = decl[colon.upperBound...].trimmingCharacters(in: .whitespaces)
                    let constraints = world.index.protocols[base]?.associatedTypeConstraints[name] ?? associatedTypeConstraints(base, name)
                    if constraints.contains(where: { typeConforms(type, $0) == false }) { return false }
                }
            }
        }
        // A member with the requirement's name but another type (ObjC's covariant overrides) doesn't satisfy it.
        for req in r.reqs where titles.contains(req.name) && (req.kindID.hasSuffix("property") || req.kindID.hasSuffix("subscript"))
            && !req.declarationFragments.contains(where: { $0.kind == "typeIdentifier" && r.assoc[$0.spelling] != nil }) {
            let mine = node.members.filter { $0.name == req.name }
            let want = Signature.of(req).replacingOccurrences(of: "any", with: "")
            if !mine.isEmpty && !mine.contains(where: { Signature.of($0).replacingOccurrences(of: "any", with: "") == want }) { return false }
        }
        for req in r.reqs where !titles.contains(req.name) && !r.defaults.contains(req.name) && (!node.isClass || superclassHas(node, req) == nil) {
            // A stub is added; it mustn't name an associated type the type doesn't bind.
            if req.kindID == "swift.associatedtype" { continue }
            let assocNames = Set(r.assoc.keys)
            if req.declarationFragments.contains(where: { $0.kind == "typeIdentifier" && assocNames.contains($0.spelling) && !titles.contains($0.spelling) }) {
                return false
            }
            if req.declaration.contains("Self.") { return false }
            if unresolved(req, generics: generics.union(["Self"]).union(assocNames)) != nil { return false }
            if unavailableReason(req) != nil { return false }
        }
        return true
    }

    /// Stubs for what the type's conformances need and it doesn't declare.
    private mutating func conformanceStubs(_ node: TypeNode, indent: String) -> String {
        var out = ""
        var titles = emittedTitles[node.dottedPath] ?? []
        let trapName = self.trapName
        let label = { (name: String) in "\(trapName)(\((node.dottedPath + "." + name).swiftStringLiteral))" }
        // Inside its own body the type's bare name means it with its generic arguments.
        let selfType = node.name
        let isClass = node.isClass
        let hasPayloads = node.isEnum && node.members.contains { $0.kindID == "swift.enum.case" && $0.declaration.contains("(") }
        // A struct holding a raw value Swift can't hash (a dictionary) gets written-out conformances.
        let rawHashable = node.rawValueType.map { isLiteralRawType($0) || generated[$0] != nil || ["URL", "Data", "UUID", "Date", "NSNumber", "NSString", "AnyHashable"].contains($0) } ?? true
        let synthesizes = !isClass && !hasPayloads && !node.isCStruct && rawHashable
        let list = conformances[node.dottedPath] ?? []
        func add(_ title: String, _ text: String) {
            guard !titles.contains(title) else { return }
            titles.insert(title)
            out += indent + text + "\n"
            report.stubs += 1
        }
        if list.contains("Equatable") || list.contains("Hashable") || list.contains("Comparable"), !synthesizes || node.isCStruct {
            add("==(_:_:)", "public static func == (lhs: \(selfType), rhs: \(selfType)) -> Bool { \(label("==(_:_:)")) }")
        }
        if list.contains("Hashable"), !synthesizes || node.isCStruct {
            add("hash(into:)", "public func hash(into hasher: inout Hasher) { \(label("hash(into:)")) }")
        }
        if list.contains("Comparable") {
            add("<(_:_:)", "public static func < (lhs: \(selfType), rhs: \(selfType)) -> Bool { \(label("<(_:_:)")) }")
        }
        if list.contains("Codable") || list.contains("Encodable"), !synthesizes || node.isCStruct || node.isEnum {
            add("encode(to:)", "public func encode(to encoder: any Encoder) throws { \(label("encode(to:)")) }")
        }
        if list.contains("Codable") || list.contains("Decodable"), !synthesizes || node.isCStruct || node.isEnum {
            add("init(from:)", "public \(isClass ? "required " : "")init(from decoder: any Decoder) throws { \(label("init(from:)")) }")
        }
        if list.contains("RawRepresentable"), node.isEnum, let raw = node.rawValueType {
            add("rawValue", "public var rawValue: \(raw) { \(label("rawValue")) }")
            add("init(rawValue:)", "public init?(rawValue: \(raw)) { \(label("init(rawValue:)")) }")
        }
        if list.contains("CustomStringConvertible") {
            add("description", "public var description: String { \(label("description")) }")
        }
        if list.contains("CustomDebugStringConvertible") {
            add("debugDescription", "public var debugDescription: String { \(label("debugDescription")) }")
        }
        if list.contains("Identifiable"), !titles.contains("id") {
            add("id", "public var id: ObjectIdentifier { \(label("id")) }")
        }
        let open = node.symbol?.declaration.contains("final class") == true ? "public" : "open"
        if list.contains("NSCopying") {
            add("copy(with:)", "\(open) func copy(with zone: NSZone? = nil) -> Any { \(label("copy(with:)")) }")
        }
        if list.contains("NSMutableCopying") {
            add("mutableCopy(with:)", "\(open) func mutableCopy(with zone: NSZone? = nil) -> Any { \(label("mutableCopy(with:)")) }")
        }
        if list.contains("NSCoding") || list.contains("NSSecureCoding") {
            add("encode(with:)", "\(open) func encode(with coder: NSCoder) { \(label("encode(with:)")) }")
            add("init(coder:)", "public required convenience init?(coder: NSCoder) { \(label("init(coder:)")) }")
        }
        if list.contains("NSSecureCoding") {
            add("supportsSecureCoding", "\(open == "open" ? "open class" : "public static") var supportsSecureCoding: Bool { \(label("supportsSecureCoding")) }")
        }
        // Requirements of the other protocols.
        for proto in list {
            let base = proto.components(separatedBy: "<").first!
            guard !base.hasPrefix("@"), !Self.freeProtocols.contains(base), world.index.types[base] != nil || model.types[base] != nil || world.protocols[base] != nil else { continue }
            let r = requirements(of: base)
            for req in r.reqs.sorted(by: { $0.path < $1.path }) where !titles.contains(req.name) && !r.defaults.contains(req.name)
                && (!node.isClass || superclassHas(node, req) == nil) {
                if req.kindID == "swift.associatedtype" { continue }
                titles.insert(req.name)
                out += requirementStub(req, in: node, indent: indent) + "\n"
            }
        }
        return out
    }

    private mutating func requirementStub(_ m: Symbol, in node: TypeNode, indent: String) -> String {
        let decl = Declaration(m)
        let trap = "\(trapName)(\((node.dottedPath + "." + m.name).swiftStringLiteral))"
        var text = Signature.stripDefaults(decl.withModifiers("public"))
            .replacingOccurrences(of: "weak ", with: "").replacingOccurrences(of: "unowned(unsafe) ", with: "")
        if node.isClass {
            if m.kindID == "swift.init" { text = text.replacingOccurrences(of: "public init", with: "public required init") }
        }
        if text.contains(" let ") || text.hasPrefix("let ") { text = text.replacingOccurrences(of: "let ", with: "var ") }
        report.stubs += 1
        switch m.kindID {
        case "swift.property", "swift.type.property", "swift.subscript", "swift.type.subscript":
            return indent + text + " " + accessorBody(decl.accessors, settable: decl.accessors?.contains("set") == true, trap: trap)
        default:
            return indent + text + " { \(trap) }"
        }
    }

    // MARK: - Protocol bodies

    private func requirementText(_ m: Symbol) -> String {
        let decl = Declaration(m)
        var text = decl.text
        if m.kindID == "swift.associatedtype" { return text }
        text = text.replacingOccurrences(of: "override ", with: "")
        text = text.replacingOccurrences(of: "weak ", with: "").replacingOccurrences(of: "unowned(unsafe) ", with: "")
        if text.contains(" let ") || text.hasPrefix("let ") { text = text.replacingOccurrences(of: "let ", with: "var ") }
        text = Signature.stripDefaults(text)
        if let accessors = decl.accessors {
            text += " " + accessors
        } else if ["swift.property", "swift.type.property"].contains(m.kindID) {
            text += " { get }"
        }
        return text
    }

    /// A requirement that gets a trapping default, so a type written for iOS that implements only part of the
    /// protocol (or none of an API Android can't run) still compiles. Ones naming associated types are left
    /// alone: a default would compete with the conformer's witness when Swift infers them.
    private func defaultable(_ m: Symbol, in node: TypeNode) -> Bool {
        guard ["swift.property", "swift.method", "swift.type.property", "swift.type.method", "swift.subscript"].contains(m.kindID) else { return false }
        let assoc = Set(node.members.filter { $0.kindID == "swift.associatedtype" }.map(\.name))
        if m.declarationFragments.contains(where: { $0.kind == "typeIdentifier" && assoc.contains($0.spelling) }) { return false }
        if m.declaration.contains("Self.") || opaqueResultProblem(m) != nil || m.declaration.contains("some ") { return false }
        // A requirement restated from an inherited protocol has its implementations already.
        if m.declaration.contains("override ") { return false }
        // iOS already gives it a default.
        if node.members.contains(where: { $0.name == m.name && node.requirements[$0.usr] == nil && Emitter.whereClause($0) == nil }) { return false }
        return true
    }

    private mutating func optionalDefault(_ m: Symbol, in node: TypeNode, trapping: Bool = false) -> String {
        let decl = Declaration(m)
        var text = decl.withModifiers("public").replacingOccurrences(of: "weak ", with: "")
            .replacingOccurrences(of: "unowned(unsafe) ", with: "")
        if text.contains(" let ") || text.hasPrefix("let ") { text = text.replacingOccurrences(of: "let ", with: "var ") }
        text = Signature.stripDefaults(text)
        let label = node.dottedPath + "." + m.name
        let returnType: String = {
            if let r = m.functionSignature?.returns { return r.map(\.spelling).joined() }
            return decl.propertyType ?? ""
        }()
        let isOptional = returnType.hasSuffix("?") || returnType.hasSuffix("!") || returnType.hasPrefix("Optional<")
        let body: String
        if m.kindID == "swift.init" || trapping {
            body = "\(trapName)(\(label.swiftStringLiteral))"
        } else if returnType.isEmpty || returnType == "Void" || returnType == "()" {
            body = ""
        } else if isOptional {
            body = "nil"
        } else {
            body = "\(trapName)(\(label.swiftStringLiteral))"
        }
        if let accessors = decl.accessors, accessors.contains("set") {
            return "    " + text + " { get { \(body.isEmpty ? "()" : body) } set { \(trapping ? body : "") } }"
        }
        return "    " + text + " { \(body) }"
    }

    // MARK: - Existing types

    private mutating func emitExtension(_ node: TypeNode, into out: inout String) {
        let path = node.dottedPath
        let decls = world.index.types[path] ?? []
        let kind: SourceIndex.TypeDecl.Kind = decls.first(where: { $0.kind != .typealias })?.kind
            ?? (world.androidClasses.contains(path) ? .class : (decls.first?.kind ?? .struct))
        let owner = Owner.existing(node, kind)
        let isProtocol = kind == .protocol
        let generics = Set(node.symbol?.swiftGenerics?.parameters?.map(\.name) ?? [])
            .union(isProtocol ? Set(["Self"]).union(assocNames(node)).union(world.index.protocols[path]?.associatedTypes.keys.map { $0 } ?? []) : [])
        var body: [String] = []
        var constrained: [String: [String]] = [:]
        var seen = Set<String>()
        let typeAttr = decls.contains(where: \.unavailableOnAndroid) ? UnavailableList.attribute("see its declaration") + "\n" : ""
        for m in node.members.sorted(by: { ($0.path, $0.declaration) < ($1.path, $1.declaration) }) {
            if m.kindID == "swift.func.op" && (m.name.hasPrefix("==") || m.name.hasPrefix("!=")) { continue }
            if m.kindID == "swift.macro" { continue }
            report.iosSymbols += 1
            if world.index.hasMember(path, m.name) || world.androidPaths.contains(path + "." + m.name) {
                report.handWritten += 1
                continue
            }
            if m.kindID == "swift.associatedtype" { skip(m.path, "an associated type can't be added to an existing protocol"); continue }
            if kind == .actor && m.name == "unownedExecutor" {
                // The compiler gives every actor its executor.
                report.handWritten += 1
                continue
            }
            if kind != .protocol && kind != .class, Self.providedByConformance.contains(m.name) || (decls.first?.inherits.contains("OptionSet") == true && Emitter.setAlgebraMembers.contains(m.name)) {
                // Swift synthesizes it from the type's raw value or conformances.
                report.handWritten += 1
                continue
            }
            guard seen.insert(m.kindID + " " + signature(m)).inserted else { continue }
            if let missing = unresolved(m, generics: generics) { skip(m.path, "names \(missing), which doesn't exist on Android"); continue }
            if let why = Self.unsupported(m) ?? opaqueResultProblem(m) ?? constraintProblem(m) ?? memberProblem(m, existing: path) ?? sameTypeProblem(m, owner: path) { skip(m.path, why); continue }
            // A property and a method of the same base name can't both exist.
            let base = SourceIndex.baseName(m.name)
            if (m.kindID.hasSuffix("property") || m.name == base || m.name == base + "()") && (world.index.memberBaseNames[path]?.contains(base) ?? false) {
                skip(m.path, "the hand-written type has another member named \(base)")
                continue
            }
            if providedByProtocol(m, path: path) {
                // A protocol extension or the standard library already implements it: a stub would shadow it.
                report.handWritten += 1
                continue
            }
            // An overload marked unavailable can't make calls ambiguous: Swift prefers the available one.
            if !unavailable.lists(m.pathComponents), let why = overloadClash(m, path: path) { skip(m.path, why); continue }
            // Defaults that aren't literals mustn't make calls to a hand-written overload ambiguous: leave them out.
            if overloadClash(m, path: path, allDefaults: true) != nil { literalDefaultsOnly.insert(m.usr + " " + m.path) }
            if kind == .class {
                if m.kindID == "swift.init" && Declaration(m).text.contains("required ") { skip(m.path, "a required initializer can't be added in an extension"); continue }
                if Declaration(m).text.contains("override ") || inheritedFromSuperclass(path, m) {
                    report.handWritten += 1
                    continue
                }
            }
            if let clause = Emitter.whereClause(m) {
                guard constraintsResolve(m, generics: generics) else { skip(m.path, "its constraints name a missing type"); continue }
                if let target = selfConstraintTarget(clause), isProtocol, !conforms(target, to: path) {
                    skip(m.path, "\(target) doesn't conform to \(path) here")
                    continue
                }
                if let text = member(m, owner: owner, indent: "    ") { constrained[clause, default: []].append(text) }
                continue
            }
            if let text = member(m, owner: owner, indent: "    ") { body.append(text) }
        }
        var nestedOut = ""
        var fileScope = ""
        if !isProtocol {
            for n in node.nested.sorted(by: { $0.name < $1.name }) where generated[n.dottedPath] != nil {
                emitGenerated(n, into: &nestedOut, fileScope: &fileScope, indent: "    ")
            }
        }
        if !body.isEmpty || !nestedOut.isEmpty {
            out += typeAttr + "extension \(path) {\n" + body.joined(separator: "\n") + (body.isEmpty ? "" : "\n") + nestedOut + "}\n\n"
        }
        for (clause, members) in constrained.sorted(by: { $0.key < $1.key }) {
            out += constrainedAttribute(clause, typeAttr) + "extension \(path) where \(clause) {\n" + members.joined(separator: "\n") + "\n}\n\n"
        }
        out += fileScope
        if !isProtocol {
            for n in node.nested.sorted(by: { $0.name < $1.name }) where generated[n.dottedPath] != nil {
                var more = ""
                var scope = ""
                emitNested(of: n, into: &more, fileScope: &scope)
                out += more + scope
            }
        }
    }

    private func inheritedFromSuperclass(_ path: String, _ m: Symbol) -> Bool {
        var current = world.index.types[path]?.first(where: { $0.kind == .class })?.inherits.first
        var depth = 0
        while let c = current, depth < 32 {
            depth += 1
            if world.index.hasMember(c, m.name) || world.androidPaths.contains(c + "." + m.name) { return true }
            // The superclass is this module's: generated or extended here, so the subclass inherits it.
            if model.types[c]?.members.contains(where: { $0.name == m.name }) == true { return true }
            if c == "NSObject" { return world.androidNSObjectMembers.contains(m.name) }
            current = world.index.types[c]?.first(where: { $0.kind == .class })?.inherits.first ?? model.types[c]?.superclass ?? world.superclasses[c]
        }
        return false
    }

    // MARK: - Members


    /// One member's source with a trapping (or, where possible, real) body; nil when it can't be written here.
    private mutating func member(_ m: Symbol, owner: Owner, indent: String) -> String? {
        let decl = Declaration(m)
        let node = owner.node
        let label = (node.map { $0.dottedPath + "." } ?? "") + m.name
        var trap = "\(trapName)(\(label.swiftStringLiteral))"
        // A requirement whose result builder is generic over the conforming type (Transferable's
        // `@TransferRepresentationBuilder<Self>`) would turn the trap into a build step that can't type-check;
        // an explicit `return` keeps the builder out.
        if decl.text.contains(": some ") || decl.text.contains("-> some "),
           m.kindID != "swift.subscript" && !(decl.accessors?.contains("set") ?? false),
           selfBuilderRequirements.contains(m.name) {
            trap = "return " + trap
        }
        var kind: SourceIndex.TypeDecl.Kind?
        var isExisting = false
        switch owner {
        case .global: kind = nil
        case .generated(let n):
            kind = n.isClass ? .class : n.isProtocol ? .protocol : n.isEnum ? .enum : .struct
        case .existing(_, let k):
            kind = k
            isExisting = true
        }
        let inClass = kind == .class || kind == .actor
        let isFinalContext = !inClass || isExisting || (node?.symbol?.declaration.contains("final class") ?? false)
        var access = m.accessLevel == "open" && !isFinalContext ? "open" : "public"
        if decl.isStatic && access == "open" && decl.text.contains("static ") { access = "public" }
        if m.kindID == "swift.init" && access == "open" { access = "public" }
        if case .generated(let n) = owner, n.isClass, m.usr.hasPrefix("c:"), !isFinalContext, !decl.isStatic || decl.text.contains("class "),
           m.kindID != "swift.init", n.symbol?.usr.hasPrefix("c:") == true {
            access = "open"
        }
        let parentUnavailable = node.map { n in generated[n.dottedPath] != nil && typeUnavailable(n) != nil } ?? false
        var attr = ""
        if !parentUnavailable, let r = unavailableReason(m) {
            let namesUnavailableType = unavailable.reason(for: m.pathComponents) == nil
            if namesUnavailableType && (isWitness(m, owner: owner) || decl.text.contains("override ")) {
                // It would use an unavailable type and can't be marked unavailable itself.
                skip(m.path, "it names a type unavailable on Android, and as a witness or override it can't be marked unavailable")
                return nil
            }
            if isWitness(m, owner: owner) {
                note(m.path, "kept trapping: it satisfies a protocol requirement, which can't be marked unavailable")
            } else if decl.text.contains("override ") {
                note(m.path, "kept trapping: an override can't be marked unavailable")
            } else {
                attr = indent + UnavailableList.attribute(r) + "\n"
                report.unavailable += 1
            }
        }

        switch m.kindID {
        case "swift.enum.case":
            if kind == .enum && !isExisting {
                report.real += 1
                if let value = values.enumCaseValue(m), let raw = node?.rawValueType, isLiteralRawType(raw), !decl.text.contains("(") {
                    return attr + indent + decl.text + " = \(value)"
                }
                return attr + indent + decl.text
            }
            // A case an existing enum lacks: a static member of the same spelling.
            guard let caseText = caseAsStaticMember(decl.text, trap: trap) else { skip(m.path, "an enum case can't be added in an extension"); return nil }
            report.stubs += 1
            note(m.path, "enum case added as a static member")
            return attr + indent + caseText
        case "swift.typealias":
            report.real += 1
            return attr + indent + rewriteDefaults(decl.withModifiers("public"), for: m)
        case "swift.associatedtype":
            return nil
        default:
            break
        }

        var modifiers = access
        if inClass && decl.text.contains("override ") {
            // Generated classes leave out what their superclass has; anything else isn't an override here.
        }

        // Static constants of RawRepresentable structs and option sets get real values.
        if case .generated(let n) = owner, n.isStruct, let raw = n.rawValueType, isLiteralRawType(raw), m.kindID == "swift.type.property",
           let type = decl.propertyType, type == n.name || type == n.dottedPath || type == "Self" {
            report.real += 1
            let value = values.constantValue(m, rawType: raw, owner: n)
            return attr + indent + decl.withModifiers(modifiers).replacingOccurrences(of: "static var ", with: "static let ")
                + " = \(n.dottedPath)(rawValue: \(value))"
        }
        if let value = values.stringConstantExpression(m) {
            report.real += 1
            let text = decl.withModifiers(modifiers.replacingOccurrences(of: "open", with: "public"))
                .replacingOccurrences(of: "class var ", with: "static let ")
                .replacingOccurrences(of: "class let ", with: "static let ")
                .replacingOccurrences(of: "static var ", with: "static let ")
                .replacingOccurrences(of: "public var ", with: "public let ")
            return attr + indent + text + " = " + value
        }
        if case .generated(let n) = owner, n.isCStruct, m.kindID == "swift.type.property", m.name == "zero" {
            report.real += 1
            return attr + indent + decl.withModifiers(modifiers).replacingOccurrences(of: "static var ", with: "static let ") + " = \(n.dottedPath)()"
        }

        var text = rewriteDefaults(decl.withModifiers(modifiers), for: literalDefaultsOnly.contains(m.usr + " " + m.path) ? nil : m)
        text = text.replacingOccurrences(of: "override ", with: "")
        if kind != .class && kind != .actor { text = text.replacingOccurrences(of: "convenience ", with: "") }
        switch m.kindID {
        case "swift.property", "swift.type.property", "swift.var", "swift.subscript", "swift.type.subscript":
            text = text.replacingOccurrences(of: "weak ", with: "").replacingOccurrences(of: "unowned(unsafe) ", with: "")
                .replacingOccurrences(of: "unowned ", with: "").replacingOccurrences(of: "lazy ", with: "")
            if text.contains(" let ") || text.hasPrefix("let ") { text = text.replacingOccurrences(of: "let ", with: "var ") }
            if kind == .protocol { text = text.replacingOccurrences(of: "class var ", with: "static var ") }
            text = strippingPropertyWrappers(text)
            let settable = decl.accessors?.contains("set") ?? (m.kindID == "swift.var" ? !decl.text.contains("let ") : false)
            report.stubs += 1
            return attr + indent + text + " " + accessorBody(decl.accessors, settable: settable, trap: trap)
        case "swift.init":
            if inClass, !isExisting, m.name == "init(coder:)", !text.contains("required ") {
                text = text.replacingOccurrences(of: "init", with: "required init", options: [], range: text.range(of: "init"))
            }
            if inClass {
                if case .generated(let n) = owner, n.superclass == nil, !decl.text.contains("convenience ") {
                    // A root class: its initializers are designated.
                } else if !text.contains("convenience ") {
                    text = text.replacingOccurrences(of: "init", with: "convenience init", options: [], range: text.range(of: "init"))
                    if isExisting { note(m.path, "a designated initializer, added as a convenience one in an extension") }
                }
            }
            report.stubs += 1
            return attr + indent + text + " { \(trap) }"
        default:
            if kind == .protocol { text = text.replacingOccurrences(of: "class func ", with: "static func ") }
            if m.kindID == "swift.func.op" && kind == nil, !Self.standardOperators.contains(SourceIndex.baseName(m.name)) {
                skip(m.path, "custom operator")
                return nil
            }
            let discardable = Emitter.returnsValue(m) && !decl.text.contains("@discardableResult") ? "@discardableResult " : ""
            report.stubs += 1
            if rawOpaqueResultProblem(m) != nil, let standIn = opaqueStandIn(m) {
                // Unavailable on Android (see opaqueResultProblem): Never can't stand in for the opaque result.
                return attr + indent + discardable + text.trimmingCharacters(in: .whitespacesAndNewlines) + " { \(standIn) }"
            }
            return attr + indent + discardable + text + " { \(trap) }"
        }
    }

    /// Whether a member satisfies a requirement of a protocol its type conforms to.
    private func isWitness(_ m: Symbol, owner: Owner) -> Bool {
        guard let node = owner.node else { return false }
        if let hand = world.index.protocols[node.dottedPath], generated[node.dottedPath] == nil {
            // An existing protocol: only what it requires has witnesses.
            return hand.requirements.contains(m.name)
        }
        if node.isProtocol || world.index.types[node.dottedPath]?.first?.kind == .protocol { return node.requirements[m.usr] != nil }
        let protos = (conformances[node.dottedPath] ?? node.conformances) + Array(world.index.conformances[node.dottedPath] ?? [])
        for p in protos {
            let base = p.components(separatedBy: "<").first!.replacingOccurrences(of: "@unchecked ", with: "")
            if ["Equatable", "Hashable", "Comparable"].contains(base) && ["==(_:_:)", "<(_:_:)", "hash(into:)"].contains(m.name) { return true }
            if base == "CustomStringConvertible" && m.name == "description" { return true }
            if base == "Identifiable" && m.name == "id" { return true }
            if let hand = world.index.protocols[base] {
                if hand.requirements.contains(m.name) { return true }
                continue
            }
            let r = requirements(of: base)
            if r.reqs.contains(where: { $0.name == m.name }) { return true }
            if world.protocols[base]?.optionalRequirements.contains(m.name) == true { return true }
        }
        return false
    }

    /// `case foo` → `static var foo: Self`, `case foo(Int, label: String)` → `static func foo(_: Int, label: String) -> Self`.
    private func caseAsStaticMember(_ text: String, trap: String) -> String? {
        guard let r = text.range(of: "case ") else { return nil }
        let rest = String(text[r.upperBound...])
        let prefix = String(text[..<r.lowerBound]).replacingOccurrences(of: "indirect ", with: "")
        if let open = rest.firstIndex(of: "(") {
            let name = String(rest[..<open])
            let inner = String(rest[rest.index(after: open)..<rest.index(before: rest.endIndex)])
            var params: [String] = []
            for (i, p) in splitTopLevel(inner).enumerated() {
                if let colon = p.firstIndex(of: ":"), !p[..<colon].contains("<"), !p[..<colon].contains("(") {
                    let label = p[..<colon].trimmingCharacters(in: .whitespaces)
                    params.append("\(label) _p\(i):\(p[p.index(after: colon)...])")
                } else {
                    params.append("_ _p\(i): \(p)")
                }
            }
            return prefix + "public static func \(name)(" + params.joined(separator: ", ") + ") -> Self { \(trap) }"
        }
        return prefix + "public static var \(rest.trimmingCharacters(in: .whitespaces)): Self { \(trap) }"
    }

    /// The body of a property or subscript stub, keeping the accessors' modifiers and effects.
    func accessorBody(_ accessors: String?, settable: Bool, trap: String) -> String {
        guard let accessors, accessors.hasPrefix("{"), accessors.hasSuffix("}") else {
            return settable ? "{ get { \(trap) } set { \(trap) } }" : "{ \(trap) }"
        }
        let inner = accessors.dropFirst().dropLast().trimmingCharacters(in: .whitespaces)
        let words = inner.split(separator: " ").map(String.init)
        var getPart: [String] = []
        var setPart: [String] = []
        var pending: [String] = []
        var inGet = false
        var inSet = false
        for w in words {
            if w == "get" { getPart = pending + ["get"]; pending = []; inGet = true; inSet = false; continue }
            if w == "set" { setPart = pending + ["set"]; pending = []; inSet = true; inGet = false; continue }
            if inGet && (w == "async" || w.hasPrefix("throws")) { getPart.append(w); continue }
            if inSet { setPart.append(w); continue }
            pending.append(w)
            inGet = false
        }
        if getPart == ["get"] && setPart.isEmpty { return "{ \(trap) }" }
        var out = "{ "
        if !getPart.isEmpty { out += getPart.joined(separator: " ") + " { \(trap) } " }
        if !setPart.isEmpty { out += setPart.joined(separator: " ") + " { \(trap) } " }
        return out + "}"
    }

    // MARK: - Storage

    private func isMemberwiseInit(_ m: Symbol, of node: TypeNode) -> Bool {
        let labels = m.functionSignature?.parameters?.map(\.name) ?? []
        return !labels.isEmpty && labels == cStructFields(node).map(\.name)
    }

    private func cStructFields(_ node: TypeNode) -> [(name: String, type: String)] {
        node.members.filter { $0.kindID == "swift.property" && !$0.declaration.contains("static ") }.compactMap { m in
            guard let type = Declaration(m).propertyType else { return nil }
            return (m.name, type)
        }
    }

    /// Whether a literal can spell a value of this raw type.
    func isLiteralRawType(_ raw: String) -> Bool {
        Self.numericTypes.contains(raw) || ["String", "NSString", "Character", "CFString"].contains(raw)
    }

    static let numericTypes: Set<String> = [
        "Int", "Int8", "Int16", "Int32", "Int64", "UInt", "UInt8", "UInt16", "UInt32", "UInt64", "Float", "Double",
        "CGFloat", "Float32", "Float64", "CFIndex", "OSStatus", "FourCharCode", "OSType", "CMTimeValue", "CMTimeScale",
        "CMTimeEpoch", "UniChar", "CGGlyph", "UTF32Char", "Boolean", "CFTimeInterval", "TimeInterval", "CGFloat",
    ]

    private mutating func storage(_ node: TypeNode, indent: String) -> String {
        var out = ""
        if let symbol = node.symbol, symbol.isBridgedErrorStruct {
            out += indent + "public let code: Code\n"
            out += indent + "public init(_ code: Code) { self.code = code }\n"
            out += indent + "public static var errorDomain: String { \(node.name.swiftStringLiteral) }\n"
            report.real += 3
            return out
        }
        if let raw = node.rawValueType, node.isStruct {
            out += indent + "public var rawValue: \(raw)\n"
            out += indent + "public init(rawValue: \(raw)) { self.rawValue = rawValue }\n"
            if node.members.contains(where: { $0.kindID == "swift.init" && $0.name == "init(_:)" }) && !node.isOptionSet {
                out += indent + "public init(_ rawValue: \(raw)) { self.rawValue = rawValue }\n"
            }
            report.real += 2
        }
        if node.isCStruct {
            let fields = cStructFields(node)
            var allDefault = true
            for f in fields {
                let zero: String?
                if f.type.hasSuffix("?") || f.type.hasSuffix("!") { zero = "nil" }
                else if f.type == "Bool" || f.type == "DarwinBoolean" { zero = "false" }
                else if Self.numericTypes.contains(f.type) { zero = "0" }
                else if let n = model.types[f.type], n.isCStruct, generated[f.type] != nil { zero = "\(f.type)()" }
                else { zero = nil }
                if let zero { out += indent + "public var \(f.name): \(f.type) = \(zero)\n" } else {
                    out += indent + "public var \(f.name): \(f.type)\n"
                    allDefault = false
                }
            }
            out += indent + "public init() {" + (allDefault ? "}" : " \(trapName)(\((node.dottedPath + ".init()").swiftStringLiteral)) }") + "\n"
            if !fields.isEmpty {
                out += indent + "public init(" + fields.map { f in
                    let aliased = model.types[f.type]?.symbol?.declaration ?? world.index.typealiasTargets[f.type] ?? ""
                    let isClosure = (f.type.contains("->") || aliased.contains("->")) && !f.type.hasSuffix("?") && !f.type.hasSuffix("!")
                    return "\(f.name): \(isClosure ? "@escaping " : "")\(f.type)"
                }.joined(separator: ", ") + ") {\n"
                for f in fields { out += indent + "    self.\(f.name) = \(f.name)\n" }
                out += indent + "}\n"
            }
            report.real += fields.count + 1
        }
        if node.symbol?.declaration.contains("@propertyWrapper") == true,
           !node.members.contains(where: { $0.kindID == "swift.init" && Emitter.whereClause($0) == nil }) {
            // A public wrapper can't keep the implicit internal init(); this one can't be called.
            out += indent + "@available(*, unavailable) public init() { \(trapName)(\((node.dottedPath + ".init()").swiftStringLiteral)) }\n"
        }
        if node.symbol?.declaration.contains("@propertyWrapper") == true && !node.members.contains(where: { $0.name == "wrappedValue" }) {
            let label = node.dottedPath + ".wrappedValue"
            out += indent + "@available(*, unavailable) public var wrappedValue: Value { get { \(trapName)(\(label.swiftStringLiteral)) } set { \(trapName)(\(label.swiftStringLiteral)) } }\n"
        }
        return out
    }

    // MARK: - Default arguments

    /// Keeps default arguments that are literals, or expressions whose names exist here (see `defaultResolves`);
    /// drops the others. `m` is the declaration they're from, for its generic parameters and scope.
    func rewriteDefaults(_ text: String, for m: Symbol? = nil) -> String {
        guard text.contains(" = ") else { return text }
        var out = ""
        let chars = Array(text)
        var i = 0
        var depth = 0
        while i < chars.count {
            let c = chars[i]
            if c == "(" || c == "[" || c == "<" && i > 0 && chars[i - 1] != "-" { depth += 1 }
            if c == ")" || c == "]" || c == ">" && i > 0 && chars[i - 1] != "-" { depth -= 1 }
            if depth >= 1, c == " ", i + 2 < chars.count, chars[i + 1] == "=", chars[i + 2] == " " {
                // The expression runs to the next top-level comma or closing paren.
                var j = i + 3
                var d = 0
                var inString = false
                while j < chars.count {
                    let cj = chars[j]
                    if cj == "\"" { inString.toggle() }
                    if !inString {
                        if cj == "(" || cj == "[" || cj == "{" { d += 1 }
                        if cj == ")" || cj == "]" || cj == "}" { if d == 0 { break }; d -= 1 }
                        if cj == "," && d == 0 { break }
                    }
                    j += 1
                }
                let expr = String(chars[(i + 3)..<j]).trimmingCharacters(in: .whitespaces)
                if keepDefault(expr, type: parameterType(before: out))
                    || defaultResolves(expr, type: parameterTypeText(before: out), in: m) {
                    out += " = " + expr
                }
                i = j
                continue
            }
            out.append(c)
            i += 1
        }
        return out
    }

    /// The type of the parameter whose text ends `out`: `x: Edge.Set` → `Edge.Set`.
    private func parameterType(before out: String) -> String? {
        guard let colon = out.range(of: ": ", options: .backwards) else { return nil }
        var t = String(out[colon.upperBound...]).trimmingCharacters(in: .whitespaces)
        while t.hasSuffix("?") || t.hasSuffix("!") { t.removeLast() }
        // `some P = .member` needs a static member in a constrained extension of P: only trust what exists.
        for prefix in ["some ", "any "] where t.hasPrefix(prefix) { t = "existential:" + String(t.dropFirst(prefix.count)) }
        return t.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." || $0 == ":" }) && !t.isEmpty ? t : nil
    }

    /// Member base names of a type that exists here, or nil when it's unknown.
    private func knownMemberNames(_ type: String) -> Set<String>? {
        if type.hasPrefix("existential:") {
            return Set((world.index.members[String(type.dropFirst(12))] ?? []).map(SourceIndex.baseName))
        }
        var names = Set<String>()
        var found = false
        if let titles = world.index.members[type] { found = true; names.formUnion(titles.map(SourceIndex.baseName)) }
        if let n = generated[type] ?? extended[type] {
            found = true
            for m in n.members { names.insert(SourceIndex.baseName(m.name)) }
        }
        if world.androidPaths.contains(type) { return nil }
        return found ? names : nil
    }

    private func keepDefault(_ expr: String, type: String? = nil) -> Bool {
        if expr.hasPrefix("."), !expr.contains("("), !expr.dropFirst().contains("."), let type, let names = knownMemberNames(type) {
            return names.contains(String(expr.dropFirst()))
        }
        if ["nil", "true", "false", "[]", "[:]", "#fileID", "#filePath", "#file", "#line", "#column", "#function", "#dsohandle", "#isolation", "\"\"", "0", "1"].contains(expr) { return true }
        // Closures that name nothing: an empty handler, the identity, or an empty or nil result.
        if ["{}", "{ }", "{ () }", "{ _ in }", "{ $0 }", "{ nil }", "{ _ in nil }", "{[]}", "{ [] }"].contains(expr) { return true }
        if expr.hasPrefix("\"") && expr.hasSuffix("\"") && !expr.contains("\\(") { return true }
        if Double(expr) != nil || Int(expr) != nil { return true }
        if expr.hasPrefix("-"), Double(expr.dropFirst()) != nil { return true }
        if expr.hasPrefix("."), !expr.contains("("), !expr.dropFirst().contains(".") {
            let name = String(expr.dropFirst())
            // A member some type has: the parameter's type is unknown here, so any type will do.
            return memberNames.contains(name)
        }
        return false
    }

    /// The type of the parameter whose text ends `out`, as written, without attributes or optionality:
    /// `x: [Calendar.Component]?` → `[Calendar.Component]`.
    private func parameterTypeText(before out: String) -> String? {
        guard let colon = out.range(of: ": ", options: .backwards) else { return nil }
        var t = String(out[colon.upperBound...]).trimmingCharacters(in: .whitespaces)
        while t.hasPrefix("@"), let space = t.firstIndex(of: " ") { t = String(t[t.index(after: space)...]) }
        if t.hasPrefix("inout ") { t.removeFirst(6) }
        while t.hasSuffix("?") || t.hasSuffix("!") { t.removeLast() }
        return t.isEmpty ? nil : t
    }

    /// Whether a default argument that isn't a literal type-checks here, keeping its iOS spelling: initializers
    /// (`Configuration()`, `.init()`, `CGRect(x: 0, y: 0, width: 1, height: 1)`), members (`.seconds(1)`,
    /// `.protocolCode(.normalClosure)`, `Int.max`), metatypes (`T.self`), array literals of members
    /// (`[.down, .repeat]`), empty arrays (`[CMPersistentTrackID]()`) and closures returning one of these.
    /// Every name must exist here and the value must fit the parameter's type (`type`, nil when unknown).
    func defaultResolves(_ expr: String, type: String?, in m: Symbol?, depth: Int = 0) -> Bool {
        guard depth < 4, let m else { return false }
        let e = expr.trimmingCharacters(in: .whitespaces)
        guard !e.isEmpty, !e.contains("\\("), !e.contains("#") else { return false }
        // A literal argument or element; `.member` of a known type is checked below instead of against every type.
        if depth > 0, type == nil || !e.hasPrefix("."), keepDefault(e, type: type.flatMap(Self.simpleTypeName)) { return true }
        let generics = genericNames(of: m)
        // `{ value }`: a closure taking nothing.
        if e.hasPrefix("{"), e.hasSuffix("}") {
            let body = String(e.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
            guard !body.isEmpty, !body.contains(" in "), !body.contains("$") else { return false }
            // The closure's result must fit what the parameter's function type returns.
            var result: String?
            if let type {
                guard type.hasPrefix("() -> ") else { return false }
                result = String(type.dropFirst(6)).trimmingCharacters(in: .whitespaces)
            }
            return defaultResolves(body, type: result, in: m, depth: depth + 1)
        }
        // `[T]()`, `[K: V]()`: an empty collection of types that exist.
        if e.hasPrefix("["), e.hasSuffix("]()") {
            let inner = String(e.dropFirst().dropLast(3))
            return !inner.isEmpty && unresolvedType(inner.replacingOccurrences(of: "any ", with: "")) == nil
        }
        // `[.a, .b]`: elements of an array, a set or an option set.
        if e.hasPrefix("["), e.hasSuffix("]") {
            let inner = String(e.dropFirst().dropLast())
            guard !inner.contains(":"), let element = type.flatMap({ collectionElementType($0, in: m) }) else { return false }
            let items = splitTopLevel(inner)
            return !items.isEmpty && items.allSatisfy { defaultResolves($0, type: element, in: m, depth: depth + 1) }
        }
        // `T.self`
        if e.hasSuffix(".self") {
            let name = String(e.dropLast(5))
            guard Self.isTypeSpelling(name) else { return false }
            if generics.contains(name) { return type == nil || type == name + ".Type" }
            guard let path = resolveTypePath(name, in: m) else { return false }
            guard let type else { return true }
            guard type.hasSuffix(".Type") else { return false }
            return valueFits(path, parameterType: String(type.dropLast(5)), in: m)
        }
        guard let call = Self.splitCall(e) else { return false }
        let head = call.head, args = call.args
        func argumentsResolve() -> Bool {
            (args ?? []).allSatisfy { a in defaultResolves(a.value, type: nil, in: m, depth: depth + 1) }
        }
        let title = Self.memberTitle(SourceIndex.baseName(head.split(separator: ".").last.map(String.init) ?? head), args)
        // `.member`, `.member(args)`, `.init(args)`: a member of the parameter's type.
        if head.hasPrefix(".") {
            let name = String(head.dropFirst())
            guard !name.contains("."), let type, !generics.contains(type), let owner = resolveTypePath(type, in: m) else { return false }
            return typeHas(owner, Self.memberTitle(name, args)) && argumentsResolve()
        }
        guard Self.isTypeSpelling(head), head.first?.isUppercase == true else { return false }
        // `Name(args)`: an initializer of a type that exists, and fits the parameter.
        if args != nil, let path = resolveTypePath(head, in: m) {
            guard typeHas(path, Self.memberTitle("init", args)), argumentsResolve() else { return false }
            return type.map { valueFits(path, parameterType: $0, in: m) } ?? true
        }
        // `Type.member`, `Type.member(args)`: a static member of a type that exists; it must be the parameter's.
        let parts = head.split(separator: ".").map(String.init)
        guard parts.count >= 2, let path = resolveTypePath(parts.dropLast().joined(separator: "."), in: m) else { return false }
        guard typeHas(path, title), argumentsResolve() else { return false }
        guard let type else { return depth > 0 }
        return valueFits(path, parameterType: type, in: m)
    }

    /// The generic parameters a function, initializer or subscript declares itself: `B` of `init<B>(…)`.
    static func ownGenericParameters(of m: Symbol) -> Set<String> {
        let text = m.declaration
        guard let open = text.firstIndex(of: "(") else { return [] }
        let head = text[..<open]
        guard head.hasSuffix(">"), let lt = head.firstIndex(of: "<") else { return [] }
        let clause = head[head.index(after: lt)..<head.index(before: head.endIndex)]
        return Set(clause.split(separator: ",").compactMap { p in
            p.split(separator: ":").first.map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { $0.hasPrefix("each ") ? String($0.dropFirst(5)) : $0 }
        })
    }

    /// `Edge.Set` for a plain (possibly dotted) type name, else nil.
    static func simpleTypeName(_ text: String) -> String? {
        isTypeSpelling(text) ? text : nil
    }

    static func isTypeSpelling(_ text: String) -> Bool {
        !text.isEmpty && text.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." } && !text.hasPrefix(".") && !text.hasSuffix(".")
    }

    /// `head(label: a, b)` → (`head`, [(label, a), (nil, b)]); `head` alone → (`head`, nil). Nil when `text` is
    /// anything else (operators, trailing closures, subscripts).
    static func splitCall(_ text: String) -> (head: String, args: [(label: String?, value: String)]?)? {
        guard let open = text.firstIndex(of: "(") else {
            let ok = text.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }
            return ok ? (head: text, args: nil) : nil
        }
        guard text.hasSuffix(")") else { return nil }
        let head = String(text[..<open])
        guard head.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }), !head.isEmpty else { return nil }
        let inner = String(text[text.index(after: open)..<text.index(before: text.endIndex)])
        // The parentheses must match: `a(b).c(d)` isn't one call.
        var depth = 0
        for c in inner {
            if c == "(" { depth += 1 }
            if c == ")" { depth -= 1; if depth < 0 { return nil } }
        }
        guard depth == 0 else { return nil }
        var args: [(label: String?, value: String)] = []
        for part in splitArguments(inner) {
            if let colon = part.firstIndex(of: ":"), part[..<colon].allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }),
               !part[..<colon].isEmpty, part[part.index(after: colon)...].hasPrefix(" ") {
                args.append((String(part[..<colon]), part[part.index(after: colon)...].trimmingCharacters(in: .whitespaces)))
            } else {
                args.append((nil, part))
            }
        }
        return (head: head, args: args)
    }

    /// Comma-separated arguments at the top level of `text`.
    private static func splitArguments(_ text: String) -> [String] {
        var parts: [String] = []
        var depth = 0
        var current = ""
        var inString = false
        for c in text {
            if c == "\"" { inString.toggle() }
            if !inString {
                if "([{".contains(c) { depth += 1 }
                if ")]}".contains(c) { depth -= 1 }
                if c == "," && depth == 0 {
                    parts.append(current.trimmingCharacters(in: .whitespaces))
                    current = ""
                    continue
                }
            }
            current.append(c)
        }
        let last = current.trimmingCharacters(in: .whitespaces)
        if !last.isEmpty { parts.append(last) }
        return parts
    }

    /// `init(x:y:)` for `init` and labels `x`, `y`; `max` for `max` without arguments.
    static func memberTitle(_ base: String, _ args: [(label: String?, value: String)]?) -> String {
        guard let args else { return base }
        return base + "(" + args.map { ($0.label ?? "_") + ":" }.joined() + ")"
    }

    /// Generic parameters `m` can name: its own and its types'.
    private func genericNames(of m: Symbol) -> Set<String> {
        var names = Set(m.swiftGenerics?.parameters?.map(\.name) ?? [])
        var prefix = Array(m.pathComponents.dropLast())
        while !prefix.isEmpty {
            if let n = model.types[prefix.joined(separator: ".")] { names.formUnion(n.genericParameterNames) }
            prefix.removeLast()
        }
        if let hand = world.index.types[m.pathComponents.dropLast().joined(separator: ".")]?.first { names.formUnion(hand.genericParameters) }
        return names
    }

    /// The dotted path a type name written in `m` means: a nested type of one of the types `m` is in, or a
    /// top-level one. Nil when it won't exist, or might mean something else here (a shadowed or ambiguous name).
    private func resolveTypePath(_ name: String, in m: Symbol) -> String? {
        let parts = name.split(separator: ".").map(String.init)
        guard let first = parts.first, Self.isTypeSpelling(name) else { return nil }
        if Declaration.shadowedNames.contains(first) || Declaration.moduleQualifiedNames[first] != nil { return nil }
        if genericNames(of: m).contains(first) { return nil }
        var scope = Array(m.pathComponents.dropLast())
        while true {
            let candidate = (scope + parts).joined(separator: ".")
            if knownTypePaths.contains(candidate) && !skippedPaths.contains(candidate) { return candidate }
            if scope.isEmpty { break }
            scope.removeLast()
        }
        if parts.count == 1, knownNames.contains(first), knownTypePaths.contains(first) { return first }
        return nil
    }

    /// What a typealias stands for, when it's another type's plain name.
    private func aliasTarget(_ path: String) -> String? {
        if let t = world.index.typealiasTargets[path], Self.isTypeSpelling(t) { return t }
        if let n = model.types[path], n.kind == "swift.typealias", generated[path] != nil, let s = n.symbol,
           let eq = s.declaration.range(of: " = ") {
            let t = String(s.declaration[eq.upperBound...]).trimmingCharacters(in: .whitespaces)
            if Self.isTypeSpelling(t) { return t }
        }
        return nil
    }

    private static let defaultNumericTypes: Set<String> = [
        "Int", "Int8", "Int16", "Int32", "Int64", "UInt", "UInt8", "UInt16", "UInt32", "UInt64", "Double", "Float",
        "CGFloat", "TimeInterval",
    ]

    /// Whether the type at `path` has a member titled `title` here: declared by hand, generated, or Android's.
    private func typeHas(_ path: String, _ title: String, depth: Int = 0) -> Bool {
        guard depth < 4 else { return false }
        if let target = aliasTarget(path) { return typeHas(target, title, depth: depth + 1) }
        if Self.defaultNumericTypes.contains(path), ["zero", "max", "min", "init()"].contains(title) { return true }
        if world.index.hasMember(path, title) { return true }
        if let n = generated[path] ?? extended[path],
           n.members.contains(where: { $0.name == title && !skippedPaths.contains($0.path) && unavailableReason($0) == nil }) {
            return true
        }
        if world.androidPaths.contains(path + "." + title) { return true }
        if title == "init()" {
            // A generated initializer whose every parameter keeps a literal default.
            if let n = generated[path], n.members.contains(where: { i in
                guard i.kindID == "swift.init", !skippedPaths.contains(i.path), unavailableReason(i) == nil,
                      let count = i.functionSignature?.parameters?.count, count > 0 else { return false }
                return rewriteDefaults(Declaration(i).text).components(separatedBy: " = ").count - 1 == count
            }) {
                return true
            }
            // Option sets have `init()`.
            if let n = generated[path], n.isOptionSet { return true }
            if world.index.conformances[path]?.contains("OptionSet") == true { return true }
            if world.index.types[path]?.contains(where: { $0.inherits.contains("OptionSet") }) == true { return true }
        }
        return false
    }

    /// The element type of a collection parameter: `[X]`, `Set<X>`, or an option set itself.
    private func collectionElementType(_ type: String, in m: Symbol) -> String? {
        if type.hasPrefix("["), type.hasSuffix("]"), !type.contains(":") { return String(type.dropFirst().dropLast()) }
        for set in ["Set<", "Swift.Set<"] where type.hasPrefix(set) && type.hasSuffix(">") {
            return String(type.dropFirst(set.count).dropLast())
        }
        guard let path = resolveTypePath(type, in: m) else { return nil }
        if let n = generated[path], n.isOptionSet { return type }
        if world.index.conformances[path]?.contains("OptionSet") == true
            || world.index.types[path]?.contains(where: { $0.inherits.contains("OptionSet") }) == true {
            return type
        }
        return nil
    }

    /// Whether a value of the type at `path` can be the default of a parameter of `parameterType`: the same type
    /// (through typealiases), or a type meeting a generic parameter's or an opaque type's requirements.
    private func valueFits(_ path: String, parameterType: String, in m: Symbol) -> Bool {
        func canonical(_ p: String) -> String {
            var p = p
            for _ in 0..<4 { if let t = aliasTarget(p), let r = resolveTypePath(t, in: m) ?? (Self.isTypeSpelling(t) ? t : nil) { p = r } else { break } }
            return p
        }
        var param = parameterType
        for prefix in ["some ", "any "] where param.hasPrefix(prefix) {
            let proto = String(param.dropFirst(prefix.count))
            guard Self.isTypeSpelling(proto) else { return false }
            return typeConforms(path, proto) == true
        }
        if genericNames(of: m).contains(param) {
            let constraints = (m.swiftGenerics?.constraints ?? []) + (m.swiftExtension?.constraints ?? [])
            // Only the declaration's own generic parameters can take their type from a default; a type's must
            // already be the value's type.
            if !Self.ownGenericParameters(of: m).contains(param),
               !constraints.contains(where: { $0.kind == "sameType" && $0.lhs == param }) {
                return false
            }
            for c in constraints where c.lhs == param {
                switch c.kind {
                case "sameType":
                    guard let target = resolveTypePath(c.rhs, in: m), canonical(target) == canonical(path) else { return false }
                case "conformance":
                    if typeConforms(path, c.rhs) != true { return false }
                default:
                    return false
                }
            }
            return true
        }
        param = resolveTypePath(param, in: m) ?? param
        return canonical(param) == canonical(path)
    }

    /// Members (USR and path) that keep only literal defaults, as others would clash with a hand-written overload.
    private var literalDefaultsOnly: Set<String> = []

    /// Every member name declared by visible or generated types, for checking `.name` default arguments.
    private var memberNames: Set<String> = []
    /// Names of property-wrapper types: their attributes can't go on a computed stub.
    private var wrapperNames: Set<String> = []

    /// `Name<A, B>` spellings in a declaration, with their arguments.
    static func genericUses(_ text: String) -> [(name: String, args: [String])] {
        var result: [(String, [String])] = []
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            guard chars[i] == "<", i > 0, chars[i - 1].isLetter || chars[i - 1].isNumber || chars[i - 1] == "_" else { i += 1; continue }
            var start = i - 1
            while start > 0, chars[start - 1].isLetter || chars[start - 1].isNumber || chars[start - 1] == "_" || chars[start - 1] == "." { start -= 1 }
            let name = String(chars[start..<i])
            var depth = 0
            var j = i
            var args: [String] = []
            var current = ""
            while j < chars.count {
                let c = chars[j]
                if c == "<" || c == "(" || c == "[" { depth += 1; if depth == 1 { j += 1; continue } }
                if c == ">" && j > 0 && chars[j - 1] == "-" { current.append(c); j += 1; continue }
                if c == ">" || c == ")" || c == "]" { depth -= 1; if depth == 0 { break } }
                if c == "," && depth == 1 { args.append(current.trimmingCharacters(in: .whitespaces)); current = ""; j += 1; continue }
                current.append(c)
                j += 1
            }
            args.append(current.trimmingCharacters(in: .whitespaces))
            result.append((name, args))
            i += 1
        }
        return result
    }

    /// Protocols a generic type's parameters must conform to, by position.
    private func parameterRequirements(_ type: String) -> [[String]]? {
        if let hand = world.index.types[type]?.first(where: { $0.kind != .typealias && !$0.genericParameters.isEmpty }) {
            return hand.genericParameters.map { Array(hand.genericConstraints[$0] ?? []) }
        }
        if let n = model.types[type], generated[type] != nil, let g = n.symbol?.swiftGenerics {
            let names = ownGenericParameters(n)
            return names.map { p in (g.constraints ?? []).filter { $0.kind == "conformance" && $0.lhs == p }.map(\.rhs) }
        }
        return nil
    }

    private func protocolRefines(_ proto: String, _ target: String, depth: Int = 0) -> Bool {
        if proto == target { return true }
        guard depth < 8 else { return false }
        let inherited = (world.index.types[proto]?.first?.inherits ?? []) + (world.protocols[proto]?.inherits ?? [])
        return inherited.contains { protocolRefines($0, target, depth: depth + 1) }
    }

    /// Whether a hand-written struct or class is Hashable: by its own conformances, or for a class by its
    /// superclass's (NSObject is Hashable, so its subclasses are).
    private func isHashableHere(_ key: String, _ decl: SourceIndex.TypeDecl, depth: Int = 0) -> Bool {
        let protos = (world.index.conformances[key] ?? []).union(decl.inherits)
        if protos.contains(where: { protocolRefines($0, "Hashable") }) { return true }
        guard decl.kind == .class, depth < 12 else { return false }
        return decl.inherits.contains { parent in
            if parent == "NSObject" || parent == "Foundation.NSObject" { return true }
            guard let up = world.index.types[parent]?.first(where: { $0.kind == .class }) else { return false }
            return isHashableHere(parent, up, depth: depth + 1)
        }
    }

    /// A generic argument that can't meet its parameter's requirements here: `Never` for a protocol Never doesn't
    /// conform to, a generic parameter without the constraint, or a set element that isn't Hashable.
    private func genericArgumentProblem(_ m: Symbol, constraints: [Symbol.Extension.Constraint]) -> String? {
        let text = Declaration(m).text
        guard text.contains("<") else { return nil }
        let own = Set((m.swiftGenerics?.parameters ?? []).map(\.name))
        // The enclosing type's parameters and constraints count too.
        var constraints = constraints
        var outer = Set<String>()
        let parentPath = m.pathComponents.dropLast().joined(separator: ".")
        if let parent = model.types[parentPath], let g = parent.symbol?.swiftGenerics {
            outer.formUnion((g.parameters ?? []).map(\.name))
            constraints += g.constraints ?? []
        }
        if let hand = world.index.types[parentPath]?.first(where: { !$0.genericParameters.isEmpty }) {
            outer.formUnion(hand.genericParameters)
            for (param, protos) in hand.genericConstraints { for p in protos { constraints.append(.init(kind: "conformance", lhs: param, rhs: p)) } }
        }
        for use in Self.genericUses(text) {
            if use.name == "Set" || use.name == "Swift.Set", let key = use.args.first, let decl = world.index.types[key]?.first(where: { $0.kind != .typealias }),
               decl.kind == .struct || decl.kind == .class {
                if !isHashableHere(key, decl) { return "\(key) isn't Hashable here" }
            }
            guard let reqs = parameterRequirements(use.name), reqs.count == use.args.count else { continue }
            for (arg, needed) in zip(use.args, reqs) {
                for p in needed where !Self.freeProtocols.contains(p) && p != "AnyObject" {
                    if arg == "Never" {
                        if !(Self.neverStandardConformances.contains(p) || world.index.conformances["Never"]?.contains(p) == true) {
                            return "it passes Never to \(use.name), which needs \(p)"
                        }
                    } else if !own.contains(arg), !outer.contains(arg), arg.first?.isUppercase == true, typeConforms(arg, p) == false {
                        return "\(arg) doesn't conform to \(p) here, which \(use.name) needs"
                    } else if own.contains(arg) || outer.contains(arg) {
                        let has = constraints.filter { $0.lhs == arg && $0.kind != "sameType" }.map(\.rhs)
                        if !has.contains(where: { protocolRefines($0, p) }) { return "\(use.name) needs \(arg): \(p)" }
                    }
                }
            }
        }
        return nil
    }

    /// Every protocol an existing type conforms to, with the protocols those refine.
    private func protocolClosure(of path: String) -> Set<String> {
        var result = Set<String>()
        var queue = Array(world.index.conformances[path] ?? []) + (world.index.types[path]?.flatMap(\.inherits) ?? [])
        while let p = queue.popLast() {
            guard result.insert(p).inserted else { continue }
            queue += (world.index.types[p]?.flatMap(\.inherits) ?? []) + (world.protocols[p]?.inherits ?? [])
        }
        return result
    }

    /// Whether an existing type already gets `m` from a protocol it conforms to: a hand-written protocol extension,
    /// the standard library's (`>` from Comparable), or Foundation's.
    private func providedByProtocol(_ m: Symbol, path: String) -> Bool {
        let protos = protocolClosure(of: path)
        if protos.contains(where: { world.index.members[$0]?.contains(m.name) == true }) { return true }
        if protos.contains(where: { world.androidPaths.contains($0 + "." + m.name) }) { return true }
        let derived: [String: String] = [">(_:_:)": "Comparable", "<=(_:_:)": "Comparable", ">=(_:_:)": "Comparable",
                                         "!=(_:_:)": "Equatable", "...(_:_:)": "Comparable", "..<(_:_:)": "Comparable"]
        if let p = derived[m.name], protos.contains(p) { return true }
        return false
    }

    /// An overload that calls to a hand-written one would also match: the hand-written one takes more labels
    /// (with defaults, presumably), or this one adds defaulted ones.
    private func overloadClash(_ m: Symbol, path: String, allDefaults: Bool = false) -> String? {
        guard m.kindID == "swift.init" || m.kindID.hasSuffix("method"), m.name.contains("(") else { return nil }
        func labels(_ title: String) -> [String] {
            guard let open = title.firstIndex(of: "(") else { return [] }
            return title[title.index(after: open)...].split(separator: ":").map(String.init).filter { $0 != ")" }
        }
        func isSubsequence(_ a: [String], of b: [String]) -> Bool {
            var i = 0
            for x in b where i < a.count && a[i] == x { i += 1 }
            return i == a.count
        }
        let base = SourceIndex.baseName(m.name)
        let mine = labels(m.name)
        let hasDefaults = rewriteDefaults(Declaration(m).text, for: allDefaults ? m : nil).contains(" = ")
        for title in (world.index.members[path] ?? []).sorted() where SourceIndex.baseName(title) == base && title.contains("(") && title != m.name {
            let theirs = labels(title)
            if theirs.count > mine.count, isSubsequence(mine, of: theirs) {
                return "the hand-written \(title) covers it with default arguments"
            }
            if hasDefaults, mine.count > theirs.count, isSubsequence(theirs, of: mine) {
                return "its default arguments would make calls to the hand-written \(title) ambiguous"
            }
        }
        return nil
    }

    /// A typealias whose generic arguments are known (from an earlier pass) to meet their requirements.
    private func aliasEmittable(_ node: TypeNode) -> Bool {
        guard let s = node.symbol else { return true }
        return genericArgumentProblem(s, constraints: (s.swiftGenerics?.constraints ?? []) + (s.swiftExtension?.constraints ?? [])) == nil
    }

    static func isOpaqueTypealias(_ s: Symbol) -> Bool {
        s.kindID == "swift.typealias" && s.declaration.contains("= some ")
    }

    /// `@Binding public var x: T` → `public var x: T`: a stub is computed.
    func strippingPropertyWrappers(_ text: String) -> String {
        guard text.contains("@") else { return text }
        var out = text
        for name in wrapperNames where out.contains("@" + name) {
            out = out.replacingOccurrences(of: #"@\#(name)(<[^>]*>)?(\([^)]*\))? "#, with: "", options: .regularExpression)
        }
        return out
    }

    /// Problems of a member on an existing type or a generated one that the declaration checks miss.
    private func memberProblem(_ m: Symbol, existing path: String?) -> String? {
        if Self.isOpaqueTypealias(m) { return "an opaque typealias, which only the compiler can infer" }
        if m.name.hasPrefix("$") { return "a property wrapper's projected value, which a computed stub can't declare" }
        let constraints = (m.swiftGenerics?.constraints ?? []) + (m.swiftExtension?.constraints ?? [])
        let params = Set((m.swiftGenerics?.parameters ?? []).map(\.name)).union(constraints.map { String($0.lhs.split(separator: ".").first ?? "") })
        if let c = constraints.first(where: { $0.kind != "sameType" && params.contains($0.rhs) }) {
            return "its constraint \(c.lhs): \(c.rhs) names a generic parameter of the same name as the protocol"
        }
        if let c = constraints.first(where: { $0.kind == "sameType" && $0.rhs.contains("<") && params.contains(String($0.rhs.prefix { $0 != "<" })) }) {
            return "its constraint \(c.lhs) == \(c.rhs) names a generic parameter of the same name as the type"
        }
        if let why = genericArgumentProblem(m, constraints: constraints) { return why }
        if m.kindID == "swift.init", let path, let hand = world.index.types[path]?.first(where: { $0.kind == .struct }),
           !hand.storedProperties.isEmpty, m.name == "init(" + hand.storedProperties.map { $0 + ":" }.joined() + ")" {
            return "the hand-written struct's memberwise initializer has this signature"
        }
        if let path, let hand = world.index.types[path]?.first(where: { $0.kind != .typealias }), let n = model.types[path] {
            let ios = ownGenericParameters(n)
            let missing = Set(ios).subtracting(hand.genericParameters)
            if !missing.isEmpty {
                let names = Set(m.declarationFragments.filter { $0.kind == "typeIdentifier" || $0.kind == "genericParameter" }.map(\.spelling))
                    .union(constraints.flatMap { [String($0.lhs.split(separator: ".").first ?? ""), $0.rhs] })
                if let p = missing.sorted().first(where: { names.contains($0) || m.declaration.contains("<\($0)") }) {
                    return "the hand-written \(path) has no generic parameter \(p)"
                }
            }
        }
        return nil
    }

    private func computeMemberNames() -> Set<String> {
        var names = Set<String>()
        for (path, titles) in world.index.members where world.index.declaringModules(path).contains(where: { visible.contains($0) }) || world.index.types[path] == nil {
            for t in titles { names.insert(SourceIndex.baseName(t)) }
        }
        for p in world.androidPaths { if let last = p.split(separator: ".").last { names.insert(SourceIndex.baseName(String(last))) } }
        for (path, node) in generated {
            _ = path
            for m in node.members where m.kindID == "swift.enum.case" || m.kindID == "swift.type.property" || m.kindID == "swift.type.method" {
                names.insert(SourceIndex.baseName(m.name))
            }
        }
        return names
    }
}
