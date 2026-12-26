import Foundation
import Testing
import Contacts
import UIKitPlatform

/// An in-memory contacts provider that answers queries the way Android's does.
final class FakeContactsProvider: ContactsProviderServices, @unchecked Sendable {
    var contacts: [ContactRecord] = []
    var groupRecords: [ContactGroupRecord] = []
    var authorized = true
    var saves: [[ContactChange]] = []
    private var next = 1

    func contacts(matching q: ContactQuery) -> Result<[ContactRecord], ContactsProviderError> {
        guard authorized else { return .failure(.notAuthorized) }
        let found = contacts.filter { c in
            if let ids = q.identifiers, !ids.contains(c.identifier) { return false }
            if let name = q.name, !"\(c.givenName) \(c.familyName)".localizedCaseInsensitiveContains(name) { return false }
            if let phone = q.phoneNumber, !c.phoneNumbers.contains(where: { $0.value.filter(\.isNumber).hasSuffix(phone.filter(\.isNumber)) }) {
                return false
            }
            if let email = q.emailAddress, !c.emailAddresses.contains(where: { $0.value.lowercased() == email.lowercased() }) { return false }
            if let group = q.groupIdentifier, !c.groupIdentifiers.contains(group) { return false }
            if let container = q.containerIdentifier, c.containerIdentifier != container { return false }
            return true
        }
        return .success(found.map { c in
            var c = c
            if !q.includeImages { c.imageData = nil; c.thumbnailImageData = nil }
            return c
        })
    }

    func groups() -> Result<[ContactGroupRecord], ContactsProviderError> { authorized ? .success(groupRecords) : .failure(.notAuthorized) }

    func containers() -> Result<[ContactContainerRecord], ContactsProviderError> {
        .success([ContactContainerRecord(identifier: "local", name: "Device", kind: .local),
                  ContactContainerRecord(identifier: "com.google/someone", name: "someone", kind: .cardDAV)])
    }

    func defaultContainerIdentifier() -> String { "com.google/someone" }

    func save(_ changes: [ContactChange]) -> Result<[String: String], ContactsProviderError> {
        guard authorized else { return .failure(.notAuthorized) }
        saves.append(changes)
        var ids: [String: String] = [:]
        for change in changes {
            switch change {
            case let .addContact(record, temporary, container):
                var record = record
                record.identifier = "key-\(next)"
                record.containerIdentifier = container ?? defaultContainerIdentifier()
                record.displayName = "\(record.givenName) \(record.familyName)"
                record.hasImage = record.imageData != nil
                next += 1
                ids[temporary] = record.identifier
                contacts.append(record)
            case .updateContact(let record):
                guard let i = contacts.firstIndex(where: { $0.identifier == record.identifier }) else { return .failure(.noSuchRecord(record.identifier)) }
                var record = record
                record.groupIdentifiers = contacts[i].groupIdentifiers
                contacts[i] = record
            case .deleteContact(let id):
                guard contacts.contains(where: { $0.identifier == id }) else { return .failure(.noSuchRecord(id)) }
                contacts.removeAll { $0.identifier == id }
            case let .addGroup(name, temporary, container):
                let id = "\(100 + next)"
                next += 1
                ids[temporary] = id
                groupRecords.append(ContactGroupRecord(identifier: id, name: name, containerIdentifier: container ?? "local"))
            case let .updateGroup(id, name):
                if let i = groupRecords.firstIndex(where: { $0.identifier == id }) { groupRecords[i].name = name }
            case .deleteGroup(let id): groupRecords.removeAll { $0.identifier == id }
            case let .addMember(contact, group):
                let contact = ids[contact] ?? contact, group = ids[group] ?? group
                if let i = contacts.firstIndex(where: { $0.identifier == contact }) { contacts[i].groupIdentifiers.append(group) }
            case let .removeMember(contact, group):
                if let i = contacts.firstIndex(where: { $0.identifier == contact }) { contacts[i].groupIdentifiers.removeAll { $0 == group } }
            }
        }
        return .success(ids)
    }

    func changeStamp() -> String? { "\(saves.count)" }
}

/// The store over a fake provider: the override is process-wide, so the tests run one at a time.
@Suite(.serialized) struct ContactsStoreTests {
    static let ada = ContactRecord(
        identifier: "ada", displayName: "Ada Lovelace", givenName: "Ada", familyName: "Lovelace", nickname: "Countess",
        organizationName: "Engines", note: "Notes on the engine",
        phoneNumbers: [LabeledContactValue(label: "mobile", value: "+44 20 7946 0001")],
        emailAddresses: [LabeledContactValue(label: "work", value: "ada@example.com")],
        instantMessageAddresses: [LabeledContactValue(label: "home", value: ContactInstantMessage(username: "ada", service: "Skype"))],
        relations: [LabeledContactValue(label: "father", value: "George"), LabeledContactValue(label: "aunt", value: "Sophia")],
        birthday: "1815-12-10", dates: [LabeledContactValue(label: "anniversary", value: "--07-08")], imageData: [1, 2, 3],
        thumbnailImageData: [1], hasImage: true, containerIdentifier: "local", groupIdentifiers: ["7"])
    static let grace = ContactRecord(identifier: "grace", displayName: "Grace Hopper", givenName: "Grace", familyName: "Hopper",
                                     phoneNumbers: [LabeledContactValue(label: "work", value: "555-0101")], containerIdentifier: "com.google/someone")
    static let acme = ContactRecord(identifier: "acme", displayName: "Acme", organizationName: "Acme", containerIdentifier: "local")

    func withProvider(_ body: (FakeContactsProvider) throws -> Void) rethrows {
        let fake = FakeContactsProvider()
        fake.contacts = [Self.grace, Self.ada, Self.acme]
        fake.groupRecords = [ContactGroupRecord(identifier: "7", name: "Family", containerIdentifier: "local")]
        ContactsProviderOverride.provider = fake
        defer { ContactsProviderOverride.provider = nil }
        try body(fake)
    }

    @Test func fetchesByPredicateWithEveryDetail() throws {
        try withProvider { _ in
            let store = CNContactStore()
            let keys: [any CNKeyDescriptor] = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactNoteKey, CNContactRelationsKey,
                                               CNContactBirthdayKey, CNContactDatesKey, CNContactInstantMessageAddressesKey]
            let found = try store.unifiedContacts(matching: CNContact.predicateForContacts(matchingName: "ada"), keysToFetch: keys)
            let ada = try #require(found.first)
            #expect(found.count == 1)
            #expect(ada.identifier == "ada")
            #expect(ada.note == "Notes on the engine")
            #expect(ada.birthday?.year == 1815 && ada.birthday?.month == 12 && ada.birthday?.day == 10)
            #expect(ada.dates.first?.label == CNLabelDateAnniversary)
            #expect(ada.dates.first?.value.month == 7)
            #expect(ada.contactRelations.map(\.label) == [CNLabelContactRelationFather, CNLabelContactRelationAunt])
            #expect(ada.instantMessageAddresses.first?.value.service == CNInstantMessageServiceSkype)
            // Photos are read only when asked for.
            #expect(ada.imageData == nil)
            #expect(ada.imageDataAvailable)
            #expect(ada.isKeyAvailable(CNContactGivenNameKey))
            #expect(!ada.isKeyAvailable(CNContactImageDataKey))
            #expect(ada.id == (ada.copy() as! CNContact).id)

            let withImage = try store.unifiedContact(withIdentifier: "ada", keysToFetch: [CNContactImageDataKey as any CNKeyDescriptor])
            #expect(withImage.imageData == Data([1, 2, 3]))
            #expect(throws: CNError(.recordDoesNotExist)) {
                try store.unifiedContact(withIdentifier: "nobody", keysToFetch: [])
            }

            let byPhone = try store.unifiedContacts(matching: CNContact.predicateForContacts(matching: CNPhoneNumber(stringValue: "(555) 0101")),
                                                    keysToFetch: [])
            #expect(byPhone.map(\.identifier) == ["grace"])
            let byEmail = try store.unifiedContacts(matching: CNContact.predicateForContacts(matchingEmailAddress: "ADA@example.com"), keysToFetch: [])
            #expect(byEmail.map(\.identifier) == ["ada"])
            let inGroup = try store.unifiedContacts(matching: CNContact.predicateForContactsInGroup(withIdentifier: "7"), keysToFetch: [])
            #expect(inGroup.map(\.identifier) == ["ada"])
            let block = try store.unifiedContacts(matching: NSPredicate { c, _ in (c as? CNContact)?.familyName == "Hopper" }, keysToFetch: [])
            #expect(block.map(\.identifier) == ["grace"])
            #expect(throws: CNError(.predicateInvalid)) {
                try store.unifiedContacts(matching: CNGroup.predicateForGroups(withIdentifiers: ["7"]), keysToFetch: [])
            }
        }
    }

    @Test func enumeratesSortedAndStops() throws {
        try withProvider { _ in
            let request = CNContactFetchRequest(keysToFetch: [CNContactGivenNameKey, CNContactFamilyNameKey] as [any CNKeyDescriptor])
            request.sortOrder = .familyName
            request.mutableObjects = true
            var names: [String] = []
            try CNContactStore().enumerateContacts(with: request) { contact, _ in
                #expect(contact is CNMutableContact)
                names.append(contact.familyName.isEmpty ? contact.organizationName : contact.familyName)
            }
            #expect(names == ["Acme", "Hopper", "Lovelace"])
            var first: [String] = []
            request.sortOrder = .givenName
            try CNContactStore().enumerateContacts(with: request) { contact, stop in
                first.append(contact.givenName.isEmpty ? contact.organizationName : contact.givenName)
                stop.pointee = true
            }
            #expect(first == ["Acme"])
        }
    }

    @Test func groupsAndContainers() throws {
        try withProvider { _ in
            let store = CNContactStore()
            #expect(try store.groups(matching: nil).map(\.name) == ["Family"])
            #expect(try store.groups(matching: CNGroup.predicateForGroupsInContainer(withIdentifier: "other")).isEmpty)
            let containers = try store.containers(matching: nil)
            #expect(containers.map(\.type) == [.local, .cardDAV])
            #expect(try store.containers(matching: CNContainer.predicateForContainerOfContact(withIdentifier: "grace")).map(\.identifier)
                == ["com.google/someone"])
            #expect(try store.containers(matching: CNContainer.predicateForContainerOfGroup(withIdentifier: "7")).map(\.identifier) == ["local"])
            #expect(store.defaultContainerIdentifier() == "com.google/someone")
            let inLocal = try store.unifiedContacts(matching: CNContact.predicateForContactsInContainer(withIdentifier: "local"), keysToFetch: [])
            #expect(Set(inLocal.map(\.identifier)) == ["ada", "acme"])
            #expect(try store.unifiedContact(withIdentifier: "acme", keysToFetch: []).contactType == .organization)
        }
    }

    @Test func savesAddsUpdatesAndDeletes() throws {
        try withProvider { fake in
            let store = CNContactStore()
            let new = CNMutableContact()
            new.givenName = "Katherine"
            new.familyName = "Johnson"
            new.phoneNumbers = [CNLabeledValue(label: CNLabelPhoneNumberiPhone, value: CNPhoneNumber(stringValue: "555-0199"))]
            new.contactRelations = [CNLabeledValue(label: CNLabelContactRelationUncleFathersBrother, value: CNContactRelation(name: "Joe"))]
            new.birthday = DateComponents(month: 8, day: 26)
            let group = CNMutableGroup()
            group.name = "Scientists"
            let request = CNSaveRequest()
            request.add(new, toContainerWithIdentifier: nil)
            request.add(group, toContainerWithIdentifier: "local")
            request.addMember(new, to: group)
            try store.execute(request)

            #expect(new.identifier == "key-1")
            #expect(group.identifier == "102")
            guard case let .addContact(record, _, container)? = fake.saves.first?.first else {
                Issue.record("no contact added")
                return
            }
            #expect(container == nil)
            #expect(record.phoneNumbers.first?.label == "mobile")
            #expect(record.relations.first?.label == "uncle fathers brother")
            #expect(record.birthday == "--08-26")
            let saved = try store.unifiedContact(withIdentifier: "key-1", keysToFetch: [CNContactRelationsKey, CNContactBirthdayKey])
            #expect(saved.contactRelations.first?.label == CNLabelContactRelationUncleFathersBrother)
            #expect(saved.birthday?.month == 8)
            #expect(try store.unifiedContacts(matching: CNContact.predicateForContactsInGroup(withIdentifier: "102"), keysToFetch: []).count == 1)

            let edit = try #require(saved.mutableCopy() as? CNMutableContact)
            edit.note = "Orbits"
            let update = CNSaveRequest()
            update.update(edit)
            try store.execute(update)
            #expect(try store.unifiedContact(withIdentifier: "key-1", keysToFetch: [CNContactNoteKey]).note == "Orbits")

            let delete = CNSaveRequest()
            delete.delete(edit)
            try store.execute(delete)
            #expect(throws: CNError(.recordDoesNotExist)) { try store.unifiedContact(withIdentifier: "key-1", keysToFetch: []) }
            let again = CNSaveRequest()
            again.delete(edit)
            #expect(throws: CNError(.recordDoesNotExist)) { try store.execute(again) }
            #expect(store.currentHistoryToken == Data("4".utf8))
        }
    }

    @Test func refusalsBecomeContactsErrors() throws {
        try withProvider { fake in
            fake.authorized = false
            #expect(throws: CNError(.authorizationDenied)) {
                try CNContactStore().unifiedContacts(matching: CNContact.predicateForContacts(matchingName: "a"), keysToFetch: [])
            }
            let contact = CNMutableContact()
            let request = CNSaveRequest()
            request.add(contact, toContainerWithIdentifier: nil)
            #expect(throws: CNError(.authorizationDenied)) { try CNContactStore().execute(request) }
            #expect(UUID(uuidString: contact.identifier) != nil)
        }
        #expect(throws: CNError(.communicationError)) { try CNContactStore().groups(matching: nil) }
    }
}

@Suite struct ContactsFormattingTests {
    @Test func formatsNames() {
        let c = CNMutableContact()
        c.namePrefix = "Dr."
        c.givenName = "Grace"
        c.middleName = "Brewster"
        c.familyName = "Hopper"
        #expect(CNContactFormatter.string(from: c, style: .fullName) == "Dr. Grace Brewster Hopper")
        #expect(CNContactFormatter.nameOrder(for: c) == .givenNameFirst)
        let attributed = CNContactFormatter.attributedString(from: c, style: .fullName, defaultAttributes: ["custom": 1])
        #expect(attributed?.string == "Dr. Grace Brewster Hopper")
        let key = attributed?.attribute(NSAttributedString.Key(CNContactPropertyAttribute), at: 4, effectiveRange: nil) as? String
        #expect(key == CNContactGivenNameKey)
        #expect(attributed?.attribute(NSAttributedString.Key("custom"), at: 0, effectiveRange: nil) as? Int == 1)

        let east = CNMutableContact()
        east.givenName = "太郎"
        east.familyName = "山田"
        #expect(CNContactFormatter.string(from: east, style: .fullName) == "山田太郎")
        #expect(CNContactFormatter.delimiter(for: east) == "")

        let org = CNMutableContact()
        org.organizationName = "Acme"
        #expect(CNContactFormatter().string(from: org) == "Acme")
        #expect(CNContactFormatter.string(from: CNContact(), style: .fullName) == nil)
        let phonetic = CNMutableContact()
        phonetic.phoneticGivenName = "Ay-da"
        #expect(CNContactFormatter.string(from: phonetic, style: .phoneticFullName) == "Ay-da")

        let address = CNMutablePostalAddress()
        address.street = "1 Main St"
        address.city = "Springfield"
        address.postalCode = "12345"
        let text = CNPostalAddressFormatter.attributedString(from: address, style: .mailingAddress)
        #expect(text.string == "1 Main St\nSpringfield 12345")
        #expect(text.attribute(NSAttributedString.Key(CNPostalAddressPropertyAttribute), at: 0, effectiveRange: nil) as? String
            == CNPostalAddressStreetKey)
        #expect(text.attribute(NSAttributedString.Key(CNPostalAddressLocalizedPropertyNameAttribute), at: 10, effectiveRange: nil) as? String
            == "City")
    }

    @Test func sortsAndNamesLabels() {
        let a = CNMutableContact(), b = CNMutableContact()
        a.givenName = "Zed"
        a.familyName = "Adams"
        b.givenName = "Amy"
        b.familyName = "Zane"
        #expect(CNContact.comparator(forNameSortOrder: .givenName)(a, b) == .orderedDescending)
        #expect(CNContact.comparator(forNameSortOrder: .familyName)(a, b) == .orderedAscending)
        #expect(CNLabeledValue<CNContactRelation>.localizedString(forLabel: CNLabelContactRelationBrotherInLaw) == "brother-in-law")
        #expect(CNLabeledValue<CNContactRelation>.localizedString(forLabel: CNLabelContactRelationFather) == "father")
        #expect(CNLabeledValue<NSString>.localizedString(forLabel: "Boat") == "Boat")
        #expect(CNContact.localizedString(forKey: CNContactGivenNameKey) == "First name")
        #expect(CNContactsUserDefaults.shared().sortOrder == .givenName)
        #expect(!CNContactsUserDefaults.shared().countryCode.isEmpty)
        #expect(CNError(.vCardMalformed).errorCode == 700)
        #expect(CNError(.recordDoesNotExist, userInfo: [CNErrorUserInfoAffectedRecordIdentifiersKey: ["x"]]).affectedRecordIdentifiers == ["x"])
    }

    @Test func vCardsRoundTrip() throws {
        let c = CNMutableContact()
        c.givenName = "Ada"
        c.familyName = "Lovelace"
        c.organizationName = "Engines; Ltd"
        c.note = "Line one\nLine two, with a comma"
        c.phoneNumbers = [CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: "+44 20 7946 0001")),
                          CNLabeledValue(label: "Boat", value: CNPhoneNumber(stringValue: "555"))]
        c.emailAddresses = [CNLabeledValue(label: CNLabelWork, value: NSString(string: "ada@example.com"))]
        let address = CNMutablePostalAddress()
        address.street = "12 St James's Square"
        address.city = "London"
        address.country = "UK"
        c.postalAddresses = [CNLabeledValue(label: CNLabelHome, value: address)]
        c.birthday = DateComponents(year: 1815, month: 12, day: 10)
        c.imageData = Data(repeating: 0xAB, count: 200)
        let data = try CNContactVCardSerialization.data(with: [c, c])
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("N:Lovelace;Ada;;;"))
        #expect(text.components(separatedBy: "\r\n").allSatisfy { $0.utf8.count <= 75 })

        let read = try CNContactVCardSerialization.contacts(with: data)
        #expect(read.count == 2)
        let back = try #require(read.first)
        #expect(back.givenName == "Ada")
        #expect(back.organizationName == "Engines; Ltd")
        #expect(back.note == c.note)
        #expect(back.phoneNumbers.map(\.label) == [CNLabelPhoneNumberMobile, "Boat"])
        #expect(back.emailAddresses.first?.label == CNLabelWork)
        #expect(back.postalAddresses.first?.value.street == "12 St James's Square")
        #expect(back.postalAddresses.first?.value.city == "London")
        #expect(back.birthday?.year == 1815)
        #expect(back.imageData == c.imageData)

        let old = "BEGIN:VCARD\nVERSION:2.1\nN:Doe;John\nTEL;HOME;VOICE:555-1234\nEMAIL;ENCODING=QUOTED-PRINTABLE:j=40example.com\nEND:VCARD\n"
        let john = try #require(try CNContactVCardSerialization.contacts(with: Data(old.utf8)).first)
        #expect(john.familyName == "Doe")
        #expect(john.phoneNumbers.first?.label == CNLabelHome)
        #expect(john.emailAddresses.first?.value == "j@example.com")
        #expect(throws: CNError(.vCardMalformed)) { try CNContactVCardSerialization.contacts(with: Data("hello".utf8)) }
    }

    @Test func valuesAndChangeHistory() {
        let im = CNInstantMessageAddress(username: "ada", service: CNInstantMessageServiceGoogleTalk)
        #expect(im == CNInstantMessageAddress(username: "ada", service: CNInstantMessageServiceGoogleTalk))
        #expect(CNInstantMessageAddress.localizedString(forService: CNInstantMessageServiceGoogleTalk) == "Google Talk")
        let profile = CNSocialProfile(urlString: nil, username: "ada", userIdentifier: nil, service: CNSocialProfileServiceTwitter)
        #expect(profile.urlString.isEmpty && profile.username == "ada")
        #expect(CNSocialProfile.localizedString(forKey: CNSocialProfileUsernameKey) == "User name")
        let group = CNMutableGroup()
        group.name = "Team"
        #expect((group.copy() as? CNGroup)?.name == "Team")
        #expect(!(group.copy() is CNMutableGroup))
        let request = CNChangeHistoryFetchRequest()
        request.includeGroupChanges = true
        #expect(request.includeGroupChanges)
        #expect(CNContact.predicateForContacts(withIdentifiers: ["a"]).evaluate(with: CNContact()) == false)
    }
}
