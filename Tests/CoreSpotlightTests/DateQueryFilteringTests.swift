@testable import CoreSpotlight
import Foundation
import Testing

@Suite struct DateQueryFilteringTests {
    @Test func calendarBoundariesAndAbsoluteDatesFilterResults() throws {
        let attributes = CSSearchableItemAttributeSet(contentType: .content)
        attributes.startDate = Date(timeIntervalSince1970: 0)
        let hit = SearchableItem(item: CSSearchableItem(uniqueIdentifier: "old", domainIdentifier: "archive",
                                                       attributeSet: attributes))
        #expect(hit.item.uniqueIdentifier == "old")
        for date in ["today(-2)", "yesterday", "this_week", "this_month(2)", "this_year", "iso(2000-01-01)"] {
            let before = try #require(SpotlightQuery.parse("startDate < $time.\(date)"))
            let after = try #require(SpotlightQuery.parse("startDate >= $time.\(date)"))
            #expect(before.matches(hit.item) && !after.matches(hit.item))
        }
        for date in ["iso", "iso(invalid)", "unknown"] {
            #expect(SpotlightQuery.parse("startDate < $time.\(date)") == nil)
        }
    }
}
