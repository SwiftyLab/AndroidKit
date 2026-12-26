// An entity's snippet: what the system shows for an entity, built with `EntitySnippetContentBuilder`. It's kept as
// declared; nothing shows it on Android.

/// What a snippet-representable entity shows.
public protocol SnippetRepresentableEntity: AppEntity {
    typealias Snippet = EntitySnippetContent<Self>
    associatedtype Body: EntitySnippetContent where Self == Self.Body.Entity
    @EntitySnippetContentBuilder<Self> static var snippet: Self.Body { get }
}

/// Content of an entity's snippet.
public protocol EntitySnippetContent<Entity> {
    associatedtype Entity: AppEntity
    typealias Input = _EntitySnippetContent_Input<Self.Entity>
    typealias Output = _EntitySnippetContent_Output
}

/// What a snippet's content is made from: the entity.
public struct _EntitySnippetContent_Input<Entity: AppEntity> {}

/// What a snippet's content makes.
public struct _EntitySnippetContent_Output {}

extension EntitySnippetContent {
    /// The content without the system's margins around it.
    public func contentMarginsDisabled(_ disabled: Bool = true) -> some EntitySnippetContent<Self.Entity> {
        _MarginsEntitySnippetContent(content: self, marginsDisabled: disabled)
    }
}

/// Content with its margins turned off or on.
struct _MarginsEntitySnippetContent<Content: EntitySnippetContent>: EntitySnippetContent {
    typealias Entity = Content.Entity
    let content: Content
    let marginsDisabled: Bool
}

/// Two contents, one after the other.
struct _PairEntitySnippetContent<First: EntitySnippetContent, Second: EntitySnippetContent>: EntitySnippetContent
where First.Entity == Second.Entity {
    typealias Entity = First.Entity
    let first: First
    let second: Second
}

/// Builds an entity's snippet content.
@resultBuilder
public enum EntitySnippetContentBuilder<Entity: AppEntity> {
    public static func buildExpression(_ expression: some EntitySnippetContent<Entity>) -> some EntitySnippetContent<Entity> {
        expression
    }

    public static func buildBlock<C: EntitySnippetContent>(_ content: C) -> some EntitySnippetContent<Entity>
    where C.Entity == Entity {
        content
    }

    public static func buildBlock<C1: EntitySnippetContent, C2: EntitySnippetContent>(
        _ c1: C1, _ c2: C2
    ) -> some EntitySnippetContent<Entity> where C1.Entity == Entity, C1.Entity == C2.Entity {
        _PairEntitySnippetContent(first: c1, second: c2)
    }
}
