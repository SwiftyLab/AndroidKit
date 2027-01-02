import CoreData
import Foundation
import Testing

@Suite struct PersistentRequestJourneyTests {
    @Test func insertUpdateAndDeleteReportTheRequestedResultKinds() throws {
        let coordinator = try Fixtures.coordinator()
        let context = Fixtures.context(coordinator)
        try context.performAndWait {
            let entity = try #require(coordinator.managedObjectModel.entitiesByName["Book"])
            let insert = NSBatchInsertRequest(entity: entity, objects: [["title": "Index", "pages": 8]])
            insert.resultType = .count
            #expect(insert.entityName == "Book" && insert.requestType == .batchInsertRequestType)
            let inserted = try #require(context.execute(insert) as? NSBatchInsertResult)
            #expect(inserted.resultType == .count && inserted.result as? Int == 1)
            let update = NSBatchUpdateRequest(entity: entity)
            update.propertiesToUpdate = ["pages": 10]
            update.resultType = .updatedObjectsCountResultType
            #expect(update.entity === entity && update.entityName == "Book" && update.requestType == .batchUpdateRequestType)
            let updated = try #require(context.execute(update) as? NSBatchUpdateResult)
            #expect(updated.resultType == update.resultType && updated.result as? Int == 1)
            let request = NSFetchRequest<Book>(entityName: "Book")
            #expect(request.requestType == .fetchRequestType)
            let books = try request.execute()
            #expect(books.first?.pages == 10)
            let delete = NSBatchDeleteRequest(objectIDs: books.map(\.objectID))
            delete.resultType = .resultTypeCount
            #expect(delete.requestType == .batchDeleteRequestType)
            let deleted = try #require(context.execute(delete) as? NSBatchDeleteResult)
            #expect(deleted.resultType == .resultTypeCount && deleted.result as? Int == 1)
            #expect(try request.execute().isEmpty)
            let streams: [NSBatchInsertRequest] = [
                .init(entity: entity, dictionaryHandler: { _ in true }),
                .init(entityName: "Book", dictionaryHandler: { _ in true }),
                .init(entity: entity, managedObjectHandler: { _ in true }),
                .init(entityName: "Book", managedObjectHandler: { _ in true })
            ]
            #expect(NSBatchInsertRequest().entityName.isEmpty)
            for stream in streams {
                stream.resultType = .count
                #expect(stream.entityName == "Book")
                #expect((try context.execute(stream) as? NSBatchInsertResult)?.result as? Int == 0)
            }
        }
    }

    @Test func copiedFetchDeliversTheStoredBooks() async throws {
        let context = Fixtures.context(try Fixtures.coordinator())
        try context.performAndWait {
            let book = Book(context: context)
            book.title = "Catalog"
            try context.save()
        }
        let titles = try await withCheckedThrowingContinuation { (completion: CheckedContinuation<[String], any Error>) in
            context.perform {
                let fetch = NSFetchRequest<Book>(entityName: "Book")
                let original = NSAsynchronousFetchRequest(fetchRequest: fetch) { result in
                    #expect(result.managedObjectContext === context && result.operationError == nil)
                    #expect(result.fetchRequest.fetchRequest === fetch && result.progress?.isFinished == true)
                    completion.resume(returning: result.finalResult?.compactMap(\.title) ?? [])
                }
                do {
                    let copy = try #require(original.copy(with: nil) as? NSAsynchronousFetchRequest<Book>)
                    #expect(copy.completionBlock != nil && copy.requestType == .fetchRequestType)
                    let cancelled = try #require(context.execute(original) as? NSAsynchronousFetchResult<Book>)
                    cancelled.cancel()
                    #expect(cancelled.progress?.isCancelled == true)
                    _ = try context.execute(copy)
                } catch {
                    completion.resume(throwing: error)
                }
            }
        }
        #expect(titles == ["Catalog"])
    }

    @Test func changesAndRelationshipIDsSurviveSaveAndRefresh() throws {
        let coordinator = try Fixtures.coordinator()
        let context = Fixtures.context(coordinator)
        try context.performAndWait {
            let store = try #require(coordinator.persistentStores.first)
            let author = Author(context: context)
            author.name = "A"
            let book = Book(context: context)
            book["title"] = "Original"
            #expect(book["title"] as? String == "Original" && Book.entity().name == "Book")
            book.setPrimitiveValue("Final", forKey: "title")
            #expect(book.primitiveValue(forKey: "title") as? String == "Final")
            book.setValue("memo", forUndefinedKey: "localMemo")
            var title: AnyObject? = "Final" as NSString
            try withUnsafeMutablePointer(to: &title) { pointer in
                try book.validateValue(AutoreleasingUnsafeMutablePointer(pointer), forKey: "title")
            }
            book.author = author
            #expect(book.isInserted && !book.isFault && book.faultingState == 0)
            #expect(!book.changedValuesForCurrentEvent().isEmpty && book.hasPersistentChangedValues)
            #expect(Book.contextShouldIgnoreUnmodeledPropertyChanges)
            context.assign(book, to: store)
            context.detectConflicts(for: book)
            let change = NSSaveChangesRequest(inserted: [book, author], updated: [], deleted: [], locked: [book])
            #expect(change.requestType == .saveRequestType && change.insertedObjects?.count == 2)
            #expect(change.updatedObjects?.isEmpty == true && change.deletedObjects?.isEmpty == true)
            #expect(change.lockedObjects?.contains(book) == true)
            try context.save()
            let id = book.objectID
            #expect(id.persistentStore === store && id.copy(with: nil) as? NSManagedObjectID == id)
            #expect(author.objectIDs(forRelationshipNamed: "books") == [id])
            #expect(!author.hasFault(forRelationshipNamed: "books"))
            #expect(author.mutableSetValue(forKey: "books").count == 1)
            #expect(author.mutableOrderedSetValue(forKey: "books").count == 1)
            #expect(context.shouldHandleInaccessibleFault(book, for: id, triggeredByProperty: nil) == context.shouldDeleteInaccessibleFaults)
            context.refreshAllObjects()
            #expect(!context.hasChanges)
        }
    }

    @Test func sectionIndexTracksTheFetchedObject() throws {
        let context = Fixtures.context(try Fixtures.coordinator())
        try context.performAndWait {
            let book = Book(context: context)
            book.title = "Atlas"
            let request = NSFetchRequest<Book>(entityName: "Book")
            request.sortDescriptors = [NSSortDescriptor(key: "title", ascending: true)]
            let controller = NSFetchedResultsController(fetchRequest: request, managedObjectContext: context,
                                                        sectionNameKeyPath: "title", cacheName: "index")
            try controller.performFetch()
            #expect(controller.managedObjectContext === context && controller.fetchRequest === request)
            #expect(controller.sectionNameKeyPath == "title" && controller.cacheName == "index")
            #expect(controller.sectionIndexTitle(forSectionName: "Atlas") == "A")
            #expect(controller.sectionIndexTitles == ["A"] && controller.section(forSectionIndexTitle: "A", at: 2) == 0)
            let path = try #require(controller.indexPath(forObject: book))
            #expect(controller.object(at: path) === book)
            NSFetchedResultsController<Book>.deleteCache(withName: "index")
        }
        let token = NSQueryGenerationToken.current
        #expect(token.copy(with: nil) as? NSQueryGenerationToken === token)
        let request = NSPersistentStoreRequest()
        #expect((request.copy(with: nil) as? NSPersistentStoreRequest)?.requestType == .fetchRequestType)
    }
}
