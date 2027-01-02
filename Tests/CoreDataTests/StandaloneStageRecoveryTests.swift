@testable import CoreData
import Foundation
import Testing

@Suite struct StandaloneStageRecoveryTests {
    @Test func optionlessStageRetriesAfterAFailedEditAndRunsOnlyOnceAfterSuccess() throws {
        let original = Fixtures.model()
        let updated = Fixtures.model()
        let entity = try #require(updated.entitiesByName["Book"])
        entity.properties.append(Fixtures.attribute("revision", .stringAttributeType))
        let url = Fixtures.temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let writer = Fixtures.context(try Fixtures.coordinator(original, url: url))
        try writer.performAndWait {
            let book = Book(context: writer)
            book.title = "Forest walks"
            book.pages = 64
            try writer.save()
        }

        enum StageError: Error { case interrupted }
        let stage = NSCustomMigrationStage(
            migratingFrom: NSManagedObjectModelReference(model: original, versionChecksum: original.versionChecksum),
            to: NSManagedObjectModelReference(model: updated, versionChecksum: updated.versionChecksum))
        let manager = NSStagedMigrationManager([stage])
        var attempts = 0
        stage.didMigrateHandler = { active, _ in
            attempts += 1
            let context = try #require(active.container?.viewContext)
            let rows = try context.fetch(NSFetchRequest<Book>(entityName: "Book"))
            let book = try #require(rows.first)
            #expect(book.title == "Forest walks")
            #expect(book.value(forKey: "revision") == nil)
            book.setValue("Edition \(attempts)", forKey: "revision")
            if attempts == 1 { throw StageError.interrupted }
        }

        // Exercise a standalone migration without the coordinator's manager option.
        #expect(throws: StageError.interrupted) {
            try manager._migrate(storeAt: url, type: NSSQLiteStoreType, options: nil)
        }
        #expect(manager.container == nil)
        try manager._migrate(storeAt: url, type: NSSQLiteStoreType, options: nil)
        try manager._migrate(storeAt: url, type: NSSQLiteStoreType, options: nil)
        #expect(attempts == 2)
        #expect(manager.container == nil)
        let reader = Fixtures.context(try Fixtures.coordinator(updated, url: url))
        try reader.performAndWait {
            let rows = try reader.fetch(NSFetchRequest<Book>(entityName: "Book"))
            #expect(rows.map(\.title) == ["Forest walks"])
            #expect(rows.first?.value(forKey: "revision") as? String == "Edition 2")
        }
    }
}
