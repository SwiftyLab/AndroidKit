import CoreData
import Foundation
import Testing

@Suite struct BatchInsertAndMergeTests {
    @Test func streamedRowsReturnPermanentIDsAndDistinctProjections() throws {
        let coordinator = try Fixtures.coordinator()
        let context = Fixtures.context(coordinator)
        try context.performAndWait {
            let entity = try #require(coordinator.managedObjectModel.entitiesByName["Book"])
            let pages = try #require(entity.attributesByName["pages"])
            var titles = ["A", "B", "B"].makeIterator()
            let insert = NSBatchInsertRequest(entity: entity, managedObjectHandler: { book in
                guard let title = titles.next() else { return true }
                book.setValue(title, forKey: "title")
                return false
            })
            insert.resultType = .objectIDs
            let inserted = try #require((try context.execute(insert) as? NSBatchInsertResult)?.result as? [NSManagedObjectID])
            #expect(Set(inserted).count == 3 && inserted.allSatisfy { !$0.isTemporaryID })

            let update = NSBatchUpdateRequest(entity: entity)
            update.predicate = NSPredicate(format: "title == 'B'")
            update.propertiesToUpdate = [pages: 37, "price": NSNull()]
            update.resultType = .updatedObjectIDsResultType
            let updated = try #require((try context.execute(update) as? NSBatchUpdateResult)?.result as? [NSManagedObjectID])
            #expect(updated.count == 2 && Set(updated).isSubset(of: Set(inserted)))

            let fetch = NSFetchRequest<NSDictionary>(entityName: "Book")
            fetch.resultType = .dictionaryResultType
            let rows = try context.fetch(fetch)
            #expect(rows.count == 3)
            #expect(rows.filter { $0["title"] as? String == "B" && $0["pages"] as? Int == 37 }.count == 2)
            fetch.propertiesToFetch = [pages]
            fetch.returnsDistinctResults = true
            let projection = try context.fetch(fetch)
            #expect(projection.compactMap { $0["pages"] as? Int }.sorted() == [0, 37])
        }
    }

    @Test func storeWinsOnConflictingFieldsButAcceptsNewMetadata() throws {
        let model = Fixtures.model()
        let book = try #require(model.entitiesByName["Book"])
        book.uniquenessConstraints = [[try #require(book.attributesByName["isbn"])]]
        let coordinator = try Fixtures.coordinator(model)
        let writer = Fixtures.context(coordinator)
        let id = try writer.performAndWait {
            let first = Book(context: writer)
            first.setValue("edition-1", forKey: "isbn")
            first.title = "Original"
            try writer.save()
            writer.mergePolicy = NSMergeByPropertyStoreTrumpMergePolicy
            let second = Book(context: writer)
            second.setValue("edition-1", forKey: "isbn")
            second.title = "Imported"
            second.setValue(4.5, forKey: "rating")
            try writer.save()
            return first.objectID
        }
        let reader = Fixtures.context(coordinator)
        try reader.performAndWait {
            let saved = try reader.fetch(NSFetchRequest<Book>(entityName: "Book"))
            let only = try #require(saved.first)
            #expect(saved.count == 1 && only.objectID == id)
            #expect(only.title == "Original" && only.value(forKey: "rating") as? Double == 4.5)
            only.title = "Local"
            reader.refresh(only, mergeChanges: true)
            #expect(only.title == "Local" && only.hasChanges)
            reader.rollback()
            #expect(only.title == "Original")
        }
    }
}
