// `@Entry`: turns a property declared in an extension of `EnvironmentValues` into an environment value with its own
// key. The key is a private type next to the property; its default value is the property's initializer (or nil for
// an optional without one).
import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

public struct EntryMacro: AccessorMacro, PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingAccessorsOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AccessorDeclSyntax] {
        let entry = try Entry(declaration)
        return [
            "get { self[\(raw: entry.keyName).self] }",
            "set { self[\(raw: entry.keyName).self] = newValue }",
        ]
    }

    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        let entry = try Entry(declaration)
        let defaultValue: DeclSyntax
        switch (entry.type, entry.initializer) {
        case let (type?, initializer?):
            defaultValue = "static var defaultValue: \(type) { \(initializer) }"
        case let (type?, nil):
            defaultValue = "static var defaultValue: \(type) { nil }"
        case let (nil, initializer?):
            // Without a type the key can only infer it from a stored constant.
            defaultValue = "nonisolated(unsafe) static let defaultValue = \(initializer)"
        case (nil, nil):
            throw DiagnosticsError(diagnostics: [EntryDiagnostic.needsTypeOrValue.diagnose(at: Syntax(declaration))])
        }
        return [
            """
            private struct \(raw: entry.keyName): SwiftUI.EnvironmentKey {
                \(defaultValue)
            }
            """
        ]
    }
}

/// The parts of an `@Entry` property the expansions need.
struct Entry {
    var name: String
    var type: TypeSyntax?
    var initializer: ExprSyntax?

    var keyName: String { "__Key_\(name)" }

    init(_ declaration: some DeclSyntaxProtocol) throws {
        guard let variable = declaration.as(VariableDeclSyntax.self), variable.bindingSpecifier.tokenKind == .keyword(.var),
              variable.bindings.count == 1, let binding = variable.bindings.first,
              let pattern = binding.pattern.as(IdentifierPatternSyntax.self), binding.accessorBlock == nil
        else {
            throw DiagnosticsError(diagnostics: [EntryDiagnostic.notAStoredVar.diagnose(at: Syntax(declaration))])
        }
        name = pattern.identifier.trimmedDescription.filter { $0 != "`" }
        type = binding.typeAnnotation?.type.trimmed
        initializer = binding.initializer?.value.trimmed
        if initializer == nil, let type, !Entry.isOptional(type) {
            throw DiagnosticsError(diagnostics: [EntryDiagnostic.needsTypeOrValue.diagnose(at: Syntax(declaration))])
        }
    }

    static func isOptional(_ type: TypeSyntax) -> Bool {
        if type.is(OptionalTypeSyntax.self) || type.is(ImplicitlyUnwrappedOptionalTypeSyntax.self) { return true }
        if let identifier = type.as(IdentifierTypeSyntax.self), identifier.name.text == "Optional" { return true }
        return false
    }
}

enum EntryDiagnostic: String, DiagnosticMessage {
    case notAStoredVar
    case needsTypeOrValue

    var message: String {
        switch self {
        case .notAStoredVar: "'@Entry' applies to a single 'var' without accessors"
        case .needsTypeOrValue: "'@Entry' needs a default value, unless its type is optional"
        }
    }

    var diagnosticID: MessageID { MessageID(domain: "SwiftUIMacros", id: rawValue) }
    var severity: DiagnosticSeverity { .error }

    func diagnose(at node: Syntax) -> Diagnostic { Diagnostic(node: node, message: self) }
}
