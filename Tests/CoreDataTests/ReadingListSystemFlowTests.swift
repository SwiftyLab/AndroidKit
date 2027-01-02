import CoreData
import Foundation
import Testing

@Suite struct ReadingListSystemFlowTests {
    @Test func childReadsAnUnsavedTitleWithoutMaterializingTheParentsAuthor() throws {
        let coordinator = try Fixtures.coordinator()
        let writer = Fixtures.context(coordinator)
        try writer.performAndWait {
            let author = Author(context: writer)
            author.name = "Blair"
            let book = Book(context: writer)
            book.title = "First draft"
            book.author = author
            try writer.save()
        }
        let parent = Fixtures.context(coordinator)
        let child = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        child.parent = parent
        try parent.performAndWait {
            let book = try #require(try parent.fetch(NSFetchRequest<Book>(entityName: "Book")).first)
            book.title = "Second draft"
            #expect(book.hasFault(forRelationshipNamed: "author"))
        }
        try child.performAndWait {
            let book = try #require(try child.fetch(NSFetchRequest<Book>(entityName: "Book")).first)
            #expect(book.title == "Second draft")
            #expect(book.author?.name == "Blair")
            #expect(book.author?.books?.contains(book) == true)
        }
        try parent.performAndWait {
            let book = try #require(try parent.fetch(NSFetchRequest<Book>(entityName: "Book")).first)
            #expect(book.hasFault(forRelationshipNamed: "author"))
            parent.rollback()
            #expect(book.title == "First draft")
        }
    }

    @Test func repeatedStoreReferencesNotifyOncePerChangedObject() throws {
        let coordinator = try Fixtures.coordinator()
        let store = try #require(coordinator.persistentStores.first)
        let context = Fixtures.context(coordinator)
        try context.performAndWait {
            let book = Book(context: context)
            book.title = "Grove"
            try context.save()
            let request = NSFetchRequest<Book>(entityName: "Book")
            request.affectedStores = [store, store]
            request.sortDescriptors = [NSSortDescriptor(key: "title", ascending: true)]
            let controller = NSFetchedResultsController(fetchRequest: request, managedObjectContext: context,
                                                        sectionNameKeyPath: nil, cacheName: nil)
            let recorder = CoreDataFetchedResultsTests.Recorder()
            controller.delegate = recorder
            try controller.performFetch()
            book.pages = 50
            context.processPendingChanges()
            #expect(recorder.changes.map { $0.0 } == [.update])
            #expect(recorder.didChange == 1)
            let rows = try #require(controller.fetchedObjects)
            #expect(!rows.isEmpty && rows.allSatisfy { $0 === book && $0.pages == 50 })
        }
    }
}
