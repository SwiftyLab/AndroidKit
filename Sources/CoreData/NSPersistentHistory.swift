import Foundation

// Persistent history: a store added with `NSPersistentHistoryTrackingKey` on records a transaction for each save
// and batch request that changes it, kept in its file, and `NSPersistentHistoryChangeRequest` reads and deletes them.

// MARK: Records

/// A transaction as a store keeps it.
struct _CDHistoryRecord: Codable {
    var number: Int64
    var timestamp: Double
    var author: String?
    var contextName: String?
    var bundleID: String
    var processID: String
    var changes: [_CDHistoryChangeRecord]
}

/// One object's change in a transaction.
struct _CDHistoryChangeRecord: Codable {
    var changeID: Int64
    var type: Int
    var entity: String
    var pk: Int64
    var updated: [String]?
    var tombstone: [String: _CDStoreFile.StoredValue]?
}

/// A store's history: its transactions, the next numbers, and how far it was deleted.
struct _CDHistory: Codable {
    var transactions: [_CDHistoryRecord] = []
    var nextTransaction: Int64 = 1
    var nextChange: Int64 = 1
    /// The highest transaction number deleted; tokens before it are expired.
    var deletedThrough: Int64 = 0
}

extension NSPersistentStore {
    /// Whether the store records history (its `NSPersistentHistoryTrackingKey` option).
    var _tracksHistory: Bool {
        switch options?[NSPersistentHistoryTrackingKey] {
        case let flag as Bool: return flag
        case let number as NSNumber: return number.boolValue
        case is [AnyHashable: Any], is NSDictionary: return true
        default: return false
        }
    }
}

/// What a save did to one store, for its history.
struct _CDStoreChanges {
    var inserted: [(String, Int64)] = []
    var updated: [(String, Int64, [String])] = []
    var deleted: [(String, Int64, [String: Any]?)] = []
    var isEmpty: Bool { inserted.isEmpty && updated.isEmpty && deleted.isEmpty }
}

extension NSPersistentStoreCoordinator {
    /// Records one transaction in each tracking store that `changes` lists. Called with the lock held.
    func _recordHistory(_ changes: [ObjectIdentifier: (NSPersistentStore, _CDStoreChanges)], author: String?, contextName: String?) {
        for (store, change) in changes.values where store._tracksHistory && !change.isEmpty {
            var history = store._history
            var records: [_CDHistoryChangeRecord] = []
            func next() -> Int64 { defer { history.nextChange += 1 }; return history.nextChange }
            for (entity, pk) in change.inserted {
                records.append(_CDHistoryChangeRecord(changeID: next(), type: NSPersistentHistoryChangeType.insert.rawValue, entity: entity, pk: pk))
            }
            for (entity, pk, keys) in change.updated {
                records.append(_CDHistoryChangeRecord(changeID: next(), type: NSPersistentHistoryChangeType.update.rawValue, entity: entity, pk: pk,
                                                      updated: keys.sorted()))
            }
            for (entity, pk, tombstone) in change.deleted {
                records.append(_CDHistoryChangeRecord(changeID: next(), type: NSPersistentHistoryChangeType.delete.rawValue, entity: entity, pk: pk,
                                                      tombstone: tombstone?.compactMapValues { _CDStoreFile.encode($0) }))
            }
            history.transactions.append(_CDHistoryRecord(
                number: history.nextTransaction, timestamp: Date().timeIntervalSinceReferenceDate, author: author,
                contextName: contextName, bundleID: Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName,
                processID: String(ProcessInfo.processInfo.processIdentifier), changes: records))
            history.nextTransaction += 1
            store._history = history
        }
    }

    /// The values a deleted row keeps in its tombstone: the attributes marked to be preserved.
    func _tombstone(entity: NSEntityDescription, row: _CDRow?) -> [String: Any]? {
        guard let row else { return nil }
        let kept = entity.attributesByName.values.filter(\.preservesValueInHistoryOnDeletion).map(\.name)
        guard !kept.isEmpty else { return nil }
        var tombstone: [String: Any] = [:]
        for name in kept { tombstone[name] = row[name] ?? NSNull() }
        return tombstone
    }

    /// The token for the newest transaction of each tracking store in `stores` (all when nil); nil when none track.
    func _historyToken(for stores: [NSPersistentStore]?) -> NSPersistentHistoryToken? {
        _locked {
            var marks: [String: Int64] = [:]
            for store in stores ?? _storesSnapshot where store._tracksHistory {
                marks[store.identifier ?? ""] = store._history.nextTransaction - 1
            }
            return marks.isEmpty ? nil : NSPersistentHistoryToken(marks: marks)
        }
    }

    /// The token for the newest transaction of each of the stores; nil when none of them track history.
    @discardableResult
    open func currentPersistentHistoryToken(fromStores stores: [Any]?) -> NSPersistentHistoryToken? {
        _historyToken(for: stores?.compactMap { $0 as? NSPersistentStore })
    }

    /// Runs a history request for `context`.
    func _execute(_ request: NSPersistentHistoryChangeRequest, in context: NSManagedObjectContext) throws -> NSPersistentHistoryResult {
        try _locked {
            let stores = (request.affectedStores ?? _storesSnapshot).filter { $0._tracksHistory }
            if case .delete(let bound) = request._operation {
                var changed: [NSPersistentStore] = []
                for store in stores {
                    var history = store._history
                    let before = history.transactions.count
                    history.transactions.removeAll { bound.includes($0, store: store, deleting: true) }
                    guard history.transactions.count != before else { continue }
                    let removedThrough = history.transactions.first.map { $0.number - 1 } ?? history.nextTransaction - 1
                    history.deletedThrough = max(history.deletedThrough, removedThrough)
                    store._history = history
                    changed.append(store)
                }
                for store in changed { try store._save(model: managedObjectModel) }
                return NSPersistentHistoryResult(result: request.resultType == .count ? changed.count as Any : true as Any, type: request.resultType)
            }
            guard case .fetch(let bound) = request._operation else {
                return NSPersistentHistoryResult(result: nil, type: request.resultType)
            }
            var transactions: [NSPersistentHistoryTransaction] = []
            for store in stores {
                let history = store._history
                if case .token(let token) = bound, let mark = token?._marks[store.identifier ?? ""], mark < history.deletedThrough {
                    throw CocoaError(CocoaError.Code(rawValue: NSPersistentHistoryTokenExpiredError), userInfo: [
                        NSLocalizedDescriptionKey: "The history the token points to was deleted",
                    ])
                }
                for record in history.transactions where bound.includes(record, store: store, deleting: false) {
                    transactions.append(NSPersistentHistoryTransaction(record: record, store: store, coordinator: self))
                }
            }
            transactions.sort { ($0.timestamp, $0.transactionNumber) < ($1.timestamp, $1.transactionNumber) }
            if let fetch = request.fetchRequest {
                let changeEntity = fetch.entityName == NSPersistentHistoryChange._entityName
                if let predicate = fetch.predicate {
                    if changeEntity {
                        for transaction in transactions {
                            transaction._changes = transaction._changes.filter { predicate.evaluate(with: $0._snapshot) }
                        }
                        transactions.removeAll { $0._changes.isEmpty }
                    } else {
                        transactions = transactions.filter { predicate.evaluate(with: $0._snapshot) }
                    }
                }
                if fetch.fetchOffset > 0 { transactions = Array(transactions.dropFirst(fetch.fetchOffset)) }
                if fetch.fetchLimit > 0 { transactions = Array(transactions.prefix(fetch.fetchLimit)) }
            }
            switch request.resultType {
            case .statusOnly: return NSPersistentHistoryResult(result: true, type: .statusOnly)
            case .count: return NSPersistentHistoryResult(result: transactions.count, type: .count)
            case .objectIDs:
                var seen = Set<NSManagedObjectID>(), ids: [NSManagedObjectID] = []
                for change in transactions.flatMap(\._changes) where seen.insert(change.changedObjectID).inserted { ids.append(change.changedObjectID) }
                return NSPersistentHistoryResult(result: ids, type: .objectIDs)
            case .changesOnly: return NSPersistentHistoryResult(result: transactions.flatMap(\._changes), type: .changesOnly)
            case .transactionsOnly:
                for transaction in transactions { transaction._includesChanges = false }
                return NSPersistentHistoryResult(result: transactions, type: .transactionsOnly)
            case .transactionsAndChanges: return NSPersistentHistoryResult(result: transactions, type: .transactionsAndChanges)
            }
        }
    }
}

// MARK: Tokens

/// A point in the history of a coordinator's stores: the last transaction of each store it saw.
open class NSPersistentHistoryToken: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    let _marks: [String: Int64]

    init(marks: [String: Int64]) {
        _marks = marks
        super.init()
    }

    public required convenience init?(coder: NSCoder) {
        guard let marks = coder.decodeObject(of: [NSDictionary.self, NSString.self, NSNumber.self], forKey: "marks") as? [String: NSNumber] else {
            return nil
        }
        self.init(marks: marks.mapValues(\.int64Value))
    }

    open func encode(with coder: NSCoder) {
        coder.encode(_marks.mapValues { NSNumber(value: $0) } as NSDictionary, forKey: "marks")
    }

    open class var supportsSecureCoding: Bool { true }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override func isEqual(_ object: Any?) -> Bool {
        (object as? NSPersistentHistoryToken)?._marks == _marks
    }

    open override var hash: Int { _marks.sorted { $0.key < $1.key }.description.hashValue }

    open override var description: String {
        "<NSPersistentHistoryToken - \(_marks.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: ", "))>"
    }
}

// MARK: Transactions and changes

/// What a history change was.
public enum NSPersistentHistoryChangeType: Int, @unchecked Sendable {
    case insert = 0
    case update = 1
    case delete = 2
}

/// What a history request returns.
public enum NSPersistentHistoryResultType: Int, @unchecked Sendable {
    case statusOnly = 0
    case objectIDs = 1
    case count = 2
    case transactionsOnly = 3
    case changesOnly = 4
    case transactionsAndChanges = 5
}

/// One save's (or batch request's) changes to a store.
open class NSPersistentHistoryTransaction: NSObject, NSCopying, @unchecked Sendable {
    private let _record: _CDHistoryRecord
    private let _storeID: String
    var _changes: [NSPersistentHistoryChange] = []
    var _includesChanges = true

    init(record: _CDHistoryRecord, store: NSPersistentStore, coordinator: NSPersistentStoreCoordinator) {
        _record = record
        _storeID = store.identifier ?? ""
        super.init()
        let entities = coordinator.managedObjectModel.entitiesByName
        _changes = record.changes.compactMap { change in
            guard let entity = entities[change.entity] else { return nil }
            return NSPersistentHistoryChange(record: change, objectID: store._id(entity: entity, pk: change.pk), transaction: self)
        }
    }

    /// The entity of transactions, for a history fetch request's predicate.
    open class var entityDescription: NSEntityDescription? { _entity }

    open class func entityDescription(with context: NSManagedObjectContext) -> NSEntityDescription? { _entity }

    /// A fetch request on transactions, to set as a history request's `fetchRequest`.
    open class var fetchRequest: NSFetchRequest<NSFetchRequestResult>? {
        let request = NSFetchRequest<NSFetchRequestResult>(entityName: _entityName)
        request.entity = _entity
        return request
    }

    static let _entityName = "Transaction"
    private static let _entity = _CDHistoryEntities.entity(named: _entityName, attributes: [
        ("author", .stringAttributeType), ("bundleID", .stringAttributeType), ("contextName", .stringAttributeType),
        ("processID", .stringAttributeType), ("storeID", .stringAttributeType), ("timestamp", .dateAttributeType),
        ("transactionNumber", .integer64AttributeType),
    ])

    open var timestamp: Date { Date(timeIntervalSinceReferenceDate: _record.timestamp) }
    open var changes: [NSPersistentHistoryChange]? { _includesChanges ? _changes : nil }
    open var transactionNumber: Int64 { _record.number }
    open var storeID: String { _storeID }
    open var bundleID: String { _record.bundleID }
    open var processID: String { _record.processID }
    open var contextName: String? { _record.contextName }
    open var author: String? { _record.author }
    open var token: NSPersistentHistoryToken { NSPersistentHistoryToken(marks: [_storeID: _record.number]) }

    /// A did-save notification with the transaction's object IDs, for `mergeChanges(fromContextDidSave:)`.
    open func objectIDNotification() -> Notification {
        var inserted = Set<NSManagedObjectID>(), updated = Set<NSManagedObjectID>(), deleted = Set<NSManagedObjectID>()
        for change in _changes {
            switch change.changeType {
            case .insert: inserted.insert(change.changedObjectID)
            case .update: updated.insert(change.changedObjectID)
            case .delete: deleted.insert(change.changedObjectID)
            }
        }
        return Notification(name: .NSManagedObjectContextDidSaveObjectIDs, object: nil, userInfo: [
            NSInsertedObjectIDsKey: inserted, NSUpdatedObjectIDsKey: updated, NSDeletedObjectIDsKey: deleted,
            NSPersistentHistoryTokenKey: token,
        ])
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    /// The values a predicate on the transaction entity sees.
    var _snapshot: NSDictionary {
        var values: [String: Any] = ["bundleID": bundleID, "processID": processID, "storeID": storeID, "timestamp": timestamp,
                                     "transactionNumber": transactionNumber]
        if let author { values["author"] = author }
        if let contextName { values["contextName"] = contextName }
        return NSDictionary(dictionary: values)
    }

    open override var description: String {
        "<NSPersistentHistoryTransaction: \(transactionNumber), \(storeID), author: \(author ?? "nil"), changes: \(_changes.count)>"
    }
}

/// One object's insert, update or delete in a transaction.
open class NSPersistentHistoryChange: NSObject, NSCopying, @unchecked Sendable {
    private let _record: _CDHistoryChangeRecord
    private let _objectID: NSManagedObjectID
    private weak var _transaction: NSPersistentHistoryTransaction?

    init(record: _CDHistoryChangeRecord, objectID: NSManagedObjectID, transaction: NSPersistentHistoryTransaction) {
        _record = record
        _objectID = objectID
        _transaction = transaction
        super.init()
    }

    /// The entity of changes, for a history fetch request's predicate.
    open class var entityDescription: NSEntityDescription? { _entity }

    open class func entityDescription(with context: NSManagedObjectContext) -> NSEntityDescription? { _entity }

    /// A fetch request on changes, to set as a history request's `fetchRequest`.
    open class var fetchRequest: NSFetchRequest<NSFetchRequestResult>? {
        let request = NSFetchRequest<NSFetchRequestResult>(entityName: _entityName)
        request.entity = _entity
        return request
    }

    static let _entityName = "Change"
    private static let _entity = _CDHistoryEntities.entity(named: _entityName, attributes: [
        ("changeID", .integer64AttributeType), ("changeType", .integer64AttributeType),
        ("changedEntity", .stringAttributeType), ("changedObjectID", .objectIDAttributeType),
    ])

    open var changeID: Int64 { _record.changeID }
    open var changedObjectID: NSManagedObjectID { _objectID }
    open var changeType: NSPersistentHistoryChangeType { NSPersistentHistoryChangeType(rawValue: _record.type) ?? .update }

    /// The preserved values of a deleted object (its attributes with `preservesValueInHistoryOnDeletion`).
    open var tombstone: [AnyHashable: Any]? {
        guard let stored = _record.tombstone else { return nil }
        let attributes = _objectID.entity.attributesByName
        var values: [AnyHashable: Any] = [:]
        for (key, value) in stored {
            values[key] = value.decoded(attribute: attributes[key], id: { _, _, _ in nil }, uri: { _ in nil }) ?? NSNull()
        }
        return values
    }

    open var transaction: NSPersistentHistoryTransaction? { _transaction }

    /// The properties an update changed; nil for inserts and deletes.
    open var updatedProperties: Set<NSPropertyDescription>? {
        guard let names = _record.updated else { return nil }
        let properties = _objectID.entity.propertiesByName
        return Set(names.compactMap { properties[$0] })
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    var _snapshot: NSDictionary {
        NSDictionary(dictionary: ["changeID": changeID, "changeType": changeType.rawValue, "changedEntity": _record.entity,
                                  "changedObjectID": _objectID])
    }

    open override var description: String {
        "<NSPersistentHistoryChange: \(changeID), \(changeType), \(_objectID.uriRepresentation().absoluteString)>"
    }
}

enum _CDHistoryEntities {
    static func entity(named name: String, attributes: [(String, NSAttributeType)]) -> NSEntityDescription {
        let entity = NSEntityDescription()
        entity.name = name
        entity.properties = attributes.map { name, type in
            let attribute = NSAttributeDescription()
            attribute.name = name
            attribute.attributeType = type
            return attribute
        }
        return entity
    }
}

// MARK: Requests and results

/// Fetches or deletes a coordinator's persistent history.
open class NSPersistentHistoryChangeRequest: NSPersistentStoreRequest {
    enum Bound {
        case date(Date)
        case token(NSPersistentHistoryToken?)
        case transaction(NSPersistentHistoryTransaction?)

        /// Whether `record` is after the bound (fetching) or before it (deleting).
        func includes(_ record: _CDHistoryRecord, store: NSPersistentStore, deleting: Bool) -> Bool {
            switch self {
            case .date(let date):
                let time = date.timeIntervalSinceReferenceDate
                return deleting ? record.timestamp < time : record.timestamp > time
            case .token(let token):
                guard let token else { return !deleting }
                guard let mark = token._marks[store.identifier ?? ""] else { return !deleting }
                return deleting ? record.number <= mark : record.number > mark
            case .transaction(let transaction):
                guard let transaction else { return !deleting }
                guard transaction.storeID == store.identifier else { return !deleting }
                return deleting ? record.number < transaction.transactionNumber : record.number > transaction.transactionNumber
            }
        }
    }

    enum Operation {
        case fetch(Bound)
        case delete(Bound)
    }

    var _operation: Operation = .fetch(.token(nil))

    public required override init() {
        super.init()
    }

    private class func _make(_ operation: Operation) -> Self {
        let request = self.init()
        request._operation = operation
        if case .delete = operation { request.resultType = .statusOnly }
        return request
    }

    @discardableResult open class func fetchHistory(after date: Date) -> Self { _make(.fetch(.date(date))) }
    @discardableResult open class func fetchHistory(after token: NSPersistentHistoryToken?) -> Self { _make(.fetch(.token(token))) }
    @discardableResult open class func fetchHistory(after transaction: NSPersistentHistoryTransaction?) -> Self { _make(.fetch(.transaction(transaction))) }

    /// All history, narrowed by `fetchRequest`'s predicate on the transaction or change entity.
    @discardableResult open class func fetchHistory(withFetch fetchRequest: NSFetchRequest<NSFetchRequestResult>) -> Self {
        let request = _make(.fetch(.token(nil)))
        request.fetchRequest = fetchRequest
        return request
    }

    @discardableResult open class func deleteHistory(before date: Date) -> Self { _make(.delete(.date(date))) }
    @discardableResult open class func deleteHistory(before token: NSPersistentHistoryToken?) -> Self { _make(.delete(.token(token))) }
    @discardableResult open class func deleteHistory(before transaction: NSPersistentHistoryTransaction?) -> Self { _make(.delete(.transaction(transaction))) }

    open var resultType: NSPersistentHistoryResultType = .transactionsAndChanges

    /// The token a fetch or delete by token was made with.
    open var token: NSPersistentHistoryToken? {
        switch _operation {
        case .fetch(.token(let token)), .delete(.token(let token)): return token
        default: return nil
        }
    }

    open var fetchRequest: NSFetchRequest<NSFetchRequestResult>?

    open override func copy(with zone: NSZone? = nil) -> Any {
        let copy = type(of: self).init()
        copy._operation = _operation
        copy.resultType = resultType
        copy.fetchRequest = fetchRequest
        copy.affectedStores = affectedStores
        return copy
    }
}

/// What a history request returns: transactions, changes, object IDs, a count or a status, as `resultType` says.
open class NSPersistentHistoryResult: NSPersistentStoreResult {
    private let _result: Any?
    private let _type: NSPersistentHistoryResultType

    init(result: Any?, type: NSPersistentHistoryResultType) {
        _result = result
        _type = type
        super.init()
    }

    open var result: Any? { _result }
    open var resultType: NSPersistentHistoryResultType { _type }
}
