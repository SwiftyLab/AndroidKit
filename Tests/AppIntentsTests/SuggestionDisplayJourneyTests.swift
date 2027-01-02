// lint-allow: description: IntentItemSection's description is a display value, not a string.
@testable import AppIntents
import Foundation
import Testing

private struct CatalogPreferences: UniqueAppEntity, Equatable {
    typealias ID = String
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Catalog preferences"
    static let defaultQuery = UniqueAppEntityProvider<CatalogPreferences> { CatalogPreferences() }
}

private struct ShelfLookup: IntentValueQuery {
    static let persistentIdentifier = "ShelfLookup"
    func values(for input: String) async throws -> [String] { ["A", "AB", "B"].filter { $0.hasPrefix(input) } }
}

private struct ShelfChoices: DynamicOptionsProvider {
    func results() async throws -> IntentItemCollection<String> {
        let common = IntentItemSection<String>("Popular", subtitle: "Near entrance", image: .init(named: "front")) {
            "North"
            IntentItem("South", title: "South aisle", subtitle: "Loading", image: .init(named: "cart"))
        }
        let other = IntentItemSection<String>(LocalizedStringResource("Other") as LocalizedStringResource?) {
            for area in ["West", "East"] { area }
        }
        return IntentItemCollection(promptLabel: "Choose a shelf", usesIndexedCollation: true) {
            common
            other
        }
    }
}

@Suite struct SuggestionDisplayJourneyTests {
    @Test func suggestionsFlattenSectionsInDisplayOrderWithoutLosingTitles() async throws {
        let source = ShelfChoices()
        let result = try await source.results()
        let fallback = await source.defaultResult()
        #expect(fallback == nil)
        #expect(result.usesIndexedCollation && result.promptLabel == "Choose a shelf")
        #expect(result.items == ["North", "South", "West", "East"])
        let first = try #require(result.sections.first)
        #expect(first.description?.subtitle == "Near entrance")
        #expect(first.items.last?.description.title == "South aisle")
        let old = IntentItemSection(title: "Other", items: first.items)
        let new = IntentItemSection("Other", items: first.items)
        #expect(old.description == new.description)
        let fromRaw = IntentItemSection<String>("Other", items: result.items)
        #expect(fromRaw.items.map(\.value) == result.items)
        let plain = IntentItemCollection<String>(items: result.items)
        #expect(plain.sections.count == 1 && plain.items == result.items)
        let ungrouped = IntentItemCollection<String> {
            IntentItem("North")
            IntentItem("South")
        }
        #expect(ungrouped.sections.count == 1 && ungrouped.items == ["North", "South"])
        let empty = IntentItemCollection<String> {}
        let names: [String] = IntentItem<String>.Builder.buildBlock()
        #expect(names.isEmpty && empty.items.isEmpty && IntentItemCollection<String>.empty.items.isEmpty)
        #expect([String].empty.promptLabel == nil && ![String].empty.usesIndexedCollation)
    }

    @Test func imageMetadataSurvivesCodingAndDeferredLoading() async throws {
        typealias Image = DisplayRepresentation.Image
        let url = URL(fileURLWithPath: "/catalog/cover")
        let sources: [Image] = [
            Image(named: "cover", isTemplate: true), Image(named: "cover", displayStyle: .circular),
            Image(data: Data([1, 2, 3]), isTemplate: false, displayStyle: .circular),
            Image(url: url, displayStyle: .circular), Image(url: url, width: 40, height: 60, displayStyle: .circular),
            Image(systemName: "book", isTemplate: true), Image(url: url), Image(url: url, width: 50, height: 80)
        ]
        for source in sources {
            let copy = try JSONDecoder().decode(Image.self, from: JSONEncoder().encode(source))
            #expect(copy == source)
            let item = DisplayRepresentation(title: "Book", subtitle: "New", synonyms: ["Volume"]) { copy }
            #expect(item.image == nil)
            let image = try await item.loadImage()
            #expect(image == source)
            #expect(item != DisplayRepresentation(title: "Book", subtitle: "New", image: source))
        }
        #expect(sources.filter { $0.displayStyle == .circular }.count == 4)
        let title: DisplayRepresentation = "Book"
        #expect(title == DisplayRepresentation(title: "Book"))
    }

    @Test func uniqueEntityOnlyMatchesItsOwnIdentifier() async throws {
        let query = CatalogPreferences.defaultQuery
        let entity = try await query.uniqueEntity()
        let matching = try await query.entities(for: [entity.id])
        let absent = try await query.entities(for: ["other"])
        let suggestions = try await query.suggestedEntities()
        let all = try await query.allEntities()
        #expect(matching == [entity] && absent.isEmpty && suggestions == all && all == matching)
        #expect(CatalogPreferences.authenticationPolicy == .alwaysAllowed)
        #expect(UniqueAppEntityProvider<CatalogPreferences>.findIntentDescription == nil)
        #expect(UniqueAppEntityProvider<CatalogPreferences>.allowedExecutionTargets == .default)
        let names = try await query.displayRepresentations(for: [entity.id])
        #expect(names[entity.id] == entity.displayRepresentation)
        let lookup = ShelfLookup()
        let choices = try await lookup.values(for: "A")
        #expect(choices == ["A", "AB"] && ShelfLookup.allowedExecutionTargets == .default)
        #expect(EntityOwnership(rawValue: 6) == [.shared, .public])
        let uuid = UUID()
        #expect(UUID.entityIdentifier(for: uuid.entityIdentifierString) == uuid)
        #expect(Int.entityIdentifier(for: 42.entityIdentifierString) == 42)
        #expect(Int.entityIdentifier(for: "North") == nil)
    }

    @Test func peopleWithoutContactNamesUseTheirHandleAsTheTitle() {
        let phone = IntentPerson.Handle(phoneNumber: "5550100", label: .work)
        let local = IntentPerson.Handle(applicationDefined: "reader7", label: "Library")
        #expect(phone.label == .work && local.label == .custom("Library"))
        #expect(String(localized: IntentPerson(handle: phone).displayRepresentation.title) == "5550100")
        #expect(String(localized: IntentPerson(handle: local).displayRepresentation.title) == "reader7")
        var name = PersonNameComponents()
        name.givenName = "Ivy"
        name.familyName = "Clarke"
        #expect(String(localized: name.displayRepresentation.title) == "Ivy Clarke")
        let types = [IntentPerson.typeDisplayRepresentation, PersonNameComponents.typeDisplayRepresentation,
                     IntentPaymentMethod.typeDisplayRepresentation, IntentCurrencyAmount.typeDisplayRepresentation,
                     IntentFile.typeDisplayRepresentation]
        let labels = types.map { String(localized: $0.name) }
        #expect(labels.prefix(2) == ["Person", "Name"] && Set(labels).count == 5)
    }
}
