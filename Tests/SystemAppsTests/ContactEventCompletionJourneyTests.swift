import Foundation
import Testing
import UIKitPlatform
@testable @_spi(AndroidKit) import Contacts
@testable import EventKit

extension ContactsStoreTests {
    @Suite struct ContactGroupCompletionJourneyTests {
        @Test func groupChangesStayWithinTheSelectedContainer() throws {
            try ContactsStoreTests().withProvider { _ in
                let store = CNContactStore()
                let selection = CNContainer.predicateForContainers(withIdentifiers: ["local"])
                let containers = try store.containers(matching: selection)
                try #require(containers.count == 1)
                let local = containers[0]
                let duplicate = try #require(local.copy(with: nil) as? CNContainer)
                let again = try #require(try store.containers(matching: selection).first)
                #expect(Set([local, duplicate, again]).count == 1)
                #expect(selection.evaluate(with: local))
                let group = CNMutableGroup()
                group.name = "Studio"
                let person = CNMutableContact()
                person.givenName = "Lee"
                let add = CNSaveRequest()
                add.add(group, toContainerWithIdentifier: local.identifier)
                add.add(person, toContainerWithIdentifier: local.identifier)
                add.addMember(person, to: group)
                try store.execute(add)
                let members = CNContact.predicateForContactsInGroup(withIdentifier: group.identifier)
                let selected = CNGroup.predicateForGroups(withIdentifiers: [group.identifier])
                #expect(try store.unifiedContacts(matching: members, keysToFetch: []).map(\.identifier) == [person.identifier])
                let changes = CNSaveRequest()
                group.name = "Rehearsal"
                changes.update(group)
                changes.removeMember(person, from: group)
                try store.execute(changes)
                #expect(try store.groups(matching: selected).map(\.name) == ["Rehearsal"])
                #expect(try store.unifiedContacts(matching: members, keysToFetch: []).isEmpty)
                let remove = CNSaveRequest()
                remove.delete(group)
                try store.execute(remove)
                #expect(try store.groups(matching: selected).isEmpty)
                #expect(try store.unifiedContact(withIdentifier: person.identifier, keysToFetch: [CNContactGivenNameKey]).givenName == "Lee")
            }
        }
    }
}

@Suite struct ContactEventCompletionJourneyTests {
    @Test func messagingPropertyPreservesTheSelectedValueAndName() throws {
        let contact = CNMutableContact()
        contact.givenName = "Nora"
        contact.familyName = "Vale"
        contact.nonGregorianBirthday = DateComponents(month: 4, day: 11)
        #expect(contact.nonGregorianBirthday?.day == 11)
        #expect(CNPhoneNumber().stringValue.isEmpty)
        let account = CNInstantMessageAddress(username: "nora", service: CNInstantMessageServiceJabber)
        let work = CNLabeledValue(label: CNLabelWork, value: account)
        contact.instantMessageAddresses = [work]
        let selected = try #require(contact.instantMessageAddresses.first)
        let field = CNContactProperty(contact: contact, key: CNContactInstantMessageAddressesKey, value: selected.value,
                                      identifier: selected.identifier, label: selected.label)
        contact.instantMessageAddresses = []
        let copy = try #require(field.copy(with: nil) as? CNContactProperty)
        #expect(copy.contact.instantMessageAddresses.first?.identifier == work.identifier)
        #expect(copy.key == field.key && (copy.value as? CNInstantMessageAddress)?.username == "nora")
        #expect(CNInstantMessageAddress.localizedString(forKey: CNInstantMessageAddressUsernameKey) == "User name")
        #expect(CNInstantMessageAddress.localizedString(forKey: CNInstantMessageAddressServiceKey) == "Service")
        let archive = NSKeyedArchiver(requiringSecureCoding: false)
        archive.finishEncoding()
        let coder = try NSKeyedUnarchiver(forReadingFrom: archive.encodedData)
        defer { coder.finishDecoding() }
        let name = try #require(CNContactFormatter(coder: coder))
        let address = try #require(CNPostalAddressFormatter(coder: coder))
        let home = CNMutablePostalAddress()
        home.street = "5 River Road"
        home.city = "Hillcrest"
        #expect(name.string(from: copy.contact) == "Nora Vale")
        #expect(address.string(from: home) == "5 River Road\nHillcrest")
    }

    @Test func historyVisitorRecognizesOnlyConcreteChanges() {
        final class Visitor: NSObject, CNChangeHistoryEventVisitor {
            var changes = 0
            func visit(_ event: CNChangeHistoryDropEverythingEvent) { changes = 0 }
            func visit(_ event: CNChangeHistoryAddContactEvent) { changes += 1 }
            func visit(_ event: CNChangeHistoryUpdateContactEvent) { changes += 1 }
            func visit(_ event: CNChangeHistoryDeleteContactEvent) { changes += 1 }
        }
        let visitor = Visitor()
        let events: [CNChangeHistoryEvent] = [CNChangeHistoryDeleteContactEvent(contactIdentifier: "removed"), CNChangeHistoryEvent()]
        for event in events { event.accept(visitor) }
        #expect(visitor.changes == 1)
    }

    @Test func calendarAccessWithoutAProviderReturnsDenial() async throws {
        try await _SharedStateLock.run {
            let previous = SystemAppServicesOverride.services
            let platform = Platforms.current
            SystemAppServicesOverride.services = nil
            Platforms.current = HeadlessPlatform()
            defer {
                Platforms.current = platform
                SystemAppServicesOverride.services = previous
            }
            let store = EKEventStore()
            let result: (Bool, EKError.Code?) = await withCheckedContinuation { done in
                store.requestAccess(to: .event) { granted, error in
                    done.resume(returning: (granted, (error as? EKError)?.code))
                }
            }
            #expect(!result.0 && result.1 == .eventStoreNotAuthorized)
            let full = try await store.requestAccess(to: .event)
            let write = try await store.requestWriteOnlyAccessToEvents()
            #expect(!full && !write)
        }
    }

    @Test func calendarRestoresTitleAndMaintainsSourceIdentity() throws {
        let store = EKEventStore()
        let calendar = EKCalendar(for: .event, eventStore: store)
        let account = EKSource(accountType: "exchange", accountName: "Work", store: store)
        calendar.source = account
        let source = try #require(calendar.source)
        #expect(!source.isDelegate && source.sourceType == .exchange)
        #expect(source == account && Set([source, account]).count == 1)
        #expect(calendar.refresh())
        let saved = EKCalendar(info: CalendarInfo(identifier: "19", title: "Training", accountName: "Work",
                                                   accountType: "exchange"), eventStore: store)
        saved.title = "Workshop"
        #expect(saved.hasChanges)
        saved.rollback()
        #expect(saved.title == "Training" && !saved.hasChanges)
        #expect(saved.source == account)
    }

    @Test func eventCopiesAlarmsAndKeepsTheFirstRecurrence() throws {
        let event = EKEvent(eventStore: EKEventStore())
        let venue = EKStructuredLocation(title: "Music room")
        let reminder = EKAlarm(relativeOffset: -120)
        reminder.structuredLocation = venue
        #expect(reminder.structuredLocation !== venue)
        event.alarms = [reminder]
        reminder.structuredLocation = nil
        #expect(event.alarms?.first?.structuredLocation?.title == "Music room")
        event.recurrenceRules = [EKRecurrenceRule(recurrenceWith: .weekly, interval: 2, end: nil),
                                 EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, end: nil)]
        #expect(event.recurrenceRules?.map(\.frequency) == [.weekly])
        event.alarms = nil
        event.recurrenceRules = nil
        #expect(!event.hasAlarms && !event.hasRecurrenceRules)
        let row = CalendarAttendee(name: "Kai", email: "kai@example.invalid", relationship: 1, type: 1, status: 1)
        let participant = EKParticipant(row, isCurrentUser: true)
        let duplicate = try #require(participant.copy(with: nil) as? EKParticipant)
        #expect(duplicate !== participant && duplicate.isCurrentUser)
        #expect(participant == duplicate && Set([participant, duplicate]).count == 1)
    }
}
