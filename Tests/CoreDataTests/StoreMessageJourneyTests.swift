import CoreData
import Foundation
import Testing

@Suite struct StoreMessageJourneyTests {
    @MainActor @Test func objectAndIDNotificationsRoundTripThroughSaveAndMerge() throws {
        typealias Context = NSManagedObjectContext
        let context = Context(.mainQueue)
        context.persistentStoreCoordinator = try Fixtures.coordinator()
        let author = Author(context: context)
        author.name = "Taylor"
        let book = Book(context: context)
        book.author = author
        book.title = "Birds"
        try context.save()
        typealias Change = Context.ObjectsDidChangeMessage
        let notification = Notification(name: Change.name, object: context, userInfo: [
            NSUpdatedObjectsKey: Set<NSManagedObject>([book]), NSRefreshedObjectsKey: Set<NSManagedObject>([author])
        ])
        let change = try #require(Change.makeMessage(notification))
        let copy = try #require(Change.makeMessage(Change.makeNotification(change)))
        #expect(copy.updated == [book] && copy.refreshed == [author])
        #expect(copy.deleted.isEmpty && copy.invalidated.isEmpty)
        typealias Before = Context.WillSaveMessage
        let willSave = try #require(Before.makeMessage(Notification(name: Before.name, object: context)))
        #expect(Before.makeNotification(willSave).object as? Context === context)
        typealias Save = Context.DidSaveObjectIDsMessage
        typealias Merge = Context.DidMergeChangesMessage
        typealias Async = Context.DidMergeChangesAsyncMessage
        let ids = Set([book.objectID, author.objectID])
        let save = try #require(Save.makeMessage(Notification(name: Save.name, object: context, userInfo: [NSInsertedObjectIDsKey: ids])))
        var saved = Save.makeNotification(save)
        #expect(save.insertedIDs == ids && Merge.makeMessage(saved) == nil)
        saved.name = Merge.name
        let merge = try #require(Merge.makeMessage(saved))
        let asyncMessage = try #require(Async.makeMessage(Merge.makeNotification(merge)))
        let roundTrip = Async.makeNotification(asyncMessage)
        #expect(roundTrip.userInfo?[NSInsertedObjectIDsKey] as? Set<NSManagedObjectID> == ids)
        Context.mergeChanges(fromRemoteContextSave: roundTrip.userInfo ?? [:], into: [context])
        #expect(!context.hasChanges)
    }

    @MainActor @Test func storeReplacementsRetainOrderAcrossNotificationForms() throws {
        typealias Stores = NSPersistentStoreCoordinator.StoresDidChangeMessage
        typealias Async = NSPersistentStoreCoordinator.StoresDidChangeAsyncMessage
        let oldCoordinator = try Fixtures.coordinator()
        let newCoordinator = try Fixtures.coordinator()
        let previous = try #require(oldCoordinator.persistentStores.first)
        let replacement = try #require(newCoordinator.persistentStores.first)
        let event = Notification(name: Stores.name, object: newCoordinator, userInfo: [
            NSAddedPersistentStoresKey: [replacement], NSRemovedPersistentStoresKey: [previous],
            NSUUIDChangedPersistentStoresKey: [previous, replacement]
        ])
        let stores = try #require(Stores.makeMessage(event))
        let asyncMessage = try #require(Async.makeMessage(Stores.makeNotification(stores)))
        let copy = try #require(Stores.makeMessage(Async.makeNotification(asyncMessage)))
        #expect(asyncMessage.removedStores.first === previous && asyncMessage.uuidChangedStores?.newValue === replacement)
        #expect(copy.addedStores.first === replacement && copy.removedStores.first === previous)
        #expect(copy.uuidChangedStores?.oldValue === previous)
    }

    @Test func emptyContextSupportsLockingAndNoOpUndo() throws {
        let context = NSManagedObjectContext()
        context.lock()
        context.unlock()
        try #require(context.tryLock())
        context.unlock()
        context.undo()
        context.redo()
        context.observeValue(forKeyPath: "name", of: context, change: nil, context: nil)
        #expect(!context.hasChanges)
        let type = NSManagedObjectContext.ConcurrencyType(rawValue: .privateQueueConcurrencyType)
        #expect(NSManagedObjectContext(type).concurrencyType == .privateQueueConcurrencyType)
        let events: NSSnapshotEventType = [.undoInsertion, .undoUpdate, .undoDeletion]
        #expect(!events.contains(.mergePolicy) && !events.isEmpty)
    }
}
