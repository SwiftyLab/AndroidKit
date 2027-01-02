import Foundation

/// Generates every framework module's missing API (Config.frameworkModules), after UIKit's.
enum FrameworkGenerator {
    /// Writes the modules' Generated folders and returns the report's framework section.
    static func run(root: URL, config: Config, values uikitValues: ConstantValues, uikitModel: Model,
                    only: Set<String>?) throws -> String {
        let symbols = root.appendingPathComponent("build/symbols")
        let iosDir = symbols.appendingPathComponent("ios")
        let unavailableDir = root.appendingPathComponent("Tools/UIKitStubGen/Unavailable")
        let package = try PackageGraph.load(root: root)
        let modules = Config.frameworkModules.filter { package.targets[$0.name] != nil }
        let regenerated = Set(modules.map(\.name))

        // Android's SDK: every path, type name and class.
        var androidPaths = Set<String>(), androidTypeNames = Set<String>(), androidClasses = Set<String>()
        var nsObjectMembers = Set<String>()
        // Types of the Android platform module (C types and their overlays, such as POSIXErrorCode).
        var platformTypeNames = Set<String>()
        let androidDir = symbols.appendingPathComponent("android")
        for file in try FileManager.default.contentsOfDirectory(atPath: androidDir.path).sorted() where file.hasSuffix(".symbols.json") {
            let g = try SymbolGraphLoader.load(androidDir.appendingPathComponent(file))
            let isPlatformModule = file == "Android.symbols.json"
            for s in g.symbols where s.accessLevel == "public" || s.accessLevel == "open" {
                androidPaths.insert(s.path)
                if isPlatformModule && s.isType && s.pathComponents.count == 1 { platformTypeNames.insert(s.name) }
                if s.isType || s.kindID == "swift.associatedtype" { androidTypeNames.formUnion(s.pathComponents) }
                if s.kindID == "swift.class" { androidClasses.insert(s.path) }
                if s.pathComponents.count == 2 && s.pathComponents[0] == "NSObject" { nsObjectMembers.insert(s.name) }
            }
        }

        // What AndroidKit declares by hand: every regular target's sources, and the packages it depends on.
        var index = SourceIndex()
        var scannedProducts = Set<String>()
        for (name, target) in package.targets.sorted(by: { $0.key < $1.key }) where target.type == "regular" {
            let dir = root.appendingPathComponent(target.path)
            // UIKit's and the other non-framework modules' generated code is current: count it.
            try index.scan(module: name, directory: dir, includeGenerated: false)
            if !regenerated.contains(name) {
                let generated = dir.appendingPathComponent("Generated")
                if FileManager.default.fileExists(atPath: generated.path) { try index.scan(module: name, directory: generated, includeGenerated: true) }
            }
            for p in target.productDependencies where scannedProducts.insert(p.product).inserted {
                if let dir = checkout(root: root, package: p.package, target: p.product) {
                    try index.scan(module: p.product, directory: dir)
                }
            }
        }

        // Every framework's model, for protocols other modules conform to.
        var models: [String: Model] = [:]
        var world = FrameworkWorld(config: config, package: package, index: index, androidPaths: androidPaths,
                                   androidTypeNames: androidTypeNames, androidClasses: androidClasses,
                                   androidNSObjectMembers: nsObjectMembers, apiModules: apiModules(package, config: config))
        for node in uikitModel.types.values where node.isProtocol { world.protocols[node.dottedPath] = ProtocolSummary.from(node) }
        world.addClasses(of: uikitModel)
        for m in modules {
            var graphs: [SymbolGraph] = []
            for ios in m.iosModules { graphs += try SymbolGraphLoader.loadModule(ios, in: iosDir) }
            guard !graphs.isEmpty else { continue }
            let model = ModelBuilder.build(graphs: graphs, config: config, owns: { s in
                !s.usr.contains("::SYNTHESIZED::") && s.accessLevel != "private" && s.accessLevel != "internal"
            }, uikit: false)
            for node in model.types.values where node.isProtocol && node.symbol != nil {
                world.protocols[node.dottedPath] = ProtocolSummary.from(node)
            }
            for node in model.types.values {
                for s in node.members where s.kindID == "swift.associatedtype" { world.associatedTypeNames.insert(s.name) }
            }
            var byUSR: [String: String] = [:]
            for g in graphs { for s in g.symbols { byUSR[s.usr] = s.path } }
            for g in graphs {
                for r in g.relationships where r.kind == "conformsTo" && r.source == "s:s5NeverO" {
                    if let p = byUSR[r.target] ?? r.targetFallback?.split(separator: ".").dropFirst().joined(separator: ".") {
                        world.neverConformances.insert(p)
                    }
                }
            }
            world.addClasses(of: model)
            models[m.name] = model
        }

        let order = package.topologicalOrder(modules.map(\.name))
        var reports: [FrameworkReport] = []
        let allValues = try frameworkValues(symbols: symbols, base: uikitValues)
        for name in order {
            guard let fm = modules.first(where: { $0.name == name }) else { continue }
            if let only, !only.contains(name) {
                // Not regenerated: what it generated before still counts as declared.
                let generated = root.appendingPathComponent(package.targets[name]!.path).appendingPathComponent("Generated")
                if FileManager.default.fileExists(atPath: generated.path) {
                    try world.index.scan(module: name, directory: generated, includeGenerated: true)
                }
                continue
            }
            guard let model = models[name] else {
                print("\(name): no iOS symbol graphs in build/symbols/ios, skipped")
                continue
            }
            let unavailable = try UnavailableList.load(module: name, directory: unavailableDir)
            let trapName = (world.index.globals[name] ?? []).contains { $0.hasPrefix("_unimplemented(") } ? "_generatedStubUnimplemented" : "_unimplemented"
            // A nested type of this module named like one of Android's top-level types hides it; references get the module.
            let saved = Declaration.shadowedNames
            Declaration.shadowedNames = Set(model.types.values.filter { $0.path.count > 1 && $0.symbol != nil }.map(\.name))
                .intersection(androidTypeNames.filter { androidPaths.contains($0) })
            defer { Declaration.shadowedNames = saved }
            // A type another module of AndroidKit declares that Android's SDK declares as well is ambiguous here.
            let deps = package.closure(of: name)
            var qualified: [String: String] = [:]
            for (path, decls) in world.index.types where !path.contains(".") && androidPaths.contains(path) && androidTypeNames.contains(path) {
                if let d = decls.first(where: { $0.isPublic && $0.module != name && deps.contains($0.module) && world.apiModules.contains($0.module) }) {
                    qualified[path] = d.module
                }
            }
            let savedQualified = Declaration.moduleQualifiedNames
            Declaration.moduleQualifiedNames = qualified
            defer { Declaration.moduleQualifiedNames = savedQualified }
            UnavailableList.matched = []
            var emitter = FrameworkEmitter(module: name, iosModules: fm.iosModules, model: model, world: world,
                                           values: allValues, unavailable: unavailable, trapName: trapName)
            emitter.classify()
            // Conformances depend on which members are emitted, and `T == X` members on X's conformances: emit
            // until the conformances settle.
            var files: [String: String] = [:]
            let classified = emitter
            var known: [String: [String]]?
            for _ in 0..<4 {
                var pass = classified
                pass.knownConformances = known
                files = pass.files()
                emitter = pass
                if pass.emittedConformances == known { break }
                known = pass.emittedConformances
            }
            let dir = root.appendingPathComponent(package.targets[name]!.path)
            let generatedDir = dir.appendingPathComponent("Generated")
            try? FileManager.default.removeItem(at: generatedDir)
            // The placeholder types UIKit needs that the module's own stubs don't declare.
            let declared = Set(emitter.generated.values.filter { $0.path.count == 1 }.map(\.name))
            let placeholders = Placeholders.source(config: config, module: name, skipping: declared)
            if !files.isEmpty || placeholders != nil {
                try FileManager.default.createDirectory(at: generatedDir, withIntermediateDirectories: true)
            }
            let handWritten = world.index.fileNames[name] ?? []
            if !files.isEmpty {
                files["_Unimplemented.swift"] = nil
                for (file, contents) in files {
                    let fileName = handWritten.contains(file.lowercased()) ? String(file.dropLast(6)) + "+Generated.swift" : file
                    let names = Set(contents.split(whereSeparator: { !($0.isLetter || $0.isNumber || $0 == "_") }).map(String.init))
                    let header = emitter.header(imports: emitter.imports, platformModule: !names.isDisjoint(with: platformTypeNames))
                    try (header + contents).write(to: generatedDir.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
                }
                let support = handWritten.contains("_unimplemented.swift") ? "_Unimplemented+Generated.swift" : "_Unimplemented.swift"
                try trapSource(module: name, trapName: trapName).write(to: generatedDir.appendingPathComponent(support), atomically: true, encoding: .utf8)
            }
            if let placeholders {
                try placeholders.write(to: generatedDir.appendingPathComponent("Placeholders.swift"), atomically: true, encoding: .utf8)
            }
            // Later modules see what this one now declares.
            if FileManager.default.fileExists(atPath: generatedDir.path) {
                try world.index.scan(module: name, directory: generatedDir, includeGenerated: true)
            }
            emitter.report.unmatchedUnavailable = unavailable.unmatched.filter { !unavailable.redundant.contains($0) }
            emitter.report.redundantUnavailable = unavailable.redundant
            reports.append(emitter.report)
            let r = emitter.report
            print("\(name): \(r.stubs) stubs, \(r.real) real, \(r.handWritten) hand-written, \(r.unavailable) unavailable, \(r.skipped.count) skipped")
        }
        return reportText(reports)
    }

    /// The checkout of a package dependency's target, wherever SwiftPM put it.
    static func checkout(root: URL, package: String, target: String) -> URL? {
        let build = root.appendingPathComponent(".build")
        var candidates = [build.appendingPathComponent("checkouts/\(package)/Sources/\(target)")]
        if let dirs = try? FileManager.default.contentsOfDirectory(atPath: build.path) {
            for d in dirs.sorted() { candidates.append(build.appendingPathComponent("\(d)/checkouts/\(package)/Sources/\(target)")) }
        }
        return candidates.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// Modules generated files may import: the libraries' targets and the modules UIKit's API is spread over.
    static func apiModules(_ package: PackageGraph, config: Config) -> Set<String> {
        var result = package.productTargets
        result.formUnion(config.placeholderModules)
        result.formUnion(["UIKitFoundationShims", "CoreGraphics", "QuartzCore", "UniformTypeIdentifiers"])
        for t in package.targets.values { for p in t.productDependencies { result.insert(p.product) } }
        result.subtract(Config.internalModules)
        // C modules and macro implementations aren't imported.
        result.subtract(["CommonCrypto", "zlib", "CZlib", "CAndroidNDK", "CFreeType", "CHarfBuzz", "CVulkan"])
        result = result.filter { !$0.hasSuffix("Macros") && !$0.hasSuffix("MacrosCore") }
        return result
    }

    static func trapSource(module: String, trapName: String) -> String {
        """
        // Generated by Tools/UIKitStubGen. What the generated stubs call: they're \(module) API that exists so code
        // compiles, but isn't implemented on Android yet. Calling one stops the app with its name.

        @inline(never)
        func \(trapName)(_ symbol: StaticString, file: StaticString = #fileID, line: UInt = #line) -> Never {
            fatalError("\(module): \\(symbol) is not implemented on Android", file: file, line: line)
        }

        """
    }

    /// UIKit's constant values plus every framework's (build/symbols/values/<Module>.json).
    static func frameworkValues(symbols: URL, base: ConstantValues) throws -> ConstantValues {
        var result = base
        let dir = symbols.appendingPathComponent("values")
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return result }
        for f in files.sorted() where f.hasSuffix(".json") {
            let v = try ConstantValues(contentsOf: dir.appendingPathComponent(f))
            result.values.merge(v.values) { a, _ in a }
        }
        return result
    }

    static func reportText(_ reports: [FrameworkReport]) -> String {
        var out = "Frameworks\n\n"
        out += "module                     iOS  hand-written  real  stubs  unavailable  skipped\n"
        for r in reports.sorted(by: { $0.iosSymbols < $1.iosSymbols }) {
            out += "framework \(r.module) ios \(r.iosSymbols) hand-written \(r.handWritten) real \(r.real) stubs \(r.stubs) unavailable \(r.unavailable) skipped \(r.skipped.count)\n"
        }
        for r in reports.sorted(by: { $0.module < $1.module }) {
            out += "\n== \(r.module) (iOS \(r.iosModules.joined(separator: ", ")))\n"
            let reasons = Dictionary(grouping: r.skipped, by: { normalizedReason($0.reason) }).mapValues(\.count)
                .sorted { ($0.value, $1.key) > ($1.value, $0.key) }
            out += "Skipped: \(r.skipped.count)" + (reasons.isEmpty ? "" : "; most common: " + reasons.prefix(6).map { "\($0.key) (\($0.value))" }.joined(separator: ", ")) + "\n"
            for s in r.skipped.sorted(by: { ($0.path, $0.reason) < ($1.path, $1.reason) }) { out += "  \(s.path)  [\(s.reason)]\n" }
            if !r.redundantUnavailable.isEmpty {
                out += "Unavailable entries their type's entry already covers: \(r.redundantUnavailable.count)\n"
                for p in r.redundantUnavailable { out += "  \(p)\n" }
            }
            if !r.unmatchedUnavailable.isEmpty {
                out += "Unavailable entries that matched nothing: \(r.unmatchedUnavailable.count)\n"
                for p in r.unmatchedUnavailable { out += "  \(p)\n" }
            }
            if !r.notes.isEmpty {
                out += "Notes: \(r.notes.count)\n"
                for n in r.notes.sorted(by: { ($0.path, $0.note) < ($1.path, $1.note) }) { out += "  \(n.path)  [\(n.note)]\n" }
            }
        }
        return out
    }

    private static func normalizedReason(_ reason: String) -> String {
        if reason.hasPrefix("names ") { return "missing " + (reason.dropFirst(6).components(separatedBy: ",").first ?? "") }
        if reason.hasPrefix("declared in ") { return "declared in another module" }
        return reason
    }
}
