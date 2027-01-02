@testable import CoreData
import Foundation
import Testing

@Suite struct StoreDetachmentContentBoundaryTests {
    @Test func removingAStoreFromItsRemoteChangeCallbackPreservesTheRegisteredSnapshot() throws {
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: Fixtures.model(uniqueISBN: true))
        let store = try coordinator.addPersistentStore(ofType: NSInMemoryStoreType, configurationName: nil, at: nil,
                                                       options: [NSPersistentStoreRemoteChangeNotificationPostOptionKey: true])
        let context = Fixtures.context(coordinator)
        try context.performAndWait {
            let first = Book(context: context)
            first.title = "First edition"
            first.setValue("volume-four", forKey: "isbn")
            try context.save()
            let savedID = first.objectID

            // A synchronous observer retires the in-memory store after the merge is recorded,
            // before the context refreshes its already registered object from that store.
            let center = NotificationCenter.default
            let observer = center.addObserver(forName: .NSPersistentStoreRemoteChange,
                                               object: coordinator, queue: nil) { _ in
                do { try coordinator.remove(store) }
                catch { Issue.record(error) }
            }
            defer { center.removeObserver(observer) }
            context.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
            let revision = Book(context: context)
            revision.title = "Revised edition"
            revision.setValue("volume-four", forKey: "isbn")
            try context.save()
            #expect(coordinator.persistentStores.isEmpty)
            #expect(revision.objectID == savedID)
            #expect(first.title == "First edition")
            #expect(revision.title == "Revised edition")
            #expect(!context.hasChanges)
        }
    }

    @Test func decodingRelationshipsDropsTemporaryAndUnresolvedTargetsButKeepsTheNextID() throws {
        let unnamed = NSEntityDescription()
        let book = try #require(Fixtures.model().entitiesByName["Book"])
        let orphan = NSManagedObjectID(entity: unnamed, key: .permanent(7), store: nil)
        let pending = NSManagedObjectID(entity: book, key: .temporary(UUID()), store: nil)
        let saved = NSManagedObjectID(entity: book, key: .permanent(11), store: nil)
        let file = _CDStoreFile(metadata: [:], tables: ["Author": [1: ["books": [orphan, pending, saved]]]],
                                nextPK: ["Author": 2, "Book": 12])
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try file.write(to: url)
        let restored = try _CDStoreFile.read(url)
        let value = try #require(restored.tables["Author"]?[1]?["books"] as? _CDPendingValue)
        var entities = [String]()
        let targets = value.stored.decoded(attribute: nil, id: { entity, key, _ in
            entities.append(entity)
            guard entity == "Book" else { return nil }
            return NSManagedObjectID(entity: book, key: .permanent(key), store: nil)
        }, uri: { _ in nil })
        #expect(entities == ["", "Book"])
        #expect(targets as? [NSManagedObjectID] == [saved])
        #expect(restored.nextPK["Book"] == 12)
    }
}
