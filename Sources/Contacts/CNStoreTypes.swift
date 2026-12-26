import Foundation

public let CNGroupIdentifierKey = "identifier"
public let CNGroupNameKey = "name"

/// A group of contacts (Android's `ContactsContract.Groups`). Immutable; `CNMutableGroup` is the one to build.
open class CNGroup: NSObject, NSCopying, NSMutableCopying, @unchecked Sendable {
    var _identifier = UUID().uuidString
    var _name = ""
    var _containerIdentifier = ""
    /// Not saved yet: the identifier is a temporary one, replaced by the provider's when saved.
    var _isNew = true

    public required override init() { super.init() }

    init(identifier: String, name: String, containerIdentifier: String) {
        _identifier = identifier
        _name = name
        _containerIdentifier = containerIdentifier
        _isNew = false
        super.init()
    }

    open var identifier: String { _identifier }
    open var name: String { _name }

    /// The groups with these identifiers.
    open class func predicateForGroups(withIdentifiers identifiers: [String]) -> NSPredicate {
        _CNPredicate(.groupIdentifiers(identifiers))
    }

    /// The groups in the container.
    open class func predicateForGroupsInContainer(withIdentifier containerIdentifier: String) -> NSPredicate {
        _CNPredicate(.groupsInContainer(containerIdentifier))
    }

    open override func isEqual(_ object: Any?) -> Bool { (object as? CNGroup)?.identifier == identifier }
    open override var hash: Int { identifier.hashValue }

    open func copy(with zone: NSZone? = nil) -> Any { _copy(as: CNGroup.self) }
    open func mutableCopy(with zone: NSZone? = nil) -> Any { _copy(as: CNMutableGroup.self) }

    private func _copy(as type: CNGroup.Type) -> CNGroup {
        let copy = type.init()
        copy._identifier = _identifier
        copy._name = _name
        copy._containerIdentifier = _containerIdentifier
        copy._isNew = _isNew
        return copy
    }

    open override var description: String { "<\(type(of: self)) identifier=\(identifier) name=\(name)>" }
}

/// A group to build.
open class CNMutableGroup: CNGroup, @unchecked Sendable {
    open override var name: String { get { _name } set { _name = newValue } }
}

public let CNContainerIdentifierKey = "identifier"
public let CNContainerNameKey = "name"
public let CNContainerTypeKey = "type"

/// What kind of account a container is.
public enum CNContainerType: Int, Sendable {
    case unassigned = 0
    /// The device's own contacts.
    case local = 1
    case exchange = 2
    case cardDAV = 3
}

/// An account contacts are in, or the device's own contacts ("local").
open class CNContainer: NSObject, NSCopying, @unchecked Sendable {
    open private(set) var identifier: String
    open private(set) var name: String
    open private(set) var type: CNContainerType

    init(identifier: String, name: String, type: CNContainerType) {
        self.identifier = identifier
        self.name = name
        self.type = type
        super.init()
    }

    open class func predicateForContainers(withIdentifiers identifiers: [String]) -> NSPredicate {
        _CNPredicate(.containerIdentifiers(identifiers))
    }

    /// The container the contact is in.
    open class func predicateForContainerOfContact(withIdentifier contactIdentifier: String) -> NSPredicate {
        _CNPredicate(.containerOfContact(contactIdentifier))
    }

    /// The container the group is in.
    open class func predicateForContainerOfGroup(withIdentifier groupIdentifier: String) -> NSPredicate {
        _CNPredicate(.containerOfGroup(groupIdentifier))
    }

    open override func isEqual(_ object: Any?) -> Bool { (object as? CNContainer)?.identifier == identifier }
    open override var hash: Int { identifier.hashValue }
    open func copy(with zone: NSZone? = nil) -> Any { self }
    open override var description: String { "<CNContainer identifier=\(identifier) name=\(name) type=\(type)>" }
}

// MARK: Predicates

/// One of Contacts' predicates: the store hands what it asks for to the contacts provider. Evaluated on its own,
/// it matches contacts (groups, containers) the way the provider would, as closely as Swift can tell.
final class _CNPredicate: NSPredicate {
    enum Kind {
        case contactIdentifiers([String])
        case name(String)
        case phoneNumber(String)
        case emailAddress(String)
        case contactsInGroup(String)
        case contactsInContainer(String)
        case groupIdentifiers([String])
        case groupsInContainer(String)
        case containerIdentifiers([String])
        case containerOfContact(String)
        case containerOfGroup(String)
    }

    let kind: Kind

    init(_ kind: Kind) {
        self.kind = kind
        super.init(block: { object, _ in _CNPredicate.matches(kind, object) })
    }

    required init?(coder: NSCoder) { nil }

    static func digits(_ text: String) -> String { String(text.filter(\.isNumber)) }

    static func matches(_ kind: Kind, _ object: Any?) -> Bool {
        switch (kind, object) {
        case let (.contactIdentifiers(ids), c as CNContact): return ids.contains(c.identifier)
        case let (.name(name), c as CNContact):
            let full = [c.namePrefix, c.givenName, c.middleName, c.familyName, c.nameSuffix, c.nickname, c.organizationName]
                .filter { !$0.isEmpty }.joined(separator: " ")
            return !name.isEmpty && full.range(of: name, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        case let (.phoneNumber(number), c as CNContact):
            let wanted = digits(number)
            return !wanted.isEmpty && c.phoneNumbers.contains { item in
                let have = digits(item.value.stringValue)
                // The provider's lookup matches the last digits, ignoring country and trunk prefixes.
                return have.hasSuffix(wanted) || wanted.hasSuffix(have) && have.count >= 7
            }
        case let (.emailAddress(email), c as CNContact):
            return c.emailAddresses.contains { String(describing: $0.value).caseInsensitiveCompare(email) == .orderedSame }
        case let (.contactsInGroup(group), c as CNContact): return c._groupIdentifiers.contains(group)
        case let (.contactsInContainer(container), c as CNContact): return c._containerIdentifier == container
        case let (.groupIdentifiers(ids), g as CNGroup): return ids.contains(g.identifier)
        case let (.groupsInContainer(container), g as CNGroup): return g._containerIdentifier == container
        case let (.containerIdentifiers(ids), c as CNContainer): return ids.contains(c.identifier)
        default: return false
        }
    }

    override var predicateFormat: String {
        switch kind {
        case .contactIdentifiers(let ids): return "identifier IN \(ids)"
        case .name(let name): return "name MATCHES \"\(name)\""
        case .phoneNumber(let number): return "phoneNumbers MATCHES \"\(number)\""
        case .emailAddress(let email): return "emailAddresses CONTAINS \"\(email)\""
        case .contactsInGroup(let id): return "group == \"\(id)\""
        case .contactsInContainer(let id), .groupsInContainer(let id): return "container == \"\(id)\""
        case .groupIdentifiers(let ids), .containerIdentifiers(let ids): return "identifier IN \(ids)"
        case .containerOfContact(let id): return "container OF contact \"\(id)\""
        case .containerOfGroup(let id): return "container OF group \"\(id)\""
        }
    }
}

extension CNContact {
    /// The contacts whose name (any part, the nickname or the organization) contains the text.
    public class func predicateForContacts(matchingName name: String) -> NSPredicate { _CNPredicate(.name(name)) }

    public class func predicateForContacts(matchingEmailAddress emailAddress: String) -> NSPredicate {
        _CNPredicate(.emailAddress(emailAddress))
    }

    /// The contacts with the number, however it's formatted.
    public class func predicateForContacts(matching phoneNumber: CNPhoneNumber) -> NSPredicate {
        _CNPredicate(.phoneNumber(phoneNumber.stringValue))
    }

    public class func predicateForContacts(withIdentifiers identifiers: [String]) -> NSPredicate {
        _CNPredicate(.contactIdentifiers(identifiers))
    }

    public class func predicateForContactsInGroup(withIdentifier groupIdentifier: String) -> NSPredicate {
        _CNPredicate(.contactsInGroup(groupIdentifier))
    }

    public class func predicateForContactsInContainer(withIdentifier containerIdentifier: String) -> NSPredicate {
        _CNPredicate(.contactsInContainer(containerIdentifier))
    }
}

// MARK: Requests and results

/// The base of Contacts' fetch requests.
open class CNFetchRequest: NSObject, @unchecked Sendable {
    override init() { super.init() }
}

/// What `CNContactStore.enumerateContacts(with:usingBlock:)` reads.
open class CNContactFetchRequest: CNFetchRequest, @unchecked Sendable {
    /// A predicate from `CNContact`'s `predicateFor...` methods, or any block predicate (run on every contact).
    open var predicate: NSPredicate?
    open var keysToFetch: [any CNKeyDescriptor]
    /// Hand out `CNMutableContact`s.
    open var mutableObjects = false
    /// Android's contacts are always unified.
    open var unifyResults = true
    open var sortOrder = CNContactSortOrder.none

    public init(keysToFetch: [any CNKeyDescriptor]) {
        self.keysToFetch = keysToFetch
        super.init()
    }
}

/// A fetch's value with the store's change token at the time.
open class CNFetchResult<ValueType: AnyObject>: NSObject, @unchecked Sendable {
    open private(set) var value: ValueType
    open private(set) var currentHistoryToken: Data

    init(value: ValueType, currentHistoryToken: Data) {
        self.value = value
        self.currentHistoryToken = currentHistoryToken
        super.init()
    }
}

/// Changes to save together with `CNContactStore.execute(_:)`.
open class CNSaveRequest: NSObject, @unchecked Sendable {
    enum Change {
        case addContact(CNMutableContact, String?)
        case updateContact(CNMutableContact)
        case deleteContact(CNMutableContact)
        case addGroup(CNMutableGroup, String?)
        case updateGroup(CNMutableGroup)
        case deleteGroup(CNMutableGroup)
        case addMember(CNContact, CNGroup)
        case removeMember(CNContact, CNGroup)
    }

    var _changes: [Change] = []

    /// Kept for the API: Android's provider doesn't record who made a change.
    open var transactionAuthor: String?
    /// Reads each added or updated contact back after saving (always done here).
    open var shouldRefetchContacts = true

    public override init() { super.init() }

    /// Adds the contact to the container (the default one for nil).
    open func add(_ contact: CNMutableContact, toContainerWithIdentifier identifier: String?) {
        _changes.append(.addContact(contact, identifier))
    }

    open func update(_ contact: CNMutableContact) { _changes.append(.updateContact(contact)) }
    open func delete(_ contact: CNMutableContact) { _changes.append(.deleteContact(contact)) }

    open func add(_ group: CNMutableGroup, toContainerWithIdentifier identifier: String?) {
        _changes.append(.addGroup(group, identifier))
    }

    open func update(_ group: CNMutableGroup) { _changes.append(.updateGroup(group)) }
    open func delete(_ group: CNMutableGroup) { _changes.append(.deleteGroup(group)) }
    open func addMember(_ contact: CNContact, to group: CNGroup) { _changes.append(.addMember(contact, group)) }
    open func removeMember(_ contact: CNContact, from group: CNGroup) { _changes.append(.removeMember(contact, group)) }
}

// MARK: Change history

/// What a change history fetch asks for. Android's contacts provider keeps no change history, so nothing reads
/// these requests; the types are here for code that builds them.
open class CNChangeHistoryFetchRequest: CNFetchRequest, @unchecked Sendable {
    open var startingToken: Data?
    open var additionalContactKeyDescriptors: [any CNKeyDescriptor]?
    open var shouldUnifyResults = true
    open var mutableObjects = false
    open var includeGroupChanges = false
    open var excludedTransactionAuthors: [String]?

    public override init() { super.init() }
}

/// Visits change history events by their kind.
public protocol CNChangeHistoryEventVisitor: NSObjectProtocol {
    func visit(_ event: CNChangeHistoryDropEverythingEvent)
    func visit(_ event: CNChangeHistoryAddContactEvent)
    func visit(_ event: CNChangeHistoryUpdateContactEvent)
    func visit(_ event: CNChangeHistoryDeleteContactEvent)
    func visit(_ event: CNChangeHistoryAddGroupEvent)
    func visit(_ event: CNChangeHistoryUpdateGroupEvent)
    func visit(_ event: CNChangeHistoryDeleteGroupEvent)
    func visitAddMember(_ event: CNChangeHistoryAddMemberToGroupEvent)
    func visitRemoveMember(_ event: CNChangeHistoryRemoveMemberFromGroupEvent)
    func visitAddSubgroup(_ event: CNChangeHistoryAddSubgroupToGroupEvent)
    func visitRemoveSubgroup(_ event: CNChangeHistoryRemoveSubgroupFromGroupEvent)
}

// The group visits are optional on iOS: they do nothing unless a visitor implements them.
extension CNChangeHistoryEventVisitor {
    public func visit(_ event: CNChangeHistoryAddGroupEvent) {}
    public func visit(_ event: CNChangeHistoryUpdateGroupEvent) {}
    public func visit(_ event: CNChangeHistoryDeleteGroupEvent) {}
    public func visitAddMember(_ event: CNChangeHistoryAddMemberToGroupEvent) {}
    public func visitRemoveMember(_ event: CNChangeHistoryRemoveMemberFromGroupEvent) {}
    public func visitAddSubgroup(_ event: CNChangeHistoryAddSubgroupToGroupEvent) {}
    public func visitRemoveSubgroup(_ event: CNChangeHistoryRemoveSubgroupFromGroupEvent) {}
}

/// A change to the contacts.
open class CNChangeHistoryEvent: NSObject, NSCopying, @unchecked Sendable {
    override init() { super.init() }
    /// Calls the visitor's method for the event's kind.
    open func accept(_ visitor: any CNChangeHistoryEventVisitor) {}
    open func copy(with zone: NSZone? = nil) -> Any { self }
}

/// Everything changed: fetch all contacts again.
open class CNChangeHistoryDropEverythingEvent: CNChangeHistoryEvent, @unchecked Sendable {
    override init() { super.init() }
    open override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visit(self) }
}

open class CNChangeHistoryAddContactEvent: CNChangeHistoryEvent, @unchecked Sendable {
    open private(set) var contact: CNContact
    open private(set) var containerIdentifier: String?

    init(contact: CNContact, containerIdentifier: String?) {
        self.contact = contact
        self.containerIdentifier = containerIdentifier
        super.init()
    }

    open override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visit(self) }
}

open class CNChangeHistoryUpdateContactEvent: CNChangeHistoryEvent, @unchecked Sendable {
    open private(set) var contact: CNContact

    init(contact: CNContact) {
        self.contact = contact
        super.init()
    }

    open override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visit(self) }
}

open class CNChangeHistoryDeleteContactEvent: CNChangeHistoryEvent, @unchecked Sendable {
    open private(set) var contactIdentifier: String

    init(contactIdentifier: String) {
        self.contactIdentifier = contactIdentifier
        super.init()
    }

    open override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visit(self) }
}

open class CNChangeHistoryAddGroupEvent: CNChangeHistoryEvent, @unchecked Sendable {
    open private(set) var group: CNGroup
    open private(set) var containerIdentifier: String

    init(group: CNGroup, containerIdentifier: String) {
        self.group = group
        self.containerIdentifier = containerIdentifier
        super.init()
    }

    open override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visit(self) }
}

open class CNChangeHistoryUpdateGroupEvent: CNChangeHistoryEvent, @unchecked Sendable {
    open private(set) var group: CNGroup

    init(group: CNGroup) {
        self.group = group
        super.init()
    }

    open override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visit(self) }
}

open class CNChangeHistoryDeleteGroupEvent: CNChangeHistoryEvent, @unchecked Sendable {
    open private(set) var groupIdentifier: String

    init(groupIdentifier: String) {
        self.groupIdentifier = groupIdentifier
        super.init()
    }

    open override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visit(self) }
}

open class CNChangeHistoryAddMemberToGroupEvent: CNChangeHistoryEvent, @unchecked Sendable {
    open private(set) var member: CNContact
    open private(set) var group: CNGroup

    init(member: CNContact, group: CNGroup) {
        self.member = member
        self.group = group
        super.init()
    }

    open override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visitAddMember(self) }
}

open class CNChangeHistoryRemoveMemberFromGroupEvent: CNChangeHistoryEvent, @unchecked Sendable {
    open private(set) var member: CNContact
    open private(set) var group: CNGroup

    init(member: CNContact, group: CNGroup) {
        self.member = member
        self.group = group
        super.init()
    }

    open override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visitRemoveMember(self) }
}

open class CNChangeHistoryAddSubgroupToGroupEvent: CNChangeHistoryEvent, @unchecked Sendable {
    open private(set) var subgroup: CNGroup
    open private(set) var group: CNGroup

    init(subgroup: CNGroup, group: CNGroup) {
        self.subgroup = subgroup
        self.group = group
        super.init()
    }

    open override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visitAddSubgroup(self) }
}

open class CNChangeHistoryRemoveSubgroupFromGroupEvent: CNChangeHistoryEvent, @unchecked Sendable {
    open private(set) var subgroup: CNGroup
    open private(set) var group: CNGroup

    init(subgroup: CNGroup, group: CNGroup) {
        self.subgroup = subgroup
        self.group = group
        super.init()
    }

    open override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visitRemoveSubgroup(self) }
}
