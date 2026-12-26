// The `EntityProperty` initializers that take an identifier, an authentication policy, a Spotlight key or the
// getter of a computed property (`@ComputedProperty` and `@DeferredProperty` make those). The property records
// its title, description, visibility and Spotlight attribute; Android has no system that reads its value
// through the getter or asks for authentication.

import CoreSpotlight

extension EntityProperty {
    public convenience init(title: LocalizedStringResource) {
        self.init(title: title, description: nil)
    }

    /// `title`, or the identifier in words.
    static func _title(_ title: LocalizedStringResource?, identifier: String?) -> LocalizedStringResource {
        title ?? LocalizedStringResource(String.LocalizationValue(identifier.map(_words) ?? ""))
    }

    public convenience init(
        title: LocalizedStringResource? = nil,
        description: LocalizedStringResource? = nil,
        authenticationPolicy: IntentAuthenticationPolicy? = nil,
        visibility: IntentVisibility? = nil
    ) {
        self.init(
            title: Self._title(title, identifier: nil), description: description,
            visibility: visibility ?? .default, indexingKey: nil
        )
    }

    public convenience init(
        title: LocalizedStringResource? = nil,
        description: LocalizedStringResource? = nil,
        authenticationPolicy: IntentAuthenticationPolicy? = nil,
        visibility: IntentVisibility? = nil,
        indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>
    ) {
        self.init(
            title: Self._title(title, identifier: nil), description: description,
            visibility: visibility ?? .default, indexingKey: indexingKey
        )
    }

    public convenience init(
        title: LocalizedStringResource? = nil,
        description: LocalizedStringResource? = nil,
        authenticationPolicy: IntentAuthenticationPolicy? = nil,
        visibility: IntentVisibility? = nil,
        customIndexingKey: CSCustomAttributeKey
    ) {
        self.init(
            title: Self._title(title, identifier: nil), description: description,
            visibility: visibility ?? .default, indexingKey: nil
        )
    }

    public convenience init(
        identifier: String,
        title: LocalizedStringResource? = nil,
        description: LocalizedStringResource? = nil,
        authenticationPolicy: IntentAuthenticationPolicy? = nil,
        visibility: IntentVisibility? = nil
    ) {
        self.init(
            title: Self._title(title, identifier: identifier), description: description,
            visibility: visibility ?? .default, indexingKey: nil
        )
    }

    public convenience init(
        identifier: String,
        title: LocalizedStringResource? = nil,
        description: LocalizedStringResource? = nil,
        authenticationPolicy: IntentAuthenticationPolicy? = nil,
        visibility: IntentVisibility? = nil,
        indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>
    ) {
        self.init(
            title: Self._title(title, identifier: identifier), description: description,
            visibility: visibility ?? .default, indexingKey: indexingKey
        )
    }

    public convenience init(
        identifier: String,
        title: LocalizedStringResource? = nil,
        description: LocalizedStringResource? = nil,
        authenticationPolicy: IntentAuthenticationPolicy? = nil,
        visibility: IntentVisibility? = nil,
        customIndexingKey: CSCustomAttributeKey
    ) {
        self.init(
            title: Self._title(title, identifier: identifier), description: description,
            visibility: visibility ?? .default, indexingKey: nil
        )
    }

    public convenience init<Entity: AppEntity>(
        identifier: String,
        title: LocalizedStringResource? = nil,
        description: LocalizedStringResource? = nil,
        authenticationPolicy: IntentAuthenticationPolicy? = nil,
        visibility: IntentVisibility? = nil,
        getter: KeyPath<Entity, Value>
    ) {
        self.init(
            title: Self._title(title, identifier: identifier), description: description,
            visibility: visibility ?? .default, indexingKey: nil
        )
    }

    public convenience init<Entity: AppEntity>(
        identifier: String,
        title: LocalizedStringResource? = nil,
        description: LocalizedStringResource? = nil,
        authenticationPolicy: IntentAuthenticationPolicy? = nil,
        visibility: IntentVisibility? = nil,
        getSetter: WritableKeyPath<Entity, Value>
    ) {
        self.init(
            title: Self._title(title, identifier: identifier), description: description,
            visibility: visibility ?? .default, indexingKey: nil
        )
    }

    public convenience init<Entity: AppEntity>(
        identifier: String,
        title: LocalizedStringResource? = nil,
        description: LocalizedStringResource? = nil,
        authenticationPolicy: IntentAuthenticationPolicy? = nil,
        visibility: IntentVisibility? = nil,
        asyncGetter: @escaping @Sendable (Entity) async throws -> Value
    ) {
        self.init(
            title: Self._title(title, identifier: identifier), description: description,
            visibility: visibility ?? .default, indexingKey: nil
        )
    }

    public convenience init<Entity: AppEntity>(
        identifier: String,
        title: LocalizedStringResource? = nil,
        description: LocalizedStringResource? = nil,
        authenticationPolicy: IntentAuthenticationPolicy? = nil,
        visibility: IntentVisibility? = nil,
        indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>,
        getter: KeyPath<Entity, Value>
    ) {
        self.init(
            title: Self._title(title, identifier: identifier), description: description,
            visibility: visibility ?? .default, indexingKey: indexingKey
        )
    }

    public convenience init<Entity: AppEntity>(
        identifier: String,
        title: LocalizedStringResource? = nil,
        description: LocalizedStringResource? = nil,
        authenticationPolicy: IntentAuthenticationPolicy? = nil,
        visibility: IntentVisibility? = nil,
        indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>,
        getSetter: WritableKeyPath<Entity, Value>
    ) {
        self.init(
            title: Self._title(title, identifier: identifier), description: description,
            visibility: visibility ?? .default, indexingKey: indexingKey
        )
    }

    public convenience init<Entity: AppEntity>(
        identifier: String,
        title: LocalizedStringResource? = nil,
        description: LocalizedStringResource? = nil,
        authenticationPolicy: IntentAuthenticationPolicy? = nil,
        visibility: IntentVisibility? = nil,
        indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>,
        asyncGetter: @escaping @Sendable (Entity) async throws -> Value
    ) {
        self.init(
            title: Self._title(title, identifier: identifier), description: description,
            visibility: visibility ?? .default, indexingKey: indexingKey
        )
    }

    public convenience init<Entity: AppEntity>(
        identifier: String,
        title: LocalizedStringResource? = nil,
        description: LocalizedStringResource? = nil,
        authenticationPolicy: IntentAuthenticationPolicy? = nil,
        visibility: IntentVisibility? = nil,
        customIndexingKey: CSCustomAttributeKey,
        getter: KeyPath<Entity, Value>
    ) {
        self.init(
            title: Self._title(title, identifier: identifier), description: description,
            visibility: visibility ?? .default, indexingKey: nil
        )
    }

    public convenience init<Entity: AppEntity>(
        identifier: String,
        title: LocalizedStringResource? = nil,
        description: LocalizedStringResource? = nil,
        authenticationPolicy: IntentAuthenticationPolicy? = nil,
        visibility: IntentVisibility? = nil,
        customIndexingKey: CSCustomAttributeKey,
        getSetter: WritableKeyPath<Entity, Value>
    ) {
        self.init(
            title: Self._title(title, identifier: identifier), description: description,
            visibility: visibility ?? .default, indexingKey: nil
        )
    }

    public convenience init<Entity: AppEntity>(
        identifier: String,
        title: LocalizedStringResource? = nil,
        description: LocalizedStringResource? = nil,
        authenticationPolicy: IntentAuthenticationPolicy? = nil,
        visibility: IntentVisibility? = nil,
        customIndexingKey: CSCustomAttributeKey,
        asyncGetter: @escaping @Sendable (Entity) async throws -> Value
    ) {
        self.init(
            title: Self._title(title, identifier: identifier), description: description,
            visibility: visibility ?? .default, indexingKey: nil
        )
    }

}

// The same initializers without the defaulted parameters, as iOS declares them too.
extension EntityProperty {
    public convenience init(customIndexingKey: CSCustomAttributeKey) {
        self.init(title: nil, description: nil, customIndexingKey: customIndexingKey)
    }

    public convenience init(title: LocalizedStringResource, customIndexingKey: CSCustomAttributeKey) {
        self.init(title: Optional(title), description: nil, customIndexingKey: customIndexingKey)
    }

    public convenience init<Entity: AppEntity>(identifier: String, getter: KeyPath<Entity, Value>) {
        self.init(identifier: identifier, title: nil, description: nil, getter: getter)
    }

    public convenience init<Entity: AppEntity>(identifier: String, getSetter: WritableKeyPath<Entity, Value>) {
        self.init(identifier: identifier, title: nil, description: nil, getSetter: getSetter)
    }

    public convenience init<Entity: AppEntity>(identifier: String, asyncGetter: @escaping @Sendable (Entity) async throws -> Value) {
        self.init(identifier: identifier, title: nil, description: nil, asyncGetter: asyncGetter)
    }

    public convenience init(identifier: String, indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>) {
        self.init(identifier: identifier, title: nil, description: nil, indexingKey: indexingKey)
    }

    public convenience init<Entity: AppEntity>(identifier: String, indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>, getter: KeyPath<Entity, Value>) {
        self.init(identifier: identifier, title: nil, description: nil, indexingKey: indexingKey, getter: getter)
    }

    public convenience init<Entity: AppEntity>(identifier: String, indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>, getSetter: WritableKeyPath<Entity, Value>) {
        self.init(identifier: identifier, title: nil, description: nil, indexingKey: indexingKey, getSetter: getSetter)
    }

    public convenience init<Entity: AppEntity>(identifier: String, indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>, asyncGetter: @escaping @Sendable (Entity) async throws -> Value) {
        self.init(identifier: identifier, title: nil, description: nil, indexingKey: indexingKey, asyncGetter: asyncGetter)
    }

    public convenience init(identifier: String, customIndexingKey: CSCustomAttributeKey) {
        self.init(identifier: identifier, title: nil, description: nil, customIndexingKey: customIndexingKey)
    }

    public convenience init<Entity: AppEntity>(identifier: String, customIndexingKey: CSCustomAttributeKey, getter: KeyPath<Entity, Value>) {
        self.init(identifier: identifier, title: nil, description: nil, customIndexingKey: customIndexingKey, getter: getter)
    }

    public convenience init<Entity: AppEntity>(identifier: String, customIndexingKey: CSCustomAttributeKey, getSetter: WritableKeyPath<Entity, Value>) {
        self.init(identifier: identifier, title: nil, description: nil, customIndexingKey: customIndexingKey, getSetter: getSetter)
    }

    public convenience init<Entity: AppEntity>(identifier: String, customIndexingKey: CSCustomAttributeKey, asyncGetter: @escaping @Sendable (Entity) async throws -> Value) {
        self.init(identifier: identifier, title: nil, description: nil, customIndexingKey: customIndexingKey, asyncGetter: asyncGetter)
    }

    public convenience init<Entity: AppEntity>(identifier: String, title: LocalizedStringResource, getter: KeyPath<Entity, Value>) {
        self.init(identifier: identifier, title: Optional(title), description: nil, getter: getter)
    }

    public convenience init<Entity: AppEntity>(identifier: String, title: LocalizedStringResource, getSetter: WritableKeyPath<Entity, Value>) {
        self.init(identifier: identifier, title: Optional(title), description: nil, getSetter: getSetter)
    }

    public convenience init<Entity: AppEntity>(identifier: String, title: LocalizedStringResource, asyncGetter: @escaping @Sendable (Entity) async throws -> Value) {
        self.init(identifier: identifier, title: Optional(title), description: nil, asyncGetter: asyncGetter)
    }

    public convenience init(identifier: String, title: LocalizedStringResource, indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>) {
        self.init(identifier: identifier, title: Optional(title), description: nil, indexingKey: indexingKey)
    }

    public convenience init<Entity: AppEntity>(identifier: String, title: LocalizedStringResource, indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>, getter: KeyPath<Entity, Value>) {
        self.init(identifier: identifier, title: Optional(title), description: nil, indexingKey: indexingKey, getter: getter)
    }

    public convenience init<Entity: AppEntity>(identifier: String, title: LocalizedStringResource, indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>, getSetter: WritableKeyPath<Entity, Value>) {
        self.init(identifier: identifier, title: Optional(title), description: nil, indexingKey: indexingKey, getSetter: getSetter)
    }

    public convenience init<Entity: AppEntity>(identifier: String, title: LocalizedStringResource, indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>, asyncGetter: @escaping @Sendable (Entity) async throws -> Value) {
        self.init(identifier: identifier, title: Optional(title), description: nil, indexingKey: indexingKey, asyncGetter: asyncGetter)
    }

    public convenience init(identifier: String, title: LocalizedStringResource, customIndexingKey: CSCustomAttributeKey) {
        self.init(identifier: identifier, title: Optional(title), description: nil, customIndexingKey: customIndexingKey)
    }

    public convenience init<Entity: AppEntity>(identifier: String, title: LocalizedStringResource, customIndexingKey: CSCustomAttributeKey, getter: KeyPath<Entity, Value>) {
        self.init(identifier: identifier, title: Optional(title), description: nil, customIndexingKey: customIndexingKey, getter: getter)
    }

    public convenience init<Entity: AppEntity>(identifier: String, title: LocalizedStringResource, customIndexingKey: CSCustomAttributeKey, getSetter: WritableKeyPath<Entity, Value>) {
        self.init(identifier: identifier, title: Optional(title), description: nil, customIndexingKey: customIndexingKey, getSetter: getSetter)
    }

    public convenience init<Entity: AppEntity>(identifier: String, title: LocalizedStringResource, customIndexingKey: CSCustomAttributeKey, asyncGetter: @escaping @Sendable (Entity) async throws -> Value) {
        self.init(identifier: identifier, title: Optional(title), description: nil, customIndexingKey: customIndexingKey, asyncGetter: asyncGetter)
    }

}

// A property encodes as its value alone (nil while unset), so a Codable entity's properties round-trip; the title
// and the other options come from the entity's declaration, not the data.
extension EntityProperty: Codable where Value: Codable {
    public final func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        if let value = _currentValue {
            try container.encode(value)
        } else {
            try container.encodeNil()
        }
    }

    public convenience init(from decoder: any Decoder) throws {
        self.init(title: "")
        let container = try decoder.singleValueContainer()
        if !container.decodeNil() {
            wrappedValue = try container.decode(Value.self)
        }
    }
}
