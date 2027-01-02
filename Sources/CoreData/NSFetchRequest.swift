import Foundation

/// The kind of request a store runs.
public enum NSPersistentStoreRequestType: UInt, @unchecked Sendable {
    case fetchRequestType = 1
    case saveRequestType = 2
    case batchInsertRequestType = 5
    case batchUpdateRequestType = 6
    case batchDeleteRequestType = 7
}

/// A request a context passes to its stores.
open class NSPersistentStoreRequest: NSObject, NSCopying {
    public override init() { super.init() }

    /// The stores to run in; all of the coordinator's when nil.
    open var affectedStores: [NSPersistentStore]?

    open var requestType: NSPersistentStoreRequestType { .fetchRequestType }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = NSPersistentStoreRequest()
        copy.affectedStores = affectedStores
        return copy
    }
}

/// What a store request gives back.
open class NSPersistentStoreResult: NSObject {
    public override init() { super.init() }
}

/// What a fetch returns.
public struct NSFetchRequestResultType: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static var managedObjectResultType: NSFetchRequestResultType { .init(rawValue: 0) }
    public static var managedObjectIDResultType: NSFetchRequestResultType { .init(rawValue: 1) }
    public static var dictionaryResultType: NSFetchRequestResultType { .init(rawValue: 2) }
    public static var countResultType: NSFetchRequestResultType { .init(rawValue: 4) }
}

/// Which objects of an entity to fetch, in what order, and as what.
open class NSFetchRequest<ResultType: NSFetchRequestResult>: NSPersistentStoreRequest {
    var _entityName: String?
    private var _entity: NSEntityDescription?

    public override init() { super.init() }

    /// A request for the objects of the entity `entityName`.
    public convenience init(entityName: String) {
        self.init()
        _entityName = entityName
    }

    open var entity: NSEntityDescription? {
        get { _entity }
        set {
            _entity = newValue
            if let name = newValue?.name { _entityName = name }
            if let entity = newValue, let type = ResultType.self as? NSManagedObject.Type {
                _CDClassRegistry.shared.register(type, for: entity)
            }
        }
    }

    open var entityName: String? { _entity?.name ?? _entityName }

    open var predicate: NSPredicate?
    open var sortDescriptors: [NSSortDescriptor]?
    open var fetchLimit: Int = 0
    open var fetchOffset: Int = 0
    /// Kept for compatibility: objects are read whole, so batches change nothing.
    open var fetchBatchSize: Int = 0
    open var resultType: NSFetchRequestResultType = .managedObjectResultType
    open var includesSubentities = true
    open var includesPropertyValues = true
    open var returnsObjectsAsFaults = true
    open var relationshipKeyPathsForPrefetching: [String]?
    open var includesPendingChanges = true
    open var returnsDistinctResults = false
    /// Names of properties, or property descriptions, for dictionary results.
    open var propertiesToFetch: [Any]?
    open var propertiesToGroupBy: [Any]?
    open var havingPredicate: NSPredicate?
    open var shouldRefreshRefetchedObjects = false

    open override var requestType: NSPersistentStoreRequestType { .fetchRequestType }

    /// Runs the request in the context whose `perform` block is running.
    open func execute() throws -> [ResultType] {
        guard let context = NSManagedObjectContext._current else {
            throw _CDErrors.store(.coreData, "execute() runs only inside a context's perform or performAndWait block")
        }
        return try context.fetch(self)
    }

    open override func copy(with zone: NSZone? = nil) -> Any {
        let copy = NSFetchRequest<ResultType>()
        copy._entityName = _entityName
        copy._entity = _entity
        copy.affectedStores = affectedStores
        copy.predicate = predicate
        copy.sortDescriptors = sortDescriptors
        copy.fetchLimit = fetchLimit
        copy.fetchOffset = fetchOffset
        copy.fetchBatchSize = fetchBatchSize
        copy.resultType = resultType
        copy.includesSubentities = includesSubentities
        copy.includesPropertyValues = includesPropertyValues
        copy.returnsObjectsAsFaults = returnsObjectsAsFaults
        copy.relationshipKeyPathsForPrefetching = relationshipKeyPathsForPrefetching
        copy.includesPendingChanges = includesPendingChanges
        copy.returnsDistinctResults = returnsDistinctResults
        copy.propertiesToFetch = propertiesToFetch
        copy.propertiesToGroupBy = propertiesToGroupBy
        copy.havingPredicate = havingPredicate
        copy.shouldRefreshRefetchedObjects = shouldRefreshRefetchedObjects
        return copy
    }

    /// The same request with another result type, for the context's untyped fetch.
    func _erased() -> NSFetchRequest<NSFetchRequestResult> {
        if let same = self as? NSFetchRequest<NSFetchRequestResult> { return same }
        let copy = NSFetchRequest<NSFetchRequestResult>()
        copy._entityName = _entityName
        copy._entity = _entity
        copy.affectedStores = affectedStores
        copy.predicate = predicate
        copy.sortDescriptors = sortDescriptors
        copy.fetchLimit = fetchLimit
        copy.fetchOffset = fetchOffset
        copy.resultType = resultType
        copy.includesSubentities = includesSubentities
        copy.includesPendingChanges = includesPendingChanges
        copy.returnsDistinctResults = returnsDistinctResults
        copy.propertiesToFetch = propertiesToFetch
        copy.propertiesToGroupBy = propertiesToGroupBy
        copy.havingPredicate = havingPredicate
        return copy
    }
}

// MARK: Asynchronous fetches

/// The result of a request that runs in the background.
open class NSPersistentStoreAsynchronousResult: NSPersistentStoreResult {
    let _context: NSManagedObjectContext
    var _error: Error?
    let _progress: Progress?
    var _cancelled = false

    init(context: NSManagedObjectContext, progress: Progress?) {
        _context = context
        _progress = progress
        super.init()
    }

    open var managedObjectContext: NSManagedObjectContext { _context }
    open var operationError: (any Error)? { _error }
    open var progress: Progress? { _progress }

    /// Stops the request if it hasn't run yet.
    open func cancel() {
        _cancelled = true
        _progress?.cancel()
    }
}

public typealias NSPersistentStoreAsynchronousFetchResultCompletionBlock = (NSAsynchronousFetchResult<NSFetchRequestResult>) -> Void

/// A fetch that runs on its context's queue and hands its results to a completion block.
open class NSAsynchronousFetchRequest<ResultType: NSFetchRequestResult>: NSPersistentStoreRequest {
    private let _fetchRequest: NSFetchRequest<ResultType>
    let _completion: ((NSAsynchronousFetchResult<ResultType>) -> Void)?

    public init(fetchRequest request: NSFetchRequest<ResultType>, completionBlock blk: ((NSAsynchronousFetchResult<ResultType>) -> Void)? = nil) {
        _fetchRequest = request
        _completion = blk
        super.init()
    }

    open var fetchRequest: NSFetchRequest<ResultType> { _fetchRequest }

    open var completionBlock: NSPersistentStoreAsynchronousFetchResultCompletionBlock? {
        guard let completion = _completion else { return nil }
        return { result in
            if let typed = result as? NSAsynchronousFetchResult<ResultType> { completion(typed) }
        }
    }

    /// A guess at how many objects match, for the progress; 0 when unknown.
    open var estimatedResultCount: Int = 0

    open override var requestType: NSPersistentStoreRequestType { .fetchRequestType }

    open override func copy(with zone: NSZone? = nil) -> Any {
        let copy = NSAsynchronousFetchRequest(fetchRequest: _fetchRequest, completionBlock: _completion)
        copy.estimatedResultCount = estimatedResultCount
        copy.affectedStores = affectedStores
        return copy
    }

    /// Runs the fetch on `context`'s queue and calls the completion block there.
    func _run(in context: NSManagedObjectContext) -> NSAsynchronousFetchResult<ResultType> {
        let progress = Progress(totalUnitCount: Int64(max(estimatedResultCount, 1)))
        let result = NSAsynchronousFetchResult<ResultType>(request: self, context: context, progress: progress)
        context.perform {
            guard !result._cancelled else { return }
            do {
                result._final = try context.fetch(self._fetchRequest)
            } catch {
                result._error = error
            }
            progress.completedUnitCount = progress.totalUnitCount
            self._completion?(result)
        }
        return result
    }
}

/// What an asynchronous fetch found.
open class NSAsynchronousFetchResult<ResultType: NSFetchRequestResult>: NSPersistentStoreAsynchronousResult {
    private let _request: NSAsynchronousFetchRequest<ResultType>
    var _final: [ResultType]?

    init(request: NSAsynchronousFetchRequest<ResultType>, context: NSManagedObjectContext, progress: Progress?) {
        _request = request
        super.init(context: context, progress: progress)
    }

    open var fetchRequest: NSAsynchronousFetchRequest<ResultType> { _request }
    open var finalResult: [ResultType]? { _final }
}

// MARK: Saving

/// The changes a context hands its store when it saves.
open class NSSaveChangesRequest: NSPersistentStoreRequest {
    private let _inserted: Set<NSManagedObject>?
    private let _updated: Set<NSManagedObject>?
    private let _deleted: Set<NSManagedObject>?
    private let _locked: Set<NSManagedObject>?

    public init(inserted insertedObjects: Set<NSManagedObject>?, updated updatedObjects: Set<NSManagedObject>?, deleted deletedObjects: Set<NSManagedObject>?, locked lockedObjects: Set<NSManagedObject>?) {
        _inserted = insertedObjects
        _updated = updatedObjects
        _deleted = deletedObjects
        _locked = lockedObjects
        super.init()
    }

    open var insertedObjects: Set<NSManagedObject>? { _inserted }
    open var updatedObjects: Set<NSManagedObject>? { _updated }
    open var deletedObjects: Set<NSManagedObject>? { _deleted }
    open var lockedObjects: Set<NSManagedObject>? { _locked }

    open override var requestType: NSPersistentStoreRequestType { .saveRequestType }
}

// MARK: Batch requests

public enum NSBatchDeleteRequestResultType: UInt, @unchecked Sendable {
    case resultTypeStatusOnly = 0
    case resultTypeObjectIDs = 1
    case resultTypeCount = 2
}

/// Deletes every object a fetch matches (or the given objects) straight in the store, without loading them into a
/// context. Contexts don't see the change until they merge it or refetch.
open class NSBatchDeleteRequest: NSPersistentStoreRequest {
    private let _fetch: NSFetchRequest<NSFetchRequestResult>
    let _objectIDs: [NSManagedObjectID]?

    public init(fetchRequest fetch: NSFetchRequest<NSFetchRequestResult>) {
        _fetch = fetch
        _objectIDs = nil
        super.init()
    }

    public convenience init(objectIDs objects: [NSManagedObjectID]) {
        let fetch = NSFetchRequest<NSFetchRequestResult>()
        fetch.entity = objects.first?.entity
        self.init(fetchRequest: fetch, objectIDs: objects)
    }

    private init(fetchRequest fetch: NSFetchRequest<NSFetchRequestResult>, objectIDs: [NSManagedObjectID]) {
        _fetch = fetch
        _objectIDs = objectIDs
        super.init()
    }

    open var fetchRequest: NSFetchRequest<NSFetchRequestResult> { _fetch }
    open var resultType: NSBatchDeleteRequestResultType = .resultTypeStatusOnly

    open override var requestType: NSPersistentStoreRequestType { .batchDeleteRequestType }
}

/// What a batch delete did.
open class NSBatchDeleteResult: NSPersistentStoreResult {
    private let _result: Any?
    private let _type: NSBatchDeleteRequestResultType

    init(result: Any?, type: NSBatchDeleteRequestResultType) {
        _result = result
        _type = type
        super.init()
    }

    /// True, the deleted object IDs, or their count, as the request's result type asks.
    open var result: Any? { _result }
    open var resultType: NSBatchDeleteRequestResultType { _type }
}

public enum NSBatchUpdateRequestResultType: UInt, @unchecked Sendable {
    case statusOnlyResultType = 0
    case updatedObjectIDsResultType = 1
    case updatedObjectsCountResultType = 2
}

/// Sets properties of every object a predicate matches straight in the store.
open class NSBatchUpdateRequest: NSPersistentStoreRequest {
    private let _entityName: String
    private var _entity: NSEntityDescription?

    public init(entityName: String) {
        _entityName = entityName
        super.init()
    }

    public init(entity: NSEntityDescription) {
        _entityName = entity.name ?? ""
        _entity = entity
        super.init()
    }

    open var entityName: String { _entityName }
    open var entity: NSEntityDescription {
        guard let entity = _entity else { preconditionFailure("The request's entity \(_entityName) isn't resolved yet") }
        return entity
    }
    var _resolvedEntity: NSEntityDescription? { _entity }
    func _resolve(_ model: NSManagedObjectModel) { if _entity == nil { _entity = model.entitiesByName[_entityName] } }

    open var predicate: NSPredicate?
    open var includesSubentities = true
    open var resultType: NSBatchUpdateRequestResultType = .statusOnlyResultType
    /// New values by property name (or `NSPropertyDescription`).
    open var propertiesToUpdate: [AnyHashable: Any]?

    open override var requestType: NSPersistentStoreRequestType { .batchUpdateRequestType }
}

/// What a batch update did.
open class NSBatchUpdateResult: NSPersistentStoreResult {
    private let _result: Any?
    private let _type: NSBatchUpdateRequestResultType

    init(result: Any?, type: NSBatchUpdateRequestResultType) {
        _result = result
        _type = type
        super.init()
    }

    open var result: Any? { _result }
    open var resultType: NSBatchUpdateRequestResultType { _type }
}

public enum NSBatchInsertRequestResultType: UInt, @unchecked Sendable {
    case statusOnly = 0
    case objectIDs = 1
    case count = 2
}

/// Adds objects from dictionaries straight to the store.
open class NSBatchInsertRequest: NSPersistentStoreRequest {
    private let _entityName: String
    private var _entity: NSEntityDescription?

    public init(entityName: String, objects dictionaries: [[String: Any]]) {
        _entityName = entityName
        objectsToInsert = dictionaries
        super.init()
    }

    public init(entity: NSEntityDescription, objects dictionaries: [[String: Any]]) {
        _entityName = entity.name ?? ""
        _entity = entity
        objectsToInsert = dictionaries
        super.init()
    }

    /// A request for no entity yet, with nothing to insert.
    public convenience override init() { self.init(entityName: "", objects: []) }

    public convenience init(entity: NSEntityDescription, dictionaryHandler handler: @escaping (NSMutableDictionary) -> Bool) {
        self.init(entity: entity, objects: [])
        objectsToInsert = nil
        dictionaryHandler = handler
    }

    public convenience init(entityName: String, dictionaryHandler handler: @escaping (NSMutableDictionary) -> Bool) {
        self.init(entityName: entityName, objects: [])
        objectsToInsert = nil
        dictionaryHandler = handler
    }

    public convenience init(entity: NSEntityDescription, managedObjectHandler handler: @escaping (NSManagedObject) -> Bool) {
        self.init(entity: entity, objects: [])
        objectsToInsert = nil
        managedObjectHandler = handler
    }

    public convenience init(entityName: String, managedObjectHandler handler: @escaping (NSManagedObject) -> Bool) {
        self.init(entityName: entityName, objects: [])
        objectsToInsert = nil
        managedObjectHandler = handler
    }

    open var entityName: String { _entityName }
    open var entity: NSEntityDescription? { _entity }
    func _resolve(_ model: NSManagedObjectModel) { if _entity == nil { _entity = model.entitiesByName[_entityName] } }

    open var objectsToInsert: [[String: Any]]?
    /// Fills one dictionary per call; returning true stops.
    open var dictionaryHandler: ((NSMutableDictionary) -> Bool)?
    /// Fills one object per call; returning true stops.
    open var managedObjectHandler: ((NSManagedObject) -> Bool)?
    open var resultType: NSBatchInsertRequestResultType = .statusOnly

    open override var requestType: NSPersistentStoreRequestType { .batchInsertRequestType }
}

/// What a batch insert did.
open class NSBatchInsertResult: NSPersistentStoreResult {
    private let _result: Any?
    private let _type: NSBatchInsertRequestResultType

    init(result: Any?, type: NSBatchInsertRequestResultType) {
        _result = result
        _type = type
        super.init()
    }

    open var result: Any? { _result }
    open var resultType: NSBatchInsertRequestResultType { _type }
}

// MARK: Query generations

/// A point in a store's history a context reads at. Contexts here always read the newest data, so the only
/// token is `current`.
open class NSQueryGenerationToken: NSObject, NSCopying, @unchecked Sendable {
    private static let _current = NSQueryGenerationToken()

    open class var current: NSQueryGenerationToken { _current }

    open func copy(with zone: NSZone? = nil) -> Any { self }
}
