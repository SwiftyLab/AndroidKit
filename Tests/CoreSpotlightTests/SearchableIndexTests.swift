// The app's Spotlight index on Android: items are kept and found by CSSearchQuery and CSUserQuery. All test targets
// run in one process and share the index, so the suite is serialized and each test uses its own domain.

import CoreSpotlight
import Foundation
import Testing

final class ReindexHandler: NSObject, CSSearchableIndexDelegate {
    func searchableIndex(
        _ searchableIndex: CSSearchableIndex,
        reindexAllSearchableItemsWithAcknowledgementHandler acknowledgementHandler: @escaping () -> Void
    ) {
        acknowledgementHandler()
    }

    func searchableIndex(
        _ searchableIndex: CSSearchableIndex, reindexSearchableItemsWithIdentifiers identifiers: [String],
        acknowledgementHandler: @escaping () -> Void
    ) {
        acknowledgementHandler()
    }
}

private func item(
    _ id: String, domain: String, title: String, keywords: [String] = [], rating: Int? = nil
) -> CSSearchableItem {
    let attributes = CSSearchableItemAttributeSet(contentType: .content)
    attributes.title = title
    attributes.keywords = keywords
    attributes.contentDescription = "About \(title)"
    attributes.rating = rating.map { NSNumber(value: $0) }
    attributes.startDate = Date(timeIntervalSince1970: 0)
    return CSSearchableItem(uniqueIdentifier: id, domainIdentifier: domain, attributeSet: attributes)
}

/// The identifiers a query finds, in order, through its handlers.
private func run(_ query: CSSearchQuery) async throws -> [String] {
    try await withCheckedThrowingContinuation { continuation in
        let lock = NSLock()
        nonisolated(unsafe) var found: [String] = []
        query.foundItemsHandler = { items in lock.withLock { found += items.map(\.uniqueIdentifier) } }
        query.completionHandler = { error in
            if let error { continuation.resume(throwing: error) } else {
                continuation.resume(returning: lock.withLock { found })
            }
        }
        query.start()
    }
}

@Suite(.serialized) struct SearchableIndexTests {
    @Test func completionHandlersSucceed() async {
        let index = CSSearchableIndex.default()
        #expect(CSSearchableIndex.isIndexingAvailable())
        let errors: [(any Error)?] = await withCheckedContinuation { continuation in
            let lock = NSLock()
            nonisolated(unsafe) var errors: [(any Error)?] = []
            let group = DispatchGroup()
            let record: @Sendable ((any Error)?) -> Void = { error in
                lock.withLock { errors.append(error) }
                group.leave()
            }
            for _ in 0..<3 { group.enter() }
            index.indexSearchableItems([item("a", domain: "handlers", title: "A")], completionHandler: record)
            index.deleteSearchableItems(withIdentifiers: ["a"], completionHandler: record)
            index.deleteSearchableItems(withDomainIdentifiers: ["handlers"], completionHandler: record)
            group.notify(queue: .global()) { continuation.resume(returning: lock.withLock { errors }) }
        }
        #expect(errors.count == 3)
        #expect(errors.allSatisfy { $0 == nil })
    }

    @Test func indexedItemsAreFound() async throws {
        let index = CSSearchableIndex(name: "found", protectionClass: .complete)
        #expect(index.protectionClass == .complete)
        #expect(CSSearchableIndex(name: "plain").protectionClass == .completeUntilFirstUserAuthentication)
        try await index.indexSearchableItems([
            item("f1", domain: "found", title: "Harbor walk", keywords: ["sea"], rating: 4),
            item("f2", domain: "found", title: "Mountain café", keywords: ["coffee"], rating: 2),
            item("f3", domain: "found.sub", title: "Harbour lights", rating: 5),
        ])
        let context = CSSearchQueryContext()
        context.fetchAttributes = ["title", "rating"]
        context.filterQueries = ["domainIdentifier == \"found*\""]
        let query = CSSearchQuery(queryString: "title == \"harb*\"c", queryContext: context)
        #expect(try await run(query).sorted() == ["f1", "f3"])
        #expect(query.foundItemCount == 2)

        let accents = CSSearchQuery(queryString: "title == \"*cafe\"cd", queryContext: context)
        #expect(try await run(accents) == ["f2"])
        let words = CSSearchQuery(queryString: "contentDescription == \"lights\"wc", queryContext: context)
        #expect(try await run(words) == ["f3"])
        let range = CSSearchQuery(queryString: "InRange(rating, 4, 5) && !(keywords == \"sea\")", queryContext: context)
        #expect(try await run(range) == ["f3"])
        let either = CSSearchQuery(queryString: "rating < 3 || keywords == \"sea\"", queryContext: context)
        #expect(try await run(either).sorted() == ["f1", "f2"])
        let dates = CSSearchQuery(
            queryString: "startDate < $time.now && startDate == $time.iso(1970-01-01T00:00:00Z)", queryContext: context
        )
        #expect(try await run(dates).count == 3)

        // Results carry only the fetched attributes.
        var results: [CSSearchQuery.Results.Item] = []
        for try await result in CSSearchQuery(queryString: "kMDItemTitle == \"Harbor*\"", queryContext: context).results {
            results.append(result)
        }
        #expect(results.map(\.id) == ["f1"])
        #expect(results.first?.item.attributeSet.title == "Harbor walk")
        #expect(results.first?.item.attributeSet.rating == 4)
        #expect(results.first?.item.attributeSet.keywords == nil)

        // Deleting a domain deletes its subdomains too.
        try await index.deleteSearchableItems(withDomainIdentifiers: ["found"])
        #expect(try await run(CSSearchQuery(queryString: "true", queryContext: context)).isEmpty)
    }

    @Test func invalidAndCancelledQueries() async throws {
        await #expect(throws: CSSearchQueryError.self) {
            _ = try await run(CSSearchQuery(queryString: "title == ", queryContext: nil))
        }
        do {
            _ = try await run(CSSearchQuery(queryString: "((", queryContext: nil))
            Issue.record("An invalid query succeeded")
        } catch CSSearchQueryError.invalidQuery {}
        let cancelled = CSSearchQuery(queryString: "true", queryContext: nil)
        cancelled.cancel()
        #expect(cancelled.isCancelled)
        await #expect(throws: CSSearchQueryError(.cancelled)) { _ = try await run(cancelled) }
        let error: any Error = NSError(domain: CSSearchQueryErrorDomain, code: -2002)
        #expect((error as? CSSearchQueryError)?.code == .invalidQuery)
    }

    @Test func updatesMergeAndExpiredItemsGo() async throws {
        let index = CSSearchableIndex(name: "updates")
        try await index.indexSearchableItems([item("u1", domain: "updates", title: "Draft", keywords: ["one"])])
        let attributes = CSSearchableItemAttributeSet(contentType: .content)
        attributes.title = "Final"
        let update = CSSearchableItem(uniqueIdentifier: "u1", domainIdentifier: "updates", attributeSet: attributes)
        update.isUpdate = true
        let old = item("u2", domain: "updates", title: "Old")
        old.expirationDate = Date(timeIntervalSinceNow: -1)
        try await index.indexSearchableItems([update, old])
        let context = CSSearchQueryContext()
        context.fetchAttributes = ["title", "keywords"]
        var found: [CSSearchableItem] = []
        for try await result in CSSearchQuery(queryString: "domainIdentifier == \"updates\"", queryContext: context)
            .results
        {
            found.append(result.item)
        }
        #expect(found.map(\.uniqueIdentifier) == ["u1"])
        #expect(found.first?.attributeSet.title == "Final")
        #expect(found.first?.attributeSet.keywords == ["one"])
        try await index.deleteSearchableItems(withIdentifiers: ["u1"])
    }

    @Test func batchesKeepClientState() async throws {
        let index = CSSearchableIndex(name: "batches")
        let inDomain = "domainIdentifier == \"batches\""
        index.beginIndexBatch()
        index.indexSearchableItems([item("b1", domain: "batches", title: "Batched")], completionHandler: nil)
        // Not applied before the batch ends.
        #expect(try await run(CSSearchQuery(queryString: inDomain, queryContext: nil)).isEmpty)
        try await index.endIndexBatch(withClientState: Data([1]))
        #expect(try await run(CSSearchQuery(queryString: inDomain, queryContext: nil)) == ["b1"])
        #expect(try await index.fetchLastClientState() == Data([1]))

        index.beginBatch()
        index.deleteSearchableItems(withIdentifiers: ["b1"], completionHandler: nil)
        await #expect(throws: CSIndexError(.mismatchedClientState)) {
            try await index.endIndexBatch(expectedClientState: Data([9]), newClientState: Data([2]))
        }
        #expect(try await index.fetchLastClientState() == Data([1]))
        index.beginIndexBatch()
        index.deleteSearchableItems(withIdentifiers: ["b1"], completionHandler: nil)
        try await index.endIndexBatch(expectedClientState: Data([1]), newClientState: Data([2]))
        #expect(try await index.fetchLastClientState() == Data([2]))
        #expect(try await run(CSSearchQuery(queryString: inDomain, queryContext: nil)).isEmpty)
        // Ending a batch that wasn't begun fails.
        await #expect(throws: CSIndexError(.invalidClientStateError)) {
            try await index.endBatch(withClientState: Data())
        }
    }

    @Test func userQueriesRankAndSuggest() async throws {
        let index = CSSearchableIndex(name: "user")
        try await index.indexSearchableItems([
            item("q1", domain: "user", title: "Garden party", keywords: ["outdoor"]),
            item("q2", domain: "user", title: "Board games", keywords: ["garden"]),
            item("q3", domain: "user", title: "Gardening tips"),
            item("q4", domain: "user", title: "Dinner"),
        ])
        let context = CSUserQueryContext()
        context.enableRankedResults = true
        context.maxSuggestionCount = 2
        context.fetchAttributes = ["title"]
        context.filterQueries = ["domainIdentifier == \"user\""]
        let query = CSUserQuery(userQueryString: "GARD", userQueryContext: context)
        let lock = NSLock()
        nonisolated(unsafe) var suggestions: [String] = []
        query.foundSuggestionsHandler = { found in lock.withLock { suggestions = found.map(\.description) } }
        let ids = try await run(query)
        // Titles outrank keywords.
        #expect(ids.count == 3)
        #expect(ids.last == "q2")
        #expect(lock.withLock { suggestions }.count == 2)
        #expect(query.foundSuggestionCount == 2)

        var responses: [CSUserQuery.Responses.Response] = []
        for try await response in CSUserQuery(userQueryString: "garden party", userQueryContext: context).responses {
            responses.append(response)
        }
        guard case .suggestion(let suggestion) = responses.first else {
            Issue.record("No suggestion first")
            return
        }
        #expect(String(suggestion.suggestion.localizedAttributedSuggestion.characters) == "Garden party")
        #expect(responses.compactMap { if case .item(let item) = $0 { item.id } else { nil } } == ["q1"])

        // Picking an item ranks it higher next time.
        let picked = CSUserQuery(userQueryString: "gard", userQueryContext: context)
        var items: [CSUserQuery.Item] = []
        for try await response in picked.responses { if case .item(let item) = response { items.append(item) } }
        let board = try #require(items.first { $0.id == "q2" })
        for _ in 0..<30 { picked.userEngaged(board, visibleItems: items, interaction: .select) }
        #expect(try await run(CSUserQuery(userQueryString: "gard", userQueryContext: context)).first == "q2")
        try await index.deleteSearchableItems(withDomainIdentifiers: ["user"])
    }

    @Test func attributeSetsKeepEveryAttribute() throws {
        let attributes = CSSearchableItemAttributeSet(contentType: .image)
        attributes.album = "Holiday"
        attributes.pixelWidth = 640
        attributes.authors = [CSPerson(displayName: "Sam", handles: ["sam@example.com"], handleIdentifier: "email")]
        attributes.importantDates = [Date(timeIntervalSince1970: 5)]
        attributes.actionIdentifiers = ["call"]
        attributes.sharedItemContentType = .png
        #expect(attributes.contentType == "public.image")
        #expect(attributes.likelyJunk == false)
        #expect(attributes.isPriority == nil)
        let key = try #require(
            CSCustomAttributeKey(
                keyName: "mood", searchable: true, searchableByDefault: true, unique: false, multiValued: false
            )
        )
        #expect(CSCustomAttributeKey(keyName: "kMDItemTitle") == nil)
        #expect(CSCustomAttributeKey(keyName: "has space") == nil)
        attributes.setValue("calm" as NSString, forCustomKey: key)
        #expect((attributes.value(forCustomKey: key) as? NSString) == "calm")

        let copy = try #require(attributes.copy() as? CSSearchableItemAttributeSet)
        copy.album = "Changed"
        #expect(attributes.album == "Holiday")
        #expect(copy.authors?.first?.handles == ["sam@example.com"])
        #expect(copy.pixelWidth == 640)
        #expect(copy.actionIdentifiers == ["call"])
    }

    @Test func customAttributesAreSearchable() async throws {
        let key = try #require(CSCustomAttributeKey(keyName: "mood"))
        let attributes = CSSearchableItemAttributeSet(contentType: .content)
        attributes.title = "Evening"
        attributes.setValue("calm" as NSString, forCustomKey: key)
        let index = CSSearchableIndex(name: "custom")
        try await index.indexSearchableItems([
            CSSearchableItem(uniqueIdentifier: "c1", domainIdentifier: "custom", attributeSet: attributes),
        ])
        #expect(try await run(CSSearchQuery(queryString: "mood == \"cal*\"", queryContext: nil)) == ["c1"])
        try await index.deleteSearchableItems(withDomainIdentifiers: ["custom"])
    }

    @Test func activitiesKeepAttributeSets() {
        let activity = NSUserActivity(activityType: "sample.view")
        let attributes = CSSearchableItemAttributeSet(contentType: .text)
        attributes.title = "Viewed"
        activity.contentAttributeSet = attributes
        attributes.title = "Changed later"
        #expect(activity.contentAttributeSet?.title == "Viewed")
        #expect(NSUserActivity(activityType: "other").contentAttributeSet == nil)
    }

    @Test func delegateIsKeptWeaklyAndHasDefaults() async {
        let index = CSSearchableIndex(name: "delegate")
        var handler: ReindexHandler? = ReindexHandler()
        index.indexDelegate = handler
        #expect(index.indexDelegate === handler)
        handler?.searchableIndexDidThrottle(index)
        #expect(throws: CSIndexError.self) {
            _ = try handler?.data(for: index, itemIdentifier: "a", typeIdentifier: "public.data")
        }
        #expect(await handler?.searchableItems(forIdentifiers: ["a"]).isEmpty == true)
        handler = nil
        #expect(index.indexDelegate == nil)
    }

    @Test func itemsKeepTheirMetadata() {
        let item = item("c", domain: "samples", title: "Item c")
        #expect(item.uniqueIdentifier == "c")
        #expect(item.domainIdentifier == "samples")
        #expect(item.attributeSet.title == "Item c")
        #expect(item.attributeSet.contentType == "public.content")
        #expect(item.expirationDate > Date())
        let expiry = Date(timeIntervalSince1970: 100)
        item.expirationDate = expiry
        #expect(item.expirationDate == expiry)
        #expect(!CSSearchableItem().uniqueIdentifier.isEmpty)
        #expect(CSSearchableItemActivityIdentifier == "kCSSearchableItemActivityIdentifier")
        item.updateListenerOptions = [.summarization, .priority]
        #expect(item.updateListenerOptions.contains(.priority))
        let error: any Error = CSIndexError(.quotaExceeded)
        #expect(CSIndexError.Code.quotaExceeded ~= error)
        #expect(SearchableItemAttribute.title.rawValue == "title")
        #expect(SearchableItemAttribute.maximumAperture.rawValue == "maxAperture")
    }
}
