// `@ComputedProperty` and `@DeferredProperty`: an entity property whose value the entity computes (now, or
// asynchronously when asked). The property keeps its own getter; the macro adds `$name`, an `EntityProperty`
// with the attribute's title, description, visibility and indexing key, as `@Property` gives a stored property.
// A synchronous getter's value is read into it; a deferred (async) one's is left unset.
import SwiftSyntax
import SwiftSyntaxMacros

public struct EntityPropertyMacro: AccessorMacro, PeerMacro {
    /// None: the property keeps the getter it's written with.
    public static func expansion(
        of node: AttributeSyntax,
        providingAccessorsOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AccessorDeclSyntax] {
        []
    }

    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard let variable = declaration.as(VariableDeclSyntax.self), variable.bindings.count == 1,
              let binding = variable.bindings.first,
              let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.trimmed,
              let type = binding.typeAnnotation?.type.trimmed,
              !variable.modifiers.contains(where: { $0.name.text == "static" || $0.name.text == "class" })
        else { return [] }

        var arguments: [String: String] = [:]
        if case .argumentList(let list) = node.arguments {
            for argument in list {
                guard let label = argument.label?.text else { continue }
                let value = argument.expression.trimmedDescription
                if value != "nil" { arguments[label] = value }
            }
        }
        let title = arguments["title"] ?? "\"\(words(name.text))\""
        var initArguments = ["title: \(title)"]
        if let description = arguments["description"] { initArguments.append("description: \(description)") }
        if let visibility = arguments["visibility"] { initArguments.append("visibility: \(visibility)") }
        if let key = arguments["indexingKey"] { initArguments.append("indexingKey: \(key)") }

        let read: String
        switch getterEffects(of: binding) {
        case .plain: read = "property.wrappedValue = self.\(name.text)\n"
        case .throwing: read = "if let value = try? self.\(name.text) { property.wrappedValue = value }\n"
        case .async: read = ""
        }
        let access = variable.modifiers.first { ["public", "package", "internal", "fileprivate", "private"].contains($0.name.text) }
            .map { "\($0.name.text) " } ?? ""
        return [
            """
            \(raw: access)var $\(raw: name.text): AppIntents.EntityProperty<\(type)> {
                let property = AppIntents.EntityProperty<\(type)>(\(raw: initArguments.joined(separator: ", ")))
                \(raw: read)return property
            }
            """
        ]
    }

    enum Effects { case plain, throwing, async }

    /// Whether the property's getter is `async`, `throws`, or neither.
    static func getterEffects(of binding: PatternBindingSyntax) -> Effects {
        guard case .accessors(let accessors) = binding.accessorBlock?.accessors else { return .plain }
        for accessor in accessors where accessor.accessorSpecifier.tokenKind == .keyword(.get) {
            if accessor.effectSpecifiers?.asyncSpecifier != nil { return .async }
            if accessor.effectSpecifiers?.throwsClause != nil { return .throwing }
        }
        return .plain
    }
}

/// `releaseDate` → "Release Date".
func words(_ name: String) -> String {
    var result = ""
    for (index, character) in name.enumerated() {
        if index == 0 {
            result.append(contentsOf: character.uppercased())
        } else if character.isUppercase, let last = result.last, last.isLowercase || last.isNumber {
            result.append(" ")
            result.append(character)
        } else if character == "_" {
            result.append(" ")
        } else {
            result.append(character)
        }
    }
    return result
}
