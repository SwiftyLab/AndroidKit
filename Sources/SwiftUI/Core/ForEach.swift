// ForEach: a view for each element of a collection, identified so each keeps its state as the data changes.

/// A view for each element of a collection.
///
/// Each element's view is identified by its `id`, so when the data changes, views whose element is still there
/// keep their state, and the others are made and removed.
public struct ForEach<Data: RandomAccessCollection, ID: Hashable, Content> {
    public var data: Data
    public var content: (Data.Element) -> Content
    let idOf: (Data.Element) -> ID

    public typealias Body = Never
}

extension ForEach: View where Content: View {
    /// A view for each element, identified by the key path `id`.
    public init(_ data: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder content: @escaping (Data.Element) -> Content) {
        self.data = data
        self.content = content
        self.idOf = { $0[keyPath: id] }
    }

    /// A view for each element of a collection of `Identifiable` elements.
    public init(_ data: Data, @ViewBuilder content: @escaping (Data.Element) -> Content)
    where Data.Element: Identifiable, ID == Data.Element.ID {
        self.data = data
        self.content = content
        self.idOf = { $0.id }
    }

    /// A view for each element, with a binding to it, identified by the key path `id`.
    public init<C: MutableCollection & RandomAccessCollection>(
        _ data: Binding<C>, id: KeyPath<C.Element, ID>,
        @ViewBuilder content: @escaping (Binding<C.Element>) -> Content
    ) where Data == LazyMapSequence<C.Indices, (C.Index, ID)>, C.Index: Hashable {
        let base = data.wrappedValue
        let pairs = base.indices.lazy.map { ($0, base[$0][keyPath: id]) }
        self.data = pairs
        self.content = { pair in content(data[_index: pair.0]) }
        self.idOf = { $0.1 }
    }

    /// A view for each element of a collection of `Identifiable` elements, with a binding to it.
    public init<C: MutableCollection & RandomAccessCollection>(
        _ data: Binding<C>, @ViewBuilder content: @escaping (Binding<C.Element>) -> Content
    ) where Data == LazyMapSequence<C.Indices, (C.Index, ID)>, C.Element: Identifiable, ID == C.Element.ID, C.Index: Hashable {
        self.init(data, id: \.id, content: content)
    }
}

extension ForEach where Data == Range<Int>, ID == Int, Content: View {
    /// A view for each number in a range that doesn't change.
    public init(_ data: Range<Int>, @ViewBuilder content: @escaping (Int) -> Content) {
        self.data = data
        self.content = content
        self.idOf = { $0 }
    }
}

extension ForEach {
    /// The element views' ids and views.
    @MainActor func elements() -> [(id: AnyHashable, view: any View)] where Content: View {
        data.map { (AnyHashable(idOf($0)), content($0) as any View) }
    }
}

extension Binding where Value: MutableCollection {
    /// A binding to one element of the collection this binding is to.
    subscript(_index index: Value.Index) -> Binding<Value.Element> {
        Binding<Value.Element>(
            get: { self.wrappedValue[index] },
            set: { self.wrappedValue[index] = $0 }
        )
    }
}
