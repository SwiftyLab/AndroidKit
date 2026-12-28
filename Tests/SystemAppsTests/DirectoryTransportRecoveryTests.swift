import Foundation
import Testing
@testable @_spi(AndroidKit) import Contacts
@testable @_spi(AndroidKit) import EventKit

@Suite struct DirectoryTransportRecoveryTests {
    @Test func olderCardsPreserveLatinOneNamesAndProfilesWithNoServiceTag() throws {
        var card = Data("BEGIN:VCARD\r\nVERSION:3.0\r\nN:Ren".utf8)
        card.append(0xe9)
        card.append(Data(";Ari;;;\r\nX-SOCIALPROFILE:https://example.invalid/shelf\r\nEND:VCARD\r\n".utf8))
        let person = try #require(try CNContactVCardSerialization.contacts(with: card).first)
        #expect(person.familyName == "René")
        let profile = try #require(person.socialProfiles.first)
        #expect(profile.value.username.isEmpty && profile.value.service.isEmpty)
        let detached = CNSocialProfile(urlString: profile.value.urlString, username: nil, userIdentifier: nil, service: nil)
        #expect(detached.service.isEmpty && detached.urlString == "https://example.invalid/shelf")
        let property = CNContactProperty(contact: person, key: "archive", value: nil, identifier: nil, label: nil)
        #expect(property.value == nil)
        #expect(CNContact.localizedString(forKey: property.key) == "archive")
    }

    @Test func unnamedOrganizationRetainsItsRelationshipWhenExportedAndImported() throws {
        let company = CNMutableContact()
        company.contactType = .organization
        company.contactRelations = [CNLabeledValue(label: "Liaison", value: CNContactRelation(name: "River"))]
        let card = try CNContactVCardSerialization.data(with: [company])
        #expect(String(decoding: card, as: UTF8.self).contains("FN:\r\n"))
        let copy = try #require(try CNContactVCardSerialization.contacts(with: card).first)
        #expect(copy.contactRelations.first?.value.name == "River")
        #expect(CNContact._providerLabel("Liaison") == "Liaison")
    }

    @Test func malformedRepeatNumbersDoNotEraseWeekdaysOrOccurrenceLimits() throws {
        let rule = try #require(EKRecurrenceRule._parse("FREQ=MONTHLY;INTERVAL=none;BYDAY=badMO,-1FR;COUNT=3"))
        #expect(rule.interval == 1)
        let days = try #require(rule.daysOfTheWeek)
        #expect(days.map(\.weekNumber) == [0, -1])
        let normalized = try #require(EKRecurrenceRule._parse(rule._rrule))
        #expect(normalized.daysOfTheWeek?.map(\.dayOfTheWeek) == [.monday, .friday])
        #expect(normalized.recurrenceEnd?.occurrenceCount == 3)
    }
}
