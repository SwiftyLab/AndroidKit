// Editing collections in lists: deleting and moving rows, edit and rename buttons, and the collection helpers
// that apply those edits.
import Foundation

// MARK: Collection edits

extension MutableCollection {
    /// Moves the elements at `source` so they sit, in order, before the element that was at `destination`.
    public mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        let offsets = Array(source).filter { $0 >= 0 && $0 < count }
        guard !offsets.isEmpty else { return }
        let moving = offsets.map { self[index(startIndex, offsetBy: $0)] }
        var rest: [Element] = []
        for (offset, element) in enumerated() where !source.contains(offset) { rest.append(element) }
        let insertAt = destination - offsets.filter { $0 < destination }.count
        rest.insert(contentsOf: moving, at: Swift.min(Swift.max(0, insertAt), rest.count))
        var position = startIndex
        for element in rest {
            self[position] = element
            formIndex(after: &position)
        }
    }
}

extension RangeReplaceableCollection where Self: MutableCollection {
    /// Removes the elements at `offsets`.
    public mutating func remove(atOffsets offsets: IndexSet) {
        for offset in offsets.reversed() where offset >= 0 && offset < count {
            remove(at: index(startIndex, offsetBy: offset))
        }
    }
}

// MARK: Edit mode

enum _EditModeKey: EnvironmentKey { static var defaultValue: Binding<EditMode>? { nil } }

enum _RenameActionKey: EnvironmentKey { static var defaultValue: RenameAction? { nil } }

extension EnvironmentValues {
    /// The edit mode of the views inside; `editMode` reads and writes it.
    var _editModeBinding: Binding<EditMode>? {
        get { self[_EditModeKey.self] }
        set { self[_EditModeKey.self] = newValue }
    }

    /// The action rename buttons inside run; `rename` and `renameAction(_:)` read and set it.
    var _renameAction: RenameAction? {
        get { self[_RenameActionKey.self] }
        set { self[_RenameActionKey.self] = newValue }
    }

    /// Whether the views inside are being edited.
    var _isEditing: Bool { _editModeBinding?.wrappedValue.isEditing ?? false }
}

/// A button that switches the edit mode of the views around it between active and inactive: its title is Edit,
/// or Done while editing.
public struct EditButton: View {
    @Environment(\._editModeBinding) private var editMode

    public init() {}

    public var body: some View {
        let editing = editMode?.wrappedValue.isEditing ?? false
        Button(editing ? "Done" : "Edit") {
            guard let editMode else { return }
            editMode.wrappedValue = editing ? .inactive : .active
        }
        .fontWeight(editing ? .semibold : nil)
    }
}

/// Starts renaming: calls the action set with `renameAction(_:)` around it.
public struct RenameAction {
    let action: @MainActor () -> Void

    init(_ action: @escaping @MainActor () -> Void) { self.action = action }

    @MainActor public func callAsFunction() { action() }
}

/// A button that runs the rename action around it, titled Rename with a pencil.
public struct RenameButton<Label: View>: View {
    @Environment(\._renameAction) private var rename
    let label: Label

    public var body: some View {
        Button { rename?() } label: { label }
            .disabled(rename == nil)
    }
}

extension RenameButton where Label == SwiftUI.Label<Text, Image> {
    public init() { label = SwiftUI.Label("Rename", systemImage: "pencil") }
}

// MARK: Dynamic content

/// Views made from a collection, one per element, that a list can delete and move.
public protocol DynamicViewContent<Data>: View {
    associatedtype Data: Collection
    var data: Self.Data { get }
}

extension ForEach: DynamicViewContent where Content: View {}

extension ModifiedContent: DynamicViewContent where Content: DynamicViewContent, Modifier: ViewModifier {
    public var data: Content.Data { content.data }
}

extension DynamicViewContent {
    /// Lets the rows be deleted: while editing, each row has a delete button that calls `action` with its offset.
    public func onDelete(perform action: Optional<(IndexSet) -> Void>) -> some DynamicViewContent {
        _EditableRows(base: self, onDelete: action, onMove: (self as? any _EditableRowsProtocol)?.anyOnMove)
    }

    /// Lets the rows be moved: while editing, each row has buttons that move it up or down, calling `action` with its
    /// offset and the offset it moves before.
    public func onMove(perform action: Optional<(IndexSet, Int) -> Void>) -> some DynamicViewContent {
        _EditableRows(base: self, onDelete: (self as? any _EditableRowsProtocol)?.anyOnDelete, onMove: action)
    }
}

protocol _EditableRowsProtocol {
    var anyOnDelete: ((IndexSet) -> Void)? { get }
    var anyOnMove: ((IndexSet, Int) -> Void)? { get }
}

/// Rows with edit actions: a delete button before each row, and move buttons after it, while editing.
struct _EditableRows<Base: DynamicViewContent>: DynamicViewContent, _EditableRowsProtocol {
    let base: Base
    let onDelete: ((IndexSet) -> Void)?
    let onMove: ((IndexSet, Int) -> Void)?
    @Environment(\._isEditing) private var editing

    var data: Base.Data { base.data }
    var anyOnDelete: ((IndexSet) -> Void)? { onDelete }
    var anyOnMove: ((IndexSet, Int) -> Void)? { onMove }

    /// The rows of the base: its elements, with ids, when it's a `ForEach`.
    private var rows: [(id: AnyHashable, view: any View)] {
        var view: any View = base
        if let editable = view as? any _EditableRowsBase { view = editable.anyBase }
        if let forEach = view as? any _ForEachProtocol { return forEach.anyElements() }
        return ViewInspection.flatten(view).enumerated().map { (AnyHashable($0.offset), $0.element) }
    }

    var body: some View {
        let rows = self.rows
        ForEach(Array(rows.enumerated()), id: \.element.id) { item in
            _EditableRow(view: item.element.view, offset: item.offset, count: rows.count, editing: editing,
                         onDelete: onDelete, onMove: onMove)
        }
    }
}

protocol _EditableRowsBase {
    var anyBase: any View { get }
}

extension _EditableRows: _EditableRowsBase {
    var anyBase: any View {
        if let inner = base as? any _EditableRowsBase { return inner.anyBase }
        return base
    }
}

/// One row with its edit buttons.
struct _EditableRow: View {
    let view: any View
    let offset: Int
    let count: Int
    let editing: Bool
    let onDelete: ((IndexSet) -> Void)?
    let onMove: ((IndexSet, Int) -> Void)?

    var body: some View {
        let deletable = ViewInspection.layoutValue(_DeleteDisabledKey.self, in: view) != true
        let movable = ViewInspection.layoutValue(_MoveDisabledKey.self, in: view) != true
        let onDelete = deletable ? onDelete : nil
        let onMove = movable ? onMove : nil
        let offset = offset
        HStack(spacing: 12) {
            if editing, let onDelete {
                Button { onDelete(IndexSet(integer: offset)) } label: {
                    Image(systemName: "minus.circle.fill").foregroundStyle(Color.red)
                }
                .buttonStyle(.plain)
            }
            AnyView(any: view)
            if editing, let onMove {
                Spacer(minLength: 0)
                Button { onMove(IndexSet(integer: offset), offset - 1) } label: { Image(systemName: "chevron.up") }
                    .buttonStyle(.plain)
                    .disabled(offset == 0)
                Button { onMove(IndexSet(integer: offset), offset + 2) } label: { Image(systemName: "chevron.down") }
                    .buttonStyle(.plain)
                    .disabled(offset >= count - 1)
            }
        }
        // The row's own layout values (its insets, background, swipe actions) reach the list through the edit
        // buttons around it; out of edit mode a deletable row offers Delete as its trailing swipe action.
        .modifier(_RowValueForwarding())
        .layoutValue(key: _DefaultDeleteSwipeKey.self, value: onDelete.map { delete in _RowDelete { delete(IndexSet(integer: offset)) } })
    }
}

/// Gives a list the layout values of the row inside an edit row's stack, rather than the stack's own (none).
struct _RowValueForwarding: ViewModifier, _PrimitiveModifier {
    typealias Body = Never
    func makeNode() -> ViewNode { RowValueForwardingNode() }
}

@MainActor final class RowValueForwardingNode: ModifierNode<_RowValueForwarding> {
    override func layoutValue(_ key: ObjectIdentifier) -> Any? {
        var node: ViewNode? = child
        while let current = node, !(current is StackNode) { node = (current as? SingleChildNode)?.child }
        guard let stack = node as? StackNode else { return child?.layoutValue(key) }
        for item in stack.child?.layoutItems ?? [] {
            if let value = item.layoutValue(key) { return value }
        }
        return nil
    }
}

// MARK: Editable collections

/// The elements of a collection with their ids, as `ForEach(_:editActions:content:)` shows them.
public struct IndexedIdentifierCollection<Base: Collection, ID: Hashable>: Collection {
    /// An element: its index in the base collection and its id.
    public struct Element {
        let index: Base.Index
        let id: ID
    }

    public typealias Index = Base.Index
    public typealias Indices = DefaultIndices<IndexedIdentifierCollection<Base, ID>>
    public typealias Iterator = IndexingIterator<IndexedIdentifierCollection<Base, ID>>
    public typealias SubSequence = Slice<IndexedIdentifierCollection<Base, ID>>

    let base: Base
    let idOf: (Base.Element) -> ID

    public var startIndex: IndexedIdentifierCollection<Base, ID>.Index { base.startIndex }
    public var endIndex: IndexedIdentifierCollection<Base, ID>.Index { base.endIndex }

    public subscript(position: IndexedIdentifierCollection<Base, ID>.Index) -> IndexedIdentifierCollection<Base, ID>.Element {
        Element(index: position, id: idOf(base[position]))
    }

    public func index(after i: IndexedIdentifierCollection<Base, ID>.Index) -> IndexedIdentifierCollection<Base, ID>.Index {
        base.index(after: i)
    }
}

extension IndexedIdentifierCollection: BidirectionalCollection where Base: BidirectionalCollection {
    public func index(before i: IndexedIdentifierCollection<Base, ID>.Index) -> IndexedIdentifierCollection<Base, ID>.Index {
        base.index(before: i)
    }
}

extension IndexedIdentifierCollection: RandomAccessCollection where Base: RandomAccessCollection {
    public func index(_ i: IndexedIdentifierCollection<Base, ID>.Index, offsetBy distance: Int) -> IndexedIdentifierCollection<Base, ID>.Index {
        base.index(i, offsetBy: distance)
    }

    public func distance(from start: IndexedIdentifierCollection<Base, ID>.Index, to end: IndexedIdentifierCollection<Base, ID>.Index) -> Int {
        base.distance(from: start, to: end)
    }
}

/// One element's row in `ForEach(_:editActions:content:)`, with the edits its actions allow while editing.
public struct EditableCollectionContent<Content, Data> {
    let content: Content
    let offset: Int
    let count: Int
    let delete: (() -> Void)?
    let move: ((Int) -> Void)?
}

extension EditableCollectionContent: View where Content: View {
    public var body: some View {
        _EditableCollectionRow(content: content, offset: offset, count: count, delete: delete, move: move)
    }
}

struct _EditableCollectionRow<Content: View>: View {
    let content: Content
    let offset: Int
    let count: Int
    let delete: (() -> Void)?
    let move: ((Int) -> Void)?
    @Environment(\._isEditing) private var editing

    var body: some View {
        _EditableRow(view: content, offset: offset, count: count, editing: editing,
                     onDelete: delete.map { delete in { _ in delete() } },
                     onMove: move.map { move in { _, destination in move(destination) } })
    }
}

/// `collection` without the element at `offset`, if it's a collection that can remove elements.
func _removing<C>(_ collection: C, at offset: Int) -> C? {
    guard var removable = collection as? any RangeReplaceableCollection else { return nil }
    func remove<T: RangeReplaceableCollection>(_ value: inout T) {
        guard offset >= 0, offset < value.count else { return }
        value.remove(at: value.index(value.startIndex, offsetBy: offset))
    }
    remove(&removable)
    return removable as? C
}

extension ForEach {
    /// A row for each element, with a binding to it, that can be deleted or moved as `editActions` allow while editing.
    public init<C: MutableCollection & RandomAccessCollection, R: View>(
        _ data: Binding<C>, editActions: EditActions<C>, @ViewBuilder content: @escaping (Binding<C.Element>) -> R
    ) where Data == IndexedIdentifierCollection<C, ID>, ID == C.Element.ID, Content == EditableCollectionContent<R, C>, C.Element: Identifiable,
            C.Index: Hashable {
        self.init(data, id: \.id, editActions: editActions, content: content)
    }

    /// A row for each element, identified by `id`, with a binding to it, that can be deleted or moved as
    /// `editActions` allow while editing.
    public init<C: MutableCollection & RandomAccessCollection, R: View>(
        _ data: Binding<C>, id: KeyPath<C.Element, ID>, editActions: EditActions<C>,
        @ViewBuilder content: @escaping (Binding<C.Element>) -> R
    ) where Data == IndexedIdentifierCollection<C, ID>, Content == EditableCollectionContent<R, C>, C.Index: Hashable {
        let collection = data.wrappedValue
        let canDelete = editActions.rawValue & 1 != 0 || (editActions.rawValue == 0 && collection is any RangeReplaceableCollection)
        let canMove = editActions.rawValue & 2 != 0 || editActions.rawValue == 0
        self.data = IndexedIdentifierCollection(base: collection, idOf: { $0[keyPath: id] })
        self.idOf = { $0.id }
        self.content = { element in
            let offset = collection.distance(from: collection.startIndex, to: element.index)
            let count = collection.count
            let delete: (() -> Void)? = canDelete ? {
                if let removed = _removing(data.wrappedValue, at: offset) { data.wrappedValue = removed }
            } : nil
            let move: ((Int) -> Void)? = canMove ? { destination in
                data.wrappedValue.move(fromOffsets: IndexSet(integer: offset), toOffset: destination)
            } : nil
            return EditableCollectionContent(content: content(data[_index: element.index]), offset: offset, count: count,
                                             delete: delete, move: move)
        }
    }
}
