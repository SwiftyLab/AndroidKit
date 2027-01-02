// `@UnionValue`: an enum whose cases each carry one value (`case person(PersonEntity)`, `case text(String)`)
// becomes a union value. The macro adds `Cases`, an enum of the case names that is the union's `AppEnum`, the
// types the cases carry, and the value the enum carries now.
import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

public struct UnionValueMacro: ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        guard declaration.is(EnumDeclSyntax.self) else {
            throw DiagnosticsError(diagnostics: [
                Diagnostic(node: Syntax(node), message: UnionValueDiagnostic.notAnEnum)
            ])
        }
        var cases: [(name: String, type: String)] = []
        for member in declaration.memberBlock.members {
            guard let caseDecl = member.decl.as(EnumCaseDeclSyntax.self) else { continue }
            for element in caseDecl.elements {
                guard let parameters = element.parameterClause?.parameters, parameters.count == 1,
                      let parameter = parameters.first
                else {
                    throw DiagnosticsError(diagnostics: [
                        Diagnostic(node: Syntax(element), message: UnionValueDiagnostic.caseNeedsOneValue)
                    ])
                }
                cases.append((element.name.text, parameter.type.trimmedDescription))
            }
        }
        let access = accessModifier(of: declaration)
        let names = Set(protocols.map(protocolName))
        let conformances = ["_IntentValueRepresentable", "AppUnionValue"].filter(names.contains)
            .map { "AppIntents.\($0)" }
        let clause = conformances.isEmpty ? "" : ": " + conformances.joined(separator: ", ")
        let caseList = cases.isEmpty ? "" : "case " + cases.map(\.name).joined(separator: ", ")
        let types = cases.map { "\($0.type).self" }.joined(separator: ", ")
        let values = cases.map { "case .\($0.name)(let value): return value" }.joined(separator: "\n")
        let switchBody = cases.isEmpty ? "switch self {}" : "switch self {\n\(values)\n}"
        return [
            try ExtensionDeclSyntax(
                """
                extension \(type.trimmed)\(raw: clause) {
                    \(raw: access)enum Cases: String, AppIntents.AppUnionValueCasesProviding {
                        \(raw: caseList)
                        \(raw: access)typealias UnionValue = \(type.trimmed)
                    }
                    \(raw: access)static var allIntentValueTypes: [any AppIntents._IntentValue.Type] { [\(raw: types)] }
                    \(raw: access)nonisolated var asIntentValue: any AppIntents._IntentValue {
                        \(raw: switchBody)
                    }
                }
                """
            )
        ]
    }
}

enum UnionValueDiagnostic: String, DiagnosticMessage {
    case notAnEnum
    case caseNeedsOneValue

    var message: String {
        switch self {
        case .notAnEnum: "@UnionValue applies only to an enum"
        case .caseNeedsOneValue: "Each case of a union value carries exactly one value"
        }
    }

    var diagnosticID: MessageID { MessageID(domain: "AppIntentsMacros", id: rawValue) }
    var severity: DiagnosticSeverity { .error }
}
