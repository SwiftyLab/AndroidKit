// Nodes for modified views: the shared base, environment changes, your own `ViewModifier`s, and the UIKit view
// that visual effects draw through.
import UIKit

extension ModifiedContent: _PrimitiveView where Content: View, Modifier: ViewModifier {
    func _makeNode() -> ViewNode {
        if let primitive = modifier as? any _PrimitiveModifier { return primitive.makeNode() }
        if modifier is any GeometryEffect { return GeometryEffectNode() }
        return CustomModifierNode()
    }
}

/// Two modifiers in a row, applied to a view: the first, then the second.
extension ModifiedContent: _PrimitiveModifier where Content: ViewModifier, Modifier: ViewModifier {
    func makeNode() -> ViewNode { ComposedModifierNode() }
}

extension ViewModifier {
    /// `view` with this modifier applied.
    func _applied(to view: any View) -> any View { Self._apply(self, to: view) }

    private static func _apply<V: View>(_ modifier: Self, to view: V) -> any View {
        ModifiedContent(content: view, modifier: modifier)
    }
}

@MainActor final class ComposedModifierNode: TransparentNode {
    override func update(_ view: any View) {
        let outer = view as! any _AnyModifiedContent
        let pair = outer._anyModifier as! any _AnyModifiedContent
        let first = pair._anyContent as! any ViewModifier
        let second = pair._anyModifier as! any ViewModifier
        let content = outer._anyContent as! any View
        child = reconcile(child, with: second._applied(to: first._applied(to: content)))
    }
}

/// A modified view's node: unpacks the modifier, then shows the content.
@MainActor class ModifierNode<M>: SingleChildNode {
    var modifier: M!

    /// Whether a stack lays out the views inside, each modified, rather than this node as one.
    var isTransparent: Bool { false }

    override func update(_ view: any View) {
        let modified = view as! any _AnyModifiedContent
        modifier = (modified._anyModifier as! M)
        willUpdateContent()
        child = reconcile(child, with: modified._anyContent as! any View, environment: contentEnvironment())
        didUpdateContent()
    }

    /// The environment the content gets.
    func contentEnvironment() -> EnvironmentValues { environment }

    func willUpdateContent() {}
    func didUpdateContent() {}

    override func appendLayoutItems(to items: inout [ViewNode]) {
        if isTransparent, let child { child.appendLayoutItems(to: &items) } else { items.append(self) }
    }
}

/// Changes the environment of the views inside.
@MainActor final class EnvironmentModifierNode: ModifierNode<_EnvironmentModifier> {
    override var isTransparent: Bool { true }

    private var lastOutput: EnvironmentValues?

    override func contentEnvironment() -> EnvironmentValues {
        var environment = environment
        modifier.transform(&environment)
        // Each change makes new storage; give the content the last environment if nothing in it changed, so views
        // inside that are the same can skip their bodies.
        if let lastOutput, lastOutput.hasSameValues(as: environment) { return lastOutput }
        lastOutput = environment
        return environment
    }
}

/// Your own `ViewModifier`: keeps its state and shows its `body(content:)`.
@MainActor final class CustomModifierNode: TransparentNode {
    private var modifier: (any ViewModifier)?
    private var content: (any View)?
    private var generation = 0

    override func update(_ view: any View) {
        let modified = view as! any _AnyModifiedContent
        modifier = (modified._anyModifier as! any ViewModifier)
        content = (modified._anyContent as! any View)
        render()
    }

    override func rerender() { render() }

    private func render() {
        guard let modifier, let content else { return }
        needsUpdate = false
        DynamicProperties.install(modifier, in: self)
        generation += 1
        let current = generation
        let body = withObservationTracking {
            CustomModifierNode.body(modifier, content)
        } onChange: { [weak self] in
            Graph.onMain {
                guard let self, self.generation == current else { return }
                self.invalidate()
            }
        }
        child = reconcile(child, with: body)
    }

    private static func body(_ modifier: any ViewModifier, _ content: any View) -> any View { open(modifier, content) }

    private static func open<M: ViewModifier>(_ modifier: M, _ content: any View) -> any View {
        modifier.body(content: _ViewModifier_Content<M>(view: content))
    }
}

/// A plain view SwiftUI's content goes in. Touches go through it to the views behind unless it has gesture
/// recognizers or `catchesTouches` is set, as SwiftUI's views only take touches where they draw or handle them.
@MainActor class _SwiftUIContainerView: UIView {
    var catchesTouches = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = nil
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Inside its bounds, or inside content it draws outside them (an `offset` view, an overflowing one), as SwiftUI
    /// hit-tests views where they're drawn; clipped content only inside the bounds.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        if super.point(inside: point, with: event) { return true }
        guard !clipsToBounds else { return false }
        for view in subviews where !view.isHidden && view.alpha > 0.01 {
            if view.point(inside: view.convert(point, from: self), with: event) { return true }
        }
        return false
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let view = super.hitTest(point, with: event)
        if view === self, !catchesTouches, (gestureRecognizers ?? []).isEmpty { return nil }
        return view
    }
}

/// A modifier drawn through a UIKit view that wraps the content: opacity, clipping, shadows, gestures and the like.
@MainActor class EffectNode<M>: ModifierNode<M> {
    let wrapper = _SwiftUIContainerView()

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        attach(wrapper, to: container, rect: rect)
        child?.place(in: CGRect(origin: .zero, size: rect.size), proposal: proposal, container: wrapper)
        applyEffect(to: wrapper)
    }

    /// Applies the modifier to the wrapper, after it's laid out.
    func applyEffect(to view: _SwiftUIContainerView) {}

    override func removeViews() { wrapper.removeFromSuperview() }
}

/// A view that only shows the content node's views: `.id(_:)` replaces it when the id changes.
struct _IdentifiedModifier<ID: Hashable>: ViewModifier, _PrimitiveModifier {
    let id: ID
    typealias Body = Never
    func makeNode() -> ViewNode { IdentifiedNode() }
}

@MainActor final class IdentifiedNode: ViewNode {
    var child: ViewNode?
    private var id: AnyHashable?
    var currentID: AnyHashable? { id }
    /// Where the view was last placed, for scrolling to it.
    var lastFrame: (rect: CGRect, container: UIView?)? {
        guard let placed else { return nil }
        return (placed.0, placed.1)
    }
    private var placed: (CGRect, UIView?)?

    override var children: [ViewNode] { child.map { [$0] } ?? [] }

    override func update(_ view: any View) {
        let modified = view as! any _AnyModifiedContent
        let id = (modified._anyModifier as! any _IdentifiedModifierProtocol).anyID
        if self.id != id {
            child?.unmount()
            child = nil
        }
        self.id = id
        child = reconcile(child, with: modified._anyContent as! any View)
    }

    override func appendLayoutItems(to items: inout [ViewNode]) { items.append(self) }
    override func measure(_ proposal: ProposedViewSize) -> CGSize { child?.sizeThatFits(proposal) ?? .zero }
    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        placed = (rect, container)
        child?.place(in: rect, proposal: proposal, container: container)
    }
    override var layoutPriority: Double { child?.layoutPriority ?? 0 }
    override var spacerMinLength: CGFloat?? { child?.spacerMinLength ?? nil }
    override func explicitAlignment(_ key: AlignmentKey, size: CGSize) -> CGFloat? { child?.explicitAlignment(key, size: size) }
    override func firstBaseline(size: CGSize) -> CGFloat? { child?.firstBaseline(size: size) }
    override func layoutValue(_ key: ObjectIdentifier) -> Any? { child?.layoutValue(key) }
}

protocol _IdentifiedModifierProtocol {
    var anyID: AnyHashable { get }
}

extension _IdentifiedModifier: _IdentifiedModifierProtocol {
    var anyID: AnyHashable { AnyHashable(id) }
}

extension View {
    /// Gives the view an identity: when `id` changes, it's a new view, with new state.
    public func id<ID: Hashable>(_ id: ID) -> some View { modifier(_IdentifiedModifier(id: id)) }
}
