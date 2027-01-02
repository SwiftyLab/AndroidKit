// Entities, enums, queries and shortcuts as apps declare them.

import AppIntents
import CoreSpotlight
import Foundation
import Testing

enum GenreEnum: String, AppEnum {
    case fiction
    case poetry
    case history

    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("Genre", comment: "A kind of book.")
    )

    static let caseDisplayRepresentations: [GenreEnum: DisplayRepresentation] = [
        .fiction: DisplayRepresentation(title: LocalizedStringResource("Fiction", comment: "A genre.")),
        .poetry: DisplayRepresentation(
            title: LocalizedStringResource("Poetry", comment: "A genre."),
            synonyms: [LocalizedStringResource("Verse", comment: "Another word for poetry.")]
        ),
        .history: DisplayRepresentation(title: "History"),
    ]
}

extension EntityProperty where Value.ValueType == String {
    /// Apps wrap the indexing initializer like this to back-deploy it.
    convenience init(fallbackIndexingKey: PartialKeyPath<CSSearchableItemAttributeSet>) {
        if #available(iOS 18.4, *) {
            self.init(indexingKey: fallbackIndexingKey)
        } else {
            self.init()
        }
    }
}

struct BookEntity: AppEntity, IndexedEntity {
    static let defaultQuery = BookQuery()
    static let typeDisplayRepresentation = TypeDisplayRepresentation("Book")

    let id: String

    @Property(fallbackIndexingKey: \.displayName)
    private(set) var title: String

    @Property(title: LocalizedStringResource("Genre", comment: "A book's genre."))
    private(set) var genre: GenreEnum?

    @Property(title: "Rating", description: "Out of five.", visibility: .internal)
    private(set) var rating: Double?

    private(set) var cover: DisplayRepresentation.Image?

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(title)",
            subtitle: genre.map { "\($0.rawValue)" },
            image: cover
        )
    }

    var attributeSet: CSSearchableItemAttributeSet {
        let attributes = defaultAttributeSet
        attributes.namedLocation = "Shelf 3"
        return attributes
    }

    init(id: String, title: String, rating: Double?, genre: GenreEnum? = nil, cover: Data? = nil) {
        self.id = id
        self.cover = cover.map { DisplayRepresentation.Image(data: $0, isTemplate: false) }
        // Wrapped properties are assigned after the plain ones.
        self.title = title
        self.genre = genre
        self.rating = rating
    }
}

struct BookQuery: EntityQuery {
    typealias Result = IntentItemCollection<BookEntity>

    static let catalog = [
        BookEntity(id: "b1", title: "Gardens", rating: 4, genre: .fiction),
        BookEntity(id: "b2", title: "Rivers", rating: nil, genre: .poetry),
        BookEntity(id: "b3", title: "Empires", rating: 3, genre: .history),
    ]

    struct Shelves {
        let recent: [BookEntity]
        let saved: [BookEntity]

        func collection() -> IntentItemCollection<BookEntity> {
            var sections: [ItemSection<BookEntity>] = []
            if !recent.isEmpty { sections.append(ItemSection("Recent", items: recent.map(IntentItem.init(_:)))) }
            if !saved.isEmpty { sections.append(ItemSection("Saved", items: saved.map(IntentItem.init(_:)))) }
            return ItemCollection(promptLabel: "Books", sections: sections)
        }
    }

    func suggestedEntities() async throws -> IntentItemCollection<BookEntity> {
        Shelves(recent: [Self.catalog[0]], saved: [Self.catalog[1], Self.catalog[2]]).collection()
    }

    func entities(for identifiers: [String]) async throws -> [BookEntity] {
        Self.catalog.filter { identifiers.contains($0.id) }
    }
}

extension BookQuery: EntityStringQuery {
    func entities(matching string: String) async throws -> IntentItemCollection<BookEntity> {
        let found = Self.catalog.filter { $0.title.localizedCaseInsensitiveContains(string) }
        return Shelves(recent: found, saved: []).collection()
    }
}

/// A query that only has entities by identifier, with the default array result.
struct ShelfQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [ShelfEntity] {
        identifiers.map { ShelfEntity(id: $0) }
    }

    func suggestedEntities() async throws -> [ShelfEntity] { [] }
}

struct ShelfEntity: AppEntity {
    static let defaultQuery = ShelfQuery()
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Shelf"
    let id: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(id)") }
}

/// A transient entity with no `@Property`: its identifier is its type's.
struct BareNoteEntity: TransientAppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Note"
    var displayRepresentation: DisplayRepresentation { "Note" }
    init() {}
}

struct ReadingListEntity: TransientAppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Reading List")

    @Property(title: "Books")
    var books: [BookEntity]

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: Self.typeDisplayRepresentation.name) }

    init() {}

    init(books: [BookEntity]) {
        self.init()
        self.books = books
    }
}

struct LibraryShortcuts: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor { .teal }

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: HoldBookIntent(),
            phrases: [
                "Hold \(\.$book) with \(.applicationName)",
                "Hold a book with \(.applicationName)",
            ],
            shortTitle: "Hold",
            systemImageName: "book"
        )
        #if canImport(Foundation)
            if #available(iOS 18, *) {
                AppShortcut(
                    intent: OpenCatalogIntent(),
                    phrases: ["Open \(.applicationName)'s catalog"],
                    shortTitle: "Catalog",
                    systemImageName: "books.vertical"
                )
            }
        #endif
    }
}

@Suite struct EntityShapeTests {
    @Test func enumCasesShowTheirTitles() {
        #expect(String(localized: GenreEnum.poetry.localizedStringResource) == "Poetry")
        #expect(GenreEnum.allCases.count == 3)
        #expect(GenreEnum.caseDisplayRepresentations[.poetry]?.synonyms.count == 1)
        #expect(String(localized: GenreEnum.typeDisplayRepresentation.name) == "Genre")
    }

    @Test func entityDisplayAndProperties() {
        let cover = Data([1, 2, 3])
        let book = BookEntity(id: "b9", title: "Tides", rating: 5, genre: .poetry, cover: cover)
        #expect(book.title == "Tides")
        #expect(book.rating == 5)
        #expect(book.displayRepresentation.image == DisplayRepresentation.Image(data: cover, isTemplate: false))
        #expect(book.displayRepresentation.subtitle.map { String(localized: $0) } == "poetry")
        #expect(String(localized: book.localizedStringResource) == "Tides")
        #expect(book.$title.indexingKey == \CSSearchableItemAttributeSet.displayName)
        #expect(book.$rating.visibility == .internal)
        #expect(BookEntity(id: "b0", title: "Plain", rating: nil).displayRepresentation.image == nil)
    }

    @Test func sectionedQueryResults() async throws {
        let suggested = try await BookQuery().suggestedEntities()
        #expect(suggested.items.map(\.title) == ["Gardens", "Rivers", "Empires"])
        #expect(suggested.sections.map { $0.items.map(\.value.title) } == [["Gardens"], ["Rivers", "Empires"]])
        #expect(suggested.promptLabel.map { String(localized: $0) } == "Books")
        let matching = try await BookQuery().entities(matching: "riv")
        #expect(matching.items.map(\.id) == ["b2"])
        #expect(try await BookQuery().entities(for: ["b3"]).map(\.title) == ["Empires"])
        #expect(try await ShelfQuery().results().isEmpty)
        #expect(IntentItemCollection<BookEntity>.empty.items.isEmpty)
    }

    @Test func transientEntityProperties() {
        let list = ReadingListEntity(books: BookQuery.catalog)
        #expect(list.books.count == 3)
        #expect(String(localized: list.displayRepresentation.title) == "Reading List")
    }

    @Test func transientEntityKeepsItsIdentifier() {
        let list = ReadingListEntity(books: [])
        #expect(list.id == list.id)
        let copy = list
        #expect(copy.id == list.id)
        #expect(ReadingListEntity().id != list.id)
        #expect(BareNoteEntity().id == BareNoteEntity().id)
    }

    @Test func spotlightItemsFromEntities() async throws {
        let book = BookQuery.catalog[0]
        let item = CSSearchableItem(appEntity: book)
        #expect(item.uniqueIdentifier == "b1")
        #expect(item.attributeSet.title == "Gardens")
        #expect(item.attributeSet.namedLocation == "Shelf 3")
        let index = CSSearchableIndex(name: "books", protectionClass: .complete)
        try await index.deleteAppEntities(ofType: BookEntity.self)
        try await index.indexSearchableItems([item])
        try await index.indexAppEntities(BookQuery.catalog)
    }

    @Test func shortcutsKeepTheirPhrases() {
        let shortcuts = LibraryShortcuts.appShortcuts
        #expect(shortcuts.count == 2)
        #expect(shortcuts[0].phrases == ["Hold ${0} with ${applicationName}", "Hold a book with ${applicationName}"])
        #expect(shortcuts[0].intent is HoldBookIntent)
        #expect(shortcuts[0].systemImageName == "book")
        #expect(LibraryShortcuts.shortcutTileColor == .teal)
        #if !os(Android)
        LibraryShortcuts.updateAppShortcutParameters()
        #endif
    }
}
