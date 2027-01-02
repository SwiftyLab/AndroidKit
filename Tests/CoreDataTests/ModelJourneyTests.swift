import CoreData
import Foundation
import Testing

@Suite struct ModelJourneyTests {
    @Test func modelCopiesKeepIndexesAndTemplateBindingsIndependent() throws {
        let model = Fixtures.model()
        let book = try #require(model.entitiesByName["Book"])
        let author = try #require(model.entitiesByName["Author"])
        #expect(book.relationships(forDestination: author).map(\.name) == ["author"])
        model.setEntities([book], forConfigurationName: "Catalog")
        #expect(model.configurations == ["Catalog"] && model.entities(forConfigurationName: "Catalog") == [book])
        #expect(model.entities(forConfigurationName: nil)?.count == 2)
        #expect(model.isConfiguration(withName: "Catalog", compatibleWithStoreMetadata: [:]))
        let title = try #require(book.attributesByName["title"])
        title.setValidationPredicates([NSPredicate(value: true)], withValidationWarnings: ["Missing title"])
        #expect(title.validationPredicates.count == 1 && title.validationWarnings.first as? String == "Missing title")
        let element = NSFetchIndexElementDescription(property: title, collationType: .binary)
        element.isAscending = false
        let index = NSFetchIndexDescription(name: "Title", elements: [element])
        book.indexes = [index]
        #expect(index.entity === book && element.property === title && element.indexDescription === index)
        let copied = try #require(index.copy() as? NSFetchIndexDescription)
        let key = try #require(copied.elements.first)
        #expect(key.propertyName == "title" && key.indexDescription === copied && !key.isAscending)
        key.isAscending = true
        #expect(!element.isAscending)
        let template = NSFetchRequest<NSFetchRequestResult>(entityName: "Book")
        template.predicate = NSPredicate { _, bindings in bindings?["include"] as? Bool == true }
        model.setFetchRequestTemplate(template, forName: "Catalog")
        let clone = try #require(model.copy() as? NSManagedObjectModel)
        #expect(clone.entitiesByName["Book"] !== book && clone.fetchRequestTemplatesByName.count == 1)
        let include = try #require(clone.fetchRequestFromTemplate(withName: "Catalog", substitutionVariables: ["include": true]))
        let exclude = try #require(clone.fetchRequestFromTemplate(withName: "Catalog", substitutionVariables: ["include": false]))
        #expect(include.predicate?.evaluate(with: "Book") == true && exclude.predicate?.evaluate(with: "Book") == false)
        #expect(clone.fetchRequestFromTemplate(withName: "Unknown", substitutionVariables: [:]) == nil)
        #expect(NSManagedObjectModel(byMerging: [clone, model]) == nil)
        let combined = try #require(NSManagedObjectModel(byMerging: [clone], forStoreMetadata: [:]))
        #expect(combined.entitiesByName.count == 2)
    }

    @Test func backgroundWritesAreVisibleInFreshContexts() async throws {
        let model = Fixtures.model()
        let container = NSPersistentContainer(name: "Reading", managedObjectModel: model)
        let description = NSPersistentStoreDescription()
        description.type = NSInMemoryStoreType
        description.timeout = 10
        description.isReadOnly = false
        description.shouldMigrateStoreAutomatically = true
        description.shouldInferMappingModelAutomatically = true
        description.setOption("reader" as NSString, forKey: "origin")
        description.setValue("WAL" as NSString, forPragmaNamed: "journal_mode")
        let copy = try #require(description.copy() as? NSPersistentStoreDescription)
        #expect(copy.timeout == 10 && !copy.isReadOnly && copy.options["origin"] as? String == "reader")
        #expect(copy.shouldMigrateStoreAutomatically && copy.shouldInferMappingModelAutomatically)
        #expect(copy.sqlitePragmas["journal_mode"] as? String == "WAL")
        container.persistentStoreDescriptions = [copy]
        container.loadPersistentStores { _, error in #expect(error == nil) }
        #expect(container.name == "Reading" && container.managedObjectModel === model)
        let coordinator = container.persistentStoreCoordinator
        let store = try #require(coordinator.persistentStores.first)
        #expect(store.type == NSInMemoryStoreType && store.persistentStoreCoordinator === coordinator)
        let title: String = try await container.performBackgroundTask { context in
            let book = Book(context: context)
            book.title = "First"
            try context.obtainPermanentIDs(for: [book])
            #expect(!book.objectID.isTemporaryID)
            try context.save()
            #expect(context.registeredObject(for: book.objectID) === book)
            return try #require(book.title)
        }
        let reader = container.newBackgroundContext()
        try reader.performAndWait {
            #expect(reader.concurrencyType == .privateQueueConcurrencyType)
            let books = try reader.fetch(NSFetchRequest<Book>(entityName: "Book"))
            let saved = try #require(books.first)
            #expect(saved.title == title && reader.registeredObjects.contains(saved))
            saved.title = "Revised"
            #expect(reader.updatedObjects.contains(saved))
            reader.refresh(saved, mergeChanges: false)
            #expect(saved.title == title)
            reader.delete(saved)
            #expect(reader.deletedObjects.contains(saved))
            reader.reset()
            #expect(reader.registeredObjects.isEmpty)
        }
        try coordinator.remove(store)
        #expect(coordinator.persistentStores.isEmpty)
    }
}
