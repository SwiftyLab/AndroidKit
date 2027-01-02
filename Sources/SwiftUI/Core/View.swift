// The View protocol and the views that only group or erase others.

/// A piece of user interface, described by its `body`.
///
/// Write views as structs whose `body` is built from other views. AndroidKit's views that draw something
/// themselves (text, images, shapes, controls) have a `body` of type `Never` and are turned into UIKit views when
/// they're shown.
@MainActor @preconcurrency
public protocol View {
    /// The type of view this view is made of.
    associatedtype Body: View

    /// The view's content.
    @ViewBuilder @MainActor @preconcurrency var body: Self.Body { get }
}

extension Never: View {
    public typealias Body = Never
    public var body: Never { fatalError("Never has no body") }
}

/// A view that draws itself: its `body` is never called.
extension View where Body == Never {
    public var body: Never { fatalError("\(Self.self) is a primitive view and has no body") }
}

/// A view that shows nothing and takes no space.
public struct EmptyView: View {
    nonisolated public init() {}
    public typealias Body = Never
}

/// A fixed list of views, as a view builder makes from several statements.
public struct TupleView<T>: View {
    public var value: T
    /// The views in `value`, in order.
    let children: [any View]

    public init(_ value: T) {
        self.value = value
        if let view = value as? any View {
            children = [view]
        } else {
            children = Mirror(reflecting: value).children.compactMap { $0.value as? any View }
        }
    }

    init(_ value: T, children: [any View]) {
        self.value = value
        self.children = children
    }

    public typealias Body = Never
}

/// A view whose type is hidden, so different views can be returned from one place.
///
/// The view inside is replaced, not updated, when its type changes between updates.
public struct AnyView: View {
    let view: any View

    public init<V: View>(_ view: V) {
        if let any = view as? AnyView { self.view = any.view } else { self.view = view }
    }

    public init<V: View>(erasing view: V) { self.init(view) }

    init(any view: any View) {
        if let any = view as? AnyView { self.view = any.view } else { self.view = view }
    }

    /// The view, if `view` is a view.
    public init?(_fromValue value: Any) {
        guard let view = value as? any View else { return nil }
        self.view = view
    }

    public typealias Body = Never
}

/// Views grouped without a layout of their own: in a stack they're laid out as if they were written in its place,
/// and a modifier on the group applies to each of them.
public struct Group<Content> {
    public var content: Content
    public typealias Body = Never
}

extension Group: View where Content: View {
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
}

/// One of two views, as a view builder makes from `if`–`else` and `switch`.
public struct _ConditionalContent<TrueContent, FalseContent> {
    enum Storage {
        case trueContent(TrueContent)
        case falseContent(FalseContent)
    }

    let storage: Storage

    init(storage: Storage) { self.storage = storage }

    public typealias Body = Never
}

extension _ConditionalContent: View where TrueContent: View, FalseContent: View {}

extension Optional: View where Wrapped: View {
    public typealias Body = Never
}

/// A view made of other views, built by a closure: `if`, `switch`, `for`-less loops through `ForEach`, and
/// `#available` all work in it.
@resultBuilder
public enum ViewBuilder {
    public static func buildBlock() -> EmptyView { EmptyView() }

    public static func buildBlock<Content: View>(_ content: Content) -> Content { content }

    public static func buildBlock<each Content: View>(_ content: repeat each Content) -> TupleView<(repeat each Content)> {
        var children: [any View] = []
        repeat children.append(each content)
        return TupleView((repeat each content), children: children)
    }

    public static func buildExpression<Content: View>(_ content: Content) -> Content { content }

    public static func buildIf<Content: View>(_ content: Content?) -> Content? { content }

    public static func buildOptional<Content: View>(_ content: Content?) -> Content? { content }

    public static func buildEither<TrueContent: View, FalseContent: View>(first: TrueContent) -> _ConditionalContent<TrueContent, FalseContent> {
        _ConditionalContent(storage: .trueContent(first))
    }

    public static func buildEither<TrueContent: View, FalseContent: View>(second: FalseContent) -> _ConditionalContent<TrueContent, FalseContent> {
        _ConditionalContent(storage: .falseContent(second))
    }

    public static func buildLimitedAvailability<Content: View>(_ content: Content) -> AnyView { AnyView(content) }

    /// Views from a `for` loop; prefer `ForEach`, which keeps each element's state when the data changes.
    public static func buildArray<Content: View>(_ components: [Content]) -> ForEach<Range<Int>, Int, Content> {
        ForEach(components.indices, id: \.self) { components[$0] }
    }
}
