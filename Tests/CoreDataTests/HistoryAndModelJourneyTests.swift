import CoreData
import Foundation
import Testing

@Suite struct HistoryAndModelJourneyTests {
    @Test func historyFetchCopiesRetainTheirQueryAndChangeIDs() throws {
        typealias Transaction = NSPersistentHistoryTransaction
        typealias Change = NSPersistentHistoryChange
        typealias Request = NSPersistentHistoryChangeRequest
        let url = Fixtures.temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: Fixtures.model())
        try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: url,
                                            options: [NSPersistentHistoryTrackingKey: true as NSNumber])
        let context = Fixtures.context(coordinator)
        try context.performAndWait {
            let book = Book(context: context)
            book.title = "Travel"
            try context.save()
            #expect(Transaction.entityDescription(with: context) === Transaction.entityDescription)
            #expect(Change.entityDescription(with: context) === Change.entityDescription)
            #expect(Change.fetchRequest?.entityName == Change.entityDescription?.name)
            let fetch = try #require(Transaction.fetchRequest)
            let request = Request.fetchHistory(withFetch: fetch)
            let copy = try #require(request.copy(with: nil) as? Request)
            let result = try #require(context.execute(copy) as? NSPersistentHistoryResult)
            #expect(result.resultType == request.resultType)
            let transaction = try #require((result.result as? [Transaction])?.first)
            let change = try #require(transaction.changes?.first)
            #expect(change.changeID >= 0 && change.changedObjectID == book.objectID)
            let token = transaction.token
            #expect(token.copy(with: nil) as? NSPersistentHistoryToken == token)
            #expect(transaction.copy(with: nil) as? Transaction === transaction)
            #expect(change.copy(with: nil) as? Change === change)
            for removal in [Request.deleteHistory(before: transaction), Request.deleteHistory(before: token),
                            Request.deleteHistory(before: Date.distantPast)] {
                #expect(try context.execute(removal) is NSPersistentHistoryResult)
            }
        }
    }

    @Test func entityInheritanceKeepsPropertiesOnTheirDeclaringEntity() throws {
        let model = NSManagedObjectModel()
        let base = NSEntityDescription()
        let child = NSEntityDescription()
        base.name = "Publication"
        child.name = "Journal"
        base.subentities = [child]
        let title = NSAttributeDescription()
        title.name = "title"
        title.type = .string
        title.attributeValueClassName = "NSString"
        let issue = NSPropertyDescription()
        issue.name = "issue"
        base.properties = [title]
        child.properties = [issue]
        model.entities = [base, child]
        #expect(child.superentity === base && child.isKindOf(entity: base))
        #expect(base.subentities.first === child && base.subentitiesByName["Journal"] === child)
        #expect(base.managedObjectModel === model)
        #expect(issue.entity === child && title.entity === base)
        #expect(title.type == .string && title.attributeValueClassName == "NSString")
        #expect((issue.copy(with: nil) as? NSPropertyDescription)?.name == "issue")
        let related = NSFetchedPropertyDescription()
        related.name = "related"
        related.fetchRequest = NSFetchRequest(entityName: "Journal")
        let clone = try #require(related.copy(with: nil) as? NSFetchedPropertyDescription)
        #expect(clone.name == "related" && clone.fetchRequest?.entityName == "Journal")
        let count = NSExpressionDescription()
        count.expressionResultType = .integer64AttributeType
        #expect(count.resultType == .integer64)
    }

    @Test func stagedMigrationResolvesNamedSourceEntitiesAndMissingModels() {
        let source = Fixtures.model()
        let destination = Fixtures.model()
        let manager = NSMigrationManager(sourceModel: source, destinationModel: destination)
        #expect(manager.destinationModel === destination && manager.sourceContext.concurrencyType == .privateQueueConcurrencyType)
        let mapping = NSEntityMapping()
        mapping.sourceEntityName = "Book"
        manager.mappingModel.entityMappings = [mapping]
        #expect(manager.mappingModel.entityMappings.first === mapping && manager.currentEntityMapping.sourceEntityName == nil)
        #expect(manager.sourceEntity(for: mapping) === source.entitiesByName["Book"])
        let stage = NSLightweightMigrationStage(["first", "second"])
        #expect(stage.versionChecksums == ["first", "second"])
        let missing = Fixtures.temporaryStoreURL()
        #expect(NSMappingModel(contentsOf: missing) == nil)
        let references: [NSManagedObjectModelReference] = [
            .init(fileURL: missing, versionChecksum: "first"),
            .init(name: "EmptyCatalog", in: nil, versionChecksum: "first"),
            .init(entityVersionHashes: ["Absent": Data([0])], in: nil, versionChecksum: "first")
        ]
        #expect(references.allSatisfy { $0.resolvedModel.entities.isEmpty && $0.versionChecksum == "first" })
        #expect(NSManagedObjectModel.mergedModel(from: [], forStoreMetadata: [:])?.entities.isEmpty != false)
    }

    @Test func containerSuppliesAPrivateBackgroundContext() async {
        let container = NSPersistentContainer(name: "EmptyCatalog")
        let privateQueue = await withCheckedContinuation { continuation in
            container.performBackgroundTask { context in
                continuation.resume(returning: context.concurrencyType == .privateQueueConcurrencyType)
            }
        }
        #expect(privateQueue)
    }
}
