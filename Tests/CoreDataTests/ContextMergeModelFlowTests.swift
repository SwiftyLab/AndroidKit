@testable import CoreData
import Foundation
import Testing

@Suite struct ContextMergeModelFlowTests {
    @Test func registeredFaultFollowsPermanentIDAndRemoteURIMergesPreserveLocalEdits() throws {
        let coordinator = try Fixtures.coordinator()
        let writer = Fixtures.context(coordinator)
        let reader = Fixtures.context(coordinator)
        let temporary = writer.performAndWait { Book(context: writer).objectID }
        let fault = reader.performAndWait { reader.object(with: temporary) }
        #expect(fault.isFault)
        let permanent = try writer.performAndWait {
            let book = try #require(writer.registeredObject(for: temporary) as? Book)
            book.title = "Draft"
            try writer.obtainPermanentIDs(for: [book])
            try writer.save()
            return book.objectID
        }
        try reader.performAndWait {
            #expect(reader.registeredObject(for: permanent) === fault)
            let copy = try #require(try reader.existingObject(with: permanent) as? Book)
            #expect(copy === fault && copy.title == "Draft")
            copy.pages = 80
        }
        try writer.performAndWait {
            let book = try #require(writer.registeredObject(for: permanent) as? Book)
            book.title = "Published"
            book.pages = 110
            try writer.save()
        }
        let updates = [permanent.uriRepresentation(), URL(fileURLWithPath: "/ignored")]
        NSManagedObjectContext.mergeChanges(fromRemoteContextSave: [NSUpdatedObjectIDsKey: updates], into: [reader])
        try reader.performAndWait {
            let copy = try #require(reader.registeredObject(for: permanent) as? Book)
            #expect(copy.title == "Published" && copy.pages == 80)
            #expect(Set(copy.changedValues().keys) == ["pages"])
            reader.rollback()
            #expect(copy.pages == 110)
        }
    }

    @Test func queuedChildReceivesTheParentsCommitBeforeItsNextRead() async throws {
        let parent = Fixtures.context(try Fixtures.coordinator())
        let child = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        child.parent = parent
        child.automaticallyMergesChangesFromParent = true
        let id = try await parent.perform(schedule: .enqueued) {
            let book = Book(context: parent)
            book.title = "First edition"
            try parent.save()
            return book.objectID
        }
        try await child.perform(schedule: .enqueued) {
            let entry = try #require(child.registeredObject(for: id) as? Book)
            #expect(entry.title == "First edition")
        }
        try await parent.perform(schedule: .enqueued) {
            let book = try #require(parent.registeredObject(for: id) as? Book)
            book.title = "Revised"
            try parent.save()
        }
        try await child.perform(schedule: .enqueued) {
            let entry = try #require(child.registeredObject(for: id) as? Book)
            #expect(entry.title == "Revised" && !entry.hasChanges)
        }
    }

    @Test func mainContextRunsEnqueuedAndSynchronousOperationsFromAWorker() async throws {
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = try Fixtures.coordinator()
        let title = try await Task.detached {
            let id = try await context.perform(schedule: .enqueued) {
                let book = Book(context: context)
                book.title = "Collection"
                try context.save()
                return book.objectID
            }
            return context.performAndWait { (context.registeredObject(for: id) as? Book)?.title }
        }.value
        #expect(title == "Collection")
    }

    @Test func replacingMembershipUpdatesBothSidesAndKeepsTheCommittedGraph() throws {
        let context = Fixtures.context(try Fixtures.coordinator())
        try context.performAndWait {
            let author = Author(context: context)
            author.name = "Sky"
            #expect(author.value(forKey: "awoken") as? Int == 1)
            let first = Book(context: context)
            let second = Book(context: context)
            let third = Book(context: context)
            author.setValue(NSArray(array: [first, second, second]), forKey: "books")
            try context.save()
            author.setValue(NSOrderedSet(array: [second, third]), forKey: "books")
            #expect(first.author == nil && second.author === author && third.author === author)
            #expect(author.books?.count == 2)
            let saved = try #require(author.committedValues(forKeys: ["books"])["books"] as? NSSet)
            #expect(saved.contains(first) && saved.contains(second) && !saved.contains(third))
            let oldAuthor = first.committedValues(forKeys: ["author"])["author"]
            #expect(oldAuthor as? Author === author)
            context.rollback()
            #expect(first.author === author && third.author == nil)
            let suffix = [first, second, third].dropFirst()
            author.setValue(suffix, forKey: "books")
            #expect(first.author == nil && second.author === author && third.author === author)
        }
    }

    @Test func templateBindingsSelectOnlyTheSourceAuthorsBooks() throws {
        let model = Fixtures.model()
        let template = NSFetchRequest<NSFetchRequestResult>(entityName: "Book")
        template.predicate = NSPredicate(format: "author == $FETCH_SOURCE AND pages > $minimum")
        model.setFetchRequestTemplate(template, forName: "longBooks")
        let request = try #require(model.fetchRequestFromTemplate(withName: "longBooks",
                                                                 substitutionVariables: ["FETCH_SOURCE": NSNull(), "minimum": 100]))
        let property = NSFetchedPropertyDescription()
        property.name = "longBooks"
        property.fetchRequest = request
        let entity = try #require(model.entitiesByName["Author"])
        entity.properties.append(property)
        let context = Fixtures.context(try Fixtures.coordinator(model))
        try context.performAndWait {
            let author = Author(context: context)
            author.name = "Taylor"
            let other = Author(context: context)
            other.name = "Rowan"
            for (owner, pages) in [(author, 120), (author, 70), (other, 250)] {
                let book = Book(context: context)
                book.author = owner
                book.pages = Int16(pages)
            }
            try context.save()
            let selected = try #require(author.value(forKey: "longBooks") as? [Book])
            #expect(selected.map(\.pages) == [120])
        }
    }

    @Test func erasedFetchCompletionForwardsOnlyItsMatchingResultType() async throws {
        let context = Fixtures.context(try Fixtures.coordinator())
        try await context.perform(schedule: .enqueued) {
            Book(context: context).title = "Ledger"
            try context.save()
        }
        let fetch = NSFetchRequest<NSFetchRequestResult>(entityName: "Book")
        let result = try await context.perform(schedule: .enqueued) {
            let task = NSAsynchronousFetchRequest(fetchRequest: fetch)
            return try #require(try context.execute(task) as? NSAsynchronousFetchResult<NSFetchRequestResult>)
        }
        try await context.perform(schedule: .enqueued) {
            var names: [String] = []
            let receiver = NSAsynchronousFetchRequest(fetchRequest: fetch) { response in
                names = response.finalResult?.compactMap { ($0 as? Book)?.title } ?? []
            }
            let callback = try #require(receiver.completionBlock)
            callback(result)
            #expect(names == ["Ledger"])
            let wrongType = NSAsynchronousFetchRequest(fetchRequest: NSFetchRequest<Author>(entityName: "Author")) { _ in
                Issue.record("An author request received a book fetch")
            }
            wrongType.completionBlock?(result)
        }
    }
}
