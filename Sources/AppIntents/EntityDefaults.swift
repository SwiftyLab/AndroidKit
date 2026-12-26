// What an entity gets for free from being an enum: its identifier and query from its raw values, and its display
// representation from its cases'.

extension AppEntity where Self: CaseDisplayRepresentable {
    /// The case's display representation, or its name in words.
    public var displayRepresentation: DisplayRepresentation {
        Self.caseDisplayRepresentations[self]
            ?? DisplayRepresentation(title: LocalizedStringResource(String.LocalizationValue(_words(String(describing: self)))))
    }
}

extension AppEntity where Self: RawRepresentable, Self.ID == Self.RawValue {
    public static var defaultQuery: _RawRepresentableStringQuery<Self> { _RawRepresentableStringQuery() }

    /// The raw value.
    public var id: Self.ID { rawValue }
}

/// The query of an entity that is its raw values: it finds the entity of each identifier.
public struct _RawRepresentableStringQuery<Entity>: EntityStringQuery
where Entity: AppEntity, Entity: RawRepresentable, Entity.ID == Entity.RawValue {
    public typealias Result = [Entity]

    public init() {}

    public func entities(for identifiers: [Entity.ID]) async throws -> [Entity] {
        identifiers.compactMap(Entity.init(rawValue:))
    }

    /// None: only an entity that lists its values can be searched.
    public func entities(matching string: String) async throws -> [Entity] { [] }
}

extension _RawRepresentableStringQuery where Entity: CaseIterable {
    public func suggestedEntities() async throws -> [Entity] { Array(Entity.allCases) }

    /// The cases whose title or raw value contains `string`, ignoring case.
    public func entities(matching string: String) async throws -> [Entity] {
        Entity.allCases.filter { entity in
            String(localized: entity.displayRepresentation.title).localizedCaseInsensitiveContains(string)
                || String(describing: entity.rawValue).localizedCaseInsensitiveContains(string)
        }
    }
}
