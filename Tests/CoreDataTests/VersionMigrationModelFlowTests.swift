@testable import CoreData
import Foundation
import Testing

@Suite struct VersionMigrationModelFlowTests {
    @Test func modelReferenceChecksEveryEntityHashInItsBundle() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".bundle")
        defer { try? FileManager.default.removeItem(at: folder) }
        let schema = folder.appendingPathComponent("Catalog.xcdatamodel")
        try FileManager.default.createDirectory(at: schema, withIntermediateDirectories: true)
        let info = ["CFBundleIdentifier": "com.example.catalog", "CFBundleDevelopmentRegion": "en"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: folder.appendingPathComponent("Info.plist"))
        let xml = """
        <model>
          <entity name="Issue"><attribute name="title" attributeType="String"/></entity>
          <entity name="Publisher"><attribute name="name" attributeType="String"/></entity>
        </model>
        """
        try Data(xml.utf8).write(to: schema.appendingPathComponent("contents"))
        let bundle = try #require(Bundle(path: folder.path))
        let model = try #require(NSManagedObjectModel(contentsOf: schema))
        let hashes = model.entityVersionHashesByName
        let reference = NSManagedObjectModelReference(entityVersionHashes: hashes, in: bundle, versionChecksum: model.versionChecksum)
        #expect(reference.resolvedModel.entityVersionHashesByName == hashes)
        #expect(reference.resolvedModel.entities.count == 2)
        var incompatible = hashes
        incompatible["Issue"] = Data([0])
        let mismatch = NSManagedObjectModelReference(entityVersionHashes: incompatible, in: bundle, versionChecksum: model.versionChecksum)
        #expect(mismatch.resolvedModel.entities.isEmpty)
    }

    @Test func duplicateModelDeclarationsKeepTheFirstEntityAndItsVersion() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".xcdatamodel")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let xml = """
        <model>
          <entity name="Entry"><attribute name="first" attributeType="String"/></entity>
          <entity name="Entry"><attribute name="second" attributeType="String"/></entity>
          <configuration name="Reading"><memberEntity name="Entry"/></configuration>
        </model>
        """
        try Data(xml.utf8).write(to: folder.appendingPathComponent("contents"))
        let model = try #require(NSManagedObjectModel(contentsOf: folder))
        let entry = try #require(model.entitiesByName["Entry"])
        #expect(entry.attributesByName["first"] != nil)
        #expect(model.entities(forConfigurationName: "Reading")?.first === entry)
        #expect(model.entityVersionHashesByName["Entry"] == entry.versionHash)
    }

    @Test func inheritedPropertyLookupsRespectTheChildsOverrides() {
        let parent = NSEntityDescription()
        parent.name = "Publication"
        let baseLink = NSRelationshipDescription()
        baseLink.name = "owner"
        parent.properties = [Fixtures.attribute("price", .doubleAttributeType), baseLink]
        let issue = NSEntityDescription()
        issue.name = "Issue"
        let price = Fixtures.attribute("price", .decimalAttributeType)
        let owner = NSRelationshipDescription()
        owner.name = "owner"
        owner.destinationEntity = parent
        issue.properties = [price, owner]
        parent.subentities = [issue, issue]
        #expect(parent.subentitiesByName["Issue"] === issue)
        #expect(issue.propertiesByName["price"] === price)
        #expect(issue.attributesByName["price"] === price)
        #expect(issue.relationshipsByName["owner"] === owner)
        #expect(parent.relationshipsByName["owner"] === baseLink)
    }

    @Test func numericInputConvertsToTheDestinationAttributeTypeBeforeSaving() throws {
        let model = Fixtures.model()
        let book = try #require(model.entitiesByName["Book"])
        book.properties.append(Fixtures.attribute("serial", .integer64AttributeType))
        book.properties.append(Fixtures.attribute("mass", .floatAttributeType))
        let context = Fixtures.context(try Fixtures.coordinator(model))
        try context.performAndWait {
            let item = Book(context: context)
            item.setValue(100.75, forKey: "serial")
            item.setValue(2.5, forKey: "mass")
            item.setValue(12.25, forKey: "price")
            try context.save()
            let id = item.objectID
            context.reset()
            let saved = try context.existingObject(with: id)
            #expect(saved.value(forKey: "serial") as? Int64 == 100)
            #expect(saved.value(forKey: "mass") as? Float == 2.5)
            #expect(saved.value(forKey: "price") as? Decimal == Decimal(12.25))
        }
    }

    @Test func renamedRelationshipPreservesEverySourceAndDestinationAssociation() throws {
        let source = Fixtures.temporaryStoreURL()
        let folder = source.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: folder) }
        let destination = folder.appendingPathComponent("New.sqlite")
        let old = Fixtures.model()
        let context = Fixtures.context(try Fixtures.coordinator(old, url: source))
        try context.performAndWait {
            let writer = Author(context: context)
            writer.name = "Morgan"
            for title in ["Blue", "Gold"] {
                let book = Book(context: context)
                book.title = title
                book.author = writer
            }
            try context.save()
        }
        let new = Fixtures.model()
        let link = try #require(new.entitiesByName["Book"]?.relationshipsByName["author"])
        link.renamingIdentifier = link.name
        link.name = "writer"
        let map = try NSMappingModel.inferredMappingModel(forSourceModel: old, destinationModel: new)
        let migration = NSMigrationManager(sourceModel: old, destinationModel: new)
        try migration.migrateStore(from: source, type: .sqlite, mapping: map, to: destination, type: .sqlite)
        let mapping = try #require(map.entityMappings.first { $0.sourceEntityName == "Book" })
        let name = try #require(mapping.name)
        let originals = migration.sourceInstances(forEntityMappingName: name, destinationInstances: nil)
        #expect(originals.compactMap { $0.value(forKey: "title") as? String }.sorted() == ["Blue", "Gold"])
        let migrated = migration.destinationInstances(forEntityMappingName: name, sourceInstances: originals)
        #expect(migrated.count == 2)
        for copy in migrated {
            let writer = try #require(copy.value(forKey: "writer") as? Author)
            #expect(writer.name == "Morgan" && writer.books?.count == 2)
        }
        migration.reset()
        #expect(migration.sourceInstances(forEntityMappingName: name, destinationInstances: nil).isEmpty)
    }

    @Test func historyPredicatesDropUnrelatedChangesAndEntireEmptyTransactions() throws {
        let url = Fixtures.temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let model = Fixtures.model()
        model.versionIdentifiers = ["v2", "v1"]
        model.setEntities(model.entities, forConfigurationName: "Library")
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        let store = try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: "Library", at: url,
                                                        options: [NSPersistentHistoryTrackingKey: true as NSNumber])
        let context = Fixtures.context(coordinator)
        try context.performAndWait {
            let author = Author(context: context)
            author.name = "Avery"
            let book = Book(context: context)
            book.title = "Tour"
            try context.save()
            author.name = "Jordan"
            try context.save()
            let filter = try #require(NSPersistentHistoryChange.fetchRequest)
            filter.predicate = NSPredicate(format: "changedEntity == %@", "Book")
            let request = NSPersistentHistoryChangeRequest.fetchHistory(after: nil as NSPersistentHistoryToken?)
            request.fetchRequest = filter
            let result = try #require(try context.execute(request) as? NSPersistentHistoryResult)
            let history = try #require(result.result as? [NSPersistentHistoryTransaction])
            #expect(history.count == 1)
            #expect(history.first?.changes?.map(\.changedObjectID) == [book.objectID])
            #expect(store.metadata?[NSStoreModelVersionIdentifiersKey] as? [String] == ["v1", "v2"])
        }
        try coordinator.destroyPersistentStore(at: url, ofType: NSSQLiteStoreType)
        #expect(!FileManager.default.fileExists(atPath: url.path) && coordinator.persistentStores.isEmpty)
    }
}

extension VersionMigrationModelFlowTests {
    @Test func separateConfigurationsResolveStoredReferencesToTheAuthorsStore() throws {
        let url = Fixtures.temporaryStoreURL()
        let folder = url.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: folder) }
        let model = Fixtures.model()
        let author = try #require(model.entitiesByName["Author"])
        let book = try #require(model.entitiesByName["Book"])
        book.properties.append(Fixtures.attribute("sourceID", .objectIDAttributeType))
        model.setEntities([author], forConfigurationName: "People")
        model.setEntities([book], forConfigurationName: "Catalog")
        func openStores() throws -> NSPersistentStoreCoordinator {
            let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
            try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: "People", at: url)
            try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: "Catalog",
                                                at: folder.appendingPathComponent("Catalog.sqlite"))
            return coordinator
        }
        let writer = Fixtures.context(try openStores())
        try writer.performAndWait {
            let person = Author(context: writer)
            person.name = "Summer"
            try writer.save()
            let entry = Book(context: writer)
            entry.title = "June"
            entry.author = person
            entry.setValue(person.objectID, forKey: "sourceID")
            try writer.save()
            #expect(person.objectID.persistentStore !== entry.objectID.persistentStore)
        }
        let reader = Fixtures.context(try openStores())
        try reader.performAndWait {
            let entry = try #require(try reader.fetch(NSFetchRequest<Book>(entityName: "Book")).first)
            let identifier = try #require(entry.value(forKey: "sourceID") as? NSManagedObjectID)
            #expect(entry.author?.name == "Summer")
            #expect(identifier == entry.author?.objectID)
            #expect(identifier.persistentStore?.configurationName == "People")
        }
    }

    @Test func duplicateISBNBecomesAnUpdateInPersistentHistory() throws {
        let model = Fixtures.model(uniqueISBN: true)
        let url = Fixtures.temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: url,
                                            options: [NSPersistentHistoryTrackingKey: true as NSNumber])
        let context = Fixtures.context(coordinator)
        try context.performAndWait {
            context.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
            let existing = Book(context: context)
            existing.title = "Draft"
            existing.setValue("test-volume", forKey: "isbn")
            try context.save()
            let id = existing.objectID
            let checkpoint = try #require(coordinator.currentPersistentHistoryToken(fromStores: nil))
            context.reset()
            let replacement = Book(context: context)
            replacement.title = "Final"
            replacement.setValue("test-volume", forKey: "isbn")
            try context.save()
            let request = NSPersistentHistoryChangeRequest.fetchHistory(after: checkpoint)
            request.resultType = .changesOnly
            let result = try #require(try context.execute(request) as? NSPersistentHistoryResult)
            let changes = try #require(result.result as? [NSPersistentHistoryChange])
            #expect(changes.count == 1)
            #expect(changes.first?.changeType == .update && changes.first?.changedObjectID == id)
            context.reset()
            let rows = try context.fetch(NSFetchRequest<Book>(entityName: "Book"))
            #expect(rows.count == 1 && rows.first?.title == "Final")
        }
    }
}
