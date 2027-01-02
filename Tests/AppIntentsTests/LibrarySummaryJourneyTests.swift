@testable import AppIntents
import CoreSpotlight
import Foundation
import Testing

private struct NumberedShelf: AppEntity {
    let id: Int
    static let defaultQuery = NumberedShelfQuery()
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Shelf"
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "Shelf \(id)") }
}

private struct NumberedShelfQuery: EntityQuery {
    func entities(for identifiers: [Int]) async throws -> [NumberedShelf] {
        identifiers.map(NumberedShelf.init)
    }
}

private struct LibrarySearch: AppIntent {
    static let title: LocalizedStringResource = "Search library"
    @Parameter(title: "Number") var number: Int
    @Parameter(title: "Title") var titleQuery: String
    @Parameter(title: "Shelf") var shelf: NumberedShelf
    @Parameter(title: "Book") var book: BookEntity
    @Parameter(title: "Cover") var cover: AlbumOrText
    func perform() async throws -> some IntentResult { .result() }
}

private struct LibraryFilter: AppIntent {
    static let title: LocalizedStringResource = "Filter"
    @Parameter(title: "Shelf") var shelf: NumberedShelf
    @Parameter(title: "Book") var book: BookEntity
    func perform() async throws -> some IntentResult { .result() }
}

private struct TitleMenu: DynamicOptionsProvider {
    func results() async throws -> [String] { BookQuery.catalog.map(\.title) }
}

private struct MissingBook: CustomLocalizedStringResourceConvertible, Error {
    var localizedStringResource: LocalizedStringResource { "Out of print" }
}

private struct MissingAccount: CustomAppIntentErrorConvertible {
    var appIntentError: AppIntentError { .UserActionRequired.signin }
}

@Suite struct LibrarySummaryJourneyTests {
    private typealias Summary = IntentParameterSummary<LibrarySearch>
    private typealias When = ParameterSummaryWhenCondition<LibrarySearch, Summary, Summary>

    @Test func conditionsKeepLocalParametersAndBothSummaryBranches() {
        let yes = Summary("Match"), no = Summary("No match")
        let number = \LibrarySearch.$number
        let book = \LibrarySearch.$book
        let shelf = \LibrarySearch.$shelf
        let conditions: [(When, PartialKeyPath<LibrarySearch>)] = [
            (When(number, .equalTo, 1) { yes } otherwise: { no }, number),
            (When(number, .oneOf, [2, 3]) { yes } otherwise: { no }, number),
            (When(number, .greaterThan, 3) { yes } otherwise: { no }, number),
            (When(shelf, identifier: .lessThan, 10) { yes } otherwise: { no }, shelf),
            (When(shelf, identifier: .equalTo, 5) { yes } otherwise: { no }, shelf),
            (When(shelf, identifier: .oneOf, [7, 8]) { yes } otherwise: { no }, shelf),
            (When(book, identifier: .notEqualTo, "b2") { yes } otherwise: { no }, book),
            (When(book, identifier: .oneOf, ["b1", "b3"]) { yes } otherwise: { no }, book),
            (When(book, identifier: .hasPrefix, "b") { yes } otherwise: { no }, book),
            (When(\LibraryFilter.$shelf, identifier: .lessThan, 10) { yes } otherwise: { no }, \LibrarySearch.self),
            (When(\LibraryFilter.$book, identifier: .contains, "b") { yes } otherwise: { no }, \LibrarySearch.self)
        ]
        for (condition, expected) in conditions {
            #expect(condition.keyPath == expected)
            #expect(condition.whenSummary.string?.format == "Match")
            #expect(condition.otherwiseSummary.string?.format == "No match")
        }
    }

    @Test func switchesPreserveTheSelectedCaseAndFallbackForParametersWidgetsAndUnions() {
        typealias Choice<T: _IntentValue> = ParameterSummaryCaseCondition<LibrarySearch, T, Summary>
        typealias Other<T: _IntentValue> = ParameterSummaryDefaultCaseCondition<LibrarySearch, T, Summary>
        typealias Cases<T: _IntentValue> = ParameterSummaryTupleCaseCondition<LibrarySearch, T, (Choice<T>, Other<T>)>
        let count = LibrarySearch.Switch<Int, Cases<Int>>(\LibrarySearch.$number) {
            Choice<Int>(1) { Summary("One") }
            Other<Int> { Summary("Many") }
        }
        #expect(count.keyPath == \LibrarySearch.$number && count.cases.cases.0.values == [1])
        #expect(count.cases.cases.1.summary.string?.format == "Many")
        let size = LibrarySearch.Switch<IntentWidgetFamily, Cases<IntentWidgetFamily>>(.widgetFamily) {
            Choice<IntentWidgetFamily>(.systemSmall) { Summary("Title") }
            Other<IntentWidgetFamily> { Summary("Title and cover") }
        }
        #expect(size.keyPath == nil && size.cases.cases.0.values == [.systemSmall])
        #expect(size.cases.cases.1.summary.string?.format == "Title and cover")
        let cover = LibrarySearch.Switch<AlbumOrText, Cases<AlbumOrText.Cases>>(\LibrarySearch.$cover) {
            Choice<AlbumOrText.Cases>(.album) { Summary("Album") }
            Other<AlbumOrText.Cases> { Summary("Label") }
        }
        #expect(cover.keyPath == \LibrarySearch.$cover && cover.cases.cases.0.values == [.album])
        #expect(cover.cases.cases.1.summary.string?.format == "Label")
    }

    @Test func shortcutPresentationMatchesTheIndexedBookAndItsDeepLink() async throws {
        typealias Field = IntentParameter<String>
        typealias Path = KeyPath<LibrarySearch, Field>
        typealias Presentation = AppShortcutParameterPresentation<LibrarySearch, String, Field, Path>
        let path: Path = \LibrarySearch.$titleQuery
        let presentation = Presentation(for: path, summary: .init("Read \(path)")) {
            AppShortcutOptionsCollection(TitleMenu(), title: "Titles")
        }
        let shortcut = AppShortcut(intent: LibrarySearch(), phrases: ["Search books"], shortTitle: "Read",
                                   systemImageName: "book", parameterPresentation: presentation)
        let stored = try #require(shortcut.parameterPresentation as? Presentation)
        #expect(stored.keyPath == path && stored.summary.summaryString.format == "Read ${0}")
        let provider = try #require(stored.optionsCollections.first?.dynamicOptionsProvider as? TitleMenu)
        let titles = try await provider.results()
        let entity = BookQuery.catalog[0]
        let item = CSSearchableItem(appEntity: entity, priority: 2)
        #expect(item.uniqueIdentifier == entity.id && item.attributeSet.title == titles.first)
        let target = try OpenURLIntent(urlRepresentable: SizeEnum.large)
        #expect(target.url.lastPathComponent == "large")
    }

    @Test func errorsAndDeprecationKeepTheirActionableDetails() {
        let obsolete = IntentDeprecation<Never>(message: "Use search")
        #expect(obsolete.replacedBy == nil && String(localized: obsolete.message) == "Use search")
        let custom = AppIntentError(wrapping: MissingBook())
        #expect(String(localized: custom.localizedStringResource) == "Out of print")
        let converted = AppIntentError(wrapping: MissingAccount())
        #expect(converted == AppIntentError.UserActionRequired.signin)
    }
}
