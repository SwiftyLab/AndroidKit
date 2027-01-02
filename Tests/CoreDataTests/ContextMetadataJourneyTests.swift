import CoreData
import Foundation
import Testing

@Suite struct ContextMetadataJourneyTests {
    private final class Observer: NSObject, NSFetchedResultsControllerDelegate {}

    @Test func saveWithDefaultSectionAndObjectCallbacks() throws {
        let store = NSPersistentStoreDescription()
        store.type = NSInMemoryStoreType
        let context = Fixtures.context(try Fixtures.coordinator())
        try context.performAndWait {
            context.userInfo["source"] = "import"
            try context.setQueryGenerationFrom(nil)
            #expect(context.queryGenerationToken == nil)
            let observer = Observer()
            let request = NSFetchRequest<Book>(entityName: "Book")
            request.sortDescriptors = [NSSortDescriptor(key: "title", ascending: true)]
            let controller = NSFetchedResultsController(fetchRequest: request, managedObjectContext: context,
                                                        sectionNameKeyPath: "title", cacheName: nil)
            controller.delegate = observer
            try controller.performFetch()
            let book = Book(context: context)
            book.title = "Atlas"
            try context.save()
            #expect(controller.sections?.first?.name == "Atlas")
            #expect(controller.fetchedObjects?.first === book)
            #expect(controller.delegate === observer)
            #expect(context.userInfo["source"] as? String == "import")
        }
    }
}
