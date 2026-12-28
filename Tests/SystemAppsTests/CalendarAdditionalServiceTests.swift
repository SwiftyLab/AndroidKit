import Foundation
import Testing
import UIKitPlatform
@_spi(AndroidKit) @testable import EventKit

@Suite struct CalendarAdditionalServiceTests {
    @Test func unfinishedDraftProvidesEditorDefaultsWithoutSavingThem() {
        let event = EKEvent(eventStore: EKEventStore())
        event.title = nil
        event.structuredLocation = EKStructuredLocation(title: "Study room")
        let draft = event._draft
        #expect(draft.title.isEmpty && draft.location == "Study room")
        #expect(draft.start.isFinite && draft.end.isFinite)
        #expect(event.startDate == nil && event.endDate == nil && event.title == nil)
        event.startDate = Date(timeIntervalSince1970: 2000)
        #expect(event._draft.start == 2000 && event._draft.end == 2000)
        #expect(event.endDate == nil && event.eventIdentifier == nil)
    }

    @Test func detachedMeetingRetainsOrganizerAndRestoresUnscheduledRepeat() async {
        await _SharedStateLock.run {
            let services = SystemAppServicesOverride.services
            let platform = Platforms.current
            SystemAppServicesOverride.services = nil
            Platforms.current = HeadlessPlatform()
            defer {
                Platforms.current = platform
                SystemAppServicesOverride.services = services
            }
            let meeting = CalendarEventRecord(
                identifier: "session", calendarIdentifier: "removed-room", title: "Reading group",
                start: 3600, end: 7200, timeZone: "Asia/Tokyo", organizer: "host@example.invalid",
                attendees: [CalendarAttendee(name: "Guest", email: "guest@example.invalid"),
                            CalendarAttendee(name: "Facilitator", email: "host@example.invalid")]
            )
            let event = EKEvent(record: meeting, store: EKEventStore(), calendar: nil, isOccurrence: false)
            #expect(event.organizer?.name == "Facilitator")
            #expect(event.organizer?.isCurrentUser == false)
            #expect(event.timeZone?.identifier == "Asia/Tokyo")
            event.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: nil))
            event.timeZone = nil
            #expect(event.hasChanges && event.hasRecurrenceRules)
            event.rollback()
            #expect(!event.hasChanges && !event.hasRecurrenceRules)
            #expect(event.timeZone?.identifier == "Asia/Tokyo")
            #expect(event.refresh())
            #expect(event.title == "Reading group" && event.calendar == nil)
        }
    }
}
