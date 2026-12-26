// The AppIntents macros, implemented in AppIntentsMacros (built for the build machine). The schema macros conform
// the type to its schema's protocols and record the schema; the property macros give an entity's computed
// properties an `EntityProperty` each, as `@Property` does for stored ones.

import CoreSpotlight

// MARK: Schemas

@attached(memberAttribute)
@attached(
    extension,
    conformances: AppIntent, AssistantSchemaIntent, ShowInAppSearchResultsIntent, OpenIntent, DeleteIntent,
    AudioPlaybackIntent, AudioRecordingIntent, LiveActivityIntent, URLRepresentableIntent,
    names: named(__appSchemaIntent)
)
public macro AppIntent<T>(schema: T) = #externalMacro(module: "AppIntentsMacros", type: "AppIntentMacro")
where T: AppSchemaIntent

@attached(extension, conformances: ToolIntent)
public macro AppIntent(_ traits: AppIntentTraits) = #externalMacro(module: "AppIntentsMacros", type: "AppIntentMacro")

@attached(memberAttribute)
@attached(
    extension,
    conformances: ToolIntent, AppIntent, AssistantSchemaIntent, ShowInAppSearchResultsIntent, OpenIntent,
    DeleteIntent, AudioPlaybackIntent, AudioRecordingIntent, LiveActivityIntent, URLRepresentableIntent,
    names: named(__appSchemaIntent)
)
public macro AppIntent<T>(_ traits: AppIntentTraits, schema: T) = #externalMacro(module: "AppIntentsMacros", type: "AppIntentMacro")
where T: AppSchemaIntent

@attached(memberAttribute)
@attached(
    extension,
    conformances: AppEntity, AssistantSchemaEntity, FileEntity, UniqueAppEntity, URLRepresentableEntity,
    names: named(__appSchemaEntity)
)
public macro AppEntity<T>(schema: T) = #externalMacro(module: "AppIntentsMacros", type: "AppEntityMacro")
where T: AppSchemaEntity

@attached(extension, conformances: GenerableEntity)
public macro AppEntity(_ traits: AppEntityTraits) = #externalMacro(module: "AppIntentsMacros", type: "AppEntityMacro")

@attached(memberAttribute)
@attached(
    extension,
    conformances: GenerableEntity, AppEntity, AssistantSchemaEntity, FileEntity, UniqueAppEntity,
    URLRepresentableEntity, names: named(__appSchemaEntity)
)
public macro AppEntity<T>(_ traits: AppEntityTraits, schema: T) = #externalMacro(module: "AppIntentsMacros", type: "AppEntityMacro")
where T: AppSchemaEntity

@attached(extension, conformances: AppEnum, AssistantSchemaEnum, names: named(__appSchemaEnum))
public macro AppEnum<T>(schema: T) = #externalMacro(module: "AppIntentsMacros", type: "AppEnumMacro")
where T: AppSchemaEnum

@available(*, deprecated, renamed: "AppEntity")
@attached(memberAttribute)
@attached(extension, conformances: AppEntity, AssistantSchemaEntity, names: named(__assistantSchemaEntity))
public macro AssistantEntity<T>(schema: T) = #externalMacro(module: "AppIntentsMacros", type: "AssistantEntityMacros")
where T: AssistantSchemas.Entity

@available(*, deprecated, renamed: "AppEnum")
@attached(extension, conformances: AssistantSchemaEnum, names: named(__assistantSchemaEnum))
public macro AssistantEnum<T>(schema: T) = #externalMacro(module: "AppIntentsMacros", type: "AssistantEnumMacros")
where T: AssistantSchemas.Enum

@available(*, deprecated, renamed: "AppIntent")
@attached(memberAttribute)
@attached(
    extension, conformances: AssistantSchemaIntent, ShowInAppSearchResultsIntent, names: named(__assistantSchemaIntent)
)
public macro AssistantIntent<T>(schema: T) = #externalMacro(module: "AppIntentsMacros", type: "AssistantIntentMacros")
where T: AssistantSchemas.Intent

// MARK: Entity properties

@attached(peer, names: prefixed(`$`), prefixed(`_`))
@attached(accessor, names: named(get), named(set))
public macro ComputedProperty() = #externalMacro(module: "AppIntentsMacros", type: "EntityPropertyMacro")

@attached(peer, names: prefixed(`$`), prefixed(`_`))
@attached(accessor, names: named(get), named(set))
public macro ComputedProperty(title: LocalizedStringResource) = #externalMacro(module: "AppIntentsMacros", type: "EntityPropertyMacro")

@attached(peer, names: prefixed(`$`), prefixed(`_`))
@attached(accessor, names: named(get), named(set))
public macro ComputedProperty(indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>) = #externalMacro(module: "AppIntentsMacros", type: "EntityPropertyMacro")

@attached(peer, names: prefixed(`$`), prefixed(`_`))
@attached(accessor, names: named(get), named(set))
public macro ComputedProperty(
    title: LocalizedStringResource, indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>
) = #externalMacro(module: "AppIntentsMacros", type: "EntityPropertyMacro")

@attached(peer, names: prefixed(`$`), prefixed(`_`))
@attached(accessor, names: named(get), named(set))
public macro ComputedProperty(customIndexingKey: CSCustomAttributeKey) = #externalMacro(module: "AppIntentsMacros", type: "EntityPropertyMacro")

@attached(peer, names: prefixed(`$`), prefixed(`_`))
@attached(accessor, names: named(get), named(set))
public macro ComputedProperty(
    title: LocalizedStringResource, customIndexingKey: CSCustomAttributeKey
) = #externalMacro(module: "AppIntentsMacros", type: "EntityPropertyMacro")

@attached(peer, names: prefixed(`$`), prefixed(`_`))
@attached(accessor, names: named(get), named(set))
public macro ComputedProperty(
    title: LocalizedStringResource? = nil, description: LocalizedStringResource? = nil,
    authenticationPolicy: IntentAuthenticationPolicy? = nil, visibility: IntentVisibility? = nil
) = #externalMacro(module: "AppIntentsMacros", type: "EntityPropertyMacro")

@attached(peer, names: prefixed(`$`), prefixed(`_`))
@attached(accessor, names: named(get), named(set))
public macro ComputedProperty(
    title: LocalizedStringResource? = nil, description: LocalizedStringResource? = nil,
    authenticationPolicy: IntentAuthenticationPolicy? = nil, visibility: IntentVisibility? = nil,
    indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>
) = #externalMacro(module: "AppIntentsMacros", type: "EntityPropertyMacro")

@attached(peer, names: prefixed(`$`), prefixed(`_`))
@attached(accessor, names: named(get), named(set))
public macro ComputedProperty(
    title: LocalizedStringResource? = nil, description: LocalizedStringResource? = nil,
    authenticationPolicy: IntentAuthenticationPolicy? = nil, visibility: IntentVisibility? = nil,
    customIndexingKey: CSCustomAttributeKey
) = #externalMacro(module: "AppIntentsMacros", type: "EntityPropertyMacro")

@attached(peer, names: prefixed(`$`), prefixed(`_`))
@attached(accessor, names: named(get), named(set))
public macro DeferredProperty() = #externalMacro(module: "AppIntentsMacros", type: "EntityPropertyMacro")

@attached(peer, names: prefixed(`$`), prefixed(`_`))
@attached(accessor, names: named(get), named(set))
public macro DeferredProperty(title: LocalizedStringResource) = #externalMacro(module: "AppIntentsMacros", type: "EntityPropertyMacro")

@attached(peer, names: prefixed(`$`), prefixed(`_`))
@attached(accessor, names: named(get), named(set))
public macro DeferredProperty(indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>) = #externalMacro(module: "AppIntentsMacros", type: "EntityPropertyMacro")

@attached(peer, names: prefixed(`$`), prefixed(`_`))
@attached(accessor, names: named(get), named(set))
public macro DeferredProperty(
    title: LocalizedStringResource, indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>
) = #externalMacro(module: "AppIntentsMacros", type: "EntityPropertyMacro")

@attached(peer, names: prefixed(`$`), prefixed(`_`))
@attached(accessor, names: named(get), named(set))
public macro DeferredProperty(
    title: LocalizedStringResource? = nil, description: LocalizedStringResource? = nil,
    authenticationPolicy: IntentAuthenticationPolicy? = nil, visibility: IntentVisibility? = nil
) = #externalMacro(module: "AppIntentsMacros", type: "EntityPropertyMacro")

@attached(peer, names: prefixed(`$`), prefixed(`_`))
@attached(accessor, names: named(get), named(set))
public macro DeferredProperty(
    title: LocalizedStringResource? = nil, description: LocalizedStringResource? = nil,
    authenticationPolicy: IntentAuthenticationPolicy? = nil, visibility: IntentVisibility? = nil,
    indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>
) = #externalMacro(module: "AppIntentsMacros", type: "EntityPropertyMacro")

// MARK: Union values

/// Makes an enum of entity or value payloads (`case person(PersonEntity)`) a union value: a `Cases` enum of its
/// case names, which the system shows one by one.
@attached(extension, conformances: _IntentValueRepresentable, AppUnionValue, names: arbitrary)
public macro UnionValue() = #externalMacro(module: "AppIntentsMacros", type: "_UnionValueMacro")
