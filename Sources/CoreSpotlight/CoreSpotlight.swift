// Core Spotlight for Android. Android has no system-wide search that apps feed, so the index is the app's own: items
// are kept on disk in the app's files, searched by CSSearchQuery and CSUserQuery, and dropped when they expire.
// Nothing outside the app sees them.

@_exported import Foundation
@_exported import FoundationNetworking
@_exported import UIKitFoundationShims
// iOS's Core Spotlight brings UTType along (`CSSearchableItemAttributeSet(contentType:)`).
@_exported import UniformTypeIdentifiers

/// The activity type a Spotlight result opens the app with. Android's system search never delivers it.
public let CSSearchableItemActionType = "com.apple.corespotlightitem"
/// The `userInfo` key holding the opened item's `uniqueIdentifier`.
public let CSSearchableItemActivityIdentifier = "kCSSearchableItemActivityIdentifier"
/// The activity type for continuing a Spotlight search in the app. Android's system search never delivers it.
public let CSQueryContinuationActionType = "com.apple.corespotlightquerycontinuation"
/// The `userInfo` key holding the search text of a continued search.
public let CSSearchQueryString = "kCSSearchQueryString"
/// The `userInfo` key holding the identifier of the action a result's button ran.
public let CSActionIdentifier = "CoreSpotlightActionIdentifier"

/// The version of the Core Spotlight API these declarations follow.
public var CoreSpotlightAPIVersion: Int32 { 40 }

// Mailbox identifiers for `mailboxIdentifiers`.
public let CSMailboxInbox = "mailbox.inbox"
public let CSMailboxDrafts = "mailbox.drafts"
public let CSMailboxSent = "mailbox.sent"
public let CSMailboxJunk = "mailbox.junk"
public let CSMailboxTrash = "mailbox.trash"
public let CSMailboxArchive = "mailbox.archive"

// MARK: Errors

/// The error domain of Core Spotlight's index errors.
public let CSIndexErrorDomain = "CSIndexErrorDomain"
/// The error domain of search query errors.
public let CSSearchQueryErrorDomain = "CSSearchQueryErrorDomain"

/// Why the index refused a request. An `NSError` in `CSIndexErrorDomain` casts to it.
public struct CSIndexError: CustomNSError, Hashable, @unchecked Sendable {
    public enum Code: Int, Sendable, Equatable, Hashable {
        case unknownError = -1
        case indexUnavailableError = -1000
        case invalidItemError = -1001
        case invalidClientStateError = -1002
        case remoteConnectionError = -1003
        case quotaExceeded = -1004
        case indexingUnsupported = -1005
        case mismatchedClientState = -1006
    }

    public let _nsError: NSError

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        _nsError = NSError(domain: CSIndexErrorDomain, code: code.rawValue, userInfo: userInfo)
    }

    public init(_nsError error: NSError) { _nsError = error }

    public static var errorDomain: String { CSIndexErrorDomain }
    public var errorCode: Int { _nsError.code }
    public var errorUserInfo: [String: Any] { _nsError.userInfo }
    public var code: Code { Code(rawValue: _nsError.code) ?? .unknownError }
    public var userInfo: [String: Any] { _nsError.userInfo }
    public var localizedDescription: String { _nsError.localizedDescription }

    public static var unknownError: Code { .unknownError }
    public static var indexUnavailableError: Code { .indexUnavailableError }
    public static var invalidItemError: Code { .invalidItemError }
    public static var invalidClientStateError: Code { .invalidClientStateError }
    public static var remoteConnectionError: Code { .remoteConnectionError }
    public static var quotaExceeded: Code { .quotaExceeded }
    public static var indexingUnsupported: Code { .indexingUnsupported }
    public static var mismatchedClientState: Code { .mismatchedClientState }

    public static func == (lhs: Self, rhs: Self) -> Bool { lhs._nsError.isEqual(rhs._nsError) }
    public func hash(into hasher: inout Hasher) { hasher.combine(_nsError.code) }
}

extension CSIndexError.Code {
    /// Matches an error against a code, as in `catch CSIndexError.Code.X`.
    public static func ~= (match: Self, error: any Error) -> Bool { (error as? CSIndexError)?.code == match }
}

/// The codes of `CSIndexError`, by the name earlier versions of this module used.
@available(*, deprecated, renamed: "CSIndexError.Code")
public typealias CSIndexErrorCode = CSIndexError.Code

/// Why a search query failed. An `NSError` in `CSSearchQueryErrorDomain` casts to it.
public struct CSSearchQueryError: CustomNSError, Hashable, @unchecked Sendable {
    public enum Code: Int, Sendable, Equatable, Hashable {
        case unknown = -2000
        case indexUnreachable = -2001
        case invalidQuery = -2002
        case cancelled = -2003
    }

    public let _nsError: NSError

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        _nsError = NSError(domain: CSSearchQueryErrorDomain, code: code.rawValue, userInfo: userInfo)
    }

    public init(_nsError error: NSError) { _nsError = error }

    public static var errorDomain: String { CSSearchQueryErrorDomain }
    public var errorCode: Int { _nsError.code }
    public var errorUserInfo: [String: Any] { _nsError.userInfo }
    public var code: Code { Code(rawValue: _nsError.code) ?? .unknown }
    public var userInfo: [String: Any] { _nsError.userInfo }
    public var localizedDescription: String { _nsError.localizedDescription }

    public static var unknown: Code { .unknown }
    public static var indexUnreachable: Code { .indexUnreachable }
    public static var invalidQuery: Code { .invalidQuery }
    public static var cancelled: Code { .cancelled }

    public static func == (lhs: Self, rhs: Self) -> Bool { lhs._nsError.isEqual(rhs._nsError) }
    public func hash(into hasher: inout Hasher) { hasher.combine(_nsError.code) }
}

extension CSSearchQueryError.Code {
    /// Matches an error against a code, as in `catch CSSearchQueryError.Code.X`.
    public static func ~= (match: Self, error: any Error) -> Bool { (error as? CSSearchQueryError)?.code == match }
}

// What lets an NSError in the domains cast to the error structs on Linux and Android, without Objective-C bridging.
extension CSIndexError: _ObjectiveCBridgeable {
    public func _bridgeToObjectiveC() -> NSError { _nsError }

    public static func _forceBridgeFromObjectiveC(_ source: NSError, result: inout CSIndexError?) {
        result = CSIndexError(_nsError: source)
    }

    public static func _conditionallyBridgeFromObjectiveC(_ source: NSError, result: inout CSIndexError?) -> Bool {
        guard source.domain == CSIndexErrorDomain else {
            result = nil
            return false
        }
        result = CSIndexError(_nsError: source)
        return true
    }

    public static func _unconditionallyBridgeFromObjectiveC(_ source: NSError?) -> CSIndexError {
        guard let source, source.domain == CSIndexErrorDomain else { return CSIndexError(.unknownError) }
        return CSIndexError(_nsError: source)
    }
}

extension CSSearchQueryError: _ObjectiveCBridgeable {
    public func _bridgeToObjectiveC() -> NSError { _nsError }

    public static func _forceBridgeFromObjectiveC(_ source: NSError, result: inout CSSearchQueryError?) {
        result = CSSearchQueryError(_nsError: source)
    }

    public static func _conditionallyBridgeFromObjectiveC(
        _ source: NSError, result: inout CSSearchQueryError?
    ) -> Bool {
        guard source.domain == CSSearchQueryErrorDomain else {
            result = nil
            return false
        }
        result = CSSearchQueryError(_nsError: source)
        return true
    }

    public static func _unconditionallyBridgeFromObjectiveC(_ source: NSError?) -> CSSearchQueryError {
        guard let source, source.domain == CSSearchQueryErrorDomain else { return CSSearchQueryError(.unknown) }
        return CSSearchQueryError(_nsError: source)
    }
}

// MARK: People and custom attributes

/// A person an item mentions: an author or a recipient, with their handles (email addresses, phone numbers).
open class CSPerson: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    open private(set) var displayName: String?
    open private(set) var handles: [String]
    open private(set) var handleIdentifier: String
    /// The person's identifier in Contacts, if the app knows it.
    open var contactIdentifier: String?

    public init(displayName: String?, handles: [String], handleIdentifier: String) {
        self.displayName = displayName
        self.handles = handles
        self.handleIdentifier = handleIdentifier
        super.init()
    }

    public static var supportsSecureCoding: Bool { true }

    public func encode(with coder: NSCoder) {
        coder.encode(displayName, forKey: "displayName")
        coder.encode(handles, forKey: "handles")
        coder.encode(handleIdentifier, forKey: "handleIdentifier")
        coder.encode(contactIdentifier, forKey: "contactIdentifier")
    }

    public required init?(coder: NSCoder) {
        displayName = coder.decodeObject(forKey: "displayName") as? String
        handles = coder.decodeObject(forKey: "handles") as? [String] ?? []
        handleIdentifier = coder.decodeObject(forKey: "handleIdentifier") as? String ?? ""
        contactIdentifier = coder.decodeObject(forKey: "contactIdentifier") as? String
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = CSPerson(displayName: displayName, handles: handles, handleIdentifier: handleIdentifier)
        copy.contactIdentifier = contactIdentifier
        return copy
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? CSPerson else { return false }
        return displayName == other.displayName && handles == other.handles
            && handleIdentifier == other.handleIdentifier && contactIdentifier == other.contactIdentifier
    }

    open override var hash: Int { handles.hashValue ^ handleIdentifier.hashValue }
}

/// The key of an attribute the app defines, set with `setValue(_:forCustomKey:)`.
open class CSCustomAttributeKey: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    open private(set) var keyName: String
    /// Whether queries can match the attribute.
    open private(set) var isSearchable: Bool
    /// Whether free-text searches (CSUserQuery) match the attribute without naming it.
    open private(set) var isSearchableByDefault: Bool
    /// Whether each value is likely unique to an item, a hint for the index's storage.
    open private(set) var isUnique: Bool
    /// Whether the value is an array.
    open private(set) var isMultiValued: Bool

    /// A searchable key. Nil when the name is empty, has characters other than letters, digits, `_`, `-` and `.`,
    /// or starts with a reserved prefix (`com.apple`, `kMD`).
    public convenience init?(keyName: String) {
        self.init(keyName: keyName, searchable: true, searchableByDefault: false, unique: false, multiValued: false)
    }

    public init?(keyName: String, searchable: Bool, searchableByDefault: Bool, unique: Bool, multiValued: Bool) {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-."))
        guard !keyName.isEmpty, keyName.unicodeScalars.allSatisfy(allowed.contains),
              !keyName.hasPrefix("com.apple"), !keyName.hasPrefix("kMD")
        else { return nil }
        self.keyName = keyName
        isSearchable = searchable
        isSearchableByDefault = searchableByDefault
        isUnique = unique
        isMultiValued = multiValued
        super.init()
    }

    public static var supportsSecureCoding: Bool { true }

    public func encode(with coder: NSCoder) {
        coder.encode(keyName, forKey: "keyName")
        coder.encode(isSearchable, forKey: "searchable")
        coder.encode(isSearchableByDefault, forKey: "searchableByDefault")
        coder.encode(isUnique, forKey: "unique")
        coder.encode(isMultiValued, forKey: "multiValued")
    }

    public required init?(coder: NSCoder) {
        guard let name = coder.decodeObject(forKey: "keyName") as? String else { return nil }
        keyName = name
        isSearchable = coder.decodeBool(forKey: "searchable")
        isSearchableByDefault = coder.decodeBool(forKey: "searchableByDefault")
        isUnique = coder.decodeBool(forKey: "unique")
        isMultiValued = coder.decodeBool(forKey: "multiValued")
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? CSCustomAttributeKey else { return false }
        return keyName == other.keyName && isSearchable == other.isSearchable
            && isSearchableByDefault == other.isSearchableByDefault && isUnique == other.isUnique
            && isMultiValued == other.isMultiValued
    }

    open override var hash: Int { keyName.hashValue }
}

// MARK: Items

/// An item for the app's search index.
open class CSSearchableItem: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    /// What updates of an item's content its index listens for.
    public struct UpdateListenerOptions: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }

        /// The system's summaries of the item's text.
        public static var summarization: CSSearchableItem.UpdateListenerOptions { .init(rawValue: 1 << 1) }
        /// The system's ranking of the item as a priority.
        public static var priority: CSSearchableItem.UpdateListenerOptions { .init(rawValue: 1 << 2) }
    }

    /// The item's identifier in the index, made up when none is given.
    open var uniqueIdentifier: String
    open var domainIdentifier: String?
    /// When the index drops the item. Reads as a month away when never set, as on iOS.
    open var expirationDate: Date! {
        get { _expirationDate ?? Date(timeIntervalSinceNow: 30 * 24 * 60 * 60) }
        set { _expirationDate = newValue }
    }
    open var attributeSet: CSSearchableItemAttributeSet
    /// Whether indexing the item only updates the attributes it has set, keeping the others of the indexed item.
    open var isUpdate = false
    /// What updates the delegate's `searchableItemsDidUpdate(_:)` is told about. Nothing sends them on Android.
    open var updateListenerOptions: CSSearchableItem.UpdateListenerOptions = []
    var _expirationDate: Date?
    /// The item's place in its query's ranked results, higher for better matches.
    var rank = 0

    public init(uniqueIdentifier: String?, domainIdentifier: String?, attributeSet: CSSearchableItemAttributeSet) {
        self.uniqueIdentifier = uniqueIdentifier ?? UUID().uuidString
        self.domainIdentifier = domainIdentifier
        self.attributeSet = attributeSet
        super.init()
    }

    public override convenience init() {
        self.init(uniqueIdentifier: nil, domainIdentifier: nil, attributeSet: CSSearchableItemAttributeSet())
    }

    public static var supportsSecureCoding: Bool { true }

    public func encode(with coder: NSCoder) {
        coder.encode(SpotlightStore.propertyList(of: self), forKey: "item")
    }

    public required init?(coder: NSCoder) {
        guard let plist = coder.decodeObject(forKey: "item") as? [String: Any],
              let item = SpotlightStore.item(from: plist)
        else { return nil }
        uniqueIdentifier = item.uniqueIdentifier
        domainIdentifier = item.domainIdentifier
        attributeSet = item.attributeSet
        _expirationDate = item._expirationDate
        isUpdate = item.isUpdate
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = CSSearchableItem(
            uniqueIdentifier: uniqueIdentifier, domainIdentifier: domainIdentifier,
            attributeSet: attributeSet.copy() as! CSSearchableItemAttributeSet
        )
        copy._expirationDate = _expirationDate
        copy.isUpdate = isUpdate
        copy.updateListenerOptions = updateListenerOptions
        copy.rank = rank
        return copy
    }

    /// Orders two results of a query by rank: `.orderedDescending` when this one is the better match.
    open func compare(byRank other: CSSearchableItem) -> ComparisonResult {
        rank == other.rank ? .orderedSame : rank < other.rank ? .orderedAscending : .orderedDescending
    }
}

// MARK: Index

/// Receives the index's requests to reindex, and serves item data. Android's index keeps what it's given in the
/// app's files and has no system process that loses it, so it never asks to reindex.
public protocol CSSearchableIndexDelegate: NSObjectProtocol {
    func searchableIndex(
        _ searchableIndex: CSSearchableIndex,
        reindexAllSearchableItemsWithAcknowledgementHandler acknowledgementHandler: @escaping () -> Void
    )
    func searchableIndex(
        _ searchableIndex: CSSearchableIndex,
        reindexSearchableItemsWithIdentifiers identifiers: [String],
        acknowledgementHandler: @escaping () -> Void
    )
    func searchableIndexDidThrottle(_ searchableIndex: CSSearchableIndex)
    func searchableIndexDidFinishThrottle(_ searchableIndex: CSSearchableIndex)
    func data(for searchableIndex: CSSearchableIndex, itemIdentifier: String, typeIdentifier: String) throws -> Data
    func fileURL(
        for searchableIndex: CSSearchableIndex, itemIdentifier: String, typeIdentifier: String, inPlace: Bool
    ) throws -> URL
    func searchableItemsDidUpdate(_ items: [CSSearchableItem])
    func searchableItems(forIdentifiers identifiers: [String]) async -> [CSSearchableItem]
    func searchableItems(
        forIdentifiers identifiers: [String], searchableItemsHandler: @escaping @Sendable ([CSSearchableItem]) -> Void
    )
    func searchableItems(
        forIdentifiers identifiers: [String], protectionClass: FileProtectionType
    ) async -> [CSSearchableItem]
    func searchableItems(
        forIdentifiers identifiers: [String], protectionClass: FileProtectionType,
        searchableItemsHandler: @escaping @Sendable ([CSSearchableItem]) -> Void
    )
}

extension CSSearchableIndexDelegate {
    public func searchableIndexDidThrottle(_ searchableIndex: CSSearchableIndex) {}
    public func searchableIndexDidFinishThrottle(_ searchableIndex: CSSearchableIndex) {}

    public func data(for searchableIndex: CSSearchableIndex, itemIdentifier: String, typeIdentifier: String) throws
        -> Data
    {
        throw CSIndexError(.indexingUnsupported)
    }

    public func fileURL(
        for searchableIndex: CSSearchableIndex, itemIdentifier: String, typeIdentifier: String, inPlace: Bool
    ) throws -> URL {
        throw CSIndexError(.indexingUnsupported)
    }

    public func searchableItemsDidUpdate(_ items: [CSSearchableItem]) {}
    public func searchableItems(forIdentifiers identifiers: [String]) async -> [CSSearchableItem] { [] }

    public func searchableItems(
        forIdentifiers identifiers: [String], searchableItemsHandler: @escaping @Sendable ([CSSearchableItem]) -> Void
    ) {
        searchableItemsHandler([])
    }

    public func searchableItems(
        forIdentifiers identifiers: [String], protectionClass: FileProtectionType
    ) async -> [CSSearchableItem] {
        []
    }

    public func searchableItems(
        forIdentifiers identifiers: [String], protectionClass: FileProtectionType,
        searchableItemsHandler: @escaping @Sendable ([CSSearchableItem]) -> Void
    ) {
        searchableItemsHandler([])
    }
}

/// The description of an index: how its data is protected on disk.
open class CSSearchableIndexDescription: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    open private(set) var protectionClass: FileProtectionType?

    init(protectionClass: FileProtectionType?) {
        self.protectionClass = protectionClass
        super.init()
    }

    public static var supportsSecureCoding: Bool { true }

    public func encode(with coder: NSCoder) {
        coder.encode(protectionClass?.rawValue, forKey: "protectionClass")
    }

    public required init?(coder: NSCoder) {
        protectionClass = (coder.decodeObject(forKey: "protectionClass") as? String).map(FileProtectionType.init)
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }
}

/// An index of the app's searchable items. On Android it's the app's own: indexes of any name share the items,
/// which are kept in a file in the app's Application Support folder, and each name has its own client state.
/// Completion handlers are called on a background queue, as on iOS.
open class CSSearchableIndex: NSObject, @unchecked Sendable {
    private static let shared = CSSearchableIndex(name: "")

    /// Whether the device has a search index apps can feed: always here, as the index is the app's own.
    open class func isIndexingAvailable() -> Bool { true }

    /// The app's default index.
    open class func `default`() -> Self {
        guard let index = shared as? Self else {
            preconditionFailure("CSSearchableIndex.default() returns a CSSearchableIndex, not a subclass")
        }
        return index
    }

    /// Asked to reindex (never on Android); kept weakly.
    open weak var indexDelegate: (any CSSearchableIndexDelegate)?
    let name: String
    let _protectionClass: FileProtectionType?
    /// Index and delete requests made between `beginIndexBatch()` and the end of the batch, applied together.
    private var batch: [SpotlightStore.Change]?
    private let lock = NSLock()

    /// How the index's data is protected on disk. Android encrypts app storage; this is recorded only.
    open var protectionClass: FileProtectionType { _protectionClass ?? .completeUntilFirstUserAuthentication }

    public init(name: String) {
        self.name = name
        _protectionClass = nil
        super.init()
    }

    public init(name: String, protectionClass: FileProtectionType?) {
        self.name = name
        _protectionClass = protectionClass
        super.init()
    }

    /// Applies a change now, or adds it to the open batch.
    private func perform(_ change: SpotlightStore.Change, _ completionHandler: (@Sendable ((any Error)?) -> Void)?) {
        let batched: Bool = lock.withLock {
            guard batch != nil else { return false }
            batch?.append(change)
            return true
        }
        if !batched { SpotlightStore.shared.apply([change], protectionClass: _protectionClass) }
        finish(nil, completionHandler)
    }

    private func finish(_ error: (any Error)?, _ completionHandler: (@Sendable ((any Error)?) -> Void)?) {
        guard let completionHandler else { return }
        DispatchQueue.global().async { completionHandler(error) }
    }

    open func indexSearchableItems(
        _ items: [CSSearchableItem], completionHandler: (@Sendable ((any Error)?) -> Void)? = nil
    ) {
        let copies = items.map { $0.copy() as! CSSearchableItem }
        perform(.index(copies), completionHandler)
    }

    open func deleteSearchableItems(
        withIdentifiers identifiers: [String], completionHandler: (@Sendable ((any Error)?) -> Void)? = nil
    ) {
        perform(.delete(identifiers), completionHandler)
    }

    open func deleteSearchableItems(
        withDomainIdentifiers domainIdentifiers: [String],
        completionHandler: (@Sendable ((any Error)?) -> Void)? = nil
    ) {
        perform(.deleteDomains(domainIdentifiers), completionHandler)
    }

    open func deleteAllSearchableItems(completionHandler: (@Sendable ((any Error)?) -> Void)? = nil) {
        perform(.deleteAll, completionHandler)
    }

    /// Starts collecting requests to apply together at the end of the batch.
    open func beginIndexBatch() {
        lock.withLock { batch = batch ?? [] }
    }

    /// The same as `beginIndexBatch()`.
    open func beginBatch() { beginIndexBatch() }

    /// Applies the batch's requests and keeps `clientState`.
    open func endIndexBatch(
        withClientState clientState: Data, completionHandler: (@Sendable ((any Error)?) -> Void)? = nil
    ) {
        endBatch(expected: nil, checking: false, newClientState: clientState, completionHandler)
    }

    /// The same as `endIndexBatch(withClientState:completionHandler:)`.
    open func endBatch(
        withClientState clientState: Data, completionHandler: (@Sendable ((any Error)?) -> Void)? = nil
    ) {
        endIndexBatch(withClientState: clientState, completionHandler: completionHandler)
    }

    /// Applies the batch's requests and keeps `newClientState`, if the kept client state is `expectedClientState`;
    /// otherwise fails with `CSIndexError.Code.mismatchedClientState` and drops the batch.
    open func endIndexBatch(
        expectedClientState: Data?, newClientState: Data, completionHandler: (@Sendable ((any Error)?) -> Void)? = nil
    ) {
        endBatch(expected: expectedClientState, checking: true, newClientState: newClientState, completionHandler)
    }

    private func endBatch(
        expected: Data?, checking: Bool, newClientState: Data, _ completionHandler: (@Sendable ((any Error)?) -> Void)?
    ) {
        let changes: [SpotlightStore.Change]? = lock.withLock {
            defer { batch = nil }
            return batch
        }
        guard let changes else {
            finish(CSIndexError(.invalidClientStateError), completionHandler)
            return
        }
        let store = SpotlightStore.shared
        if checking, store.clientState(name) != expected {
            finish(CSIndexError(.mismatchedClientState), completionHandler)
            return
        }
        store.apply(changes, protectionClass: _protectionClass, clientState: (name, newClientState))
        finish(nil, completionHandler)
    }

    /// Calls back with the client state the last batch kept, or nil.
    open func fetchLastClientState(completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        let state = SpotlightStore.shared.clientState(name)
        DispatchQueue.global().async { completionHandler(state, nil) }
    }

    // The async forms, as Swift imports them on iOS.

    open func indexSearchableItems(_ items: [CSSearchableItem]) async throws {
        try await withHandler { indexSearchableItems(items, completionHandler: $0) }
    }

    open func deleteSearchableItems(withIdentifiers identifiers: [String]) async throws {
        try await withHandler { deleteSearchableItems(withIdentifiers: identifiers, completionHandler: $0) }
    }

    open func deleteSearchableItems(withDomainIdentifiers domainIdentifiers: [String]) async throws {
        try await withHandler { deleteSearchableItems(withDomainIdentifiers: domainIdentifiers, completionHandler: $0) }
    }

    open func deleteAllSearchableItems() async throws {
        try await withHandler { deleteAllSearchableItems(completionHandler: $0) }
    }

    open func endIndexBatch(withClientState clientState: Data) async throws {
        try await withHandler { endIndexBatch(withClientState: clientState, completionHandler: $0) }
    }

    open func endBatch(withClientState clientState: Data) async throws {
        try await endIndexBatch(withClientState: clientState)
    }

    open func endIndexBatch(expectedClientState: Data?, newClientState: Data) async throws {
        try await withHandler {
            endIndexBatch(expectedClientState: expectedClientState, newClientState: newClientState, completionHandler: $0)
        }
    }

    /// The client state the last batch kept; empty when there's none. Swift imports the async form with a
    /// non-optional result.
    open func fetchLastClientState() async throws -> Data {
        SpotlightStore.shared.clientState(name) ?? Data()
    }

    private func withHandler(_ start: (@escaping @Sendable ((any Error)?) -> Void) -> Void) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            start { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }
}

// MARK: Foundation additions

extension NSAttributedString.Key {
    /// The attribute marking the part of a suggestion that matches what the user typed.
    public static let suggestionHighlight = NSAttributedString.Key("CSSuggestionHighlight")
}

/// Attribute sets of activities, by activity, kept beside them as NSUserActivity has no storage for them here.
private final class ActivityAttributes: @unchecked Sendable {
    static let shared = ActivityAttributes()
    private struct Entry {
        weak var activity: NSUserActivity?
        var attributes: CSSearchableItemAttributeSet
    }
    private var entries: [ObjectIdentifier: Entry] = [:]
    private let lock = NSLock()

    subscript(activity: NSUserActivity) -> CSSearchableItemAttributeSet? {
        get {
            lock.withLock {
                guard let entry = entries[ObjectIdentifier(activity)], entry.activity === activity else { return nil }
                return entry.attributes
            }
        }
        set {
            lock.withLock {
                entries = entries.filter { $0.value.activity != nil }
                entries[ObjectIdentifier(activity)] = newValue.map { Entry(activity: activity, attributes: $0) }
            }
        }
    }
}

extension NSUserActivity {
    /// The metadata a search shows for the activity. A copy of the set is kept, as on iOS.
    public var contentAttributeSet: CSSearchableItemAttributeSet? {
        get { ActivityAttributes.shared[self] }
        set { ActivityAttributes.shared[self] = newValue?.copy() as? CSSearchableItemAttributeSet }
    }
}
