// Persistent history, the typed notification messages, mapping models, the migration manager and staged migration.

import CoreData
import Foundation
import Testing

private enum History {
    static func coordinator(url: URL, model: NSManagedObjectModel = Fixtures.model()) throws -> NSPersistentStoreCoordinator {
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: url,
                                           options: [NSPersistentHistoryTrackingKey: true as NSNumber])
        return coordinator
    }

    static func fetch(_ request: NSPersistentHistoryChangeRequest, in context: NSManagedObjectContext) throws -> [NSPersistentHistoryTransaction] {
        try context.performAndWait {
            (try context.execute(request) as? NSPersistentHistoryResult)?.result as? [NSPersistentHistoryTransaction] ?? []
        }
    }
}

@Suite struct CoreDataPersistentHistoryTests {
    @Test func recordsInsertsUpdatesAndDeletes() throws {
        let model = Fixtures.model()
        (model.entitiesByName["Book"]!.attributesByName["isbn"]!).preservesValueInHistoryOnDeletion = true
        let url = Fixtures.temporaryStoreURL()
        let coordinator = try History.coordinator(url: url, model: model)
        #expect(coordinator.currentPersistentHistoryToken(fromStores: nil) != nil)
        let context = Fixtures.context(coordinator)
        context.transactionAuthor = "importer"
        context.name = "background"
        let book: Book = try context.performAndWait {
            let book = Book(context: context)
            book.title = "Notes"
            book.setValue("123", forKey: "isbn")
            try context.save()
            return book
        }
        let afterInsert = coordinator.currentPersistentHistoryToken(fromStores: nil)
        try context.performAndWait {
            book.pages = 42
            try context.save()
            context.delete(book)
            try context.save()
        }

        let all = try History.fetch(.fetchHistory(after: nil as NSPersistentHistoryToken?), in: context)
        #expect(all.map(\.transactionNumber) == [1, 2, 3])
        #expect(all.allSatisfy { $0.author == "importer" && $0.contextName == "background" })
        #expect(all[0].storeID == coordinator.persistentStores[0].identifier)
        let changes = all.compactMap { $0.changes?.first }
        #expect(changes.map(\.changeType) == [.insert, .update, .delete])
        #expect(changes.allSatisfy { $0.changedObjectID == book.objectID })
        #expect(changes[0].transaction === all[0])
        #expect(changes[1].updatedProperties?.map(\.name) == ["pages"])
        #expect(changes[0].updatedProperties == nil)
        #expect(changes[2].tombstone?["isbn"] as? String == "123")

        let later = try History.fetch(.fetchHistory(after: afterInsert), in: context)
        #expect(later.map(\.transactionNumber) == [2, 3])
        let byTransaction = try History.fetch(.fetchHistory(after: all[1]), in: context)
        #expect(byTransaction.map(\.transactionNumber) == [3])
        #expect(try History.fetch(.fetchHistory(after: Date.distantFuture), in: context).isEmpty)

        // History is kept in the store's file.
        let reopened = try History.coordinator(url: url, model: model)
        let again = try History.fetch(.fetchHistory(after: nil as NSPersistentHistoryToken?), in: Fixtures.context(reopened))
        #expect(again.count == 3)
        #expect(again.last?.changes?.first?.changeType == .delete)
    }

    @Test func resultTypesAndPredicates() throws {
        let coordinator = try History.coordinator(url: Fixtures.temporaryStoreURL())
        let context = Fixtures.context(coordinator)
        try context.performAndWait {
            for author in ["a", "b", "a"] {
                context.transactionAuthor = author
                let book = Book(context: context)
                book.title = author
                try context.save()
            }
        }
        let request = NSPersistentHistoryChangeRequest.fetchHistory(after: nil as NSPersistentHistoryToken?)
        let fetch = try #require(NSPersistentHistoryTransaction.fetchRequest)
        fetch.predicate = NSPredicate(format: "author == %@", "a")
        request.fetchRequest = fetch
        #expect(try History.fetch(request, in: context).count == 2)
        #expect(NSPersistentHistoryTransaction.entityDescription?.attributesByName["author"] != nil)

        try context.performAndWait {
            let count = NSPersistentHistoryChangeRequest.fetchHistory(after: nil as NSPersistentHistoryToken?)
            count.resultType = .count
            #expect((try context.execute(count) as? NSPersistentHistoryResult)?.result as? Int == 3)
            let ids = NSPersistentHistoryChangeRequest.fetchHistory(after: nil as NSPersistentHistoryToken?)
            ids.resultType = .objectIDs
            #expect(((try context.execute(ids) as? NSPersistentHistoryResult)?.result as? [NSManagedObjectID])?.count == 3)
            let changesOnly = NSPersistentHistoryChangeRequest.fetchHistory(after: nil as NSPersistentHistoryToken?)
            changesOnly.resultType = .changesOnly
            #expect(((try context.execute(changesOnly) as? NSPersistentHistoryResult)?.result as? [NSPersistentHistoryChange])?.count == 3)
            let transactionsOnly = NSPersistentHistoryChangeRequest.fetchHistory(after: nil as NSPersistentHistoryToken?)
            transactionsOnly.resultType = .transactionsOnly
            let bare = (try context.execute(transactionsOnly) as? NSPersistentHistoryResult)?.result as? [NSPersistentHistoryTransaction]
            #expect(bare?.count == 3 && bare?.first?.changes == nil)
        }
    }

    @Test func deletingHistoryExpiresOlderTokens() throws {
        let coordinator = try History.coordinator(url: Fixtures.temporaryStoreURL())
        let context = Fixtures.context(coordinator)
        var tokens: [NSPersistentHistoryToken] = []
        try context.performAndWait {
            for title in ["one", "two", "three"] {
                let book = Book(context: context)
                book.title = title
                try context.save()
                tokens.append(try #require(coordinator.currentPersistentHistoryToken(fromStores: nil)))
            }
        }
        try context.performAndWait {
            let delete = NSPersistentHistoryChangeRequest.deleteHistory(before: tokens[1])
            #expect(delete.token == tokens[1])
            let result = try context.execute(delete) as? NSPersistentHistoryResult
            #expect(result?.result as? Bool == true)
        }
        #expect(try History.fetch(.fetchHistory(after: tokens[1]), in: context).map(\.transactionNumber) == [3])
        #expect(throws: CocoaError.self) { try History.fetch(.fetchHistory(after: tokens[0]), in: context) }
    }

    @Test func tokensCodeAndCompare() throws {
        let coordinator = try History.coordinator(url: Fixtures.temporaryStoreURL())
        let context = Fixtures.context(coordinator)
        var saved: NSPersistentHistoryToken?
        let observer = NotificationCenter.default.addObserver(forName: .NSManagedObjectContextDidSave, object: context, queue: nil) { note in
            saved = note.userInfo?[NSPersistentHistoryTokenKey] as? NSPersistentHistoryToken
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        try context.performAndWait {
            _ = Book(context: context)
            try context.save()
        }
        let token = try #require(coordinator.currentPersistentHistoryToken(fromStores: coordinator.persistentStores))
        #expect(saved == token)
        let data = try NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true)
        let decoded = try NSKeyedUnarchiver.unarchivedObject(ofClass: NSPersistentHistoryToken.self, from: data)
        #expect(decoded == token)
        #expect(NSPersistentHistoryToken.supportsSecureCoding)

        let untracked = try Fixtures.coordinator()
        #expect(untracked.currentPersistentHistoryToken(fromStores: nil) == nil)
    }

    @Test func transactionNotificationsMergeIntoOtherContexts() throws {
        let coordinator = try History.coordinator(url: Fixtures.temporaryStoreURL())
        let writer = Fixtures.context(coordinator)
        let reader = Fixtures.context(coordinator)
        let book: Book = try writer.performAndWait {
            let book = Book(context: writer)
            book.title = "Draft"
            try writer.save()
            return book
        }
        let readerBook = try reader.performAndWait { try #require(reader.existingObject(with: book.objectID) as? Book) }
        try writer.performAndWait {
            book.title = "Final"
            try writer.save()
        }
        let last = try #require(History.fetch(.fetchHistory(after: nil as NSPersistentHistoryToken?), in: reader).last)
        let note = last.objectIDNotification()
        #expect((note.userInfo?[NSUpdatedObjectIDsKey] as? Set<NSManagedObjectID>) == [book.objectID])
        reader.performAndWait { reader.mergeChanges(fromContextDidSave: note) }
        #expect(readerBook.title == "Final")
    }
}

@Suite struct CoreDataMessageTests {
    @MainActor @Test func contextMessagesRoundTrip() throws {
        // A main-queue context posts its notifications on the main thread, which the main-actor messages need.
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = try Fixtures.coordinator()
        var didSave: NSManagedObjectContext.DidSaveMessage?
        var didChange: NSManagedObjectContext.ObjectsDidChangeMessage?
        var idsSaved: NSManagedObjectContext.DidSaveObjectIDsAsyncMessage?
        let observers = [
            NotificationCenter.default.addObserver(forName: .NSManagedObjectContextDidSave, object: context, queue: nil) { note in
                MainActor.assumeIsolated { didSave = NSManagedObjectContext.DidSaveMessage.makeMessage(note) }
            },
            NotificationCenter.default.addObserver(forName: .NSManagedObjectContextObjectsDidChange, object: context, queue: nil) { note in
                MainActor.assumeIsolated { if didChange == nil { didChange = NSManagedObjectContext.ObjectsDidChangeMessage.makeMessage(note) } }
            },
            NotificationCenter.default.addObserver(forName: .NSManagedObjectContextDidSaveObjectIDs, object: context, queue: nil) { note in
                idsSaved = NSManagedObjectContext.DidSaveObjectIDsAsyncMessage.makeMessage(note)
            },
        ]
        defer { for observer in observers { NotificationCenter.default.removeObserver(observer) } }
        let book = Book(context: context)
        book.title = "Message"
        context.processPendingChanges()
        try context.save()
        #expect(didSave?.context === context)
        #expect(didSave?.inserted.contains(book) == true)
        #expect(didChange?.inserted.contains(book) == true)
        #expect(idsSaved?.insertedIDs == [book.objectID])
        #expect(idsSaved?.historyToken == nil)

        let message = try #require(didSave)
        let rebuilt = NSManagedObjectContext.DidSaveMessage.makeNotification(message)
        #expect(rebuilt.name == .NSManagedObjectContextDidSave)
        #expect(NSManagedObjectContext.DidSaveMessage.makeMessage(rebuilt)?.inserted == message.inserted)
        #expect(NSManagedObjectContext.WillSaveMessage.makeMessage(rebuilt) == nil)
        let ids = try #require(idsSaved)
        #expect(NSManagedObjectContext.DidSaveObjectIDsAsyncMessage.makeMessage(NSManagedObjectContext.DidSaveObjectIDsAsyncMessage.makeNotification(ids))?.insertedIDs == [book.objectID])
        #expect(NSManagedObjectContext.DidMergeChangesMessage.name == .NSManagedObjectContextDidMergeChangesObjectIDs)
    }

    @Test func coordinatorMessages() throws {
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: Fixtures.model())
        var added: [NSPersistentStore] = []
        let observer = NotificationCenter.default.addObserver(forName: .NSPersistentStoreCoordinatorStoresDidChange, object: coordinator, queue: nil) { note in
            added += NSPersistentStoreCoordinator.StoresDidChangeAsyncMessage.makeMessage(note)?.addedStores ?? []
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        let store = try coordinator.addPersistentStore(ofType: NSInMemoryStoreType, configurationName: nil, at: nil)
        #expect(added == [store])

        let url = URL(fileURLWithPath: "/tmp/store.sqlite")
        let remote = NSPersistentStoreCoordinator.RemoteChangeMessage.makeMessage(Notification(
            name: .NSPersistentStoreRemoteChange, object: coordinator, userInfo: [NSStoreUUIDKey: "ABC", NSPersistentStoreURLKey: url]))
        #expect(remote?.storeUUID == "ABC")
        #expect(remote?.storeURL == url)
        #expect(remote.map(NSPersistentStoreCoordinator.RemoteChangeMessage.makeNotification)?.userInfo?[NSStoreUUIDKey] as? String == "ABC")
    }
}

/// Upper-cases names as it copies them, for the custom policy test.
final class UppercasingMigrationPolicy: NSEntityMigrationPolicy, @unchecked Sendable {
    override func createDestinationInstances(forSource sInstance: NSManagedObject, in mapping: NSEntityMapping, manager: NSMigrationManager) throws {
        try super.createDestinationInstances(forSource: sInstance, in: mapping, manager: manager)
        for destination in manager.destinationInstances(forEntityMappingName: mapping.name, sourceInstances: [sInstance]) {
            destination.setValue((sInstance.value(forKey: "name") as? String)?.uppercased(), forKey: "name")
        }
    }
}

/// Cancels the migration as soon as it begins.
final class CancellingMigrationPolicy: NSEntityMigrationPolicy, @unchecked Sendable {
    override func begin(_ mapping: NSEntityMapping, with manager: NSMigrationManager) throws {
        manager.cancelMigrationWithError(CocoaError(.userCancelled))
    }
}

private enum Versions {
    /// Version 1: Author(name) <->> Book(title).
    static func v1() -> NSManagedObjectModel { model(bookTitle: "title", authorEntity: "Author") }

    /// Version 2: the book's title renamed to heading, the author entity to Writer, and a new pages attribute.
    static func v2() -> NSManagedObjectModel {
        let model = model(bookTitle: "heading", authorEntity: "Writer")
        model.entitiesByName["Book"]!.attributesByName["heading"]!.renamingIdentifier = "title"
        model.entitiesByName["Writer"]!.renamingIdentifier = "Author"
        let pages = Fixtures.attribute("pages", .integer64AttributeType, defaultValue: 0)
        let book = model.entitiesByName["Book"]!
        book.properties = book.properties + [pages]
        return model
    }

    private static func model(bookTitle: String, authorEntity: String) -> NSManagedObjectModel {
        let author = NSEntityDescription()
        author.name = authorEntity
        let book = NSEntityDescription()
        book.name = "Book"
        let books = NSRelationshipDescription()
        books.name = "books"
        books.destinationEntity = book
        books.maxCount = 0
        let bookAuthor = NSRelationshipDescription()
        bookAuthor.name = "author"
        bookAuthor.destinationEntity = author
        bookAuthor.maxCount = 1
        books.inverseRelationship = bookAuthor
        bookAuthor.inverseRelationship = books
        author.properties = [Fixtures.attribute("name", .stringAttributeType), books]
        book.properties = [Fixtures.attribute(bookTitle, .stringAttributeType), bookAuthor]
        let model = NSManagedObjectModel()
        model.entities = [author, book]
        return model
    }

    static func seed(_ url: URL) throws {
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: v1())
        try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: url)
        let context = Fixtures.context(coordinator)
        try context.performAndWait {
            let author = NSEntityDescription.insertNewObject(forEntityName: "Author", into: context)
            author.setValue("ada", forKey: "name")
            for title in ["Notes", "Engines"] {
                let book = NSEntityDescription.insertNewObject(forEntityName: "Book", into: context)
                book.setValue(title, forKey: "title")
                book.setValue(author, forKey: "author")
            }
            try context.save()
        }
    }
}

@Suite struct CoreDataMigrationTests {
    @Test func infersMappingsByNameAndRenamingIdentifier() throws {
        let mapping = try NSMappingModel.inferredMappingModel(forSourceModel: Versions.v1(), destinationModel: Versions.v2())
        let byName = mapping.entityMappingsByName
        let writer = try #require(byName["AuthorToWriter"])
        #expect(writer.sourceEntityName == "Author")
        #expect(writer.destinationEntityName == "Writer")
        let book = try #require(byName["BookToBook"])
        #expect(book.mappingType == .transformEntityMappingType)
        #expect(book.attributeMappings?.compactMap(\.name).sorted() == ["heading", "pages"])
        #expect(book.relationshipMappings?.compactMap(\.name) == ["author"])
        let same = try NSMappingModel.inferredMappingModel(forSourceModel: Versions.v1(), destinationModel: Versions.v1())
        #expect(same.entityMappings.allSatisfy { $0.mappingType == .copyEntityMappingType })
        #expect(NSMappingModel(from: nil, forSourceModel: Versions.v1(), destinationModel: Versions.v2()) == nil)
    }

    @Test func migratesAStoreWithRelationships() throws {
        let source = Fixtures.temporaryStoreURL()
        try Versions.seed(source)
        let destination = Fixtures.temporaryStoreURL()
        let v2 = Versions.v2()
        let manager = NSMigrationManager(sourceModel: Versions.v1(), destinationModel: v2)
        let mapping = try NSMappingModel.inferredMappingModel(forSourceModel: manager.sourceModel, destinationModel: v2)
        try manager.migrateStore(from: source, type: .sqlite, mapping: mapping, to: destination, type: .sqlite)
        #expect(manager.migrationProgress == 1)

        let context = Fixtures.context(try Fixtures.coordinator(v2, url: destination))
        try context.performAndWait {
            let writers = try context.fetch(NSFetchRequest<NSManagedObject>(entityName: "Writer"))
            #expect(writers.map { $0.value(forKey: "name") as? String } == ["ada"])
            let books = try context.fetch(NSFetchRequest<NSManagedObject>(entityName: "Book"))
            #expect(Set(books.compactMap { $0.value(forKey: "heading") as? String }) == ["Notes", "Engines"])
            #expect(books.allSatisfy { $0.value(forKey: "author") as? NSManagedObject === writers.first })
            #expect((writers.first?.value(forKey: "books") as? NSSet)?.count == 2)
        }
    }

    @Test func runsACustomPolicyAndCanBeCancelled() throws {
        let source = Fixtures.temporaryStoreURL()
        try Versions.seed(source)
        let v1 = Versions.v1()
        let mapping = try NSMappingModel.inferredMappingModel(forSourceModel: v1, destinationModel: v1)
        mapping.entityMappingsByName["AuthorToAuthor"]?.entityMigrationPolicyClassName = NSStringFromClass(UppercasingMigrationPolicy.self)
        let destination = Fixtures.temporaryStoreURL()
        let manager = NSMigrationManager(sourceModel: v1, destinationModel: v1)
        try manager.migrateStore(from: source, sourceType: NSSQLiteStoreType, with: mapping, toDestinationURL: destination, destinationType: NSSQLiteStoreType)
        let context = Fixtures.context(try Fixtures.coordinator(v1, url: destination))
        try context.performAndWait {
            let authors = try context.fetch(NSFetchRequest<NSManagedObject>(entityName: "Author"))
            #expect(authors.map { $0.value(forKey: "name") as? String } == ["ADA"])
        }

        mapping.entityMappingsByName["AuthorToAuthor"]?.entityMigrationPolicyClassName = NSStringFromClass(CancellingMigrationPolicy.self)
        #expect(throws: CocoaError(.userCancelled)) {
            try manager.migrateStore(from: source, sourceType: NSSQLiteStoreType, with: mapping,
                                     toDestinationURL: Fixtures.temporaryStoreURL(), destinationType: NSSQLiteStoreType)
        }
    }

    @Test func stagedMigrationRunsCustomStageHandlers() throws {
        let url = Fixtures.temporaryStoreURL()
        try Versions.seed(url)
        let v1 = Versions.v1(), v2 = Versions.v2()
        let stage = NSCustomMigrationStage(migratingFrom: NSManagedObjectModelReference(model: v1, versionChecksum: v1.versionChecksum),
                                           to: NSManagedObjectModelReference(model: v2, versionChecksum: v2.versionChecksum))
        stage.label = "v1 to v2"
        var seen: [String] = []
        stage.willMigrateHandler = { manager, stage in
            let context = try #require(manager.container?.viewContext)
            let books = try context.fetch(NSFetchRequest<NSManagedObject>(entityName: "Book"))
            seen.append("will \(books.count)")
            for book in books { book.setValue((book.value(forKey: "title") as? String)?.lowercased(), forKey: "title") }
        }
        stage.didMigrateHandler = { manager, _ in
            let context = try #require(manager.container?.viewContext)
            for book in try context.fetch(NSFetchRequest<NSManagedObject>(entityName: "Book")) { book.setValue(7 as Int64, forKey: "pages") }
            seen.append("did")
        }
        let manager = NSStagedMigrationManager([NSLightweightMigrationStage(["unused"]), stage])
        #expect(manager.stages.count == 2)
        let target = NSPersistentStoreCoordinator(managedObjectModel: v2)
        try target.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: url,
                                      options: [NSPersistentStoreStagedMigrationManagerOptionKey: manager])
        #expect(seen == ["will 2", "did"])
        #expect(manager.container == nil)
        let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(ofType: NSSQLiteStoreType, at: url)
        #expect(metadata[NSPersistentStoreModelVersionChecksumKey] as? String == v2.versionChecksum)
        let context = Fixtures.context(target)
        try context.performAndWait {
            let books = try context.fetch(NSFetchRequest<NSManagedObject>(entityName: "Book"))
            #expect(books.allSatisfy { $0.value(forKey: "pages") as? Int64 == 7 })
        }
    }

    @Test func expressionDescriptionsAndConstants() {
        let description = NSExpressionDescription()
        description.name = "total"
        description.resultType = .integer64
        #expect(description.expressionResultType == .integer64AttributeType)
        #expect((description.copy() as? NSExpressionDescription)?.expressionResultType == .integer64AttributeType)
        let derived = NSDerivedAttributeDescription()
        derived.name = "count"
        derived.attributeType = .integer32AttributeType
        #expect((derived.copy() as? NSDerivedAttributeDescription)?.attributeType == .integer32AttributeType)
        #expect(NSMigrationSourceObjectKey == "source")
        #expect(NSMigrationManagerKey == "manager")
        #expect(NSCoreDataVersionNumber_iPhoneOS_9_0 == 640.0)
        #expect(NSCoreDataVersionNumber >= NSCoreDataVersionNumber_iPhoneOS_9_3)
    }
}
