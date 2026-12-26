import CoreData
import Foundation
import Testing

/// A subclass with accessors over its values, as apps write them here.
final class Book: NSManagedObject {
    var title: String? {
        get { value(forKey: "title") as? String }
        set { setValue(newValue, forKey: "title") }
    }
    var pages: Int16 {
        get { value(forKey: "pages") as? Int16 ?? 0 }
        set { setValue(newValue, forKey: "pages") }
    }
    var author: Author? {
        get { value(forKey: "author") as? Author }
        set { setValue(newValue, forKey: "author") }
    }
}

final class Author: NSManagedObject {
    var name: String? {
        get { value(forKey: "name") as? String }
        set { setValue(newValue, forKey: "name") }
    }
    var books: NSSet? { value(forKey: "books") as? NSSet }
    var awoken = 0
    override func awakeFromInsert() { awoken += 1 }
}

enum Fixtures {
    static func attribute(_ name: String, _ type: NSAttributeType, optional: Bool = true, defaultValue: Any? = nil) -> NSAttributeDescription {
        let attribute = NSAttributeDescription()
        attribute.name = name
        attribute.attributeType = type
        attribute.isOptional = optional
        attribute.defaultValue = defaultValue
        return attribute
    }

    /// Author <->> Book, with a delete rule for the author's books.
    static func model(booksRule: NSDeleteRule = .cascadeDeleteRule, uniqueISBN: Bool = false) -> NSManagedObjectModel {
        let author = NSEntityDescription()
        author.name = "Author"
        author.managedObjectClassName = "CoreDataTests.Author"
        let book = NSEntityDescription()
        book.name = "Book"
        book.managedObjectClassName = "CoreDataTests.Book"

        let books = NSRelationshipDescription()
        books.name = "books"
        books.destinationEntity = book
        books.maxCount = 0
        books.deleteRule = booksRule
        let bookAuthor = NSRelationshipDescription()
        bookAuthor.name = "author"
        bookAuthor.destinationEntity = author
        bookAuthor.maxCount = 1
        bookAuthor.deleteRule = .nullifyDeleteRule
        books.inverseRelationship = bookAuthor
        bookAuthor.inverseRelationship = books

        author.properties = [attribute("name", .stringAttributeType, optional: false), books]
        book.properties = [
            attribute("title", .stringAttributeType),
            attribute("pages", .integer16AttributeType, defaultValue: 0),
            attribute("price", .decimalAttributeType),
            attribute("published", .dateAttributeType),
            attribute("isbn", .stringAttributeType),
            attribute("id", .UUIDAttributeType),
            attribute("cover", .binaryDataAttributeType),
            attribute("inPrint", .booleanAttributeType, defaultValue: true),
            attribute("rating", .doubleAttributeType),
            attribute("tags", .transformableAttributeType),
            bookAuthor,
        ]
        if uniqueISBN { book.uniquenessConstraints = [["isbn"]] }
        let model = NSManagedObjectModel()
        model.entities = [author, book]
        return model
    }

    static func temporaryStoreURL() -> URL {
        URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("CoreDataTests-\(UUID().uuidString)")
            .appendingPathComponent("Store.sqlite")
    }

    static func coordinator(_ model: NSManagedObjectModel = model(), url: URL? = nil) throws -> NSPersistentStoreCoordinator {
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        if let url {
            try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: url)
        } else {
            try coordinator.addPersistentStore(ofType: NSInMemoryStoreType, configurationName: nil, at: nil)
        }
        return coordinator
    }

    static func context(_ coordinator: NSPersistentStoreCoordinator) -> NSManagedObjectContext {
        let context = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        return context
    }
}

@Suite struct CoreDataObjectGraphTests {
    @Test func insertsFetchesAndSorts() throws {
        let context = Fixtures.context(try Fixtures.coordinator())
        try context.performAndWait {
            let author = Author(context: context)
            author.name = "Ada"
            #expect(author.awoken == 1)
            for (title, pages) in [("Notes", 120), ("Engines", 300), ("Analysis", 80)] {
                let book = Book(context: context)
                book.title = title
                book.pages = Int16(pages)
                book.author = author
            }
            #expect(context.hasChanges)
            #expect(context.insertedObjects.count == 4)
            #expect(author.books?.count == 3)
            try context.save()
            #expect(!context.hasChanges)
            #expect(!author.objectID.isTemporaryID)

            let request = NSFetchRequest<Book>(entityName: "Book")
            request.predicate = NSPredicate(format: "pages >= %d AND author.name == %@", 100, "Ada")
            request.sortDescriptors = [NSSortDescriptor(key: "pages", ascending: false)]
            let books = try context.fetch(request)
            #expect(books.map(\.title) == ["Engines", "Notes"])
            #expect(try context.count(for: NSFetchRequest<Book>(entityName: "Book")) == 3)

            let limited = NSFetchRequest<Book>(entityName: "Book")
            limited.sortDescriptors = [NSSortDescriptor(key: "title", ascending: true)]
            limited.fetchOffset = 1
            limited.fetchLimit = 1
            #expect(try context.fetch(limited).map(\.title) == ["Engines"])

            let ids = NSFetchRequest<NSManagedObjectID>(entityName: "Book")
            ids.resultType = .managedObjectIDResultType
            #expect(try context.fetch(ids).count == 3)

            let dictionaries = NSFetchRequest<NSDictionary>(entityName: "Book")
            dictionaries.resultType = .dictionaryResultType
            dictionaries.propertiesToFetch = ["title"]
            dictionaries.sortDescriptors = [NSSortDescriptor(key: "title", ascending: true)]
            let rows = try context.fetch(dictionaries)
            #expect(rows.compactMap { $0["title"] as? String } == ["Analysis", "Engines", "Notes"])
        }
    }

    @Test func pendingChangesAreFetched() throws {
        let context = Fixtures.context(try Fixtures.coordinator())
        try context.performAndWait { () throws in
            let book = Book(context: context)
            book.title = "Draft"
            let request = NSFetchRequest<Book>(entityName: "Book")
            request.predicate = NSPredicate(format: "title BEGINSWITH[c] %@", "dr")
            #expect(try context.fetch(request).count == 1)
            request.includesPendingChanges = false
            #expect(try context.fetch(request).isEmpty)
        }
    }

    @Test func persistsToAFileAndReadsItBack() throws {
        let url = Fixtures.temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let date = Date(timeIntervalSinceReferenceDate: 700_000_000)
        let id = UUID()
        do {
            let context = Fixtures.context(try Fixtures.coordinator(url: url))
            try context.performAndWait {
                let author = Author(context: context)
                author.name = "Grace"
                let book = Book(context: context)
                book.title = "Compilers"
                book.pages = 250
                book.author = author
                book.setValue(Decimal(string: "19.99"), forKey: "price")
                book.setValue(date, forKey: "published")
                book.setValue(id, forKey: "id")
                book.setValue(Data([1, 2, 3]), forKey: "cover")
                book.setValue(false, forKey: "inPrint")
                book.setValue(4.5, forKey: "rating")
                book.setValue(["a", "b"], forKey: "tags")
                try context.save()
            }
        }
        #expect(FileManager.default.fileExists(atPath: url.path))
        let context = Fixtures.context(try Fixtures.coordinator(url: url))
        try context.performAndWait {
            let books = try context.fetch(NSFetchRequest<Book>(entityName: "Book"))
            let book = try #require(books.first)
            #expect(books.count == 1)
            #expect(book.title == "Compilers")
            #expect(book.pages == 250)
            #expect(book.value(forKey: "price") as? Decimal == Decimal(string: "19.99"))
            #expect(book.value(forKey: "published") as? Date == date)
            #expect(book.value(forKey: "id") as? UUID == id)
            #expect(book.value(forKey: "cover") as? Data == Data([1, 2, 3]))
            #expect(book.value(forKey: "inPrint") as? Bool == false)
            #expect(book.value(forKey: "rating") as? Double == 4.5)
            #expect((book.value(forKey: "tags") as? [Any])?.compactMap { $0 as? String } == ["a", "b"])
            #expect(book.author?.name == "Grace")
            #expect(book.author?.books?.count == 1)
            let uri = book.objectID.uriRepresentation()
            #expect(context.persistentStoreCoordinator?.managedObjectID(forURIRepresentation: uri) == book.objectID)
        }
    }

    @Test func deleteRulesCascadeAndNullify() throws {
        let context = Fixtures.context(try Fixtures.coordinator())
        try context.performAndWait {
            let author = Author(context: context)
            author.name = "Mary"
            let book = Book(context: context)
            book.author = author
            try context.save()
            context.delete(book)
            #expect(author.books?.count == 0)
            try context.save()
            let second = Book(context: context)
            second.author = author
            try context.save()
            context.delete(author)
            #expect(second.isDeleted)
            try context.save()
            #expect(try context.count(for: NSFetchRequest<Book>(entityName: "Book")) == 0)
        }
    }

    @Test func denyRuleAndMandatoryValuesFailValidation() throws {
        let context = Fixtures.context(try Fixtures.coordinator(Fixtures.model(booksRule: .denyDeleteRule)))
        try context.performAndWait {
            _ = Author(context: context)
            #expect {
                try context.save()
            } throws: { error in
                (error as? CocoaError)?.code == .validationMissingMandatoryProperty
            }
            context.rollback()
            #expect(!context.hasChanges)
            let author = Author(context: context)
            author.name = "Ann"
            let book = Book(context: context)
            book.author = author
            try context.save()
            context.delete(author)
            #expect {
                try context.save()
            } throws: { error in
                (error as? CocoaError)?.code == .validationRelationshipDeniedDelete
            }
        }
    }

    @Test func childContextsSaveIntoTheirParent() throws {
        let coordinator = try Fixtures.coordinator()
        let parent = Fixtures.context(coordinator)
        let child = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        child.parent = parent
        try child.performAndWait {
            let author = Author(context: child)
            author.name = "Child"
            try child.save()
        }
        try parent.performAndWait {
            #expect(parent.hasChanges)
            #expect(try parent.fetch(NSFetchRequest<Author>(entityName: "Author")).first?.name == "Child")
            try parent.save()
        }
        let other = Fixtures.context(coordinator)
        try other.performAndWait { () throws in
            #expect(try other.fetch(NSFetchRequest<Author>(entityName: "Author")).map(\.name) == ["Child"])
        }
    }

    @Test func uniquenessConstraintsMergeWithObjectTrump() throws {
        let context = Fixtures.context(try Fixtures.coordinator(Fixtures.model(uniqueISBN: true)))
        try context.performAndWait {
            let first = Book(context: context)
            first.setValue("123", forKey: "isbn")
            first.title = "Old"
            try context.save()
            let second = Book(context: context)
            second.setValue("123", forKey: "isbn")
            second.title = "New"
            #expect(throws: (any Error).self) { try context.save() }
            context.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
            try context.save()
            let books = try context.fetch(NSFetchRequest<Book>(entityName: "Book"))
            #expect(books.count == 1)
            #expect(books.first?.title == "New")
        }
    }

    @Test func otherContextsMergeSaves() throws {
        let coordinator = try Fixtures.coordinator()
        let writer = Fixtures.context(coordinator)
        let reader = Fixtures.context(coordinator)
        reader.automaticallyMergesChangesFromParent = true
        let id: NSManagedObjectID = try writer.performAndWait {
            let author = Author(context: writer)
            author.name = "Before"
            try writer.save()
            return author.objectID
        }
        let readerAuthor = reader.performAndWait { reader.object(with: id) as? Author }
        #expect(readerAuthor?.name == "Before")
        try writer.performAndWait {
            (writer.object(with: id) as? Author)?.name = "After"
            try writer.save()
        }
        // The merge runs on the reader's queue, before this block.
        #expect(reader.performAndWait { readerAuthor?.name } == "After")
    }

    @Test func batchRequestsChangeTheStore() throws {
        let context = Fixtures.context(try Fixtures.coordinator())
        try context.performAndWait {
            let insert = NSBatchInsertRequest(entityName: "Book", objects: [["title": "A", "pages": 10], ["title": "B", "pages": 20]])
            insert.resultType = .count
            #expect((try context.execute(insert) as? NSBatchInsertResult)?.result as? Int == 2)
            let update = NSBatchUpdateRequest(entityName: "Book")
            update.predicate = NSPredicate(format: "title == %@", "A")
            update.propertiesToUpdate = ["pages": 99]
            update.resultType = .updatedObjectsCountResultType
            #expect((try context.execute(update) as? NSBatchUpdateResult)?.result as? Int == 1)
            let fetch = NSFetchRequest<Book>(entityName: "Book")
            fetch.predicate = NSPredicate(format: "pages == 99")
            #expect(try context.fetch(fetch).map(\.title) == ["A"])
            let delete = NSBatchDeleteRequest(fetchRequest: NSFetchRequest<NSFetchRequestResult>(entityName: "Book"))
            delete.resultType = .resultTypeObjectIDs
            let deleted = (try context.execute(delete) as? NSBatchDeleteResult)?.result as? [NSManagedObjectID]
            #expect(deleted?.count == 2)
        }
    }

    @Test func asyncPerformReturnsTheBlocksValue() async throws {
        let coordinator = try Fixtures.coordinator()
        let context = Fixtures.context(coordinator)
        let count = try await context.perform {
            let author = Author(context: context)
            author.name = "Async"
            try context.save()
            return try context.count(for: NSFetchRequest<Author>(entityName: "Author"))
        }
        #expect(count == 1)
    }

    @Test func changedValuesAndRollback() throws {
        let context = Fixtures.context(try Fixtures.coordinator())
        try context.performAndWait {
            let book = Book(context: context)
            book.title = "One"
            try context.save()
            book.title = "Two"
            #expect(book.isUpdated)
            #expect(book.changedValues()["title"] as? String == "Two")
            #expect(book.committedValues(forKeys: ["title"])["title"] as? String == "One")
            context.rollback()
            #expect(book.title == "One")
            #expect(!book.hasChanges)
        }
    }
}

@Suite struct CoreDataModelFileTests {
    @Test func modelReferencesAndMergeConflictsKeepWhatTheyWereGiven() throws {
        let model = Fixtures.model()
        let reference = NSManagedObjectModelReference(model: model, versionChecksum: "abc")
        #expect(reference.resolvedModel === model)
        #expect(reference.versionChecksum == "abc")

        let context = Fixtures.context(try Fixtures.coordinator(model))
        let object = NSManagedObject(entity: model.entitiesByName["Book"]!, insertInto: context)
        let conflict = NSMergeConflict(source: object, newVersion: 3, oldVersion: 2, cachedSnapshot: nil, persistedSnapshot: nil)
        #expect(conflict.newVersionNumber == 3)
        #expect(conflict.oldVersionNumber == 2)
        try context.persistentStoreCoordinator?.finishDeferredLightweightMigration()
    }

    static let contents = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <model type="com.apple.IDECoreDataModeler.DataModel" documentVersion="1.0" sourceLanguage="Swift">
        <entity name="List" representedClassName="List" syncable="YES" codeGenerationType="class">
            <attribute name="name" attributeType="String" defaultValueString="Untitled"/>
            <attribute name="order" optional="YES" attributeType="Integer 32" defaultValueString="0" usesScalarValueType="YES"/>
            <relationship name="items" optional="YES" toMany="YES" deletionRule="Cascade" destinationEntity="Item" inverseName="list" inverseEntity="Item"/>
            <uniquenessConstraints>
                <uniquenessConstraint>
                    <constraint value="name"/>
                </uniquenessConstraint>
            </uniquenessConstraints>
        </entity>
        <entity name="Item" representedClassName="Item" syncable="YES">
            <attribute name="done" optional="YES" attributeType="Boolean" defaultValueString="NO" usesScalarValueType="YES"/>
            <attribute name="title" optional="YES" attributeType="String"/>
            <relationship name="list" optional="YES" maxCount="1" deletionRule="Nullify" destinationEntity="List" inverseName="items" inverseEntity="List"/>
        </entity>
        <fetchRequest name="OpenItems" entity="Item" predicateString="done == NO"/>
    </model>
    """

    @Test func readsAnXcodeDataModel() throws {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("Model-\(UUID().uuidString).xcdatamodeld")
        let version = folder.appendingPathComponent("Model.xcdatamodel")
        try FileManager.default.createDirectory(at: version, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data(Self.contents.utf8).write(to: version.appendingPathComponent("contents"))

        let model = try #require(NSManagedObjectModel(contentsOf: folder))
        let list = try #require(model.entitiesByName["List"])
        let item = try #require(model.entitiesByName["Item"])
        #expect(list.attributesByName["name"]?.attributeType == .stringAttributeType)
        #expect(list.attributesByName["name"]?.isOptional == false)
        #expect(list.attributesByName["order"]?.defaultValue as? Int32 == 0)
        #expect(list.relationshipsByName["items"]?.isToMany == true)
        #expect(list.relationshipsByName["items"]?.destinationEntity === item)
        #expect(list.relationshipsByName["items"]?.inverseRelationship === item.relationshipsByName["list"])
        #expect(list.relationshipsByName["items"]?.deleteRule == .cascadeDeleteRule)
        #expect(list.uniquenessConstraints.first?.first as? String == "name")
        #expect(model.fetchRequestTemplate(forName: "OpenItems")?.entityName == "Item")

        let context = Fixtures.context(try Fixtures.coordinator(model))
        try context.performAndWait {
            let groceries = NSEntityDescription.insertNewObject(forEntityName: "List", into: context)
            #expect(groceries.value(forKey: "name") as? String == "Untitled")
            let milk = NSEntityDescription.insertNewObject(forEntityName: "Item", into: context)
            milk.setValue("Milk", forKey: "title")
            milk.setValue(groceries, forKey: "list")
            let eggs = NSEntityDescription.insertNewObject(forEntityName: "Item", into: context)
            eggs.setValue("Eggs", forKey: "title")
            eggs.setValue(true, forKey: "done")
            eggs.setValue(groceries, forKey: "list")
            try context.save()
            let open = try #require(model.fetchRequestTemplate(forName: "OpenItems"))
            #expect(try context.fetch(open).compactMap { ($0 as? NSManagedObject)?.value(forKey: "title") as? String } == ["Milk"])
            let lists = NSFetchRequest<NSManagedObject>(entityName: "List")
            lists.predicate = NSPredicate(format: "ANY items.title == %@ AND items.@count == 2", "Eggs")
            #expect(try context.fetch(lists).count == 1)
        }
    }
}

@Suite struct CoreDataFetchedResultsTests {
    final class Recorder: NSObject, NSFetchedResultsControllerDelegate {
        var changes: [(NSFetchedResultsChangeType, IndexPath?, IndexPath?)] = []
        var didChange = 0
        func controller(_ controller: NSFetchedResultsController<NSFetchRequestResult>, didChange anObject: Any, at indexPath: IndexPath?, for type: NSFetchedResultsChangeType, newIndexPath: IndexPath?) {
            changes.append((type, indexPath, newIndexPath))
        }
        func controllerDidChangeContent(_ controller: NSFetchedResultsController<NSFetchRequestResult>) { didChange += 1 }
    }

    @Test func groupsIntoSectionsAndReportsChanges() throws {
        let context = Fixtures.context(try Fixtures.coordinator())
        let recorder = Recorder()
        try context.performAndWait {
            for (title, pages) in [("A", 1), ("B", 1), ("C", 2)] {
                let book = Book(context: context)
                book.title = title
                book.pages = Int16(pages)
            }
            try context.save()
            let request = NSFetchRequest<Book>(entityName: "Book")
            request.sortDescriptors = [NSSortDescriptor(key: "pages", ascending: true), NSSortDescriptor(key: "title", ascending: true)]
            let controller = NSFetchedResultsController(fetchRequest: request, managedObjectContext: context, sectionNameKeyPath: "pages", cacheName: nil)
            controller.delegate = recorder
            try controller.performFetch()
            #expect(controller.sections?.map(\.numberOfObjects) == [2, 1])
            #expect(controller.sections?.map(\.name) == ["1", "2"])
            #expect(controller.object(at: IndexPath(indexes: [1, 0])).title == "C")

            let new = Book(context: context)
            new.title = "AA"
            new.pages = 1
            context.processPendingChanges()
            #expect(recorder.didChange == 1)
            #expect(recorder.changes.contains { $0.0 == .insert && $0.2 == IndexPath(indexes: [0, 1]) })
            #expect(controller.fetchedObjects?.count == 4)
        }
    }
}
