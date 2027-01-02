// The contacts provider Contacts' `CNContactStore` reads and writes (`ContactsContract`): contacts with all their
// details, groups, the accounts they sync with, and changes. Additive: a platform that has it conforms to
// `ContactsProviderProviding` (NDKPlatform does, through AndroidJNIServices' `JNIContacts`, which needs AndroidKit's
// `ContactsBridge` Java helper in the APK).

/// An instant messaging address of a contact (`ContactsContract.CommonDataKinds.Im`).
public struct ContactInstantMessage: Equatable, Sendable {
    public var username: String
    /// The service: "AIM", "MSN", "Yahoo", "Skype", "QQ", "GoogleTalk", "ICQ", "Jabber", or the user's own.
    public var service: String

    public init(username: String, service: String) {
        self.username = username
        self.service = service
    }
}

/// A contact as the provider has it, every part of it. Labels are as in `LabeledContactValue`; relations are labeled
/// "assistant", "brother", "child", "domesticPartner", "father", "friend", "manager", "mother", "parent", "partner",
/// "referredBy", "relative", "sister", "spouse" or the user's own, and dates "anniversary", "other" or the user's own.
public struct ContactRecord: Equatable, Sendable {
    /// The provider's lookup key; empty for a contact not saved yet.
    public var identifier: String
    public var displayName: String
    public var namePrefix: String
    public var givenName: String
    public var middleName: String
    public var familyName: String
    public var nameSuffix: String
    /// A nickname of the maiden-name type.
    public var previousFamilyName: String
    public var nickname: String
    public var phoneticGivenName: String
    public var phoneticMiddleName: String
    public var phoneticFamilyName: String
    public var organizationName: String
    public var phoneticOrganizationName: String
    public var departmentName: String
    public var jobTitle: String
    public var note: String
    public var phoneNumbers: [LabeledContactValue<String>]
    public var emailAddresses: [LabeledContactValue<String>]
    public var postalAddresses: [LabeledContactValue<ContactPostalAddress>]
    public var urlAddresses: [LabeledContactValue<String>]
    public var instantMessageAddresses: [LabeledContactValue<ContactInstantMessage>]
    public var relations: [LabeledContactValue<String>]
    /// The birthday as the provider stores it: "yyyy-MM-dd", or "--MM-dd" without a year.
    public var birthday: String?
    /// Other dates, stored as the birthday is.
    public var dates: [LabeledContactValue<String>]
    /// The photo at full size, when it was asked for.
    public var imageData: [UInt8]?
    /// The small photo, when it was asked for.
    public var thumbnailImageData: [UInt8]?
    /// The contact has a photo (whether or not it was read).
    public var hasImage: Bool
    /// The container (account) of its first raw contact.
    public var containerIdentifier: String
    /// The groups it's a member of.
    public var groupIdentifiers: [String]

    public init(identifier: String = "", displayName: String = "", namePrefix: String = "", givenName: String = "",
                middleName: String = "", familyName: String = "", nameSuffix: String = "", previousFamilyName: String = "",
                nickname: String = "", phoneticGivenName: String = "", phoneticMiddleName: String = "", phoneticFamilyName: String = "",
                organizationName: String = "", phoneticOrganizationName: String = "", departmentName: String = "", jobTitle: String = "",
                note: String = "", phoneNumbers: [LabeledContactValue<String>] = [], emailAddresses: [LabeledContactValue<String>] = [],
                postalAddresses: [LabeledContactValue<ContactPostalAddress>] = [], urlAddresses: [LabeledContactValue<String>] = [],
                instantMessageAddresses: [LabeledContactValue<ContactInstantMessage>] = [], relations: [LabeledContactValue<String>] = [],
                birthday: String? = nil, dates: [LabeledContactValue<String>] = [], imageData: [UInt8]? = nil,
                thumbnailImageData: [UInt8]? = nil, hasImage: Bool = false, containerIdentifier: String = "",
                groupIdentifiers: [String] = []) {
        self.identifier = identifier
        self.displayName = displayName
        self.namePrefix = namePrefix
        self.givenName = givenName
        self.middleName = middleName
        self.familyName = familyName
        self.nameSuffix = nameSuffix
        self.previousFamilyName = previousFamilyName
        self.nickname = nickname
        self.phoneticGivenName = phoneticGivenName
        self.phoneticMiddleName = phoneticMiddleName
        self.phoneticFamilyName = phoneticFamilyName
        self.organizationName = organizationName
        self.phoneticOrganizationName = phoneticOrganizationName
        self.departmentName = departmentName
        self.jobTitle = jobTitle
        self.note = note
        self.phoneNumbers = phoneNumbers
        self.emailAddresses = emailAddresses
        self.postalAddresses = postalAddresses
        self.urlAddresses = urlAddresses
        self.instantMessageAddresses = instantMessageAddresses
        self.relations = relations
        self.birthday = birthday
        self.dates = dates
        self.imageData = imageData
        self.thumbnailImageData = thumbnailImageData
        self.hasImage = hasImage
        self.containerIdentifier = containerIdentifier
        self.groupIdentifiers = groupIdentifiers
    }
}

/// Which contacts to read. The filters that are set all apply; none set reads every contact.
public struct ContactQuery: Equatable, Sendable {
    /// Lookup keys.
    public var identifiers: [String]?
    /// Matches a part of the display name, case-insensitively.
    public var name: String?
    /// Matches a phone number (the provider's phone lookup, which ignores formatting).
    public var phoneNumber: String?
    /// Matches an email address, case-insensitively.
    public var emailAddress: String?
    public var groupIdentifier: String?
    public var containerIdentifier: String?
    /// Read the photos too (full size and thumbnail).
    public var includeImages: Bool

    public init(identifiers: [String]? = nil, name: String? = nil, phoneNumber: String? = nil, emailAddress: String? = nil,
                groupIdentifier: String? = nil, containerIdentifier: String? = nil, includeImages: Bool = false) {
        self.identifiers = identifiers
        self.name = name
        self.phoneNumber = phoneNumber
        self.emailAddress = emailAddress
        self.groupIdentifier = groupIdentifier
        self.containerIdentifier = containerIdentifier
        self.includeImages = includeImages
    }
}

/// A group of contacts (`ContactsContract.Groups`).
public struct ContactGroupRecord: Equatable, Sendable {
    public var identifier: String
    public var name: String
    public var containerIdentifier: String

    public init(identifier: String, name: String, containerIdentifier: String) {
        self.identifier = identifier
        self.name = name
        self.containerIdentifier = containerIdentifier
    }
}

/// An account contacts sync with, or the device's own contacts.
public struct ContactContainerRecord: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// The device's contacts, in no account.
        case local
        /// An Exchange account.
        case exchange
        /// An account that syncs over CardDAV (Google's among them).
        case cardDAV
        case other
    }

    /// "local" for the device's contacts, else "<account type>/<account name>".
    public var identifier: String
    public var name: String
    public var kind: Kind

    public init(identifier: String, name: String, kind: Kind) {
        self.identifier = identifier
        self.name = name
        self.kind = kind
    }
}

/// One change to save. Contacts and groups added in the same set are named by `temporaryIdentifier`, which later
/// changes in the set (`addMember`) may use, and which the result maps to the identifiers they were given.
public enum ContactChange: Equatable, Sendable {
    case addContact(ContactRecord, temporaryIdentifier: String, containerIdentifier: String?)
    /// Replaces the contact's details (its identifier says which) with these.
    case updateContact(ContactRecord)
    case deleteContact(identifier: String)
    case addGroup(name: String, temporaryIdentifier: String, containerIdentifier: String?)
    case updateGroup(identifier: String, name: String)
    case deleteGroup(identifier: String)
    case addMember(contactIdentifier: String, groupIdentifier: String)
    case removeMember(contactIdentifier: String, groupIdentifier: String)
}

/// Why the provider refused.
public enum ContactsProviderError: Error, Equatable, Sendable {
    /// The app lacks `READ_CONTACTS` (reading) or `WRITE_CONTACTS` (saving).
    case notAuthorized
    /// A contact or group named doesn't exist.
    case noSuchRecord(String)
    case failed(String)
}

/// The contacts provider. Every method runs on the calling thread, which may be any thread, and blocks it.
public protocol ContactsProviderServices: AnyObject {
    func contacts(matching query: ContactQuery) -> Result<[ContactRecord], ContactsProviderError>
    func groups() -> Result<[ContactGroupRecord], ContactsProviderError>
    func containers() -> Result<[ContactContainerRecord], ContactsProviderError>
    /// The container new contacts go to when none is named.
    func defaultContainerIdentifier() -> String
    /// Makes the changes in one batch. Returns the identifiers given to what was added, by temporary identifier.
    func save(_ changes: [ContactChange]) -> Result<[String: String], ContactsProviderError>
    /// Something that changes whenever the contacts do (the latest change's time); nil when unknown.
    func changeStamp() -> String?
}

/// A platform with a contacts provider.
public protocol ContactsProviderProviding: AnyObject {
    var contactsProvider: (any ContactsProviderServices)? { get }
}

public enum ContactsProviderOverride {
    /// A provider that takes precedence over the platform's, e.g. a fake in tests.
    nonisolated(unsafe) public static var provider: (any ContactsProviderServices)?

    /// The provider in use: the override, else the current platform's; nil when there's none.
    public static var current: (any ContactsProviderServices)? {
        provider ?? (Platforms.current as? any ContactsProviderProviding)?.contactsProvider
    }
}

extension RuntimePermission {
    public static let writeContacts = "android.permission.WRITE_CONTACTS"
}
