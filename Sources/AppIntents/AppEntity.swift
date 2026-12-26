// Entities, enums and the queries that find entities, with how the system displays them.

import CoreSpotlight

// MARK: Display

/// How a value is shown: a title, with an optional subtitle, image and other names for it.
public struct DisplayRepresentation: ExpressibleByStringLiteral, Equatable, @unchecked Sendable {
    public var title: LocalizedStringResource
    public var subtitle: LocalizedStringResource?
    public var image: Image?
    public var synonyms: [LocalizedStringResource]

    init(title: LocalizedStringResource, subtitle: LocalizedStringResource?, synonyms: [LocalizedStringResource], image: Image?) {
        self.title = title
        self.subtitle = subtitle
        self.image = image
        self.synonyms = synonyms
    }

    public init(title: LocalizedStringResource, subtitle: LocalizedStringResource? = nil, image: Image? = nil) {
        self.init(title: title, subtitle: subtitle, image: image, synonyms: [])
    }

    public init(
        title: LocalizedStringResource, subtitle: LocalizedStringResource? = nil, image: Image? = nil,
        synonyms: [LocalizedStringResource] = []
    ) {
        self.init(title: title, subtitle: subtitle, synonyms: synonyms, image: image)
    }

    /// A representation whose image is loaded when it's shown. `image` stays nil until `loadImage()` runs.
    public init(
        title: LocalizedStringResource, subtitle: LocalizedStringResource? = nil,
        synonyms: [LocalizedStringResource] = [],
        image: @escaping @Sendable () async throws -> DisplayRepresentation.Image?
    ) {
        self.init(title: title, subtitle: subtitle, synonyms: synonyms, image: nil)
        imageLoader = image
    }

    /// The image, loading it when it's given as a closure.
    func loadImage() async throws -> Image? {
        if let image { return image }
        return try await imageLoader?()
    }

    private var imageLoader: (@Sendable () async throws -> Image?)?

    public static func == (lhs: DisplayRepresentation, rhs: DisplayRepresentation) -> Bool {
        lhs.title == rhs.title && lhs.subtitle == rhs.subtitle && lhs.image == rhs.image && lhs.synonyms == rhs.synonyms
    }

    public init(stringLiteral value: String) {
        self.init(title: LocalizedStringResource(stringLiteral: value))
    }

    /// An image for a display representation: named, a system symbol, data or a URL.
    public struct Image: Equatable, Codable, @unchecked Sendable {
        enum Source: Equatable, Codable {
            case named(String)
            case systemName(String)
            case data(Data)
            case url(URL, width: Double?, height: Double?)
        }

        let source: Source
        public let isTemplate: Bool?
        public var displayStyle: DisplayStyle = .default

        public init(named name: String, isTemplate: Bool? = nil) {
            source = .named(name)
            self.isTemplate = isTemplate
        }

        public init(named name: String, isTemplate: Bool? = nil, displayStyle: DisplayStyle) {
            self.init(named: name, isTemplate: isTemplate)
            self.displayStyle = displayStyle
        }

        public init(data: Data, isTemplate: Bool? = nil, displayStyle: DisplayStyle) {
            self.init(data: data, isTemplate: isTemplate)
            self.displayStyle = displayStyle
        }

        public init(url: URL, isTemplate: Bool? = nil, displayStyle: DisplayStyle) {
            self.init(url: url, isTemplate: isTemplate)
            self.displayStyle = displayStyle
        }

        public init(url: URL, width: Double, height: Double, isTemplate: Bool? = nil, displayStyle: DisplayStyle) {
            self.init(url: url, width: width, height: height, isTemplate: isTemplate)
            self.displayStyle = displayStyle
        }

        public init(systemName name: String, isTemplate: Bool? = nil) {
            source = .systemName(name)
            self.isTemplate = isTemplate
        }

        public init(data: Data, isTemplate: Bool? = nil) {
            source = .data(data)
            self.isTemplate = isTemplate
        }

        public init(url: URL, isTemplate: Bool? = nil) {
            source = .url(url, width: nil, height: nil)
            self.isTemplate = isTemplate
        }

        public init(url: URL, width: Double, height: Double, isTemplate: Bool? = nil) {
            source = .url(url, width: width, height: height)
            self.isTemplate = isTemplate
        }

        public struct DisplayStyle: Equatable, Sendable, Codable {
            let isCircular: Bool
            public static var circular: DisplayStyle { DisplayStyle(isCircular: true) }
            public static var `default`: DisplayStyle { DisplayStyle(isCircular: false) }
        }
    }
}

/// How a type is named, e.g. "Book".
public struct TypeDisplayRepresentation: ExpressibleByStringLiteral, @unchecked Sendable {
    public var name: LocalizedStringResource
    public var numericFormat: LocalizedStringResource?
    public var synonyms: [LocalizedStringResource]

    public init(
        name: LocalizedStringResource, numericFormat: LocalizedStringResource? = nil,
        synonyms: [LocalizedStringResource] = []
    ) {
        self.name = name
        self.numericFormat = numericFormat
        self.synonyms = synonyms
    }

    public init(name: LocalizedStringResource, numericFormat: LocalizedStringResource? = nil) {
        self.init(name: name, numericFormat: numericFormat, synonyms: [])
    }

    public init(stringLiteral value: String) {
        self.init(name: LocalizedStringResource(stringLiteral: value))
    }
}

public protocol TypeDisplayRepresentable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { get }
}

public protocol InstanceDisplayRepresentable: CustomLocalizedStringResourceConvertible {
    var displayRepresentation: DisplayRepresentation { get }
}

extension InstanceDisplayRepresentable {
    public var localizedStringResource: LocalizedStringResource { displayRepresentation.title }
}

public protocol DisplayRepresentable: InstanceDisplayRepresentable, TypeDisplayRepresentable {}

public protocol CaseDisplayRepresentable: CustomLocalizedStringResourceConvertible, CaseIterable, Hashable {
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] { get }
}

extension CaseDisplayRepresentable {
    /// The case's title, or its name when it has no display representation.
    public var localizedStringResource: LocalizedStringResource {
        Self.caseDisplayRepresentations[self]?.title
            ?? LocalizedStringResource(String.LocalizationValue(String(describing: self)))
    }
}

public protocol StaticDisplayRepresentable: CaseDisplayRepresentable, TypeDisplayRepresentable {}

// MARK: Entities and enums

/// A thing of the app's that intents take and return, found through its `defaultQuery`.
public protocol AppEntity: AppValue, DisplayRepresentable, Identifiable
where ID: EntityIdentifierConvertible & Sendable {
    associatedtype DefaultQuery: EntityQuery where DefaultQuery.Entity == Self
    static var defaultQuery: DefaultQuery { get }
    static var authenticationPolicy: IntentAuthenticationPolicy { get }
}

extension AppEntity {
    public typealias Property = EntityProperty
    public static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }
}

/// An entity that exists only while an intent runs, made with `init()` and filled in.
public protocol TransientAppEntity: AppEntity {
    init()
}

extension TransientAppEntity {
    /// The identifier of this entity and its copies. A struct can't gain stored properties from a protocol, so it
    /// comes from the entity's first `@Property`, a class that every copy shares; an entity with no `@Property`
    /// has one identifier for its whole type.
    public var id: UUID {
        for child in Mirror(reflecting: self).children {
            if let property = child.value as? any _EntityPropertyInstance { return property.instanceToken }
        }
        return _typeIdentifier(Self.self)
    }
    public static var defaultQuery: _TransientAppEntityQuery<Self> { _TransientAppEntityQuery() }
}

/// A UUID that depends only on `type`'s name (FNV-1a over it, twice with different seeds), so it's the same on
/// every read and every run.
private func _typeIdentifier(_ type: Any.Type) -> UUID {
    func fnv(_ seed: UInt64) -> UInt64 {
        String(reflecting: type).utf8.reduce(seed) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
    }
    let high = fnv(0xcbf2_9ce4_8422_2325), low = fnv(0x8422_2325_cbf2_9ce4)
    var bytes = (0..<8).map { UInt8(truncatingIfNeeded: high >> ($0 * 8)) }
        + (0..<8).map { UInt8(truncatingIfNeeded: low >> ($0 * 8)) }
    bytes[6] = (bytes[6] & 0x0f) | 0x50  // Marked as a name-based UUID.
    bytes[8] = (bytes[8] & 0x3f) | 0x80
    return UUID(uuid: (
        bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
        bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
    ))
}

/// The query of a transient entity, which finds nothing.
public struct _TransientAppEntityQuery<Entity: TransientAppEntity>: EntityQuery {
    public init() {}
    public func entities(for identifiers: [Entity.ID]) async throws -> [Entity] { [] }
}

/// A fixed set of values, such as a meal or a price level, that the system shows by case.
public protocol AppEnum: AppValue, StaticDisplayRepresentable, RawRepresentable
where RawValue: LosslessStringConvertible {}

/// An entity the app can put in the Spotlight index, through `CSSearchableIndex`.
public protocol IndexedEntity: AppEntity {
    var attributeSet: CSSearchableItemAttributeSet { get }
    var hideInSpotlight: Bool { get }
}

extension IndexedEntity {
    /// An attribute set with the entity's title and subtitle.
    public var defaultAttributeSet: CSSearchableItemAttributeSet {
        let attributes = CSSearchableItemAttributeSet(contentType: .content)
        attributes.title = String(localized: displayRepresentation.title)
        attributes.displayName = attributes.title
        attributes.contentDescription = displayRepresentation.subtitle.map { String(localized: $0) }
        attributes.identifier = id.entityIdentifierString
        return attributes
    }

    public var attributeSet: CSSearchableItemAttributeSet { defaultAttributeSet }
    public var hideInSpotlight: Bool { false }
}

extension CSSearchableIndex {
    /// Indexes the entities, as items made with `CSSearchableItem(appEntity:)`, leaving out hidden ones.
    public func indexAppEntities(_ appEntities: [some IndexedEntity], priority: Int = 0) async throws {
        try await indexSearchableItems(appEntities.filter { !$0.hideInSpotlight }.map { CSSearchableItem(appEntity: $0) })
    }

    public func deleteAppEntities<Entity: IndexedEntity>(
        identifiedBy identifiers: [Entity.ID], ofType type: Entity.Type
    ) async throws {
        try await deleteSearchableItems(withIdentifiers: identifiers.map(\.entityIdentifierString))
    }

    /// Deletes every item made from an entity of the type: those items have the type's name as their domain.
    public func deleteAppEntities<Entity: IndexedEntity>(ofType entityType: Entity.Type) async throws {
        try await deleteSearchableItems(withDomainIdentifiers: [_entityDomain(Entity.self)])
    }
}

func _entityDomain(_ type: Any.Type) -> String { String(reflecting: type) }

/// A query the system can ask to put its entities in the Spotlight index again.
public protocol IndexedEntityQuery: EntityQuery where Self.Entity: IndexedEntity {
    func reindexAllEntities(indexDescription: CSSearchableIndexDescription) async throws
    func reindexEntities(for identifiers: [Self.Entity.ID], indexDescription: CSSearchableIndexDescription) async throws
}

extension IndexedEntityQuery {
    /// Indexes the query's suggested entities (every entity, for an `EnumerableEntityQuery`) in the default index,
    /// leaving out hidden ones.
    public func reindexAllEntities(indexDescription: CSSearchableIndexDescription) async throws {
        let entities = try await suggestedEntities().items.compactMap { $0 as? Entity }
        try await CSSearchableIndex.default().indexAppEntities(entities)
    }
}

extension CSSearchableItem {
    /// An item for `appEntity`, identified by its ID, with its attribute set and its type's name as its domain.
    public convenience init(appEntity: some IndexedEntity) {
        self.init(
            uniqueIdentifier: appEntity.id.entityIdentifierString, domainIdentifier: _entityDomain(type(of: appEntity)),
            attributeSet: appEntity.attributeSet
        )
    }

    public convenience init<Entity: IndexedEntity>(appEntity: Entity, priority: Int) {
        self.init(appEntity: appEntity)
    }

    /// Fills the item's attributes in from the entity's.
    public func associateAppEntity(_ appEntity: some IndexedEntity, priority: Int = 0) {
        attributeSet.associateAppEntity(appEntity, priority: priority)
    }

    /// The entity the item is about: its attribute set's (see there).
    public var relatedAppEntityIdentifier: EntityIdentifier? {
        get { attributeSet.relatedAppEntityIdentifier }
        set { attributeSet.relatedAppEntityIdentifier = newValue }
    }
}

extension CSSearchableItemAttributeSet {
    /// Fills in the title, description and identifier from the entity, where they're not set yet.
    public func associateAppEntity<Entity: IndexedEntity>(_ appEntity: Entity, priority: Int = 0) {
        let entityAttributes = appEntity.defaultAttributeSet
        if title == nil { title = entityAttributes.title }
        if displayName == nil { displayName = entityAttributes.displayName }
        if contentDescription == nil { contentDescription = entityAttributes.contentDescription }
        if identifier == nil { identifier = entityAttributes.identifier }
        relatedAppEntityIdentifier = EntityIdentifier(for: appEntity)
    }

    /// The entity the item is about, which `associateAppEntity(_:priority:)` sets. Kept as a custom attribute
    /// (`_relatedAppEntityIdentifier`) holding the identifier's `description`; it reads back as an identifier for an
    /// entity type used in this process.
    public var relatedAppEntityIdentifier: EntityIdentifier? {
        get {
            guard let key = Self._relatedEntityKey, let text = value(forCustomKey: key) as? NSString else { return nil }
            return EntityIdentifier(activityIdentifier: text as String)
        }
        set {
            guard let key = Self._relatedEntityKey else { return }
            setValue(newValue.map { NSString(string: $0.description) }, forCustomKey: key)
        }
    }

    private static let _relatedEntityKey = CSCustomAttributeKey(
        keyName: "_relatedAppEntityIdentifier", searchable: false, searchableByDefault: false, unique: false, multiValued: false
    )
}

// MARK: Queries

/// A collection of query results: a plain array, or sections of items.
public protocol ResultsCollection<Result> {
    associatedtype Result: _IntentValue
    var promptLabel: LocalizedStringResource? { get }
    var usesIndexedCollation: Bool { get }
    var items: [Result.ValueType] { get }
    static var empty: Self { get }
}

extension Array: ResultsCollection where Element: _IntentValue {
    public typealias Result = Element
    public var promptLabel: LocalizedStringResource? { nil }
    public var usesIndexedCollation: Bool { false }
    public var items: [Element.ValueType] { compactMap { $0 as? Element.ValueType } }
    public static var empty: [Element] { [] }
}

/// A type that lists the options for a parameter.
public protocol DynamicOptionsProvider: Sendable {
    associatedtype Result: ResultsCollection
    associatedtype DefaultValue: _IntentValue = Result.Result where DefaultValue.ValueType == Result.Result.ValueType
    init()
    func results() async throws -> Result
    func defaultResult() async -> DefaultValue?
}

extension DynamicOptionsProvider {
    public typealias ItemCollection = IntentItemCollection
    public typealias ItemSection<R: _IntentValue> = IntentItemSection<R>
    public typealias Item<R: _IntentValue> = IntentItem<R>
    public typealias ParameterDependency = IntentParameterDependency

    /// No default, unless the provider gives one.
    public func defaultResult() async -> DefaultValue? { nil }
}

/// Finds an entity type's values: by identifier, and the ones to suggest.
public protocol EntityQuery: DynamicOptionsProvider, PersistentlyIdentifiable {
    associatedtype Entity: AppEntity
    associatedtype Result: ResultsCollection = [Entity]

    init()

    func entities(for identifiers: [Entity.ID]) async throws -> [Entity]
    func suggestedEntities() async throws -> Result
}

extension EntityQuery {
    /// No suggestions, by default.
    public func suggestedEntities() async throws -> Result { .empty }
    public func results() async throws -> Result { try await suggestedEntities() }
}

/// A query that also finds entities by a search string.
public protocol EntityStringQuery: EntityQuery {
    func entities(matching string: String) async throws -> Result
}

/// A query that can list every entity.
public protocol EnumerableEntityQuery: EntityQuery {
    func allEntities() async throws -> Result
}

extension EnumerableEntityQuery {
    public func suggestedEntities() async throws -> Result { try await allEntities() }
}

/// One value in a list of options or results, with how it's shown.
public struct IntentItem<Value: _IntentValue> {
    /// Lists items, written in an `IntentItemSection`'s closure.
    @resultBuilder
    public enum Builder {
        public static func buildExpression(_ expression: Value) -> IntentItem<Value> { IntentItem(expression) }

        public static func buildExpression<ExpressionValue: _IntentValue>(_ expression: IntentItem<ExpressionValue>)
            -> IntentItem<ExpressionValue>
        {
            expression
        }

        public static func buildBlock(_ items: IntentItem<Value>...) -> [IntentItem<Value>] { items }
        public static func buildBlock(_ items: [IntentItem<Value>]) -> [IntentItem<Value>] { items }
        public static func buildArray(_ components: [[IntentItem<Value>]]) -> [IntentItem<Value>] {
            components.flatMap { $0 }
        }
        public static func buildBlock() -> [Value] { [] }
    }

    public var value: Value
    public var description: DisplayRepresentation

    public init(
        _ value: Value, title: LocalizedStringResource, subtitle: LocalizedStringResource? = nil,
        image: DisplayRepresentation.Image? = nil
    ) {
        self.value = value
        description = DisplayRepresentation(title: title, subtitle: subtitle, image: image)
    }

    public init(_ value: Value) {
        self.value = value
        if let value = value as? any InstanceDisplayRepresentable {
            description = value.displayRepresentation
        } else {
            description = DisplayRepresentation(
                title: LocalizedStringResource(String.LocalizationValue(String(describing: value)))
            )
        }
    }
}

extension IntentItem: Sendable where Value: Sendable {}

/// A titled section of items.
public struct IntentItemSection<Result: _IntentValue> {
    public var description: DisplayRepresentation?
    public var items: [IntentItem<Result>]

    /// Lists sections, written in an `IntentItemCollection`'s closure.
    @resultBuilder
    public enum Builder {
        public static func buildBlock() -> [IntentItemSection<Result>] { [] }
        public static func buildBlock(_ sections: IntentItemSection<Result>...) -> [IntentItemSection<Result>] {
            sections
        }
        public static func buildBlock(_ items: IntentItem<Result>...) -> [IntentItemSection<Result>] {
            [IntentItemSection(items: items)]
        }
    }

    public init(_ title: LocalizedStringResource? = nil, @IntentItem<Result>.Builder itemsBuilder: () -> [IntentItem<Result>]) {
        description = title.map { DisplayRepresentation(title: $0) }
        items = itemsBuilder()
    }

    public init(
        _ title: LocalizedStringResource, subtitle: LocalizedStringResource? = nil,
        image: DisplayRepresentation.Image? = nil, @IntentItem<Result>.Builder itemsBuilder: () -> [IntentItem<Result>]
    ) {
        description = DisplayRepresentation(title: title, subtitle: subtitle, image: image)
        items = itemsBuilder()
    }

    public init(items: [IntentItem<Result>]) {
        self.items = items
    }

    @available(*, deprecated, renamed: "init(_:items:)")
    public init(title: LocalizedStringResource, items: [IntentItem<Result>]) {
        description = DisplayRepresentation(title: title)
        self.items = items
    }

    public init(_ title: LocalizedStringResource, items: [IntentItem<Result>]) {
        description = DisplayRepresentation(title: title)
        self.items = items
    }

    public init(_ title: LocalizedStringResource, items: [Result]) {
        self.init(title, items: items.map(IntentItem.init(_:)))
    }
}

extension IntentItemSection: Sendable where Result: Sendable {}

/// Results in sections, with a label for the list.
public struct IntentItemCollection<Result: _IntentValue>: ResultsCollection {
    public var sections: [IntentItemSection<Result>]
    public var promptLabel: LocalizedStringResource?
    public var usesIndexedCollation: Bool

    public init(
        promptLabel: LocalizedStringResource? = nil, usesIndexedCollation: Bool = false,
        sections: [IntentItemSection<Result>]
    ) {
        self.sections = sections
        self.promptLabel = promptLabel
        self.usesIndexedCollation = usesIndexedCollation
    }

    public init(
        promptLabel: LocalizedStringResource? = nil, usesIndexedCollation: Bool = false,
        @IntentItemSection<Result>.Builder sectionsBuilder: () -> [IntentItemSection<Result>]
    ) {
        self.init(promptLabel: promptLabel, usesIndexedCollation: usesIndexedCollation, sections: sectionsBuilder())
    }

    public init(promptLabel: LocalizedStringResource? = nil, usesIndexedCollation: Bool = false, items: [Result]) {
        self.init(
            promptLabel: promptLabel, usesIndexedCollation: usesIndexedCollation,
            sections: [IntentItemSection(items: items.map(IntentItem.init(_:)))]
        )
    }

    /// Every section's values, in order.
    public var items: [Result.ValueType] {
        sections.flatMap { $0.items.compactMap { $0.value as? Result.ValueType } }
    }

    public static var empty: IntentItemCollection<Result> { IntentItemCollection(sections: []) }
}

extension IntentItemCollection: Sendable where Result: Sendable {}
