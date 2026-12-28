@testable import AppIntents
import Foundation
import Testing

private struct InspectShelves: AppIntent {
    static let title: LocalizedStringResource = "Inspect shelves"
    @Parameter(title: "Shelves") var shelves: [RackEntity]
    func perform() async throws -> some IntentResult { .result() }
}

private enum StorageCode: String, AppEntity {
    typealias ID = String
    typealias DefaultQuery = _RawRepresentableStringQuery<StorageCode>
    case north, south
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Storage"
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(rawValue)") }
}

private enum ShippingStage: CaseDisplayRepresentable {
    case picking, shipped
    static let caseDisplayRepresentations: [ShippingStage: DisplayRepresentation] = [.picking: "Being prepared"]
}

@Suite struct DonationAndTransferTests {
    @Test func matchingAnEntityInACollectionDeletesOnlyTheRelevantDonation() async throws {
        let manager = IntentDonationManager()
        let first = RackEntity(id: "s01")
        let second = RackEntity(id: "s02")
        let third = RackEntity(id: "s03")
        let inspection = InspectShelves()
        inspection.shelves = [first, second]
        let single = InspectShelves()
        single.shelves = [third]
        let batchID = try await manager.donate(intent: inspection, result: try await inspection.perform())
        let singleID = try await manager.donate(intent: single)
        let unrelatedID = try await manager.donate(intent: PlainIntent())
        #expect(manager._donations.map(\.identifier) == [batchID, singleID, unrelatedID])
        #expect(manager._donations.first?.entityIdentifiers == [EntityIdentifier(for: first), EntityIdentifier(for: second)])
        let matched = try await manager.deleteDonations(matching: .intentType(InspectShelves.self, entityIdentifier: EntityIdentifier(for: second)))
        #expect(matched == [batchID])
        #expect(manager._donations.map(\.identifier) == [singleID, unrelatedID])
        let remaining = try await manager.deleteDonations(matching: .entityIdentifiers([EntityIdentifier(for: first), EntityIdentifier(for: third)]))
        #expect(remaining == [singleID])
        #expect(manager._donations.map(\.identifier) == [unrelatedID])
    }

    @Test func nonEnumerableLocationsResolveByIDAndUnknownTitlesUseTheCaseName() async throws {
        let provider = StorageCode.defaultQuery
        let matches = try await provider.entities(for: ["north", "unknown", "south"])
        #expect(matches == [.north, .south])
        #expect(try await provider.entities(matching: "north").isEmpty)
        #expect(String(localized: ShippingStage.picking.localizedStringResource) == "Being prepared")
        #expect(String(localized: ShippingStage.shipped.localizedStringResource) == "shipped")
    }

    @Test func personTransfersPreserveTheOriginalContactHandle() async throws {
        let recipient = IntentPerson(handle: .init(phoneNumber: "5550134", label: .work))
        let provider = IntentPerson.transferRepresentation
        let exported = try await provider.exportedValue(of: recipient)
        let value = try #require(exported)
        #expect(value == recipient)
        let imported = try await provider.importedItem(from: value)
        #expect(imported?.handle == recipient.handle)
        #expect(imported == recipient)
    }

    @Test func unnamedPaymentMethodsDescribeTheirTypeAndKeepTheIdentificationHint() throws {
        let method = IntentPaymentMethod(type: .credit, identificationHint: "ending in 42")
        let presentation = method.displayRepresentation
        #expect(method.name == nil)
        #expect(String(localized: presentation.title) == "credit")
        let hint = try #require(presentation.subtitle)
        #expect(String(localized: hint) == "ending in 42")
    }
}
