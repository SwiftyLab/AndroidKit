@testable import CoreData
import Foundation
import Testing

@Suite struct InferredMigrationTests {
    @Test func inferredMappingAndHandlerFreeStageBothPreserveTheBookAndStampTheNewModel() throws {
        let original = Fixtures.model()
        let updated = Fixtures.model()
        let entity = try #require(updated.entitiesByName["Book"])
        entity.properties.append(Fixtures.attribute("revision", .stringAttributeType))
        let source = Fixtures.temporaryStoreURL()
        let copy = Fixtures.temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: source.deletingLastPathComponent())
            try? FileManager.default.removeItem(at: copy.deletingLastPathComponent())
        }
        let writer = Fixtures.context(try Fixtures.coordinator(original, url: source))
        try writer.performAndWait {
            let book = Book(context: writer)
            book.title = "Atlas"
            book.pages = 78
            try writer.save()
        }

        let migration = NSMigrationManager(sourceModel: original, destinationModel: updated)
        try migration.migrateStore(from: source, sourceType: NSSQLiteStoreType, with: nil,
                                   toDestinationURL: copy, destinationType: NSSQLiteStoreType)
        let stage = NSCustomMigrationStage(
            migratingFrom: NSManagedObjectModelReference(model: original, versionChecksum: "old-alias"),
            to: NSManagedObjectModelReference(model: updated, versionChecksum: updated.versionChecksum))
        let staged = NSStagedMigrationManager([stage])
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: updated)
        try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: source,
                                           options: [NSPersistentStoreStagedMigrationManagerOptionKey: staged])
        #expect(staged.container == nil)
        let duplicate = try Fixtures.coordinator(updated, url: copy)
        for reader in [coordinator, duplicate] {
            let store = try #require(reader.persistentStores.first)
            let checksum = reader.metadata(for: store)[NSPersistentStoreModelVersionChecksumKey] as? String
            #expect(checksum == updated.versionChecksum)
            let context = Fixtures.context(reader)
            try context.performAndWait {
                let books = try context.fetch(NSFetchRequest<Book>(entityName: "Book"))
                try #require(books.count == 1)
                #expect(books[0].title == "Atlas")
                #expect(books[0].pages == 78)
                #expect(books[0].value(forKey: "revision") == nil)
            }
        }
    }

    @Test func unmatchedConfigurationKeepsAnInsertedDraftAndNormalizesItsInverse() throws {
        let model = Fixtures.model()
        let authorEntity = try #require(model.entitiesByName["Author"])
        model.setEntities([authorEntity], forConfigurationName: "Byline")
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        let store = try coordinator.addPersistentStore(ofType: NSInMemoryStoreType, configurationName: "Byline", at: nil)
        let context = Fixtures.context(coordinator)
        try context.performAndWait {
            let book = Book(context: context)
            book.title = "A draft"
            context.refresh(book, mergeChanges: true)
            #expect(book.title == "A draft")
            let author = Author(context: context)
            author.name = "Parker"
            book.author = author
            #expect(author.books?.count == 1)
            author.setValue(27, forKey: "books")
            #expect(book.author == nil)
            #expect(author.books?.count == 0)
            try context.save()
            #expect(book.objectID.persistentStore === store)
            #expect(!book.objectID.isTemporaryID)
        }
    }
}

extension InferredMigrationTests {
    private final class BlankStore: NSPersistentStore, @unchecked Sendable {
        private var header: [String: Any]?
        override var metadata: [String: Any]! {
            get { header }
            set { header = newValue }
        }
    }

    @Test func firstSaveInitializesTheMetadataOfACustomStore() throws {
        let url = Fixtures.temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let model = Fixtures.model()
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        let store = BlankStore(persistentStoreCoordinator: coordinator, configurationName: nil, at: url)
        #expect(coordinator.metadata(for: store).isEmpty)
        try store._save(model: model)
        let persisted = try NSPersistentStore.metadataForPersistentStore(with: url)
        #expect(persisted[NSPersistentStoreModelVersionChecksumKey] as? String == model.versionChecksum)
        #expect(coordinator.metadata(for: store)[NSStoreModelVersionHashesKey] as? [String: Data] == model.entityVersionHashesByName)
    }
}

extension InferredMigrationTests {
    private final class UpdatingSchema: NSManagedObjectModel, @unchecked Sendable {
        var invalidated = false
        var enumerated = false

        override var entityVersionHashesByName: [String: Data] {
            defer { enumerated = true }
            if invalidated && enumerated { return [:] }
            return ["Book": Data()]
        }
    }

    @Test func invalidatedVersionHashDuringChecksumUsesTheEmptyHash() {
        let snapshot = UpdatingSchema()
        let changing = UpdatingSchema()
        changing.invalidated = true
        #expect(changing.versionChecksum == snapshot.versionChecksum)
        #expect(changing.entityVersionHashesByName.isEmpty)
        #expect(snapshot.entityVersionHashesByName.count == 1)
    }
}
