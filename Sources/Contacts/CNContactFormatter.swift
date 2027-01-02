import Foundation

/// Which name a formatter writes.
public enum CNContactFormatterStyle: Int, Sendable {
    case fullName = 0
    case phoneticFullName = 1
}

/// The order of the given and family names.
public enum CNContactDisplayNameOrder: Int, Sendable {
    case userDefault = 0
    case givenNameFirst = 1
    case familyNameFirst = 2
}

/// In an attributed name, the contact property (`CNContactGivenNameKey`…) a run of text comes from.
public let CNContactPropertyAttribute = "contactProperty"

/// Writes a contact's name. Names written in Chinese, Japanese or Korean script put the family name first, with no
/// space; others put the given name first. A contact with no name gives its organization's name.
open class CNContactFormatter: Formatter, @unchecked Sendable {
    open var style: CNContactFormatterStyle = .fullName

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    private static let nameKeys = [CNContactNamePrefixKey, CNContactGivenNameKey, CNContactMiddleNameKey, CNContactFamilyNameKey,
                                   CNContactNameSuffixKey, CNContactOrganizationNameKey, CNContactTypeKey]
    private static let phoneticKeys = [CNContactPhoneticGivenNameKey, CNContactPhoneticMiddleNameKey, CNContactPhoneticFamilyNameKey,
                                       CNContactPhoneticOrganizationNameKey]

    /// The keys a fetched contact needs for the style.
    open class func descriptorForRequiredKeys(for style: CNContactFormatterStyle) -> any CNKeyDescriptor {
        _CNKeyList(style == .fullName ? nameKeys : phoneticKeys)
    }

    open class var descriptorForRequiredKeysForNameOrder: any CNKeyDescriptor {
        _CNKeyList([CNContactGivenNameKey, CNContactFamilyNameKey])
    }

    open class var descriptorForRequiredKeysForDelimiter: any CNKeyDescriptor {
        _CNKeyList([CNContactGivenNameKey, CNContactFamilyNameKey, CNContactMiddleNameKey])
    }

    /// The parts of the name in order, each with its key; empty parts left out.
    private static func parts(_ contact: CNContact, _ style: CNContactFormatterStyle) -> [(key: String, text: String)] {
        let familyFirst = nameOrder(for: contact) == .familyNameFirst
        var parts: [(String, String)]
        switch style {
        case .fullName:
            if contact.contactType == .organization { return [(CNContactOrganizationNameKey, contact.organizationName)].filter { !$0.1.isEmpty } }
            let given = (CNContactGivenNameKey, contact.givenName), middle = (CNContactMiddleNameKey, contact.middleName)
            let family = (CNContactFamilyNameKey, contact.familyName)
            parts = [(CNContactNamePrefixKey, contact.namePrefix)] + (familyFirst ? [family, given, middle] : [given, middle, family])
                + [(CNContactNameSuffixKey, contact.nameSuffix)]
            if parts.allSatisfy({ $0.1.isEmpty }) { parts = [(CNContactOrganizationNameKey, contact.organizationName)] }
        case .phoneticFullName:
            let given = (CNContactPhoneticGivenNameKey, contact.phoneticGivenName)
            let middle = (CNContactPhoneticMiddleNameKey, contact.phoneticMiddleName)
            let family = (CNContactPhoneticFamilyNameKey, contact.phoneticFamilyName)
            parts = familyFirst ? [family, given, middle] : [given, middle, family]
            if parts.allSatisfy({ $0.1.isEmpty }) { parts = [(CNContactPhoneticOrganizationNameKey, contact.phoneticOrganizationName)] }
        }
        return parts.filter { !$0.1.isEmpty }.map { (key: $0.0, text: $0.1) }
    }

    /// The name, or nil when the contact has none for the style.
    open class func string(from contact: CNContact, style: CNContactFormatterStyle) -> String? {
        let parts = parts(contact, style)
        return parts.isEmpty ? nil : parts.map(\.text).joined(separator: delimiter(for: contact))
    }

    /// The name with `CNContactPropertyAttribute` on each part, and the attributes given on all of it.
    open class func attributedString(from contact: CNContact, style: CNContactFormatterStyle,
                                     defaultAttributes attributes: [AnyHashable: Any]? = nil) -> NSAttributedString? {
        let parts = parts(contact, style)
        guard !parts.isEmpty else { return nil }
        let base = _attributes(attributes)
        let result = NSMutableAttributedString(string: "")
        let delimiter = delimiter(for: contact)
        for (i, part) in parts.enumerated() {
            if i > 0 { result.append(NSAttributedString(string: delimiter, attributes: base)) }
            var own = base
            own[NSAttributedString.Key(CNContactPropertyAttribute)] = part.key
            result.append(NSAttributedString(string: part.text, attributes: own))
        }
        return result
    }

    /// Family name first for names in Chinese, Japanese or Korean script, else given name first.
    open class func nameOrder(for contact: CNContact) -> CNContactDisplayNameOrder {
        _isEastAsian(contact.familyName + contact.givenName) ? .familyNameFirst : .givenNameFirst
    }

    /// No space between the names in Chinese, Japanese or Korean script, else a space.
    open class func delimiter(for contact: CNContact) -> String {
        _isEastAsian(contact.familyName + contact.givenName + contact.middleName) ? "" : " "
    }

    open func string(from contact: CNContact) -> String? { Self.string(from: contact, style: style) }

    open func attributedString(from contact: CNContact, defaultAttributes attributes: [AnyHashable: Any]? = nil) -> NSAttributedString? {
        Self.attributedString(from: contact, style: style, defaultAttributes: attributes)
    }

    open override func string(for obj: Any?) -> String? {
        (obj as? CNContact).flatMap { string(from: $0) }
    }
}

/// Text in Han, Hiragana, Katakana or Hangul.
func _isEastAsian(_ text: String) -> Bool {
    text.unicodeScalars.contains { s in
        switch s.value {
        case 0x1100...0x11FF, 0x3040...0x30FF, 0x3130...0x318F, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xAC00...0xD7AF, 0xF900...0xFAFF,
             0x20000...0x2FFFF: return true
        default: return false
        }
    }
}

/// Attributes given as `[AnyHashable: Any]`, with `String` or `NSAttributedString.Key` keys.
func _attributes(_ attributes: [AnyHashable: Any]?) -> [NSAttributedString.Key: Any] {
    var result: [NSAttributedString.Key: Any] = [:]
    for (key, value) in attributes ?? [:] {
        if let key = key.base as? NSAttributedString.Key { result[key] = value } else if let key = key.base as? String { result[NSAttributedString.Key(key)] = value }
    }
    return result
}
