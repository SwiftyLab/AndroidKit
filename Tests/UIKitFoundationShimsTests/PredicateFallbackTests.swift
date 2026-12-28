import Foundation
import Testing
@testable import UIKitFoundationShims

@Suite struct PredicateFallbackTests {
    @Test func missingKeyArgumentsSelectEmptyKeysAtEachDepth() throws {
        let missing = Optional<String>.none as Any
        let row: [AnyHashable: Any] = [1: "metadata", "": 8, "group": ["": 9]]
        var parser = _PredicateParser("%K == 8 AND group.%K == 9", arguments: [missing, missing])
        let predicate = try parser.parse()
        #expect(predicate.evaluate(row, [:]))
        #expect(!predicate.evaluate(["": 8, "group": ["other": 9]], [:]))
    }

    @Test(arguments: ["1e", "3.4.5", "9E+"])
    func incompleteNumericTokensUseZero(_ token: String) throws {
        var parser = _PredicateParser("amount == \(token)", arguments: [])
        let node = try parser.parse()
        #expect(node.evaluate(["amount": 0], [:]))
        #expect(!node.evaluate(["amount": 1], [:]))
    }

    @Test func reflectionSkipsAnonymousChildren() {
        struct Record: CustomReflectable {
            var customMirror: Mirror {
                Mirror(self, children: [(label: nil, value: "hidden" as Any), (label: "name", value: "visible" as Any)])
            }
        }
        #expect(NSPredicate(format: "name == 'visible'").evaluate(with: Record()))
    }

    @Test func tripleDelimitersCanNestBetweenPunctuation() throws {
        let rich = try AttributedString(markdown: "a***!***b")
        #expect(String(rich.characters) == "a***!***b")
        let nested = try AttributedString(markdown: "a***b***c")
        #expect(String(nested.characters) == "abc")
        #expect(nested.runs.contains { $0.inlinePresentationIntent == [.stronglyEmphasized, .emphasized] })
    }
}
