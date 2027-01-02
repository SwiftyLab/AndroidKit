import Foundation
import Testing
import UIKitFoundationShims

@Suite struct PredicateQuantifierTests {
    @Test func quantifiersAndSubqueriesHandleAbsentCollections() {
        let entry: [String: Any] = ["labels": ["ink", "water"], "author": ["name": "Jo"]]
        func evaluate(_ format: String, _ arguments: Any...) -> Bool {
            NSPredicate(format: format, argumentArray: arguments).evaluate(with: entry)
        }
        #expect(!evaluate("ANY absent == 'ink'"))
        #expect(evaluate("NONE absent == 'ink'"))
        #expect(evaluate("ALL absent == 'ink'"))
        #expect(evaluate("SUBQUERY(absent, $a, $a.count > 0).@count == 0"))
        #expect(evaluate("labels == 'water'"))
        #expect(evaluate("author.%K IN[c] 'JOSEPH'", "name"))
    }

    @Test func typedPredicateArgumentsPreserveValuesAcrossCollections() {
        let date = Date(timeIntervalSince1970: 123)
        let key = UUID()
        let data = Data([2, 4, 6])
        let entry: [String: Any] = ["posted": date, "id": key, "raw": data, "count": 32, "ratio": 0.5]
        for (name, value) in entry {
            let predicate = NSPredicate(format: "%K == %@", argumentArray: [name, value])
            #expect(predicate.evaluate(with: entry))
        }
        #expect(NSPredicate(format: "count == 0X20").evaluate(with: entry))
        #expect(NSPredicate(format: "ratio == 5e-1").evaluate(with: entry))
        #expect(NSPredicate(format: "count == 3.2E+1").evaluate(with: entry))
        #expect(!NSPredicate(format: "posted == %@", argumentArray: [key]).evaluate(with: entry))
    }
}
