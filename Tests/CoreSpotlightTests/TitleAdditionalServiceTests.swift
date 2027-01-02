@testable import CoreSpotlight
import Testing

@Suite struct TitleAdditionalServiceTests {
    @Test func orderedTextBoundsFoldCaseAndAccentsBeforeComparison() throws {
        let query = try #require(SpotlightQuery.parse(#"title >= "cafe"cd && title < "d"cd"#))
        let metadata = CSSearchableItemAttributeSet(contentType: .content)
        let item = CSSearchableItem(uniqueIdentifier: "cafe", domainIdentifier: nil, attributeSet: metadata)
        for (title, expected) in [("Bistro", false), ("Café", true), ("Courtyard", true), ("D", false)] {
            item.attributeSet.title = title
            #expect(query.matches(item) == expected)
        }
    }
}
