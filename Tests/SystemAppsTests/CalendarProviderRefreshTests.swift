import Contacts
import EventKit
import Foundation
import Testing
import UIKitPlatform

/// Read-only calendar snapshots whose series has one occurrence in the requested interval.
private final class SeriesProvider: SystemAppServices, CalendarEventQuerying {
    let canComposeMail = false
    let canComposeTextMessage = false
    var title = "Studio"
    var series = CalendarEventRecord(identifier: "daily", calendarIdentifier: "room", title: "Rehearsal",
                                     start: 1000, end: 1600, recurrenceRule: "FREQ=DAILY",
                                     organizer: "host@example.invalid")
    func composeMail(_ draft: MailDraft, completion: @escaping () -> Void) -> Bool { false }
    func composeTextMessage(_ draft: TextMessageDraft, completion: @escaping () -> Void) -> Bool { false }
    func pickContact(completion: @escaping (PickedContact?) -> Void) -> Bool { false }
    func requestPermissions(_ permissions: [String], completion: @escaping (Bool) -> Void) -> Bool { false }
    func permissionState(_ permissions: [String]) -> RuntimePermissionState { .notDetermined }
    func calendars() -> [CalendarInfo] {
        [CalendarInfo(identifier: "room", title: title, accountName: "studio"),
         CalendarInfo(identifier: "room", title: "Duplicate", accountName: "studio")]
    }
    func events(from start: Double, to end: Double, calendarIdentifiers: [String]?) -> [CalendarEventRecord] {
        var occurrence = series
        occurrence.start += 86400
        occurrence.end += 86400
        guard occurrence.start < end, occurrence.end > start,
              calendarIdentifiers?.contains(occurrence.calendarIdentifier) != false else { return [] }
        return [occurrence]
    }
    func event(identifier: String) -> CalendarEventRecord? { identifier == series.identifier ? series : nil }
    func events(externalIdentifier: String) -> [CalendarEventRecord] { [] }
    func editEvent(_ event: CalendarEventDraft, completion: @escaping (CalendarEditOutcome) -> Void) -> Bool { false }
    func insertEvent(_ event: CalendarEventDraft) -> Result<String, CalendarProviderError> { .failure(.notAuthorized) }
    func updateEvent(identifier: String, _ event: CalendarEventDraft) -> Result<Void, CalendarProviderError> { .failure(.notAuthorized) }
    func removeEvent(identifier: String) -> Result<Void, CalendarProviderError> { .failure(.notAuthorized) }
    func setExtras(identifier: String, _ extras: CalendarEventExtras) -> Result<Void, CalendarProviderError> { .failure(.notAuthorized) }
    func saveOccurrence(identifier: String, originalStart: Double, _ event: CalendarEventDraft) -> Result<String, CalendarProviderError> {
        .failure(.notAuthorized)
    }
    func removeOccurrence(identifier: String, originalStart: Double) -> Result<Void, CalendarProviderError> { .failure(.notAuthorized) }
    func addCalendar(title: String, color: UInt32) -> Result<String, CalendarProviderError> { .failure(.notAuthorized) }
    func updateCalendar(identifier: String, title: String, color: UInt32) -> Result<Void, CalendarProviderError> {
        .failure(.notAuthorized)
    }
    func removeCalendar(identifier: String) -> Result<Void, CalendarProviderError> { .failure(.notAuthorized) }
}

@Suite struct CalendarProviderRefreshTests {
    @Test func refreshingSeriesKeepsOccurrenceStartAndTakesNewDuration() async throws {
        try await _SharedStateLock.run {
            let previous = SystemAppServicesOverride.services
            let provider = SeriesProvider()
            SystemAppServicesOverride.services = provider
            defer { SystemAppServicesOverride.services = previous }

            let all = EKEventStore()
            let calendar = try #require(all.defaultCalendarForNewEvents)
            let source = try #require(calendar.source)
            let store = EKEventStore(sources: [source])
            let predicate = store.predicateForEvents(withStart: Date(timeIntervalSince1970: 86400),
                                                     end: Date(timeIntervalSince1970: 172800), calendars: nil)
            let event = try #require(store.events(matching: predicate).first)
            #expect(event.calendar?.title == "Studio" && event.hasRecurrenceRules)
            #expect(event.organizer != nil && !event.hasNotes)
            event.calendar = nil
            event.rollback()
            #expect(event.calendar?.calendarIdentifier == "room")
            provider.title = "Studio West"
            provider.series.title = "Dress rehearsal"
            provider.series.end = 1900
            #expect(calendar.refresh())
            #expect(calendar.title == "Studio West")
            #expect(event.refresh())
            #expect(event.title == "Dress rehearsal" && !event.hasChanges)
            #expect(event.startDate == Date(timeIntervalSince1970: 87400))
            #expect(event.endDate == Date(timeIntervalSince1970: 88300))
        }
    }

    @available(*, deprecated)
    @Test func missingPermissionLauncherAndUnsupportedRemindersDeliverDenials() async {
        await _SharedStateLock.run {
            let previous = SystemAppServicesOverride.services
            SystemAppServicesOverride.services = SeriesProvider()
            defer { SystemAppServicesOverride.services = previous }
            let contact: Bool = await withCheckedContinuation { reply in
                CNContactStore().requestAccess(for: .contacts) { granted, error in
                    reply.resume(returning: !granted && (error as? CNError)?.code == .authorizationDenied)
                }
            }
            let reminder: Bool = await withCheckedContinuation { reply in
                EKEventStore().requestAccess(to: .reminder) { granted, error in
                    reply.resume(returning: !granted && (error as? EKError)?.code == .eventStoreNotAuthorized)
                }
            }
            #expect(contact && reminder)
        }
    }
}
