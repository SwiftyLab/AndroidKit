import Foundation

/// Where contexts read and save rows: the coordinator, or a parent context.
protocol _CDRowSource: AnyObject {
    /// The saved row for `id`, or nil when there's none.
    func _row(for id: NSManagedObjectID) -> _CDRow?
    /// Every saved row of `entities`.
    func _rows(for entities: [NSEntityDescription], stores: [NSPersistentStore]?) -> [(NSManagedObjectID, _CDRow)]
    /// The permanent ID a temporary one became, if it was saved.
    func _permanentID(for id: NSManagedObjectID) -> NSManagedObjectID?
}

/// Joins a model to its stores: contexts fetch through it and save into it.
open class NSPersistentStoreCoordinator: NSObject, NSLocking, @unchecked Sendable {
    private let _model: NSManagedObjectModel
    private var _stores: [NSPersistentStore] = []
    let _lock = NSRecursiveLock()
    private let _queue = DispatchQueue(label: "NSPersistentStoreCoordinator")
    private var _permanent: [NSManagedObjectID: NSManagedObjectID] = [:]
    private var _contexts: [WeakContext] = []
    private nonisolated(unsafe) static var _storeClasses: [String: AnyClass] = [:]

    private struct WeakContext { weak var context: NSManagedObjectContext? }

    public init(managedObjectModel model: NSManagedObjectModel) {
        _model = model
        super.init()
    }

    open var managedObjectModel: NSManagedObjectModel { _model }
    open var persistentStores: [NSPersistentStore] { _locked { _stores } }
    /// The stores, for callers that hold the lock.
    var _storesSnapshot: [NSPersistentStore] { _stores }
    open var name: String?

    open func lock() { _lock.lock() }
    open func unlock() { _lock.unlock() }

    @available(*, deprecated, message: "Use performAndWait(_:)")
    open func tryLock() -> Bool { _lock.try() }

    func _locked<T>(_ body: () throws -> T) rethrows -> T {
        _lock.lock()
        defer { _lock.unlock() }
        return try body()
    }

    // MARK: Store types

    /// The store types and the classes registered for them.
    open class var registeredStoreTypes: [String: NSValue] {
        var types: [String: NSValue] = [:]
        for name in [NSSQLiteStoreType, NSBinaryStoreType, NSInMemoryStoreType] { types[name] = NSNumber(value: 0) }
        for name in _storeClasses.keys { types[name] = NSNumber(value: 0) }
        return types
    }

    /// Records a store class under `storeType`. Stores of it are kept as binary stores are.
    open class func registerStoreClass(_ storeClass: AnyClass?, forStoreType storeType: String) {
        _storeClasses[storeType] = storeClass
    }

    open class func registerStoreClass(_ storeClass: AnyClass?, type: NSPersistentStore.StoreType) {
        registerStoreClass(storeClass, forStoreType: type.rawValue)
    }

    private func _check(type: String) throws {
        guard [NSSQLiteStoreType, NSBinaryStoreType, NSInMemoryStoreType].contains(type) || Self._storeClasses[type] != nil else {
            throw _CDErrors.store(.persistentStoreInvalidType, "Unknown store type \(type)")
        }
    }

    // MARK: Adding and removing stores

    /// Opens the store at `storeURL` (made at the first save if it doesn't exist) and adds it.
    @discardableResult
    open func addPersistentStore(ofType storeType: String, configurationName configuration: String?, at storeURL: URL?, options: [AnyHashable: Any]? = nil) throws -> NSPersistentStore {
        try _check(type: storeType)
        if let stages = options?[NSPersistentStoreStagedMigrationManagerOptionKey] as? NSStagedMigrationManager, let storeURL {
            try stages._migrate(storeAt: storeURL, type: storeType, options: options)
        }
        let url = storeURL ?? URL(fileURLWithPath: "/dev/null")
        if storeType != NSInMemoryStoreType, let existing = persistentStore(for: url), storeURL != nil {
            return existing
        }
        let store = NSPersistentStore(persistentStoreCoordinator: self, configurationName: configuration, at: url, options: options)
        store._type = storeType
        if storeType == NSInMemoryStoreType || storeURL == nil { store.url = storeURL }
        try store._load()
        store.metadata = store.metadata
        _decodeRows(of: store)
        NotificationCenter.default.post(name: .NSPersistentStoreCoordinatorStoresWillChange, object: self)
        _locked { _stores.append(store) }
        store.didAdd(to: self)
        NotificationCenter.default.post(name: .NSPersistentStoreCoordinatorStoresDidChange, object: self,
                                        userInfo: [NSAddedPersistentStoresKey: [store]])
        return store
    }

    @discardableResult
    open func addPersistentStore(type: NSPersistentStore.StoreType, configuration: String? = nil, at storeURL: URL, options: [AnyHashable: Any]? = nil) throws -> NSPersistentStore {
        try addPersistentStore(ofType: type.rawValue, configurationName: configuration, at: type == .inMemory ? nil : storeURL, options: options)
    }

    /// Adds the store `storeDescription` describes, on a background queue when it asks to.
    open func addPersistentStore(with storeDescription: NSPersistentStoreDescription, completionHandler block: @escaping (NSPersistentStoreDescription, (any Error)?) -> Void) {
        let add = {
            do {
                var options: [AnyHashable: Any] = storeDescription.options
                if !storeDescription.sqlitePragmas.isEmpty { options[NSSQLitePragmasOption] = storeDescription.sqlitePragmas }
                _ = try self.addPersistentStore(ofType: storeDescription.type, configurationName: storeDescription.configuration,
                                                at: storeDescription.url, options: options)
                block(storeDescription, nil)
            } catch {
                block(storeDescription, error)
            }
        }
        if storeDescription.shouldAddStoreAsynchronously {
            DispatchQueue.global().async(execute: add)
        } else {
            add()
        }
    }

    /// Removes `store`; its objects can't be fetched or saved through this coordinator any more.
    open func remove(_ store: NSPersistentStore) throws {
        NotificationCenter.default.post(name: .NSPersistentStoreCoordinatorWillRemoveStore, object: store)
        store.willRemove(from: self)
        _locked { _stores.removeAll { $0 === store } }
        NotificationCenter.default.post(name: .NSPersistentStoreCoordinatorStoresDidChange, object: self,
                                        userInfo: [NSRemovedPersistentStoresKey: [store]])
    }

    open func persistentStore(for URL: URL) -> NSPersistentStore? {
        _locked { _stores.first { $0.url?.standardizedFileURL == URL.standardizedFileURL } }
    }

    open func url(for store: NSPersistentStore) -> URL { store.url ?? URL(fileURLWithPath: "/dev/null") }

    /// Moves `store` to `url`; it's written there at the next save.
    open func setURL(_ url: URL, for store: NSPersistentStore) -> Bool {
        guard _locked({ _stores.contains { $0 === store } }) else { return false }
        store.url = url
        return true
    }

    /// Copies `store` to `storeURL` as `storeType` and puts the copy in its place.
    open func migratePersistentStore(_ store: NSPersistentStore, to URL: URL, options: [AnyHashable: Any]? = nil, withType storeType: String) throws -> NSPersistentStore {
        try _check(type: storeType)
        let copy = NSPersistentStore(persistentStoreCoordinator: self, configurationName: store.configurationName, at: URL, options: options)
        copy._type = storeType
        if storeType == NSInMemoryStoreType { copy.url = nil }
        _locked {
            copy._tables = store._tables
            copy._nextPK = store._nextPK
            copy._history = store._history
            copy.metadata = store.metadata
            copy.identifier = store.identifier
        }
        try copy._save(model: _model)
        try remove(store)
        _locked { _stores.append(copy) }
        return copy
    }

    open func migratePersistentStore(_ store: NSPersistentStore, to storeURL: URL, options: [AnyHashable: Any]? = nil, type storeType: NSPersistentStore.StoreType) throws -> NSPersistentStore {
        try migratePersistentStore(store, to: storeURL, options: options, withType: storeType.rawValue)
    }

    /// Deletes the store file at `url` (and removes the store if it's added).
    open func destroyPersistentStore(at url: URL, ofType storeType: String, options: [AnyHashable: Any]? = nil) throws {
        if let store = persistentStore(for: url) {
            try remove(store)
            _locked { store._tables = [:]; store._nextPK = [:] }
        }
        if FileManager.default.fileExists(atPath: url.path) {
            do { try FileManager.default.removeItem(at: url) } catch {
                throw _CDErrors.store(.persistentStoreOperation, "The store file can't be deleted", url: url, underlying: error)
            }
        }
    }

    open func destroyPersistentStore(at url: URL, type storeType: NSPersistentStore.StoreType, options: [AnyHashable: Any]? = nil) throws {
        try destroyPersistentStore(at: url, ofType: storeType.rawValue, options: options)
    }

    /// Replaces the store file at `destinationURL` with a copy of the one at `sourceURL`.
    open func replacePersistentStore(at destinationURL: URL, destinationOptions: [AnyHashable: Any]? = nil, withPersistentStoreFrom sourceURL: URL, sourceOptions: [AnyHashable: Any]? = nil, ofType storeType: String) throws {
        let file = try _CDStoreFile.read(sourceURL)
        try FileManager.default.createDirectory(at: destinationURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try file.write(to: destinationURL)
        if let store = persistentStore(for: destinationURL) {
            try store._load()
            _decodeRows(of: store)
        }
    }

    open func replacePersistentStore(at destinationURL: URL, destinationOptions: [AnyHashable: Any]? = nil, withPersistentStoreFrom sourceURL: URL, sourceOptions: [AnyHashable: Any]? = nil, type sourceType: NSPersistentStore.StoreType) throws {
        try replacePersistentStore(at: destinationURL, destinationOptions: destinationOptions, withPersistentStoreFrom: sourceURL, sourceOptions: sourceOptions, ofType: sourceType.rawValue)
    }

    // MARK: Metadata

    open func metadata(for store: NSPersistentStore) -> [String: Any] { store.metadata ?? [:] }

    open func setMetadata(_ metadata: [String: Any]?, for store: NSPersistentStore) { store.metadata = metadata ?? [:] }

    open class func metadataForPersistentStore(ofType storeType: String, at url: URL, options: [AnyHashable: Any]? = nil) throws -> [String: Any] {
        try _CDStoreFile.read(url).metadata
    }

    /// The metadata of the store file at `url`. Every store type keeps it the same way, so `storeType` may be nil.
    open class func metadataForPersistentStore(ofType storeType: String?, at url: URL) throws -> [String: Any] {
        try _CDStoreFile.read(url).metadata
    }

    /// Replaces the metadata of the store file at `url`. Every store type keeps it the same way, so `storeType` may be
    /// nil.
    open class func setMetadata(_ metadata: [String: Any]?, forPersistentStoreOfType storeType: String?, at url: URL) throws {
        try NSPersistentStore.setMetadata(metadata, forPersistentStoreAt: url)
    }

    open class func metadataForPersistentStore(type storeType: NSPersistentStore.StoreType, at storeURL: URL, options: [AnyHashable: Any]? = nil) throws -> [String: Any] {
        try metadataForPersistentStore(ofType: storeType.rawValue, at: storeURL, options: options)
    }

    open class func setMetadata(_ metadata: [String: Any]?, forPersistentStoreOfType storeType: String, at url: URL, options: [AnyHashable: Any]? = nil) throws {
        try NSPersistentStore.setMetadata(metadata, forPersistentStoreAt: url)
    }

    open class func setMetadata(_ metadata: [String: Any]?, type storeType: NSPersistentStore.StoreType, at storeURL: URL, options: [AnyHashable: Any]? = nil) throws {
        try setMetadata(metadata, forPersistentStoreOfType: storeType.rawValue, at: storeURL, options: options)
    }

    // MARK: Object IDs

    /// The object ID a URI from `uriRepresentation()` names.
    open func managedObjectID(forURIRepresentation url: URL) -> NSManagedObjectID? {
        guard url.scheme == "x-coredata" else { return nil }
        let parts = url.path.split(separator: "/").map(String.init)
        guard parts.count == 2, let entity = _model.entitiesByName[parts[0]] else { return nil }
        let key = parts[1]
        if key.hasPrefix("t"), let uuid = UUID(uuidString: String(key.dropFirst())) {
            return NSManagedObjectID(entity: entity, key: .temporary(uuid), store: nil)
        }
        guard key.hasPrefix("p"), let pk = Int64(key.dropFirst()) else { return nil }
        let host = url.host ?? ""
        let store = _locked { _stores.first { $0.identifier == host } ?? (host.isEmpty ? _stores.first : nil) }
        return store.map { $0._id(entity: entity, pk: pk) }
    }

    /// The object ID a URI string names.
    open func managedObjectID(for string: String) -> NSManagedObjectID? {
        URL(string: string).flatMap(managedObjectID(forURIRepresentation:))
    }

    // MARK: Running

    open func perform(_ block: @escaping @Sendable () -> Void) {
        _queue.async { self._locked(block) }
    }

    open func performAndWait(_ block: @Sendable () -> Void) {
        _locked(block)
    }

    @preconcurrency
    open func performAndWait<T>(_ block: @Sendable () throws -> T) rethrows -> T {
        try _locked(block)
    }

    @preconcurrency
    open func perform<T>(_ block: @escaping @Sendable () throws -> T) async rethrows -> T {
        try _locked(block)
    }

    /// Runs `request` for `context`: fetches, saves and batch requests.
    open func execute(_ request: NSPersistentStoreRequest, with context: NSManagedObjectContext) throws -> Any {
        try context.execute(request)
    }

    /// The model of a store file; stores here don't keep their model, so this fails.
    open class func cachedModelForPersistentStore(at url: URL, options: [AnyHashable: Any]? = nil) throws -> NSManagedObjectModel {
        throw _CDErrors.store(.persistentStoreOperation, "Stores on this platform don't keep their model", url: url)
    }

    /// Finishes a deferred lightweight migration. Stores here are never migrated in steps, so there's nothing left to do.
    open func finishDeferredLightweightMigration() throws {}

    /// Finishes one step of a deferred lightweight migration; nothing is ever pending here.
    open func finishDeferredLightweightMigrationTask() throws {}

    // MARK: Rows

    /// Turns the values a store file was read with into their types, now that the model is known.
    private func _decodeRows(of store: NSPersistentStore) {
        _locked {
            let entities = _model.entitiesByName
            func id(_ entity: String, _ pk: Int64, _ storeID: String?) -> NSManagedObjectID? {
                guard let e = entities[entity] else { return nil }
                let target = storeID.flatMap { s in _stores.first { $0.identifier == s } } ?? store
                return target._id(entity: e, pk: pk)
            }
            for (name, table) in store._tables {
                let attributes = entities[name]?.attributesByName ?? [:]
                var decoded: [Int64: _CDRow] = [:]
                for (pk, row) in table {
                    var out: _CDRow = [:]
                    for (key, value) in row {
                        if let pending = value as? _CDPendingValue {
                            if let v = pending.stored.decoded(attribute: attributes[key], id: id, uri: { self.managedObjectID(for: $0) }) {
                                out[key] = v
                            }
                        } else {
                            out[key] = value
                        }
                    }
                    decoded[pk] = out
                }
                store._tables[name] = decoded
            }
        }
    }

    func _register(_ context: NSManagedObjectContext) {
        _locked {
            _contexts.removeAll { $0.context == nil }
            _contexts.append(WeakContext(context: context))
        }
    }

    var _liveContexts: [NSManagedObjectContext] { _locked { _contexts.compactMap(\.context) } }

    /// The store new objects of `entity` go to: the first whose configuration has the entity.
    func _store(for entity: NSEntityDescription) -> NSPersistentStore? {
        _locked {
            _stores.first { store in
                guard store.configurationName != "PF_DEFAULT_CONFIGURATION_NAME",
                      let members = _model.entities(forConfigurationName: store.configurationName) else { return true }
                return members.contains { entity.isKindOf(entity: $0) }
            } ?? _stores.first
        }
    }

    func _permanentIDs(for ids: [NSManagedObjectID]) throws -> [NSManagedObjectID: NSManagedObjectID] {
        try _locked {
            var map: [NSManagedObjectID: NSManagedObjectID] = [:]
            for id in ids where id.isTemporaryID {
                if let known = _permanent[id] { map[id] = known; continue }
                guard let store = _store(for: id.entity) else {
                    throw _CDErrors.store(.persistentStoreSave, "The coordinator has no store to save to")
                }
                let permanent = store._id(entity: id.entity, pk: store._newPK(for: id.entity))
                _permanent[id] = permanent
                map[id] = permanent
            }
            return map
        }
    }

    /// Writes a context's changes into the stores and saves the stores that changed. Returns the IDs the
    /// uniqueness constraints merged inserted objects into.
    func _save(inserted: [(NSManagedObjectID, _CDRow)], updated: [(NSManagedObjectID, _CDRow)], deleted: [NSManagedObjectID], mergePolicy: NSMergePolicy,
               author: String? = nil, contextName: String? = nil) throws -> [NSManagedObjectID: NSManagedObjectID] {
        try _locked {
            var changedStores: [NSPersistentStore] = []
            var history: [ObjectIdentifier: (NSPersistentStore, _CDStoreChanges)] = [:]
            func touch(_ store: NSPersistentStore) {
                if !changedStores.contains(where: { $0 === store }) { changedStores.append(store) }
            }
            func record(_ store: NSPersistentStore, _ change: (inout _CDStoreChanges) -> Void) {
                guard store._tracksHistory else { return }
                var entry = history[ObjectIdentifier(store)] ?? (store, _CDStoreChanges())
                change(&entry.1)
                history[ObjectIdentifier(store)] = entry
            }
            let snapshot = _stores.map { ($0, $0._tables, $0._nextPK, $0._history) }
            var merged: [NSManagedObjectID: NSManagedObjectID] = [:]
            let insertedIDs = Set(inserted.map(\.0))
            do {
                for id in deleted {
                    guard let store = id._store, case .permanent(let pk) = id._key else { continue }
                    if store.isReadOnly { throw _CDErrors.store(.persistentStoreSave, "The store is read-only", url: store.url) }
                    let name = id.entity.name ?? ""
                    let old = store._tables[name]?[pk]
                    store._tables[name]?[pk] = nil
                    if old != nil { record(store) { $0.deleted.append((name, pk, self._tombstone(entity: id.entity, row: old))) } }
                    touch(store)
                }
                for (id, row) in inserted + updated {
                    guard let store = id._store, case .permanent(let pk) = id._key else { continue }
                    if store.isReadOnly { throw _CDErrors.store(.persistentStoreSave, "The store is read-only", url: store.url) }
                    let name = id.entity.name ?? ""
                    var row = row
                    if insertedIDs.contains(id), let existing = try _constraintMatch(for: id, row: row, in: store, policy: mergePolicy) {
                        merged[id] = existing.0
                        guard case .permanent(let existingPK) = existing.0._key else { continue }
                        switch mergePolicy.mergeType {
                        case .mergeByPropertyStoreTrumpMergePolicyType, .rollbackMergePolicyType:
                            row = existing.1.merging(row) { stored, _ in stored }
                        default:
                            row = existing.1.merging(row) { _, new in new }
                        }
                        let changedKeys = _CDRowDiff.changedKeys(existing.1, row)
                        store._tables[name, default: [:]][existingPK] = row
                        if !changedKeys.isEmpty { record(store) { $0.updated.append((name, existingPK, changedKeys)) } }
                        touch(store)
                        continue
                    }
                    let old = store._tables[name]?[pk]
                    store._tables[name, default: [:]][pk] = row
                    if insertedIDs.contains(id) || old == nil {
                        record(store) { $0.inserted.append((name, pk)) }
                    } else {
                        let changedKeys = _CDRowDiff.changedKeys(old!, row)
                        if !changedKeys.isEmpty { record(store) { $0.updated.append((name, pk, changedKeys)) } }
                    }
                    touch(store)
                }
                _recordHistory(history, author: author, contextName: contextName)
                for store in changedStores { try store._save(model: _model) }
            } catch {
                for (store, tables, next, past) in snapshot { store._tables = tables; store._nextPK = next; store._history = past }
                throw error
            }
            for store in changedStores where (store.options?[NSPersistentStoreRemoteChangeNotificationPostOptionKey] as? Bool) == true
                || (store.options?[NSPersistentStoreRemoteChangeNotificationPostOptionKey] as? NSNumber)?.boolValue == true {
                var info: [String: Any] = [NSStoreUUIDKey: store.identifier ?? ""]
                if let url = store.url { info[NSPersistentStoreURLKey] = url }
                if store._tracksHistory, let token = _historyToken(for: [store]) { info[NSPersistentHistoryTokenKey] = token }
                NotificationCenter.default.post(name: .NSPersistentStoreRemoteChange, object: self, userInfo: info)
            }
            return merged
        }
    }

    /// The saved row an inserted object's uniqueness constraint values match, if any. With the error merge
    /// policy a match throws.
    private func _constraintMatch(for id: NSManagedObjectID, row: _CDRow, in store: NSPersistentStore, policy: NSMergePolicy) throws -> (NSManagedObjectID, _CDRow)? {
        let entity = id.entity
        let constraints = entity._rootEntity.uniquenessConstraints + (entity._rootEntity === entity ? [] : entity.uniquenessConstraints)
        guard !constraints.isEmpty else { return nil }
        let candidates = entity._rootEntity._selfAndSubentities
        for constraint in constraints {
            let keys = constraint.compactMap { ($0 as? String) ?? ($0 as? NSPropertyDescription)?.name }
            guard !keys.isEmpty, keys.allSatisfy({ row[$0] != nil }) else { continue }
            for candidate in candidates {
                for (pk, existing) in store._tables[candidate.name ?? ""] ?? [:] {
                    if case .permanent(let own) = id._key, own == pk, candidate === entity { continue }
                    guard keys.allSatisfy({ _PredicateValues.equal(existing[$0], row[$0], []) }) else { continue }
                    if policy.mergeType == .errorMergePolicyType {
                        let values = Dictionary(keys.map { ($0, row[$0] as Any) }, uniquingKeysWith: { a, _ in a })
                        let conflict = NSConstraintConflict(constraint: keys, database: nil, databaseSnapshot: existing as [AnyHashable: Any],
                                                            conflicting: [], conflictingSnapshots: [row], values: values)
                        throw CocoaError(.managedObjectConstraintMerge, userInfo: [
                            NSPersistentStoreSaveConflictsErrorKey: [conflict],
                            NSLocalizedDescriptionKey: "An object with the same \(keys.joined(separator: ", ")) is already saved",
                        ])
                    }
                    return (store._id(entity: candidate, pk: pk), existing)
                }
            }
        }
        return nil
    }

    /// Deletes rows straight in the stores (batch delete) and returns their IDs.
    func _deleteRows(_ ids: [NSManagedObjectID], author: String? = nil, contextName: String? = nil) throws {
        try _locked {
            var changed: [NSPersistentStore] = []
            var history: [ObjectIdentifier: (NSPersistentStore, _CDStoreChanges)] = [:]
            for id in ids {
                guard let store = id._store, case .permanent(let pk) = id._key else { continue }
                let name = id.entity.name ?? ""
                let old = store._tables[name]?[pk]
                store._tables[name]?[pk] = nil
                if old != nil, store._tracksHistory {
                    var entry = history[ObjectIdentifier(store)] ?? (store, _CDStoreChanges())
                    entry.1.deleted.append((name, pk, _tombstone(entity: id.entity, row: old)))
                    history[ObjectIdentifier(store)] = entry
                }
                if !changed.contains(where: { $0 === store }) { changed.append(store) }
            }
            _recordHistory(history, author: author, contextName: contextName)
            for store in changed { try store._save(model: _model) }
        }
    }

    /// Replaces rows straight in the stores (batch update and insert).
    func _writeRows(_ rows: [(NSManagedObjectID, _CDRow)], author: String? = nil, contextName: String? = nil) throws {
        try _locked {
            var changed: [NSPersistentStore] = []
            var history: [ObjectIdentifier: (NSPersistentStore, _CDStoreChanges)] = [:]
            for (id, row) in rows {
                guard let store = id._store, case .permanent(let pk) = id._key else { continue }
                let name = id.entity.name ?? ""
                let old = store._tables[name]?[pk]
                store._tables[name, default: [:]][pk] = row
                if store._tracksHistory {
                    var entry = history[ObjectIdentifier(store)] ?? (store, _CDStoreChanges())
                    if let old {
                        let keys = _CDRowDiff.changedKeys(old, row)
                        if !keys.isEmpty { entry.1.updated.append((name, pk, keys)) }
                    } else {
                        entry.1.inserted.append((name, pk))
                    }
                    history[ObjectIdentifier(store)] = entry
                }
                if !changed.contains(where: { $0 === store }) { changed.append(store) }
            }
            _recordHistory(history, author: author, contextName: contextName)
            for store in changed { try store._save(model: _model) }
        }
    }

    /// Tells the other contexts on this coordinator that `context` saved.
    func _didSave(_ notification: Notification, from context: NSManagedObjectContext) {
        nonisolated(unsafe) let notification = notification
        for other in _liveContexts where other !== context && other.parent == nil && other.automaticallyMergesChangesFromParent {
            other.perform { other.mergeChanges(fromContextDidSave: notification) }
        }
    }
}

extension NSPersistentStoreCoordinator: _CDRowSource {
    func _row(for id: NSManagedObjectID) -> _CDRow? {
        _locked {
            let id = _permanent[id] ?? id
            guard case .permanent(let pk) = id._key else { return nil }
            let stores = id._store.map { [$0] } ?? _stores
            for store in stores where _stores.contains(where: { $0 === store }) {
                if let row = store._tables[id.entity.name ?? ""]?[pk] { return row }
            }
            return nil
        }
    }

    func _rows(for entities: [NSEntityDescription], stores: [NSPersistentStore]?) -> [(NSManagedObjectID, _CDRow)] {
        _locked {
            var result: [(NSManagedObjectID, _CDRow)] = []
            for store in stores ?? _stores where _stores.contains(where: { $0 === store }) {
                for entity in entities {
                    guard let table = store._tables[entity.name ?? ""] else { continue }
                    for pk in table.keys.sorted() {
                        result.append((store._id(entity: entity, pk: pk), table[pk]!))
                    }
                }
            }
            return result
        }
    }

    func _permanentID(for id: NSManagedObjectID) -> NSManagedObjectID? { _locked { _permanent[id] } }
}

extension NSPersistentStore {
    /// Writes the store's file.
    func _save(model: NSManagedObjectModel) throws {
        guard _keepsFile, let url else { return }
        if isReadOnly { throw _CDErrors.store(.persistentStoreSave, "The store is read-only", url: url) }
        var stamped = metadata ?? [:]
        stamped[NSStoreModelVersionHashesKey] = model.entityVersionHashesByName
        stamped[NSPersistentStoreModelVersionChecksumKey] = model.versionChecksum
        stamped[NSStoreModelVersionIdentifiersKey] = model.versionIdentifiers.compactMap { $0 as? String }.sorted()
        metadata = stamped
        let file = _CDStoreFile(metadata: stamped, tables: _tables, nextPK: _nextPK, history: _history)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try file.write(to: url)
        } catch {
            throw _CDErrors.store(.persistentStoreSave, "The store file can't be written", url: url, underlying: error)
        }
    }
}

/// Which values of a row changed, for history.
enum _CDRowDiff {
    static func changedKeys(_ old: _CDRow, _ new: _CDRow) -> [String] {
        Set(old.keys).union(new.keys).filter { key in
            switch (old[key], new[key]) {
            case (nil, nil): return false
            case (nil, _), (_, nil): return true
            case let (a?, b?):
                if let a = a as? [NSManagedObjectID], let b = b as? [NSManagedObjectID] { return a != b }
                return !_PredicateValues.equal(a, b, [])
            }
        }.sorted()
    }
}
