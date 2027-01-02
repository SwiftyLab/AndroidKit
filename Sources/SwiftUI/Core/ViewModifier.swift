// ViewModifier and ModifiedContent: changes to a view, written once and applied to many.

/// A change to a view: `body(content:)` returns the view the modified view becomes.
@MainActor @preconcurrency
public protocol ViewModifier {
    associatedtype Body: View

    /// A stand-in for the view the modifier is applied to.
    typealias Content = _ViewModifier_Content<Self>

    /// The modified view, made from `content`.
    @ViewBuilder @MainActor @preconcurrency func body(content: Self.Content) -> Self.Body
}

extension ViewModifier where Body == Never {
    public func body(content: Self.Content) -> Never { fatalError("\(Self.self) is a primitive modifier and has no body") }
}

/// The view a modifier is applied to, as its `body(content:)` sees it.
public struct _ViewModifier_Content<Modifier: ViewModifier>: View {
    let view: any View
    public typealias Body = Never
}

/// A view with a modifier applied, or two modifiers applied one after the other.
public struct ModifiedContent<Content, Modifier> {
    public var content: Content
    public var modifier: Modifier

    public init(content: Content, modifier: Modifier) {
        self.content = content
        self.modifier = modifier
    }

    public typealias Body = Never
}

extension ModifiedContent: View where Content: View, Modifier: ViewModifier {}

extension ModifiedContent: ViewModifier where Content: ViewModifier, Modifier: ViewModifier {
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError("ModifiedContent has no body") }
}

/// A modifier that changes nothing.
public struct EmptyModifier: ViewModifier {
    nonisolated public static let identity = EmptyModifier()
    nonisolated public init() {}
    public func body(content: Content) -> Content { content }
}

nonisolated extension View {
    /// This view with `modifier` applied.
    public func modifier<T>(_ modifier: T) -> ModifiedContent<Self, T> {
        ModifiedContent(content: self, modifier: modifier)
    }
}

nonisolated extension ViewModifier {
    /// This modifier followed by `modifier`.
    public func concat<T>(_ modifier: T) -> ModifiedContent<Self, T> {
        ModifiedContent(content: self, modifier: modifier)
    }
}

/// Type-erased access to a `ModifiedContent`'s parts.
protocol _AnyModifiedContent {
    var _anyContent: Any { get }
    var _anyModifier: Any { get }
}

extension ModifiedContent: _AnyModifiedContent {
    var _anyContent: Any { content }
    var _anyModifier: Any { modifier }
}
