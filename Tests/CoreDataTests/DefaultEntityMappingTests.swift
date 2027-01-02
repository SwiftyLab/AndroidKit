import CoreData
import Foundation
import Testing

@Suite struct DefaultEntityMappingTests {
    /// A custom import policy describes the fields independently of the destination store's default entity.
    private final class TemplateManager: NSMigrationManager, @unchecked Sendable {
        let context: NSManagedObjectContext
        let template = NSEntityDescription()

        init(source: NSManagedObjectModel, destination: NSManagedObjectModel) throws {
            context = Fixtures.context(try Fixtures.coordinator(destination))
            super.init(sourceModel: source, destinationModel: destination)
            template.properties = [Fixtures.attribute("title", .stringAttributeType)]
        }

        override var destinationContext: NSManagedObjectContext { context }
        override func destinationEntity(for mapping: NSEntityMapping) -> NSEntityDescription? { template }
    }

    @Test func unnamedTemplateMapsOnlyItsDeclaredFieldsToTheDefaultEntity() throws {
        let source = Fixtures.model()
        let entity = try #require(source.entitiesByName["Book"])
        let book = NSManagedObject(entity: entity, insertInto: nil)
        book.setValue("Cloud chart", forKey: "title")
        book.setValue(Int16(12), forKey: "pages")

        let destination = NSManagedObjectModel()
        let bucket = NSEntityDescription()
        bucket.name = ""
        bucket.properties = [Fixtures.attribute("title", .stringAttributeType), Fixtures.attribute("pages", .integer16AttributeType)]
        destination.entities = [bucket]
        let manager = try TemplateManager(source: source, destination: destination)
        let mapping = NSEntityMapping()
        mapping.name = "TitleIndex"
        try manager.context.performAndWait {
            try #require(NSEntityDescription.entity(forEntityName: "", in: manager.context) === bucket)
            try NSEntityMigrationPolicy().createDestinationInstances(forSource: book, in: mapping, manager: manager)
            let rows = manager.destinationInstances(forEntityMappingName: "TitleIndex", sourceInstances: [book])
            let row = try #require(rows.first)
            #expect(row.entity === bucket)
            #expect(row.value(forKey: "title") as? String == "Cloud chart")
            #expect(row.value(forKey: "pages") == nil)
            #expect(manager.sourceInstances(forEntityMappingName: "TitleIndex", destinationInstances: rows).first === book)
        }
    }
}
