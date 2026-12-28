@testable import CoreData
import Foundation
import Testing

@Suite struct ImportMetadataEdgeTests {
    @Test func copyingAStoreWithRemovedOptionsDoesNotRestoreMigrationFlags() throws {
        let original = NSPersistentStoreDescription()
        original.isReadOnly = true
        original.timeout = 10
        let duplicate = try #require(original.copy() as? NSPersistentStoreDescription)
        for key in [NSReadOnlyPersistentStoreOption, NSPersistentStoreTimeoutOption,
                    NSMigratePersistentStoresAutomaticallyOption, NSInferMappingModelAutomaticallyOption] {
            duplicate.setOption(nil, forKey: key)
        }
        #expect(!duplicate.isReadOnly && duplicate.timeout == 240)
        #expect(!duplicate.shouldMigrateStoreAutomatically && !duplicate.shouldInferMappingModelAutomatically)
        #expect(original.isReadOnly && original.timeout == 10)
        #expect(original.shouldMigrateStoreAutomatically && original.shouldInferMappingModelAutomatically)
        let coordinator = try Fixtures.coordinator()
        let memory = try #require(coordinator.persistentStores.first)
        #expect(memory.url == nil)
        #expect(coordinator.url(for: memory).path == "/dev/null")
        #expect(throws: (any Error).self) {
            try coordinator.addPersistentStore(ofType: "UnregisteredStore", configurationName: nil, at: nil)
        }
        #expect(coordinator.persistentStores.count == 1)
    }

    @Test func replacingFileMetadataDoesNotDiscardSavedRows() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try Fixtures.coordinator(url: url)
        let store = try #require(writer.persistentStores.first)
        let snapshot = writer.metadata(for: store)
        let context = Fixtures.context(writer)
        try context.performAndWait {
            Book(context: context).title = "Field Guide"
            try context.save()
        }
        try writer.remove(store)
        try NSPersistentStore.setMetadata(nil, forPersistentStoreAt: url)
        let cleared = try NSPersistentStore.metadataForPersistentStore(with: url)
        #expect(cleared.isEmpty)
        try NSPersistentStore.setMetadata(snapshot, forPersistentStoreAt: url)
        let restored = try Fixtures.coordinator(url: url)
        let reader = Fixtures.context(restored)
        try reader.performAndWait {
            let books = try reader.fetch(NSFetchRequest<Book>(entityName: "Book"))
            #expect(books.map { $0.title } == ["Field Guide"])
            let id = try #require(books.first?.objectID)
            #expect(restored.managedObjectID(forURIRepresentation: id.uriRepresentation()) == id)
        }
    }

    @Test func unnamedImportRowsCanBeValidatedFetchedByIDAndDeletedBeforeMigration() throws {
        let legacy = NSManagedObjectModel()
        let anonymous = NSEntityDescription()
        anonymous.properties = [Fixtures.attribute("label", .stringAttributeType, optional: false)]
        legacy.entities = [anonymous]
        let coordinator = try Fixtures.coordinator(legacy)
        let context = Fixtures.context(coordinator)
        try context.performAndWait {
            let entry = NSManagedObject(entity: anonymous, insertInto: context)
            #expect(entry.objectID.isTemporaryID)
            #expect(throws: (any Error).self) { try entry.validateForInsert() }
            entry.setValue("incoming", forKey: "label")
            try context.save()
            let assigned = entry.objectID
            #expect(!assigned.isTemporaryID)
            let detached = NSManagedObjectID(entity: anonymous, key: assigned._key, store: nil)
            #expect(coordinator._row(for: detached)?["label"] as? String == "incoming")
            #expect(coordinator._rows(for: [anonymous], stores: nil).count == 1)
            context.delete(entry)
            try context.save()
            #expect(coordinator._row(for: detached) == nil)
        }
        let mapping = try NSMappingModel.inferredMappingModel(forSourceModel: legacy, destinationModel: NSManagedObjectModel())
        let drop = try #require(mapping.entityMappings.first)
        #expect(drop.mappingType == .removeEntityMappingType && drop.sourceEntityName == nil)
        #expect(drop.name == "Remove")
    }

    @Test func constraintSnapshotsDistinguishNullValuesFromMissingSnapshotData() throws {
        let model = Fixtures.model()
        let entity = try #require(model.entitiesByName["Book"])
        let draft = NSManagedObject(entity: entity, insertInto: nil)
        draft.setValue("Notes", forKey: "title")
        let conflict = NSConstraintConflict(constraint: ["title", "retired"], database: nil,
            databaseSnapshot: [1: "old", "title": "Archive"], conflicting: [draft],
            conflictingSnapshots: [NSNull(), ["title": "Notes"]])
        #expect(conflict.constraintValues["title"] as? String == "Notes")
        #expect(conflict.constraintValues["retired"] is NSNull)
        #expect(conflict.databaseSnapshot?.count == 1)
        #expect(conflict.conflictingSnapshots.count == 1)
        #expect(conflict.conflictingSnapshots.first?["title"] as? String == "Notes")
    }

    @Test func staleRenamingIdentifierStillMatchesCurrentEntityNames() throws {
        let before = Fixtures.model()
        let after = Fixtures.model()
        let book = try #require(after.entitiesByName["Book"])
        book.renamingIdentifier = "RetiredVolume"
        let mapping = try NSMappingModel.inferredMappingModel(forSourceModel: before, destinationModel: after)
        let matched = try #require(mapping.entityMappings.first { $0.destinationEntityName == "Book" })
        #expect(matched.sourceEntityName == "Book")
        #expect(matched.attributeMappings?.contains { $0.name == "title" } == true)
    }
}
