import CoreData
import Foundation
import Testing

final class WithdrawnSourcePolicy: NSEntityMigrationPolicy, @unchecked Sendable {
    override func begin(_ mapping: NSEntityMapping, with manager: NSMigrationManager) throws {
        mapping.sourceEntityName = nil
    }
}

@Suite struct MigrationServiceBoundaryTests {
    @Test func migrationRejectsAPolicyThatClearsItsSourceAfterValidation() throws {
        let model = Fixtures.model()
        let source = Fixtures.temporaryStoreURL()
        let destination = Fixtures.temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: source.deletingLastPathComponent())
            try? FileManager.default.removeItem(at: destination.deletingLastPathComponent())
        }
        let writer = Fixtures.context(try Fixtures.coordinator(model, url: source))
        try writer.performAndWait {
            let book = Book(context: writer)
            book.title = "Catalog"
            book.pages = 56
            try writer.save()
        }
        let plan = try NSMappingModel.inferredMappingModel(forSourceModel: model, destinationModel: model)
        let book = try #require(plan.entityMappings.first { $0.sourceEntityName == "Book" })
        book.entityMigrationPolicyClassName = NSStringFromClass(WithdrawnSourcePolicy.self)
        let manager = NSMigrationManager(sourceModel: model, destinationModel: model)
        #expect(throws: (any Error).self) {
            try manager.migrateStore(from: source, sourceType: NSSQLiteStoreType, with: plan,
                                     toDestinationURL: destination, destinationType: NSSQLiteStoreType)
        }
        #expect(book.sourceEntityName == nil)
        let reader = Fixtures.context(try Fixtures.coordinator(model, url: source))
        try reader.performAndWait {
            let books = try reader.fetch(NSFetchRequest<Book>(entityName: "Book"))
            #expect(books.map(\.title) == ["Catalog"])
        }
    }

    @Test func unavailableVersionDirectoryCanBeReopenedAfterRestoringAccess() throws {
        let fm = FileManager.default
        let bundle = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".xcdatamodeld")
        let model = bundle.appendingPathComponent("Library.xcdatamodel")
        try fm.createDirectory(at: model, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: bundle) }
        let definition = #"<model><entity name="Shelf" representedClassName="NSManagedObject"/></model>"#
        try Data(definition.utf8).write(to: model.appendingPathComponent("contents"))
        try fm.setAttributes([.posixPermissions: 0o100], ofItemAtPath: bundle.path)
        defer { try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: bundle.path) }
        if !fm.isReadableFile(atPath: bundle.path) {
            #expect(NSManagedObjectModel(contentsOf: bundle) == nil)
        }
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: bundle.path)
        let recovered = try #require(NSManagedObjectModel(contentsOf: bundle))
        #expect(recovered.entities.compactMap(\.name) == ["Shelf"])
    }
}

extension MigrationServiceBoundaryTests {
    @Test func rootUniquenessResolvesAnIncomingSiblingToAnExistingPermanentID() throws {
        let model = NSManagedObjectModel()
        let root = NSEntityDescription()
        root.name = "Edition"
        root.properties = [Fixtures.attribute("catalogKey", .stringAttributeType)]
        root.uniquenessConstraints = [["catalogKey"]]
        let paper = NSEntityDescription()
        paper.name = "PaperEdition"
        let digital = NSEntityDescription()
        digital.name = "DigitalEdition"
        root.subentities = [paper, digital]
        model.entities = [root, paper, digital]
        let context = Fixtures.context(try Fixtures.coordinator(model))
        try context.performAndWait {
            context.mergePolicy = NSMergeByPropertyStoreTrumpMergePolicy
            let first = NSManagedObject(entity: paper, insertInto: context)
            first.setValue("2026-4", forKey: "catalogKey")
            try context.save()
            let identity = first.objectID
            try #require(!identity.isTemporaryID)
            let duplicate = NSManagedObject(entity: digital, insertInto: context)
            duplicate.setValue("2026-4", forKey: "catalogKey")
            try context.save()
            #expect(duplicate.objectID == identity)
            #expect(!context.hasChanges)
            #expect(duplicate.value(forKey: "catalogKey") as? String == "2026-4")
        }
    }
}
