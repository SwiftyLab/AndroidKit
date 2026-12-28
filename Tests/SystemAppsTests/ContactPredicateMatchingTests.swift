@testable import Contacts
import Foundation
import Testing

@Suite struct ContactPredicateMatchingTests {
    @Test func providerPredicatesMatchTheSameContactAcrossFormats() throws {
        let person = CNMutableContact()
        person.givenName = "Renée"
        person.phoneNumbers = [CNLabeledValue(label: nil, value: CNPhoneNumber(stringValue: "(555) 010-2000"))]
        person.emailAddresses = [CNLabeledValue(label: nil, value: "sample@example.org" as NSString)]
        let matches = [
            CNContact.predicateForContacts(matchingName: "renee"),
            CNContact.predicateForContacts(matchingEmailAddress: "Sample@example.org"),
            CNContact.predicateForContacts(matching: CNPhoneNumber(stringValue: "+1 555 010 2000")),
            CNContact.predicateForContacts(matching: CNPhoneNumber(stringValue: "0102000")),
            CNContact.predicateForContacts(withIdentifiers: [person.identifier]),
        ]
        for predicate in matches {
            let filter = try #require(predicate as? _CNPredicate)
            #expect(filter.evaluate(with: person))
            #expect(!filter.evaluate(with: nil))
            #expect(!filter.predicateFormat.isEmpty)
        }
        for number in ["--", "5550102001"] {
            let filter = CNContact.predicateForContacts(matching: CNPhoneNumber(stringValue: number))
            #expect(!filter.evaluate(with: person))
        }
        let token = Data([1, 3, 5])
        let result = CNFetchResult(value: person, currentHistoryToken: token)
        #expect(result.value === person && result.currentHistoryToken == token)
        #expect(_CNPredicate(coder: NSKeyedArchiver(requiringSecureCoding: true)) == nil)
    }

    @Test func dateWithoutYearKeepsOnlyDefinedComponents() throws {
        let person = CNMutableContact()
        person.familyName = "Vale"
        let date = NSDateComponents()
        date.month = 5
        date.day = 7
        person.dates = [CNLabeledValue(label: "Anniversary", value: date)]
        let components = _components(date)
        #expect(components.year == nil && components.month == 5 && components.day == 7)
        let data = try CNContactVCardSerialization.data(with: [person])
        let card = try #require(try CNContactVCardSerialization.contacts(with: data).first)
        #expect(card.familyName == "Vale")
        let saved = try #require(card.dates.first?.value)
        let restored = _components(saved)
        #expect(restored.calendar?.identifier == .gregorian)
        #expect(restored.year == nil && restored.month == 5 && restored.day == 7)
    }
}
