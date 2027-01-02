// Table: rows of values shown in columns. As on iPhone, a table in a compact width shows each row's first column,
// as a list; in a regular width it shows every column, under a header row whose sortable titles change the sort
// order. Rows and columns resolve to plain lists of entries (rows with their values, ids and depth in an outline;
// columns with their label, cell content, comparator and width), which an internal view lays out on a `List`.
import UIKit
import UniformTypeIdentifiers

// MARK: - Row content

/// The rows of a table: `TableRow`s, `ForEach` over them, sections, outlines, or a type of your own whose
/// `tableRowBody` is made of them.
@MainActor @preconcurrency
public protocol TableRowContent<TableRowValue> {
    /// The row content this content is made of.
    associatedtype TableRowBody: TableRowContent

    /// The type of value the rows show.
    associatedtype TableRowValue: Identifiable = TableRowBody.TableRowValue

    /// The rows this content is made of.
    @TableRowBuilder<TableRowValue> @MainActor @preconcurrency var tableRowBody: TableRowBody { get }
}

/// Row content whose rows come from a collection.
public protocol DynamicTableRowContent: TableRowContent {
    associatedtype Data: Collection
    var data: Data { get }
}

/// A table row, resolved: a value, a section header, or a value with rows under it.
indirect enum _TableRowNode {
    case row(value: Any, id: AnyHashable, traits: _TableRowTraits)
    case header(AnyView)
    case disclosure(parent: [_TableRowNode], children: [_TableRowNode], isExpanded: Binding<Bool>?)
}

/// What a row's modifiers set.
struct _TableRowTraits {
    var selectionDisabled = false
    var contextMenu: AnyView?
}

extension _TableRowNode {
    func changingTraits(_ change: (inout _TableRowTraits) -> Void) -> _TableRowNode {
        switch self {
        case .row(let value, let id, var traits):
            change(&traits)
            return .row(value: value, id: id, traits: traits)
        case .header:
            return self
        case .disclosure(let parent, let children, let isExpanded):
            return .disclosure(parent: parent.map { $0.changingTraits(change) }, children: children.map { $0.changingTraits(change) },
                               isExpanded: isExpanded)
        }
    }
}

/// Row content that knows its rows itself, instead of through its `tableRowBody`.
protocol _TableRowNodes {
    @MainActor func _tableRowNodes() -> [_TableRowNode]
}

@MainActor func _tableRowNodes<R: TableRowContent>(of rows: R) -> [_TableRowNode] {
    if let nodes = rows as? any _TableRowNodes { return nodes._tableRowNodes() }
    return _tableRowNodes(of: rows.tableRowBody)
}

/// Row content that resolves its rows itself: its `tableRowBody` is never called.
extension TableRowContent where TableRowBody == Never {
    public var tableRowBody: Never { fatalError("\(Self.self) has no table row body") }
}

extension Never: TableRowContent {
    public typealias TableRowValue = Never
}

/// One row, for a value.
nonisolated public struct TableRow<Value: Identifiable>: TableRowContent, _TableRowNodes {
    let value: Value

    public typealias TableRowValue = Value
    public typealias TableRowBody = Never

    nonisolated public init(_ value: Value) { self.value = value }

    @MainActor func _tableRowNodes() -> [_TableRowNode] { [.row(value: value, id: AnyHashable(value.id), traits: _TableRowTraits())] }
}

/// No rows.
nonisolated public struct EmptyTableRowContent<Value: Identifiable>: TableRowContent, _TableRowNodes {
    public typealias TableRowValue = Value
    public typealias TableRowBody = Never

    nonisolated init() {}

    @MainActor func _tableRowNodes() -> [_TableRowNode] { [] }
}

/// A fixed list of row contents, as a row builder makes from several statements.
nonisolated public struct TupleTableRowContent<Value: Identifiable, T>: TableRowContent, _TableRowNodes {
    public var value: T
    let nodes: @MainActor () -> [_TableRowNode]

    public typealias TableRowValue = Value
    public typealias TableRowBody = Never

    @MainActor func _tableRowNodes() -> [_TableRowNode] { nodes() }
}

/// A row for each element of a collection, as a table made from the collection has.
nonisolated public struct TableForEachContent<Data: RandomAccessCollection>: DynamicTableRowContent where Data.Element: Identifiable {
    public var data: Data

    public typealias TableRowValue = Data.Element

    public var tableRowBody: some TableRowContent<Data.Element> { ForEach(data) { TableRow($0) } }
}

/// The rows of a table made from a tree of values: each value's row, and the rows of its children under it.
nonisolated public struct TableOutlineGroupContent<Data: RandomAccessCollection>: TableRowContent where Data.Element: Identifiable {
    let data: Data
    let children: KeyPath<Data.Element, Data?>

    public typealias TableRowValue = Data.Element

    public var tableRowBody: some TableRowContent<Data.Element> { OutlineGroup(data, children: children) }
}

/// A section header row: in a table section, the row its header makes.
nonisolated public struct TableHeaderRowContent<Value: Identifiable, Content: View>: TableRowContent, _TableRowNodes {
    let content: Content

    public typealias TableRowValue = Value
    public typealias TableRowBody = Never

    @MainActor func _tableRowNodes() -> [_TableRowNode] { [.header(AnyView(content))] }
}

/// A row with rows under it, which a disclosure indicator shows and hides.
nonisolated public struct DisclosureTableRow<Label: TableRowContent, Content: TableRowContent>: TableRowContent, _TableRowNodes
where Label.TableRowValue == Content.TableRowValue {
    let label: Label
    let content: () -> Content
    let isExpanded: Binding<Bool>?

    public typealias TableRowValue = Label.TableRowValue
    public typealias TableRowBody = Never

    /// A row for `value`, with the rows `content` makes under it; `isExpanded` says whether they show, and when it's
    /// nil the table keeps that itself, starting collapsed.
    nonisolated public init<Value>(_ value: Value, isExpanded: Binding<Bool>? = nil, @TableRowBuilder<Value> content: @escaping () -> Content)
    where Label == TableRow<Value>, Value == Content.TableRowValue {
        label = TableRow(value)
        self.content = content
        self.isExpanded = isExpanded
    }

    @MainActor func _tableRowNodes() -> [_TableRowNode] {
        [.disclosure(parent: SwiftUI._tableRowNodes(of: label), children: SwiftUI._tableRowNodes(of: content()), isExpanded: isExpanded)]
    }
}

/// Row content with a change made to each of its rows.
nonisolated struct _ModifiedTableRows<Base: TableRowContent>: TableRowContent, _TableRowNodes {
    let base: Base
    let change: @MainActor (inout _TableRowTraits) -> Void

    typealias TableRowValue = Base.TableRowValue
    typealias TableRowBody = Never

    @MainActor func _tableRowNodes() -> [_TableRowNode] { SwiftUI._tableRowNodes(of: base).map { $0.changingTraits(change) } }
}

/// A modifier for table rows.
@MainActor @preconcurrency
public protocol _TableRowContentModifier {
    @MainActor func _change(_ traits: inout _TableRowTraitsBox)
}

/// The traits a table row modifier changes.
public struct _TableRowTraitsBox {
    var traits: _TableRowTraits
}

/// Shows a context menu for the row when it's long-pressed.
nonisolated public struct _ContextMenuTableRowModifier<M: View>: _TableRowContentModifier {
    let menuItems: M
    @MainActor public func _change(_ traits: inout _TableRowTraitsBox) { traits.traits.contextMenu = AnyView(menuItems) }
}

/// Shows a context menu, with a preview, for the row when it's long-pressed. The preview isn't shown.
nonisolated public struct _ContextMenuPreviewTableRowModifier<M: View, P: View>: _TableRowContentModifier {
    let menuItems: M
    let preview: P
    @MainActor public func _change(_ traits: inout _TableRowTraitsBox) { traits.traits.contextMenu = AnyView(menuItems) }
}

/// Gives the row an item provider for dragging it: AndroidKit's tables don't drag rows.
nonisolated public struct ItemProviderTableRowModifier: _TableRowContentModifier {
    let action: (() -> NSItemProvider?)?
    @MainActor public func _change(_ traits: inout _TableRowTraitsBox) {}
    public var body: Never { fatalError("ItemProviderTableRowModifier has no body") }
    public typealias Body = Never
}

/// Inserts dropped items among the rows: AndroidKit's tables don't take drops.
nonisolated public struct OnInsertTableRowModifier: _TableRowContentModifier {
    @MainActor public func _change(_ traits: inout _TableRowTraitsBox) {}
    public var body: Never { fatalError("OnInsertTableRowModifier has no body") }
    public typealias Body = Never
}

extension ModifiedContent: TableRowContent, _TableRowNodes where Content: TableRowContent, Modifier: _TableRowContentModifier {
    public typealias TableRowValue = Content.TableRowValue
    public typealias TableRowBody = Never

    @MainActor func _tableRowNodes() -> [_TableRowNode] {
        SwiftUI._tableRowNodes(of: content).map { node in
            node.changingTraits { traits in
                var box = _TableRowTraitsBox(traits: traits)
                modifier._change(&box)
                traits = box.traits
            }
        }
    }
}

extension ModifiedContent: DynamicTableRowContent where Content: DynamicTableRowContent, Modifier: _TableRowContentModifier {
    public typealias Data = Content.Data
    public var data: Content.Data { content.data }
}

extension TableRowContent {
    /// A context menu for the rows, shown when one is long-pressed.
    public func contextMenu<M: View>(@ContentBuilder menuItems: () -> M) -> ModifiedContent<Self, _ContextMenuTableRowModifier<M>> {
        ModifiedContent(content: self, modifier: _ContextMenuTableRowModifier(menuItems: menuItems()))
    }

    public func contextMenu<M: View, P: View>(@ContentBuilder menuItems: () -> M,
                                              @ContentBuilder preview: () -> P) -> ModifiedContent<Self, _ContextMenuPreviewTableRowModifier<M, P>> {
        ModifiedContent(content: self, modifier: _ContextMenuPreviewTableRowModifier(menuItems: menuItems(), preview: preview()))
    }

    /// Whether tapping the rows selects them.
    public func selectionDisabled(_ isDisabled: Bool = true) -> some TableRowContent<Self.TableRowValue> {
        _ModifiedTableRows(base: self) { if isDisabled { $0.selectionDisabled = true } }
    }

    /// Lets the rows be dragged: AndroidKit's tables don't drag rows, so this keeps them as they are.
    public func draggable<T: Transferable>(_ payload: @autoclosure @escaping () -> T) -> some TableRowContent<Self.TableRowValue> {
        _ModifiedTableRows(base: self) { _ in }
    }

    /// Takes items dropped on the rows: AndroidKit's tables don't take drops, so this keeps them as they are.
    public func dropDestination<T: Transferable>(for payloadType: T.Type = T.self, action: @escaping ([T]) -> Void) -> some TableRowContent<Self.TableRowValue> {
        _ModifiedTableRows(base: self) { _ in }
    }

    public func itemProvider(_ action: (() -> NSItemProvider?)?) -> ModifiedContent<Self, ItemProviderTableRowModifier> {
        ModifiedContent(content: self, modifier: ItemProviderTableRowModifier(action: action))
    }
}

extension DynamicTableRowContent {
    public func dropDestination<T: Transferable>(for payloadType: T.Type = T.self,
                                                 action: @escaping (Int, [T]) -> Void) -> ModifiedContent<Self, OnInsertTableRowModifier> {
        ModifiedContent(content: self, modifier: OnInsertTableRowModifier())
    }

    public func onInsert(of supportedContentTypes: [UTType], perform action: @escaping (Int, [NSItemProvider]) -> Void) -> ModifiedContent<Self, OnInsertTableRowModifier> {
        ModifiedContent(content: self, modifier: OnInsertTableRowModifier())
    }
}

/// Builds table rows from `TableRow`s, `if`, `switch` and `ForEach` in a closure.
@resultBuilder
public struct TableRowBuilder<Value: Identifiable> {
    public static func buildExpression<Content: TableRowContent>(_ content: Content) -> Content where Value == Content.TableRowValue { content }

    public static func buildBlock<C: TableRowContent>(_ content: C) -> C where Value == C.TableRowValue { content }

    public static func buildBlock<C0: TableRowContent, C1: TableRowContent>(_ c0: C0, _ c1: C1) -> TupleTableRowContent<Value, (C0, C1)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue {
        TupleTableRowContent(value: (c0, c1)) { _tableRowNodes(of: c0) + _tableRowNodes(of: c1) }
    }

    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent>(_ c0: C0, _ c1: C1, _ c2: C2)
        -> TupleTableRowContent<Value, (C0, C1, C2)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue {
        TupleTableRowContent(value: (c0, c1, c2)) { _join([_tableRowNodes(of: c0), _tableRowNodes(of: c1), _tableRowNodes(of: c2)]) }
    }

    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3)
        -> TupleTableRowContent<Value, (C0, C1, C2, C3)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue {
        TupleTableRowContent(value: (c0, c1, c2, c3)) {
            _join([_tableRowNodes(of: c0), _tableRowNodes(of: c1), _tableRowNodes(of: c2), _tableRowNodes(of: c3)])
        }
    }

    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent, C4: TableRowContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4
    ) -> TupleTableRowContent<Value, (C0, C1, C2, C3, C4)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue,
          C3.TableRowValue == C4.TableRowValue {
        TupleTableRowContent(value: (c0, c1, c2, c3, c4)) {
            _join([_tableRowNodes(of: c0), _tableRowNodes(of: c1), _tableRowNodes(of: c2), _tableRowNodes(of: c3), _tableRowNodes(of: c4)])
        }
    }

    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent, C4: TableRowContent,
                                  C5: TableRowContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5
    ) -> TupleTableRowContent<Value, (C0, C1, C2, C3, C4, C5)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue,
          C3.TableRowValue == C4.TableRowValue, C4.TableRowValue == C5.TableRowValue {
        TupleTableRowContent(value: (c0, c1, c2, c3, c4, c5)) {
            _join([_tableRowNodes(of: c0), _tableRowNodes(of: c1), _tableRowNodes(of: c2), _tableRowNodes(of: c3), _tableRowNodes(of: c4),
                   _tableRowNodes(of: c5)])
        }
    }

    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent, C4: TableRowContent,
                                  C5: TableRowContent, C6: TableRowContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6
    ) -> TupleTableRowContent<Value, (C0, C1, C2, C3, C4, C5, C6)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue,
          C3.TableRowValue == C4.TableRowValue, C4.TableRowValue == C5.TableRowValue, C5.TableRowValue == C6.TableRowValue {
        TupleTableRowContent(value: (c0, c1, c2, c3, c4, c5, c6)) {
            _join([_tableRowNodes(of: c0), _tableRowNodes(of: c1), _tableRowNodes(of: c2), _tableRowNodes(of: c3), _tableRowNodes(of: c4),
                   _tableRowNodes(of: c5), _tableRowNodes(of: c6)])
        }
    }

    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent, C4: TableRowContent,
                                  C5: TableRowContent, C6: TableRowContent, C7: TableRowContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7
    ) -> TupleTableRowContent<Value, (C0, C1, C2, C3, C4, C5, C6, C7)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue,
          C3.TableRowValue == C4.TableRowValue, C4.TableRowValue == C5.TableRowValue, C5.TableRowValue == C6.TableRowValue,
          C6.TableRowValue == C7.TableRowValue {
        TupleTableRowContent(value: (c0, c1, c2, c3, c4, c5, c6, c7)) {
            _join([_tableRowNodes(of: c0), _tableRowNodes(of: c1), _tableRowNodes(of: c2), _tableRowNodes(of: c3), _tableRowNodes(of: c4),
                   _tableRowNodes(of: c5), _tableRowNodes(of: c6), _tableRowNodes(of: c7)])
        }
    }

    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent, C4: TableRowContent,
                                  C5: TableRowContent, C6: TableRowContent, C7: TableRowContent, C8: TableRowContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8
    ) -> TupleTableRowContent<Value, (C0, C1, C2, C3, C4, C5, C6, C7, C8)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue,
          C3.TableRowValue == C4.TableRowValue, C4.TableRowValue == C5.TableRowValue, C5.TableRowValue == C6.TableRowValue,
          C6.TableRowValue == C7.TableRowValue, C7.TableRowValue == C8.TableRowValue {
        TupleTableRowContent(value: (c0, c1, c2, c3, c4, c5, c6, c7, c8)) {
            _join([_tableRowNodes(of: c0), _tableRowNodes(of: c1), _tableRowNodes(of: c2), _tableRowNodes(of: c3), _tableRowNodes(of: c4),
                   _tableRowNodes(of: c5), _tableRowNodes(of: c6), _tableRowNodes(of: c7), _tableRowNodes(of: c8)])
        }
    }

    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent, C4: TableRowContent,
                                  C5: TableRowContent, C6: TableRowContent, C7: TableRowContent, C8: TableRowContent, C9: TableRowContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9
    ) -> TupleTableRowContent<Value, (C0, C1, C2, C3, C4, C5, C6, C7, C8, C9)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue,
          C3.TableRowValue == C4.TableRowValue, C4.TableRowValue == C5.TableRowValue, C5.TableRowValue == C6.TableRowValue,
          C6.TableRowValue == C7.TableRowValue, C7.TableRowValue == C8.TableRowValue, C8.TableRowValue == C9.TableRowValue {
        TupleTableRowContent(value: (c0, c1, c2, c3, c4, c5, c6, c7, c8, c9)) {
            _join([_tableRowNodes(of: c0), _tableRowNodes(of: c1), _tableRowNodes(of: c2), _tableRowNodes(of: c3), _tableRowNodes(of: c4),
                   _tableRowNodes(of: c5), _tableRowNodes(of: c6), _tableRowNodes(of: c7), _tableRowNodes(of: c8), _tableRowNodes(of: c9)])
        }
    }

    public static func buildIf<C: TableRowContent>(_ content: C?) -> C? where Value == C.TableRowValue { content }

    public static func buildEither<T: TableRowContent, F: TableRowContent>(first: T) -> _ConditionalContent<T, F>
    where Value == T.TableRowValue, T.TableRowValue == F.TableRowValue {
        _ConditionalContent(storage: .trueContent(first))
    }

    public static func buildEither<T: TableRowContent, F: TableRowContent>(second: F) -> _ConditionalContent<T, F>
    where Value == T.TableRowValue, T.TableRowValue == F.TableRowValue {
        _ConditionalContent(storage: .falseContent(second))
    }

    static func _join(_ parts: [[_TableRowNode]]) -> [_TableRowNode] { parts.flatMap { $0 } }
}

extension Optional: TableRowContent, _TableRowNodes where Wrapped: TableRowContent {
    public typealias TableRowValue = Wrapped.TableRowValue
    public typealias TableRowBody = Never

    @MainActor func _tableRowNodes() -> [_TableRowNode] { map { SwiftUI._tableRowNodes(of: $0) } ?? [] }
}

extension _ConditionalContent: TableRowContent, _TableRowNodes
where TrueContent: TableRowContent, FalseContent: TableRowContent, TrueContent.TableRowValue == FalseContent.TableRowValue {
    public typealias TableRowValue = TrueContent.TableRowValue
    public typealias TableRowBody = Never

    @MainActor func _tableRowNodes() -> [_TableRowNode] {
        switch storage {
        case .trueContent(let rows): SwiftUI._tableRowNodes(of: rows)
        case .falseContent(let rows): SwiftUI._tableRowNodes(of: rows)
        }
    }
}

extension Group: TableRowContent, _TableRowNodes where Content: TableRowContent {
    public typealias TableRowValue = Content.TableRowValue
    public typealias TableRowBody = Never

    nonisolated public init<R>(@TableRowBuilder<R> content: () -> Content) where R == Content.TableRowValue {
        self.content = content()
    }

    @MainActor func _tableRowNodes() -> [_TableRowNode] { SwiftUI._tableRowNodes(of: content) }
}

extension ForEach: TableRowContent, _TableRowNodes where Content: TableRowContent {
    public typealias TableRowValue = Content.TableRowValue
    public typealias TableRowBody = Never

    nonisolated public init<V>(_ data: Data, @TableRowBuilder<V> content: @escaping (Data.Element) -> Content)
    where ID == Data.Element.ID, V == Content.TableRowValue, Data.Element: Identifiable {
        self.data = data
        self.content = content
        self.idOf = { $0.id }
    }

    nonisolated public init<V>(_ data: Data, id: KeyPath<Data.Element, ID>, @TableRowBuilder<V> content: @escaping (Data.Element) -> Content)
    where V == Content.TableRowValue {
        self.data = data
        self.content = content
        self.idOf = { $0[keyPath: id] }
    }

    /// A row for each element.
    nonisolated public init(_ data: Data) where ID == Data.Element.ID, Content == TableRow<Data.Element>, Data.Element: Identifiable {
        self.data = data
        self.content = { TableRow($0) }
        self.idOf = { $0.id }
    }

    nonisolated public init<V>(_ data: Range<Int>, @TableRowBuilder<V> content: @escaping (Int) -> Content)
    where Data == Range<Int>, ID == Int, V == Content.TableRowValue {
        self.data = data
        self.content = content
        self.idOf = { $0 }
    }

    @MainActor func _tableRowNodes() -> [_TableRowNode] { data.flatMap { SwiftUI._tableRowNodes(of: content($0)) } }
}

extension ForEach: DynamicTableRowContent where Content: TableRowContent {}

extension Section: TableRowContent, _TableRowNodes where Parent: TableRowContent, Content: TableRowContent, Footer: TableRowContent {
    public typealias TableRowValue = Content.TableRowValue
    public typealias TableRowBody = Never

    nonisolated public init<V, H: View>(@TableRowBuilder<V> content: () -> Content, @ContentBuilder header: () -> H)
    where Parent == TableHeaderRowContent<V, H>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue {
        self.init(header: TableHeaderRowContent(content: header()), content: content(), footer: EmptyTableRowContent())
    }

    nonisolated public init<V>(_ titleKey: LocalizedStringKey, @TableRowBuilder<V> content: () -> Content)
    where Parent == TableHeaderRowContent<V, Text>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue {
        self.init(header: TableHeaderRowContent(content: Text(titleKey)), content: content(), footer: EmptyTableRowContent())
    }

    @_disfavoredOverload
    nonisolated public init<V>(_ titleResource: LocalizedStringResource, @TableRowBuilder<V> content: () -> Content)
    where Parent == TableHeaderRowContent<V, Text>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue {
        self.init(header: TableHeaderRowContent(content: Text(titleResource)), content: content(), footer: EmptyTableRowContent())
    }

    @_disfavoredOverload
    nonisolated public init<V, S: StringProtocol>(_ title: S, @TableRowBuilder<V> content: () -> Content)
    where Parent == TableHeaderRowContent<V, Text>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue {
        self.init(header: TableHeaderRowContent(content: Text(title)), content: content(), footer: EmptyTableRowContent())
    }

    nonisolated public init<V>(@TableRowBuilder<V> content: () -> Content)
    where Parent == EmptyTableRowContent<V>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue {
        self.init(header: EmptyTableRowContent(), content: content(), footer: EmptyTableRowContent())
    }

    nonisolated public init<V, H: View>(isExpanded: Binding<Bool>, @TableRowBuilder<V> content: () -> Content, @ContentBuilder header: () -> H)
    where Parent == TableHeaderRowContent<V, H>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue {
        self.init(header: TableHeaderRowContent(content: header()), content: content(), footer: EmptyTableRowContent(), isExpanded: isExpanded)
    }

    nonisolated public init<V>(_ titleKey: LocalizedStringKey, isExpanded: Binding<Bool>, @TableRowBuilder<V> content: () -> Content)
    where Parent == TableHeaderRowContent<V, Text>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue {
        self.init(header: TableHeaderRowContent(content: Text(titleKey)), content: content(), footer: EmptyTableRowContent(), isExpanded: isExpanded)
    }

    @_disfavoredOverload
    nonisolated public init<V>(_ titleResource: LocalizedStringResource, isExpanded: Binding<Bool>, @TableRowBuilder<V> content: () -> Content)
    where Parent == TableHeaderRowContent<V, Text>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue {
        self.init(header: TableHeaderRowContent(content: Text(titleResource)), content: content(), footer: EmptyTableRowContent(), isExpanded: isExpanded)
    }

    @_disfavoredOverload
    nonisolated public init<V, S: StringProtocol>(_ title: S, isExpanded: Binding<Bool>, @TableRowBuilder<V> content: () -> Content)
    where Parent == TableHeaderRowContent<V, Text>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue {
        self.init(header: TableHeaderRowContent(content: Text(title)), content: content(), footer: EmptyTableRowContent(), isExpanded: isExpanded)
    }

    @MainActor func _tableRowNodes() -> [_TableRowNode] {
        if let isExpanded, !isExpanded.wrappedValue { return SwiftUI._tableRowNodes(of: header) }
        return SwiftUI._tableRowNodes(of: header) + SwiftUI._tableRowNodes(of: content) + SwiftUI._tableRowNodes(of: footer)
    }
}

extension OutlineGroup: TableRowContent, _TableRowNodes
where ID == Data.Element.ID, Parent: TableRowContent, Parent == Leaf, Leaf == Subgroup, Data.Element == Parent.TableRowValue {
    public typealias TableRowValue = Leaf.TableRowValue
    public typealias TableRowBody = Never

    nonisolated public init<DataElement: Identifiable>(_ data: Data, children: KeyPath<DataElement, Data?>)
    where ID == DataElement.ID, Parent == TableRow<DataElement>, Leaf == TableRow<DataElement>, Subgroup == TableRow<DataElement>,
          DataElement == Data.Element {
        self.init(roots: Array(data), idOf: { $0.id }, childrenOf: { $0[keyPath: children] }, leaf: { TableRow($0) })
    }

    nonisolated public init<DataElement: Identifiable>(_ root: DataElement, children: KeyPath<DataElement, Data?>)
    where ID == DataElement.ID, Parent == TableRow<DataElement>, Leaf == TableRow<DataElement>, Subgroup == TableRow<DataElement>,
          DataElement == Data.Element {
        self.init(roots: [root], idOf: { $0.id }, childrenOf: { $0[keyPath: children] }, leaf: { TableRow($0) })
    }

    nonisolated public init<DataElement>(_ data: Data, children: KeyPath<DataElement, Data?>,
                                         @TableRowBuilder<DataElement> content: @escaping (DataElement) -> Leaf)
    where ID == DataElement.ID, DataElement == Data.Element {
        self.init(roots: Array(data), idOf: { $0.id }, childrenOf: { $0[keyPath: children] }, leaf: content)
    }

    nonisolated public init<DataElement>(_ root: DataElement, children: KeyPath<DataElement, Data?>,
                                         @TableRowBuilder<DataElement> content: @escaping (DataElement) -> Leaf)
    where ID == DataElement.ID, DataElement == Data.Element {
        self.init(roots: [root], idOf: { $0.id }, childrenOf: { $0[keyPath: children] }, leaf: content)
    }

    nonisolated public init<DataElement>(_ data: Data, id: KeyPath<DataElement, ID>, children: KeyPath<DataElement, Data?>,
                                         @TableRowBuilder<DataElement> content: @escaping (DataElement) -> Leaf)
    where ID == DataElement.ID, DataElement == Data.Element {
        self.init(roots: Array(data), idOf: { $0[keyPath: id] }, childrenOf: { $0[keyPath: children] }, leaf: content)
    }

    nonisolated public init<DataElement>(_ root: DataElement, id: KeyPath<DataElement, ID>, children: KeyPath<DataElement, Data?>,
                                         @TableRowBuilder<DataElement> content: @escaping (DataElement) -> Leaf)
    where ID == DataElement.ID, DataElement == Data.Element {
        self.init(roots: [root], idOf: { $0[keyPath: id] }, childrenOf: { $0[keyPath: children] }, leaf: content)
    }

    @MainActor func _tableRowNodes() -> [_TableRowNode] { roots.flatMap(_outlineNodes) }

    @MainActor private func _outlineNodes(_ element: Data.Element) -> [_TableRowNode] {
        let rows = SwiftUI._tableRowNodes(of: leaf(element))
        guard let children = childrenOf(element) else { return rows }
        return [.disclosure(parent: rows, children: children.flatMap(_outlineNodes), isExpanded: nil)]
    }
}

// MARK: - Column content

/// The columns of a table: `TableColumn`s, `TableColumnForEach`, or a type of your own whose `tableColumnBody` is
/// made of them.
@MainActor @preconcurrency
public protocol TableColumnContent<TableRowValue, TableColumnSortComparator> {
    /// The column content this content is made of.
    associatedtype TableColumnBody: TableColumnContent

    /// The comparator that sorts by these columns.
    associatedtype TableColumnSortComparator: SortComparator = TableColumnBody.TableColumnSortComparator

    /// The type of value the rows show.
    associatedtype TableRowValue: Identifiable = TableColumnBody.TableRowValue

    /// The columns this content is made of.
    nonisolated var tableColumnBody: TableColumnBody { get }
}

/// A table column, resolved.
struct _TableColumnEntry {
    var label: AnyView
    var content: @MainActor (Any) -> AnyView
    /// The column's comparator, a value of the table's `Sort` type, or nil when the column doesn't sort.
    var comparator: Any?
    var alignment: TableColumnAlignment = .automatic
    var width: CGFloat?
    var minWidth: CGFloat?
    var idealWidth: CGFloat?
    var maxWidth: CGFloat?
    var isHidden = false
}

/// Column content that knows its columns itself.
protocol _TableColumnEntries {
    @MainActor func _tableColumnEntries() -> [_TableColumnEntry]
}

@MainActor func _tableColumnEntries<C: TableColumnContent>(of columns: C) -> [_TableColumnEntry] {
    if let entries = columns as? any _TableColumnEntries { return entries._tableColumnEntries() }
    return _tableColumnEntries(of: columns.tableColumnBody)
}

/// Column content that resolves its columns itself: its `tableColumnBody` is never called.
extension TableColumnContent where TableColumnBody == Never {
    nonisolated public var tableColumnBody: Never { fatalError("\(Self.self) has no table column body") }
}

extension Never: TableColumnContent {
    public typealias TableColumnSortComparator = Never
}

/// A column of a table: a title, and the cell each row shows in it.
nonisolated public struct TableColumn<RowValue: Identifiable, Sort: SortComparator, Content: View, Label: View>: TableColumnContent, _TableColumnEntries {
    let label: Label
    let content: (RowValue) -> Content
    let comparator: Sort?
    var fixedWidth: CGFloat?
    var minWidth: CGFloat?
    var idealWidth: CGFloat?
    var maxWidth: CGFloat?

    init(label: Label, comparator: Sort?, content: @escaping (RowValue) -> Content) {
        self.label = label
        self.comparator = comparator
        self.content = content
    }

    public typealias TableRowValue = RowValue
    public typealias TableColumnSortComparator = Sort
    public typealias TableColumnBody = Never

    @MainActor func _tableColumnEntries() -> [_TableColumnEntry] {
        let content = self.content
        return [_TableColumnEntry(label: AnyView(label), content: { AnyView(content($0 as! RowValue)) }, comparator: comparator.map { $0 as Any },
                                  width: fixedWidth, minWidth: minWidth, idealWidth: idealWidth, maxWidth: maxWidth)]
    }
}

extension TableColumn where RowValue: Identifiable, Sort: SortComparator, Content: View, Label: View {
    /// The column at its default width.
    nonisolated public func width() -> TableColumn<RowValue, Sort, Content, Label> {
        var column = self
        (column.fixedWidth, column.minWidth, column.idealWidth, column.maxWidth) = (nil, nil, nil, nil)
        return column
    }

    /// The column at a fixed width; nil gives it its default width.
    nonisolated public func width(_ width: CGFloat? = nil) -> TableColumn<RowValue, Sort, Content, Label> {
        var column = self
        column.fixedWidth = width
        return column
    }

    /// The column between a minimum and a maximum width, at its ideal width when there's room.
    nonisolated public func width(min: CGFloat? = nil, ideal: CGFloat? = nil, max: CGFloat? = nil) -> TableColumn<RowValue, Sort, Content, Label> {
        var column = self
        (column.fixedWidth, column.minWidth, column.idealWidth, column.maxWidth) = (nil, min, ideal, max)
        return column
    }
}

extension TableColumn where RowValue: Identifiable, Sort == Never, Content: View, Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(titleKey), comparator: nil, content: content)
    }

    nonisolated public init(_ text: Text, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: text, comparator: nil, content: content)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(titleResource), comparator: nil, content: content)
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(title), comparator: nil, content: content)
    }

    /// A column that shows a string of the row's value.
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, String>) where Content == Text {
        self.init(label: Text(titleKey), comparator: nil) { Text(verbatim: $0[keyPath: value]) }
    }

    nonisolated public init(_ text: Text, value: KeyPath<RowValue, String>) where Content == Text {
        self.init(label: text, comparator: nil) { Text(verbatim: $0[keyPath: value]) }
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, value: KeyPath<RowValue, String>) where Content == Text {
        self.init(label: Text(titleResource), comparator: nil) { Text(verbatim: $0[keyPath: value]) }
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, String>) where Content == Text {
        self.init(label: Text(title), comparator: nil) { Text(verbatim: $0[keyPath: value]) }
    }
}

extension TableColumn where RowValue: Identifiable, RowValue == Sort.Compared, Sort: SortComparator, Content: View, Label == Text {
    /// A column that sorts the rows with `comparator`.
    nonisolated public init(_ titleKey: LocalizedStringKey, sortUsing comparator: Sort, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(titleKey), comparator: comparator, content: content)
    }

    nonisolated public init(_ text: Text, sortUsing comparator: Sort, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: text, comparator: comparator, content: content)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, sortUsing comparator: Sort, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(titleResource), comparator: comparator, content: content)
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, sortUsing comparator: Sort, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(title), comparator: comparator, content: content)
    }
}

extension TableColumn where RowValue: Identifiable, Sort == KeyPathComparator<RowValue>, Content: View, Label == Text {
    /// A column that shows a string of the row's value, and sorts by it.
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, String>,
                            comparator: String.StandardComparator = .lexical) where Content == Text {
        self.init(label: Text(titleKey), comparator: KeyPathComparator(value, comparator: comparator)) { Text(verbatim: $0[keyPath: value]) }
    }

    nonisolated public init(_ text: Text, value: KeyPath<RowValue, String>, comparator: String.StandardComparator = .lexical) where Content == Text {
        self.init(label: text, comparator: KeyPathComparator(value, comparator: comparator)) { Text(verbatim: $0[keyPath: value]) }
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, value: KeyPath<RowValue, String>,
                            comparator: String.StandardComparator = .lexical) where Content == Text {
        self.init(label: Text(titleResource), comparator: KeyPathComparator(value, comparator: comparator)) { Text(verbatim: $0[keyPath: value]) }
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, String>,
                                               comparator: String.StandardComparator = .lexical) where Content == Text {
        self.init(label: Text(title), comparator: KeyPathComparator(value, comparator: comparator)) { Text(verbatim: $0[keyPath: value]) }
    }

    /// A column that sorts by a comparable property of the row's value.
    nonisolated public init<V: Comparable>(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, V>, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(titleKey), comparator: KeyPathComparator(value), content: content)
    }

    nonisolated public init<V: Comparable>(_ text: Text, value: KeyPath<RowValue, V>, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: text, comparator: KeyPathComparator(value), content: content)
    }

    @_disfavoredOverload
    nonisolated public init<V: Comparable>(_ titleResource: LocalizedStringResource, value: KeyPath<RowValue, V>,
                                           @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(titleResource), comparator: KeyPathComparator(value), content: content)
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, V: Comparable>(_ title: S, value: KeyPath<RowValue, V>, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(title), comparator: KeyPathComparator(value), content: content)
    }

    /// A column that sorts by a property of the row's value, with `comparator`.
    nonisolated public init<V, C: SortComparator>(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, V>, comparator: C,
                                                  @ContentBuilder content: @escaping (RowValue) -> Content) where V == C.Compared {
        self.init(label: Text(titleKey), comparator: KeyPathComparator(value, comparator: comparator), content: content)
    }

    nonisolated public init<V, C: SortComparator>(_ text: Text, value: KeyPath<RowValue, V>, comparator: C,
                                                  @ContentBuilder content: @escaping (RowValue) -> Content) where V == C.Compared {
        self.init(label: text, comparator: KeyPathComparator(value, comparator: comparator), content: content)
    }

    @_disfavoredOverload
    nonisolated public init<V, C: SortComparator>(_ titleResource: LocalizedStringResource, value: KeyPath<RowValue, V>, comparator: C,
                                                  @ContentBuilder content: @escaping (RowValue) -> Content) where V == C.Compared {
        self.init(label: Text(titleResource), comparator: KeyPathComparator(value, comparator: comparator), content: content)
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, V, C: SortComparator>(_ title: S, value: KeyPath<RowValue, V>, comparator: C,
                                                                     @ContentBuilder content: @escaping (RowValue) -> Content) where V == C.Compared {
        self.init(label: Text(title), comparator: KeyPathComparator(value, comparator: comparator), content: content)
    }

    /// A column that sorts by a string of the row's value, with `comparator` (see docs/frameworks/swiftui.md for the
    /// default).
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, String>, comparator: String.StandardComparator = .lexical,
                            @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(titleKey), comparator: KeyPathComparator(value, comparator: comparator), content: content)
    }

    nonisolated public init(_ text: Text, value: KeyPath<RowValue, String>, comparator: String.StandardComparator = .lexical,
                            @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: text, comparator: KeyPathComparator(value, comparator: comparator), content: content)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, value: KeyPath<RowValue, String>, comparator: String.StandardComparator = .lexical,
                            @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(titleResource), comparator: KeyPathComparator(value, comparator: comparator), content: content)
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, String>, comparator: String.StandardComparator = .lexical,
                            @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(title), comparator: KeyPathComparator(value, comparator: comparator), content: content)
    }

    /// A column that sorts by an optional string of the row's value: rows without one first.
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, String?>, comparator: String.StandardComparator = .lexical,
                            @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(titleKey), comparator: KeyPathComparator(value, comparator: _OptionalSortComparator(comparator)), content: content)
    }

    nonisolated public init(_ text: Text, value: KeyPath<RowValue, String?>, comparator: String.StandardComparator = .lexical,
                            @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: text, comparator: KeyPathComparator(value, comparator: _OptionalSortComparator(comparator)), content: content)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, value: KeyPath<RowValue, String?>, comparator: String.StandardComparator = .lexical,
                            @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(titleResource), comparator: KeyPathComparator(value, comparator: _OptionalSortComparator(comparator)), content: content)
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, String?>, comparator: String.StandardComparator = .lexical,
                            @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(title), comparator: KeyPathComparator(value, comparator: _OptionalSortComparator(comparator)), content: content)
    }

    /// A column that sorts by an optional comparable property of the row's value: rows without one first.
    nonisolated public init<V: Comparable>(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, V?>, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(titleKey), comparator: KeyPathComparator(value, comparator: _OptionalSortComparator(ComparableComparator<V>())), content: content)
    }

    nonisolated public init<V: Comparable>(_ text: Text, value: KeyPath<RowValue, V?>, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: text, comparator: KeyPathComparator(value, comparator: _OptionalSortComparator(ComparableComparator<V>())), content: content)
    }

    @_disfavoredOverload
    nonisolated public init<V: Comparable>(_ titleResource: LocalizedStringResource, value: KeyPath<RowValue, V?>, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(titleResource), comparator: KeyPathComparator(value, comparator: _OptionalSortComparator(ComparableComparator<V>())), content: content)
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, V: Comparable>(_ title: S, value: KeyPath<RowValue, V?>, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(title), comparator: KeyPathComparator(value, comparator: _OptionalSortComparator(ComparableComparator<V>())), content: content)
    }

    /// A column that sorts by a Boolean property of the row's value: false first.
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, Bool>, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(titleKey), comparator: KeyPathComparator(value, comparator: _BoolSortComparator()), content: content)
    }

    nonisolated public init(_ text: Text, value: KeyPath<RowValue, Bool>, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: text, comparator: KeyPathComparator(value, comparator: _BoolSortComparator()), content: content)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, value: KeyPath<RowValue, Bool>, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(titleResource), comparator: KeyPathComparator(value, comparator: _BoolSortComparator()), content: content)
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, Bool>, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(title), comparator: KeyPathComparator(value, comparator: _BoolSortComparator()), content: content)
    }

    /// A column that sorts by an optional Boolean property of the row's value: rows without one, then false.
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, Bool?>, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(titleKey), comparator: KeyPathComparator(value, comparator: _OptionalSortComparator(_BoolSortComparator())), content: content)
    }

    nonisolated public init(_ text: Text, value: KeyPath<RowValue, Bool?>, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: text, comparator: KeyPathComparator(value, comparator: _OptionalSortComparator(_BoolSortComparator())), content: content)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, value: KeyPath<RowValue, Bool?>, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(titleResource), comparator: KeyPathComparator(value, comparator: _OptionalSortComparator(_BoolSortComparator())), content: content)
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, Bool?>, @ContentBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(title), comparator: KeyPathComparator(value, comparator: _OptionalSortComparator(_BoolSortComparator())), content: content)
    }
}

/// Orders optional values: nil before any value in forward order, then as `base` orders them.
struct _OptionalSortComparator<Base: SortComparator>: SortComparator {
    var base: Base
    init(_ base: Base) { self.base = base }
    var order: SortOrder {
        get { base.order }
        set { base.order = newValue }
    }
    func compare(_ lhs: Base.Compared?, _ rhs: Base.Compared?) -> ComparisonResult {
        switch (lhs, rhs) {
        case let (l?, r?): return base.compare(l, r)
        case (nil, nil): return .orderedSame
        case (nil, _?): return order == .forward ? .orderedAscending : .orderedDescending
        case (_?, nil): return order == .forward ? .orderedDescending : .orderedAscending
        }
    }
}

/// Orders Booleans: false before true in forward order.
struct _BoolSortComparator: SortComparator {
    var order: SortOrder = .forward
    func compare(_ lhs: Bool, _ rhs: Bool) -> ComparisonResult {
        guard lhs != rhs else { return .orderedSame }
        return (lhs == false) == (order == .forward) ? .orderedAscending : .orderedDescending
    }
}

/// Columns made from a collection: one or more for each element, as a column builder makes them.
nonisolated public struct TableColumnForEach<Data: RandomAccessCollection, ID: Hashable, RowValue, Sort, Content: TableColumnContent>: TableColumnContent,
    _TableColumnEntries
where RowValue == Content.TableRowValue, Sort == Content.TableColumnSortComparator {
    public var data: Data
    public var content: (Data.Element) -> Content

    public typealias TableRowValue = RowValue
    public typealias TableColumnSortComparator = Sort
    public typealias TableColumnBody = Never

    nonisolated public init(_ data: Data, id: KeyPath<Data.Element, ID>,
                            @TableColumnBuilder<RowValue, Sort> content: @escaping (Data.Element) -> Content) {
        self.data = data
        self.content = content
    }

    @MainActor func _tableColumnEntries() -> [_TableColumnEntry] { data.flatMap { SwiftUI._tableColumnEntries(of: content($0)) } }
}

extension TableColumnForEach where ID == Data.Element.ID, Data.Element: Identifiable {
    nonisolated public init(_ data: Data, @TableColumnBuilder<RowValue, Sort> content: @escaping (Data.Element) -> Content) {
        self.data = data
        self.content = content
    }
}

extension TableColumnForEach where Data == Range<Int>, ID == Int {
    nonisolated public init(_ data: Range<Int>, @TableColumnBuilder<RowValue, Sort> content: @escaping (Int) -> Content) {
        self.data = data
        self.content = content
    }
}

/// A fixed list of column contents, as a column builder makes from several statements.
nonisolated public struct TupleTableColumnContent<RowValue: Identifiable, Sort: SortComparator, T>: TableColumnContent, _TableColumnEntries {
    public var value: T
    let entries: @MainActor () -> [_TableColumnEntry]

    public typealias TableRowValue = RowValue
    public typealias TableColumnSortComparator = Sort
    public typealias TableColumnBody = Never

    @MainActor func _tableColumnEntries() -> [_TableColumnEntry] { entries() }
}

/// Column content with a change made to each of its columns.
nonisolated struct _ModifiedTableColumns<Base: TableColumnContent>: TableColumnContent, _TableColumnEntries {
    let base: Base
    let change: @MainActor (inout _TableColumnEntry) -> Void

    typealias TableRowValue = Base.TableRowValue
    typealias TableColumnSortComparator = Base.TableColumnSortComparator
    typealias TableColumnBody = Never

    @MainActor func _tableColumnEntries() -> [_TableColumnEntry] {
        SwiftUI._tableColumnEntries(of: base).map { entry in
            var entry = entry
            change(&entry)
            return entry
        }
    }
}

/// Columns of a type that's hidden, as the column builder makes for `#available`.
nonisolated struct _AnyTableColumns<RowValue: Identifiable, Sort: SortComparator>: TableColumnContent, _TableColumnEntries {
    let entries: @MainActor () -> [_TableColumnEntry]

    typealias TableRowValue = RowValue
    typealias TableColumnSortComparator = Sort
    typealias TableColumnBody = Never

    @MainActor func _tableColumnEntries() -> [_TableColumnEntry] { entries() }
}

extension TableColumnContent {
    /// How the column aligns its cells and its title.
    public func alignment(_ alignment: TableColumnAlignment) -> some TableColumnContent<Self.TableRowValue, Self.TableColumnSortComparator> {
        _ModifiedTableColumns(base: self) { $0.alignment = alignment }
    }

    /// Whether the column shows at first: hidden columns don't show, as the user can't show them on a phone.
    public func defaultVisibility(_ visibility: Visibility) -> some TableColumnContent<Self.TableRowValue, Self.TableColumnSortComparator> {
        _ModifiedTableColumns(base: self) { if visibility == .hidden { $0.isHidden = true } }
    }

    /// The column's identity for customization: AndroidKit's tables can't be customized, so this keeps the column as it is.
    public func customizationID(_ id: String) -> some TableColumnContent<Self.TableRowValue, Self.TableColumnSortComparator> {
        _ModifiedTableColumns(base: self) { _ in }
    }

    public func disabledCustomizationBehavior(_ behavior: TableColumnCustomizationBehavior)
        -> some TableColumnContent<Self.TableRowValue, Self.TableColumnSortComparator> {
        _ModifiedTableColumns(base: self) { _ in }
    }
}

extension Optional: TableColumnContent, _TableColumnEntries where Wrapped: TableColumnContent {
    public typealias TableRowValue = Wrapped.TableRowValue
    public typealias TableColumnSortComparator = Wrapped.TableColumnSortComparator
    public typealias TableColumnBody = Never

    @MainActor func _tableColumnEntries() -> [_TableColumnEntry] { map { SwiftUI._tableColumnEntries(of: $0) } ?? [] }
}

extension _ConditionalContent: TableColumnContent, _TableColumnEntries
where TrueContent: TableColumnContent, FalseContent: TableColumnContent, TrueContent.TableRowValue == FalseContent.TableRowValue,
      TrueContent.TableColumnSortComparator == FalseContent.TableColumnSortComparator {
    public typealias TableRowValue = TrueContent.TableRowValue
    public typealias TableColumnSortComparator = TrueContent.TableColumnSortComparator
    public typealias TableColumnBody = Never

    @MainActor func _tableColumnEntries() -> [_TableColumnEntry] {
        switch storage {
        case .trueContent(let columns): SwiftUI._tableColumnEntries(of: columns)
        case .falseContent(let columns): SwiftUI._tableColumnEntries(of: columns)
        }
    }
}

extension Group: TableColumnContent, _TableColumnEntries where Content: TableColumnContent {
    public typealias TableRowValue = Content.TableRowValue
    public typealias TableColumnSortComparator = Content.TableColumnSortComparator
    public typealias TableColumnBody = Never

    nonisolated public init<R, C>(@TableColumnBuilder<R, C> content: () -> Content) where R == Content.TableRowValue, C == Content.TableColumnSortComparator {
        self.content = content()
    }

    @MainActor func _tableColumnEntries() -> [_TableColumnEntry] { SwiftUI._tableColumnEntries(of: content) }
}

/// Builds table columns from `TableColumn`s, `if` and `TableColumnForEach` in a closure.
@resultBuilder
public struct TableColumnBuilder<RowValue: Identifiable, Sort: SortComparator> {
    public static func buildExpression<Column: TableColumnContent>(_ column: Column) -> Column
    where RowValue == Column.TableRowValue, Sort == Column.TableColumnSortComparator { column }

    // A sortable column is preferred where both kinds of column fit, as in a table with a sort order.
    @_disfavoredOverload
    public static func buildExpression<Column: TableColumnContent>(_ column: Column) -> Column
    where RowValue == Column.TableRowValue, Column.TableColumnSortComparator == Never { column }

    public static func buildExpression<Content: View, Label: View>(_ column: TableColumn<RowValue, Sort, Content, Label>) -> TableColumn<RowValue, Sort, Content, Label> {
        column
    }

    @_disfavoredOverload
    public static func buildExpression<Content: View, Label: View>(_ column: TableColumn<RowValue, Never, Content, Label>)
        -> TableColumn<RowValue, Never, Content, Label> {
        column
    }

    public static func buildBlock<Column: TableColumnContent>(_ column: Column) -> Column
    where RowValue == Column.TableRowValue, Sort == Column.TableColumnSortComparator { column }

    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent>(_ c0: C0, _ c1: C1) -> TupleTableColumnContent<RowValue, Sort, (C0, C1)>
    where RowValue == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue {
        TupleTableColumnContent(value: (c0, c1)) { _tableColumnEntries(of: c0) + _tableColumnEntries(of: c1) }
    }

    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent>(_ c0: C0, _ c1: C1, _ c2: C2)
        -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2)>
    where RowValue == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue {
        TupleTableColumnContent(value: (c0, c1, c2)) { _join([_tableColumnEntries(of: c0), _tableColumnEntries(of: c1), _tableColumnEntries(of: c2)]) }
    }

    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3
    ) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3)>
    where RowValue == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue {
        TupleTableColumnContent(value: (c0, c1, c2, c3)) {
            _join([_tableColumnEntries(of: c0), _tableColumnEntries(of: c1), _tableColumnEntries(of: c2), _tableColumnEntries(of: c3)])
        }
    }

    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent, C4: TableColumnContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4
    ) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3, C4)>
    where RowValue == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue,
          C3.TableRowValue == C4.TableRowValue {
        TupleTableColumnContent(value: (c0, c1, c2, c3, c4)) {
            _join([_tableColumnEntries(of: c0), _tableColumnEntries(of: c1), _tableColumnEntries(of: c2), _tableColumnEntries(of: c3), _tableColumnEntries(of: c4)])
        }
    }

    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent, C4: TableColumnContent,
                                  C5: TableColumnContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5
    ) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3, C4, C5)>
    where RowValue == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue,
          C3.TableRowValue == C4.TableRowValue, C4.TableRowValue == C5.TableRowValue {
        TupleTableColumnContent(value: (c0, c1, c2, c3, c4, c5)) {
            _join([_tableColumnEntries(of: c0), _tableColumnEntries(of: c1), _tableColumnEntries(of: c2), _tableColumnEntries(of: c3), _tableColumnEntries(of: c4),
                   _tableColumnEntries(of: c5)])
        }
    }

    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent, C4: TableColumnContent,
                                  C5: TableColumnContent, C6: TableColumnContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6
    ) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3, C4, C5, C6)>
    where RowValue == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue,
          C3.TableRowValue == C4.TableRowValue, C4.TableRowValue == C5.TableRowValue, C5.TableRowValue == C6.TableRowValue {
        TupleTableColumnContent(value: (c0, c1, c2, c3, c4, c5, c6)) {
            _join([_tableColumnEntries(of: c0), _tableColumnEntries(of: c1), _tableColumnEntries(of: c2), _tableColumnEntries(of: c3), _tableColumnEntries(of: c4),
                   _tableColumnEntries(of: c5), _tableColumnEntries(of: c6)])
        }
    }

    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent, C4: TableColumnContent,
                                  C5: TableColumnContent, C6: TableColumnContent, C7: TableColumnContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7
    ) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3, C4, C5, C6, C7)>
    where RowValue == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue,
          C3.TableRowValue == C4.TableRowValue, C4.TableRowValue == C5.TableRowValue, C5.TableRowValue == C6.TableRowValue,
          C6.TableRowValue == C7.TableRowValue {
        TupleTableColumnContent(value: (c0, c1, c2, c3, c4, c5, c6, c7)) {
            _join([_tableColumnEntries(of: c0), _tableColumnEntries(of: c1), _tableColumnEntries(of: c2), _tableColumnEntries(of: c3), _tableColumnEntries(of: c4),
                   _tableColumnEntries(of: c5), _tableColumnEntries(of: c6), _tableColumnEntries(of: c7)])
        }
    }

    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent, C4: TableColumnContent,
                                  C5: TableColumnContent, C6: TableColumnContent, C7: TableColumnContent, C8: TableColumnContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8
    ) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3, C4, C5, C6, C7, C8)>
    where RowValue == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue,
          C3.TableRowValue == C4.TableRowValue, C4.TableRowValue == C5.TableRowValue, C5.TableRowValue == C6.TableRowValue,
          C6.TableRowValue == C7.TableRowValue, C7.TableRowValue == C8.TableRowValue {
        TupleTableColumnContent(value: (c0, c1, c2, c3, c4, c5, c6, c7, c8)) {
            _join([_tableColumnEntries(of: c0), _tableColumnEntries(of: c1), _tableColumnEntries(of: c2), _tableColumnEntries(of: c3), _tableColumnEntries(of: c4),
                   _tableColumnEntries(of: c5), _tableColumnEntries(of: c6), _tableColumnEntries(of: c7), _tableColumnEntries(of: c8)])
        }
    }

    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent, C4: TableColumnContent,
                                  C5: TableColumnContent, C6: TableColumnContent, C7: TableColumnContent, C8: TableColumnContent, C9: TableColumnContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9
    ) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3, C4, C5, C6, C7, C8, C9)>
    where RowValue == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue,
          C3.TableRowValue == C4.TableRowValue, C4.TableRowValue == C5.TableRowValue, C5.TableRowValue == C6.TableRowValue,
          C6.TableRowValue == C7.TableRowValue, C7.TableRowValue == C8.TableRowValue, C8.TableRowValue == C9.TableRowValue {
        TupleTableColumnContent(value: (c0, c1, c2, c3, c4, c5, c6, c7, c8, c9)) {
            _join([_tableColumnEntries(of: c0), _tableColumnEntries(of: c1), _tableColumnEntries(of: c2), _tableColumnEntries(of: c3), _tableColumnEntries(of: c4),
                   _tableColumnEntries(of: c5), _tableColumnEntries(of: c6), _tableColumnEntries(of: c7), _tableColumnEntries(of: c8), _tableColumnEntries(of: c9)])
        }
    }

    public static func buildIf<C: TableColumnContent>(_ content: C?) -> C? where RowValue == C.TableRowValue, Sort == C.TableColumnSortComparator { content }

    public static func buildIf<C: TableColumnContent>(_ content: C?) -> C? where RowValue == C.TableRowValue, C.TableColumnSortComparator == Never { content }

    public static func buildEither<T: TableColumnContent, F: TableColumnContent>(first: T) -> _ConditionalContent<T, F>
    where RowValue == T.TableRowValue, Sort == T.TableColumnSortComparator, T.TableColumnSortComparator == F.TableColumnSortComparator,
          T.TableRowValue == F.TableRowValue {
        _ConditionalContent(storage: .trueContent(first))
    }

    public static func buildEither<T: TableColumnContent, F: TableColumnContent>(second: F) -> _ConditionalContent<T, F>
    where RowValue == T.TableRowValue, Sort == T.TableColumnSortComparator, T.TableColumnSortComparator == F.TableColumnSortComparator,
          T.TableRowValue == F.TableRowValue {
        _ConditionalContent(storage: .falseContent(second))
    }

    public static func buildEither<T: TableColumnContent, F: TableColumnContent>(first: T) -> _ConditionalContent<T, F>
    where RowValue == T.TableRowValue, T.TableColumnSortComparator == Never, T.TableRowValue == F.TableRowValue, F.TableColumnSortComparator == Never {
        _ConditionalContent(storage: .trueContent(first))
    }

    public static func buildEither<T: TableColumnContent, F: TableColumnContent>(second: F) -> _ConditionalContent<T, F>
    where RowValue == T.TableRowValue, T.TableColumnSortComparator == Never, T.TableRowValue == F.TableRowValue, F.TableColumnSortComparator == Never {
        _ConditionalContent(storage: .falseContent(second))
    }

    public static func buildLimitedAvailability(_ content: any TableColumnContent<RowValue, Sort>) -> some TableColumnContent<RowValue, Sort> {
        _AnyTableColumns<RowValue, Sort> { _tableColumnEntries(of: content) }
    }

    public static func buildLimitedAvailability(_ content: any TableColumnContent<RowValue, Never>) -> some TableColumnContent<RowValue, Never> {
        _AnyTableColumns<RowValue, Never> { _tableColumnEntries(of: content) }
    }

    static func _join(_ parts: [[_TableColumnEntry]]) -> [_TableColumnEntry] { parts.flatMap { $0 } }
}

// MARK: - Styles

/// How a table looks.
@MainActor @preconcurrency
public protocol TableStyle {
    associatedtype Body: View
    typealias Configuration = TableStyleConfiguration
    @ContentBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body
}

/// The table a table style shows.
public struct TableStyleConfiguration {
    let table: AnyView
    let inset: Bool
}

/// The table as it is on the platform: plain rows in a compact width.
nonisolated public struct AutomaticTableStyle: TableStyle {
    nonisolated public func makeBody(configuration: AutomaticTableStyle.Configuration) -> some View { configuration.table }
}

/// The table with its rows inset from the edges.
nonisolated public struct InsetTableStyle: TableStyle {
    nonisolated public init() {}
    nonisolated public func makeBody(configuration: InsetTableStyle.Configuration) -> some View { configuration.table }
}

extension TableStyle where Self == AutomaticTableStyle {
    public static var automatic: AutomaticTableStyle { AutomaticTableStyle() }
}

extension TableStyle where Self == InsetTableStyle {
    public static var inset: InsetTableStyle { InsetTableStyle() }
}

enum _TableStyleKey: EnvironmentKey { nonisolated(unsafe) static let defaultValue: (any TableStyle)? = nil }
enum _TableColumnHeadersKey: EnvironmentKey { static let defaultValue: Visibility = .automatic }

extension EnvironmentValues {
    var tableStyle: (any TableStyle)? {
        get { self[_TableStyleKey.self] }
        set { self[_TableStyleKey.self] = newValue }
    }

    var tableColumnHeaders: Visibility {
        get { self[_TableColumnHeadersKey.self] }
        set { self[_TableColumnHeadersKey.self] = newValue }
    }
}

extension View {
    /// The style of tables inside.
    nonisolated public func tableStyle<S: TableStyle>(_ style: S) -> some View {
        environment(\.tableStyle, style)
    }

    /// Whether tables inside show the header row of column titles, which they show in a regular width.
    nonisolated public func tableColumnHeaders(_ visibility: Visibility) -> some View {
        environment(\.tableColumnHeaders, visibility)
    }
}

// MARK: - Table

/// What a table's selection holds, for its rows to read and change.
struct _TableSelection {
    let isSelected: @MainActor (AnyHashable) -> Bool
    let toggle: @MainActor (AnyHashable) -> Void
}

/// What a table's sort order is, for its header to show and change.
struct _TableSortOrder {
    /// The order of the sort by `comparator`, when it's the one the rows are sorted by first.
    let order: @MainActor (Any) -> SortOrder?
    /// Sorts by `comparator` first, or reverses it if it's already first.
    let sort: @MainActor (Any) -> Void
}

/// Rows of values shown in columns: in a compact width each row's first column, in a regular width every column
/// under a header row.
nonisolated public struct Table<Value, Rows: TableRowContent, Columns: TableColumnContent>: View, _PrimitiveView
where Value == Rows.TableRowValue, Rows.TableRowValue == Columns.TableRowValue {
    let rows: Rows
    let columns: Columns
    let selection: _TableSelection?
    let sortOrder: _TableSortOrder?

    public typealias Body = Never

    @MainActor func _makeNode() -> ViewNode { ContentNode() }

    init(rows: Rows, columns: Columns, selection: _TableSelection?, sortOrder: _TableSortOrder?) {
        self.rows = rows
        self.columns = columns
        self.selection = selection
        self.sortOrder = sortOrder
    }

    nonisolated static func selection(_ binding: Binding<Value.ID?>) -> _TableSelection {
        _TableSelection(isSelected: { id in binding.wrappedValue.map { AnyHashable($0) == id } ?? false },
                        toggle: { id in if let id = id.base as? Value.ID { binding.wrappedValue = id } })
    }

    nonisolated static func selection(_ binding: Binding<Set<Value.ID>>) -> _TableSelection {
        _TableSelection(isSelected: { id in (id.base as? Value.ID).map { binding.wrappedValue.contains($0) } ?? false },
                        toggle: { id in
                            guard let id = id.base as? Value.ID else { return }
                            if binding.wrappedValue.contains(id) { binding.wrappedValue.remove(id) } else { binding.wrappedValue.insert(id) }
                        })
    }

    nonisolated static func sortOrder<Sort: SortComparator>(_ binding: Binding<[Sort]>) -> _TableSortOrder {
        func same(_ a: Sort, _ b: Sort) -> Bool {
            var a = a, b = b
            a.order = .forward
            b.order = .forward
            return a == b
        }
        return _TableSortOrder(
            order: { comparator in
                guard let comparator = comparator as? Sort, let first = binding.wrappedValue.first, same(first, comparator) else { return nil }
                return first.order
            },
            sort: { comparator in
                guard let comparator = comparator as? Sort else { return }
                var order = binding.wrappedValue
                if let first = order.first, same(first, comparator) {
                    order[0].order = first.order == .forward ? .reverse : .forward
                } else {
                    order.removeAll { same($0, comparator) }
                    order.insert(comparator, at: 0)
                }
                binding.wrappedValue = order
            })
    }
}

extension Table: _ContentProviding {
    var anyContent: any View {
        let rows = self.rows, columns = self.columns
        return _TableView(rows: { _tableRowNodes(of: rows) }, columns: { _tableColumnEntries(of: columns) }, selection: selection, sortOrder: sortOrder)
    }
}

extension Table {
    // Tables of a collection's elements.

    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, @TableColumnBuilder<Value, Never> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element {
        self.init(rows: TableForEachContent(data: data), columns: columns(), selection: nil, sortOrder: nil)
    }

    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, selection: Binding<Value.ID?>, @TableColumnBuilder<Value, Never> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element {
        self.init(rows: TableForEachContent(data: data), columns: columns(), selection: Self.selection(selection), sortOrder: nil)
    }

    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, selection: Binding<Set<Value.ID>>,
                                                          @TableColumnBuilder<Value, Never> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element {
        self.init(rows: TableForEachContent(data: data), columns: columns(), selection: Self.selection(selection), sortOrder: nil)
    }

    nonisolated public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, sortOrder: Binding<[Sort]>,
                                                                                @TableColumnBuilder<Value, Sort> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element, Data.Element == Sort.Compared {
        self.init(rows: TableForEachContent(data: data), columns: columns(), selection: nil, sortOrder: Self.sortOrder(sortOrder))
    }

    nonisolated public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, selection: Binding<Value.ID?>, sortOrder: Binding<[Sort]>,
                                                                                @TableColumnBuilder<Value, Sort> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element, Data.Element == Sort.Compared {
        self.init(rows: TableForEachContent(data: data), columns: columns(), selection: Self.selection(selection), sortOrder: Self.sortOrder(sortOrder))
    }

    nonisolated public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, selection: Binding<Set<Value.ID>>, sortOrder: Binding<[Sort]>,
                                                                                @TableColumnBuilder<Value, Sort> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element, Data.Element == Sort.Compared {
        self.init(rows: TableForEachContent(data: data), columns: columns(), selection: Self.selection(selection), sortOrder: Self.sortOrder(sortOrder))
    }

    // With column customization, which AndroidKit's tables don't offer: the columns show as they're written.

    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, columnCustomization: Binding<TableColumnCustomization<Value>>,
                                                          @TableColumnBuilder<Value, Never> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element {
        self.init(data, columns: columns)
    }

    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, selection: Binding<Value.ID?>, columnCustomization: Binding<TableColumnCustomization<Value>>,
                                                          @TableColumnBuilder<Value, Never> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element {
        self.init(data, selection: selection, columns: columns)
    }

    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, selection: Binding<Set<Value.ID>>,
                                                          columnCustomization: Binding<TableColumnCustomization<Value>>,
                                                          @TableColumnBuilder<Value, Never> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element {
        self.init(data, selection: selection, columns: columns)
    }

    nonisolated public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, sortOrder: Binding<[Sort]>,
                                                                                columnCustomization: Binding<TableColumnCustomization<Value>>,
                                                                                @TableColumnBuilder<Value, Sort> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element, Data.Element == Sort.Compared {
        self.init(data, sortOrder: sortOrder, columns: columns)
    }

    nonisolated public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, selection: Binding<Value.ID?>, sortOrder: Binding<[Sort]>,
                                                                                columnCustomization: Binding<TableColumnCustomization<Value>>,
                                                                                @TableColumnBuilder<Value, Sort> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element, Data.Element == Sort.Compared {
        self.init(data, selection: selection, sortOrder: sortOrder, columns: columns)
    }

    nonisolated public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, selection: Binding<Set<Value.ID>>, sortOrder: Binding<[Sort]>,
                                                                                columnCustomization: Binding<TableColumnCustomization<Value>>,
                                                                                @TableColumnBuilder<Value, Sort> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element, Data.Element == Sort.Compared {
        self.init(data, selection: selection, sortOrder: sortOrder, columns: columns)
    }

    // Tables of a tree of values: each value's row has its children's rows under it.

    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, children: KeyPath<Value, Data?>,
                                                          columnCustomization: Binding<TableColumnCustomization<Value>>? = nil,
                                                          @TableColumnBuilder<Value, Never> columns: () -> Columns)
    where Rows == TableOutlineGroupContent<Data>, Columns.TableRowValue == Data.Element {
        self.init(rows: TableOutlineGroupContent(data: data, children: children), columns: columns(), selection: nil, sortOrder: nil)
    }

    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, children: KeyPath<Data.Element, Data?>, selection: Binding<Value.ID?>,
                                                          columnCustomization: Binding<TableColumnCustomization<Value>>? = nil,
                                                          @TableColumnBuilder<Value, Never> columns: () -> Columns)
    where Rows == TableOutlineGroupContent<Data>, Columns.TableRowValue == Data.Element {
        self.init(rows: TableOutlineGroupContent(data: data, children: children), columns: columns(), selection: Self.selection(selection), sortOrder: nil)
    }

    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, children: KeyPath<Data.Element, Data?>, selection: Binding<Set<Value.ID>>,
                                                          columnCustomization: Binding<TableColumnCustomization<Value>>? = nil,
                                                          @TableColumnBuilder<Value, Never> columns: () -> Columns)
    where Rows == TableOutlineGroupContent<Data>, Columns.TableRowValue == Data.Element {
        self.init(rows: TableOutlineGroupContent(data: data, children: children), columns: columns(), selection: Self.selection(selection), sortOrder: nil)
    }

    nonisolated public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, children: KeyPath<Data.Element, Data?>, sortOrder: Binding<[Sort]>,
                                                                                columnCustomization: Binding<TableColumnCustomization<Value>>? = nil,
                                                                                @TableColumnBuilder<Value, Sort> columns: () -> Columns)
    where Rows == TableOutlineGroupContent<Data>, Columns.TableRowValue == Data.Element, Data.Element == Sort.Compared {
        self.init(rows: TableOutlineGroupContent(data: data, children: children), columns: columns(), selection: nil, sortOrder: Self.sortOrder(sortOrder))
    }

    nonisolated public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, children: KeyPath<Data.Element, Data?>,
                                                                                selection: Binding<Value.ID?>, sortOrder: Binding<[Sort]>,
                                                                                columnCustomization: Binding<TableColumnCustomization<Value>>? = nil,
                                                                                @TableColumnBuilder<Value, Sort> columns: () -> Columns)
    where Rows == TableOutlineGroupContent<Data>, Columns.TableRowValue == Data.Element, Data.Element == Sort.Compared {
        self.init(rows: TableOutlineGroupContent(data: data, children: children), columns: columns(), selection: Self.selection(selection),
                  sortOrder: Self.sortOrder(sortOrder))
    }

    nonisolated public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, children: KeyPath<Data.Element, Data?>,
                                                                                selection: Binding<Set<Value.ID>>, sortOrder: Binding<[Sort]>,
                                                                                columnCustomization: Binding<TableColumnCustomization<Value>>? = nil,
                                                                                @TableColumnBuilder<Value, Sort> columns: () -> Columns)
    where Rows == TableOutlineGroupContent<Data>, Columns.TableRowValue == Data.Element, Data.Element == Sort.Compared {
        self.init(rows: TableOutlineGroupContent(data: data, children: children), columns: columns(), selection: Self.selection(selection),
                  sortOrder: Self.sortOrder(sortOrder))
    }

    // Tables whose rows are written out with a row builder.

    nonisolated public init(of valueType: Value.Type, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) {
        self.init(rows: rows(), columns: columns(), selection: nil, sortOrder: nil)
    }

    nonisolated public init(of valueType: Value.Type, selection: Binding<Value.ID?>, @TableColumnBuilder<Value, Never> columns: () -> Columns,
                            @TableRowBuilder<Value> rows: () -> Rows) {
        self.init(rows: rows(), columns: columns(), selection: Self.selection(selection), sortOrder: nil)
    }

    nonisolated public init(of valueType: Value.Type, selection: Binding<Set<Value.ID>>, @TableColumnBuilder<Value, Never> columns: () -> Columns,
                            @TableRowBuilder<Value> rows: () -> Rows) {
        self.init(rows: rows(), columns: columns(), selection: Self.selection(selection), sortOrder: nil)
    }

    nonisolated public init<Sort: SortComparator>(sortOrder: Binding<[Sort]>, @TableColumnBuilder<Value, Sort> columns: () -> Columns,
                                                  @TableRowBuilder<Value> rows: () -> Rows)
    where Columns.TableRowValue == Sort.Compared {
        self.init(rows: rows(), columns: columns(), selection: nil, sortOrder: Self.sortOrder(sortOrder))
    }

    nonisolated public init<Sort: SortComparator>(of valueType: Value.Type, sortOrder: Binding<[Sort]>, @TableColumnBuilder<Value, Sort> columns: () -> Columns,
                                                  @TableRowBuilder<Value> rows: () -> Rows)
    where Columns.TableRowValue == Sort.Compared {
        self.init(rows: rows(), columns: columns(), selection: nil, sortOrder: Self.sortOrder(sortOrder))
    }

    nonisolated public init<Sort: SortComparator>(selection: Binding<Value.ID?>, sortOrder: Binding<[Sort]>, @TableColumnBuilder<Value, Sort> columns: () -> Columns,
                                                  @TableRowBuilder<Value> rows: () -> Rows)
    where Columns.TableRowValue == Sort.Compared {
        self.init(rows: rows(), columns: columns(), selection: Self.selection(selection), sortOrder: Self.sortOrder(sortOrder))
    }

    nonisolated public init<Sort: SortComparator>(selection: Binding<Set<Value.ID>>, sortOrder: Binding<[Sort]>,
                                                  @TableColumnBuilder<Value, Sort> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows)
    where Columns.TableRowValue == Sort.Compared {
        self.init(rows: rows(), columns: columns(), selection: Self.selection(selection), sortOrder: Self.sortOrder(sortOrder))
    }

    nonisolated public init<Sort: SortComparator>(of valueType: Value.Type, selection: Binding<Value.ID?>, sortOrder: Binding<[Sort]>,
                                                  @TableColumnBuilder<Value, Sort> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows)
    where Columns.TableRowValue == Sort.Compared {
        self.init(rows: rows(), columns: columns(), selection: Self.selection(selection), sortOrder: Self.sortOrder(sortOrder))
    }

    nonisolated public init<Sort: SortComparator>(of valueType: Value.Type, selection: Binding<Set<Value.ID>>, sortOrder: Binding<[Sort]>,
                                                  @TableColumnBuilder<Value, Sort> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows)
    where Columns.TableRowValue == Sort.Compared {
        self.init(rows: rows(), columns: columns(), selection: Self.selection(selection), sortOrder: Self.sortOrder(sortOrder))
    }

    nonisolated public init(of valueType: Value.Type, columnCustomization: Binding<TableColumnCustomization<Value>>,
                            @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) {
        self.init(rows: rows(), columns: columns(), selection: nil, sortOrder: nil)
    }

    nonisolated public init(of valueType: Value.Type, selection: Binding<Value.ID?>, columnCustomization: Binding<TableColumnCustomization<Value>>,
                            @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) {
        self.init(rows: rows(), columns: columns(), selection: Self.selection(selection), sortOrder: nil)
    }

    nonisolated public init(of valueType: Value.Type, selection: Binding<Set<Value.ID>>, columnCustomization: Binding<TableColumnCustomization<Value>>,
                            @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) {
        self.init(rows: rows(), columns: columns(), selection: Self.selection(selection), sortOrder: nil)
    }

    nonisolated public init<Sort: SortComparator>(of valueType: Value.Type = Value.self, sortOrder: Binding<[Sort]>,
                                                  columnCustomization: Binding<TableColumnCustomization<Value>>,
                                                  @TableColumnBuilder<Value, Sort> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows)
    where Columns.TableRowValue == Sort.Compared {
        self.init(rows: rows(), columns: columns(), selection: nil, sortOrder: Self.sortOrder(sortOrder))
    }

    nonisolated public init<Sort: SortComparator>(of valueType: Value.Type = Value.self, selection: Binding<Value.ID?>, sortOrder: Binding<[Sort]>,
                                                  columnCustomization: Binding<TableColumnCustomization<Value>>,
                                                  @TableColumnBuilder<Value, Sort> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows)
    where Columns.TableRowValue == Sort.Compared {
        self.init(rows: rows(), columns: columns(), selection: Self.selection(selection), sortOrder: Self.sortOrder(sortOrder))
    }

    nonisolated public init<Sort: SortComparator>(of valueType: Value.Type = Value.self, selection: Binding<Set<Value.ID>>, sortOrder: Binding<[Sort]>,
                                                  columnCustomization: Binding<TableColumnCustomization<Value>>,
                                                  @TableColumnBuilder<Value, Sort> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows)
    where Columns.TableRowValue == Sort.Compared {
        self.init(rows: rows(), columns: columns(), selection: Self.selection(selection), sortOrder: Self.sortOrder(sortOrder))
    }
}

/// One line of a table as shown: a row at a depth in the outline, or a section header.
struct _TableLine: Identifiable {
    enum Kind {
        case row(value: Any, traits: _TableRowTraits, depth: Int, disclosure: (isExpanded: Bool, toggle: @MainActor () -> Void)?)
        case header(AnyView)
    }

    let id: AnyHashable
    let kind: Kind
}

/// The table, laid out: a list of its lines, under a header row of column titles in a regular width.
struct _TableView: View {
    let rows: @MainActor () -> [_TableRowNode]
    let columns: @MainActor () -> [_TableColumnEntry]
    let selection: _TableSelection?
    let sortOrder: _TableSortOrder?

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.tableColumnHeaders) private var headers
    @Environment(\.tableStyle) private var style
    @State private var expanded: Set<AnyHashable> = []

    /// The rows as lines, with the rows under collapsed disclosure rows left out.
    func lines(_ nodes: [_TableRowNode], depth: Int, into lines: inout [_TableLine], headerCount: inout Int) {
        for node in nodes {
            switch node {
            case .row(let value, let id, let traits):
                lines.append(_TableLine(id: id, kind: .row(value: value, traits: traits, depth: depth, disclosure: nil)))
            case .header(let view):
                headerCount += 1
                lines.append(_TableLine(id: AnyHashable("_TableHeader\(headerCount)"), kind: .header(view)))
            case .disclosure(let parent, let children, let binding):
                var parentLines: [_TableLine] = []
                self.lines(parent, depth: depth, into: &parentLines, headerCount: &headerCount)
                guard let first = parentLines.first, case .row(let value, let traits, _, _) = first.kind else {
                    lines += parentLines
                    continue
                }
                let id = first.id
                let isExpanded = binding?.wrappedValue ?? expanded.contains(id)
                let expandedState = $expanded
                let toggle: @MainActor () -> Void = {
                    if let binding { binding.wrappedValue.toggle() } else if expandedState.wrappedValue.contains(id) {
                        expandedState.wrappedValue.remove(id)
                    } else {
                        expandedState.wrappedValue.insert(id)
                    }
                }
                lines.append(_TableLine(id: id, kind: .row(value: value, traits: traits, depth: depth, disclosure: (isExpanded, toggle))))
                lines += parentLines.dropFirst()
                if isExpanded { self.lines(children, depth: depth + 1, into: &lines, headerCount: &headerCount) }
            }
        }
    }

    var body: some View {
        var lines: [_TableLine] = []
        var headerCount = 0
        self.lines(rows(), depth: 0, into: &lines, headerCount: &headerCount)
        let shown = columns().filter { !$0.isHidden }
        let compact = sizeClass != .regular
        // A phone shows the first column only, as a list, and no header row.
        let visible = compact ? Array(shown.prefix(1)) : shown
        let showsHeaders = headers == .visible || (headers == .automatic && !compact)
        let table = VStack(spacing: 0) {
            if showsHeaders {
                headerRow(visible)
                Divider()
            }
            List {
                ForEach(lines) { line in
                    lineView(line, columns: visible)
                }
            }
            .listStyle(.plain)
        }
        return Group {
            if let style {
                AnyView(any: style.makeBody(configuration: TableStyleConfiguration(table: AnyView(table), inset: style is InsetTableStyle)))
            } else {
                AnyView(table)
            }
        }
    }

    private func headerRow(_ columns: [_TableColumnEntry]) -> some View {
        HStack(spacing: 12) {
            ForEach(columns.indices, id: \.self) { index in
                let column = columns[index]
                let order = column.comparator.flatMap { sortOrder?.order($0) }
                cell(HStack(spacing: 4) {
                    column.label.font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    if let order { Image(systemName: order == .forward ? "chevron.up" : "chevron.down").font(.caption) }
                }, column: column)
                .contentShape(Rectangle())
                .onTapGesture {
                    if let comparator = column.comparator { sortOrder?.sort(comparator) }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    @ViewBuilder private func lineView(_ line: _TableLine, columns: [_TableColumnEntry]) -> some View {
        switch line.kind {
        case .header(let view):
            view.font(.headline)
        case .row(let value, let traits, let depth, let disclosure):
            let selected = selection?.isSelected(line.id) ?? false
            HStack(spacing: 12) {
                if depth > 0 || disclosure != nil {
                    HStack(spacing: 4) {
                        if let disclosure {
                            Image(systemName: disclosure.isExpanded ? "chevron.down" : "chevron.right")
                                .font(.caption)
                                .frame(width: 16)
                                .contentShape(Rectangle())
                                .onTapGesture { disclosure.toggle() }
                        } else {
                            Color.clear.frame(width: 16, height: 1)
                        }
                    }
                    .padding(.leading, CGFloat(depth) * 16)
                }
                ForEach(columns.indices, id: \.self) { index in
                    cell(columns[index].content(value), column: columns[index])
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if !traits.selectionDisabled { selection?.toggle(line.id) }
            }
            .listRowBackground(selected ? Color.accentColor.opacity(0.18) : nil)
            .contextMenu { traits.contextMenu }
        }
    }

    private func cell<V: View>(_ content: V, column: _TableColumnEntry) -> some View {
        let alignment = Alignment(horizontal: column.alignment.horizontal, vertical: .center)
        return Group {
            if let width = column.width {
                content.frame(width: width, alignment: alignment)
            } else {
                content.frame(minWidth: column.minWidth, idealWidth: column.idealWidth, maxWidth: column.maxWidth ?? .infinity, alignment: alignment)
            }
        }
    }
}
