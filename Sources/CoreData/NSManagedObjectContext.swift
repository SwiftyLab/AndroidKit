import Foundation

/// Which queue a context runs its work on.
public enum NSManagedObjectContextConcurrencyType: UInt, @unchecked Sendable {
    @available(*, deprecated, message: "Use another NSManagedObjectContextConcurrencyType")
    case confinementConcurrencyType = 0
    case privateQueueConcurrencyType = 1
    case mainQueueConcurrencyType = 2
}

/// A scratch pad of objects: fetch them, change them, and save the changes to the coordinator or a parent
/// context.
open class NSManagedObjectContext: NSObject, NSLocking, @unchecked Sendable {
    /// Which queue a context runs on.
    public struct ConcurrencyType: RawRepresentable, Hashable, Sendable {
        public var rawValue: NSManagedObjectContextConcurrencyType
        public init(rawValue: NSManagedObjectContextConcurrencyType) { self.rawValue = rawValue }
        public static let mainQueue = ConcurrencyType(rawValue: .mainQueueConcurrencyType)
        public static let privateQueue = ConcurrencyType(rawValue: .privateQueueConcurrencyType)
    }

    /// When an `async` perform runs its block.
    public enum ScheduledTaskType: Hashable, Sendable {
        /// Right away when already on the context's queue, else as soon as the queue gets to it.
        case immediate
        /// After the work already on the queue.
        case enqueued
    }

    /// The keys of the change notifications' `userInfo`.
    public enum NotificationKey: String, Sendable {
        case queryGeneration = "newQueryGeneration"
        case invalidatedAllObjects = "invalidatedAll"
        case insertedObjects = "inserted"
        case updatedObjects = "updated"
        case deletedObjects = "deleted"
        case refreshedObjects = "refreshed"
        case invalidatedObjects = "invalidated"
        case insertedObjectIDs = "inserted_objectIDs"
        case updatedObjectIDs = "updated_objectIDs"
        case deletedObjectIDs = "deleted_objectIDs"
        case refreshedObjectIDs = "refreshed_objectIDs"
        case invalidatedObjectIDs = "invalidated_objectIDs"
    }

    public static let willSaveObjectsNotification = Notification.Name.NSManagedObjectContextWillSave
    public static let didSaveObjectsNotification = Notification.Name.NSManagedObjectContextDidSave
    public static let didChangeObjectsNotification = Notification.Name.NSManagedObjectContextObjectsDidChange
    public static let didSaveObjectIDsNotification = Notification.Name.NSManagedObjectContextDidSaveObjectIDs
    public static let didMergeChangesObjectIDsNotification = Notification.Name.NSManagedObjectContextDidMergeChangesObjectIDs

    private let _concurrencyType: NSManagedObjectContextConcurrencyType
    let _lock = NSRecursiveLock()
    private let _queue: DispatchQueue?
    private let _queueKey = DispatchSpecificKey<ObjectIdentifier>()
    private var _coordinator: NSPersistentStoreCoordinator?
    private var _parent: NSManagedObjectContext?
    private var _children: [WeakChild] = []
    private var _registered: [NSManagedObjectID: NSManagedObject] = [:]
    private var _inserted: [ObjectIdentifier: NSManagedObject] = [:]
    private var _updated: [ObjectIdentifier: NSManagedObject] = [:]
    private var _deleted: [ObjectIdentifier: NSManagedObject] = [:]
    /// Changes since the last objects-did-change notification.
    private var _pending = (inserted: [NSManagedObject](), updated: [NSManagedObject](), deleted: [NSManagedObject]())
    private var _changeNotificationScheduled = false
    private let _userInfo = NSMutableDictionary()

    private struct WeakChild { weak var context: NSManagedObjectContext? }

    @TaskLocal static var _performing: NSManagedObjectContext?

    /// The context whose `perform` or `performAndWait` block is running on this thread.
    static var _current: NSManagedObjectContext? { _performing }

    public init(concurrencyType ct: NSManagedObjectContextConcurrencyType) {
        _concurrencyType = ct
        _queue = ct == .privateQueueConcurrencyType ? DispatchQueue(label: "NSManagedObjectContext") : nil
        super.init()
        _queue?.setSpecific(key: _queueKey, value: ObjectIdentifier(self))
    }

    public convenience init(_ type: NSManagedObjectContext.ConcurrencyType) {
        self.init(concurrencyType: type.rawValue)
    }

    @available(*, deprecated, message: "Use init(concurrencyType:)")
    public convenience override init() {
        self.init(concurrencyType: .mainQueueConcurrencyType)
    }

    open var concurrencyType: NSManagedObjectContextConcurrencyType { _concurrencyType }

    /// The coordinator the context saves to; for a child context, its parent's.
    open var persistentStoreCoordinator: NSPersistentStoreCoordinator? {
        get { _locked { _parent?.persistentStoreCoordinator ?? _coordinator } }
        set {
            _locked {
                _coordinator = newValue
                _parent = nil
            }
            newValue?._register(self)
        }
    }

    /// The context this one saves to instead of a coordinator.
    open var parent: NSManagedObjectContext? {
        get { _locked { _parent } }
        set {
            _locked {
                _parent = newValue
                if newValue != nil { _coordinator = nil }
            }
            newValue?._locked { newValue?._children.append(WeakChild(context: self)) }
        }
    }

    open var name: String?
    open var userInfo: NSMutableDictionary { _userInfo }
    open var undoManager: UndoManager?
    /// The merge policy, an `NSMergePolicy` (the error policy by default).
    open var mergePolicy: Any = NSMergePolicy.error
    open var automaticallyMergesChangesFromParent = false
    /// Kept for compatibility: objects are kept until they're saved, reset or deleted.
    open var retainsRegisteredObjects = false
    open var stalenessInterval: TimeInterval = -1
    open var propagatesDeletesAtEndOfEvent = true
    open var shouldDeleteInaccessibleFaults = true
    open var transactionAuthor: String?
    open var queryGenerationToken: NSQueryGenerationToken? { nil }

    /// Reads always see the newest data here, so any token is accepted and nothing is pinned.
    open func setQueryGenerationFrom(_ generation: NSQueryGenerationToken?) throws {}

    var _model: NSManagedObjectModel? { persistentStoreCoordinator?.managedObjectModel }

    private var _source: _CDRowSource? { _locked { _parent ?? _coordinator } }

    func _locked<T>(_ body: () throws -> T) rethrows -> T {
        _lock.lock()
        defer { _lock.unlock() }
        return try body()
    }

    open func lock() { _lock.lock() }
    open func unlock() { _lock.unlock() }

    @available(*, deprecated, message: "Use performAndWait(_:)")
    open func tryLock() -> Bool { _lock.try() }

    // MARK: Queues

    // A main queue callback can run on a worker thread on Linux and Android. A synchronous
    // dispatch back to that queue would deadlock even when Thread.isMainThread is false.
    nonisolated(unsafe) private static let _mainQueueKey: DispatchSpecificKey<Bool> = {
        let key = DispatchSpecificKey<Bool>()
        DispatchQueue.main.setSpecific(key: key, value: true)
        return key
    }()

    private var _isOnQueue: Bool {
        if _queue != nil { return DispatchQueue.getSpecific(key: _queueKey) == ObjectIdentifier(self) }
        return Thread.isMainThread || DispatchQueue.getSpecific(key: Self._mainQueueKey) == true
    }

    /// Runs `block` on the context's queue, later.
    open func perform(_ block: @escaping @Sendable () -> Void) {
        let run = { self._run(block) }
        if let _queue { _queue.async(execute: run) } else { DispatchQueue.main.async(execute: run) }
    }

    /// Runs `block` on the context's queue and waits for it.
    open func performAndWait(_ block: @Sendable () -> Void) {
        _performAndWait(block)
    }

    @preconcurrency
    open func performAndWait<T>(_ block: @Sendable () throws -> T) rethrows -> T {
        try _performAndWait(block)
    }

    private func _performAndWait<T>(_ block: () throws -> T) rethrows -> T {
        if _isOnQueue { return try _run(block) }
        return try withoutActuallyEscaping(block) { escapable in
            if let _queue { return try _queue.sync { try self._run(escapable) } }
            return try DispatchQueue.main.sync { try self._run(escapable) }
        }
    }

    private func _run<T>(_ block: () throws -> T) rethrows -> T {
        try NSManagedObjectContext.$_performing.withValue(self) { try _locked(block) }
    }

    /// Runs `block` on the context's queue and returns what it returns. The calling task waits on the queue.
    @preconcurrency
    open func perform<T>(schedule: NSManagedObjectContext.ScheduledTaskType = .immediate, _ block: @escaping @Sendable () throws -> T) async rethrows -> T {
        if schedule == .enqueued {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                if let _queue { _queue.async { continuation.resume() } } else { DispatchQueue.main.async { continuation.resume() } }
            }
        }
        return try _performAndWait(block)
    }

    // MARK: Objects

    open var insertedObjects: Set<NSManagedObject> { _locked { Set(_inserted.values) } }
    open var updatedObjects: Set<NSManagedObject> { _locked { Set(_updated.values) } }
    open var deletedObjects: Set<NSManagedObject> { _locked { Set(_deleted.values) } }
    open var registeredObjects: Set<NSManagedObject> { _locked { Set(_registered.values) } }
    open var hasChanges: Bool { _locked { !_inserted.isEmpty || !_updated.isEmpty || !_deleted.isEmpty } }

    /// Adds `object` to the context; it's saved at the next save.
    open func insert(_ object: NSManagedObject) {
        _locked {
            let state = object.__cdState
            if let context = state.context, context !== self {
                preconditionFailure("An object can't be inserted into a second context")
            }
            if state.context === self, _registered[state.objectID] != nil {
                if state.isDeleted {
                    state.isDeleted = false
                    _deleted[ObjectIdentifier(object)] = nil
                }
                return
            }
            state.context = self
            state.isInserted = true
            _registered[state.objectID] = object
            _inserted[ObjectIdentifier(object)] = object
            _pending.inserted.append(object)
            _scheduleChangeNotification()
        }
        object.awakeFromInsert()
    }

    /// Marks `object` for deletion at the next save, applying its relationships' delete rules.
    open func delete(_ object: NSManagedObject) {
        _locked {
            let state = object.__cdState
            guard state.context === self, !state.isDeleted else { return }
            object.prepareForDeletion()
            state.isDeleted = true
            let key = ObjectIdentifier(object)
            if _inserted[key] != nil {
                _inserted[key] = nil
                _registered[state.objectID] = nil
            } else {
                _updated[key] = nil
                _deleted[key] = object
            }
            _pending.deleted.append(object)
            for relationship in object.entity.relationshipsByName.values {
                let related = object._relatedObjects(relationship.name)
                switch relationship.deleteRule {
                case .cascadeDeleteRule:
                    for other in related { delete(other) }
                case .nullifyDeleteRule:
                    if let inverse = relationship.inverseRelationship {
                        for other in related where !other.isDeleted { other._inverse(inverse, remove: object) }
                    }
                default: break
                }
            }
            _scheduleChangeNotification()
        }
    }

    /// The object for `objectID`: the registered one, else one filled from the saved row.
    open func object(with objectID: NSManagedObjectID) -> NSManagedObject {
        _locked {
            let id = _resolve(objectID)
            if let object = _registered[id] { return object }
            let row = _source?._row(for: id)
            let object = _makeObject(id: id, row: row)
            if row == nil { object.__cdState.isFault = true }
            return object
        }
    }

    /// The object for `objectID` if it's saved (or registered here); throws when it doesn't exist.
    open func existingObject(with objectID: NSManagedObjectID) throws -> NSManagedObject {
        try _locked {
            let id = _resolve(objectID)
            if let object = _registered[id], !object.__cdState.isFault { return object }
            guard let row = _source?._row(for: id) else {
                throw CocoaError(.managedObjectReferentialIntegrity, userInfo: [
                    NSAffectedObjectsErrorKey: [objectID],
                    NSLocalizedDescriptionKey: "No object exists for \(objectID.uriRepresentation().absoluteString)",
                ])
            }
            if let object = _registered[id] { object._load(row); return object }
            return _makeObject(id: id, row: row)
        }
    }

    open func registeredObject(for objectID: NSManagedObjectID) -> NSManagedObject? {
        _locked { _registered[_resolve(objectID)] }
    }

    private func _resolve(_ id: NSManagedObjectID) -> NSManagedObjectID {
        guard id.isTemporaryID, _registered[id] == nil else { return id }
        return _source?._permanentID(for: id) ?? id
    }

    /// Makes and registers the object for a saved row, of the entity's class.
    private func _makeObject(id: NSManagedObjectID, row: _CDRow?) -> NSManagedObject {
        let type = id.entity._managedObjectClass
        let object = type.init(_cdFetched: id.entity, objectID: id)
        object.__cdState.context = self
        if let row { object._load(row) }
        _registered[id] = object
        if row != nil { object.awakeFromFetch() }
        return object
    }

    /// Gives permanent IDs to `objects` now rather than at the save.
    open func obtainPermanentIDs(for objects: [NSManagedObject]) throws {
        guard let coordinator = persistentStoreCoordinator else {
            throw _CDErrors.store(.coreData, "The context has no persistent store coordinator")
        }
        try _locked {
            let map = try coordinator._permanentIDs(for: objects.map(\.objectID))
            _applyPermanentIDs(map)
        }
        for context in coordinator._liveContexts where context !== self {
            let map = context._locked { context._registered.keys.compactMap { id in coordinator._permanentID(for: id).map { (id, $0) } } }
            if !map.isEmpty { context._locked { context._applyPermanentIDs(Dictionary(map, uniquingKeysWith: { a, _ in a })) } }
        }
    }

    private func _applyPermanentIDs(_ map: [NSManagedObjectID: NSManagedObjectID]) {
        guard !map.isEmpty else { return }
        for (old, new) in map {
            guard let object = _registered.removeValue(forKey: old) else { continue }
            object.__cdState.objectID = new
            _registered[new] = object
        }
    }

    /// Records that `object` changed, for `updatedObjects` and the change notification.
    func _objectDidChange(_ object: NSManagedObject) {
        _locked {
            let key = ObjectIdentifier(object)
            guard _inserted[key] == nil, _deleted[key] == nil, !object.__cdState.isDeleted else { return }
            if _updated[key] == nil {
                _updated[key] = object
            }
            _pending.updated.append(object)
            _scheduleChangeNotification()
        }
    }

    /// Posts the objects-did-change notification on the context's queue after the current work, as iOS does at the
    /// end of an event.
    private func _scheduleChangeNotification() {
        guard !_changeNotificationScheduled else { return }
        _changeNotificationScheduled = true
        let post = { [weak self] in
            guard let self else { return }
            self.processPendingChanges()
        }
        if let _queue { _queue.async(execute: post) } else { DispatchQueue.main.async(execute: post) }
    }

    /// Posts the change notification for the changes made since the last one.
    open func processPendingChanges() {
        let pending: (inserted: [NSManagedObject], updated: [NSManagedObject], deleted: [NSManagedObject]) = _locked {
            _changeNotificationScheduled = false
            defer { _pending = ([], [], []) }
            return _pending
        }
        guard !pending.inserted.isEmpty || !pending.updated.isEmpty || !pending.deleted.isEmpty else { return }
        func unique(_ list: [NSManagedObject]) -> Set<NSManagedObject> { Set(list) }
        let deleted = unique(pending.deleted)
        let inserted = unique(pending.inserted).subtracting(deleted)
        let updated = unique(pending.updated).subtracting(inserted).subtracting(deleted)
        var info: [AnyHashable: Any] = ["managedObjectContext": self]
        if !inserted.isEmpty { info[NSInsertedObjectsKey] = inserted }
        if !updated.isEmpty { info[NSUpdatedObjectsKey] = updated }
        if !deleted.isEmpty { info[NSDeletedObjectsKey] = deleted }
        NotificationCenter.default.post(name: .NSManagedObjectContextObjectsDidChange, object: self, userInfo: info)
    }

    // MARK: Fetching

    /// The objects (or IDs, dictionaries or count) the request matches, with this context's unsaved changes.
    open func fetch<T: NSFetchRequestResult>(_ request: NSFetchRequest<T>) throws -> [T] {
        if let type = T.self as? NSManagedObject.Type, let entity = try? _entity(for: request) {
            _CDClassRegistry.shared.register(type, for: entity)
        }
        let results = try _fetchAny(request._erased(), source: nil)
        return results.compactMap { $0 as? T }
    }

    /// How many objects the request matches.
    open func count<T: NSFetchRequestResult>(for request: NSFetchRequest<T>) throws -> Int {
        let erased = request._erased()
        let copy = erased.copy() as! NSFetchRequest<NSFetchRequestResult>
        copy.resultType = .managedObjectIDResultType
        return try _fetchAny(copy, source: nil).count
    }

    private func _entity(for request: NSFetchRequest<NSFetchRequestResult>) throws -> NSEntityDescription {
        if let entity = request.entity { return entity }
        guard let model = _model else { throw _CDErrors.store(.coreData, "The context has no persistent store coordinator") }
        guard let name = request.entityName, let entity = model.entitiesByName[name] else {
            throw _CDErrors.store(.coreData, "The fetch request names no entity of the model (\(request.entityName ?? "none"))")
        }
        return entity
    }

    private func _entity<T>(for request: NSFetchRequest<T>) throws -> NSEntityDescription {
        try _entity(for: request._erased())
    }

    /// The objects matching `request`, as its result type asks. `source` is the object a fetched property belongs to.
    func _fetchAny(_ request: NSFetchRequest<NSFetchRequestResult>, source: NSManagedObject?) throws -> [Any] {
        let entity = try _entity(for: request)
        let objects: [NSManagedObject] = try _locked {
            let entities = request.includesSubentities ? entity._selfAndSubentities : [entity]
            let names = Set(entities.compactMap(\.name))
            var candidates: [NSManagedObject] = []
            var seen = Set<NSManagedObjectID>()
            for (id, row) in _source?._rows(for: entities, stores: request.affectedStores) ?? [] {
                seen.insert(id)
                if let object = _registered[id] {
                    if object.__cdState.isDeleted && request.includesPendingChanges { continue }
                    if object.__cdState.isFault || request.shouldRefreshRefetchedObjects { object._load(row) }
                    candidates.append(object)
                } else {
                    candidates.append(_makeObject(id: id, row: row))
                }
            }
            if request.includesPendingChanges {
                for object in _inserted.values where !seen.contains(object.objectID) {
                    if let name = object.entity.name, names.contains(name) { candidates.append(object) }
                }
            }
            return candidates
        }
        let variables: [String: Any] = source.map { ["FETCH_SOURCE": $0] } ?? [:]
        var matching = objects.filter { object in
            guard let predicate = request.predicate else { return true }
            return predicate.evaluate(with: object, substitutionVariables: variables)
        }
        if let descriptors = request.sortDescriptors, !descriptors.isEmpty {
            matching = matching.enumerated().sorted { a, b in
                for descriptor in descriptors {
                    let order = descriptor.compare(a.element, to: b.element)
                    if order != .orderedSame { return order == .orderedAscending }
                }
                return a.offset < b.offset
            }.map(\.element)
        }
        if request.fetchOffset > 0 { matching = Array(matching.dropFirst(request.fetchOffset)) }
        if request.fetchLimit > 0, request.resultType != .countResultType { matching = Array(matching.prefix(request.fetchLimit)) }
        switch request.resultType {
        case .managedObjectIDResultType:
            return matching.map(\.objectID)
        case .countResultType:
            let count = request.fetchLimit > 0 ? min(matching.count, request.fetchLimit) : matching.count
            return [NSNumber(value: count)]
        case .dictionaryResultType:
            return _dictionaries(matching, request: request, entity: entity)
        default:
            return matching
        }
    }

    private func _dictionaries(_ objects: [NSManagedObject], request: NSFetchRequest<NSFetchRequestResult>, entity: NSEntityDescription) -> [Any] {
        let keys: [String] = (request.propertiesToFetch ?? entity.properties.filter { $0 is NSAttributeDescription }.map(\.name)).compactMap {
            ($0 as? String) ?? ($0 as? NSPropertyDescription)?.name
        }
        var rows: [NSDictionary] = []
        for object in objects {
            let dictionary = NSMutableDictionary()
            for key in keys {
                let path = _PredicateKeyPath.components(key)
                var value = path.count == 1 ? object.value(forKey: key) : _PredicateKeyPath.value(of: object, path: path)
                if let related = value as? NSManagedObject { value = related.objectID }
                if let value, !(value is NSSet), !(value is NSOrderedSet) { dictionary[key] = value }
            }
            rows.append(dictionary)
        }
        if request.returnsDistinctResults {
            var distinct: [NSDictionary] = []
            for row in rows where !distinct.contains(where: { $0.isEqual(row) }) { distinct.append(row) }
            rows = distinct
        }
        return rows
    }

    /// Runs a store request: a fetch, an asynchronous fetch, a batch delete, update or insert, or a save.
    open func execute(_ request: NSPersistentStoreRequest) throws -> NSPersistentStoreResult {
        switch request {
        case let fetch as NSFetchRequest<NSFetchRequestResult>:
            let results = try _fetchAny(fetch, source: nil)
            return _CDFetchResult(results: results)
        case let batch as NSBatchDeleteRequest:
            return try _batchDelete(batch)
        case let batch as NSBatchUpdateRequest:
            return try _batchUpdate(batch)
        case let batch as NSBatchInsertRequest:
            return try _batchInsert(batch)
        case is NSSaveChangesRequest:
            try save()
            return NSPersistentStoreResult()
        case let history as NSPersistentHistoryChangeRequest:
            guard let coordinator = persistentStoreCoordinator else { throw _CDErrors.store(.coreData, "No coordinator") }
            return try coordinator._execute(history, in: self)
        default:
            if let async = request as? _CDAsynchronousRequest { return async._start(in: self) }
            throw _CDErrors.store(.persistentStoreUnsupportedRequestType, "The request type isn't supported")
        }
    }

    private func _batchDelete(_ request: NSBatchDeleteRequest) throws -> NSBatchDeleteResult {
        guard let coordinator = persistentStoreCoordinator else { throw _CDErrors.store(.coreData, "No coordinator") }
        var ids: [NSManagedObjectID]
        if let given = request._objectIDs {
            ids = given
        } else {
            let fetch = request.fetchRequest.copy() as! NSFetchRequest<NSFetchRequestResult>
            fetch.resultType = .managedObjectIDResultType
            fetch.includesPendingChanges = false
            ids = try _fetchAny(fetch, source: nil).compactMap { $0 as? NSManagedObjectID }
        }
        ids = ids.filter { !$0.isTemporaryID }
        try coordinator._deleteRows(ids, author: transactionAuthor, contextName: name)
        switch request.resultType {
        case .resultTypeObjectIDs: return NSBatchDeleteResult(result: ids, type: .resultTypeObjectIDs)
        case .resultTypeCount: return NSBatchDeleteResult(result: ids.count, type: .resultTypeCount)
        case .resultTypeStatusOnly: return NSBatchDeleteResult(result: true, type: .resultTypeStatusOnly)
        }
    }

    private func _batchUpdate(_ request: NSBatchUpdateRequest) throws -> NSBatchUpdateResult {
        guard let coordinator = persistentStoreCoordinator else { throw _CDErrors.store(.coreData, "No coordinator") }
        request._resolve(coordinator.managedObjectModel)
        guard let entity = request._resolvedEntity else { throw _CDErrors.store(.coreData, "Unknown entity \(request.entityName)") }
        let entities = request.includesSubentities ? entity._selfAndSubentities : [entity]
        var changed: [(NSManagedObjectID, _CDRow)] = []
        for (id, row) in coordinator._rows(for: entities, stores: request.affectedStores) {
            let snapshot = NSDictionary(dictionary: row.filter { !($0.value is [NSManagedObjectID]) })
            if let predicate = request.predicate, !predicate.evaluate(with: snapshot) { continue }
            var row = row
            for (key, value) in request.propertiesToUpdate ?? [:] {
                guard let name = (key as? String) ?? (key as? NSPropertyDescription)?.name else { continue }
                let attribute = id.entity.attributesByName[name]
                let newValue: Any? = value is NSNull ? nil : value
                row[name] = attribute?._normalized(newValue) ?? newValue
            }
            changed.append((id, row))
        }
        try coordinator._writeRows(changed, author: transactionAuthor, contextName: name)
        switch request.resultType {
        case .updatedObjectIDsResultType: return NSBatchUpdateResult(result: changed.map(\.0), type: .updatedObjectIDsResultType)
        case .updatedObjectsCountResultType: return NSBatchUpdateResult(result: changed.count, type: .updatedObjectsCountResultType)
        case .statusOnlyResultType: return NSBatchUpdateResult(result: true, type: .statusOnlyResultType)
        }
    }

    private func _batchInsert(_ request: NSBatchInsertRequest) throws -> NSBatchInsertResult {
        guard let coordinator = persistentStoreCoordinator else { throw _CDErrors.store(.coreData, "No coordinator") }
        request._resolve(coordinator.managedObjectModel)
        guard let entity = request.entity else { throw _CDErrors.store(.coreData, "Unknown entity \(request.entityName)") }
        var dictionaries: [[String: Any]] = request.objectsToInsert ?? []
        if let handler = request.dictionaryHandler {
            while true {
                let dictionary = NSMutableDictionary()
                if handler(dictionary) { break }
                var row: [String: Any] = [:]
                for (key, value) in dictionary { if let key = key as? String { row[key] = value } }
                dictionaries.append(row)
            }
        }
        if let handler = request.managedObjectHandler {
            while true {
                let object = NSManagedObject._make(entity._managedObjectClass, entity: entity, insertInto: nil)
                if handler(object) { break }
                dictionaries.append(object._row().filter { !($0.value is [NSManagedObjectID]) })
            }
        }
        var rows: [(NSManagedObjectID, _CDRow)] = []
        for dictionary in dictionaries {
            var row: _CDRow = [:]
            for (name, attribute) in entity.attributesByName {
                if let value = dictionary[name] ?? attribute.defaultValue { row[name] = attribute._normalized(value) }
            }
            let temporary = NSManagedObjectID(entity: entity, key: .temporary(UUID()), store: nil)
            guard let id = try coordinator._permanentIDs(for: [temporary])[temporary] else { continue }
            rows.append((id, row))
        }
        _ = try coordinator._save(inserted: rows, updated: [], deleted: [], mergePolicy: NSMergePolicy.from(mergePolicy),
                                  author: transactionAuthor, contextName: name)
        switch request.resultType {
        case .objectIDs: return NSBatchInsertResult(result: rows.map(\.0), type: .objectIDs)
        case .count: return NSBatchInsertResult(result: rows.count, type: .count)
        case .statusOnly: return NSBatchInsertResult(result: true, type: .statusOnly)
        }
    }

    // MARK: Saving

    /// Saves the changes to the parent context or the coordinator's stores. Validation errors and store errors
    /// are thrown, and the changes stay in the context.
    open func save() throws {
        guard hasChanges else { return }
        NotificationCenter.default.post(name: .NSManagedObjectContextWillSave, object: self)
        processPendingChanges()
        let (inserted, updated, deleted) = _locked { (Array(_inserted.values), Array(_updated.values), Array(_deleted.values)) }
        for object in inserted + updated + deleted { object.willSave() }
        var errors: [Error] = []
        for object in inserted { do { try object.validateForInsert() } catch { errors.append(error) } }
        for object in updated { do { try object.validateForUpdate() } catch { errors.append(error) } }
        for object in deleted { do { try object.validateForDelete() } catch { errors.append(error) } }
        if errors.count == 1 { throw errors[0] }
        if errors.count > 1 { throw _CDErrors.multiple(errors) }

        if let parent {
            parent._applyChildChanges(inserted: inserted.map { ($0.objectID, $0._row()) },
                                      updated: updated.map { ($0.objectID, $0._row()) },
                                      deleted: deleted.map(\.objectID))
        } else {
            guard let coordinator = persistentStoreCoordinator else {
                throw _CDErrors.store(.coreData, "The context has no persistent store coordinator")
            }
            guard !coordinator.persistentStores.isEmpty else {
                throw _CDErrors.store(.persistentStoreSave, "The coordinator has no persistent stores")
            }
            try _locked {
                let map = try coordinator._permanentIDs(for: inserted.map(\.objectID))
                _applyPermanentIDs(map)
                func remap(_ row: _CDRow) -> _CDRow {
                    row.mapValues { value in
                        guard let ids = value as? [NSManagedObjectID] else { return value }
                        return ids.map { id in map[id] ?? coordinator._permanentID(for: id) ?? id }
                    }
                }
                let merged = try coordinator._save(inserted: inserted.map { ($0.objectID, remap($0._row())) },
                                                   updated: updated.map { ($0.objectID, remap($0._row())) },
                                                   deleted: deleted.map(\.objectID),
                                                   mergePolicy: NSMergePolicy.from(mergePolicy),
                                                   author: transactionAuthor, contextName: name)
                // An inserted object a uniqueness constraint merged into a saved one takes that one's ID.
                for (old, new) in merged {
                    guard let object = _registered.removeValue(forKey: old) else { continue }
                    if let existing = _registered[new], existing !== object {
                        existing._load(coordinator._row(for: new) ?? existing._row())
                    }
                    object.__cdState.objectID = new
                    _registered[new] = object
                }
            }
        }
        let historyToken = parent == nil ? persistentStoreCoordinator?._historyToken(for: nil) : nil
        let notification: Notification = _locked {
            for object in inserted + updated {
                object.__cdState.committed = object._row()
                object.__cdState.changedKeys = []
                object.__cdState.isInserted = false
            }
            for object in deleted {
                _registered[object.objectID] = nil
                object.__cdState.context = nil
            }
            _inserted = [:]
            _updated = [:]
            _deleted = [:]
            var info: [AnyHashable: Any] = ["managedObjectContext": self]
            info[NSInsertedObjectsKey] = Set(inserted)
            info[NSUpdatedObjectsKey] = Set(updated)
            info[NSDeletedObjectsKey] = Set(deleted)
            if let historyToken { info[NSPersistentHistoryTokenKey] = historyToken }
            return Notification(name: .NSManagedObjectContextDidSave, object: self, userInfo: info)
        }
        for object in inserted + updated + deleted { object.didSave() }
        NotificationCenter.default.post(notification)
        var idInfo: [AnyHashable: Any] = [:]
        idInfo[NSInsertedObjectIDsKey] = Set(inserted.map(\.objectID))
        idInfo[NSUpdatedObjectIDsKey] = Set(updated.map(\.objectID))
        idInfo[NSDeletedObjectIDsKey] = Set(deleted.map(\.objectID))
        if let historyToken { idInfo[NSPersistentHistoryTokenKey] = historyToken }
        NotificationCenter.default.post(name: .NSManagedObjectContextDidSaveObjectIDs, object: self, userInfo: idInfo)
        if let parent {
            parent._notifyChildren(notification, except: self)
        } else {
            persistentStoreCoordinator?._didSave(notification, from: self)
            _notifyChildren(notification, except: nil)
        }
    }

    /// Takes a child context's saved changes as this context's own unsaved ones.
    private func _applyChildChanges(inserted: [(NSManagedObjectID, _CDRow)], updated: [(NSManagedObjectID, _CDRow)], deleted: [NSManagedObjectID]) {
        _locked {
            for (id, row) in inserted + updated {
                let object = _registered[id] ?? {
                    if inserted.contains(where: { $0.0 == id }) {
                        let made = id.entity._managedObjectClass.init(_cdFetched: id.entity, objectID: id)
                        made.__cdState.context = self
                        made.__cdState.isInserted = true
                        _registered[id] = made
                        _inserted[ObjectIdentifier(made)] = made
                        return made
                    }
                    return self.object(with: id)
                }()
                let committed = object.__cdState.committed
                let changed = Set(row.keys).union(object.__cdState.values.keys).filter { key in
                    !_PredicateValues.equal(row[key], committed[key], [])
                        || (row[key] as? [NSManagedObjectID]) != (committed[key] as? [NSManagedObjectID])
                }
                object._load(row)
                object.__cdState.committed = committed
                object.__cdState.changedKeys = Set(changed)
                if !object.__cdState.isInserted {
                    _updated[ObjectIdentifier(object)] = object
                }
                _pending.updated.append(object)
            }
            for id in deleted {
                if let object = _registered[id] ?? (_source?._row(for: id) != nil ? self.object(with: id) : nil) {
                    object.__cdState.isDeleted = true
                    let key = ObjectIdentifier(object)
                    if _inserted.removeValue(forKey: key) != nil {
                        _registered[id] = nil
                    } else {
                        _updated[key] = nil
                        _deleted[key] = object
                    }
                    _pending.deleted.append(object)
                }
            }
            _scheduleChangeNotification()
        }
    }

    private func _notifyChildren(_ notification: Notification, except: NSManagedObjectContext?) {
        let children = _locked { _children.compactMap(\.context) }
        nonisolated(unsafe) let notification = notification
        for child in children where child !== except && child.automaticallyMergesChangesFromParent {
            child.perform { child.mergeChanges(fromContextDidSave: notification) }
        }
    }

    /// Drops the unsaved changes: inserted objects leave, others go back to their saved values.
    open func rollback() {
        let refreshed: [NSManagedObject] = _locked {
            for object in _inserted.values {
                _registered[object.objectID] = nil
                object.__cdState.context = nil
                object.__cdState.isInserted = false
            }
            let changed = Array(_updated.values) + Array(_deleted.values)
            for object in changed {
                object.__cdState.isDeleted = false
                object._load(object.__cdState.committed)
                object.awake(fromSnapshotEvents: .rollback)
            }
            _inserted = [:]
            _updated = [:]
            _deleted = [:]
            _pending = ([], [], [])
            return changed
        }
        if !refreshed.isEmpty {
            NotificationCenter.default.post(name: .NSManagedObjectContextObjectsDidChange, object: self,
                                            userInfo: [NSRefreshedObjectsKey: Set(refreshed)])
        }
    }

    /// Forgets every object, saved or not.
    open func reset() {
        _locked {
            for object in _registered.values { object.__cdState.context = nil }
            _registered = [:]
            _inserted = [:]
            _updated = [:]
            _deleted = [:]
            _pending = ([], [], [])
        }
        NotificationCenter.default.post(name: .NSManagedObjectContextObjectsDidChange, object: self,
                                        userInfo: [NSInvalidatedAllObjectsKey: true])
    }

    /// Reads `object`'s saved values again; with `flag`, its unsaved changes are kept on top.
    open func refresh(_ object: NSManagedObject, mergeChanges flag: Bool) {
        _locked {
            guard object.__cdState.context === self else { return }
            let changes = flag ? object.__cdState.changedKeys.reduce(into: [String: Any]()) { $0[$1] = object.__cdState.values[$1] } : [:]
            let keys = object.__cdState.changedKeys
            object.willTurnIntoFault()
            object._load(_source?._row(for: object.objectID) ?? object.__cdState.committed)
            object.didTurnIntoFault()
            if flag && !keys.isEmpty {
                for (key, value) in changes { object.__cdState.values[key] = value }
                object.__cdState.changedKeys = keys
            } else if !object.__cdState.isInserted {
                _updated[ObjectIdentifier(object)] = nil
            }
            object.awake(fromSnapshotEvents: .refresh)
        }
    }

    open func refreshAllObjects() {
        for object in registeredObjects where !object.hasChanges { refresh(object, mergeChanges: true) }
    }

    /// Brings in the changes another context saved (from its did-save notification), and posts this context's
    /// objects-did-change notification for them.
    open func mergeChanges(fromContextDidSave notification: Notification) {
        let info = notification.userInfo ?? [:]
        func ids(_ objectsKey: String, _ idsKey: String) -> [NSManagedObjectID] {
            var result = ((info[objectsKey] as? Set<NSManagedObject>) ?? []).map(\.objectID)
            result += (info[idsKey] as? Set<NSManagedObjectID>) ?? []
            result += (info[idsKey] as? [NSManagedObjectID]) ?? []
            if let urls = info[idsKey] as? [URL] {
                result += urls.compactMap { persistentStoreCoordinator?.managedObjectID(forURIRepresentation: $0) }
            }
            return result
        }
        _merge(inserted: ids(NSInsertedObjectsKey, NSInsertedObjectIDsKey), updated: ids(NSUpdatedObjectsKey, NSUpdatedObjectIDsKey),
               deleted: ids(NSDeletedObjectsKey, NSDeletedObjectIDsKey))
    }

    /// Merges saved changes into each of `contexts`. The data has object ID URIs or IDs under the change keys.
    open class func mergeChanges(fromRemoteContextSave changeNotificationData: [AnyHashable: Any], into contexts: [NSManagedObjectContext]) {
        nonisolated(unsafe) let data = changeNotificationData
        for context in contexts {
            context.performAndWait {
                context.mergeChanges(fromContextDidSave: Notification(name: .NSManagedObjectContextDidSave, object: nil, userInfo: data))
            }
        }
    }

    private func _merge(inserted: [NSManagedObjectID], updated: [NSManagedObjectID], deleted: [NSManagedObjectID]) {
        var refreshed = Set<NSManagedObject>(), removed = Set<NSManagedObject>(), added = Set<NSManagedObject>()
        _locked {
            for id in updated + inserted {
                guard let object = _registered[_resolve(id)] else { continue }
                if let row = _source?._row(for: object.objectID) {
                    let keep = object.__cdState.changedKeys.reduce(into: [String: Any]()) { $0[$1] = object.__cdState.values[$1] }
                    object._load(row)
                    for (key, value) in keep { object.__cdState.values[key] = value }
                    object.__cdState.changedKeys = Set(keep.keys)
                    object.objectWillChange.send()
                    refreshed.insert(object)
                }
            }
            for id in inserted where _registered[_resolve(id)] == nil {
                if _source?._row(for: id) != nil { added.insert(object(with: id)) }
            }
            for id in deleted {
                guard let object = _registered[_resolve(id)] else { continue }
                _registered[object.objectID] = nil
                _updated[ObjectIdentifier(object)] = nil
                object.__cdState.isDeleted = true
                removed.insert(object)
            }
        }
        guard !refreshed.isEmpty || !removed.isEmpty || !added.isEmpty else {
            NotificationCenter.default.post(name: .NSManagedObjectContextDidMergeChangesObjectIDs, object: self)
            return
        }
        var info: [AnyHashable: Any] = ["managedObjectContext": self]
        if !refreshed.isEmpty { info[NSRefreshedObjectsKey] = refreshed }
        if !removed.isEmpty { info[NSDeletedObjectsKey] = removed }
        if !added.isEmpty { info[NSInsertedObjectsKey] = added }
        NotificationCenter.default.post(name: .NSManagedObjectContextObjectsDidChange, object: self, userInfo: info)
        NotificationCenter.default.post(name: .NSManagedObjectContextDidMergeChangesObjectIDs, object: self, userInfo: [
            NSUpdatedObjectIDsKey: Set(refreshed.map(\.objectID)), NSDeletedObjectIDsKey: Set(removed.map(\.objectID)),
            NSInsertedObjectIDsKey: Set(added.map(\.objectID)),
        ])
    }

    // MARK: Undo and the rest

    open func undo() { undoManager?.undo() }
    open func redo() { undoManager?.redo() }

    /// Puts a newly inserted object in `store`; stores are chosen by configuration here.
    open func assign(_ object: Any, to store: NSPersistentStore) {}

    /// Conflicts are checked at save, so this does nothing.
    open func detectConflicts(for object: NSManagedObject) {}

    open func shouldHandleInaccessibleFault(_ fault: NSManagedObject, for oid: NSManagedObjectID, triggeredByProperty property: NSPropertyDescription?) -> Bool {
        shouldDeleteInaccessibleFaults
    }

    open func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [String: Any]?, context: UnsafeMutableRawPointer?) {}
}

extension NSManagedObjectContext: _CDRowSource {
    /// A child context reads this context's objects as they are now, unsaved changes included.
    func _row(for id: NSManagedObjectID) -> _CDRow? {
        _locked {
            let id = _resolve(id)
            if let object = _registered[id] {
                if object.__cdState.isDeleted { return nil }
                if object.hasChanges || object.__cdState.isInserted { return object._row() }
            }
            return _source?._row(for: id)
        }
    }

    func _rows(for entities: [NSEntityDescription], stores: [NSPersistentStore]?) -> [(NSManagedObjectID, _CDRow)] {
        _locked {
            var result: [(NSManagedObjectID, _CDRow)] = []
            var seen = Set<NSManagedObjectID>()
            for (id, row) in _source?._rows(for: entities, stores: stores) ?? [] {
                seen.insert(id)
                if let object = _registered[id] {
                    if object.__cdState.isDeleted { continue }
                    result.append((id, object.hasChanges ? object._row() : row))
                } else {
                    result.append((id, row))
                }
            }
            let names = Set(entities.compactMap(\.name))
            for object in _inserted.values where !seen.contains(object.objectID) {
                if let name = object.entity.name, names.contains(name) { result.append((object.objectID, object._row())) }
            }
            return result
        }
    }

    func _permanentID(for id: NSManagedObjectID) -> NSManagedObjectID? { _source?._permanentID(for: id) }
}

/// What `execute(_:)` gives for a fetch request.
final class _CDFetchResult: NSPersistentStoreResult {
    let results: [Any]
    init(results: [Any]) {
        self.results = results
        super.init()
    }
}

/// Asynchronous fetch requests, whatever their result type.
protocol _CDAsynchronousRequest {
    func _start(in context: NSManagedObjectContext) -> NSPersistentStoreResult
}

extension NSAsynchronousFetchRequest: _CDAsynchronousRequest {
    func _start(in context: NSManagedObjectContext) -> NSPersistentStoreResult { _run(in: context) }
}
