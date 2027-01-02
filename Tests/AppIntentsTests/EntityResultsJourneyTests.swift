@testable import AppIntents
import CoreLocation
import CoreSpotlight
import Foundation
import SwiftUI
import Testing

private enum Seating: String, AppEntity, CaseDisplayRepresentable {
    typealias ID = String
    typealias DefaultQuery = _RawRepresentableStringQuery<Seating>
    case lobby, balcony
    var localizedStringResource: LocalizedStringResource { displayRepresentation.title }
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Section"
    static let caseDisplayRepresentations: [Seating: DisplayRepresentation] = [.balcony: "Upper balcony"]
}

private struct SeatingSettings: UniqueAppEntity {
    typealias ID = String
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Seating settings"
    static let defaultQuery = SettingsQuery()
}

private struct SettingsQuery: UniqueAppEntityQuery {
    typealias Entity = SeatingSettings
    typealias Unique = SeatingSettings
    typealias Result = [SeatingSettings]
    func uniqueEntity() async throws -> SeatingSettings { SeatingSettings() }
}

private struct SeatingCard: EntitySnippetContent {
    typealias Entity = Seating
    let section: Seating
}

@Suite struct EntityResultsJourneyTests {
    @Test func queryDefaultsDistinguishStoredTransientAndUniqueEntities() async throws {
        let places = try await Seating.defaultQuery.entities(for: ["balcony", "missing", "lobby"])
        #expect(places.map(\.id) == ["balcony", "lobby"])
        #expect(String(localized: places[0].displayRepresentation.title) == "Upper balcony")
        #expect(String(localized: places[1].displayRepresentation.title) == "Lobby")
        let notes = BareNoteEntity.defaultQuery
        #expect(try await notes.suggestedEntities().isEmpty)
        #expect(try await notes.entities(for: [BareNoteEntity().id]).isEmpty)
        let query = SeatingSettings.defaultQuery
        let suggested = try await query.suggestedEntities()
        let all = try await query.allEntities()
        #expect(suggested.map(\.id) == all.map(\.id))
        let item = try #require(all.first)
        #expect(try await query.entities(for: [item.id]).count == 1)
        #expect(try await query.entities(for: ["missing"]).isEmpty)
        let index = CSSearchableIndex(name: "catalog-\(UUID())", protectionClass: .complete)
        try await index.deleteAppEntities(identifiedBy: ["retired"], ofType: BookEntity.self)
        #expect(String(localized: CLPlacemark.typeDisplayRepresentation.name) == "Location")
        let name: EmptyResolverSpecification<PersonNameComponents> = PersonNameComponents.defaultResolverSpecification
        let widget: EmptyResolverSpecification<IntentWidgetFamily> = IntentWidgetFamily.defaultResolverSpecification
        #expect(ObjectIdentifier(type(of: name)) != ObjectIdentifier(type(of: widget)))
    }

    @Test func propertiesAndUnionFieldsKeepDescriptiveMetadata() throws {
        typealias Label = EntityProperty<String>
        let basic = Label()
        basic.title = "Name"
        let initialized = Label(wrappedValue: "Balcony", title: "Name")
        #expect(!initialized.isOptional && EntityProperty<String?>().isOptional)
        let custom = try #require(CSCustomAttributeKey(keyName: "section"))
        let fields = [basic, Label(identifier: "name"), Label(identifier: "section", title: "Area"),
                      Label(title: "Name", authenticationPolicy: .alwaysAllowed), Label(customIndexingKey: custom),
                      Label(identifier: "sectionName", authenticationPolicy: .alwaysAllowed)]
        for field in fields {
            field.wrappedValue = initialized.wrappedValue
            #expect(field.wrappedValue == "Balcony")
        }
        let indexed = Label(title: "Section", authenticationPolicy: .alwaysAllowed, indexingKey: \.title)
        #expect(indexed.indexingKey == \CSSearchableItemAttributeSet.title)
        let modifiers = EntityPropertyModifiers(rawValue: 3)
        #expect(modifiers.contains(.async) && modifiers.contains(.readOnly))
        let choice = IntentParameter<AlbumOrText>(title: "Search")
        #expect(choice.type == .type && choice.value == .value)
        #expect(AlbumOrText.Cases.caseDisplayRepresentations.count == 2)
    }

    @Test func oneWayFileConversionsKeepTheirDeclaredDirection() async throws {
        let export = IntentValueRepresentation<String, IntentFile>(exporting: { IntentFile(data: Data($0.utf8), filename: "ticket") })
        let load = IntentValueRepresentation<String, IntentFile>(importing: { $0.filename })
        let file = try #require(try await export.exportedValue(of: "balcony"))
        #expect(try await load.importedItem(from: file) == "ticket")
        #expect(try await load.exportedValue(of: "unused") == nil)
        #expect(try await export.importedItem(from: file) == nil)
        typealias FileError = IntentFile.IntentFileError
        #expect(FileError.errorDomain == "AppIntents.IntentFile.IntentFileError")
        #expect(FileError.failedToLoadData.errorCode == 1 && FileError.failedToLoadFile.errorCode == 2)
        #expect(FileError.failedToLoadFile.errorUserInfo.isEmpty)
    }

    @MainActor @Test func aSnippetKeepsItsPayloadAlongsideItsDialog() {
        typealias Card<V: _IntentValue, D> = IntentResultContainer<V, Never, _SnippetViewContainer, D>
        let dialog: IntentDialog = "Reserved"
        let plain: Card<Never, Never> = .result(view: { "Section" })
        let spoken: Card<Never, IntentDialog> = .result(dialog: dialog, view: "Balcony")
        let seat: Card<Int, IntentDialog> = .result(value: 1, dialog: dialog, view: "Row")
        let ticket: Card<Int, Never> = .result(value: 2, view: "Lobby")
        #expect(plain.snippetView?.view as? String == "Section" && spoken.snippetView?.view as? String == "Balcony")
        #expect(seat.value == 1 && seat.dialog != nil && ticket.value == 2)
        let title: Card<Never, IntentDialog> = .result(dialog: dialog, view: Text("Balcony"))
        let body: Card<Never, IntentDialog> = .result(dialog: dialog, content: { Text("Row") })
        let amount: Card<Int, IntentDialog> = .result(value: 3, dialog: dialog, view: Text("Aisle"))
        let count: Card<Int, Never> = .result(value: 4, view: Text("Lobby"))
        #expect(title.snippetView?.view is Text && body.snippetView?.view is Text)
        #expect(amount.value == 3 && count.value == 4)
        typealias Builder = EntitySnippetContentBuilder<Seating>
        let first = Builder.buildExpression(SeatingCard(section: .lobby))
        let single = Builder.buildBlock(first)
        let pair = Builder.buildBlock(first, SeatingCard(section: .balcony).contentMarginsDisabled())
        #expect(Mirror(reflecting: single).children.count == 1 && Mirror(reflecting: pair).children.count == 2)
    }
}
