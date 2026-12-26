import Testing
import Foundation
import UIKitPlatform
@testable @_spi(AndroidKit) import EventKit

/// A calendar provider in memory, with queries: events are records, occurrences are what `occurrences` says.
@MainActor final class FakeCalendarProvider: @preconcurrency SystemAppServices, @preconcurrency CalendarEventQuerying {
    var canComposeMail = false
    var canComposeTextMessage = false
    var calendarList: [CalendarInfo] = []
    var records: [String: CalendarEventRecord] = [:]
    var extras: [String: CalendarEventExtras] = [:]
    var updates: [(String, CalendarEventDraft)] = []
    var exceptions: [(String, Double, CalendarEventDraft)] = []
    var cancelled: [(String, Double)] = []
    var removed: [String] = []
    /// Extra occurrences a query returns, beyond the records that overlap it.
    var occurrences: [CalendarEventRecord] = []
    private var next = 100

    func composeMail(_ draft: MailDraft, completion: @escaping () -> Void) -> Bool { false }
    func composeTextMessage(_ draft: TextMessageDraft, completion: @escaping () -> Void) -> Bool { false }
    func permissionState(_ permissions: [String]) -> RuntimePermissionState { .granted }
    func requestPermissions(_ permissions: [String], completion: @escaping (Bool) -> Void) -> Bool {
        DispatchQueue.main.async { completion(true) }
        return true
    }
    func pickContact(completion: @escaping (PickedContact?) -> Void) -> Bool { false }
    func editEvent(_ event: CalendarEventDraft, completion: @escaping (CalendarEditOutcome) -> Void) -> Bool { false }

    func calendars() -> [CalendarInfo] { calendarList }

    private func newIdentifier() -> String {
        next += 1
        return String(next)
    }

    private func record(_ id: String, _ draft: CalendarEventDraft) -> CalendarEventRecord {
        CalendarEventRecord(identifier: id, calendarIdentifier: draft.calendarIdentifier ?? calendarList.first?.identifier ?? "",
                            title: draft.title, start: draft.start, end: draft.end, isAllDay: draft.isAllDay,
                            timeZone: draft.timeZone, location: draft.location,
                            notes: [draft.notes, draft.url].compactMap { $0 }.joined(separator: "\n\n"))
    }

    func insertEvent(_ event: CalendarEventDraft) -> Result<String, CalendarProviderError> {
        let id = newIdentifier()
        records[id] = record(id, event)
        return .success(id)
    }

    func updateEvent(identifier: String, _ event: CalendarEventDraft) -> Result<Void, CalendarProviderError> {
        guard let old = records[identifier] else { return .failure(.noSuchEvent) }
        updates.append((identifier, event))
        var new = record(identifier, event)
        new.recurrenceRule = old.recurrenceRule
        new.alarmMinutes = old.alarmMinutes
        records[identifier] = new
        return .success(())
    }

    func removeEvent(identifier: String) -> Result<Void, CalendarProviderError> {
        guard records.removeValue(forKey: identifier) != nil else { return .failure(.noSuchEvent) }
        removed.append(identifier)
        return .success(())
    }

    func events(from start: Double, to end: Double, calendarIdentifiers: [String]?) -> [CalendarEventRecord] {
        (records.values.filter { $0.recurrenceRule == nil } + occurrences)
            .filter { $0.start < end && $0.end > start }
            .filter { calendarIdentifiers?.contains($0.calendarIdentifier) ?? true }
    }

    func event(identifier: String) -> CalendarEventRecord? { records[identifier] }

    func events(externalIdentifier: String) -> [CalendarEventRecord] {
        records.values.filter { $0.externalIdentifier == externalIdentifier }
    }

    func setExtras(identifier: String, _ extras: CalendarEventExtras) -> Result<Void, CalendarProviderError> {
        guard records[identifier] != nil else { return .failure(.noSuchEvent) }
        self.extras[identifier] = extras
        records[identifier]?.recurrenceRule = extras.recurrenceRule
        records[identifier]?.availability = extras.availability
        records[identifier]?.alarmMinutes = extras.alarmMinutes
        return .success(())
    }

    func saveOccurrence(identifier: String, originalStart: Double, _ event: CalendarEventDraft) -> Result<String, CalendarProviderError> {
        exceptions.append((identifier, originalStart, event))
        let id = newIdentifier()
        var exception = record(id, event)
        exception.originalIdentifier = identifier
        records[id] = exception
        return .success(id)
    }

    func removeOccurrence(identifier: String, originalStart: Double) -> Result<Void, CalendarProviderError> {
        cancelled.append((identifier, originalStart))
        return .success(())
    }

    func addCalendar(title: String, color: UInt32) -> Result<String, CalendarProviderError> {
        let id = newIdentifier()
        calendarList.append(CalendarInfo(identifier: id, title: title, accountName: "app", color: color, accountType: "LOCAL", ownerAccount: "app"))
        return .success(id)
    }

    func updateCalendar(identifier: String, title: String, color: UInt32) -> Result<Void, CalendarProviderError> {
        guard let index = calendarList.firstIndex(where: { $0.identifier == identifier }) else { return .failure(.noCalendar) }
        calendarList[index].title = title
        calendarList[index].color = color
        return .success(())
    }

    func removeCalendar(identifier: String) -> Result<Void, CalendarProviderError> {
        guard calendarList.contains(where: { $0.identifier == identifier }) else { return .failure(.noCalendar) }
        calendarList.removeAll { $0.identifier == identifier }
        return .success(())
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct EventKitStoreTests {
    private func withProvider<T>(_ body: (FakeCalendarProvider) throws -> T) rethrows -> T {
        let fake = FakeCalendarProvider()
        fake.calendarList = [
            CalendarInfo(identifier: "1", title: "Work", accountName: "me@example.com", allowsModifications: true, isPrimary: true,
                         accountType: "com.google", ownerAccount: "me@example.com"),
            CalendarInfo(identifier: "2", title: "Holidays", accountName: "me@example.com", allowsModifications: false,
                         accountType: "com.google", ownerAccount: "en.usa#holiday@group.v.calendar.google.com"),
        ]
        SystemAppServicesOverride.services = fake
        defer { SystemAppServicesOverride.services = nil }
        return try body(fake)
    }

    @Test func savesAlarmsRecurrenceAndAvailability() throws {
        try withProvider { fake in
            let store = EKEventStore()
            let event = EKEvent(eventStore: store)
            event.title = "Standup"
            event.startDate = Date(timeIntervalSince1970: 36_000)
            event.endDate = Date(timeIntervalSince1970: 36_900)
            event.addAlarm(EKAlarm(relativeOffset: -600))
            event.addAlarm(EKAlarm(absoluteDate: Date(timeIntervalSince1970: 36_000 - 3_600)))
            event.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: EKRecurrenceEnd(occurrenceCount: 5)))
            event.availability = .free
            try store.save(event, span: .futureEvents)
            let id = try #require(event.eventIdentifier)
            #expect(fake.extras[id] == CalendarEventExtras(recurrenceRule: "FREQ=DAILY;COUNT=5", availability: 1, alarmMinutes: [10, 60]))
            #expect(!event.hasChanges && !event.isNew)
            event.title = "Changed"
            #expect(event.hasChanges)
            event.rollback()
            #expect(event.title == "Standup" && !event.hasChanges)

            // Read back, it has what was saved.
            let read = try #require(store.event(withIdentifier: id))
            #expect(read.title == "Standup" && read.calendar.calendarIdentifier == "1")
            #expect(read.alarms?.map(\.relativeOffset) == [-600, -3_600])
            #expect(read.recurrenceRules?.first?.recurrenceEnd?.occurrenceCount == 5)
            #expect(read.availability == .free && !read.hasChanges)
            #expect((store.calendarItem(withIdentifier: id) as? EKEvent)?.eventIdentifier == id)
            #expect(store.event(withIdentifier: "nope") == nil)
        }
    }

    @Test func queriesReturnTheOccurrencesInRangeAndCalendars() throws {
        try withProvider { fake in
            let store = EKEventStore()
            fake.records["7"] = CalendarEventRecord(identifier: "7", calendarIdentifier: "1", title: "Lunch", start: 1_000, end: 2_000,
                                                    notes: "Order ahead\n\nhttps://example.com/menu", availability: 2, status: 1,
                                                    organizer: "boss@example.com",
                                                    attendees: [CalendarAttendee(name: "Boss", email: "boss@example.com", relationship: 2),
                                                                CalendarAttendee(name: "Me", email: "me@example.com", status: 1)],
                                                    externalIdentifier: "uid-7")
            fake.records["8"] = CalendarEventRecord(identifier: "8", calendarIdentifier: "2", title: "Holiday", start: 5_000, end: 90_000,
                                                    isAllDay: true)
            let all = store.events(matching: store.predicateForEvents(withStart: Date(timeIntervalSince1970: 0),
                                                                      end: Date(timeIntervalSince1970: 10_000), calendars: nil))
            #expect(all.map(\.title) == ["Lunch", "Holiday"])
            let lunch = all[0]
            #expect(lunch.notes == "Order ahead" && lunch.url?.absoluteString == "https://example.com/menu")
            #expect(lunch.availability == .tentative && lunch.status == .confirmed)
            #expect(lunch.organizer?.name == "Boss" && lunch.organizer?.participantRole == .chair)
            #expect(lunch.attendees?.map(\.name) == ["Me"] && lunch.attendees?.first?.isCurrentUser == true)
            #expect(lunch.calendarItemExternalIdentifier == "uid-7")
            #expect(store.calendarItems(withExternalIdentifier: "uid-7").count == 1)
            let work = store.calendar(withIdentifier: "1")!
            let onlyWork = store.events(matching: store.predicateForEvents(withStart: Date(timeIntervalSince1970: 0),
                                                                           end: Date(timeIntervalSince1970: 10_000), calendars: [work]))
            #expect(onlyWork.map(\.eventIdentifier) == ["7"])
            var seen: [String] = []
            store.enumerateEvents(matching: store.predicateForEvents(withStart: Date(timeIntervalSince1970: 0),
                                                                     end: Date(timeIntervalSince1970: 10_000), calendars: nil)) { event, stop in
                seen.append(event.title)
                stop.pointee = true
            }
            #expect(seen == ["Lunch"])
            #expect(store.events(matching: NSPredicate(value: true)).isEmpty)
            let predicate = store.predicateForEvents(withStart: Date(timeIntervalSince1970: 0), end: Date(timeIntervalSince1970: 1_500), calendars: nil)
            #expect(predicate.evaluate(with: lunch))
        }
    }

    @Test func oneOccurrenceOfASeriesChangesOrGoesAlone() throws {
        try withProvider { fake in
            let store = EKEventStore()
            fake.records["9"] = CalendarEventRecord(identifier: "9", calendarIdentifier: "1", title: "Gym", start: 0, end: 3_600,
                                                    recurrenceRule: "FREQ=DAILY")
            fake.occurrences = [CalendarEventRecord(identifier: "9", calendarIdentifier: "1", title: "Gym", start: 86_400, end: 90_000,
                                                    recurrenceRule: "FREQ=DAILY")]
            let found = store.events(matching: store.predicateForEvents(withStart: Date(timeIntervalSince1970: 80_000),
                                                                        end: Date(timeIntervalSince1970: 100_000), calendars: nil))
            let second = try #require(found.first)
            #expect(second.occurrenceDate == Date(timeIntervalSince1970: 86_400) && second.hasRecurrenceRules)

            // This occurrence only: an exception to the series.
            second.startDate = Date(timeIntervalSince1970: 88_200)
            second.endDate = Date(timeIntervalSince1970: 91_800)
            try store.save(second, span: .thisEvent)
            #expect(fake.exceptions.count == 1 && fake.exceptions[0].0 == "9" && fake.exceptions[0].1 == 86_400)
            #expect(second.isDetached && second.eventIdentifier != "9")
            #expect(fake.extras[second.eventIdentifier!]?.recurrenceRule == nil)

            // The whole series, from another occurrence: moved by as much.
            let again = try #require(store.events(matching: store.predicateForEvents(withStart: Date(timeIntervalSince1970: 86_000),
                                                                                     end: Date(timeIntervalSince1970: 87_000), calendars: nil))
                .first { $0.eventIdentifier == "9" })
            again.startDate = Date(timeIntervalSince1970: 86_400 + 600)
            again.endDate = Date(timeIntervalSince1970: 90_000 + 600)
            try store.save(again, span: .futureEvents)
            #expect(fake.updates.last?.0 == "9" && fake.updates.last?.1.start == 600 && fake.updates.last?.1.end == 4_200)

            // Removing one occurrence cancels it; removing the series deletes it.
            let third = try #require(store.events(matching: store.predicateForEvents(withStart: Date(timeIntervalSince1970: 86_000),
                                                                                     end: Date(timeIntervalSince1970: 87_000), calendars: nil))
                .first { $0.eventIdentifier == "9" })
            try store.remove(third, span: .thisEvent)
            #expect(fake.cancelled.map(\.0) == ["9"] && fake.removed.isEmpty)
            let series = try #require(store.event(withIdentifier: "9"))
            try store.remove(series, span: .futureEvents)
            #expect(fake.removed == ["9"])
            #expect(second.refresh())
        }
    }

    @Test func refreshReadsAgainAndSaysWhenGone() throws {
        try withProvider { fake in
            let store = EKEventStore()
            fake.records["5"] = CalendarEventRecord(identifier: "5", calendarIdentifier: "1", title: "Old", start: 0, end: 60)
            let event = try #require(store.event(withIdentifier: "5"))
            fake.records["5"]?.title = "New"
            event.title = "Mine"
            #expect(event.refresh() && event.title == "New")
            fake.records["5"] = nil
            #expect(!event.refresh())
        }
    }

    @Test func proximityAlarmsAreRefused() throws {
        try withProvider { _ in
            let store = EKEventStore()
            let event = EKEvent(eventStore: store)
            event.startDate = Date(timeIntervalSince1970: 0)
            event.endDate = Date(timeIntervalSince1970: 60)
            let alarm = EKAlarm(relativeOffset: 0)
            alarm.proximity = .enter
            event.addAlarm(alarm)
            #expect(throws: EKError(.alarmProximityNotSupported)) { try store.save(event, span: .thisEvent) }
        }
    }

    @Test func calendarsHaveSourcesTypesAndLocalOnesCanBeAdded() throws {
        try withProvider { fake in
            let store = EKEventStore()
            let work = try #require(store.calendar(withIdentifier: "1"))
            let holidays = try #require(store.calendar(withIdentifier: "2"))
            #expect(work.type == .calDAV && !work.isSubscribed && work.isImmutable)
            #expect(holidays.type == .subscription && holidays.isSubscribed)
            #expect(work.source.sourceType == .calDAV && work.source.title == "me@example.com")
            #expect(work.allowedEntityTypes == .event && work.supportedEventAvailabilities == [.busy, .free, .tentative])
            #expect(store.sources.map(\.sourceType).contains(.local))
            #expect(store.source(withIdentifier: work.source.sourceIdentifier)?.calendars(for: .event).count == 2)
            #expect(throws: EKError(.calendarIsImmutable)) { try store.removeCalendar(work, commit: true) }

            var changes = 0
            let observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: nil) { _ in
                changes += 1
            }
            defer { NotificationCenter.default.removeObserver(observer) }
            let mine = EKCalendar(for: .event, eventStore: store)
            #expect(mine.isNew && !mine.isImmutable && mine.type == .local)
            mine.title = "Trips"
            try store.saveCalendar(mine, commit: true)
            #expect(!mine.isNew && fake.calendarList.last?.title == "Trips")
            #expect(store.calendar(withIdentifier: mine.calendarIdentifier)?.title == "Trips")
            mine.title = "Travel"
            #expect(mine.hasChanges)
            try store.saveCalendar(mine, commit: true)
            #expect(fake.calendarList.last?.title == "Travel" && !mine.hasChanges)
            try store.removeCalendar(mine, commit: true)
            #expect(fake.calendarList.count == 2)
            #expect(changes == 3)

            let limited = EKEventStore(sources: [holidays.source])
            #expect(limited.calendars(for: .event).count == 2)
            #expect(EKEventStore(sources: []).calendars(for: .event).isEmpty)
            #expect(!store.eventStoreIdentifier.isEmpty && store.eventStoreIdentifier == EKEventStore().eventStoreIdentifier)
            #expect(store.delegateSources.isEmpty)
        }
    }

    @Test func theChangeMessageMatchesTheNotification() {
        let notification = Notification(name: .EKEventStoreChanged)
        #expect(EKEventStore.EventStoreChanged.makeMessage(notification) != nil)
        #expect(EKEventStore.EventStoreChanged.makeMessage(Notification(name: Notification.Name("other"))) == nil)
        #expect(EKEventStore.EventStoreChanged.makeNotification(EKEventStore.EventStoreChanged()).name == .EKEventStoreChanged)
        let identifier: NotificationCenter.BaseMessageIdentifier<EKEventStore.EventStoreChanged> = .changed
        _ = identifier
    }
}
}
