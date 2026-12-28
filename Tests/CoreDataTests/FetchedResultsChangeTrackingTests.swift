import CoreData
import Foundation
import Testing

@Suite struct FetchedResultsChangeTrackingTests {
    @MainActor @Test func notificationsWithoutPayloadsRepresentEmptyChanges() throws {
        typealias Context = NSManagedObjectContext
        typealias Coordinator = NSPersistentStoreCoordinator
        let coordinator = try Fixtures.coordinator()
        let context = Context(.mainQueue)
        context.persistentStoreCoordinator = coordinator
        func event(_ name: Notification.Name) -> Notification { Notification(name: name, object: context) }
        let save = try #require(Context.DidSaveMessage.makeMessage(event(Context.DidSaveMessage.name)))
        let change = try #require(Context.ObjectsDidChangeMessage.makeMessage(event(Context.ObjectsDidChangeMessage.name)))
        #expect(save.inserted.isEmpty && save.updated.isEmpty && change.deleted.isEmpty)
        let ids = event(Context.DidSaveObjectIDsMessage.name)
        let merge = event(Context.DidMergeChangesMessage.name)
        #expect(Context.DidSaveObjectIDsMessage.makeMessage(ids)?.insertedIDs == [])
        #expect(Context.DidSaveObjectIDsAsyncMessage.makeMessage(ids)?.updatedIDs == [])
        #expect(Context.DidMergeChangesMessage.makeMessage(merge)?.deletedIDs == [])
        #expect(Context.DidMergeChangesAsyncMessage.makeMessage(merge)?.invalidatedIDs == [])
        let stores = Notification(name: Coordinator.StoresDidChangeMessage.name, object: coordinator)
        #expect(Coordinator.StoresDidChangeMessage.makeMessage(stores)?.addedStores.isEmpty == true)
        #expect(Coordinator.StoresDidChangeAsyncMessage.makeMessage(stores)?.removedStores.isEmpty == true)
        let remote = Notification(name: Coordinator.RemoteChangeMessage.name, object: coordinator)
        let message = try #require(Coordinator.RemoteChangeMessage.makeMessage(remote))
        #expect(message.storeUUID.isEmpty && message.storeURL.path == "/dev/null" && message.historyToken == nil)
        #expect(Coordinator.RemoteChangeMessage.makeNotification(message).object as? Coordinator === coordinator)
    }

    @Test func updatingAndMovingExistingRowsPreservesSectionLookup() throws {
        let context = Fixtures.context(try Fixtures.coordinator())
        try context.performAndWait {
            let request = NSFetchRequest<Book>(entityName: "Book")
            request.sortDescriptors = [NSSortDescriptor(key: "title", ascending: true)]
            let controller = NSFetchedResultsController(fetchRequest: request, managedObjectContext: context,
                                                        sectionNameKeyPath: "title", cacheName: nil)
            let events = CoreDataFetchedResultsTests.Recorder()
            controller.delegate = events
            let first = Book(context: context)
            first.title = "Birch"
            let second = Book(context: context)
            second.title = "Oak"
            try context.save()
            #expect(controller.indexPath(forObject: first) == nil && controller.sectionIndexTitles.isEmpty)
            #expect(controller.section(forSectionIndexTitle: "O", at: 3) == 3)
            try controller.performFetch()
            #expect(controller.section(forSectionIndexTitle: "O", at: 0) == 1)
            first.pages = 120
            context.processPendingChanges()
            #expect(events.changes.contains { $0.0 == .update })
            first.title = "Yew"
            context.processPendingChanges()
            #expect(controller.indexPath(forObject: first) == IndexPath(indexes: [1, 0]))
            #expect(events.changes.contains { $0.0 == .move })
        }
    }

    private final class LowercaseTitles: NSFetchedResultsController<Book> {
        override func sectionIndexTitle(forSectionName sectionName: String) -> String? { sectionName.lowercased() }
    }

    @Test func aSubclassNamesIndexTitlesUnlessTheDelegateDoes() throws {
        let context = Fixtures.context(try Fixtures.coordinator())
        try context.performAndWait {
            let book = Book(context: context)
            book.title = "Oak"
            try context.save()
            let request = NSFetchRequest<Book>(entityName: "Book")
            request.sortDescriptors = [NSSortDescriptor(key: "title", ascending: true)]
            let controller = LowercaseTitles(fetchRequest: request, managedObjectContext: context,
                                             sectionNameKeyPath: "title", cacheName: nil)
            try controller.performFetch()
            #expect(controller.sectionIndexTitles == ["oak"])
            let events = CoreDataFetchedResultsTests.Recorder()
            controller.delegate = events
            try controller.performFetch()
            #expect(controller.sectionIndexTitles == ["oak"])
            let plain = NSFetchedResultsController(fetchRequest: request, managedObjectContext: context,
                                                   sectionNameKeyPath: "title", cacheName: nil)
            plain.delegate = events
            try plain.performFetch()
            #expect(plain.sectionIndexTitles == ["O"])
        }
    }
}
