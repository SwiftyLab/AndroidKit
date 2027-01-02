// Custom containers: the subviews and sections of a view, for containers that lay out or decorate each one.

// MARK: Container values

/// A key for a value a view carries for the container it's in.
public protocol ContainerValueKey {
    associatedtype Value
    static var defaultValue: Self.Value { get }
}

/// Values a subview carries for its container: its tag and values set for container value keys.
public struct ContainerValues {
    var values: [ObjectIdentifier: Any] = [:]
    var tag: AnyHashable?

    public subscript<Key: ContainerValueKey>(key: Key.Type) -> Key.Value {
        get { values[ObjectIdentifier(key)] as? Key.Value ?? Key.defaultValue }
        set { values[ObjectIdentifier(key)] = newValue }
    }

    /// The subview's tag, if it has one of type `V`.
    public func tag<V: Hashable>(for type: V.Type) -> V? { tag?.base as? V }

    /// Whether the subview's tag is `tag`.
    public func hasTag<V: Hashable>(_ tag: V) -> Bool { self.tag == AnyHashable(tag) }
}

/// Sets a container value on the view it modifies; `containerValue(_:_:)` makes it.
struct _ContainerValueModifier: ViewModifier {
    let key: ObjectIdentifier
    let value: Any
    func body(content: Content) -> some View { content }
}

extension View {
    /// Sets `value` for `keyPath`'s key on this view, for the container it's in; `containerValue(_:_:)` calls it.
    func _containerValue<Key: ContainerValueKey>(_ key: Key.Type, _ value: Key.Value) -> some View {
        modifier(_ContainerValueModifier(key: ObjectIdentifier(key), value: value))
    }
}

extension ContainerValues {
    /// The container values `view` carries in its modifiers.
    @MainActor init(of view: any View) {
        var view = view
        var values: [ObjectIdentifier: Any] = [:]
        var tag: AnyHashable?
        while let modified = view as? any _AnyModifiedContent {
            if let layout = modified._anyModifier as? _LayoutValueModifier, layout.key == ObjectIdentifier(_TagKey.self), tag == nil {
                tag = (layout.value as? AnyHashable?) ?? nil
            }
            if let value = modified._anyModifier as? _ContainerValueModifier, values[value.key] == nil {
                values[value.key] = value.value
            }
            guard let content = modified._anyContent as? any View else { break }
            view = content
        }
        self.values = values
        self.tag = tag
    }
}

// MARK: Subviews

/// One of the views a container's content is made of, which the container shows where it likes.
public struct Subview: View, Identifiable {
    /// A subview's identity, which stays the same while its view does.
    public struct ID: Hashable {
        let value: AnyHashable
    }

    let view: any View
    let identity: AnyHashable

    public var id: Subview.ID { ID(value: identity) }

    public var containerValues: ContainerValues { MainActor.assumeIsolated { ContainerValues(of: view) } }

    public typealias Body = Never

    /// How a subview sizes within a container that lays out subviews in a row or a column.
    public enum ContainerSizingOptions: Sendable {
        case uniform(axis: Axis.Set)
        case variable
    }
}

extension Subview: _PrimitiveView, _ContentProviding {
    func _makeNode() -> ViewNode { ContentNode() }
    var anyContent: any View { view }
}

enum _Subviews {
    /// The views `view` is made of, each with an id that follows it: `ForEach` elements by their ids, the others by
    /// their place.
    @MainActor static func of(_ view: any View, prefix: [AnyHashable] = []) -> [Subview] {
        if let tuple = view as? any _TupleViewProtocol {
            return tuple.childViews.enumerated().flatMap { of($0.element, prefix: prefix + [AnyHashable($0.offset)]) }
        }
        if let forEach = view as? any _ForEachProtocol {
            return forEach.anyElements().flatMap { of($0.view, prefix: prefix + [$0.id]) }
        }
        if let optional = view as? any _OptionalViewProtocol {
            return optional.wrappedView.map { of($0, prefix: prefix) } ?? []
        }
        if let conditional = view as? any _ConditionalProtocol { return of(conditional.branch.view, prefix: prefix + [AnyHashable(conditional.branch.isFirst)]) }
        if view is EmptyView { return [] }
        if let group = view as? any _ContentProviding, !(view is any _ModifiedContentProtocol), !(view is Subview) {
            return of(group.anyContent, prefix: prefix)
        }
        if let subview = view as? Subview { return [subview] }
        return [Subview(view: view, identity: AnyHashable(prefix))]
    }
}

/// The subviews of a view, as a collection; shown as a view, they're laid out as if written in its place.
public struct SubviewsCollection: RandomAccessCollection, View {
    let subviews: [Subview]

    public typealias Element = Subview
    public typealias Index = Int
    public typealias Indices = Range<Int>
    public typealias Iterator = IndexingIterator<SubviewsCollection>
    public typealias SubSequence = SubviewsCollectionSlice
    public typealias Body = Never

    public var startIndex: Int { 0 }
    public var endIndex: Int { subviews.count }
    public func index(after i: Int) -> Int { i + 1 }
    public func index(before i: Int) -> Int { i - 1 }
    public subscript(index: Int) -> Subview { subviews[index] }
    public subscript(bounds: Range<Int>) -> SubviewsCollectionSlice { SubviewsCollectionSlice(subviews: subviews, bounds: bounds) }
}

/// Some of a view's subviews.
public struct SubviewsCollectionSlice: RandomAccessCollection, View {
    let subviews: [Subview]
    let bounds: Range<Int>

    public typealias Element = Subview
    public typealias Index = Int
    public typealias Indices = Range<Int>
    public typealias Iterator = IndexingIterator<SubviewsCollectionSlice>
    public typealias SubSequence = SubviewsCollectionSlice
    public typealias Body = Never

    public var startIndex: Int { bounds.lowerBound }
    public var endIndex: Int { bounds.upperBound }
    public func index(after i: Int) -> Int { i + 1 }
    public func index(before i: Int) -> Int { i - 1 }
    public subscript(index: Int) -> Subview { subviews[index] }
    public subscript(bounds: Range<Int>) -> SubviewsCollectionSlice { SubviewsCollectionSlice(subviews: subviews, bounds: bounds) }
}

extension SubviewsCollection: _PrimitiveView, _ContentProviding {
    func _makeNode() -> ViewNode { ContentNode() }
    var anyContent: any View { ForEach(subviews) { $0 } }
}

extension SubviewsCollectionSlice: _PrimitiveView, _ContentProviding {
    func _makeNode() -> ViewNode { ContentNode() }
    var anyContent: any View { ForEach(Array(subviews[bounds])) { $0 } }
}

/// The subviews `ForEach(subviews:content:)` makes a view for.
public struct ForEachSubviewCollection<Content: View>: RandomAccessCollection {
    let subviews: [Subview]

    public typealias Element = Subview
    public typealias Index = Int
    public typealias Indices = Range<Int>
    public typealias Iterator = IndexingIterator<ForEachSubviewCollection<Content>>
    public typealias SubSequence = Slice<ForEachSubviewCollection<Content>>

    public var startIndex: Int { 0 }
    public var endIndex: Int { subviews.count }
    public subscript(index: Int) -> Subview { subviews[index] }
}

/// The sections `ForEach(sections:content:)` makes a view for.
public struct ForEachSectionCollection<Content: View>: RandomAccessCollection {
    let sections: [SectionConfiguration]

    public typealias Element = SectionConfiguration
    public typealias Index = Int
    public typealias Indices = Range<Int>
    public typealias Iterator = IndexingIterator<ForEachSectionCollection<Content>>
    public typealias SubSequence = Slice<ForEachSectionCollection<Content>>

    public var startIndex: Int { 0 }
    public var endIndex: Int { sections.count }
    public subscript(index: Int) -> SectionConfiguration { sections[index] }
}

// MARK: Sections

/// One section of a view: its header, content and footer as subviews. Views outside any `Section` make one section
/// with no header.
public struct SectionConfiguration: Identifiable {
    /// A section's identity.
    public struct ID: Hashable {
        let value: AnyHashable
    }

    /// The actions a section offers; AndroidKit's sections have none.
    @MainActor @preconcurrency public struct Actions: View, Sendable {
        public var body: some View { EmptyView() }
    }

    let identity: AnyHashable
    public let header: SubviewsCollection
    public let content: SubviewsCollection
    public let footer: SubviewsCollection
    let values: ContainerValues

    public var id: SectionConfiguration.ID { ID(value: identity) }
    public var containerValues: ContainerValues { values }
    public var actions: SectionConfiguration.Actions { Actions() }

}

/// The sections of a view, as a collection.
public struct SectionCollection: RandomAccessCollection {
    let sections: [SectionConfiguration]

    public typealias Element = SectionConfiguration
    public typealias Index = Int
    public typealias Indices = Range<Int>
    public typealias Iterator = IndexingIterator<SectionCollection>
    public typealias SubSequence = Slice<SectionCollection>

    public var startIndex: Int { 0 }
    public var endIndex: Int { sections.count }
    public subscript(index: Int) -> SectionConfiguration { sections[index] }
}

enum _Sections {
    /// The sections of `view`: each `Section` in it, and runs of views between them as sections without headers.
    @MainActor static func of(_ view: any View) -> [SectionConfiguration] {
        var sections: [SectionConfiguration] = []
        var loose: [Subview] = []
        func flush() {
            guard !loose.isEmpty else { return }
            sections.append(SectionConfiguration(identity: AnyHashable("loose-\(sections.count)"), header: SubviewsCollection(subviews: []),
                                                 content: SubviewsCollection(subviews: loose), footer: SubviewsCollection(subviews: []),
                                                 values: ContainerValues()))
            loose.removeAll()
        }
        for subview in _Subviews.of(view) {
            if let section = ViewInspection.unmodified(subview.view) as? any _SectionProtocol {
                flush()
                let parts = section.parts
                sections.append(SectionConfiguration(
                    identity: subview.identity, header: SubviewsCollection(subviews: _Subviews.of(parts.header, prefix: ["header"])),
                    content: SubviewsCollection(subviews: _Subviews.of(parts.content, prefix: [subview.identity])),
                    footer: SubviewsCollection(subviews: _Subviews.of(parts.footer, prefix: ["footer"])),
                    values: ContainerValues(of: subview.view)))
            } else {
                loose.append(subview)
            }
        }
        flush()
        return sections
    }
}

// MARK: ForEach and Group over subviews

extension ForEach {
    /// A view for each subview of `view`.
    public init<V: View>(subviews view: V, @ViewBuilder content: @escaping (Subview) -> Content)
    where Data == ForEachSubviewCollection<Content>, ID == Subview.ID, Content: View {
        self.data = ForEachSubviewCollection(subviews: MainActor.assumeIsolated { _Subviews.of(view) })
        self.content = content
        self.idOf = { $0.id }
    }

    /// A view for each section of `view`.
    public init<V: View>(sections view: V, @ViewBuilder content: @escaping (SectionConfiguration) -> Content)
    where Data == ForEachSectionCollection<Content>, ID == SectionConfiguration.ID, Content: View {
        self.data = ForEachSectionCollection(sections: MainActor.assumeIsolated { _Sections.of(view) })
        self.content = content
        self.idOf = { $0.id }
    }
}

/// The view `Group(subviews:transform:)` makes from a view's subviews.
public struct GroupElementsOfContent<Subviews: View, Content: View>: View {
    let subviews: Subviews
    let transform: (SubviewsCollection) -> Content

    public var body: some View { transform(SubviewsCollection(subviews: _Subviews.of(subviews))) }
}

/// The view `Group(sections:transform:)` makes from a view's sections.
public struct GroupSectionsOfContent<Sections: View, Content: View>: View {
    let sections: Sections
    let transform: (SectionCollection) -> Content

    public var body: some View { transform(SectionCollection(sections: _Sections.of(sections))) }
}

extension Group {
    /// A view `transform` makes from the subviews of `view`.
    public init<Base: View, Result: View>(subviews view: Base, @ViewBuilder transform: @escaping (SubviewsCollection) -> Result)
    where Content == GroupElementsOfContent<Base, Result> {
        self.init { GroupElementsOfContent(subviews: view, transform: transform) }
    }

    /// A view `transform` makes from the sections of `view`.
    public init<Base: View, Result: View>(sections view: Base, @ViewBuilder transform: @escaping (SectionCollection) -> Result)
    where Content == GroupSectionsOfContent<Base, Result> {
        self.init { GroupSectionsOfContent(sections: view, transform: transform) }
    }
}
