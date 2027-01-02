@testable import CoreData
import Foundation
import Testing

@Suite struct RelationshipMigrationTests {
    @Test func defaultMappingsCarryToOneAndToManyRelationshipsIntoTheNewStore() throws {
        let source = Fixtures.temporaryStoreURL()
        let folder = source.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: folder) }
        let destination = folder.appendingPathComponent("Copy.sqlite")
        let model = Fixtures.model()
        let context = Fixtures.context(try Fixtures.coordinator(model, url: source))
        try context.performAndWait {
            let author = Author(context: context)
            author.name = "Ellis"
            let book = Book(context: context)
            book.title = "Rivers"
            book.author = author
            try context.save()
            let mixed = NSSet(array: [book, "not a book"])
            let ordered = NSOrderedSet(array: ["ignored", author, book])
            #expect(_CDRelated.objects(mixed) == [book])
            #expect(_CDRelated.objects(ordered) == [author, book])
        }
        let target = Fixtures.model()
        let migration = NSMigrationManager(sourceModel: model, destinationModel: target)
        let map = try NSMappingModel.inferredMappingModel(forSourceModel: model, destinationModel: target)
        for mapping in map.entityMappings {
            mapping.attributeMappings = nil
            mapping.relationshipMappings = nil
        }
        try migration.migrateStore(from: source, type: .sqlite, mapping: map, to: destination, type: .sqlite)
        let restored = Fixtures.context(try Fixtures.coordinator(target, url: destination))
        try restored.performAndWait {
            let books = try restored.fetch(NSFetchRequest<Book>(entityName: "Book"))
            let writer = try #require(books.first?.author)
            #expect(books.map(\.title) == ["Rivers"])
            #expect(writer.name == "Ellis")
            #expect(writer.mutableSetValue(forKey: "books").count == 1)
        }
    }

    @Test func oldStoreFilesWithoutHistoryOpenAndInvalidMetadataIsIgnored() throws {
        let url = Fixtures.temporaryStoreURL()
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = _CDStoreFile(metadata: ["source": "local"], tables: ["Book": [1: ["title": "Ink"]]], nextPK: ["Book": 2])
        try original.write(to: url)
        let loaded = try _CDStoreFile.read(url)
        #expect(loaded.metadata["source"] as? String == "local" && loaded.history == nil)
        var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        json["metadata"] = Data([0, 1, 2]).base64EncodedString()
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        let repaired = try _CDStoreFile.read(url)
        #expect(repaired.metadata.isEmpty && repaired.nextPK == ["Book": 2])
        json["format"] = "unknown"
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        #expect(throws: CocoaError.self) { try _CDStoreFile.read(url) }
    }

    @Test func ambiguousEntityMapsPreferTheFirstDefinition() {
        let map = NSMappingModel()
        let first = NSEntityMapping()
        let second = NSEntityMapping()
        map.entityMappings = [first, second]
        #expect(map.entityMappingsByName[""] === first)
        map.entityMappings = nil
        #expect(map.entityMappingsByName.isEmpty)
    }
}
