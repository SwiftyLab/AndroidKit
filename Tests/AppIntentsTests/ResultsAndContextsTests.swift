// Results with action buttons and snippet intents, negative phrases, entity contexts, the plain EntityProperty
// initializers and their coding, Spotlight's related entities and reindexing, and system values' display.

@testable import AppIntents
import CoreLocation
@testable import CoreSpotlight
import Foundation
import SwiftUI
import Testing

private struct PingIntent: AppIntent {
    static let title: LocalizedStringResource = "Ping"
    func perform() async throws -> some IntentResult { .result() }
}

private struct QuietSnippetIntent: SnippetIntent {
    static let title: LocalizedStringResource = "Quiet"
    func perform() async throws -> some IntentResult & ShowsSnippetView { .result() }
}

private struct ArchiveIntent: AppIntent {
    static let title: LocalizedStringResource = "Archive"

    func perform() async throws -> some IntentResult & OpensIntent {
        // The plain `opensIntent:` form, which the defaulted snippet forms mustn't make ambiguous.
        .result(opensIntent: PingIntent())
    }
}

private struct ShelfIndexQuery: IndexedEntityQuery, EnumerableEntityQuery {
    func entities(for identifiers: [String]) async throws -> [PlankEntity] { [] }
    func allEntities() async throws -> [PlankEntity] { [PlankEntity(id: "p1"), PlankEntity(id: "p2")] }
    func reindexEntities(for identifiers: [String], indexDescription: CSSearchableIndexDescription) async throws {}
}

private struct PlankEntity: AppEntity, IndexedEntity {
    static let defaultQuery = ShelfIndexQuery()
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Plank"
    let id: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(id)") }
}

private struct NoteQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [NoteEntity] { [] }
}

private struct NoteEntity: AppEntity {
    static let defaultQuery = NoteQuery()
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Note"
    let id: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(id)") }
    var words = 3
}

private struct Snapshot: Codable {
    var count = EntityProperty<Int>(title: "Count")
    var label = EntityProperty<String?>(title: "Label")
}

@Suite struct ResultsAndContextsTests {
    @Test func actionButtonResultsKeepTheIntentAndActivity() {
        let plain: IntentResultContainer<Never, Never, Never, Never> = .result(actionButtonIntent: PingIntent())
        #expect(plain.actionButtonIntent is PingIntent)
        #expect(plain.activityIdentifier == nil)
        let full: IntentResultContainer<Int, Never, Never, IntentDialog> =
            .result(value: 4, actionButtonIntent: PingIntent(), activityIdentifier: "activity-1", dialog: "Done")
        #expect(full.value == 4)
        #expect(full.activityIdentifier == "activity-1")
        #expect(full.dialog != nil)
        #expect(full.actionButtonIntent is PingIntent)
    }

    @Test func snippetResultsDefaultToTheEmptySnippet() async throws {
        let opened: IntentResultContainer<Never, Never, _SnippetIntentContainer, Never> = .result(opensIntent: PingIntent())
        #expect(opened.nextIntent is PingIntent)
        #expect(opened.snippetIntent?.intent is EmptySnippetIntent)
        let given: IntentResultContainer<Int, Never, _SnippetIntentContainer, IntentDialog> =
            .result(value: 2, opensIntent: PingIntent(), dialog: "Two", snippetIntent: QuietSnippetIntent())
        #expect(given.snippetIntent?.intent is QuietSnippetIntent)
        let result = try await ArchiveIntent().perform()
        #expect((result as? IntentResultContainer<Never, Never, Never, Never>)?.nextIntent is PingIntent)
    }

    @Test func negativePhrasesKeepTheirText() {
        let phrase: NegativeAppShortcutPhrase = "Stop \(.applicationName) now"
        #expect(phrase.format == "Stop ${applicationName} now")
        #expect(NegativeAppShortcutPhrase("plain").format == "plain")
        #expect(NegativeAppShortcutPhrases(phrases: [phrase]).phrases.count == 1)
        struct Provider: AppShortcutsProvider {
            static var appShortcuts: [AppShortcut] {}
        }
        #expect(Provider.negativePhrases.phrases.isEmpty)
    }

    @Test func entityContextsCompare() {
        #expect(AppEntityContext.audio(.nowPlaying) == .audio(.nowPlaying))
        #expect(Set([AudioContext.nowPlaying, .nowPlaying]).count == 1)
    }

    @Test func plainPropertyInitializersTakeTheirTitle() {
        let named = EntityProperty<Int>(identifier: "wordCount", getter: \NoteEntity.words)
        #expect(String(localized: named.title) == "Word Count")
        let titled = EntityProperty<Int>(identifier: "wordCount", title: "Words", getSetter: \NoteEntity.words)
        #expect(String(localized: titled.title) == "Words")
        let indexed = EntityProperty<String>(identifier: "name", title: "Name", indexingKey: \.displayName)
        #expect(indexed.indexingKey == \CSSearchableItemAttributeSet.displayName)
        let key = CSCustomAttributeKey(keyName: "shade")!
        #expect(String(localized: EntityProperty<String>(title: "Shade", customIndexingKey: key).title) == "Shade")
    }

    @Test func propertiesCodeTheirValues() throws {
        let snapshot = Snapshot()
        snapshot.count.wrappedValue = 7
        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(Snapshot.self, from: data)
        #expect(decoded.count.wrappedValue == 7)
        #expect(decoded.label.wrappedValue == nil)
    }

    @Test func relatedEntityIdentifierRoundTrips() {
        let entity = PlankEntity(id: "p9")
        let item = CSSearchableItem(appEntity: entity)
        #expect(item.relatedAppEntityIdentifier == nil)
        item.associateAppEntity(entity)
        #expect(item.relatedAppEntityIdentifier == EntityIdentifier(for: entity))
        item.relatedAppEntityIdentifier = nil
        #expect(item.attributeSet.relatedAppEntityIdentifier == nil)
    }

    @Test func reindexingIndexesEveryEntity() async throws {
        try await ShelfIndexQuery().reindexAllEntities(indexDescription: CSSearchableIndexDescription(protectionClass: nil))
        try await CSSearchableIndex.default().deleteAppEntities(ofType: PlankEntity.self)
    }

    @Test func systemValuesDescribeThemselves() {
        #expect(String(localized: Duration.seconds(65).displayRepresentation.title).contains("1"))
        #expect(String(localized: Duration.typeDisplayRepresentation.name) == "Duration")
        let placemark = CLPlacemark(location: CLLocation(latitude: 1, longitude: 2), name: "Pier")
        #expect(String(localized: placemark.displayRepresentation.title) == "Pier")
    }

    @Test func peopleTransferAsThemselves() async throws {
        let person = IntentPerson(identifier: .unknown, name: .unknown, handle: nil)
        let representation: IntentPerson.Representation = IntentPerson.transferRepresentation
        #expect(try await representation.exportedValue(of: person) == person)
    }
}
