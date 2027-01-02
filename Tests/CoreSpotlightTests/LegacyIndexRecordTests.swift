@testable import CoreSpotlight
import Foundation
import Testing

@Suite struct LegacyIndexRecordTests {
    @Test func archivedQueriesKeepUsableMetadataWhenAnOlderFieldHasAnotherType() throws {
        let writer = NSKeyedArchiver(requiringSecureCoding: true)
        writer.encode("title", forKey: "fetchAttributes")
        writer.encode("true", forKey: "filterQueries")
        writer.encode("en", forKey: "keyboardLanguage")
        writer.encode("Kai", forKey: "displayName")
        writer.encode("work", forKey: "handles")
        writer.encode(NSNumber(value: 3), forKey: "handleIdentifier")
        writer.encode("contact-7", forKey: "contactIdentifier")
        writer.encode("glaze", forKey: "text")
        writer.encode(7, forKey: "score")
        writer.encode(999, forKey: "kind")
        writer.finishEncoding()
        let reader = try NSKeyedUnarchiver(forReadingFrom: writer.encodedData)
        defer { reader.finishDecoding() }
        reader.requiresSecureCoding = false
        let context = try #require(CSSearchQueryContext(coder: reader))
        #expect(context.filterQueries.isEmpty && context.fetchAttributes.isEmpty)
        #expect(context.keyboardLanguage == "en")
        let person = try #require(CSPerson(coder: reader))
        #expect(person.displayName == "Kai" && person.contactIdentifier == "contact-7")
        #expect(person.handles.isEmpty && person.handleIdentifier.isEmpty)
        let suggestion = try #require(CSSuggestion(coder: reader))
        #expect(suggestion.suggestionKind == .default)
        let request = CSUserQuery(userQueryString: nil, userQueryContext: CSUserQueryContext(currentSuggestion: suggestion))
        #expect(request.userQueryString == "glaze")
    }

    @Test func legacyRecordsAcquireStableOrderingAndPreserveCustomUpdatesOnReopen() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("records-\(UUID().uuidString).plist")
        defer { try? FileManager.default.removeItem(at: file) }
        let author: [String: Any] = ["$person": ["displayName": "Kai"]]
        let values: [String: Any] = ["title": "Blue glaze", "authors": [author]]
        let attributes: [String: Any] = ["values": values, "custom": ["finish": "matte"]]
        let records: [[String: Any]] = [
            ["id": "first", "attributes": attributes],
            ["domain": "incomplete"],
            ["id": "second", "attributes": [String: Any]()],
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: ["items": records], format: .binary, options: 0)
        try data.write(to: file)
        let store = SpotlightStore()
        store.fileURL = file
        let original = store.snapshot()
        #expect(original.map(\.record.item.uniqueIdentifier) == ["first", "second"])
        #expect(original.map(\.record.order) == [0, 1])
        #expect(original.allSatisfy { $0.engagement == 0 })
        #expect(store.clientState("pottery") == nil)
        #expect(store.snapshot(protectionClasses: [.complete]).isEmpty)
        let first = try #require(original.first?.record.item)
        let authorRestored = try #require(first.attributeSet.authors?.first)
        #expect(authorRestored.displayName == "Kai")
        #expect(authorRestored.handles.isEmpty && authorRestored.handleIdentifier.isEmpty)
        let finish = try #require(CSCustomAttributeKey(keyName: "finish"))
        #expect(first.attributeSet.value(forCustomKey: finish) as? NSString == "matte")

        let edit = CSSearchableItemAttributeSet(contentType: .image)
        edit.setValue("gloss" as NSString, forCustomKey: finish)
        let item = CSSearchableItem(uniqueIdentifier: "first", domainIdentifier: "pottery", attributeSet: edit)
        item.isUpdate = true
        store.apply([.index([item])], protectionClass: .complete, clientState: ("pottery", Data([1, 3])))
        let reader = SpotlightStore()
        reader.fileURL = file
        #expect(reader.snapshot().map(\.record.item.uniqueIdentifier) == ["first", "second"])
        let protected = reader.snapshot(protectionClasses: [.complete])
        #expect(protected.count == 1)
        let restored = try #require(protected.first?.record.item)
        #expect(restored.attributeSet.title == "Blue glaze")
        #expect(restored.attributeSet.value(forCustomKey: finish) as? NSString == "gloss")
        #expect(restored.domainIdentifier == "pottery")
        #expect(reader.clientState("pottery") == Data([1, 3]))
    }

    @Test func missingQueryTermsAndStateReturnAnEmptySuccessfulResponse() async throws {
        let index = CSSearchableIndex(name: UUID().uuidString)
        #expect(try await index.fetchLastClientState().isEmpty)
        let query = CSUserQuery(userQueryString: nil, userQueryContext: nil)
        #expect(query.userQueryString.isEmpty)
        #expect(query.userContext.filterQueries.isEmpty)
        let legacy = CSSearchQuery(queryString: "false", attributes: nil)
        #expect(legacy.context.fetchAttributes.isEmpty)
        for request: CSSearchQuery in [query, legacy] {
            let result: (any Error)? = await withCheckedContinuation { continuation in
                request.completionHandler = { continuation.resume(returning: $0) }
                request.start()
            }
            #expect(result == nil)
            #expect(request.foundItemCount == 0)
        }
        #expect(query.foundSuggestionCount == 0)
    }
}
