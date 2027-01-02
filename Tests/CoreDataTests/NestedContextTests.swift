@testable import CoreData
import Foundation
import Testing

@Suite struct NestedContextTests {
    @Test func childFetchAndFaultObservePendingParentEdits() throws {
        let parent = Fixtures.context(try Fixtures.coordinator())
        let child = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        child.parent = parent
        let id = try parent.performAndWait {
            let book = Book(context: parent)
            book.title = "Original"
            let removed = Book(context: parent)
            try parent.save()
            book.title = "Edited"
            parent.delete(removed)
            Book(context: parent).title = "Draft"
            return book.objectID
        }
        try child.performAndWait {
            let local = try #require(try child.existingObject(with: id) as? Book)
            #expect(local.title == "Edited")
            let fetch = NSFetchRequest<NSFetchRequestResult>(entityName: "Book")
            let result = try #require(try child.execute(fetch) as? _CDFetchResult)
            #expect(result.results.compactMap { ($0 as? Book)?.title }.sorted() == ["Draft", "Edited"])
            #expect(local._predicateComparisonValue == AnyHashable(id))
            local.title = "Final"
            try child.save()
        }
        try parent.performAndWait {
            let book = try #require(try parent.existingObject(with: id) as? Book)
            #expect(book.title == "Final")
            try parent.save()
            let fetch = NSFetchRequest<Book>(entityName: "Book")
            fetch.sortDescriptors = [NSSortDescriptor(key: "title", ascending: true)]
            let controller = NSFetchedResultsController(fetchRequest: fetch, managedObjectContext: parent,
                                                       sectionNameKeyPath: "title", cacheName: nil)
            try controller.performFetch()
            let titles = controller.sections?.compactMap { ($0.objects?.first as? Book)?.title }
            #expect(titles == ["Draft", "Final"])
        }
    }

    @Test func relationshipProxyMaintainsInversesAndEnumeratesLiveObjects() throws {
        let context = Fixtures.context(try Fixtures.coordinator())
        try context.performAndWait {
            let author = Author(context: context)
            author.name = "Sam"
            let book = Book(context: context)
            let books = author.mutableSetValue(forKey: "books")
            books.add(book)
            books.add("invalid")
            #expect(books.count == 1 && book.author === author)
            #expect(books.member(book) as? Book === book)
            #expect(books.member("invalid") == nil)
            #expect(books.objectEnumerator().nextObject() as? Book === book)
            try context.save()
            books.remove("invalid")
            books.remove(book)
            #expect(books.count == 0 && book.author == nil)
            try context.save()
            let detached = _CDRelationshipSet(arrayLiteral: book)
            detached.add(book)
            #expect(detached.count == 0 && detached.member(book) == nil)
            #expect(_CDRelationshipSet(coder: NSKeyedArchiver(requiringSecureCoding: true)) == nil)
        }
    }

    @Test func saveReportsBothInvalidObjects() throws {
        let context = Fixtures.context(try Fixtures.coordinator())
        try context.performAndWait {
            let authors = [Author(context: context), Author(context: context)]
            do {
                try context.save()
                Issue.record("Saved authors without required names")
            } catch let error as CocoaError {
                #expect(error.code == .validationMultipleErrors)
                let errors = try #require(error.userInfo[NSDetailedErrorsKey] as? [NSError])
                #expect(errors.count == 2)
                #expect(errors.allSatisfy { $0.userInfo[NSValidationKeyErrorKey] as? String == "name" })
            }
            for (index, author) in authors.enumerated() { author.name = "Writer \(index)" }
            try context.save()
        }
    }

    @Test func modelTypesAndArchivedTransformablesRoundTrip() throws {
        let types: [(NSAttributeType, String?)] = [
            (.integer32AttributeType, "NSNumber"), (.decimalAttributeType, "NSDecimalNumber"),
            (.stringAttributeType, "NSString"), (.dateAttributeType, "NSDate"), (.binaryDataAttributeType, "NSData"),
            (.UUIDAttributeType, "NSUUID"), (.URIAttributeType, "NSURL"), (.objectIDAttributeType, "NSManagedObjectID"),
            (.transformableAttributeType, nil),
        ]
        for (type, name) in types {
            #expect(Fixtures.attribute("field", type).attributeValueClassName == name)
        }
        let attribute = Fixtures.attribute("tags", .transformableAttributeType)
        let tags = ["paper", "ink"]
        let archive = try NSKeyedArchiver.archivedData(withRootObject: tags, requiringSecureCoding: true)
        #expect(_CDTransform.decode(archive, attribute: attribute) as? [String] == tags)
        #expect(_CDTransform.decode(Data(), attribute: attribute) == nil)
    }
}
