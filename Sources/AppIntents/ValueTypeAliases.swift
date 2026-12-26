// The associated types of AppIntents' value types, spelled out as iOS's are (they'd otherwise be inferred).

extension IntentWidgetFamily: _IntentValue {
    public typealias Specification = EmptyResolverSpecification<IntentWidgetFamily>
    public typealias UnwrappedType = IntentWidgetFamily
    public typealias ValueType = IntentWidgetFamily
    public static var defaultResolverSpecification: EmptyResolverSpecification<IntentWidgetFamily> {
        EmptyResolverSpecification()
    }
}

extension StringSearchScope {
    public typealias Specification = EmptyResolverSpecification<StringSearchScope>
    public typealias ValueType = StringSearchScope
}

extension VideoCategory {
    public typealias Specification = EmptyResolverSpecification<VideoCategory>
    public typealias ValueType = VideoCategory
}

extension Measurement {
    public typealias Specification = EmptyResolverSpecification<Measurement<UnitType>>
    public typealias UnwrappedType = Measurement<UnitType>
    public typealias ValueType = Measurement<UnitType>
}

extension EntityCollection {
    public typealias Element = Entity.ID
    public typealias ArrayLiteralElement = Entity.ID
}

extension PersonNameComponents: _IntentValue, DisplayRepresentable {
    public typealias Specification = EmptyResolverSpecification<PersonNameComponents>
    public static var defaultResolverSpecification: EmptyResolverSpecification<PersonNameComponents> {
        EmptyResolverSpecification()
    }
}
