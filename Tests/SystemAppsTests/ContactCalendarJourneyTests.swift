@testable import Contacts
import EventKit
import Foundation
import Testing

@Suite struct ContactCalendarJourneyTests {
    @Test func labeledValuesRetainIdentityAsPhoneNumbersAreEdited() throws {
        let number = CNPhoneNumber(stringValue: "+1 555 0100")
        let replacement = CNPhoneNumber(stringValue: "+1 555 0101")
        let original = CNLabeledValue(label: CNLabelHome, value: number)
        let relabeled = original.settingLabel(CNLabelWork)
        let edited = relabeled.settingValue(replacement)
        let combined = original.settingLabel(CNLabelWork, value: replacement)
        #expect(edited.identifier == original.identifier && combined.identifier == original.identifier)
        #expect(original.label == CNLabelHome && relabeled.label == CNLabelWork && original.value == number)
        #expect(edited.value == replacement && Set([edited, combined]).count == 1)
        let copy = try #require(edited.copy() as? CNLabeledValue<CNPhoneNumber>)
        #expect(copy == combined && copy.value == replacement)
        let copiedNumber = try #require(number.copy() as? CNPhoneNumber)
        #expect(Set([number, copiedNumber, replacement]).count == 2 && copiedNumber.stringValue == number.stringValue)
    }

    @Test func contactSnapshotRetainsPhoneticAndSocialFields() throws {
        let person = CNMutableContact()
        person.contactType = .person
        person.givenName = "Kay"
        person.familyName = "Ray"
        person.previousFamilyName = "Reed"
        person.nickname = "K"
        person.jobTitle = "Teacher"
        person.phoneticGivenName = "Kay"
        person.phoneticMiddleName = "El"
        person.phoneticFamilyName = "Ray"
        person.phoneticOrganizationName = "Arts"
        person.nonGregorianBirthday = DateComponents(month: 6, day: 2)
        person.dates = [CNLabeledValue(label: "Joined", value: DateComponents(year: 2020, month: 5, day: 1) as NSDateComponents)]
        person.urlAddresses = [CNLabeledValue(label: CNLabelWork, value: "https://example.invalid" as NSString)]
        let profile = CNSocialProfile(urlString: nil, username: "kay", userIdentifier: "42", service: CNSocialProfileServiceTwitter)
        person.socialProfiles = [CNLabeledValue(label: CNLabelWork, value: profile)]
        let saved = try #require(person.copy() as? CNContact)
        person.nickname = ""
        #expect(saved.nickname == "K" && saved.previousFamilyName == "Reed" && saved.jobTitle == "Teacher")
        #expect(saved.phoneticOrganizationName == "Arts" && saved.dates.first?.value.year == 2020)
        #expect(saved.socialProfiles.first?.value == profile && saved.nonGregorianBirthday?.month == 6)
        #expect(saved.urlAddresses.count == 1 && saved.thumbnailImageData == nil)
        #expect(saved.isUnifiedWithContact(withIdentifier: person.identifier) && !saved.isUnifiedWithContact(withIdentifier: "other"))
        #expect(Set<CNContact>([person, saved]).count == 1)
        let descriptors: [any CNKeyDescriptor] = [
            CNContact.descriptorForAllComparatorKeys(), CNContactFormatter.descriptorForRequiredKeys(for: .phoneticFullName),
            CNContactFormatter.descriptorForRequiredKeysForNameOrder, CNContactFormatter.descriptorForRequiredKeysForDelimiter,
            CNContactVCardSerialization.descriptorForRequiredKeys(),
        ]
        #expect(saved.areKeysAvailable(descriptors))
        let formatter = CNContactFormatter()
        formatter.style = .phoneticFullName
        #expect(formatter.attributedString(from: saved)?.string == "Kay El Ray")
        #expect(formatter.string(for: saved) == "Kay El Ray" && formatter.string(for: "invalid") == nil)
        let postal = CNMutablePostalAddress()
        postal.street = "1 Main Street"
        postal.city = "Lakeview"
        let address = CNPostalAddressFormatter()
        #expect(address.attributedString(from: postal).string == address.string(from: postal))
        #expect(address.string(for: postal)?.contains("Lakeview") == true && postal.city == "Lakeview")
    }

    @Test func copiedContactValuesBehaveAsKeys() throws {
        let relation = CNContactRelation(name: "Sam")
        let other = try #require(relation.copy() as? CNContactRelation)
        #expect(Set([other, CNContactRelation(name: "Sam")]).count == 1 && other.name == "Sam")
        let im = CNInstantMessageAddress(username: "sam", service: CNInstantMessageServiceGoogleTalk)
        let chat = try #require(im.copy() as? CNInstantMessageAddress)
        #expect(Set([chat, im]).count == 1 && chat.username == "sam")
        let profile = CNSocialProfile(urlString: nil, username: "sam", userIdentifier: nil, service: CNSocialProfileServiceTwitter)
        let copied = try #require(profile.copy() as? CNSocialProfile)
        #expect(Set([profile, copied]).count == 1 && copied.username == "sam")
        #expect(!CNSocialProfile.localizedString(forService: CNSocialProfileServiceTwitter).isEmpty)
    }

    @Test func contactOnlyHistoryVisitorIgnoresGroupMutations() throws {
        final class Visitor: NSObject, CNChangeHistoryEventVisitor {
            var actions: [String] = []
            func visit(_ event: CNChangeHistoryDropEverythingEvent) { actions.removeAll() }
            func visit(_ event: CNChangeHistoryAddContactEvent) { actions.append("add " + event.contact.identifier) }
            func visit(_ event: CNChangeHistoryUpdateContactEvent) { actions.append("update " + event.contact.identifier) }
            func visit(_ event: CNChangeHistoryDeleteContactEvent) { actions.append("delete " + event.contactIdentifier) }
        }
        let group = CNMutableGroup()
        group.name = "Choir"
        let copy = try #require(group.mutableCopy() as? CNMutableGroup)
        copy.name = "Ensemble"
        #expect(group.name == "Choir" && Set([group, copy]).count == 1)
        let contact = CNContact(), subgroup = CNGroup()
        let events: [CNChangeHistoryEvent] = [
            CNChangeHistoryAddGroupEvent(group: group, containerIdentifier: "local"),
            CNChangeHistoryAddContactEvent(contact: contact, containerIdentifier: "local"),
            CNChangeHistoryAddMemberToGroupEvent(member: contact, group: group),
            CNChangeHistoryUpdateContactEvent(contact: contact),
            CNChangeHistoryAddSubgroupToGroupEvent(subgroup: subgroup, group: group),
            CNChangeHistoryUpdateGroupEvent(group: copy),
            CNChangeHistoryRemoveSubgroupFromGroupEvent(subgroup: subgroup, group: group),
            CNChangeHistoryRemoveMemberFromGroupEvent(member: contact, group: group),
            CNChangeHistoryDeleteGroupEvent(groupIdentifier: group.identifier),
            CNChangeHistoryDeleteContactEvent(contactIdentifier: contact.identifier),
        ]
        let visitor = Visitor()
        for event in events {
            let snapshot = try #require(event.copy() as? CNChangeHistoryEvent)
            snapshot.accept(visitor)
        }
        #expect(visitor.actions == ["add ", "update ", "delete "].map { $0 + contact.identifier })
        CNChangeHistoryDropEverythingEvent().accept(visitor)
        #expect(visitor.actions.isEmpty)
    }

    @Test func recurringAppointmentCopiesPreserveDaysAndOccurrenceLimit() throws {
        let days: [EKWeekday] = [.EKSunday, .EKMonday, .EKTuesday, .EKWednesday, .EKThursday, .EKFriday, .EKSaturday]
        #expect(days.map(\.rawValue) == Array(1...7))
        let monday = EKRecurrenceDayOfWeek(dayOfTheWeek: .monday, weekNumber: 0)
        let duplicate = try #require(monday.copy() as? EKRecurrenceDayOfWeek)
        #expect(Set([monday, duplicate]).count == 1 && monday.dayOfTheWeek == .monday && monday.weekNumber == 0)
        let end = EKRecurrenceEnd(occurrenceCount: 8)
        let copiedEnd = try #require(end.copy() as? EKRecurrenceEnd)
        #expect(Set([end, copiedEnd]).count == 1)
        let rule = EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, daysOfTheWeek: [monday],
                                    daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil,
                                    daysOfTheYear: nil, setPositions: nil, end: end)
        let copy = try #require(rule.copy() as? EKRecurrenceRule)
        #expect(Set([rule, copy]).count == 1 && copy.daysOfTheWeek == [monday])
        let store = EKEventStore()
        let event = EKEvent(eventStore: store)
        event.title = "Choir"
        event.notes = "Bring music"
        event.addRecurrenceRule(rule)
        #expect(event.hasNotes && !event.hasAttendees && event.hasRecurrenceRules)
        #expect(event.calendarItemIdentifier.isEmpty && event.calendarItemExternalIdentifier == nil)
        #expect(event.creationDate == nil && event.lastModifiedDate == nil)
        #expect(event.birthdayContactIdentifier == nil && event.birthdayPersonID == 0)
        let location = EKStructuredLocation(title: "Hall")
        location.reset()
        #expect(location.refresh() && !location.hasChanges && !location.isNew)
        store.refreshSourcesIfNecessary()
        try store.commit()
        store.reset()
    }
}
