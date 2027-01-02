@testable import CoreData
import Foundation
import Testing

@Suite struct ModelVersionResolutionTests {
    @Test func numericVersionsAndCurrentMarkerResolveDifferentSchemas() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Catalog-\(UUID()).xcdatamodeld")
        defer { try? FileManager.default.removeItem(at: folder) }
        func version(_ suffix: Int, _ xml: String) throws {
            let model = folder.appendingPathComponent("Catalog\(suffix).xcdatamodel")
            try FileManager.default.createDirectory(at: model, withIntermediateDirectories: true)
            try Data(xml.utf8).write(to: model.appendingPathComponent("contents"))
        }
        try version(2, "<model><entity name='Legacy'/></model>")
        try version(10, """
        <model>
          <entity name="Entry" isAbstract="YES">
            <attribute name="created" attributeType="Date" defaultDateTimeInterval="86400"/>
            <userInfo><entry key="empty"/></userInfo>
          </entity>
          <entity name="Book" parentEntity="Entry" representedClassName=".Archive.Book">
            <attribute name="shelf" attributeType="Integer 16" defaultValueString="1.0"/>
            <attribute name="pages" attributeType="Integer 32" defaultValueString="18.0"/>
            <attribute name="number" attributeType="Integer 64" defaultValueString="3e2"/>
            <fetchIndex name="byShelf">
              <fetchIndexElement property="shelf" order="descending"/>
              <fetchIndexElement property="missing"/>
            </fetchIndex>
            <relationship name="author" destinationEntity="Author" minCount="1" maxCount="1"/>
            <fetchedProperty name="related"><fetchRequest entity="Book" fetchLimit="2" fetchBatchSize="1"/></fetchedProperty>
          </entity>
          <entity name="Author"/>
          <configuration name="Reading"><memberEntity name="Book"/><memberEntity name="Missing"/></configuration>
        </model>
        """)
        let model = try #require(NSManagedObjectModel(contentsOf: folder))
        let book = try #require(model.entitiesByName["Book"])
        let parent = try #require(book.superentity)
        #expect(parent.isAbstract && parent.name == "Entry")
        #expect(parent.userInfo?["empty"] as? String == "")
        #expect(parent.attributesByName["created"]?.defaultValue as? Date == Date(timeIntervalSinceReferenceDate: 86400))
        #expect(model.entities(forConfigurationName: "Reading")?.map(\.name) == ["Book"])
        #expect(model._entity(forClass: Book.self) === book)
        #expect(model._entity(forClass: Author.self)?.name == "Author")
        #expect(book.attributesByName["shelf"]?.defaultValue as? Int16 == 1)
        #expect(book.attributesByName["pages"]?.defaultValue as? Int32 == 18)
        #expect(book.attributesByName["number"]?.defaultValue as? Int64 == 300)
        #expect(book.relationshipsByName["author"]?.minCount == 1)
        let index = try #require(book.indexes.first)
        #expect(index.name == "byShelf" && index.elements.count == 1 && index.elements.first?.isAscending == false)
        let property = try #require(book.propertiesByName["related"] as? NSFetchedPropertyDescription)
        #expect(property.fetchRequest?.fetchLimit == 2 && property.fetchRequest?.fetchBatchSize == 1)
        let marker = try PropertyListSerialization.data(fromPropertyList: ["_XCCurrentVersionName": "Catalog2.xcdatamodel"],
                                                        format: .binary, options: 0)
        try marker.write(to: folder.appendingPathComponent(".xccurrentversion"))
        let legacy = try #require(NSManagedObjectModel(contentsOf: folder))
        #expect(legacy.entities.map(\.name) == ["Legacy"])
    }

    @Test func changeSnapshotsReferToTheSavedInstance() throws {
        let url = Fixtures.temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: Fixtures.model())
        try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: url,
                                            options: [NSPersistentHistoryTrackingKey: true as NSNumber])
        let context = Fixtures.context(coordinator)
        try context.performAndWait {
            let book = Book(context: context)
            let temporary = book.objectID
            book.title = "Blue"
            try context.save()
            #expect(context._permanentID(for: temporary) == book.objectID)
            let request = NSPersistentHistoryChangeRequest.fetchHistory(after: nil as NSPersistentHistoryToken?)
            let result = try #require(try context.execute(request) as? NSPersistentHistoryResult)
            let transactions = try #require(result.result as? [NSPersistentHistoryTransaction])
            let change = try #require(transactions.first?.changes?.first)
            let snapshot = change._snapshot
            #expect(snapshot["changedEntity"] as? String == "Book")
            #expect(snapshot["changedObjectID"] as? NSManagedObjectID == book.objectID)
            #expect(snapshot["changeID"] as? Int64 == change.changeID)
        }
    }

    @Test func removingValidationKeepsPropertyVersionStable() {
        let property = NSPropertyDescription()
        property.name = "rank"
        let hash = property.versionHash
        property.setValidationPredicates([NSPredicate(value: true)], withValidationWarnings: ["Must exist"])
        property.setValidationPredicates(nil, withValidationWarnings: nil)
        #expect(property.validationPredicates.isEmpty && property.validationWarnings.isEmpty)
        #expect(property.versionHash == hash)
        property.isTransient.toggle()
        #expect(property.versionHash != hash)
    }
}
