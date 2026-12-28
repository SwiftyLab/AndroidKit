import Contacts
import Foundation
import Testing

extension ContactsStoreTests {
    @Suite struct ContactExtendedFieldsTests {
        @Test func importSaveAndEnumeratePreserveLabelsAndExtendedFields() throws {
            try ContactsStoreTests().withProvider { provider in
                let cards = Data("""
                BEGIN:VCARD
                VERSION:4.0
                FN:River
                EMAIL;TYPE=WORK:river@example.invalid
                URL:https://example.invalid/river
                ADR;TYPE=HOME:;;8 Main Road;Vale;Hill;00001;West
                IMPP:chat:river
                X-SOCIALPROFILE;TYPE=board;X-USER=river:https://example.invalid/profile
                ANNIVERSARY:2019-07-06
                END:VCARD
                """.utf8)
                let parsed = try #require(try CNContactVCardSerialization.contacts(with: cards).first)
                #expect(parsed.givenName == "River")
                #expect(parsed.socialProfiles.first?.value.service == "board")
                let person = try #require(parsed.mutableCopy() as? CNMutableContact)
                person.imageData = Data([1, 5, 9])
                let store = CNContactStore()
                let save = CNSaveRequest()
                save.add(person, toContainerWithIdentifier: "local")
                try store.execute(save)
                let record = try #require(provider.contacts.first { $0.identifier == person.identifier })
                #expect(record.emailAddresses.first?.label == "work")
                #expect(record.instantMessageAddresses.first?.value.username == "river")
                #expect(record.instantMessageAddresses.first?.value.service == "chat")
                #expect(record.urlAddresses.first?.value == "https://example.invalid/river")
                #expect(record.dates.first?.label == "anniversary")
                #expect(record.dates.first?.value == "2019-07-06")
                #expect(record.postalAddresses.first?.value.street == "8 Main Road")
                let request = CNContactFetchRequest(keysToFetch: [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactImageDataKey])
                request.sortOrder = .userDefault
                var names: [String] = []
                try store.enumerateContacts(with: request) { contact, _ in
                    if contact.identifier == person.identifier { #expect(contact.imageData == Data([1, 5, 9])) }
                    names.append(contact.givenName)
                }
                #expect(names.contains("River") && names.contains("Grace"))
                #expect(names.count == provider.contacts.count)
            }
        }

        @Test func formattingAnOrganizationOmitsThePersonalName() {
            let company = CNMutableContact()
            company.contactType = .organization
            company.givenName = "Desk"
            #expect(CNContactFormatter.string(from: company, style: .fullName) == nil)
            company.organizationName = "Valley Library"
            #expect(CNContactFormatter.string(from: company, style: .fullName) == "Valley Library")
        }
    }
}
