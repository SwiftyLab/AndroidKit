@testable import EventKit
import Foundation
import Testing

@Suite struct EventDateRangeQueryTests {
    @Test func anEventMustOverlapAndMatchTheRequestedCalendar() throws {
        let store = EKEventStore()
        let event = EKEvent(eventStore: store)
        let start = Date(timeIntervalSince1970: 1000)
        let end = start.addingTimeInterval(60)
        let filter = try #require(store.predicateForEvents(withStart: start, end: end, calendars: nil) as? EKEventPredicate)
        #expect(!filter.evaluate(with: event))
        event.startDate = start.addingTimeInterval(-30)
        event.endDate = start
        #expect(!filter.evaluate(with: event))
        event.endDate = end
        #expect(filter.evaluate(with: event))
        #expect(filter.predicateFormat.contains("endDate"))
        let restricted = EKEventPredicate(start: start, end: end, calendarIdentifiers: ["other"])
        #expect(!restricted.evaluate(with: event))
        #expect(restricted.predicateFormat.contains("other"))
        #expect(EKEventPredicate(coder: NSKeyedArchiver(requiringSecureCoding: true)) == nil)
    }
}
