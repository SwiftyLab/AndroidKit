// `#if canImport(ObjectiveC)` rewritten as `#if _runtime(_ObjC)`, before the rest of the migration reads the file.
import SwiftParser
import SwiftSyntax

/// With AndroidKit's `ObjectiveC` module, `canImport(ObjectiveC)` is true on Android too, so it no longer tells
/// whether the Objective-C runtime is there; `_runtime(_ObjC)` does. Each `canImport(ObjectiveC)` in an `#if` or
/// `#elseif` condition is rewritten as `_runtime(_ObjC)`, except where the clause only imports `ObjectiveC`
/// (`#if canImport(ObjectiveC) import ObjectiveC #endif`): there the import is wanted on Android as well.
enum RuntimeConditions {
    /// The text with the conditions rewritten, and how many were.
    static func rewrite(_ text: String) -> (text: String, count: Int) {
        guard text.contains("canImport(ObjectiveC") else { return (text, 0) }
        let tree = Parser.parse(source: text)
        let rewriter = ConditionRewriter(viewMode: .sourceAccurate)
        let rewritten = rewriter.rewrite(tree)
        return rewriter.count == 0 ? (text, 0) : (rewritten.description, rewriter.count)
    }

    /// Whether the clause holds nothing but imports of `ObjectiveC` (and its submodules).
    static func onlyImportsObjectiveC(_ clause: IfConfigClauseSyntax) -> Bool {
        guard case .statements(let statements)? = clause.elements, !statements.isEmpty else { return false }
        return statements.allSatisfy { item in
            item.item.as(ImportDeclSyntax.self)?.path.first?.name.text == "ObjectiveC"
        }
    }

    /// Whether the expression is `canImport(ObjectiveC)` (with no version).
    static func isCanImportObjectiveC(_ node: FunctionCallExprSyntax) -> Bool {
        node.calledExpression.trimmedDescription == "canImport" && node.arguments.count == 1
            && node.arguments.first?.label == nil
            && node.arguments.first?.expression.trimmedDescription == "ObjectiveC"
    }
}

private final class ConditionRewriter: SyntaxRewriter {
    var count = 0

    override func visit(_ node: IfConfigClauseSyntax) -> IfConfigClauseSyntax {
        // Nested `#if`s in the clause's body are visited too.
        var node = super.visit(node)
        guard let condition = node.condition else { return node }
        if condition.as(FunctionCallExprSyntax.self).map(RuntimeConditions.isCanImportObjectiveC) == true,
           RuntimeConditions.onlyImportsObjectiveC(node) {
            return node
        }
        let calls = CallRewriter(viewMode: .sourceAccurate)
        let rewritten = calls.rewrite(condition)
        guard calls.count > 0, let expression = rewritten.as(ExprSyntax.self) else { return node }
        count += calls.count
        node.condition = expression
        return node
    }
}

private final class CallRewriter: SyntaxRewriter {
    var count = 0

    override func visit(_ node: FunctionCallExprSyntax) -> ExprSyntax {
        guard RuntimeConditions.isCanImportObjectiveC(node) else { return super.visit(node) }
        count += 1
        // The same call with the other names, so its trivia stays.
        var call = node
        call.calledExpression = ExprSyntax(DeclReferenceExprSyntax(
            baseName: .identifier("_runtime", leadingTrivia: node.calledExpression.leadingTrivia)
        ))
        var argument = node.arguments.first!
        argument.expression = ExprSyntax(DeclReferenceExprSyntax(
            baseName: .identifier("_ObjC", leadingTrivia: argument.expression.leadingTrivia,
                                  trailingTrivia: argument.expression.trailingTrivia)
        ))
        call.arguments = LabeledExprListSyntax([argument])
        return ExprSyntax(call)
    }
}
