// `#KeyPath(\Type.property.subproperty)`: the string `#keyPath(Type.property.subproperty)` gives on iOS, the
// properties' names joined with dots. The argument is a real key path, so it's type-checked.
import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

public struct KeyPathMacro: ExpressionMacro {
    public static func expansion(
        of node: some FreestandingMacroExpansionSyntax,
        in context: some MacroExpansionContext
    ) throws -> ExprSyntax {
        guard node.arguments.count == 1, let argument = node.arguments.first, argument.label == nil,
              let keyPath = argument.expression.as(KeyPathExprSyntax.self)
        else {
            throw DiagnosticsError(diagnostics: [KeyPathDiagnostic.notAKeyPath.diagnose(at: Syntax(node))])
        }
        var names: [String] = []
        for component in keyPath.components {
            switch component.component {
            case .property(let property):
                guard property.declName.argumentNames == nil else {
                    throw DiagnosticsError(diagnostics: [KeyPathDiagnostic.unsupportedComponent.diagnose(at: Syntax(component))])
                }
                names.append(SelectorNaming.unescaped(property.declName.baseName.text))
            case .optional:
                // `\Type.optional?.name` is `#keyPath(Type.optional.name)`.
                continue
            default:
                throw DiagnosticsError(diagnostics: [KeyPathDiagnostic.unsupportedComponent.diagnose(at: Syntax(component))])
            }
        }
        // `\Module.Type.name` parses with `Module` as the root and `Type` as a property: names that start with a
        // capital before the last are taken for types, as properties rarely do.
        while names.count > 1, let first = names.first?.first, first.isUppercase {
            names.removeFirst()
        }
        guard !names.isEmpty else {
            throw DiagnosticsError(diagnostics: [KeyPathDiagnostic.notAKeyPath.diagnose(at: Syntax(node))])
        }
        return "\(literal: names.joined(separator: "."))"
    }
}

enum KeyPathDiagnostic: String, DiagnosticMessage {
    case notAKeyPath
    case unsupportedComponent

    var message: String {
        switch self {
        case .notAKeyPath:
            "#KeyPath needs a key path with its root type, such as \\CALayer.opacity"
        case .unsupportedComponent:
            "#KeyPath can only name properties; subscripts, methods and tuple elements have no key-value coding name"
        }
    }

    var diagnosticID: MessageID { MessageID(domain: "ObjectiveC", id: rawValue) }
    var severity: DiagnosticSeverity { .error }

    func diagnose(at node: Syntax) -> Diagnostic { Diagnostic(node: node, message: self) }
}
