@testable import CoreData
import Foundation
import Testing

@Suite struct ModelLookupAndImportTests {
    private final class ImportedEntry: NSManagedObject {}

    @Test func lookupByBundleNameResolvesTheModelAndItsVersion() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".bundle")
        defer { try? FileManager.default.removeItem(at: directory) }
        let package = directory.appendingPathComponent("Shelves.xcdatamodeld")
        let version = package.appendingPathComponent("Shelves 2.xcdatamodel")
        try FileManager.default.createDirectory(at: version, withIntermediateDirectories: true)
        let info = ["CFBundleIdentifier": "org.example.shelves", "CFBundleDevelopmentRegion": "en"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: directory.appendingPathComponent("Info.plist"))
        let source = """
        <model>
          <entity name="Shelf"><attribute name="label" attributeType="String"/></entity>
          <entity><attribute name="unsorted" attributeType="String"/></entity>
        </model>
        """
        try Data(source.utf8).write(to: version.appendingPathComponent("contents"))
        let bundle = try #require(Bundle(path: directory.path))
        let parsed = try #require(NSManagedObjectModel(contentsOf: package))
        let reference = NSManagedObjectModelReference(name: "Shelves", in: bundle, versionChecksum: parsed.versionChecksum)
        let resolved = reference.resolvedModel
        #expect(resolved.entityVersionHashesByName == parsed.entityVersionHashesByName)
        let matching = NSManagedObjectModelReference(entityVersionHashes: parsed.entityVersionHashesByName,
                                                      in: bundle, versionChecksum: parsed.versionChecksum)
        #expect(matching.resolvedModel.entities.count == 2)
        #expect(resolved.entitiesByName["Shelf"]?.attributesByName["label"]?.attributeType == .stringAttributeType)
    }

    @Test func detachedImportShowsInsertedRowsToItsChildBeforeAStoreIsAttached() throws {
        let model = Fixtures.model()
        let entity = try #require(model.entitiesByName["Book"])
        let parent = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        let child = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        child.parent = parent
        let draft = parent.performAndWait {
            let book = NSManagedObject(entity: entity, insertInto: parent)
            book.setValue("Pending", forKey: "title")
            return book.objectID
        }
        try child.performAndWait {
            let rows = child._rows(for: [entity], stores: nil)
            try #require(rows.count == 1)
            #expect(rows[0].0 == draft)
            #expect(rows[0].1["title"] as? String == "Pending")
        }
        parent.performAndWait { parent.rollback() }
        child.performAndWait {
            #expect(child._rows(for: [entity], stores: nil).isEmpty)
        }
    }

    @Test func unnamedBookMappingRetainsItsSourceAndMigratesItsRelationship() throws {
        let original = Fixtures.model()
        let updated = Fixtures.model()
        let input = Fixtures.temporaryStoreURL()
        let output = Fixtures.temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: input.deletingLastPathComponent())
            try? FileManager.default.removeItem(at: output.deletingLastPathComponent())
        }
        let context = Fixtures.context(try Fixtures.coordinator(original, url: input))
        try context.performAndWait {
            let writer = Author(context: context)
            writer.name = "Blair"
            let book = Book(context: context)
            book.title = "Index"
            book.author = writer
            try context.save()
        }
        let rules = try NSMappingModel.inferredMappingModel(forSourceModel: original, destinationModel: updated)
        let mapping = try #require(rules.entityMappings.first { $0.sourceEntityName == "Book" })
        mapping.name = nil
        let manager = NSMigrationManager(sourceModel: original, destinationModel: updated)
        try manager.migrateStore(from: input, sourceType: NSSQLiteStoreType, with: rules,
                                 toDestinationURL: output, destinationType: NSSQLiteStoreType)
        let migrated = manager.destinationInstances(forEntityMappingName: "", sourceInstances: nil)
        #expect(migrated.count == 1)
        #expect(manager.sourceInstances(forEntityMappingName: "", destinationInstances: migrated).count == 1)
        let reader = Fixtures.context(try Fixtures.coordinator(updated, url: output))
        try reader.performAndWait {
            let result = try #require(try reader.fetch(NSFetchRequest<Book>(entityName: "Book")).first)
            #expect(result.title == "Index")
            #expect(result.author?.name == "Blair")
        }
    }
}
