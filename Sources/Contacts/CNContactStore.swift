import Foundation
import UIKitPlatform

/// What a contact store holds.
public enum CNEntityType: Int, Sendable {
    case contacts = 0
}

/// Whether the app may read the user's contacts.
public enum CNAuthorizationStatus: Int, Sendable {
    case notDetermined = 0
    case restricted = 1
    case denied = 2
    case authorized = 3
    case limited = 4
}

public let CNErrorDomain = "CNErrorDomain"
public let CNErrorUserInfoAffectedRecordsKey = "CNInvalidRecords"
public let CNErrorUserInfoAffectedRecordIdentifiersKey = "CNInvalidRecordIdentifiers"
public let CNErrorUserInfoValidationErrorsKey = "CNValidationErrors"
public let CNErrorUserInfoKeyPathsKey = "CNKeyPaths"

/// Why a contacts call failed.
public struct CNError: CustomNSError, Hashable, @unchecked Sendable {
    public enum Code: Int, Sendable {
        case communicationError = 1
        case dataAccessError = 2
        case authorizationDenied = 100
        case noAccessableWritableContainers = 101
        case unauthorizedKeys = 102
        case featureDisabledByUser = 103
        case featureNotAvailable = 104
        case recordDoesNotExist = 200
        case insertedRecordAlreadyExists = 201
        case containmentCycle = 202
        case containmentScope = 203
        case parentRecordDoesNotExist = 204
        case recordIdentifierInvalid = 205
        case recordNotWritable = 206
        case parentContainerNotWritable = 207
        case validationMultipleErrors = 300
        case validationTypeMismatch = 301
        case validationConfigurationError = 302
        case predicateInvalid = 400
        case policyViolation = 500
        case clientIdentifierInvalid = 600
        case clientIdentifierDoesNotExist = 601
        case clientIdentifierCollision = 602
        case changeHistoryExpired = 603
        case changeHistoryInvalidAnchor = 604
        case changeHistoryInvalidFetchRequest = 605
        case vCardMalformed = 700
        case vCardSummarizationError = 701
    }

    public let code: Code
    public let userInfo: [String: Any]

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        self.code = code
        self.userInfo = userInfo
    }

    public static var errorDomain: String { CNErrorDomain }
    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { userInfo }

    public static func == (lhs: CNError, rhs: CNError) -> Bool { lhs.code == rhs.code }
    public func hash(into hasher: inout Hasher) { hasher.combine(code) }

    /// The records the error is about.
    public var affectedRecords: [AnyObject]? { userInfo[CNErrorUserInfoAffectedRecordsKey] as? [AnyObject] }
    /// The identifiers of the records the error is about.
    public var affectedRecordIdentifiers: [String]? { userInfo[CNErrorUserInfoAffectedRecordIdentifiersKey] as? [String] }
    /// The properties the error is about.
    public var keyPaths: [String]? { userInfo[CNErrorUserInfoKeyPathsKey] as? [String] }

    public static var communicationError: Code { .communicationError }
    public static var dataAccessError: Code { .dataAccessError }
    public static var authorizationDenied: Code { .authorizationDenied }
    public static var noAccessableWritableContainers: Code { .noAccessableWritableContainers }
    public static var unauthorizedKeys: Code { .unauthorizedKeys }
    public static var featureDisabledByUser: Code { .featureDisabledByUser }
    public static var featureNotAvailable: Code { .featureNotAvailable }
    public static var recordDoesNotExist: Code { .recordDoesNotExist }
    public static var insertedRecordAlreadyExists: Code { .insertedRecordAlreadyExists }
    public static var containmentCycle: Code { .containmentCycle }
    public static var containmentScope: Code { .containmentScope }
    public static var parentRecordDoesNotExist: Code { .parentRecordDoesNotExist }
    public static var recordIdentifierInvalid: Code { .recordIdentifierInvalid }
    public static var recordNotWritable: Code { .recordNotWritable }
    public static var parentContainerNotWritable: Code { .parentContainerNotWritable }
    public static var validationMultipleErrors: Code { .validationMultipleErrors }
    public static var validationTypeMismatch: Code { .validationTypeMismatch }
    public static var validationConfigurationError: Code { .validationConfigurationError }
    public static var predicateInvalid: Code { .predicateInvalid }
    public static var policyViolation: Code { .policyViolation }
    public static var clientIdentifierInvalid: Code { .clientIdentifierInvalid }
    public static var clientIdentifierDoesNotExist: Code { .clientIdentifierDoesNotExist }
    public static var clientIdentifierCollision: Code { .clientIdentifierCollision }
    public static var changeHistoryExpired: Code { .changeHistoryExpired }
    public static var changeHistoryInvalidAnchor: Code { .changeHistoryInvalidAnchor }
    public static var changeHistoryInvalidFetchRequest: Code { .changeHistoryInvalidFetchRequest }
    public static var vCardMalformed: Code { .vCardMalformed }
    public static var vCardSummarizationError: Code { .vCardSummarizationError }
}

extension NSNotification.Name {
    /// Posted (on the main queue) after this app saves changes with `CNContactStore.execute(_:)`.
    public static let CNContactStoreDidChange = NSNotification.Name("CNContactStoreDidChangeNotification")
}

/// The user's contacts: Android's contacts provider (`ContactsContract`), read with `READ_CONTACTS` and written with
/// `WRITE_CONTACTS` (declare both in the manifest). Every call runs on the calling thread and blocks it; call the
/// fetches and `execute(_:)` off the main thread, as on iOS.
open class CNContactStore: NSObject, @unchecked Sendable {
    public override init() { super.init() }

    /// `READ_CONTACTS`'s state. `.restricted` without the platform's services (no Android activity or Java
    /// helpers). Android doesn't say whether a permission it no longer asks for was denied for good, so that is
    /// `.notDetermined`, and asking again ends at once, denied.
    open class func authorizationStatus(for entityType: CNEntityType) -> CNAuthorizationStatus {
        guard let services = SystemAppServicesOverride.current else { return .restricted }
        switch services.permissionState([RuntimePermission.readContacts]) {
        case .granted: return .authorized
        case .denied: return .denied
        case .notDetermined: return .notDetermined
        }
    }

    /// Asks for `READ_CONTACTS` and `WRITE_CONTACTS` together (a manifest without `WRITE_CONTACTS` gets read-only
    /// access). The completion runs on the main thread: granted when the app may read, else with
    /// `CNError.authorizationDenied`.
    open func requestAccess(for entityType: CNEntityType, completionHandler: @escaping @Sendable (Bool, (any Error)?) -> Void) {
        let denied = CNError(.authorizationDenied)
        guard let services = SystemAppServicesOverride.current else {
            DispatchQueue.main.async { completionHandler(false, denied) }
            return
        }
        let started = services.requestPermissions([RuntimePermission.readContacts, RuntimePermission.writeContacts]) { _ in
            let granted = services.permissionState([RuntimePermission.readContacts]) == .granted
            completionHandler(granted, granted ? nil : denied)
        }
        if !started { DispatchQueue.main.async { completionHandler(false, denied) } }
    }

    /// Asks for access; returns whether it was granted, or throws `CNError.authorizationDenied`.
    open func requestAccess(for entityType: CNEntityType) async throws -> Bool {
        let granted: Bool = await withCheckedContinuation { continuation in
            requestAccess(for: entityType) { granted, _ in continuation.resume(returning: granted) }
        }
        if !granted { throw CNError(.authorizationDenied) }
        return true
    }

    // MARK: The provider

    private static func provider() throws -> any ContactsProviderServices {
        guard let provider = ContactsProviderOverride.current else {
            throw CNError(.communicationError, userInfo: [NSLocalizedDescriptionKey: "The contacts provider isn't available"])
        }
        return provider
    }

    private static func error(_ failure: ContactsProviderError) -> CNError {
        switch failure {
        case .notAuthorized: return CNError(.authorizationDenied)
        case .noSuchRecord(let id): return CNError(.recordDoesNotExist, userInfo: [CNErrorUserInfoAffectedRecordIdentifiersKey: [id]])
        case .failed(let message): return CNError(.dataAccessError, userInfo: [NSLocalizedDescriptionKey: message])
        }
    }

    private static func value<T>(_ result: Result<T, ContactsProviderError>) throws -> T {
        switch result {
        case .success(let value): return value
        case .failure(let failure): throw error(failure)
        }
    }

    /// The contacts the predicate matches: Contacts' predicates go to the provider, any other block predicate runs
    /// over every contact.
    private func records(_ predicate: NSPredicate?, keys: Set<String>) throws -> [CNContact] {
        let provider = try Self.provider()
        let images = keys.contains(CNContactImageDataKey) || keys.contains(CNContactThumbnailImageDataKey)
        var query = ContactQuery(includeImages: images)
        var filter: NSPredicate?
        switch (predicate as? _CNPredicate)?.kind {
        case .contactIdentifiers(let ids)?:
            if ids.isEmpty { return [] }
            query.identifiers = ids
        case .name(let name)?: query.name = name
        case .phoneNumber(let number)?: query.phoneNumber = number
        case .emailAddress(let email)?: query.emailAddress = email
        case .contactsInGroup(let id)?: query.groupIdentifier = id
        case .contactsInContainer(let id)?: query.containerIdentifier = id
        case .some:
            throw CNError(.predicateInvalid, userInfo: [NSLocalizedDescriptionKey: "Not a predicate for contacts"])
        case nil: filter = predicate
        }
        let contacts = try Self.value(provider.contacts(matching: query)).map { CNContact(record: $0, keys: keys) }
        guard let filter else { return contacts }
        return contacts.filter { filter.evaluate(with: $0) }
    }

    // MARK: Fetching

    /// The contacts the predicate matches (one of `CNContact`'s `predicateFor...`, or a block predicate), with
    /// the keys fetched. The photo is read only when `CNContactImageDataKey` or `CNContactThumbnailImageDataKey` is
    /// asked for.
    open func unifiedContacts(matching predicate: NSPredicate, keysToFetch keys: [any CNKeyDescriptor]) throws -> [CNContact] {
        try records(predicate, keys: _keys(keys))
    }

    /// The contact with this identifier, or `CNError.recordDoesNotExist`.
    open func unifiedContact(withIdentifier identifier: String, keysToFetch keys: [any CNKeyDescriptor]) throws -> CNContact {
        guard let contact = try records(CNContact.predicateForContacts(withIdentifiers: [identifier]), keys: _keys(keys)).first else {
            throw CNError(.recordDoesNotExist, userInfo: [CNErrorUserInfoAffectedRecordIdentifiersKey: [identifier]])
        }
        return contact
    }

    /// Calls the block with each contact the request finds, in its sort order, until the block stops it.
    open func enumerateContacts(with fetchRequest: CNContactFetchRequest, usingBlock block: (CNContact, UnsafeMutablePointer<ObjCBool>) -> Void) throws {
        var contacts = try records(fetchRequest.predicate, keys: _keys(fetchRequest.keysToFetch))
        switch fetchRequest.sortOrder {
        case .none: break
        case .userDefault:
            let order = CNContactsUserDefaults.shared().sortOrder
            contacts.sort { _compare($0, $1, order) == .orderedAscending }
        case .givenName, .familyName: contacts.sort { _compare($0, $1, fetchRequest.sortOrder) == .orderedAscending }
        }
        var stop = ObjCBool(false)
        for contact in contacts {
            block(fetchRequest.mutableObjects ? CNMutableContact(copying: contact) : contact, &stop)
            if stop.boolValue { break }
        }
    }

    /// The groups the predicate matches (`CNGroup`'s predicates, or nil for all).
    open func groups(matching predicate: NSPredicate?) throws -> [CNGroup] {
        let groups = try Self.value(Self.provider().groups()).map {
            CNGroup(identifier: $0.identifier, name: $0.name, containerIdentifier: $0.containerIdentifier)
        }
        guard let predicate else { return groups }
        return groups.filter { predicate.evaluate(with: $0) }
    }

    /// The containers the predicate matches (`CNContainer`'s predicates, or nil for all): the device's own
    /// contacts ("local") and each account that has contacts.
    open func containers(matching predicate: NSPredicate?) throws -> [CNContainer] {
        let provider = try Self.provider()
        let containers = try Self.value(provider.containers()).map { record -> CNContainer in
            let type: CNContainerType
            switch record.kind {
            case .local: type = .local
            case .exchange: type = .exchange
            case .cardDAV: type = .cardDAV
            case .other: type = .unassigned
            }
            return CNContainer(identifier: record.identifier, name: record.name, type: type)
        }
        switch (predicate as? _CNPredicate)?.kind {
        case .containerOfContact(let id)?:
            guard let contact = try records(CNContact.predicateForContacts(withIdentifiers: [id]), keys: []).first else { return [] }
            return containers.filter { $0.identifier == contact._containerIdentifier }
        case .containerOfGroup(let id)?:
            guard let group = try groups(matching: nil).first(where: { $0.identifier == id }) else { return [] }
            return containers.filter { $0.identifier == group._containerIdentifier }
        default:
            guard let predicate else { return containers }
            return containers.filter { predicate.evaluate(with: $0) }
        }
    }

    /// The container new contacts and groups go to: the first account that syncs over CardDAV (a Google account),
    /// else the device's own contacts ("local").
    open func defaultContainerIdentifier() -> String {
        ContactsProviderOverride.current?.defaultContainerIdentifier() ?? "local"
    }

    /// Changes whenever the contacts do (made from the latest change's time); nil without access.
    open var currentHistoryToken: Data? {
        ContactsProviderOverride.current?.changeStamp().map { Data($0.utf8) }
    }

    // MARK: Saving

    /// Saves the request's changes in one batch (needs `WRITE_CONTACTS`). Added contacts and groups get the
    /// provider's identifiers, and added and updated contacts are read back. Posts `CNContactStoreDidChange`.
    open func execute(_ saveRequest: CNSaveRequest) throws {
        let provider = try Self.provider()
        var changes: [ContactChange] = []
        var added: [String: AnyObject] = [:]
        for change in saveRequest._changes {
            switch change {
            case let .addContact(contact, container):
                let temporary = "new-contact-\(UUID().uuidString)"
                added[temporary] = contact
                var record = contact._record
                record.identifier = ""
                changes.append(.addContact(record, temporaryIdentifier: temporary, containerIdentifier: container))
                contact._identifier = temporary
            case .updateContact(let contact): changes.append(.updateContact(contact._record))
            case .deleteContact(let contact): changes.append(.deleteContact(identifier: contact.identifier))
            case let .addGroup(group, container):
                let temporary = "new-group-\(UUID().uuidString)"
                added[temporary] = group
                group._identifier = temporary
                changes.append(.addGroup(name: group.name, temporaryIdentifier: temporary, containerIdentifier: container))
            case .updateGroup(let group): changes.append(.updateGroup(identifier: group.identifier, name: group.name))
            case .deleteGroup(let group): changes.append(.deleteGroup(identifier: group.identifier))
            case let .addMember(contact, group):
                changes.append(.addMember(contactIdentifier: contact.identifier, groupIdentifier: group.identifier))
            case let .removeMember(contact, group):
                changes.append(.removeMember(contactIdentifier: contact.identifier, groupIdentifier: group.identifier))
            }
        }
        guard !changes.isEmpty else { return }
        let ids: [String: String]
        do {
            ids = try Self.value(provider.save(changes))
        } catch {
            // Nothing was saved: the new objects get fresh identifiers of their own again.
            for object in added.values {
                if let contact = object as? CNContact { contact._identifier = UUID().uuidString }
                if let group = object as? CNGroup { group._identifier = UUID().uuidString }
            }
            throw error
        }
        for (temporary, object) in added {
            guard let id = ids[temporary] else { continue }
            if let contact = object as? CNContact { contact._identifier = id }
            if let group = object as? CNGroup {
                group._identifier = id
                group._isNew = false
            }
        }
        // Read the saved contacts back, as iOS does, so they have what the provider made of them.
        var saved: [CNMutableContact] = []
        for change in saveRequest._changes {
            if case .addContact(let contact, _) = change { saved.append(contact) }
            if case .updateContact(let contact) = change { saved.append(contact) }
        }
        if saveRequest.shouldRefetchContacts, !saved.isEmpty,
           case .success(let records) = provider.contacts(matching: ContactQuery(identifiers: saved.map(\.identifier), includeImages: true)) {
            for contact in saved {
                guard let record = records.first(where: { $0.identifier == contact.identifier }) else { continue }
                let social = contact._socialProfiles, nonGregorian = contact._nonGregorianBirthday, type = contact._contactType
                contact._fill(from: record)
                // What the provider can't store stays as it was set.
                contact._socialProfiles = social
                contact._nonGregorianBirthday = nonGregorian
                contact._contactType = type
            }
        }
        DispatchQueue.main.async { NotificationCenter.default.post(name: .CNContactStoreDidChange, object: nil) }
    }
}

/// The user's contacts settings. Android has no setting for the order contacts are sorted in: it's by given name.
open class CNContactsUserDefaults: NSObject, @unchecked Sendable {
    private static let instance = CNContactsUserDefaults()

    override init() { super.init() }

    open class func shared() -> Self {
        func cast<T>(_ value: CNContactsUserDefaults) -> T { value as! T }
        return cast(instance)
    }

    open var sortOrder: CNContactSortOrder { .givenName }

    /// The region of the user's locale, lowercased ("us").
    open var countryCode: String {
        (Locale.current.region?.identifier ?? "US").lowercased()
    }
}
