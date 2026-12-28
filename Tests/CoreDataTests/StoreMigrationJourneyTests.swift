import CoreData
import Foundation
import Testing

@Suite struct StoreMigrationJourneyTests {
    private typealias Coordinator = NSPersistentStoreCoordinator

    @Test func migrateCopyAndRemoveATemporaryStore() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: root) }
        let original = root.appendingPathComponent("original.sqlite")
        let target = root.appendingPathComponent("migrated.sqlite")
        let backup = root.appendingPathComponent("backup.sqlite")
        let coordinator = Coordinator(managedObjectModel: Fixtures.model())
        let store = try coordinator.addPersistentStore(type: .sqlite, at: original)
        #expect(coordinator.url(for: store) == original && coordinator.setURL(original, for: store))
        var metadata = coordinator.metadata(for: store)
        metadata["catalog"] = "reference"
        coordinator.setMetadata(metadata, for: store)
        let context = Fixtures.context(coordinator)
        try context.performAndWait {
            let book = Book(context: context)
            book.title = "Guide"
            try context.save()
            #expect(coordinator.managedObjectID(for: book.objectID.uriRepresentation().absoluteString) == book.objectID)
            let request = NSBatchUpdateRequest(entityName: "Book")
            request.propertiesToUpdate = ["pages": 5]
            #expect(try coordinator.execute(request, with: context) is NSBatchUpdateResult)
        }
        let copy = try coordinator.migratePersistentStore(store, to: target, type: .sqlite)
        try copy.loadMetadata()
        #expect(copy.identifier == store.identifier && copy.metadata["catalog"] as? String == "reference")
        #expect(!coordinator.setURL(original, for: store))
        try coordinator.finishDeferredLightweightMigrationTask()
        try coordinator.replacePersistentStore(at: backup, withPersistentStoreFrom: target, type: .sqlite)
        try coordinator.remove(copy)
        var properties = try NSPersistentStore.metadataForPersistentStore(with: backup)
        properties["catalog"] = "backup"
        try Coordinator.setMetadata(properties, type: .sqlite, at: backup)
        #expect(try Coordinator.metadataForPersistentStore(type: .sqlite, at: backup)["catalog"] as? String == "backup")
        try Coordinator.setMetadata(properties, forPersistentStoreOfType: nil, at: backup)
        #expect(try Coordinator.metadataForPersistentStore(ofType: nil, at: backup)["catalog"] as? String == "backup")
        #expect(throws: (any Error).self) { try Coordinator.cachedModelForPersistentStore(at: backup) }
        #expect(NSPersistentStore.migrationManagerClass() == NSObject.self)
        try coordinator.destroyPersistentStore(at: backup, type: .sqlite)
        try coordinator.destroyPersistentStore(at: target, ofType: NSSQLiteStoreType)
        #expect(!files.fileExists(atPath: backup.path) && !files.fileExists(atPath: target.path))
    }

    @Test func storeCoordinatorSerializesQueueUpdates() async throws {
        let coordinator = try Fixtures.coordinator()
        coordinator.lock()
        coordinator.unlock()
        try #require(coordinator.tryLock())
        coordinator.unlock()
        coordinator.performAndWait { coordinator.name = "initial" }
        let initial: String? = coordinator.performAndWait { coordinator.name }
        #expect(initial == "initial")
        let rename: (@escaping @Sendable () -> Void) -> Void = coordinator.perform
        await withCheckedContinuation { continuation in
            rename {
                coordinator.name = "updated"
                continuation.resume()
            }
        }
        let name: String? = await coordinator.perform { coordinator.name }
        #expect(name == "updated")
        let custom = NSPersistentStore.StoreType(rawValue: "example.store")
        Coordinator.registerStoreClass(NSPersistentStore.self, type: custom)
        defer { Coordinator.registerStoreClass(nil, forStoreType: custom.rawValue) }
        #expect(Coordinator.registeredStoreTypes[custom.rawValue] != nil)
    }
}
