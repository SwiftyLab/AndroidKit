@testable import CoreData
import Foundation
import Testing

@Suite struct StoreRecoveryFrameworkEdgeTests {
    @Test func historyReloadDropsUnknownEntitiesAndLeavesUnresolvableReferencesEmpty() throws {
        let coordinator = try Fixtures.coordinator()
        let store = try #require(coordinator.persistentStores.first)
        let ref = _CDStoreFile.EntityRef(entity: "Author", pk: 2, store: "removed")
        let tombstone: [String: _CDStoreFile.StoredValue] = [
            "title": .string("Draft"), "pages": .integer(17), "author": .refs([ref]),
            "archiveID": .objectID("x-coredata://removed/Book/p4"), "id": .uuid("legacy"),
        ]
        let change = _CDHistoryChangeRecord(changeID: 1, type: 72, entity: "Book", pk: 4,
                                             updated: ["title", "retired"], tombstone: tombstone)
        let removed = _CDHistoryChangeRecord(changeID: 2, type: 0, entity: "Retired", pk: 1)
        let original = _CDHistoryRecord(number: 7, timestamp: 12, author: "Importer", contextName: "Drafts",
                                        bundleID: "local.archive", processID: "8", changes: [change, removed])
        let bytes = try JSONEncoder().encode(original)
        let record = try JSONDecoder().decode(_CDHistoryRecord.self, from: bytes)
        let transaction = NSPersistentHistoryTransaction(record: record, store: store, coordinator: coordinator)
        let changes = try #require(transaction.changes)
        try #require(changes.count == 1)
        let restored = changes[0]
        #expect(restored.changeType == .update && restored.transaction === transaction)
        #expect(restored.updatedProperties?.map(\.name) == ["title"])
        let values = try #require(restored.tombstone)
        #expect(values["title"] as? String == "Draft")
        #expect(values["pages"] as? Int16 == 17)
        #expect((values["author"] as? [NSManagedObjectID])?.isEmpty == true)
        #expect(values["archiveID"] is NSNull && values["id"] is NSNull)
    }

    @Test func duplicateConstraintComponentsStillReportOneConflictPerUniqueKey() throws {
        let model = Fixtures.model()
        let entity = try #require(model.entitiesByName["Book"])
        let isbn = try #require(entity.attributesByName["isbn"])
        entity.uniquenessConstraints = [["isbn", isbn]]
        let context = Fixtures.context(try Fixtures.coordinator(model))
        try context.performAndWait {
            let first = Book(context: context)
            first.setValue("copy-17", forKey: "isbn")
            first.title = "Original"
            try context.save()
            let second = Book(context: context)
            second.setValue("copy-17", forKey: "isbn")
            second.title = "Duplicate"
            do {
                try context.save()
                Issue.record("Duplicate constraint was ignored")
            } catch {
                let error = error as NSError
                let conflicts = try #require(error.userInfo[NSPersistentStoreSaveConflictsErrorKey] as? [NSConstraintConflict])
                let conflict = try #require(conflicts.first)
                #expect(conflict.constraintValues.count == 1)
                #expect(conflict.constraintValues["isbn"] as? String == "copy-17")
                #expect(conflict.databaseSnapshot?["title"] as? String == "Original")
                #expect(conflict.conflictingSnapshots.first?["title"] as? String == "Duplicate")
            }
            context.rollback()
            let surviving = try context.fetch(NSFetchRequest<Book>(entityName: "Book"))
            #expect(surviving.count == 1 && surviving.first === first)
            let blank = Book(context: context)
            let incomplete = NSConstraintConflict(constraint: ["isbn"], database: first, databaseSnapshot: nil,
                                                  conflicting: [blank], conflictingSnapshots: ["invalid"])
            #expect(incomplete.constraintValues["isbn"] is NSNull)
            #expect(incomplete.conflictingSnapshots.isEmpty)
        }
    }

    @Test func relationshipLimitsApplyToBothInsertAndUpdateAndRevertingRestoresMembership() throws {
        let model = Fixtures.model()
        let books = try #require(model.entitiesByName["Author"]?.relationshipsByName["books"])
        books.isOptional = false
        books.minCount = 2
        books.maxCount = 3
        books.isOrdered = true
        let context = Fixtures.context(try Fixtures.coordinator(model))
        try context.performAndWait {
            let author = Author(context: context)
            author.name = "Cedar"
            let titles = ["First", "Second", "Third", "Fourth"].map { name in
                let book = Book(context: context)
                book.title = name
                return book
            }
            func setCount(_ count: Int) {
                author.setValue(NSOrderedSet(array: Array(titles.prefix(count))), forKey: "books")
            }
            #expect(throws: (any Error).self) { try author.validateForInsert() }
            setCount(1)
            #expect(throws: (any Error).self) { try author.validateForInsert() }
            setCount(2)
            try author.validateForInsert()
            try context.save()
            setCount(4)
            #expect(throws: (any Error).self) { try author.validateForUpdate() }
            let changed = try #require(author.changedValues()["books"] as? NSOrderedSet)
            #expect(changed.count == 4)
            setCount(2)
            #expect(author.changedValues()["books"] == nil)
            titles[0].title = nil
            #expect(titles[0].changedValues()["title"] is NSNull)
            titles[0].author = nil
            #expect(titles[0].changedValues()["author"] is NSNull)
            titles[0].author = author
            #expect(titles[0].changedValues()["author"] == nil)
            context.rollback()
            #expect(titles[0].title == "First" && titles[0].author === author)
        }
    }

    @Test func attributeImportsPreserveUnconvertibleValuesBeforeTheUserCorrectsThem() throws {
        let model = Fixtures.model()
        let book = try #require(model.entitiesByName["Book"])
        book.properties.append(Fixtures.attribute("counter", .integer32AttributeType))
        book.properties.append(Fixtures.attribute("rank", .integer64AttributeType))
        book.properties.append(Fixtures.attribute("angle", .floatAttributeType))
        book.properties.append(Fixtures.attribute("link", .URIAttributeType))
        let context = Fixtures.context(try Fixtures.coordinator(model))
        try context.performAndWait {
            let item = Book(context: context)
            for key in ["pages", "counter", "rank", "price", "rating", "angle", "inPrint", "id"] {
                item.setValue("pending", forKey: key)
                #expect(item.value(forKey: key) as? String == "pending")
                item.setValue(nil, forKey: key)
            }
            item.setValue("http://[", forKey: "link")
            #expect(item.value(forKey: "link") as? String == "http://[")
            item.setValue(70_000, forKey: "pages")
            #expect(item.value(forKey: "pages") as? Int == 70_000)
            item.setValue(19.75, forKey: "pages")
            item.setValue("local://books/19", forKey: "link")
            try context.save()
            context.reset()
            let loaded = try #require(try context.fetch(NSFetchRequest<Book>(entityName: "Book")).first)
            #expect(loaded.pages == 19)
            #expect((loaded.value(forKey: "link") as? URL)?.path == "/19")
        }
    }

    @Test func missingBatchUpdatesLeaveValuesUntouchedAndResetMetadataPreservesStoreIdentity() throws {
        let coordinator = try Fixtures.coordinator()
        let store = try #require(coordinator.persistentStores.first)
        let identifier = try #require(store.identifier)
        coordinator.setMetadata(["revision": 7], for: store)
        #expect(coordinator.metadata(for: store)["revision"] as? Int == 7)
        coordinator.setMetadata(nil, for: store)
        #expect(coordinator.metadata(for: store)["revision"] == nil)
        store.metadata = nil
        #expect(store.identifier == identifier && store.metadata[NSStoreTypeKey] as? String == NSInMemoryStoreType)
        let context = Fixtures.context(coordinator)
        try context.performAndWait {
            Book(context: context).title = "Index"
            try context.save()
            let request = NSBatchUpdateRequest(entityName: "Book")
            request.resultType = .updatedObjectsCountResultType
            let response = try #require(try context.execute(request) as? NSBatchUpdateResult)
            #expect(response.result as? Int == 1)
            context.reset()
            let titles = try context.fetch(NSFetchRequest<Book>(entityName: "Book")).map(\.title)
            #expect(titles == ["Index"])
        }
    }
}

extension StoreRecoveryFrameworkEdgeTests {
    @Test func sourceModelWithMissingLabelsCanStillDiscoverAndResolveItsNamedFields() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".bundle")
        defer { try? FileManager.default.removeItem(at: dir) }
        let schema = dir.appendingPathComponent("Tickets.xcdatamodel")
        try FileManager.default.createDirectory(at: schema, withIntermediateDirectories: true)
        let info = ["CFBundleIdentifier": "local.tickets", "CFBundleDevelopmentRegion": "en"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: dir.appendingPathComponent("Info.plist"))
        let xml = """
        <model><entity name="Ticket">
          <attribute attributeType="String" optional="YES"/>
          <attribute name="code" attributeType="String"/>
          <fetchIndex><fetchIndexElement property="code"/><fetchIndexElement property="unknown"/></fetchIndex>
        </entity></model>
        """
        try Data(xml.utf8).write(to: schema.appendingPathComponent("contents"))
        let bundle = try #require(Bundle(path: dir.path))
        let model = try #require(NSManagedObjectModel.mergedModel(from: [bundle]))
        let ticket = try #require(model.entitiesByName["Ticket"])
        #expect(ticket.properties.map(\.name) == ["", "code"])
        let index = try #require(ticket.indexes.first)
        #expect(index.name.isEmpty && index.elements.count == 1)
        let reference = NSManagedObjectModelReference(entityVersionHashes: ["Ticket": NSNull()], in: bundle,
                                                       versionChecksum: model.versionChecksum)
        #expect(reference.resolvedModel.entityVersionHashesByName == model.entityVersionHashesByName)
        let missing = NSManagedObjectModelReference(name: "Missing", in: nil, versionChecksum: "missing")
        #expect(missing.resolvedModel.entities.isEmpty)
        let empty = try #require(NSManagedObjectModel(byMerging: nil))
        #expect(empty.versionChecksum == missing.resolvedModel.versionChecksum)
    }

    @Test func unnamedRelationshipsAndSubentitiesCanBeConfiguredBeforeRegisteringTheChild() throws {
        let model = NSManagedObjectModel()
        let parent = NSEntityDescription()
        parent.name = "Root"
        parent.properties = [Fixtures.attribute("key", .stringAttributeType)]
        model.entities = [parent]
        let child = NSEntityDescription()
        let related = NSRelationshipDescription()
        related.name = "owner"
        child.properties = [related]
        parent.subentities = [child]
        #expect(child.managedObjectModel === model)
        #expect(child.properties.map(\.name) == ["key", "owner"])
        let before = child.versionHash
        let insertion = NSBatchInsertRequest(entity: child, objects: [])
        let update = NSBatchUpdateRequest(entity: child)
        #expect(insertion.entityName == "" && update.entityName == "")
        child.name = "Issue"
        related.destinationEntity = parent
        #expect(child.versionHash != before)
        #expect(parent.subentitiesByName["Issue"] === child)
        let legacy = NSManagedObjectID(entity: child, key: .permanent(8), store: nil)
        #expect(legacy.uriRepresentation().absoluteString == "x-coredata:///Issue/p8")
        model.entities = [parent, child]
        let coordinator = try Fixtures.coordinator(model)
        let found = try #require(coordinator.managedObjectID(for: "x-coredata:/Issue/p8"))
        #expect(found.entity === child && found.persistentStore === coordinator.persistentStores.first)
    }

    @Test func unnamedMappingOnlyReturnsAssociatedSourceAndDestinationObjects() throws {
        let source = Fixtures.model()
        let target = Fixtures.model()
        let migration = NSMigrationManager(sourceModel: source, destinationModel: target)
        #expect(migration.destinationContext.persistentStoreCoordinator == nil)
        let a = try #require(source.entitiesByName["Book"])
        let b = try #require(target.entitiesByName["Book"])
        let first = NSManagedObject(entity: a, insertInto: nil)
        let other = NSManagedObject(entity: a, insertInto: nil)
        let copy = NSManagedObject(entity: b, insertInto: nil)
        let unrelated = NSManagedObject(entity: b, insertInto: nil)
        let mapping = NSEntityMapping()
        migration.associate(sourceInstance: first, withDestinationInstance: copy, for: mapping)
        let matches = migration.destinationInstances(forEntityMappingName: "", sourceInstances: [other, first])
        #expect(matches.count == 1 && matches.first === copy)
        let origins = migration.sourceInstances(forEntityMappingName: "", destinationInstances: [copy, unrelated])
        #expect(origins.count == 1 && origins.first === first)
        #expect(migration.destinationInstances(forEntityMappingName: "other", sourceInstances: nil).isEmpty)
        migration.reset()
        #expect(migration.destinationInstances(forEntityMappingName: "", sourceInstances: nil).isEmpty)
    }

    @Test func fetchWithoutAnEntityFailsButMissingSectionValuesStayVisible() throws {
        let context = Fixtures.context(try Fixtures.coordinator())
        try context.performAndWait {
            let bad = NSFetchRequest<NSFetchRequestResult>()
            #expect(throws: (any Error).self) { try context.fetch(bad) }
            let entry = Book(context: context)
            entry.title = "Unassigned"
            try context.save()
            let request = NSFetchRequest<Book>(entityName: "Book")
            request.sortDescriptors = [NSSortDescriptor(key: "isbn", ascending: true)]
            let list = NSFetchedResultsController(fetchRequest: request, managedObjectContext: context,
                                                  sectionNameKeyPath: "isbn", cacheName: nil)
            try list.performFetch()
            #expect(list.sections?.first?.name == "")
            #expect(list.fetchedObjects?.first === entry)
            context.mergeChanges(fromContextDidSave: Notification(name: .NSManagedObjectContextDidSave, object: nil))
            #expect(!context.hasChanges && entry.title == "Unassigned")
        }
    }
}
