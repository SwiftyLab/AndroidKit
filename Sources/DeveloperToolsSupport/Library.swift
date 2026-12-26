// The items an app adds to Xcode's library of views and modifiers. Xcode reads them from the source; on iOS and on
// Android nothing reads them at run time. They're plain values here, so a `LibraryContentProvider` compiles and
// its `views` and `modifiers(base:)` give back what it lists.

/// One entry of the library: a snippet of code and how it's listed.
public struct LibraryItem {
    /// The section of the library an item is listed in.
    public struct Category {
        let _name: String

        public static let effect = LibraryItem.Category(_name: "effect")
        public static let layout = LibraryItem.Category(_name: "layout")
        public static let control = LibraryItem.Category(_name: "control")
        public static let other = LibraryItem.Category(_name: "other")
    }

    /// The type the snippet's expression has; the snippet itself is never run, as on iOS.
    let _snippetType: Any.Type
    let _visible: Bool
    let _title: String?
    let _category: LibraryItem.Category
    let _matchingSignature: String?

    public init<SnippetExpressionType>(_ snippet: @autoclosure () -> SnippetExpressionType, visible: Bool = true, title: String? = nil,
                                       category: LibraryItem.Category = .other, matchingSignature: String? = nil) {
        _snippetType = SnippetExpressionType.self
        _visible = visible
        _title = title
        _category = category
        _matchingSignature = matchingSignature
    }
}

/// Builds a list of library items from items and lists of them.
@resultBuilder
public struct LibraryContentBuilder {
    public static func buildBlock(_ segments: [LibraryItem]...) -> [LibraryItem] { segments.flatMap { $0 } }
    public static func buildExpression(_ item: LibraryItem) -> [LibraryItem] { [item] }
    public static func buildExpression(_ items: [LibraryItem]) -> [LibraryItem] { items }
}

/// A type that lists views and modifiers for the library. Both lists are empty unless the type gives them.
public protocol LibraryContentProvider {
    /// What `modifiers(base:)` applies its modifiers to.
    associatedtype ModifierBase = Any
    @LibraryContentBuilder var views: [LibraryItem] { get }
    @LibraryContentBuilder func modifiers(base: Self.ModifierBase) -> [LibraryItem]
}

extension LibraryContentProvider {
    public var views: [LibraryItem] { [] }
    public func modifiers(base: Self.ModifierBase) -> [LibraryItem] { [] }
}
