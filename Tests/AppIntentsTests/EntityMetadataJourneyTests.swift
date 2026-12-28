@testable import AppIntents
import CoreLocation
import Foundation
import Testing

private struct LibrarySettings: UniqueAppEntity {
    typealias ID = String
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Library Settings"
    static let defaultQuery = UniqueAppEntityProvider<LibrarySettings> { LibrarySettings() }
}

private struct BookRoute: AppIntent {
    static let title: LocalizedStringResource = "Read a Book"
    @Parameter(title: "Shelf") var shelf: String
    @Parameter(title: "Page", default: 1) var page: Int
    func perform() async throws -> some IntentResult { .result() }
}

private struct RouteChoices: DynamicOptionsProvider {
    var shelves = ["Recent", "Saved"]
    init() {}
    init(_ values: [String]) { shelves = values }
    func results() async throws -> [String] { shelves }
}

@Suite struct EntityMetadataJourneyTests {
    @Test func activityAndFileReferencesKeepEscapedIdentifiers() async throws {
        typealias Key = SyncableEntityIdentifier<String, String>
        let local = Key(local: "line\nnext", stable: "+id/%/?")
        let same = Key(id: "shelf")
        for id in [local, same] {
            let restored = try #require(Key.entityIdentifier(for: id.entityIdentifierString))
            #expect(Set([id, restored]).count == 1)
            #expect(restored.local == id.local && restored.stable == id.stable)
        }
        #expect(Key.entityIdentifier(for: "plain") == nil)
        #expect(Key.entityIdentifier(for: "no-prefix\n+stable") == nil)
        let draft = FileEntityIdentifier.draft(identifier: "shelf/1")
        let url = URL(fileURLWithPath: "/tmp/catalog/../reading list")
        let file = try FileEntityIdentifier.file(url: url)
        #expect(draft.isDraft && draft.draftIdentifier == "shelf/1" && !file.isDraft)
        #expect(try await draft.fileURL == nil)
        #expect(try await file.fileURL == url.standardizedFileURL)
        for ref in [draft, file] {
            #expect(FileEntityIdentifier.entityIdentifier(for: ref.entityIdentifierString) == ref)
        }
        #expect(FileEntityIdentifier.entityIdentifier(for: "missing") == nil)
        let remote = try #require(URL(string: "https://example.org/file"))
        #expect(throws: CocoaError.self) { try FileEntityIdentifier.file(url: remote) }
        let entity = EntityIdentifier(for: BookEntity.self, identifier: "shelf/1")
        let activity = NSUserActivity(activityType: "reading")
        activity.appEntityIdentifier = EntityIdentifier(activityIdentifier: entity.description)
        let recovered = try #require(activity.appEntityIdentifier)
        #expect(recovered.identifier == "shelf/1" && Set([entity, recovered]).count == 1)
        activity.appEntityIdentifier = nil
        #expect(activity.appEntityIdentifier == nil)
        #expect(EntityIdentifier(activityIdentifier: "unknown/1") == nil)
        #expect(EntityIdentifier(activityIdentifier: "incomplete") == nil)
        #expect(Float.entityIdentifier(for: Float(2.5).entityIdentifierString) == 2.5)
    }

    @Test func combineKnownAndFetchedBooksInRequestedOrder() async throws {
        let books = BookQuery.catalog
        var selected = EntityCollection<BookEntity>(entities: [books[2]])
        selected.append("b1")
        selected.append(contentsOf: [books[1]])
        selected.append(contentsOf: ["absent", "b3"])
        #expect(selected.contains(books[0]) && selected.contains("b2"))
        #expect(!selected.isEmpty && selected.count == 5)
        let resolved = try await selected.resolvedEntities()
        #expect(resolved.map(\.id) == ["b3", "b1", "b2", "b3"])
        selected.remove(books[2])
        selected.remove("absent")
        let expected: EntityCollection<BookEntity> = ["b1", "b2"]
        #expect(Array(selected) == ["b1", "b2"] && Set([selected, expected]).count == 1)
        let criteria = EntityCollectionSearchCriteria(entities: selected)
        #expect(criteria.entities == expected)
        let id = EntityIdentifier(for: books[1])
        #expect(id.identifier == "b2")
    }

    @Test func uniqueSettingsAreSuggestedAndFoundByIdentifier() async throws {
        let provider = LibrarySettings.defaultQuery
        let settings = try await provider.uniqueEntity()
        let all = try await provider.allEntities()
        let suggestions = try await provider.suggestedEntities()
        let unknown = try await provider.entities(for: ["missing"])
        let matches = try await provider.entities(for: [settings.id, settings.id])
        #expect(unknown.isEmpty && matches.map(\.id) == [settings.id])
        #expect(all.map(\.id) == [settings.id] && suggestions.map(\.id) == [settings.id])
        #expect(String(localized: settings.displayRepresentation.title) == "Library Settings")
        await #expect(throws: AppIntentError.self) { try await UniqueAppEntityProvider<LibrarySettings>().uniqueEntity() }
    }

    @Test func shortcutChoiceBecomesAnEscapedRoute() async throws {
        typealias Field = IntentParameter<String>
        typealias Path = KeyPath<BookRoute, Field>
        typealias Presentation = AppShortcutParameterPresentation<BookRoute, String, Field, Path>
        let path: Path = \BookRoute.$shelf
        let presentation = Presentation(for: path, summary: .init("Read from \(path)")) {
            AppShortcutOptionsCollection(RouteChoices(), title: "Library")
            AppShortcutOptionsCollection(RouteChoices(["Arts & Music/2027"]), title: "Shared", systemImageName: "folder")
        }
        let options = try #require(presentation.optionsCollections as? [AppShortcutOptionsCollection<RouteChoices>])
        try #require(options.count == 2)
        #expect(options[1].systemImageName == "folder" && String(localized: options[0].title) == "Library")
        #expect(presentation.summary.summaryString.format == "Read from ${0}")
        let choices = try await options[1].dynamicOptionsProvider.results()
        let page: KeyPath<BookRoute, IntentParameter<Int>> = \BookRoute.$page
        let route: IntentURLRepresentation<BookRoute> = "https://example.org/\(path)?page=\(page)"
        let intent = BookRoute()
        #expect(await route.url(for: intent) == nil)
        intent[keyPath: presentation.keyPath].wrappedValue = try #require(choices.first)
        let link = await route.url(for: intent)
        #expect(link?.absoluteString == "https://example.org/Arts%20%26%20Music%2F2027?page=1")
        #expect(link?.urlRepresentationParameter == link?.absoluteString)
        #expect(intent.page.urlRepresentationParameter == "1")
        #expect(intent.shelf.urlRepresentationParameter == "Arts & Music/2027")
        let title: KeyPath<BookEntity, EntityProperty<String>> = \BookEntity.$title
        let bookRoute: EntityURLRepresentation<BookEntity> = "https://example.org/book/\(.id)/\(title)"
        let detail = await bookRoute.url(for: BookQuery.catalog[0])
        #expect(detail?.absoluteString == "https://example.org/book/b1/Gardens")
    }
}
