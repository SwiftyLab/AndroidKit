// The view graph: one node per view that's shown. Nodes keep views' state, diff each new description of a view
// against the last, and turn the result into UIKit views laid out by SwiftUI's rules.
import Combine
import UIKit

/// A view that makes its own kind of node instead of having a body.
@MainActor protocol _PrimitiveView {
    func _makeNode() -> ViewNode
}

/// A modifier that makes its own kind of node instead of having a body.
@MainActor protocol _PrimitiveModifier {
    func makeNode() -> ViewNode
}

enum Graph {
    /// Runs `body` on the main actor: now if this is the main thread, otherwise soon.
    static func onMain(_ body: @escaping @MainActor () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated { body() }
        } else {
            // A change made in `withAnimation` off the main thread animates too.
            let animation = _AnimationContext.box
            DispatchQueue.main.async { MainActor.assumeIsolated { _AnimationContext.restoring(animation) { body() } } }
        }
    }
}

/// A shown view. Subclasses implement each kind of view; `CompositeNode` is a view with a body.
@MainActor class ViewNode {
    weak var parent: ViewNode?
    weak var host: ViewHost?
    /// The environment the parent gave this node.
    var environment = EnvironmentValues()
    /// The type of view this node shows: a view of another type gets a new node.
    var viewType: ObjectIdentifier?
    /// Dynamic property storage, by property path.
    var storage: [String: AnyObject] = [:]
    var subscriptions: [String: (id: ObjectIdentifier, cancellable: AnyCancellable)] = [:]
    /// Set when the node's own state changed and it must update.
    var needsUpdate = false
    private var sizeCache: [ProposedViewSize: CGSize] = [:]
    private(set) var isMounted = true

    init() {}

    // MARK: Updating

    /// Shows `view`, a view of this node's type: subclasses diff it against what they show and update.
    func update(_ view: any View) {}

    /// Updates the node again with the view it shows, after its state changed.
    func rerender() {}

    /// Marks the node for an update in the next pass.
    func invalidate() {
        guard isMounted, !needsUpdate else { host?.setNeedsUpdate(); return }
        needsUpdate = true
        host?.setNeedsUpdate(self)
    }

    var depth: Int {
        var d = 0, p = parent
        while let node = p { d += 1; p = node.parent }
        return d
    }

    /// A node for `view`, or `existing` updated, if it shows a view of the same type.
    func reconcile(_ existing: ViewNode?, with view: any View, environment: EnvironmentValues? = nil) -> ViewNode {
        let env = environment ?? self.environment
        let type = ObjectIdentifier(Swift.type(of: view))
        if let existing, existing.viewType == type {
            existing.environment = env
            existing.update(view)
            return existing
        }
        existing?.unmount()
        let node = ViewNode.make(for: view)
        node.viewType = type
        node.parent = self
        node.host = host
        node.environment = env
        node.update(view)
        return node
    }

    static func make(for view: any View) -> ViewNode {
        if let primitive = view as? any _PrimitiveView { return primitive._makeNode() }
        if let representable = view as? any UIViewRepresentable { return representable._makeRepresentableNode() }
        if let representable = view as? any UIViewControllerRepresentable { return representable._makeRepresentableNode() }
        return CompositeNode()
    }

    // MARK: Lifetime

    /// The nodes directly inside this one.
    var children: [ViewNode] { [] }

    /// Removes the node's views and tells its modifiers it's gone.
    func unmount() {
        guard isMounted else { return }
        isMounted = false
        for child in children { child.unmount() }
        subscriptions.removeAll()
        removeViews()
        didUnmount()
    }

    /// Removes the UIKit views this node added.
    func removeViews() {}

    /// Called once the node is gone.
    func didUnmount() {}

    // MARK: Layout

    /// The nodes a stack lays out for this one: the views inside a group, `ForEach` or tuple, otherwise itself.
    func appendLayoutItems(to items: inout [ViewNode]) { items.append(self) }

    var layoutItems: [ViewNode] {
        var items: [ViewNode] = []
        appendLayoutItems(to: &items)
        return items
    }

    /// The node's size for `proposal`, remembered until the next update.
    func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        if let size = sizeCache[proposal] { return size }
        let size = measure(proposal)
        sizeCache[proposal] = size
        return size
    }

    /// The node's size for `proposal`; subclasses implement it.
    func measure(_ proposal: ProposedViewSize) -> CGSize { .zero }

    /// Places the node's views in `rect`, in `container`'s coordinates; `proposal` is what it was sized with.
    final func place(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        lastRect = rect
        lastContainer = container
        placeContent(in: rect, proposal: proposal, container: container)
    }

    /// Where the node was last placed, in its container's coordinates.
    private(set) var lastRect: CGRect?
    private(set) weak var lastContainer: UIView?

    /// The node's last frame in `view`'s coordinates (they must share a window).
    func lastFrame(in view: UIView) -> CGRect? {
        guard let rect = lastRect, let container = lastContainer, container.window != nil else { return nil }
        return container.convert(rect, to: view)
    }

    /// The node's frame in its window, from its last placement.
    var windowFrame: CGRect? {
        guard let rect = lastRect, let container = lastContainer, let window = container.window else { return nil }
        return container.convert(rect, to: window)
    }

    /// Places the node's views; subclasses implement it.
    func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {}

    /// Forgets measured sizes, here and inside.
    func clearLayoutCache() {
        sizeCache.removeAll(keepingCapacity: true)
        for child in children { child.clearLayoutCache() }
    }

    /// The node's priority in a stack: higher ones get space first.
    var layoutPriority: Double { 0 }

    /// For a spacer, the length it takes at least along a stack.
    var spacerMinLength: CGFloat?? { nil }

    /// An alignment guide's value for this node at `size`, if a modifier sets one.
    func explicitAlignment(_ key: AlignmentKey, size: CGSize) -> CGFloat? { nil }

    /// The baseline of the first line of text inside, from the top, if there's text.
    func firstBaseline(size: CGSize) -> CGFloat? { nil }

    /// The baseline of the last line of text inside, from the top.
    func lastBaseline(size: CGSize) -> CGFloat? { firstBaseline(size: size) }

    /// A value set with `layoutValue(key:value:)` on this view.
    func layoutValue(_ key: ObjectIdentifier) -> Any? { nil }

    // MARK: UIKit views

    /// The view controller showing this node's view graph.
    var viewController: UIViewController? { host?.viewController }

    /// Adds `view` to `container` (in tree order) and gives it `rect`.
    func attach(_ view: UIView, to container: UIView, rect: CGRect) {
        host?.attach(view, to: container)
        view._swiftUISetFrame(rect)
    }
}

/// A node with one child that it lays out as itself, such as a modifier that changes only the environment.
@MainActor class SingleChildNode: ViewNode {
    var child: ViewNode?

    override var children: [ViewNode] { child.map { [$0] } ?? [] }

    override func measure(_ proposal: ProposedViewSize) -> CGSize { child?.sizeThatFits(proposal) ?? .zero }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        child?.place(in: rect, proposal: proposal, container: container)
    }

    override var layoutPriority: Double { child?.layoutPriority ?? 0 }
    override var spacerMinLength: CGFloat?? { child?.spacerMinLength ?? nil }
    override func explicitAlignment(_ key: AlignmentKey, size: CGSize) -> CGFloat? { child?.explicitAlignment(key, size: size) }
    override func firstBaseline(size: CGSize) -> CGFloat? { child?.firstBaseline(size: size) }
    override func lastBaseline(size: CGSize) -> CGFloat? { child?.lastBaseline(size: size) }
    override func layoutValue(_ key: ObjectIdentifier) -> Any? { child?.layoutValue(key) }
}

/// A node that lays out as the views inside it when it's in a stack: a composite view, a group, an environment
/// change.
@MainActor class TransparentNode: SingleChildNode {
    override func appendLayoutItems(to items: inout [ViewNode]) {
        guard let child else { return }
        child.appendLayoutItems(to: &items)
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize {
        guard let child else { return .zero }
        return child.sizeThatFits(proposal)
    }
}

/// A view with a body: keeps the view's dynamic properties, tracks what the body reads, and updates the body's node
/// when the view or its state changes.
@MainActor final class CompositeNode: TransparentNode {
    var view: (any View)?
    private var generation = 0

    override func update(_ view: any View) {
        let old = self.view
        self.view = view
        if let old, child != nil, !needsUpdate, ViewEquality.equal(old, view), lastEnvironment?.isIdentical(to: environment) == true {
            return
        }
        render()
    }

    private var lastEnvironment: EnvironmentValues?

    override func rerender() { render() }

    private func render() {
        guard let view else { return }
        needsUpdate = false
        lastEnvironment = environment
        DynamicProperties.install(view, in: self)
        generation += 1
        let current = generation
        let body = withObservationTracking {
            ViewBody.of(view)
        } onChange: { [weak self] in
            Graph.onMain {
                guard let self, self.generation == current else { return }
                self.invalidate()
            }
        }
        child = reconcile(child, with: body)
    }
}

enum ViewBody {
    @MainActor static func of(_ view: any View) -> any View { body(view) }

    @MainActor private static func body<V: View>(_ view: V) -> any View { view.body }
}

/// Whether two descriptions of a view are the same, when that's cheap to tell: equatable views, and views of plain
/// values.
enum ViewEquality {
    static func equal(_ a: any View, _ b: any View) -> Bool {
        if let a = a as? any Equatable { return equatable(a, b) }
        return plain(a, b)
    }

    private static func equatable<T: Equatable>(_ a: T, _ b: Any) -> Bool {
        guard let b = b as? T else { return false }
        return a == b
    }

    private static func plain<T: View>(_ a: T, _ b: any View) -> Bool {
        guard _isPOD(T.self), let b = b as? T else { return false }
        return withUnsafeBytes(of: a) { ra in withUnsafeBytes(of: b) { rb in ra.elementsEqual(rb) } }
    }
}

extension UIView {
    /// Sets the view's size and position without disturbing a transform.
    func _swiftUISetFrame(_ rect: CGRect) {
        let bounds = CGRect(origin: self.bounds.origin, size: rect.size)
        if self.bounds != bounds { self.bounds = bounds }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        if self.center != center { self.center = center }
    }
}
