import Foundation
import Testing
import UIKitPlatform
@testable @_spi(AndroidKit) import EventKit

/// EventKit's values that need no calendar provider: recurrence rules and their `RRULE`s, alarms, participants and
/// the enums' raw values.
@Suite struct EventKitAdditionsTests {
    @Test func recurrenceRulesBecomeRRULEsAndBack() throws {
        let end = EKRecurrenceEnd(occurrenceCount: 10)
        let rule = EKRecurrenceRule(recurrenceWith: .weekly, interval: 2,
                                    daysOfTheWeek: [EKRecurrenceDayOfWeek(.monday), EKRecurrenceDayOfWeek(.friday)],
                                    daysOfTheMonth: [1], monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil,
                                    setPositions: nil, end: end)
        // Days of the month only apply to monthly rules.
        #expect(rule.daysOfTheMonth == nil)
        #expect(rule._rrule == "FREQ=WEEKLY;INTERVAL=2;COUNT=10;BYDAY=MO,FR")
        let parsed = try #require(EKRecurrenceRule._parse("RRULE:FREQ=MONTHLY;BYDAY=-1FR;UNTIL=20300101T000000Z;WKST=MO"))
        #expect(parsed.frequency == .monthly && parsed.interval == 1)
        #expect(parsed.daysOfTheWeek == [EKRecurrenceDayOfWeek(.friday, weekNumber: -1)])
        #expect(parsed.recurrenceEnd?.endDate == Date(timeIntervalSince1970: 1_893_456_000))
        #expect(parsed.firstDayOfTheWeek == 2)
        #expect(parsed._rrule == "FREQ=MONTHLY;UNTIL=20300101T000000Z;BYDAY=-1FR;WKST=MO")
        #expect(EKRecurrenceRule._parse("FREQ=HOURLY") == nil)
        let yearly = try #require(EKRecurrenceRule._parse("FREQ=YEARLY;BYMONTH=3,9;BYMONTHDAY=15"))
        #expect(yearly.monthsOfTheYear == [3, 9])
        #expect((yearly.copy() as? EKRecurrenceRule) == yearly)
        #expect(EKRecurrenceRule(recurrenceWith: .daily, interval: 0, end: nil).interval == 1)
    }

    @Test func alarmsKeepOneOfOffsetOrDate() {
        let start = Date(timeIntervalSince1970: 10_000)
        let alarm = EKAlarm(relativeOffset: -900)
        #expect(alarm._minutes(before: start) == 15)
        alarm.absoluteDate = start.addingTimeInterval(-3600)
        #expect(alarm.relativeOffset == 0)
        #expect(alarm._minutes(before: start) == 60)
        alarm.relativeOffset = -60
        #expect(alarm.absoluteDate == nil)
        // After the start: at the start.
        #expect(EKAlarm(relativeOffset: 300)._minutes(before: start) == 0)
        let copy = EKAlarm(absoluteDate: start).copy() as? EKAlarm
        #expect(copy?.absoluteDate == start)
    }

    @Test func itemsKeepAlarmsAndOneRule() {
        let event = EKEvent(eventStore: EKEventStore())
        #expect(event.alarms == nil && !event.hasAlarms && event.isNew && event.hasChanges)
        let alarm = EKAlarm(relativeOffset: -600)
        event.addAlarm(alarm)
        #expect(event.alarms?.count == 1 && event.alarms?.first !== alarm)
        event.removeAlarm(EKAlarm(relativeOffset: -600))
        #expect(!event.hasAlarms)
        event.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: nil))
        event.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: nil))
        #expect(event.recurrenceRules?.map(\.frequency) == [.weekly])
        event.removeRecurrenceRule(EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: nil))
        #expect(!event.hasRecurrenceRules)
        #expect(event.occurrenceDate == nil && !event.isDetached && event.status == .none && event.availability == .busy)
        event.startDate = Date(timeIntervalSince1970: 0)
        #expect(event.occurrenceDate == Date(timeIntervalSince1970: 0))
        let later = EKEvent(eventStore: EKEventStore())
        later.startDate = Date(timeIntervalSince1970: 60)
        #expect(event.compareStartDate(with: later) == .orderedAscending)
    }

    @Test func aStructuredLocationGivesTheLocationText() {
        let event = EKEvent(eventStore: EKEventStore())
        event.structuredLocation = EKStructuredLocation(title: "Town Hall")
        event.startDate = Date(timeIntervalSince1970: 0)
        event.endDate = Date(timeIntervalSince1970: 60)
        #expect(event._draft.location == "Town Hall")
        event.location = "Room 4"
        #expect(event._draft.location == "Room 4")
    }

    @Test func participantsMapTheProvidersAttendees() {
        let chair = EKParticipant(CalendarAttendee(name: "Ana", email: "ana@example.com", relationship: 2, type: 1, status: 1),
                                  isCurrentUser: true)
        #expect(chair.participantRole == .chair && chair.participantStatus == .accepted && chair.isCurrentUser)
        #expect(chair.url.absoluteString == "mailto:ana@example.com" && chair.name == "Ana")
        let room = EKParticipant(CalendarAttendee(name: "", email: "room@example.com", relationship: 1, type: 3, status: 3),
                                 isCurrentUser: false)
        #expect(room.participantType == .resource && room.participantStatus == .pending && room.name == nil)
        let optional = EKParticipant(CalendarAttendee(name: "Bo", email: "bo@example.com", type: 2, status: 4), isCurrentUser: false)
        #expect(optional.participantRole == .optional && optional.participantStatus == .tentative)
    }

    @Test func descriptionsSplitIntoNotesAndURL() {
        let (notes, url) = EKEvent._split("Bring slides\n\nhttps://example.com/meet")
        #expect(notes == "Bring slides" && url?.absoluteString == "https://example.com/meet")
        #expect(EKEvent._split("Just notes").0 == "Just notes")
        #expect(EKEvent._split("https://example.com").1?.host == "example.com")
    }

    @Test func errorsKeepTheirCodeAndReasonAsNSErrors() {
        let failure = EKError(.internalFailure, reason: "The provider said no") as NSError
        #expect(failure.domain == EKErrorDomain && failure.code == EKError.Code.internalFailure.rawValue)
        #expect(failure.localizedFailureReason == "The provider said no")
        #expect((EKError(.noCalendar) as NSError).code == 1)
        #expect((EKError(.eventStoreNotAuthorized) as NSError).code == 29)
    }

    @Test func rawValuesMatchTheSDKs() {
        #expect(EKError.Code.calendarIsImmutable.rawValue == 16)
        #expect(EKError.Code.reminderAlarmContainsEmailOrUrl.rawValue == 36)
        #expect(EKError.last == .last && EKError.Code.last.rawValue == 37)
        #expect(EKEventAvailability.notSupported.rawValue == -1)
        #expect(EKEventStatus.canceled.rawValue == 3)
        #expect(EKParticipantStatus.inProcess.rawValue == 7)
        #expect(EKSourceType.birthdays.rawValue == 5)
        #expect(EKCalendarType.birthday.rawValue == 4)
        #expect(EKReminderPriority.low.rawValue == 9)
        #expect(EKWeekday.saturday.rawValue == 7)
        #expect(EKEntityMask.reminder.rawValue == 2)
        #expect(EKCalendarEventAvailabilityMask.unavailable.rawValue == 8)
        #expect(EKAlarmType.email.rawValue == 3 && EKAlarmProximity.leave.rawValue == 2)
        #expect(EKParticipantScheduleStatus.recipientNotAllowed.rawValue == 8)
    }

    @Test func virtualConferenceDescriptorsKeepTheirValues() throws {
        let link = EKVirtualConferenceURLDescriptor(title: "Join", url: try #require(URL(string: "https://example.com/room")))
        let conference = EKVirtualConferenceDescriptor(title: "Standup", urlDescriptors: [link], conferenceDetails: "Code 123")
        #expect(conference.urlDescriptors.first?.url.host == "example.com" && conference.conferenceDetails == "Code 123")
        #expect(EKVirtualConferenceRoomTypeDescriptor(title: "Room", identifier: "r1").identifier == "r1")
    }
}
