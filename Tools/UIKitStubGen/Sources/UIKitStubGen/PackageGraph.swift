import Foundation

/// AndroidKit's targets and what each depends on, from `swift package dump-package`.
struct PackageGraph {
    struct Target {
        var name: String
        var path: String
        var dependencies: [String]
        /// Products of other packages, as (product, package identity).
        var productDependencies: [(product: String, package: String)]
        var isSwift6: Bool
        var type: String
    }

    var targets: [String: Target] = [:]
    /// Targets of the package's library products.
    var productTargets: Set<String> = []

    init(targets: [Target], productTargets: Set<String> = []) {
        for t in targets { self.targets[t.name] = t }
        self.productTargets = productTargets
    }

    /// Runs `swift package dump-package` in `root`.
    static func load(root: URL) throws -> PackageGraph {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = ["swift", "package", "--package-path", root.path, "dump-package"]
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        try p.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else {
            throw GraphError(message: String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
        }
        return try parse(data)
    }

    struct GraphError: Error, CustomStringConvertible {
        var message: String
        var description: String { "swift package dump-package failed: \(message)" }
    }

    static func parse(_ data: Data) throws -> PackageGraph {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let targets = json["targets"] as? [[String: Any]] else { return PackageGraph(targets: []) }
        var result: [Target] = []
        for t in targets {
            guard let name = t["name"] as? String else { continue }
            var deps: [String] = []
            var products: [(String, String)] = []
            for d in t["dependencies"] as? [[String: Any]] ?? [] {
                if let byName = d["byName"] as? [Any], let n = byName.first as? String { deps.append(n) }
                if let target = d["target"] as? [Any], let n = target.first as? String { deps.append(n) }
                if let product = d["product"] as? [Any], let n = product.first as? String {
                    products.append((n, product.count > 1 ? (product[1] as? String ?? n) : n))
                }
            }
            var swift6 = true
            for s in t["settings"] as? [[String: Any]] ?? [] {
                if let kind = s["kind"] as? [String: Any], let mode = kind["swiftLanguageMode"] as? [String: Any],
                   let v = mode["_0"] as? String, v.hasPrefix("5") || v.hasPrefix("4") {
                    swift6 = false
                }
            }
            result.append(Target(name: name, path: t["path"] as? String ?? "Sources/\(name)", dependencies: deps,
                                 productDependencies: products, isSwift6: swift6, type: t["type"] as? String ?? "regular"))
        }
        var productTargets = Set<String>()
        for p in json["products"] as? [[String: Any]] ?? [] {
            for t in p["targets"] as? [String] ?? [] { productTargets.insert(t) }
        }
        return PackageGraph(targets: result, productTargets: productTargets)
    }

    /// `module` and every target it depends on, directly or not. Macro targets are plugins built for the host:
    /// neither they nor their dependencies are importable.
    func closure(of module: String) -> Set<String> {
        var seen = Set<String>()
        var queue = [module]
        while let m = queue.popLast() {
            guard let t = targets[m], t.type != "macro", seen.insert(m).inserted else { continue }
            queue += t.dependencies
        }
        return seen
    }

    /// Products of other packages `module` can import, directly or through its dependencies.
    func products(of module: String) -> [(product: String, package: String)] {
        closure(of: module).sorted().flatMap { targets[$0]?.productDependencies ?? [] }
    }

    /// Whether adding a dependency of `module` on `other` would make a cycle.
    func wouldCycle(_ module: String, dependingOn other: String) -> Bool {
        closure(of: other).contains(module)
    }

    /// Modules in an order where every module comes after the modules it depends on.
    func topologicalOrder(_ modules: [String]) -> [String] {
        var result: [String] = []
        var done = Set<String>()
        func visit(_ m: String, _ depth: Int) {
            guard !done.contains(m), depth < 200 else { return }
            done.insert(m)
            for d in (targets[m]?.dependencies ?? []).sorted() { visit(d, depth + 1) }
            result.append(m)
        }
        for m in modules.sorted() { visit(m, 0) }
        let wanted = Set(modules)
        return result.filter { wanted.contains($0) }
    }
}
