import Foundation

/// Decides whether every type a declaration mentions will exist on Android.
struct Resolver {
    var knownNames: Set<String>

    init(model: Model, androidGraphs: [SymbolGraph], config: Config) {
        var names = config.builtinNames
        names.formUnion(config.handWrittenTypeNames)
        names.formUnion(config.placeholders.map(\.name))
        for node in model.types.values {
            names.formUnion(node.path)
        }
        for graph in androidGraphs {
            for s in graph.symbols where s.isType || s.kindID == "swift.associatedtype" {
                names.formUnion(s.pathComponents)
            }
        }
        knownNames = names
    }

    /// The first type name in `symbol`'s declaration that won't exist, if any.
    func unresolved(_ symbol: Symbol, genericNames: Set<String>) -> String? {
        var local = genericNames
        local.formUnion(symbol.swiftGenerics?.parameters?.map(\.name) ?? [])
        for f in symbol.declarationFragments where f.kind == "typeIdentifier" {
            let name = f.spelling
            if knownNames.contains(name) || local.contains(name) { continue }
            return name
        }
        return nil
    }
}
