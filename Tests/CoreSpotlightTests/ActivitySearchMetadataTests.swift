@testable import CoreSpotlight
import Foundation
import Testing

@Suite struct ActivitySearchMetadataTests {
    @Test func malformedFilterYieldsNoSuggestionCallback() {
        let context = CSUserQueryContext()
        context.maxSuggestionCount = 5
        context.filterQueries = ["title =="]
        let query = CSUserQuery(userQueryString: "map", userQueryContext: context)
        query.foundSuggestionsHandler = { _ in Issue.record("Unexpected suggestions for malformed filter") }
        #expect(throws: (any Error).self) { try query.evaluateSuggestions() }
        query.reportExtras()
        #expect(query.foundSuggestionCount == 0)
    }

    @Test func activitiesRetainIndependentSearchableMetadataAsPeersExpire() throws {
        let first = NSUserActivity(activityType: "local.notes")
        let attributes = CSSearchableItemAttributeSet()
        attributes.contentType = nil
        attributes.title = "Autumn"
        attributes.keywords = ["maple", "fern"]
        first.contentAttributeSet = attributes
        weak var released: NSUserActivity?
        do {
            let transient = NSUserActivity(activityType: "local.notes")
            released = transient
            attributes.title = "Spring"
            transient.contentAttributeSet = attributes
            #expect(transient.contentAttributeSet?.title == "Spring")
        }
        #expect(released == nil)
        let second = NSUserActivity(activityType: "local.notes")
        attributes.title = "Winter"
        attributes.keywords = ["pine"]
        second.contentAttributeSet = attributes
        let snapshot = try #require(first.contentAttributeSet)
        #expect(snapshot.title == "Autumn")
        #expect(second.contentAttributeSet?.title == "Winter")
        let item = CSSearchableItem(uniqueIdentifier: "note", domainIdentifier: "seasons", attributeSet: snapshot)
        let contains = try #require(SpotlightQuery.parse(#"keywords == "MAP*"c"#))
        let excludes = try #require(SpotlightQuery.parse(#"keywords != "fern""#))
        #expect(contains.matches(item) && !excludes.matches(item))
        first.contentAttributeSet = nil
        #expect(first.contentAttributeSet == nil && second.contentAttributeSet != nil)
        second.contentAttributeSet = nil
    }

    @Test func clientStateWithoutItemsSurvivesTheFirstIndexUpdate() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: path) }
        let token = Data([0x0a, 0xb2])
        let data = try PropertyListSerialization.data(fromPropertyList: ["clientStates": ["papers": token]], format: .binary, options: 0)
        try data.write(to: path)
        let store = SpotlightStore()
        store.fileURL = path
        #expect(store.snapshot().isEmpty)
        #expect(store.clientState("papers") == token)
        let attributes = CSSearchableItemAttributeSet()
        attributes.title = "Cyan"
        let tags = try #require(CSCustomAttributeKey(keyName: "palette"))
        attributes.setValue(NSArray(array: ["cool", "primary"]), forCustomKey: tags)
        let item = CSSearchableItem(uniqueIdentifier: "cyan", domainIdentifier: "papers", attributeSet: attributes)
        store.apply([.index([item])], protectionClass: .complete, clientState: nil)
        let reader = SpotlightStore()
        reader.fileURL = path
        let loaded = try #require(reader.snapshot().first?.record.item)
        #expect(reader.clientState("papers") == token)
        let colors = try #require(loaded.attributeSet.value(forCustomKey: tags) as? NSArray)
        #expect(colors.isEqual(to: ["cool", "primary"]))
    }
}
