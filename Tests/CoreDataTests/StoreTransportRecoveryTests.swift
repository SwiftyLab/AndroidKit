import CoreData
import Foundation
import Testing

@Suite struct StoreTransportRecoveryTests {
    private final class DiffObserver: NSObject, NSFetchedResultsControllerDelegate {
        var changes: [CollectionDifference<NSManagedObjectID>] = []
        func controller(_ controller: NSFetchedResultsController<NSFetchRequestResult>,
                        didChangeContentWith diff: CollectionDifference<NSManagedObjectID>) {
            changes.append(diff)
        }
    }

    @Test func idOnlyFetchRecoversTheDiffFromANotificationWithoutChangeSets() throws {
        let context = Fixtures.context(try Fixtures.coordinator())
        try context.performAndWait {
            let first = Book(context: context)
            first.title = "Almanac"
            let second = Book(context: context)
            second.title = "Charts"
            try context.save()
            let request = NSFetchRequest<NSManagedObjectID>(entityName: "Book")
            request.resultType = .managedObjectIDResultType
            request.sortDescriptors = [NSSortDescriptor(key: "title", ascending: true)]
            let controller = NSFetchedResultsController(fetchRequest: request, managedObjectContext: context,
                                                        sectionNameKeyPath: nil, cacheName: nil)
            let observer = DiffObserver()
            controller.delegate = observer
            try controller.performFetch()
            let initial = try #require(controller.fetchedObjects)
            #expect(initial == [first.objectID, second.objectID])
            request.fetchOffset = 1
            NotificationCenter.default.post(name: .NSManagedObjectContextObjectsDidChange, object: context)
            let diff = try #require(observer.changes.first)
            #expect(initial.applying(diff) == [second.objectID])
            #expect(controller.indexPath(forObject: second.objectID) == IndexPath(indexes: [0, 0]))
            request.fetchOffset = 0
            NotificationCenter.default.post(name: .NSManagedObjectContextObjectsDidChange, object: context)
            let restored = try #require(observer.changes.last)
            #expect([second.objectID].applying(restored) == initial)
            #expect(controller.fetchedObjects == initial)
        }
    }

    @Test func removingAnUnloadedRowInAChildPropagatesThroughTheParentToAnotherReader() throws {
        let coordinator = try Fixtures.coordinator()
        let reader = Fixtures.context(coordinator)
        let id = try reader.performAndWait {
            let book = Book(context: reader)
            book.title = "Withdrawn"
            try reader.save()
            return book.objectID
        }
        let parent = Fixtures.context(coordinator)
        let child = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        child.parent = parent
        try child.performAndWait {
            let book = try child.existingObject(with: id)
            child.delete(book)
            try child.save()
        }
        try parent.performAndWait {
            #expect(parent.deletedObjects.map(\.objectID) == [id])
            try parent.save()
        }
        NSManagedObjectContext.mergeChanges(fromRemoteContextSave: [NSDeletedObjectIDsKey: [id]], into: [reader])
        try reader.performAndWait { () throws -> Void in
            #expect(reader.registeredObject(for: id) == nil)
            #expect(try reader.count(for: NSFetchRequest<Book>(entityName: "Book")) == 0)
        }
    }

    @Test func trackingAStoreWithoutAnIdentifierStillResumesAtTheLastKnownTransaction() throws {
        let model = Fixtures.model()
        let entity = try #require(model.entitiesByName["Book"])
        entity.attributesByName["isbn"]?.preservesValueInHistoryOnDeletion = true
        entity.attributesByName["title"]?.preservesValueInHistoryOnDeletion = true
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        let store = try coordinator.addPersistentStore(ofType: NSInMemoryStoreType, configurationName: nil, at: nil,
            options: [NSPersistentHistoryTrackingKey: true, NSPersistentStoreRemoteChangeNotificationPostOptionKey: true])
        store.identifier = nil
        let context = Fixtures.context(coordinator)
        try context.performAndWait {
            let book = Book(context: context)
            book.title = "Working notes"
            try context.save()
            let checkpoint = try #require(coordinator.currentPersistentHistoryToken(fromStores: [store]))
            context.delete(book)
            try context.save()
            let request = NSPersistentHistoryChangeRequest.fetchHistory(after: checkpoint)
            let result = try #require(try context.execute(request) as? NSPersistentHistoryResult)
            let transactions = try #require(result.result as? [NSPersistentHistoryTransaction])
            #expect(transactions.map(\.transactionNumber) == [2])
            let transaction = try #require(transactions.first)
            #expect(transaction.storeID.isEmpty)
            #expect(transaction.token == coordinator.currentPersistentHistoryToken(fromStores: nil))
            let change = try #require(transaction.changes?.first)
            #expect(change.changeType == .delete)
            #expect(change.tombstone?["title"] as? String == "Working notes")
        }
    }

    @Test func unloadedRelationshipsSurviveAnEditAndAStaleFetchedProperty() throws {
        let model = Fixtures.model()
        let entity = try #require(model.entitiesByName["Book"])
        let archive = NSFetchedPropertyDescription()
        archive.name = "archivedCopies"
        archive.fetchRequest = NSFetchRequest<NSFetchRequestResult>(entityName: "RemovedEntity")
        entity.properties.append(archive)
        let context = Fixtures.context(try Fixtures.coordinator(model))
        try context.performAndWait {
            let author = Author(context: context)
            author.name = "Lee"
            let original = Book(context: context)
            original.author = author
            try context.save()
            let authorID = author.objectID
            context.reset()
            let book = try #require(try context.fetch(NSFetchRequest<Book>(entityName: "Book")).first)
            #expect(book.hasFault(forRelationshipNamed: "author"))
            #expect(book.objectIDs(forRelationshipNamed: "author") == [authorID])
            #expect((book.value(forKey: "archivedCopies") as? [Any])?.isEmpty == true)
            book.pages = 72
            try context.save()
            #expect(book.author?.objectID == authorID)
            book.author = nil
            try context.save()
            #expect(book.committedValues(forKeys: ["author"])["author"] is NSNull)
            #expect(book.objectIDs(forRelationshipNamed: "author").isEmpty)
        }
    }
}
