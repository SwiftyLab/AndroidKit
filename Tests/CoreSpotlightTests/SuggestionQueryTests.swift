@testable import CoreSpotlight
import Foundation
import Testing

@Suite struct SuggestionQueryTests {

    @Test func wildcardIncludesAuthorsAndCustomTextWhileInequalityRequiresAValue() throws {
        let data = CSSearchableItemAttributeSet(contentType: .content)
        data.authors = [CSPerson(displayName: "Jules", handles: ["team@example.org"], handleIdentifier: "email")]
        data.keywords = ["stone", "clay"]
        let key = try #require(CSCustomAttributeKey(keyName: "finish"))
        data.setValue("matte" as NSString, forCustomKey: key)
        let item = CSSearchableItem(uniqueIdentifier: "one", domainIdentifier: nil, attributeSet: data)
        let values = SpotlightQuery.values(of: "*", in: item).compactMap { $0 as? String }
        #expect(["Jules", "team@example.org", "matte", "stone", "clay"].allSatisfy(values.contains))
        for (attribute, text, expected) in [("keywords", "clay", false), ("keywords", "oak", true), ("domainIdentifier", "none", false)] {
            let query = try #require(SpotlightQuery.parse("\(attribute) != \"\(text)\""))
            #expect(query.matches(item) == expected)
        }
    }
}
