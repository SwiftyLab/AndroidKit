@testable import AppIntents
import CoreSpotlight
import Foundation
import Testing

private struct ShelfLabel: TransientAppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Shelf"
    var displayRepresentation: DisplayRepresentation { "Shelf" }
    var text = "New releases"
}

private struct NumberFromText: Resolver {
    func resolve(from input: String, context: IntentParameterContext<Double>) async throws -> Double? {
        Double(input)
    }
}

@Suite struct CatalogQueryJourneyTests {
    @Test func propertyDeclarationsPreserveTitlesAndSpotlightPathsWhenValuesChange() throws {
        typealias Label = EntityProperty<String>
        let path: PartialKeyPath<CSSearchableItemAttributeSet> = \.title
        let custom = try #require(CSCustomAttributeKey(keyName: "shelf-label"))
        let read: KeyPath<ShelfLabel, String> = \.text
        let edit: WritableKeyPath<ShelfLabel, String> = \.text
        let load: @Sendable (ShelfLabel) async throws -> String = { $0.text }
        let basic = [
            Label(identifier: "shelfLabel", getter: read),
            Label(identifier: "shelfLabel", getSetter: edit),
            Label(identifier: "shelfLabel", asyncGetter: load),
            Label(identifier: "shelfLabel", customIndexingKey: custom),
            Label(identifier: "shelfLabel", customIndexingKey: custom, getter: read),
            Label(identifier: "shelfLabel", customIndexingKey: custom, getSetter: edit),
            Label(identifier: "shelfLabel", customIndexingKey: custom, asyncGetter: load),
        ]
        let indexed = [
            Label(identifier: "shelfLabel", indexingKey: path),
            Label(identifier: "shelfLabel", indexingKey: path, getter: read),
            Label(identifier: "shelfLabel", indexingKey: path, getSetter: edit),
            Label(identifier: "shelfLabel", indexingKey: path, asyncGetter: load),
        ]
        let named = [
            Label(identifier: "shelfLabel", title: "Shelf", getter: read),
            Label(identifier: "shelfLabel", title: "Shelf", getSetter: edit),
            Label(identifier: "shelfLabel", title: "Shelf", asyncGetter: load),
            Label(identifier: "shelfLabel", title: "Shelf", customIndexingKey: custom),
            Label(identifier: "shelfLabel", title: "Shelf", customIndexingKey: custom, getter: read),
            Label(identifier: "shelfLabel", title: "Shelf", customIndexingKey: custom, getSetter: edit),
            Label(identifier: "shelfLabel", title: "Shelf", customIndexingKey: custom, asyncGetter: load),
        ]
        let namedIndexed = [
            Label(identifier: "shelfLabel", title: "Shelf", indexingKey: path),
            Label(identifier: "shelfLabel", title: "Shelf", indexingKey: path, getter: read),
            Label(identifier: "shelfLabel", title: "Shelf", indexingKey: path, getSetter: edit),
            Label(identifier: "shelfLabel", title: "Shelf", indexingKey: path, asyncGetter: load),
        ]
        for (declarations, title, spotlight) in [(basic, "Shelf Label", false), (indexed, "Shelf Label", true),
                                                 (named, "Shelf", false), (namedIndexed, "Shelf", true)] {
            for declaration in declarations {
                #expect(String(localized: declaration.title) == title)
                #expect(declaration.indexingKey == (spotlight ? path : nil))
                let empty = try JSONEncoder().encode(declaration)
                #expect(String(decoding: empty, as: UTF8.self) == "null")
                declaration.wrappedValue = ShelfLabel().text
                let encoded = try JSONEncoder().encode(declaration)
                let decoded = try JSONDecoder().decode(Label.self, from: encoded)
                #expect(decoded.wrappedValue == declaration.wrappedValue)
                #expect(decoded.indexingKey == nil)
            }
        }
    }

    @Test func comparatorTermsFilterAndSortRealCatalogEntries() async throws {
        typealias Match = (BookEntity) -> Bool
        typealias Title = EntityProperty<String>
        typealias Score = EntityProperty<Double?>
        typealias TextProperty = EntityQueryProperty<BookEntity, BookEntity, Title, String, Match>
        typealias RatingProperty = EntityQueryProperty<BookEntity, BookEntity, Score, Double?, Match>
        let title: KeyPath<BookEntity, Title> = \.$title
        let score: KeyPath<BookEntity, Score> = \.$rating
        let minimum = GreaterThanOrEqualToComparator<Score, Double?, Match>(withResolvers: { NumberFromText() }) { value in
            { ($0.rating ?? 0) >= value }
        }
        let properties = EntityQueryProperties<BookEntity, Match> {
            TextProperty(title) {
                EqualToComparator<Title, String, Match> { text in { $0.title == text } }
                NotEqualToComparator<Title, String, Match> { text in { $0.title != text } }
                HasPrefixComparator<Title, String, String, Match> { text in { $0.title.hasPrefix(text) } }
                HasSuffixComparator<Title, String, String, Match> { text in { $0.title.hasSuffix(text) } }
            }
            RatingProperty(score) {
                minimum
                GreaterThanComparator<Score, Double?, Match> { value in { ($0.rating ?? 0) > value } }
                LessThanComparator<Score, Double?, Match> { value in { ($0.rating ?? 0) < value } }
                LessThanOrEqualToComparator<Score, Double?, Match> { value in { ($0.rating ?? 0) <= value } }
            }
        }
        let sorting = EntityQuerySortingOptions<BookEntity> {
            EntityQuerySortableByProperty(title)
            EntityQuerySortableByProperty(score)
        }
        let order = EntityQuerySort<BookEntity>(by: sorting[0].keyPath, order: .ascending)
        #expect(order.by == title && sorting[1].keyPath == score)
        let resolver = try #require(minimum.resolvers.first as? NumberFromText)
        let input = try await resolver.resolve(from: "3", context: IntentParameterContext<Double>())
        let threshold = try #require(input)
        let above = try #require(properties._term(score, "greaterThanOrEqualTo", threshold))
        let suffix = try #require(properties[0]._term("hasSuffix", "s"))
        let catalog = BookQuery.catalog
        let books = catalog.filter { above($0) && suffix($0) }.sorted {
            order.order == .ascending ? $0.title < $1.title : $0.title > $1.title
        }
        #expect(books.map(\.title) == ["Empires", "Gardens"])
        #expect(properties._term(score, "greaterThan", "unknown") == nil)
        #expect(properties._term(title, "lessThan", 1) == nil)
        let range = IsBetweenComparator<Score, Double?, Double, Match>(withResolvers: { NumberFromText() }) { low, high in
            { (low...high).contains($0.rating ?? 0) }
        }
        let inRange = try #require(range._term(between: 3.5, and: 5))
        #expect(catalog.filter(inRange).map(\.title) == ["Gardens"])
    }
}
