// Nodes for the views that only group others: tuples, groups, ForEach, optionals, conditionals, AnyView and
// EmptyView. In a stack they lay out as the views inside them; alone they stack those views vertically.
import UIKit

/// A node for several views at once.
@MainActor class ListNode: ViewNode {
    var items: [ViewNode] = []

    override var children: [ViewNode] { items }

    override func appendLayoutItems(to list: inout [ViewNode]) {
        for item in items { item.appendLayoutItems(to: &list) }
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize {
        let items = layoutItems
        if items.count == 1 { return items[0].sizeThatFits(proposal) }
        return StackAlgorithm(axis: .vertical, spacing: nil, alignment: HorizontalAlignment.center.key).size(proposal, items)
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        let items = layoutItems
        if items.count == 1 { return items[0].place(in: rect, proposal: proposal, container: container) }
        StackAlgorithm(axis: .vertical, spacing: nil, alignment: HorizontalAlignment.center.key).place(in: rect, items, container: container, proposal: proposal)
    }

    override func firstBaseline(size: CGSize) -> CGFloat? {
        let items = layoutItems
        return items.count == 1 ? items[0].firstBaseline(size: size) : nil
    }
}

extension EmptyView: _PrimitiveView {
    func _makeNode() -> ViewNode { ListNode() }
}

extension TupleView: _PrimitiveView {
    func _makeNode() -> ViewNode { TupleNode() }
}

@MainActor final class TupleNode: ListNode {
    override func update(_ view: any View) {
        let views = (view as! any _TupleViewProtocol).childViews
        var next: [ViewNode] = []
        for (i, child) in views.enumerated() {
            next.append(reconcile(i < items.count ? items[i] : nil, with: child))
        }
        for stale in items.dropFirst(views.count) { stale.unmount() }
        items = next
    }
}

protocol _TupleViewProtocol {
    var childViews: [any View] { get }
}

extension TupleView: _TupleViewProtocol {
    var childViews: [any View] { children }
}

extension ForEach: _PrimitiveView where Content: View {
    func _makeNode() -> ViewNode { ForEachNode() }
}

protocol _ForEachProtocol {
    @MainActor func anyElements() -> [(id: AnyHashable, view: any View)]
}

extension ForEach: _ForEachProtocol where Content: View {
    func anyElements() -> [(id: AnyHashable, view: any View)] { elements() }
}

/// Keeps each element's node by its id, so state follows the element when the data changes.
///
/// Elements that share an id (which iOS warns about) are matched to the old nodes with that id in order, and the
/// nodes left over are removed.
@MainActor final class ForEachNode: ListNode {
    private(set) var ids: [AnyHashable] = []

    override func update(_ view: any View) {
        let elements = (view as! any _ForEachProtocol).anyElements()
        var old: [AnyHashable: [ViewNode]] = [:]
        for (id, node) in zip(ids, items) { old[id, default: []].append(node) }
        var next: [ViewNode] = []
        var nextIDs: [AnyHashable] = []
        for element in elements {
            var existing: ViewNode?
            if var nodes = old[element.id], !nodes.isEmpty {
                existing = nodes.removeFirst()
                old[element.id] = nodes
            }
            next.append(reconcile(existing, with: element.view))
            nextIDs.append(element.id)
        }
        for stale in old.values.joined() { stale.unmount() }
        items = next
        ids = nextIDs
    }
}

extension Group: _PrimitiveView where Content: View {
    func _makeNode() -> ViewNode { ContentNode() }
}

protocol _ContentProviding {
    var anyContent: any View { get }
}

extension Group: _ContentProviding where Content: View {
    var anyContent: any View { content }
}

/// Shows the one view another view wraps, laying out as it.
@MainActor final class ContentNode: TransparentNode {
    override func update(_ view: any View) {
        child = reconcile(child, with: (view as! any _ContentProviding).anyContent)
    }
}

extension AnyView: _PrimitiveView {
    func _makeNode() -> ViewNode { ContentNode() }
}

extension AnyView: _ContentProviding {
    var anyContent: any View { view }
}

extension _ViewModifier_Content: _PrimitiveView {
    func _makeNode() -> ViewNode { ContentNode() }
}

extension _ViewModifier_Content: _ContentProviding {
    var anyContent: any View { view }
}

extension Optional: _PrimitiveView where Wrapped: View {
    func _makeNode() -> ViewNode { OptionalNode() }
}

protocol _OptionalViewProtocol {
    var wrappedView: (any View)? { get }
}

extension Optional: _OptionalViewProtocol where Wrapped: View {
    var wrappedView: (any View)? { self.map { $0 } }
}

@MainActor final class OptionalNode: TransparentNode {
    override func update(_ view: any View) {
        if let wrapped = (view as! any _OptionalViewProtocol).wrappedView {
            child = reconcile(child, with: wrapped)
        } else {
            child?.unmount()
            child = nil
        }
    }
}

extension _ConditionalContent: _PrimitiveView where TrueContent: View, FalseContent: View {
    func _makeNode() -> ViewNode { ConditionalNode() }
}

protocol _ConditionalProtocol {
    var branch: (isFirst: Bool, view: any View) { get }
}

extension _ConditionalContent: _ConditionalProtocol where TrueContent: View, FalseContent: View {
    var branch: (isFirst: Bool, view: any View) {
        switch storage {
        case .trueContent(let view): (true, view)
        case .falseContent(let view): (false, view)
        }
    }
}

/// The two branches of an `if` are different views, even of the same type.
@MainActor final class ConditionalNode: TransparentNode {
    private var isFirst: Bool?

    override func update(_ view: any View) {
        let branch = (view as! any _ConditionalProtocol).branch
        if isFirst != branch.isFirst {
            child?.unmount()
            child = nil
        }
        isFirst = branch.isFirst
        child = reconcile(child, with: branch.view)
    }
}
