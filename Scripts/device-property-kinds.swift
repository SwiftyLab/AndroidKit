// Symbol graphs don't distinguish a stored variable from a computed one. Match variable
// names by their UTF-8 location, including individual bindings in comma-separated lists.
import Foundation
import SwiftParser
import SwiftSyntax

final class Properties: SyntaxVisitor {
    let locations: SourceLocationConverter
    let path: String

    init(_ path: String, _ file: SourceFileSyntax) {
        self.path = path
        locations = SourceLocationConverter(fileName: path, tree: file)
        super.init(viewMode: .sourceAccurate)
    }

    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        for binding in node.bindings {
            guard let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier else { continue }
            let pos = locations.location(for: name.positionAfterSkippingLeadingTrivia)
            let kind: String
            if let block = binding.accessorBlock {
                switch block.accessors {
                case .accessors(let accessors) where accessors.contains(where: {
                    ["didSet", "willSet"].contains($0.accessorSpecifier.text)
                }):
                    kind = "observed"
                default:
                    kind = "computed"
                }
            } else if binding.initializer?.value.is(ClosureExprSyntax.self) == true {
                kind = "callback"
            } else if binding.initializer?.value.as(FunctionCallExprSyntax.self)?.calledExpression.is(ClosureExprSyntax.self) == true {
                kind = "immediate"
            } else if node.bindingSpecifier.text == "let" {
                kind = "constant"
            } else {
                kind = "stored"
            }
            print("\(path):\(pos.line):\(pos.column - 1)\t\(kind)")
        }
        return .skipChildren
    }

    override func visit(_ node: CodeBlockSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
}

while let path = readLine() {
    let file = Parser.parse(source: try String(contentsOfFile: path, encoding: .utf8))
    Properties(path, file).walk(file)
}
