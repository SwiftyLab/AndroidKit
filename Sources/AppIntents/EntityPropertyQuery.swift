// Queries that find entities by their properties: the comparisons a property supports (equal to, contains,
// between, …), each with the transform that turns a value into the app's own query term (a predicate, a SQL
// clause), and the properties results can be sorted by. On iOS the system builds the terms from the user's
// filter; on Android nothing does, but the declarations compile and keep their transforms.

/// How a query's terms combine.
@frozen
public enum EntityQueryComparatorMode: Hashable, Sendable {
    case and
    case or
}

/// A comparison a property supports, with the transform that makes the app's query term of the value compared.
public class EntityQueryComparator<Property, PropertyType, InputType, ComparatorMappingType>
where Property: EntityProperty<PropertyType>, PropertyType: _IntentValue & Sendable, InputType: _IntentValue {
    /// What the comparison is, such as "equalTo".
    let kind: String
    /// Makes the term: takes the value compared, or for `IsBetweenComparator` the two bounds.
    let transform: Any
    /// The resolvers that turn the value the user gives into the property's type.
    let resolvers: [any Resolver]

    init(kind: String, transform: Any, resolvers: [any Resolver] = []) {
        self.kind = kind
        self.transform = transform
        self.resolvers = resolvers
    }

    /// The term for `value`, when it's of the comparison's input type.
    func _term(for value: Any) -> ComparatorMappingType? {
        guard let value = value as? InputType, let transform = transform as? (InputType) -> ComparatorMappingType
        else { return nil }
        return transform(value)
    }
}

/// Is equal to a value.
public final class EqualToComparator<Property, PropertyType, ComparatorMappingType>:
    EntityQueryComparator<Property, PropertyType, PropertyType, ComparatorMappingType>
where Property: EntityProperty<PropertyType>, PropertyType: _IntentValue & Equatable & Sendable {
    public init(mappingTransform: @escaping (PropertyType) -> ComparatorMappingType) {
        super.init(kind: "equalTo", transform: mappingTransform)
    }

    public init<Spec: ResolverSpecification>(
        @ResolverSpecificationBuilder<PropertyType.UnwrappedType> withResolvers resolvers: @escaping () -> Spec,
        mappingTransform: @escaping (PropertyType) -> ComparatorMappingType
    ) {
        super.init(kind: "equalTo", transform: mappingTransform, resolvers: Array(resolvers()))
    }
}

/// Isn't equal to a value.
public final class NotEqualToComparator<Property, PropertyType, ComparatorMappingType>:
    EntityQueryComparator<Property, PropertyType, PropertyType, ComparatorMappingType>
where Property: EntityProperty<PropertyType>, PropertyType: _IntentValue & Equatable & Sendable {
    public init(mappingTransform: @escaping (PropertyType) -> ComparatorMappingType) {
        super.init(kind: "notEqualTo", transform: mappingTransform)
    }

    public init<Spec: ResolverSpecification>(
        @ResolverSpecificationBuilder<PropertyType.UnwrappedType> withResolvers resolvers: @escaping () -> Spec,
        mappingTransform: @escaping (PropertyType) -> ComparatorMappingType
    ) {
        super.init(kind: "notEqualTo", transform: mappingTransform, resolvers: Array(resolvers()))
    }
}

/// Is less than a value.
public final class LessThanComparator<Property, PropertyType, ComparatorMappingType>:
    EntityQueryComparator<Property, PropertyType, PropertyType.UnwrappedType, ComparatorMappingType>
where Property: EntityProperty<PropertyType>, PropertyType: _IntentValue & Sendable, PropertyType.UnwrappedType: Comparable {
    public init(mappingTransform: @escaping (PropertyType.UnwrappedType) -> ComparatorMappingType) {
        super.init(kind: "lessThan", transform: mappingTransform)
    }

    public init<Spec: ResolverSpecification>(
        @ResolverSpecificationBuilder<PropertyType.UnwrappedType> withResolvers resolvers: @escaping () -> Spec,
        mappingTransform: @escaping (PropertyType.UnwrappedType) -> ComparatorMappingType
    ) {
        super.init(kind: "lessThan", transform: mappingTransform, resolvers: Array(resolvers()))
    }
}

/// Is less than or equal to a value.
public final class LessThanOrEqualToComparator<Property, PropertyType, ComparatorMappingType>:
    EntityQueryComparator<Property, PropertyType, PropertyType.UnwrappedType, ComparatorMappingType>
where Property: EntityProperty<PropertyType>, PropertyType: _IntentValue & Sendable, PropertyType.UnwrappedType: Comparable {
    public init(mappingTransform: @escaping (PropertyType.UnwrappedType) -> ComparatorMappingType) {
        super.init(kind: "lessThanOrEqualTo", transform: mappingTransform)
    }

    public init<Spec: ResolverSpecification>(
        @ResolverSpecificationBuilder<PropertyType.UnwrappedType> withResolvers resolvers: @escaping () -> Spec,
        mappingTransform: @escaping (PropertyType.UnwrappedType) -> ComparatorMappingType
    ) {
        super.init(kind: "lessThanOrEqualTo", transform: mappingTransform, resolvers: Array(resolvers()))
    }
}

/// Is greater than a value.
public final class GreaterThanComparator<Property, PropertyType, ComparatorMappingType>:
    EntityQueryComparator<Property, PropertyType, PropertyType.UnwrappedType, ComparatorMappingType>
where Property: EntityProperty<PropertyType>, PropertyType: _IntentValue & Sendable, PropertyType.UnwrappedType: Comparable {
    public init(mappingTransform: @escaping (PropertyType.UnwrappedType) -> ComparatorMappingType) {
        super.init(kind: "greaterThan", transform: mappingTransform)
    }

    public init<Spec: ResolverSpecification>(
        @ResolverSpecificationBuilder<PropertyType.UnwrappedType> withResolvers resolvers: @escaping () -> Spec,
        mappingTransform: @escaping (PropertyType.UnwrappedType) -> ComparatorMappingType
    ) {
        super.init(kind: "greaterThan", transform: mappingTransform, resolvers: Array(resolvers()))
    }
}

/// Is greater than or equal to a value.
public final class GreaterThanOrEqualToComparator<Property, PropertyType, ComparatorMappingType>:
    EntityQueryComparator<Property, PropertyType, PropertyType.UnwrappedType, ComparatorMappingType>
where Property: EntityProperty<PropertyType>, PropertyType: _IntentValue & Sendable, PropertyType.UnwrappedType: Comparable {
    public init(mappingTransform: @escaping (PropertyType.UnwrappedType) -> ComparatorMappingType) {
        super.init(kind: "greaterThanOrEqualTo", transform: mappingTransform)
    }

    public init<Spec: ResolverSpecification>(
        @ResolverSpecificationBuilder<PropertyType.UnwrappedType> withResolvers resolvers: @escaping () -> Spec,
        mappingTransform: @escaping (PropertyType.UnwrappedType) -> ComparatorMappingType
    ) {
        super.init(kind: "greaterThanOrEqualTo", transform: mappingTransform, resolvers: Array(resolvers()))
    }
}

/// Is between two values.
public final class IsBetweenComparator<Property, PropertyType, InputType, ComparatorMappingType>:
    EntityQueryComparator<Property, PropertyType, InputType, ComparatorMappingType>
where Property: EntityProperty<PropertyType>, PropertyType: _IntentValue & Sendable, InputType: Comparable,
    InputType == PropertyType.UnwrappedType
{
    public init(mappingTransform: @escaping (InputType, InputType) -> ComparatorMappingType) {
        super.init(kind: "isBetween", transform: mappingTransform)
    }

    public init<Spec: ResolverSpecification>(
        @ResolverSpecificationBuilder<InputType> withResolvers resolvers: @escaping () -> Spec,
        mappingTransform: @escaping (InputType, InputType) -> ComparatorMappingType
    ) {
        super.init(kind: "isBetween", transform: mappingTransform, resolvers: Array(resolvers()))
    }

    /// The term for the two bounds.
    func _term(between lower: InputType, and upper: InputType) -> ComparatorMappingType? {
        (transform as? (InputType, InputType) -> ComparatorMappingType)?(lower, upper)
    }
}

/// Contains a value: text that contains text, or a collection that contains an element.
public final class ContainsComparator<Property, PropertyType, InputType, ComparatorMappingType>:
    EntityQueryComparator<Property, PropertyType, InputType, ComparatorMappingType>
where Property: EntityProperty<PropertyType>, PropertyType: _IntentValue & Sendable, InputType: _IntentValue {
    public init(mappingTransform: @escaping (InputType) -> ComparatorMappingType)
    where PropertyType: Sequence, InputType: Equatable, InputType == PropertyType.Element {
        super.init(kind: "contains", transform: mappingTransform)
    }

    public init<Spec: ResolverSpecification>(
        @ResolverSpecificationBuilder<PropertyType.UnwrappedType> withResolvers resolvers: @escaping () -> Spec,
        mappingTransform: @escaping (InputType) -> ComparatorMappingType
    ) where PropertyType: Sequence, InputType: Equatable, InputType == PropertyType.Element {
        super.init(kind: "contains", transform: mappingTransform, resolvers: Array(resolvers()))
    }

    public init(mappingTransform: @escaping (InputType) -> ComparatorMappingType)
    where PropertyType: ExpressibleByNilLiteral, InputType == String, PropertyType.UnwrappedType == String {
        super.init(kind: "contains", transform: mappingTransform)
    }

    public init<Spec: ResolverSpecification>(
        @ResolverSpecificationBuilder<String> withResolvers resolvers: @escaping () -> Spec,
        mappingTransform: @escaping (InputType) -> ComparatorMappingType
    ) where PropertyType: ExpressibleByNilLiteral, InputType == String, PropertyType.UnwrappedType == String {
        super.init(kind: "contains", transform: mappingTransform, resolvers: Array(resolvers()))
    }
}

/// Text that starts with text.
public final class HasPrefixComparator<Property, PropertyType, InputType, ComparatorMappingType>:
    EntityQueryComparator<Property, PropertyType, InputType, ComparatorMappingType>
where Property: EntityProperty<PropertyType>, PropertyType: _IntentValue & Sendable, InputType: _IntentValue {
    public init(mappingTransform: @escaping (InputType) -> ComparatorMappingType)
    where Property: EntityProperty<String>, PropertyType == String, InputType == String {
        super.init(kind: "hasPrefix", transform: mappingTransform)
    }

    public init<Spec: ResolverSpecification>(
        @ResolverSpecificationBuilder<String.UnwrappedType> withResolvers resolvers: @escaping () -> Spec,
        mappingTransform: @escaping (InputType) -> ComparatorMappingType
    ) where Property: EntityProperty<String>, PropertyType == String, InputType == String {
        super.init(kind: "hasPrefix", transform: mappingTransform, resolvers: Array(resolvers()))
    }
}

/// Text that ends with text.
public final class HasSuffixComparator<Property, PropertyType, InputType, ComparatorMappingType>:
    EntityQueryComparator<Property, PropertyType, InputType, ComparatorMappingType>
where Property: EntityProperty<PropertyType>, PropertyType: _IntentValue & Sendable, InputType: _IntentValue {
    public init(mappingTransform: @escaping (InputType) -> ComparatorMappingType)
    where Property: EntityProperty<String>, PropertyType == String, InputType == String {
        super.init(kind: "hasSuffix", transform: mappingTransform)
    }

    public init<Spec: ResolverSpecification>(
        @ResolverSpecificationBuilder<String.UnwrappedType> withResolvers resolvers: @escaping () -> Spec,
        mappingTransform: @escaping (InputType) -> ComparatorMappingType
    ) where Property: EntityProperty<String>, PropertyType == String, InputType == String {
        super.init(kind: "hasSuffix", transform: mappingTransform, resolvers: Array(resolvers()))
    }
}

/// A comparison of a property, whatever its input type.
public struct AnyEntityQueryComparator<Entity, Subject, Property, PropertyType, ComparatorMappingType>
where Property: EntityProperty<PropertyType>, PropertyType: _IntentValue & Sendable {
    let kind: String
    let term: (Any) -> ComparatorMappingType?

    init<InputType>(_ comparator: EntityQueryComparator<Property, PropertyType, InputType, ComparatorMappingType>) {
        kind = comparator.kind
        term = comparator._term(for:)
    }
}

/// Lists a property's comparisons.
@resultBuilder
public enum EntityQueryComparatorsBuilder<Entity: AppEntity, Subject: AppEntity, Property, PropertyType,
    ComparatorMappingType>
where Property: EntityProperty<PropertyType>, PropertyType: _IntentValue & Sendable {
    public typealias Component = AnyEntityQueryComparator<Entity, Subject, Property, PropertyType, ComparatorMappingType>

    public static func buildExpression(
        _ expression: EntityQueryComparator<Property, PropertyType, PropertyType, ComparatorMappingType>
    ) -> AnyEntityQueryComparator<Entity, Subject, Property, PropertyType, ComparatorMappingType> {
        AnyEntityQueryComparator(expression)
    }

    public static func buildExpression(
        _ expression: EntityQueryComparator<Property, PropertyType, PropertyType.UnwrappedType, ComparatorMappingType>
    ) -> AnyEntityQueryComparator<Entity, Subject, Property, PropertyType, ComparatorMappingType>
    where PropertyType: ExpressibleByNilLiteral {
        AnyEntityQueryComparator(expression)
    }

    public static func buildExpression<InputType: _IntentValue>(
        _ expression: ContainsComparator<Property, PropertyType, InputType, ComparatorMappingType>
    ) -> AnyEntityQueryComparator<Entity, Subject, Property, PropertyType, ComparatorMappingType> {
        AnyEntityQueryComparator(expression)
    }

    public static func buildExpression<InputType: Comparable>(
        _ expression: IsBetweenComparator<Property, PropertyType, InputType, ComparatorMappingType>
    ) -> AnyEntityQueryComparator<Entity, Subject, Property, PropertyType, ComparatorMappingType>
    where InputType == PropertyType.UnwrappedType {
        AnyEntityQueryComparator(expression)
    }

    public static func buildBlock(
        _ components: AnyEntityQueryComparator<Entity, Subject, Property, PropertyType, ComparatorMappingType>...
    ) -> [AnyEntityQueryComparator<Entity, Subject, Property, PropertyType, ComparatorMappingType>] {
        components
    }
}

/// A property a query can filter on, whatever its type.
public class EntityQueryPropertyDeclaration<Entity, ComparatorMappingType> {
    /// The property, from the entity.
    let keyPath: AnyKeyPath
    /// The kinds of comparison it supports, in order.
    let comparatorKinds: [String]
    let terms: [(Any) -> ComparatorMappingType?]

    init(keyPath: AnyKeyPath, comparatorKinds: [String], terms: [(Any) -> ComparatorMappingType?]) {
        self.keyPath = keyPath
        self.comparatorKinds = comparatorKinds
        self.terms = terms
    }

    /// The app's term for comparing the property with `value` by the comparison of kind `kind`.
    func _term(_ kind: String, _ value: Any) -> ComparatorMappingType? {
        guard let index = comparatorKinds.firstIndex(of: kind) else { return nil }
        return terms[index](value)
    }
}

/// A property a query can filter on, with its comparisons. `Subject` is the entity that has the property, which
/// can be another entity reached from the queried one.
public final class EntityQueryProperty<Entity: AppEntity, Subject: AppEntity, Property, PropertyType, ComparatorMappingType>:
    EntityQueryPropertyDeclaration<Entity, ComparatorMappingType>
where Property: EntityProperty<PropertyType>, PropertyType: _IntentValue & Sendable {
    public typealias QueryComparators = [AnyEntityQueryComparator<Entity, Subject, Property, PropertyType, ComparatorMappingType>]

    public init(
        _ keyPath: KeyPath<Subject, Property>, entityProvider: @escaping (Entity) -> Subject,
        @EntityQueryComparatorsBuilder<Entity, Subject, Property, PropertyType, ComparatorMappingType>
        comparators: () -> EntityQueryProperty<Entity, Subject, Property, PropertyType, ComparatorMappingType>.QueryComparators
    ) {
        let list = comparators()
        super.init(keyPath: keyPath, comparatorKinds: list.map(\.kind), terms: list.map(\.term))
    }

    public convenience init(
        _ keyPath: KeyPath<Subject, Property>,
        @EntityQueryComparatorsBuilder<Entity, Entity, Property, PropertyType, ComparatorMappingType>
        comparators: () -> EntityQueryProperty<Entity, Subject, Property, PropertyType, ComparatorMappingType>.QueryComparators
    ) where Entity == Subject {
        self.init(keyPath, entityProvider: { $0 }, comparators: comparators)
    }
}

/// Lists a query's properties.
@resultBuilder
public enum EntityQueryPropertiesBuilder<Entity: AppEntity, ComparatorMappingType> {
    public static func buildExpression(_ expression: EntityQueryPropertyDeclaration<Entity, ComparatorMappingType>)
        -> EntityQueryPropertyDeclaration<Entity, ComparatorMappingType>
    {
        expression
    }

    public static func buildBlock(_ components: EntityQueryPropertyDeclaration<Entity, ComparatorMappingType>...)
        -> [EntityQueryPropertyDeclaration<Entity, ComparatorMappingType>]
    {
        components
    }
}

/// The properties a query can filter on.
public struct EntityQueryProperties<Entity: AppEntity, ComparatorMappingType> {
    let properties: [EntityQueryPropertyDeclaration<Entity, ComparatorMappingType>]

    public init(
        @EntityQueryPropertiesBuilder<Entity, ComparatorMappingType>
        properties: () -> [EntityQueryPropertyDeclaration<Entity, ComparatorMappingType>]
    ) {
        self.properties = properties()
    }

    public subscript(index: Int) -> EntityQueryPropertyDeclaration<Entity, ComparatorMappingType> { properties[index] }

    /// The app's term for comparing the property at `keyPath` with `value` by the comparison of kind `kind`.
    func _term(_ keyPath: AnyKeyPath, _ kind: String, _ value: Any) -> ComparatorMappingType? {
        properties.first { $0.keyPath == keyPath }?._term(kind, value)
    }
}

/// How to sort a query's results: by a property, ascending or descending.
public struct EntityQuerySort<Entity: AppEntity> {
    @frozen
    public enum Ordering: Hashable, Sendable {
        case ascending
        case descending
    }

    public let by: PartialKeyPath<Entity>
    public let order: EntityQuerySort<Entity>.Ordering

    init(by: PartialKeyPath<Entity>, order: EntityQuerySort<Entity>.Ordering) {
        self.by = by
        self.order = order
    }
}

/// A property a query's results can be sorted by.
public struct EntityQuerySortableByProperty<Entity: AppEntity> {
    let keyPath: PartialKeyPath<Entity>

    public init<Property: AnyIntentValue>(_ keyPath: KeyPath<Entity, Property>) {
        self.keyPath = keyPath
    }
}

/// Lists the properties a query's results can be sorted by.
@resultBuilder
public enum EntityQuerySortingOptionsBuilder<Entity: AppEntity> {
    public static func buildExpression(_ expression: EntityQuerySortableByProperty<Entity>)
        -> EntityQuerySortableByProperty<Entity>
    {
        expression
    }

    public static func buildBlock(_ components: EntityQuerySortableByProperty<Entity>...)
        -> [EntityQuerySortableByProperty<Entity>]
    {
        components
    }
}

/// The properties a query's results can be sorted by.
public struct EntityQuerySortingOptions<Entity: AppEntity> {
    let options: [EntityQuerySortableByProperty<Entity>]

    public init() {
        options = []
    }

    public init(@EntityQuerySortingOptionsBuilder<Entity> content: () -> [EntityQuerySortableByProperty<Entity>]) {
        options = content()
    }

    public subscript(index: Int) -> EntityQuerySortableByProperty<Entity> { options[index] }
}

/// A query that finds entities by comparing their properties.
public protocol EntityPropertyQuery: EntityQuery {
    associatedtype ComparatorMappingType
    static var properties: QueryProperties { get }
    static var sortingOptions: SortingOptions { get }
    func entities(
        matching comparators: [ComparatorMappingType], mode: ComparatorMode, sortedBy: [EntityQuerySort<Entity>],
        limit: Int?
    ) async throws -> Result
}

extension EntityPropertyQuery {
    public typealias ComparatorMode = EntityQueryComparatorMode
    public typealias QueryProperties = EntityQueryProperties<Entity, ComparatorMappingType>
    public typealias Property = EntityQueryProperty
    public typealias SortingOptions = EntityQuerySortingOptions<Entity>
    public typealias SortableBy = EntityQuerySortableByProperty<Entity>
    public typealias Sort = EntityQuerySort

    /// No description of the "Find" intent the system makes of the query, by default.
    public static var findIntentDescription: IntentDescription? { nil }
}
