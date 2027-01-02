// A transfer representation that turns an item into one of the system's intent values (a person, a file) and
// back, so an intent can take or return the app's own type in their place.

import SwiftUI

/// One of the system's own intent value types, such as `IntentPerson`.
public protocol _SystemIntentValue: DisplayRepresentable, PersistentlyIdentifiable, _IntentValue, Sendable {}

extension IntentPerson: _SystemIntentValue {}
extension IntentFile: _SystemIntentValue {}

/// Converts an item to and from an intent value. It adds no content types to the item's transfer
/// representation: it's read by AppIntents, through `exportedValue(of:)` and `importedItem(from:)`.
public struct IntentValueRepresentation<Item, IntentValue>: TransferRepresentation
where Item: Transferable, IntentValue: _IntentValue, IntentValue: Sendable {
    public typealias Body = Never
    let exporting: (@Sendable (Item) async throws -> IntentValue)?
    let importing: (@Sendable (IntentValue) async throws -> Item)?

    init(
        exporting: (@Sendable (Item) async throws -> IntentValue)?,
        importing: (@Sendable (IntentValue) async throws -> Item)?
    ) {
        self.exporting = exporting
        self.importing = importing
    }

    /// The intent value `item` exports as; nil when the representation only imports.
    func exportedValue(of item: Item) async throws -> IntentValue? { try await exporting?(item) }

    /// The item `value` imports as; nil when the representation only exports.
    func importedItem(from value: IntentValue) async throws -> Item? { try await importing?(value) }
}

extension IntentValueRepresentation where IntentValue: _SystemIntentValue {
    public init(exporting: @escaping @Sendable (Item) async throws -> IntentValue) {
        self.init(exporting: exporting, importing: nil)
    }

    public init(
        exporting: @escaping @Sendable (Item) async throws -> IntentValue,
        importing: @escaping @Sendable (IntentValue) async throws -> Item
    ) {
        self.init(exporting: Optional(exporting), importing: Optional(importing))
    }

    public init(importing: @escaping @Sendable (IntentValue) async throws -> Item) {
        self.init(exporting: nil, importing: importing)
    }
}

extension AppEntity {
    public typealias ValueRepresentation = IntentValueRepresentation
}
