// `#Selector(...)`: the selector of a method or property reference, named as the Swift compiler names `@objc`
// members. The reference itself is type-checked by the macro's declaration (its argument is generic), so a typo
// is a compile error, as with `#selector`.
import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

public struct SelectorMacro: ExpressionMacro {
    public static func expansion(
        of node: some FreestandingMacroExpansionSyntax,
        in context: some MacroExpansionContext
    ) throws -> ExprSyntax {
        guard let argument = node.arguments.first, node.arguments.count == 1 else {
            throw DiagnosticsError(diagnostics: [SelectorDiagnostic.unsupportedReference.diagnose(at: Syntax(node))])
        }
        let name: String
        switch argument.label?.text {
        case nil:
            guard let reference = MethodReference(argument.expression) else {
                throw DiagnosticsError(diagnostics: [
                    SelectorDiagnostic.unsupportedReference.diagnose(at: Syntax(argument.expression))
                ])
            }
            name = reference.selectorName
        case "getter"?, "setter"?:
            guard let property = propertyName(argument.expression) else {
                throw DiagnosticsError(diagnostics: [
                    SelectorDiagnostic.unsupportedProperty.diagnose(at: Syntax(argument.expression))
                ])
            }
            name = argument.label?.text == "getter" ? SelectorNaming.getter(property) : SelectorNaming.setter(property)
        default:
            throw DiagnosticsError(diagnostics: [SelectorDiagnostic.unsupportedReference.diagnose(at: Syntax(node))])
        }
        return "Selector(\(literal: name))"
    }

    /// The property a getter or setter reference names: `title`, `self.title`, `\Type.title` or `\.title`.
    static func propertyName(_ expression: ExprSyntax) -> String? {
        if let keyPath = expression.as(KeyPathExprSyntax.self) {
            guard let last = keyPath.components.last?.component.as(KeyPathPropertyComponentSyntax.self),
                  last.declName.argumentNames == nil
            else { return nil }
            return last.declName.baseName.text
        }
        guard let reference = MethodReference(expression), reference.labels == nil else { return nil }
        return reference.baseName
    }
}

/// A reference to a method as `#selector` accepts it: `name`, `name(_:label:)`, `self.name`, `Type.name(_:)`,
/// `value.name`, or any of them in parentheses or coerced with `as` to pick an overload.
struct MethodReference {
    var baseName: String
    /// The argument labels as written, nil when the reference has none (a bare name).
    var labels: [String?]?

    init?(_ expression: ExprSyntax) {
        var expression = expression
        while true {
            if let tuple = expression.as(TupleExprSyntax.self), tuple.elements.count == 1,
               let only = tuple.elements.first, only.label == nil {
                expression = only.expression
            } else if let coercion = expression.as(AsExprSyntax.self), coercion.questionOrExclamationMark == nil {
                expression = coercion.expression
            } else {
                break
            }
        }
        let declName: DeclReferenceExprSyntax
        if let reference = expression.as(DeclReferenceExprSyntax.self) {
            declName = reference
        } else if let member = expression.as(MemberAccessExprSyntax.self) {
            declName = member.declName
        } else {
            return nil
        }
        guard case .identifier = declName.baseName.tokenKind else {
            // `init` is a keyword token, and the only keyword a selector can name.
            guard declName.baseName.tokenKind == .keyword(.`init`) else { return nil }
            baseName = "init"
            labels = declName.argumentNames.map { $0.arguments.map { $0.name.text } }
            return
        }
        baseName = declName.baseName.text
        labels = declName.argumentNames.map { $0.arguments.map { $0.name.text } }
    }

    /// The selector's name. A bare name gives just the base name (the dispatch tables `@SelectorTarget` writes
    /// also accept a method's base name when it's the only method with that base name).
    var selectorName: String {
        guard let labels else { return SelectorNaming.unescaped(baseName) }
        return SelectorNaming.method(base: baseName, labels: labels)
    }
}

enum SelectorDiagnostic: String, DiagnosticMessage {
    case unsupportedReference
    case unsupportedProperty
    case notAClass
    case performDeclared
    case invalidSelectorName

    var message: String {
        switch self {
        case .unsupportedReference:
            "#Selector needs a method reference, such as handleTap(_:), self.close or MyType.update(with:)"
        case .unsupportedProperty:
            "#Selector(getter:) and #Selector(setter:) need a property name, such as title, self.title or \\MyType.title"
        case .notAClass:
            "@SelectorTarget can only be attached to a class"
        case .performDeclared:
            "@SelectorTarget writes perform(_:with:) and responds(to:); remove this declaration or the macro"
        case .invalidSelectorName:
            "@SelectorName needs a string literal, such as @SelectorName(\"handleTap:\")"
        }
    }

    var diagnosticID: MessageID { MessageID(domain: "ObjectiveC", id: rawValue) }
    var severity: DiagnosticSeverity { .error }

    func diagnose(at node: Syntax) -> Diagnostic { Diagnostic(node: node, message: self) }
}

/// A warning for a method given a selector name (`@SelectorName` or `@objc(...)`) that `@SelectorTarget` can't
/// perform, so the gap shows when building rather than as "unrecognized" when the selector arrives.
struct SkippedMemberWarning: DiagnosticMessage {
    var name: String
    var reason: String

    var message: String {
        "@SelectorTarget can't perform \(name): \(reason); it won't answer to its selector"
    }

    var diagnosticID: MessageID { MessageID(domain: "ObjectiveC", id: "skippedMember") }
    var severity: DiagnosticSeverity { .warning }
}
