@testable import CoreSpotlight
import Foundation
import Testing

extension SearchableIndexTests {
    @Suite struct IndexRecoveryJourneyTests {
        @Test func staleResetCannotEraseAPublishedItem() async throws {
            let index = CSSearchableIndex(name: "recovery", protectionClass: .complete)
            let attributes = CSSearchableItemAttributeSet(contentType: .text)
            attributes.title = "Lemon orchard"
            let item = CSSearchableItem(uniqueIdentifier: "orchard", domainIdentifier: "recovery", attributeSet: attributes)
            let published = Data([1, 2])
            index.beginBatch()
            try await index.indexSearchableItems([item])
            let commitError: (any Error)? = await withCheckedContinuation { continuation in
                index.endBatch(withClientState: published) { continuation.resume(returning: $0) }
            }
            try #require(commitError == nil)

            // Queue the reset inside a batch with a stale token. It must never reach the shared index.
            index.beginBatch()
            try await index.deleteAllSearchableItems()
            await #expect(throws: CSIndexError(.mismatchedClientState)) {
                try await index.endIndexBatch(expectedClientState: Data([1]), newClientState: Data([3]))
            }
            let current: Data? = try await withCheckedThrowingContinuation { continuation in
                index.fetchLastClientState { state, error in
                    if let error { continuation.resume(throwing: error) }
                    else { continuation.resume(returning: state) }
                }
            }
            #expect(current == published)
            CSUserQuery.prepare()
            CSUserQuery.prepareProtectionClasses([index.protectionClass])
            let context = CSUserQueryContext()
            context.filterQueries = ["domainIdentifier == \"recovery\""]
            let query = CSUserQuery(userQueryString: "orchard", userQueryContext: context)
            query.cancel()
            let failure: (any Error)? = await withCheckedContinuation { continuation in
                query.completionHandler = { continuation.resume(returning: $0) }
                query.start()
            }
            #expect((failure as? CSSearchQueryError)?.code == .cancelled)
            #expect(query.foundItemCount == 0 && query.foundSuggestionCount == 0)
            var ids: [String] = []
            let retry = CSUserQuery(userQueryString: "orchard", userQueryContext: context)
            for try await response in retry.responses {
                if case .item(let match) = response { ids.append(match.id) }
            }
            #expect(ids == [item.uniqueIdentifier])
            try await index.deleteSearchableItems(withIdentifiers: ids)
        }

        @Test func delegateWithoutContentProviderReturnsNoFilesOrItems() async throws {
            let index = CSSearchableIndex(name: "offline")
            let handler = ReindexHandler()
            index.indexDelegate = handler
            handler.searchableIndexDidThrottle(index)
            handler.searchableIndexDidFinishThrottle(index)
            handler.searchableItemsDidUpdate([])
            #expect(throws: CSIndexError(.indexingUnsupported)) {
                _ = try handler.fileURL(for: index, itemIdentifier: "draft", typeIdentifier: "public.text", inPlace: true)
            }
            let ids = ["draft"]
            let unconstrained: [CSSearchableItem] = await withCheckedContinuation { continuation in
                handler.searchableItems(forIdentifiers: ids) { continuation.resume(returning: $0) }
            }
            let protected: [CSSearchableItem] = await withCheckedContinuation { continuation in
                handler.searchableItems(forIdentifiers: ids, protectionClass: .complete) {
                    continuation.resume(returning: $0)
                }
            }
            let asyncItems = await handler.searchableItems(forIdentifiers: ids, protectionClass: .complete)
            #expect(unconstrained.isEmpty && protected.isEmpty && asyncItems.isEmpty)
        }

        @Test func archiveKeepsTheIndexProtectionClass() throws {
            let description = CSSearchableIndexDescription(protectionClass: .complete)
            #expect(CSSearchableIndexDescription.supportsSecureCoding)
            let copy = try #require(description.copy(with: nil) as? CSSearchableIndexDescription)
            let data = try NSKeyedArchiver.archivedData(withRootObject: copy, requiringSecureCoding: true)
            let decoded = try NSKeyedUnarchiver.unarchiveTopLevelObjectWithData(data) as? CSSearchableIndexDescription
            let restored = try #require(decoded)
            let protection = try #require(restored.protectionClass)
            #expect(protection.rawValue == FileProtectionType.complete.rawValue)
        }

        @Test func callersCanGroupFailuresWithoutLosingTheirDetails() {
            let details = [NSLocalizedDescriptionKey: "Unable to read index", "document": "draft"]
            let indexCodes = [CSIndexError.unknownError, CSIndexError.indexUnavailableError, CSIndexError.invalidItemError,
                              CSIndexError.invalidClientStateError, CSIndexError.remoteConnectionError, CSIndexError.quotaExceeded,
                              CSIndexError.indexingUnsupported, CSIndexError.mismatchedClientState]
            #expect(indexCodes.map(\.rawValue) == [-1, -1000, -1001, -1002, -1003, -1004, -1005, -1006])
            for code in indexCodes {
                let error = CSIndexError(code, userInfo: details)
                let bridged = error as NSError
                #expect(bridged.domain == CSIndexErrorDomain && bridged.code == code.rawValue)
                #expect(CSIndexError.errorDomain == bridged.domain && error.errorCode == bridged.code)
                #expect(error.errorUserInfo as? [String: String] == details)
                #expect(error.userInfo["document"] as? String == "draft")
                #expect(error.localizedDescription == details[NSLocalizedDescriptionKey])
                #expect(Set([error, CSIndexError(_nsError: error._nsError)]).count == 1)
            }
            let queryCodes = [CSSearchQueryError.unknown, CSSearchQueryError.indexUnreachable,
                              CSSearchQueryError.invalidQuery, CSSearchQueryError.cancelled]
            #expect(queryCodes.map(\.rawValue) == [-2000, -2001, -2002, -2003])
            for code in queryCodes {
                let error = CSSearchQueryError(code, userInfo: details)
                let bridged = error as NSError
                #expect(bridged.domain == CSSearchQueryErrorDomain && bridged.code == code.rawValue)
                #expect(CSSearchQueryError.errorDomain == bridged.domain && error.errorCode == bridged.code)
                #expect(error.errorUserInfo as? [String: String] == details)
                #expect(error.userInfo["document"] as? String == "draft")
                #expect(error.localizedDescription == details[NSLocalizedDescriptionKey])
                #expect(Set([error, CSSearchQueryError(_nsError: error._nsError)]).count == 1)
            }
        }
    }
}
