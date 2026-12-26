import Foundation
import Testing
import UIKitFoundationShims

@Suite struct NSPredicateFormatTests {
    let person: [String: Any] = [
        "name": "Zoë Smith", "age": 34, "score": 7.5, "tags": ["swift", "kotlin"], "manager": ["name": "Lee", "age": 50],
        "reports": [["name": "A", "age": 20], ["name": "B", "age": 41]],
    ]

    func matches(_ format: String, _ args: Any...) -> Bool {
        NSPredicate(format: format, argumentArray: args).evaluate(with: person)
    }

    @Test func comparesNumbersAndStrings() {
        #expect(matches("age == 34"))
        #expect(matches("age > %d AND age < %@", 30, 40))
        #expect(matches("score >= 7.5 && score <= 8"))
        #expect(!matches("age != 34"))
        #expect(matches("name == %@", "Zoë Smith"))
        #expect(matches("name ==[cd] 'zoe smith'"))
        #expect(matches("name BEGINSWITH 'Zo' OR name ENDSWITH 'x'"))
        #expect(matches("name CONTAINS[c] 'SMITH'"))
        #expect(matches("name LIKE 'Z*h'"))
        #expect(matches("name MATCHES '.*Smi.*'"))
        #expect(matches("NOT (name == 'Bob')"))
        #expect(matches("age BETWEEN {30, 40}"))
        #expect(matches("age IN %@", [1, 34]))
        #expect(matches("TRUEPREDICATE") && !matches("FALSEPREDICATE"))
        #expect(matches("missing == nil"))
    }

    @Test func followsKeyPathsAndCollections() {
        #expect(matches("manager.name == 'Lee'"))
        #expect(matches("%K.age > 40", "manager"))
        #expect(matches("tags CONTAINS 'swift'"))
        #expect(matches("ANY reports.age > 40"))
        #expect(!matches("ALL reports.age > 40"))
        #expect(matches("NONE reports.name == 'C'"))
        #expect(matches("reports.@count == 2"))
        #expect(matches("reports.@sum.age == 61"))
        #expect(matches("SUBQUERY(reports, $r, $r.age > 30).@count == 1"))
        #expect(NSPredicate(format: "age > $limit").evaluate(with: person, substitutionVariables: ["limit": 18]))
    }

    @Test func sortDescriptorsReadKeys() {
        let items: [NSDictionary] = [["n": "b", "v": 2], ["n": "A", "v": 3], ["n": "c", "v": 1]]
        let byValue = NSSortDescriptor(key: "v", ascending: true)
        #expect((items as NSArray).sortedArray(using: [byValue]).compactMap { ($0 as? NSDictionary)?["v"] as? Int } == [1, 2, 3])
        let byName = NSSortDescriptor(key: "n", ascending: true, selector: Selector("caseInsensitiveCompare:"))
        #expect((items as NSArray).sortedArray(using: [byName]).compactMap { ($0 as? NSDictionary)?["n"] as? String } == ["A", "b", "c"])
    }
}
