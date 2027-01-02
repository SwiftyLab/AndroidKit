import Foundation

// The typed notification messages of contexts and coordinators. Each is read from, and turned back into, the
// `Notification` the context or coordinator posts, with the same user info keys.

private func _objects(_ info: [AnyHashable: Any], _ key: String) -> Set<NSManagedObject> {
    if let set = info[key] as? Set<NSManagedObject> { return set }
    if let array = info[key] as? [NSManagedObject] { return Set(array) }
    return []
}

private func _ids(_ info: [AnyHashable: Any], _ key: String) -> Set<NSManagedObjectID> {
    if let set = info[key] as? Set<NSManagedObjectID> { return set }
    if let array = info[key] as? [NSManagedObjectID] { return Set(array) }
    return []
}

private func _put(_ info: inout [AnyHashable: Any], _ key: String, _ set: Set<NSManagedObject>) {
    if !set.isEmpty { info[key] = set }
}

private func _put(_ info: inout [AnyHashable: Any], _ key: String, _ set: Set<NSManagedObjectID>) {
    if !set.isEmpty { info[key] = set }
}

/// The object IDs a did-save-IDs or did-merge notification carries, and its generation and history token.
private struct _IDChanges {
    var inserted: Set<NSManagedObjectID>, updated: Set<NSManagedObjectID>, deleted: Set<NSManagedObjectID>
    var refreshed: Set<NSManagedObjectID>, invalidated: Set<NSManagedObjectID>
    var queryGeneration: NSQueryGenerationToken?, historyToken: NSPersistentHistoryToken?

    init(_ info: [AnyHashable: Any]) {
        inserted = _ids(info, NSInsertedObjectIDsKey)
        updated = _ids(info, NSUpdatedObjectIDsKey)
        deleted = _ids(info, NSDeletedObjectIDsKey)
        refreshed = _ids(info, NSRefreshedObjectIDsKey)
        invalidated = _ids(info, NSInvalidatedObjectIDsKey)
        queryGeneration = info[NSManagedObjectContextQueryGenerationKey] as? NSQueryGenerationToken
        historyToken = info[NSPersistentHistoryTokenKey] as? NSPersistentHistoryToken
    }

    var userInfo: [AnyHashable: Any] {
        var info: [AnyHashable: Any] = [:]
        _put(&info, NSInsertedObjectIDsKey, inserted)
        _put(&info, NSUpdatedObjectIDsKey, updated)
        _put(&info, NSDeletedObjectIDsKey, deleted)
        _put(&info, NSRefreshedObjectIDsKey, refreshed)
        _put(&info, NSInvalidatedObjectIDsKey, invalidated)
        if let queryGeneration { info[NSManagedObjectContextQueryGenerationKey] = queryGeneration }
        if let historyToken { info[NSPersistentHistoryTokenKey] = historyToken }
        return info
    }
}

extension NSManagedObjectContext {
    /// The message form of `NSManagedObjectContextWillSave`.
    public struct WillSaveMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = NSManagedObjectContext
        public static let name: Notification.Name = .NSManagedObjectContextWillSave
        public let context: NSManagedObjectContext

        init(context: NSManagedObjectContext) { self.context = context }

        @preconcurrency @MainActor
        public static func makeMessage(_ notification: Notification) -> NSManagedObjectContext.WillSaveMessage? {
            guard notification.name == name, let context = notification.object as? NSManagedObjectContext else { return nil }
            return WillSaveMessage(context: context)
        }

        @preconcurrency @MainActor
        public static func makeNotification(_ message: NSManagedObjectContext.WillSaveMessage) -> Notification {
            Notification(name: name, object: message.context)
        }
    }

    /// The message form of `NSManagedObjectContextDidSave`.
    public struct DidSaveMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = NSManagedObjectContext
        public static let name: Notification.Name = .NSManagedObjectContextDidSave
        public let context: NSManagedObjectContext
        public var inserted: Set<NSManagedObject> { _inserted }
        public var updated: Set<NSManagedObject> { _updated }
        public var deleted: Set<NSManagedObject> { _deleted }
        public let queryGeneration: NSQueryGenerationToken?
        public let historyToken: NSPersistentHistoryToken?
        private let _inserted: Set<NSManagedObject>, _updated: Set<NSManagedObject>, _deleted: Set<NSManagedObject>

        init(context: NSManagedObjectContext, info: [AnyHashable: Any]) {
            self.context = context
            _inserted = _objects(info, NSInsertedObjectsKey)
            _updated = _objects(info, NSUpdatedObjectsKey)
            _deleted = _objects(info, NSDeletedObjectsKey)
            queryGeneration = info[NSManagedObjectContextQueryGenerationKey] as? NSQueryGenerationToken
            historyToken = info[NSPersistentHistoryTokenKey] as? NSPersistentHistoryToken
        }

        @preconcurrency @MainActor
        public static func makeMessage(_ notification: Notification) -> NSManagedObjectContext.DidSaveMessage? {
            guard notification.name == name, let context = notification.object as? NSManagedObjectContext else { return nil }
            return DidSaveMessage(context: context, info: notification.userInfo ?? [:])
        }

        @preconcurrency @MainActor
        public static func makeNotification(_ message: NSManagedObjectContext.DidSaveMessage) -> Notification {
            var info: [AnyHashable: Any] = ["managedObjectContext": message.context]
            info[NSInsertedObjectsKey] = message.inserted
            info[NSUpdatedObjectsKey] = message.updated
            info[NSDeletedObjectsKey] = message.deleted
            if let token = message.queryGeneration { info[NSManagedObjectContextQueryGenerationKey] = token }
            if let token = message.historyToken { info[NSPersistentHistoryTokenKey] = token }
            return Notification(name: name, object: message.context, userInfo: info)
        }
    }

    /// The message form of `NSManagedObjectContextObjectsDidChange`.
    public struct ObjectsDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = NSManagedObjectContext
        public static let name: Notification.Name = .NSManagedObjectContextObjectsDidChange
        public let context: NSManagedObjectContext
        public var inserted: Set<NSManagedObject> { _sets[0] }
        public var updated: Set<NSManagedObject> { _sets[1] }
        public var deleted: Set<NSManagedObject> { _sets[2] }
        public var refreshed: Set<NSManagedObject> { _sets[3] }
        public var invalidated: Set<NSManagedObject> { _sets[4] }
        /// True when the notification says every object was invalidated (after `reset()`), nil when it doesn't say.
        public let invalidatedAll: Bool?
        private let _sets: [Set<NSManagedObject>]

        private static let keys = [NSInsertedObjectsKey, NSUpdatedObjectsKey, NSDeletedObjectsKey, NSRefreshedObjectsKey, NSInvalidatedObjectsKey]

        init(context: NSManagedObjectContext, info: [AnyHashable: Any]) {
            self.context = context
            _sets = Self.keys.map { _objects(info, $0) }
            switch info[NSInvalidatedAllObjectsKey] {
            case nil: invalidatedAll = nil
            case let flag as Bool: invalidatedAll = flag
            case let number as NSNumber: invalidatedAll = number.boolValue
            default: invalidatedAll = true
            }
        }

        @preconcurrency @MainActor
        public static func makeMessage(_ notification: Notification) -> NSManagedObjectContext.ObjectsDidChangeMessage? {
            guard notification.name == name, let context = notification.object as? NSManagedObjectContext else { return nil }
            return ObjectsDidChangeMessage(context: context, info: notification.userInfo ?? [:])
        }

        @preconcurrency @MainActor
        public static func makeNotification(_ message: NSManagedObjectContext.ObjectsDidChangeMessage) -> Notification {
            var info: [AnyHashable: Any] = ["managedObjectContext": message.context]
            for (key, set) in zip(keys, message._sets) { _put(&info, key, set) }
            if let all = message.invalidatedAll { info[NSInvalidatedAllObjectsKey] = all }
            return Notification(name: name, object: message.context, userInfo: info)
        }
    }

    /// The message form of `NSManagedObjectContextDidSaveObjectIDs`, for the main actor.
    public struct DidSaveObjectIDsMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = NSManagedObjectContext
        public static let name: Notification.Name = .NSManagedObjectContextDidSaveObjectIDs
        public let context: NSManagedObjectContext
        public let insertedIDs: Set<NSManagedObjectID>
        public let updatedIDs: Set<NSManagedObjectID>
        public let deletedIDs: Set<NSManagedObjectID>
        public let refreshedIDs: Set<NSManagedObjectID>
        public let invalidatedIDs: Set<NSManagedObjectID>
        public let queryGeneration: NSQueryGenerationToken?
        public let historyToken: NSPersistentHistoryToken?

        fileprivate init(context: NSManagedObjectContext, changes c: _IDChanges) {
            self.context = context
            insertedIDs = c.inserted; updatedIDs = c.updated; deletedIDs = c.deleted
            refreshedIDs = c.refreshed; invalidatedIDs = c.invalidated
            queryGeneration = c.queryGeneration; historyToken = c.historyToken
        }

        fileprivate var changes: _IDChanges {
            var c = _IDChanges([:])
            c.inserted = insertedIDs; c.updated = updatedIDs; c.deleted = deletedIDs
            c.refreshed = refreshedIDs; c.invalidated = invalidatedIDs
            c.queryGeneration = queryGeneration; c.historyToken = historyToken
            return c
        }

        @preconcurrency @MainActor
        public static func makeMessage(_ notification: Notification) -> NSManagedObjectContext.DidSaveObjectIDsMessage? {
            guard notification.name == name, let context = notification.object as? NSManagedObjectContext else { return nil }
            return DidSaveObjectIDsMessage(context: context, changes: _IDChanges(notification.userInfo ?? [:]))
        }

        @preconcurrency @MainActor
        public static func makeNotification(_ message: NSManagedObjectContext.DidSaveObjectIDsMessage) -> Notification {
            Notification(name: name, object: message.context, userInfo: message.changes.userInfo)
        }
    }

    /// The message form of `NSManagedObjectContextDidSaveObjectIDs`, for any thread.
    public struct DidSaveObjectIDsAsyncMessage: NotificationCenter.AsyncMessage, Sendable {
        public typealias Subject = NSManagedObjectContext
        public static let name: Notification.Name = .NSManagedObjectContextDidSaveObjectIDs
        public let context: NSManagedObjectContext
        public let insertedIDs: Set<NSManagedObjectID>
        public let updatedIDs: Set<NSManagedObjectID>
        public let deletedIDs: Set<NSManagedObjectID>
        public let refreshedIDs: Set<NSManagedObjectID>
        public let invalidatedIDs: Set<NSManagedObjectID>
        public let queryGeneration: NSQueryGenerationToken?
        public let historyToken: NSPersistentHistoryToken?

        fileprivate init(context: NSManagedObjectContext, changes c: _IDChanges) {
            self.context = context
            insertedIDs = c.inserted; updatedIDs = c.updated; deletedIDs = c.deleted
            refreshedIDs = c.refreshed; invalidatedIDs = c.invalidated
            queryGeneration = c.queryGeneration; historyToken = c.historyToken
        }

        fileprivate var changes: _IDChanges {
            var c = _IDChanges([:])
            c.inserted = insertedIDs; c.updated = updatedIDs; c.deleted = deletedIDs
            c.refreshed = refreshedIDs; c.invalidated = invalidatedIDs
            c.queryGeneration = queryGeneration; c.historyToken = historyToken
            return c
        }

        public static func makeMessage(_ notification: Notification) -> NSManagedObjectContext.DidSaveObjectIDsAsyncMessage? {
            guard notification.name == name, let context = notification.object as? NSManagedObjectContext else { return nil }
            return DidSaveObjectIDsAsyncMessage(context: context, changes: _IDChanges(notification.userInfo ?? [:]))
        }

        public static func makeNotification(_ message: NSManagedObjectContext.DidSaveObjectIDsAsyncMessage) -> Notification {
            Notification(name: name, object: message.context, userInfo: message.changes.userInfo)
        }
    }

    /// The message form of `NSManagedObjectContextDidMergeChangesObjectIDs`, for the main actor.
    public struct DidMergeChangesMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = NSManagedObjectContext
        public static let name: Notification.Name = .NSManagedObjectContextDidMergeChangesObjectIDs
        public let context: NSManagedObjectContext
        public let insertedIDs: Set<NSManagedObjectID>
        public let updatedIDs: Set<NSManagedObjectID>
        public let deletedIDs: Set<NSManagedObjectID>
        public let refreshedIDs: Set<NSManagedObjectID>
        public let invalidatedIDs: Set<NSManagedObjectID>
        public let queryGeneration: NSQueryGenerationToken?
        public let historyToken: NSPersistentHistoryToken?

        fileprivate init(context: NSManagedObjectContext, changes c: _IDChanges) {
            self.context = context
            insertedIDs = c.inserted; updatedIDs = c.updated; deletedIDs = c.deleted
            refreshedIDs = c.refreshed; invalidatedIDs = c.invalidated
            queryGeneration = c.queryGeneration; historyToken = c.historyToken
        }

        fileprivate var changes: _IDChanges {
            var c = _IDChanges([:])
            c.inserted = insertedIDs; c.updated = updatedIDs; c.deleted = deletedIDs
            c.refreshed = refreshedIDs; c.invalidated = invalidatedIDs
            c.queryGeneration = queryGeneration; c.historyToken = historyToken
            return c
        }

        @preconcurrency @MainActor
        public static func makeMessage(_ notification: Notification) -> NSManagedObjectContext.DidMergeChangesMessage? {
            guard notification.name == name, let context = notification.object as? NSManagedObjectContext else { return nil }
            return DidMergeChangesMessage(context: context, changes: _IDChanges(notification.userInfo ?? [:]))
        }

        @preconcurrency @MainActor
        public static func makeNotification(_ message: NSManagedObjectContext.DidMergeChangesMessage) -> Notification {
            Notification(name: name, object: message.context, userInfo: message.changes.userInfo)
        }
    }

    /// The message form of `NSManagedObjectContextDidMergeChangesObjectIDs`, for any thread.
    public struct DidMergeChangesAsyncMessage: NotificationCenter.AsyncMessage, Sendable {
        public typealias Subject = NSManagedObjectContext
        public static let name: Notification.Name = .NSManagedObjectContextDidMergeChangesObjectIDs
        public let context: NSManagedObjectContext
        public let insertedIDs: Set<NSManagedObjectID>
        public let updatedIDs: Set<NSManagedObjectID>
        public let deletedIDs: Set<NSManagedObjectID>
        public let refreshedIDs: Set<NSManagedObjectID>
        public let invalidatedIDs: Set<NSManagedObjectID>
        public let queryGeneration: NSQueryGenerationToken?
        public let historyToken: NSPersistentHistoryToken?

        fileprivate init(context: NSManagedObjectContext, changes c: _IDChanges) {
            self.context = context
            insertedIDs = c.inserted; updatedIDs = c.updated; deletedIDs = c.deleted
            refreshedIDs = c.refreshed; invalidatedIDs = c.invalidated
            queryGeneration = c.queryGeneration; historyToken = c.historyToken
        }

        fileprivate var changes: _IDChanges {
            var c = _IDChanges([:])
            c.inserted = insertedIDs; c.updated = updatedIDs; c.deleted = deletedIDs
            c.refreshed = refreshedIDs; c.invalidated = invalidatedIDs
            c.queryGeneration = queryGeneration; c.historyToken = historyToken
            return c
        }

        public static func makeMessage(_ notification: Notification) -> NSManagedObjectContext.DidMergeChangesAsyncMessage? {
            guard notification.name == name, let context = notification.object as? NSManagedObjectContext else { return nil }
            return DidMergeChangesAsyncMessage(context: context, changes: _IDChanges(notification.userInfo ?? [:]))
        }

        public static func makeNotification(_ message: NSManagedObjectContext.DidMergeChangesAsyncMessage) -> Notification {
            Notification(name: name, object: message.context, userInfo: message.changes.userInfo)
        }
    }
}

/// The stores a stores-did-change notification lists.
private struct _StoreChanges {
    var added: [NSPersistentStore], removed: [NSPersistentStore]
    var uuidChanged: (oldValue: NSPersistentStore, newValue: NSPersistentStore)?

    init(_ info: [AnyHashable: Any]) {
        added = info[NSAddedPersistentStoresKey] as? [NSPersistentStore] ?? []
        removed = info[NSRemovedPersistentStoresKey] as? [NSPersistentStore] ?? []
        if let pair = info[NSUUIDChangedPersistentStoresKey] as? [Any], pair.count >= 2,
           let old = pair[0] as? NSPersistentStore, let new = pair[1] as? NSPersistentStore {
            uuidChanged = (old, new)
        }
    }

    static func userInfo(added: [NSPersistentStore], removed: [NSPersistentStore],
                         uuidChanged: (oldValue: NSPersistentStore, newValue: NSPersistentStore)?) -> [AnyHashable: Any] {
        var info: [AnyHashable: Any] = [:]
        if !added.isEmpty { info[NSAddedPersistentStoresKey] = added }
        if !removed.isEmpty { info[NSRemovedPersistentStoresKey] = removed }
        if let uuidChanged { info[NSUUIDChangedPersistentStoresKey] = [uuidChanged.oldValue, uuidChanged.newValue] }
        return info
    }
}

extension NSPersistentStoreCoordinator {
    /// The message form of `NSPersistentStoreCoordinatorStoresDidChange`, for the main actor.
    public struct StoresDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = NSPersistentStoreCoordinator
        public static let name: Notification.Name = .NSPersistentStoreCoordinatorStoresDidChange
        public let persistentStoreCoordinator: NSPersistentStoreCoordinator
        public var addedStores: [NSPersistentStore] { _changes.added }
        public var removedStores: [NSPersistentStore] { _changes.removed }
        public var uuidChangedStores: (oldValue: NSPersistentStore, newValue: NSPersistentStore)? { _changes.uuidChanged }
        private let _changes: _StoreChanges

        @preconcurrency @MainActor
        public static func makeMessage(_ notification: Notification) -> NSPersistentStoreCoordinator.StoresDidChangeMessage? {
            guard notification.name == name, let coordinator = notification.object as? NSPersistentStoreCoordinator else { return nil }
            return StoresDidChangeMessage(persistentStoreCoordinator: coordinator, _changes: _StoreChanges(notification.userInfo ?? [:]))
        }

        @preconcurrency @MainActor
        public static func makeNotification(_ message: NSPersistentStoreCoordinator.StoresDidChangeMessage) -> Notification {
            Notification(name: name, object: message.persistentStoreCoordinator, userInfo: _StoreChanges.userInfo(
                added: message.addedStores, removed: message.removedStores, uuidChanged: message.uuidChangedStores))
        }
    }

    /// The message form of `NSPersistentStoreCoordinatorStoresDidChange`, for any thread.
    public struct StoresDidChangeAsyncMessage: NotificationCenter.AsyncMessage, @unchecked Sendable {
        public typealias Subject = NSPersistentStoreCoordinator
        public static let name: Notification.Name = .NSPersistentStoreCoordinatorStoresDidChange
        public let persistentStoreCoordinator: NSPersistentStoreCoordinator
        public var addedStores: [NSPersistentStore] { _changes.added }
        public var removedStores: [NSPersistentStore] { _changes.removed }
        public var uuidChangedStores: (oldValue: NSPersistentStore, newValue: NSPersistentStore)? { _changes.uuidChanged }
        private let _changes: _StoreChanges

        public static func makeMessage(_ notification: Notification) -> NSPersistentStoreCoordinator.StoresDidChangeAsyncMessage? {
            guard notification.name == name, let coordinator = notification.object as? NSPersistentStoreCoordinator else { return nil }
            return StoresDidChangeAsyncMessage(persistentStoreCoordinator: coordinator, _changes: _StoreChanges(notification.userInfo ?? [:]))
        }

        public static func makeNotification(_ message: NSPersistentStoreCoordinator.StoresDidChangeAsyncMessage) -> Notification {
            Notification(name: name, object: message.persistentStoreCoordinator, userInfo: _StoreChanges.userInfo(
                added: message.addedStores, removed: message.removedStores, uuidChanged: message.uuidChangedStores))
        }
    }

    /// The message form of `NSPersistentStoreRemoteChange`, which a store posts after each save when its
    /// `NSPersistentStoreRemoteChangeNotificationPostOptionKey` option is on.
    public struct RemoteChangeMessage: NotificationCenter.AsyncMessage, Sendable {
        public typealias Subject = NSPersistentStoreCoordinator
        public static let name: Notification.Name = .NSPersistentStoreRemoteChange
        public let persistentStoreCoordinator: NSPersistentStoreCoordinator
        public let storeUUID: String
        public let storeURL: URL
        public let historyToken: NSPersistentHistoryToken?

        public static func makeMessage(_ notification: Notification) -> NSPersistentStoreCoordinator.RemoteChangeMessage? {
            guard notification.name == name, let coordinator = notification.object as? NSPersistentStoreCoordinator else { return nil }
            let info = notification.userInfo ?? [:]
            let url = info[NSPersistentStoreURLKey] as? URL ?? URL(fileURLWithPath: "/dev/null")
            return RemoteChangeMessage(persistentStoreCoordinator: coordinator, storeUUID: info[NSStoreUUIDKey] as? String ?? "",
                                       storeURL: url, historyToken: info[NSPersistentHistoryTokenKey] as? NSPersistentHistoryToken)
        }

        public static func makeNotification(_ message: NSPersistentStoreCoordinator.RemoteChangeMessage) -> Notification {
            var info: [AnyHashable: Any] = [NSStoreUUIDKey: message.storeUUID, NSPersistentStoreURLKey: message.storeURL]
            if let token = message.historyToken { info[NSPersistentHistoryTokenKey] = token }
            return Notification(name: name, object: message.persistentStoreCoordinator, userInfo: info)
        }
    }
}
