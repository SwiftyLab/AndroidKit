import Foundation
import UIKitPlatform

/// A phone number, as the user typed it.
open class CNPhoneNumber: NSObject, NSCopying, @unchecked Sendable {
    open private(set) var stringValue: String

    public init(stringValue string: String) {
        stringValue = string
        super.init()
    }

    public convenience override init() { self.init(stringValue: "") }

    /// An empty number, as `init()` makes. Called on a subclass, it gives nil (the subclass's initializers aren't
    /// known here); use `init(stringValue:)` instead.
    @discardableResult public class func new() -> Self! { CNPhoneNumber(stringValue: "") as? Self }

    open override func isEqual(_ object: Any?) -> Bool { (object as? CNPhoneNumber)?.stringValue == stringValue }
    open override var hash: Int { stringValue.hashValue }
    open func copy(with zone: NSZone? = nil) -> Any { CNPhoneNumber(stringValue: stringValue) }
    open override var description: String { "<CNPhoneNumber stringValue=\(stringValue)>" }
}

/// A value with a label, such as `CNLabelHome`.
open class CNLabeledValue<ValueType: NSCopying & NSObjectProtocol>: NSObject, NSCopying {
    open private(set) var identifier: String
    open private(set) var label: String?
    open private(set) var value: ValueType

    public init(label: String?, value: ValueType) {
        identifier = UUID().uuidString
        self.label = label
        self.value = value
        super.init()
    }

    private init(identifier: String, label: String?, value: ValueType) {
        self.identifier = identifier
        self.label = label
        self.value = value
        super.init()
    }

    open func settingLabel(_ label: String?) -> Self { Self.make(identifier, label, value) }
    open func settingValue(_ value: ValueType) -> Self { Self.make(identifier, label, value) }
    open func settingLabel(_ label: String?, value: ValueType) -> Self { Self.make(identifier, label, value) }

    private static func make(_ identifier: String, _ label: String?, _ value: ValueType) -> Self {
        // `Self` can only be made through a required initializer; this class has none, so make the base class.
        CNLabeledValue(identifier: identifier, label: label, value: value) as! Self
    }

    /// The label for display: "home" for `CNLabelHome`, "father" for `CNLabelContactRelationFather`, a custom label
    /// as it is.
    open class func localizedString(forLabel label: String) -> String {
        _localizedLabel(label)
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? CNLabeledValue<ValueType> else { return false }
        return other.identifier == identifier && other.label == label && other.value.isEqual(value)
    }

    open override var hash: Int { identifier.hashValue }
    open func copy(with zone: NSZone? = nil) -> Any { self }
    open override var description: String { "<CNLabeledValue label=\(label ?? "") value=\(value)>" }
}

private let _labelNames: [String: String] = [
    CNLabelHome: "home", CNLabelWork: "work", CNLabelOther: "other", CNLabelSchool: "school", CNLabelURLAddressHomePage: "homepage",
    CNLabelPhoneNumberMobile: "mobile", CNLabelPhoneNumberiPhone: "iPhone", CNLabelPhoneNumberMain: "main",
    CNLabelPhoneNumberHomeFax: "home fax", CNLabelPhoneNumberWorkFax: "work fax", CNLabelPhoneNumberOtherFax: "other fax",
    CNLabelPhoneNumberPager: "pager", CNLabelPhoneNumberAppleWatch: "watch", CNLabelEmailiCloud: "iCloud",
    CNLabelDateAnniversary: "anniversary",
]

/// "home" for `CNLabelHome`; a "_$!<Name>!$_" label's name in lowercase words ("InLaw" as "-in-law"); any other
/// label as it is.
func _localizedLabel(_ label: String) -> String {
    if let known = _labelNames[label] { return known }
    guard label.hasPrefix("_$!<"), label.hasSuffix(">!$_"), label.count > 8 else { return label }
    let name = label.dropFirst(4).dropLast(4)
    var words: [String] = []
    for c in name {
        if c.isUppercase || words.isEmpty { words.append(String(c).lowercased()) } else { words[words.count - 1].append(c) }
    }
    var text = words.joined(separator: " ")
    for (from, to) in [(" in law", "-in-law"), ("co ", "co-")] { text = text.replacingOccurrences(of: from, with: to) }
    return text
}

public let CNLabelHome = "_$!<Home>!$_"
public let CNLabelWork = "_$!<Work>!$_"
public let CNLabelSchool = "_$!<School>!$_"
public let CNLabelOther = "_$!<Other>!$_"
public let CNLabelDateAnniversary = "_$!<Anniversary>!$_"
public let CNLabelEmailiCloud = "iCloud"
public let CNLabelURLAddressHomePage = "_$!<HomePage>!$_"
public let CNLabelPhoneNumberiPhone = "iPhone"
public let CNLabelPhoneNumberAppleWatch = "Apple Watch"
public let CNLabelPhoneNumberMobile = "_$!<Mobile>!$_"
public let CNLabelPhoneNumberMain = "_$!<Main>!$_"
public let CNLabelPhoneNumberHomeFax = "_$!<HomeFAX>!$_"
public let CNLabelPhoneNumberWorkFax = "_$!<WorkFAX>!$_"
public let CNLabelPhoneNumberOtherFax = "_$!<OtherFAX>!$_"
public let CNLabelPhoneNumberPager = "_$!<Pager>!$_"

/// A contact property to fetch or show. The `CNContact...Key` constants are `String`s, which conform here (as
/// `NSString` does), so `[CNContactGivenNameKey] as [CNKeyDescriptor]` compiles without Objective-C bridging; it
/// doesn't refine `NSObjectProtocol` for that reason.
public protocol CNKeyDescriptor {}
extension NSString: CNKeyDescriptor {}
extension String: CNKeyDescriptor {}

/// Several keys as one descriptor, as the formatters' `descriptorForRequiredKeys` return.
final class _CNKeyList: NSObject, CNKeyDescriptor, @unchecked Sendable {
    let keys: [String]
    init(_ keys: [String]) {
        self.keys = keys
        super.init()
    }
}

/// The keys the descriptors stand for.
func _keys(_ descriptors: [any CNKeyDescriptor]) -> Set<String> {
    var keys = Set<String>()
    for descriptor in descriptors {
        switch descriptor {
        case let key as String: keys.insert(key)
        case let key as NSString: keys.insert(String(describing: key))
        case let list as _CNKeyList: keys.formUnion(list.keys)
        default: break
        }
    }
    return keys
}

public let CNContactPropertyNotFetchedExceptionName = "CNPropertyNotFetchedException"

public let CNContactIdentifierKey = "identifier"
public let CNContactTypeKey = "contactType"
public let CNContactNamePrefixKey = "namePrefix"
public let CNContactGivenNameKey = "givenName"
public let CNContactMiddleNameKey = "middleName"
public let CNContactFamilyNameKey = "familyName"
public let CNContactPreviousFamilyNameKey = "previousFamilyName"
public let CNContactNameSuffixKey = "nameSuffix"
public let CNContactNicknameKey = "nickname"
public let CNContactPhoneticGivenNameKey = "phoneticGivenName"
public let CNContactPhoneticMiddleNameKey = "phoneticMiddleName"
public let CNContactPhoneticFamilyNameKey = "phoneticFamilyName"
public let CNContactOrganizationNameKey = "organizationName"
public let CNContactPhoneticOrganizationNameKey = "phoneticOrganizationName"
public let CNContactDepartmentNameKey = "departmentName"
public let CNContactJobTitleKey = "jobTitle"
public let CNContactNoteKey = "note"
public let CNContactImageDataKey = "imageData"
public let CNContactThumbnailImageDataKey = "thumbnailImageData"
public let CNContactImageDataAvailableKey = "imageDataAvailable"
public let CNContactPhoneNumbersKey = "phoneNumbers"
public let CNContactEmailAddressesKey = "emailAddresses"
public let CNContactPostalAddressesKey = "postalAddresses"
public let CNContactUrlAddressesKey = "urlAddresses"
public let CNContactRelationsKey = "contactRelations"
public let CNContactSocialProfilesKey = "socialProfiles"
public let CNContactInstantMessageAddressesKey = "instantMessageAddresses"
public let CNContactBirthdayKey = "birthday"
public let CNContactNonGregorianBirthdayKey = "nonGregorianBirthday"
public let CNContactDatesKey = "dates"

/// Whether a contact is a person or an organization.
public enum CNContactType: Int, Sendable {
    case person = 0
    case organization = 1
}

/// How contacts are sorted.
public enum CNContactSortOrder: Int, Sendable {
    case none = 0
    case userDefault = 1
    case givenName = 2
    case familyName = 3
}

/// A person or organization. Immutable; `CNMutableContact` is the one to build.
open class CNContact: NSObject, NSCopying, NSMutableCopying, Identifiable, @unchecked Sendable {
    public typealias ID = UUID

    var _identifier = UUID().uuidString
    var _contactType = CNContactType.person
    var _namePrefix = ""
    var _givenName = ""
    var _middleName = ""
    var _familyName = ""
    var _previousFamilyName = ""
    var _nameSuffix = ""
    var _nickname = ""
    var _phoneticGivenName = ""
    var _phoneticMiddleName = ""
    var _phoneticFamilyName = ""
    var _organizationName = ""
    var _phoneticOrganizationName = ""
    var _departmentName = ""
    var _jobTitle = ""
    var _note = ""
    var _imageData: Data?
    var _thumbnailImageData: Data?
    var _imageDataAvailable = false
    var _phoneNumbers: [CNLabeledValue<CNPhoneNumber>] = []
    var _emailAddresses: [CNLabeledValue<NSString>] = []
    var _postalAddresses: [CNLabeledValue<CNPostalAddress>] = []
    var _urlAddresses: [CNLabeledValue<NSString>] = []
    var _contactRelations: [CNLabeledValue<CNContactRelation>] = []
    var _socialProfiles: [CNLabeledValue<CNSocialProfile>] = []
    var _instantMessageAddresses: [CNLabeledValue<CNInstantMessageAddress>] = []
    var _birthday: DateComponents?
    var _nonGregorianBirthday: DateComponents?
    var _dates: [CNLabeledValue<NSDateComponents>] = []
    /// The keys a fetch read; nil for a contact made here, which has them all.
    var _fetchedKeys: Set<String>?
    /// The store's container and groups, for its predicates; empty for a contact made here.
    var _containerIdentifier = ""
    var _groupIdentifiers: [String] = []

    public override init() { super.init() }

    init(copying other: CNContact) {
        super.init()
        _take(other)
    }

    /// Every property from another contact.
    func _take(_ other: CNContact) {
        _identifier = other._identifier
        _contactType = other._contactType
        _namePrefix = other._namePrefix
        _givenName = other._givenName
        _middleName = other._middleName
        _familyName = other._familyName
        _previousFamilyName = other._previousFamilyName
        _nameSuffix = other._nameSuffix
        _nickname = other._nickname
        _phoneticGivenName = other._phoneticGivenName
        _phoneticMiddleName = other._phoneticMiddleName
        _phoneticFamilyName = other._phoneticFamilyName
        _organizationName = other._organizationName
        _phoneticOrganizationName = other._phoneticOrganizationName
        _departmentName = other._departmentName
        _jobTitle = other._jobTitle
        _note = other._note
        _imageData = other._imageData
        _thumbnailImageData = other._thumbnailImageData
        _imageDataAvailable = other._imageDataAvailable
        _phoneNumbers = other._phoneNumbers
        _emailAddresses = other._emailAddresses
        _postalAddresses = other._postalAddresses
        _urlAddresses = other._urlAddresses
        _contactRelations = other._contactRelations
        _socialProfiles = other._socialProfiles
        _instantMessageAddresses = other._instantMessageAddresses
        _birthday = other._birthday
        _nonGregorianBirthday = other._nonGregorianBirthday
        _dates = other._dates
        _fetchedKeys = other._fetchedKeys
        _containerIdentifier = other._containerIdentifier
        _groupIdentifiers = other._groupIdentifiers
    }

    /// The contacts provider's lookup key for a fetched or picked contact; a new UUID for one made here.
    open var identifier: String { _identifier }
    /// A UUID made from `identifier`: the same for the same contact.
    open var id: UUID { _uuid(for: _identifier) }
    open var contactType: CNContactType { _contactType }
    open var namePrefix: String { _namePrefix }
    open var givenName: String { _givenName }
    open var middleName: String { _middleName }
    open var familyName: String { _familyName }
    open var previousFamilyName: String { _previousFamilyName }
    open var nameSuffix: String { _nameSuffix }
    open var nickname: String { _nickname }
    open var organizationName: String { _organizationName }
    open var departmentName: String { _departmentName }
    open var jobTitle: String { _jobTitle }
    open var phoneticGivenName: String { _phoneticGivenName }
    open var phoneticMiddleName: String { _phoneticMiddleName }
    open var phoneticFamilyName: String { _phoneticFamilyName }
    open var phoneticOrganizationName: String { _phoneticOrganizationName }
    open var note: String { _note }
    open var imageData: Data? { _imageData }
    open var thumbnailImageData: Data? { _thumbnailImageData }
    open var imageDataAvailable: Bool { _imageDataAvailable || _imageData != nil }
    open var phoneNumbers: [CNLabeledValue<CNPhoneNumber>] { _phoneNumbers }
    open var emailAddresses: [CNLabeledValue<NSString>] { _emailAddresses }
    open var postalAddresses: [CNLabeledValue<CNPostalAddress>] { _postalAddresses }
    open var urlAddresses: [CNLabeledValue<NSString>] { _urlAddresses }
    open var contactRelations: [CNLabeledValue<CNContactRelation>] { _contactRelations }
    open var socialProfiles: [CNLabeledValue<CNSocialProfile>] { _socialProfiles }
    open var instantMessageAddresses: [CNLabeledValue<CNInstantMessageAddress>] { _instantMessageAddresses }
    open var birthday: DateComponents? { _birthday }
    open var nonGregorianBirthday: DateComponents? { _nonGregorianBirthday }
    open var dates: [CNLabeledValue<NSDateComponents>] { _dates }

    /// Whether the fetch that made the contact read the property. Reading one it didn't gives its empty value here,
    /// where iOS raises `CNContactPropertyNotFetchedExceptionName`.
    open func isKeyAvailable(_ key: String) -> Bool {
        guard let fetched = _fetchedKeys else { return true }
        return key == CNContactIdentifierKey || fetched.contains(key)
    }

    open func areKeysAvailable(_ keyDescriptors: [any CNKeyDescriptor]) -> Bool {
        _keys(keyDescriptors).allSatisfy(isKeyAvailable)
    }

    /// The property's name for display ("First name", "Phone"…).
    open class func localizedString(forKey key: String) -> String {
        _contactKeyNames[key] ?? key
    }

    /// Orders contacts by given name then family name (`.givenName`, `.userDefault`), or family name first.
    open class func comparator(forNameSortOrder sortOrder: CNContactSortOrder) -> Comparator {
        { a, b in
            guard let a = a as? CNContact, let b = b as? CNContact else { return .orderedSame }
            return _compare(a, b, sortOrder)
        }
    }

    /// The keys `comparator(forNameSortOrder:)` reads.
    open class func descriptorForAllComparatorKeys() -> any CNKeyDescriptor {
        _CNKeyList([CNContactGivenNameKey, CNContactFamilyNameKey, CNContactMiddleNameKey, CNContactOrganizationNameKey,
                    CNContactPhoneticGivenNameKey, CNContactPhoneticFamilyNameKey])
    }

    /// Android's contacts are already unified: true for the contact's own identifier.
    open func isUnifiedWithContact(withIdentifier contactIdentifier: String) -> Bool { contactIdentifier == identifier }

    open override func isEqual(_ object: Any?) -> Bool { (object as? CNContact)?.identifier == identifier }
    open override var hash: Int { identifier.hashValue }
    open func copy(with zone: NSZone? = nil) -> Any { CNContact(copying: self) }
    open func mutableCopy(with zone: NSZone? = nil) -> Any { CNMutableContact(copying: self) }

    open override var description: String {
        "<\(type(of: self)) identifier=\(identifier) givenName=\(givenName) familyName=\(familyName) organizationName=\(organizationName) "
            + "phoneNumbers=\(phoneNumbers.count) emailAddresses=\(emailAddresses.count) postalAddresses=\(postalAddresses.count)>"
    }

    open override var debugDescription: String { description }

    /// The identifier and name only.
    open var shortDebugDescription: String {
        "<\(type(of: self)) identifier=\(identifier) name=\([givenName, familyName].filter { !$0.isEmpty }.joined(separator: " "))>"
    }
}

/// A contact to build.
open class CNMutableContact: CNContact, @unchecked Sendable {
    open override var contactType: CNContactType { get { _contactType } set { _contactType = newValue } }
    open override var namePrefix: String { get { _namePrefix } set { _namePrefix = newValue } }
    open override var givenName: String { get { _givenName } set { _givenName = newValue } }
    open override var middleName: String { get { _middleName } set { _middleName = newValue } }
    open override var familyName: String { get { _familyName } set { _familyName = newValue } }
    open override var previousFamilyName: String { get { _previousFamilyName } set { _previousFamilyName = newValue } }
    open override var nameSuffix: String { get { _nameSuffix } set { _nameSuffix = newValue } }
    open override var nickname: String { get { _nickname } set { _nickname = newValue } }
    open override var organizationName: String { get { _organizationName } set { _organizationName = newValue } }
    open override var departmentName: String { get { _departmentName } set { _departmentName = newValue } }
    open override var jobTitle: String { get { _jobTitle } set { _jobTitle = newValue } }
    open override var phoneticGivenName: String { get { _phoneticGivenName } set { _phoneticGivenName = newValue } }
    open override var phoneticMiddleName: String { get { _phoneticMiddleName } set { _phoneticMiddleName = newValue } }
    open override var phoneticFamilyName: String { get { _phoneticFamilyName } set { _phoneticFamilyName = newValue } }
    open override var phoneticOrganizationName: String { get { _phoneticOrganizationName } set { _phoneticOrganizationName = newValue } }
    open override var note: String { get { _note } set { _note = newValue } }
    open override var imageData: Data? {
        get { _imageData }
        set {
            _imageData = newValue
            _imageDataAvailable = newValue != nil
            if newValue == nil { _thumbnailImageData = nil }
        }
    }
    open override var phoneNumbers: [CNLabeledValue<CNPhoneNumber>] { get { _phoneNumbers } set { _phoneNumbers = newValue } }
    open override var emailAddresses: [CNLabeledValue<NSString>] { get { _emailAddresses } set { _emailAddresses = newValue } }
    open override var postalAddresses: [CNLabeledValue<CNPostalAddress>] { get { _postalAddresses } set { _postalAddresses = newValue } }
    open override var urlAddresses: [CNLabeledValue<NSString>] { get { _urlAddresses } set { _urlAddresses = newValue } }
    open override var contactRelations: [CNLabeledValue<CNContactRelation>] { get { _contactRelations } set { _contactRelations = newValue } }
    open override var socialProfiles: [CNLabeledValue<CNSocialProfile>] { get { _socialProfiles } set { _socialProfiles = newValue } }
    open override var instantMessageAddresses: [CNLabeledValue<CNInstantMessageAddress>] {
        get { _instantMessageAddresses }
        set { _instantMessageAddresses = newValue }
    }
    open override var birthday: DateComponents? { get { _birthday } set { _birthday = newValue } }
    open override var nonGregorianBirthday: DateComponents? { get { _nonGregorianBirthday } set { _nonGregorianBirthday = newValue } }
    open override var dates: [CNLabeledValue<NSDateComponents>] { get { _dates } set { _dates = newValue } }
}

private let _contactKeyNames: [String: String] = [
    CNContactIdentifierKey: "Identifier", CNContactTypeKey: "Type", CNContactNamePrefixKey: "Prefix",
    CNContactGivenNameKey: "First name", CNContactMiddleNameKey: "Middle name", CNContactFamilyNameKey: "Last name",
    CNContactPreviousFamilyNameKey: "Maiden name", CNContactNameSuffixKey: "Suffix", CNContactNicknameKey: "Nickname",
    CNContactPhoneticGivenNameKey: "Phonetic first name", CNContactPhoneticMiddleNameKey: "Phonetic middle name",
    CNContactPhoneticFamilyNameKey: "Phonetic last name", CNContactOrganizationNameKey: "Company",
    CNContactPhoneticOrganizationNameKey: "Phonetic company name", CNContactDepartmentNameKey: "Department",
    CNContactJobTitleKey: "Job title", CNContactNoteKey: "Notes", CNContactImageDataKey: "Photo",
    CNContactThumbnailImageDataKey: "Photo", CNContactImageDataAvailableKey: "Photo", CNContactPhoneNumbersKey: "Phone",
    CNContactEmailAddressesKey: "Email", CNContactPostalAddressesKey: "Address", CNContactUrlAddressesKey: "URL",
    CNContactRelationsKey: "Related name", CNContactSocialProfilesKey: "Social profile",
    CNContactInstantMessageAddressesKey: "Instant message", CNContactBirthdayKey: "Birthday",
    CNContactNonGregorianBirthdayKey: "Birthday", CNContactDatesKey: "Date",
]

func _compare(_ a: CNContact, _ b: CNContact, _ order: CNContactSortOrder) -> ComparisonResult {
    func key(_ c: CNContact) -> [String] {
        let given = c.givenName.isEmpty && c.familyName.isEmpty ? c.organizationName : c.givenName
        return order == .familyName ? [c.familyName.isEmpty ? given : c.familyName, given, c.middleName]
            : [given, c.familyName, c.middleName]
    }
    for (x, y) in zip(key(a), key(b)) {
        // Empty names sort last.
        if x.isEmpty != y.isEmpty { return x.isEmpty ? .orderedDescending : .orderedAscending }
        let r = x.localizedStandardCompare(y)
        if r != .orderedSame { return r }
    }
    return .orderedSame
}

/// A stable UUID for an identifier: the identifier itself when it starts with one.
func _uuid(for identifier: String) -> UUID {
    if let uuid = UUID(uuidString: String(identifier.prefix(36))) { return uuid }
    // Two FNV-1a hashes of the identifier make the 128 bits.
    var h1: UInt64 = 0xcbf2_9ce4_8422_2325, h2: UInt64 = 0x8422_2325_cbf2_9ce4
    for byte in identifier.utf8 {
        h1 = (h1 ^ UInt64(byte)) &* 0x100_0000_01b3
        h2 = ((h2 ^ UInt64(byte)) &* 0x100_0000_01b3) &+ 1
    }
    var b = [UInt8](repeating: 0, count: 16)
    for i in 0..<8 {
        b[i] = UInt8(truncatingIfNeeded: h1 >> (8 * UInt64(i)))
        b[8 + i] = UInt8(truncatingIfNeeded: h2 >> (8 * UInt64(i)))
    }
    b[6] = (b[6] & 0x0F) | 0x50
    b[8] = (b[8] & 0x3F) | 0x80
    return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
}

/// The components an `NSDateComponents` has set.
func _components(_ ns: NSDateComponents) -> DateComponents {
    func value(_ v: Int) -> Int? { v == NSDateComponentUndefined ? nil : v }
    return DateComponents(calendar: ns.calendar, era: value(ns.era), year: value(ns.year), month: value(ns.month), day: value(ns.day))
}

/// The same components as an `NSDateComponents`.
func _nsComponents(_ c: DateComponents) -> NSDateComponents {
    let ns = NSDateComponents()
    ns.calendar = c.calendar
    if let era = c.era { ns.era = era }
    if let year = c.year { ns.year = year }
    if let month = c.month { ns.month = month }
    if let day = c.day { ns.day = day }
    return ns
}

// MARK: The contacts provider's records

extension CNContact {
    /// The contact the contacts app's picker handed back. For ContactsUI.
    @_spi(AndroidKit) public convenience init(picked: PickedContact) {
        var record = ContactRecord(identifier: picked.identifier, displayName: picked.displayName, namePrefix: picked.namePrefix,
                                   givenName: picked.givenName, middleName: picked.middleName, familyName: picked.familyName,
                                   nameSuffix: picked.nameSuffix, nickname: picked.nickname, organizationName: picked.organizationName,
                                   departmentName: picked.departmentName, jobTitle: picked.jobTitle, phoneNumbers: picked.phoneNumbers,
                                   emailAddresses: picked.emailAddresses, postalAddresses: picked.postalAddresses,
                                   urlAddresses: picked.urlAddresses)
        if record.givenName.isEmpty, record.familyName.isEmpty, record.organizationName.isEmpty {
            // Without READ_CONTACTS there is only the display name: split it at the last space.
            let parts = picked.displayName.split(separator: " ")
            if parts.count > 1 {
                record.givenName = parts.dropLast().joined(separator: " ")
                record.familyName = String(parts.last!)
            } else {
                record.givenName = picked.displayName
            }
        }
        self.init(record: record, keys: nil)
    }

    /// A contact from the provider's record, with the keys fetched (nil for all).
    convenience init(record r: ContactRecord, keys: Set<String>?) {
        self.init()
        _fill(from: r)
        _fetchedKeys = keys
    }

    func _fill(from r: ContactRecord) {
        _identifier = r.identifier
        _namePrefix = r.namePrefix
        _givenName = r.givenName
        _middleName = r.middleName
        _familyName = r.familyName
        _nameSuffix = r.nameSuffix
        _previousFamilyName = r.previousFamilyName
        _nickname = r.nickname
        _phoneticGivenName = r.phoneticGivenName
        _phoneticMiddleName = r.phoneticMiddleName
        _phoneticFamilyName = r.phoneticFamilyName
        _organizationName = r.organizationName
        _phoneticOrganizationName = r.phoneticOrganizationName
        _departmentName = r.departmentName
        _jobTitle = r.jobTitle
        _note = r.note
        // Android has no contact type: a contact with only an organization's name is one.
        let named = !(r.givenName.isEmpty && r.familyName.isEmpty && r.middleName.isEmpty)
        _contactType = !named && !r.organizationName.isEmpty ? .organization : .person
        _imageData = r.imageData.map { Data($0) }
        _thumbnailImageData = r.thumbnailImageData.map { Data($0) }
        _imageDataAvailable = r.hasImage || r.imageData != nil
        _phoneNumbers = r.phoneNumbers.map { CNLabeledValue(label: Self._label($0.label), value: CNPhoneNumber(stringValue: $0.value)) }
        _emailAddresses = r.emailAddresses.map { CNLabeledValue(label: Self._label($0.label), value: NSString(string: $0.value)) }
        _urlAddresses = r.urlAddresses.map { CNLabeledValue(label: Self._label($0.label), value: NSString(string: $0.value)) }
        _postalAddresses = r.postalAddresses.map { item in
            let address = CNMutablePostalAddress()
            address.street = item.value.street
            address.subLocality = item.value.subLocality
            address.city = item.value.city
            address.state = item.value.state
            address.postalCode = item.value.postalCode
            address.country = item.value.country
            return CNLabeledValue(label: Self._label(item.label), value: address)
        }
        _instantMessageAddresses = r.instantMessageAddresses.map {
            CNLabeledValue(label: Self._label($0.label), value: CNInstantMessageAddress(username: $0.value.username, service: $0.value.service))
        }
        _contactRelations = r.relations.map { CNLabeledValue(label: Self._relationLabel($0.label), value: CNContactRelation(name: $0.value)) }
        _birthday = r.birthday.flatMap(Self._dateComponents)
        _dates = r.dates.compactMap { item in
            Self._dateComponents(item.value).map { CNLabeledValue(label: Self._dateLabel(item.label), value: _nsComponents($0)) }
        }
        _containerIdentifier = r.containerIdentifier
        _groupIdentifiers = r.groupIdentifiers
    }

    /// The provider's record for the contact, with its labels as the provider names them.
    var _record: ContactRecord {
        ContactRecord(
            identifier: identifier, namePrefix: namePrefix, givenName: givenName, middleName: middleName, familyName: familyName,
            nameSuffix: nameSuffix, previousFamilyName: previousFamilyName, nickname: nickname, phoneticGivenName: phoneticGivenName,
            phoneticMiddleName: phoneticMiddleName, phoneticFamilyName: phoneticFamilyName, organizationName: organizationName,
            phoneticOrganizationName: phoneticOrganizationName, departmentName: departmentName, jobTitle: jobTitle, note: note,
            phoneNumbers: phoneNumbers.map { LabeledContactValue(label: Self._providerLabel($0.label), value: $0.value.stringValue) },
            emailAddresses: emailAddresses.map { LabeledContactValue(label: Self._providerLabel($0.label), value: String(describing: $0.value)) },
            postalAddresses: postalAddresses.map { item in
                let a = item.value
                return LabeledContactValue(label: Self._providerLabel(item.label),
                                           value: ContactPostalAddress(street: a.street, subLocality: a.subLocality, city: a.city, state: a.state,
                                                                       postalCode: a.postalCode, country: a.country))
            },
            urlAddresses: urlAddresses.map { LabeledContactValue(label: Self._providerLabel($0.label), value: String(describing: $0.value)) },
            instantMessageAddresses: instantMessageAddresses.map {
                LabeledContactValue(label: Self._providerLabel($0.label),
                                    value: ContactInstantMessage(username: $0.value.username, service: $0.value.service))
            },
            relations: contactRelations.map { LabeledContactValue(label: Self._providerRelationLabel($0.label), value: $0.value.name) },
            birthday: birthday.flatMap(Self._dateString),
            dates: dates.compactMap { item in
                Self._dateString(_components(item.value)).map {
                    LabeledContactValue(label: item.label == CNLabelDateAnniversary ? "anniversary" : Self._providerLabel(item.label), value: $0)
                }
            },
            imageData: imageData.map { [UInt8]($0) }, hasImage: imageDataAvailable, containerIdentifier: _containerIdentifier,
            groupIdentifiers: _groupIdentifiers)
    }

    private static let _providerLabels: [String: String] = [
        "home": CNLabelHome, "work": CNLabelWork, "other": CNLabelOther, "mobile": CNLabelPhoneNumberMobile,
        "main": CNLabelPhoneNumberMain, "homeFax": CNLabelPhoneNumberHomeFax, "workFax": CNLabelPhoneNumberWorkFax,
        "otherFax": CNLabelPhoneNumberOtherFax, "pager": CNLabelPhoneNumberPager, "homePage": CNLabelURLAddressHomePage,
    ]

    /// The Contacts label for one of the contacts provider's ("home", "mobile"…); a custom label as it is.
    static func _label(_ label: String?) -> String? {
        guard let label, !label.isEmpty else { return nil }
        return _providerLabels[label] ?? label
    }

    /// The provider's name for a Contacts label; a custom label as it is.
    static func _providerLabel(_ label: String?) -> String? {
        guard let label, !label.isEmpty else { return nil }
        if label == CNLabelPhoneNumberiPhone || label == CNLabelPhoneNumberAppleWatch { return "mobile" }
        if label == CNLabelSchool { return "other" }
        return _providerLabels.first(where: { $0.value == label })?.key ?? label
    }

    private static let _providerRelations: [String: String] = [
        "assistant": CNLabelContactRelationAssistant, "brother": CNLabelContactRelationBrother, "child": CNLabelContactRelationChild,
        "domesticPartner": CNLabelContactRelationPartner, "father": CNLabelContactRelationFather, "friend": CNLabelContactRelationFriend,
        "manager": CNLabelContactRelationManager, "mother": CNLabelContactRelationMother, "parent": CNLabelContactRelationParent,
        "partner": CNLabelContactRelationPartner, "sister": CNLabelContactRelationSister, "spouse": CNLabelContactRelationSpouse,
    ]

    /// A relation's Contacts label: the provider's types, and custom labels that name one of Contacts' relations.
    static func _relationLabel(_ label: String?) -> String? {
        guard let label, !label.isEmpty else { return nil }
        if let known = _providerRelations[label] { return known }
        return _relationLabels.first(where: { _localizedLabel($0) == label }) ?? label
    }

    /// The provider's type for a relation label, else the label's display name as a custom label.
    static func _providerRelationLabel(_ label: String?) -> String? {
        guard let label, !label.isEmpty else { return nil }
        if label == CNLabelContactRelationPartner { return "partner" }
        if let known = _providerRelations.first(where: { $0.value == label })?.key { return known }
        return _localizedLabel(label)
    }

    static func _dateLabel(_ label: String?) -> String? {
        label == "anniversary" ? CNLabelDateAnniversary : _label(label)
    }

    /// "yyyy-MM-dd", or "--MM-dd" without a year, as the provider stores dates.
    static func _dateComponents(_ text: String) -> DateComponents? {
        let parts = text.split(separator: "-").map(String.init)
        var components = DateComponents()
        components.calendar = Calendar(identifier: .gregorian)
        if text.hasPrefix("--"), parts.count >= 2, let month = Int(parts[0]), let day = Int(parts[1].prefix(2)) {
            components.month = month
            components.day = day
        } else if parts.count >= 3, let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2].prefix(2)) {
            components.year = year
            components.month = month
            components.day = day
        } else {
            return nil
        }
        return components
    }

    static func _dateString(_ c: DateComponents) -> String? {
        guard let month = c.month, let day = c.day else { return nil }
        let md = (month < 10 ? "0" : "") + "\(month)-" + (day < 10 ? "0" : "") + "\(day)"
        guard let year = c.year else { return "--" + md }
        return String(repeating: "0", count: max(0, 4 - String(year).count)) + "\(year)-" + md
    }
}
