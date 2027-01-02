// The Layout protocol, and the node that lays its subviews out. AndroidKit's stacks are layouts too.
import UIKit

/// A value that can be animated. AndroidKit doesn't animate, so this only lets shapes and modifiers that declare
/// `animatableData` compile.
public protocol Animatable {
    associatedtype AnimatableData: VectorArithmetic
    var animatableData: AnimatableData { get set }
}

extension Animatable where AnimatableData == EmptyAnimatableData {
    public var animatableData: EmptyAnimatableData {
        get { EmptyAnimatableData() }
        set {}
    }
}

/// A value that can be interpolated.
public protocol VectorArithmetic: AdditiveArithmetic {
    mutating func scale(by rhs: Double)
    var magnitudeSquared: Double { get }
}

extension Double: VectorArithmetic {
    public mutating func scale(by rhs: Double) { self *= rhs }
    public var magnitudeSquared: Double { self * self }
}

extension Float: VectorArithmetic {
    public mutating func scale(by rhs: Double) { self *= Float(rhs) }
    public var magnitudeSquared: Double { Double(self * self) }
}

extension CGFloat: VectorArithmetic {
    public mutating func scale(by rhs: Double) { self *= CGFloat(rhs) }
    public var magnitudeSquared: Double { Double(self * self) }
}

/// No animatable data.
public struct EmptyAnimatableData: VectorArithmetic {
    public init() {}
    public static var zero: EmptyAnimatableData { .init() }
    public static func + (lhs: Self, rhs: Self) -> Self { .init() }
    public static func - (lhs: Self, rhs: Self) -> Self { .init() }
    public mutating func scale(by rhs: Double) {}
    public var magnitudeSquared: Double { 0 }
}

/// Two animatable values together.
public struct AnimatablePair<First: VectorArithmetic, Second: VectorArithmetic>: VectorArithmetic {
    public var first: First
    public var second: Second
    public init(_ first: First, _ second: Second) {
        self.first = first
        self.second = second
    }
    public static var zero: Self { Self(.zero, .zero) }
    public static func + (lhs: Self, rhs: Self) -> Self { Self(lhs.first + rhs.first, lhs.second + rhs.second) }
    public static func - (lhs: Self, rhs: Self) -> Self { Self(lhs.first - rhs.first, lhs.second - rhs.second) }
    public mutating func scale(by rhs: Double) {
        first.scale(by: rhs)
        second.scale(by: rhs)
    }
    public var magnitudeSquared: Double { first.magnitudeSquared + second.magnitudeSquared }
}

/// Properties of a layout that its container needs.
public struct LayoutProperties: Sendable {
    /// The axis the layout stacks along, if it stacks.
    public var stackOrientation: Axis?
    public init() {}
}

/// Preferred spacing around a view. AndroidKit uses the same spacing between any two views.
public struct ViewSpacing: Sendable {
    public static let zero = ViewSpacing(0)
    var value: CGFloat
    public init() { value = 8 }
    init(_ value: CGFloat) { self.value = value }
    public mutating func formUnion(_ other: ViewSpacing, edges: Edge.Set = .all) { value = max(value, other.value) }
    public func union(_ other: ViewSpacing, edges: Edge.Set = .all) -> ViewSpacing { ViewSpacing(max(value, other.value)) }
    public func distance(to next: ViewSpacing, along axis: Axis) -> CGFloat { max(value, next.value) }
}

/// A value a view gives its layout container, read with `subview[Key.self]`.
public protocol LayoutValueKey {
    associatedtype Value
    static var defaultValue: Self.Value { get }
}

/// Lays out a container's subviews: measures them with proposals and places them.
public protocol Layout: Animatable {
    associatedtype Cache = Void
    typealias Subviews = LayoutSubviews

    static var layoutProperties: LayoutProperties { get }

    func makeCache(subviews: Self.Subviews) -> Self.Cache
    func updateCache(_ cache: inout Self.Cache, subviews: Self.Subviews)
    func spacing(subviews: Self.Subviews, cache: inout Self.Cache) -> ViewSpacing
    /// The container's size for `proposal`.
    func sizeThatFits(proposal: ProposedViewSize, subviews: Self.Subviews, cache: inout Self.Cache) -> CGSize
    /// Places each subview in `bounds`, calling its `place(at:anchor:proposal:)`.
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Self.Subviews, cache: inout Self.Cache)
    func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                           subviews: Self.Subviews, cache: inout Self.Cache) -> CGFloat?
    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                           subviews: Self.Subviews, cache: inout Self.Cache) -> CGFloat?
}

extension Layout {
    public static var layoutProperties: LayoutProperties { LayoutProperties() }
    public func updateCache(_ cache: inout Self.Cache, subviews: Self.Subviews) { cache = makeCache(subviews: subviews) }
    public func spacing(subviews: Self.Subviews, cache: inout Self.Cache) -> ViewSpacing { ViewSpacing() }
    public func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                                  subviews: Self.Subviews, cache: inout Self.Cache) -> CGFloat? { nil }
    public func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                                  subviews: Self.Subviews, cache: inout Self.Cache) -> CGFloat? { nil }
    public var animatableData: EmptyAnimatableData {
        get { EmptyAnimatableData() }
        set {}
    }
}

extension Layout where Cache == () {
    public func makeCache(subviews: Self.Subviews) -> Self.Cache { () }
}

extension Layout {
    /// The views `content` builds, laid out by this layout.
    public func callAsFunction<V: View>(@ViewBuilder _ content: () -> V) -> some View {
        _LayoutView(layout: self, content: content())
    }
}

/// A layout of any type.
public struct AnyLayout: Layout {
    let base: any Layout
    public init<L: Layout>(_ layout: L) { base = layout }
    public typealias Cache = Void
    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        LayoutBox.size(base, proposal: proposal, subviews: subviews)
    }
    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        LayoutBox.place(base, in: bounds, proposal: proposal, subviews: subviews)
    }
}

enum LayoutBox {
    static func size<L: Layout>(_ layout: L, proposal: ProposedViewSize, subviews: LayoutSubviews) -> CGSize {
        var cache = layout.makeCache(subviews: subviews)
        return layout.sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache)
    }

    static func place<L: Layout>(_ layout: L, in bounds: CGRect, proposal: ProposedViewSize, subviews: LayoutSubviews) {
        var cache = layout.makeCache(subviews: subviews)
        layout.placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
    }
}

/// A subview as its layout sees it: something to measure and place.
public struct LayoutSubview: Equatable {
    let node: ViewNode
    let context: LayoutPlacement?

    // Layouts run on the main thread, inside a layout pass; the methods aren't isolated so layouts needn't be.

    /// The subview's size for `proposal`.
    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        MainActor.assumeIsolated { node.sizeThatFits(proposal) }
    }

    /// The subview's size and alignment guides for `proposal`.
    public func dimensions(in proposal: ProposedViewSize) -> ViewDimensions {
        MainActor.assumeIsolated {
            let size = node.sizeThatFits(proposal)
            let node = node
            return ViewDimensions(size: size) { key in MainActor.assumeIsolated { node.alignmentValue(key, size: size) } }
        }
    }

    /// The subview's layout priority.
    public var priority: Double { MainActor.assumeIsolated { node.layoutPriority } }

    /// The subview's preferred spacing.
    public var spacing: ViewSpacing { ViewSpacing() }

    /// A value the subview set with `layoutValue(key:value:)`.
    public subscript<K: LayoutValueKey>(key: K.Type) -> K.Value {
        MainActor.assumeIsolated { node.layoutValue(ObjectIdentifier(key)) as? K.Value ?? K.defaultValue }
    }

    /// Places the subview with its `anchor` at `position`, sized for `proposal`.
    public func place(at position: CGPoint, anchor: UnitPoint = .topLeading, proposal: ProposedViewSize) {
        MainActor.assumeIsolated {
            guard let context else { return }
            let size = node.sizeThatFits(proposal)
            let origin = CGPoint(x: position.x - anchor.x * size.width, y: position.y - anchor.y * size.height)
            node.place(in: CGRect(origin: origin, size: size), proposal: proposal, container: context.container)
        }
    }

    public static func == (lhs: LayoutSubview, rhs: LayoutSubview) -> Bool { lhs.node === rhs.node }
}

/// Where subviews are placed during a layout pass.
struct LayoutPlacement {
    let container: UIView
}

/// A container's subviews.
public struct LayoutSubviews: RandomAccessCollection, Equatable {
    let items: [LayoutSubview]
    public var startIndex: Int { items.startIndex }
    public var endIndex: Int { items.endIndex }
    public subscript(index: Int) -> LayoutSubview { items[index] }
    public subscript<S: Sequence<Int>>(indices: S) -> LayoutSubviews { LayoutSubviews(items: indices.map { items[$0] }) }
    public typealias SubSequence = LayoutSubviews
    public subscript(bounds: Range<Int>) -> LayoutSubviews { LayoutSubviews(items: Array(items[bounds])) }
}

/// The views of `content`, laid out by `layout`.
struct _LayoutView<L: Layout, Content: View>: View, _PrimitiveView {
    let layout: L
    let content: Content
    typealias Body = Never
    func _makeNode() -> ViewNode { LayoutNode<L>() }
}

/// A container whose subviews `layout` places.
@MainActor class LayoutNode<L: Layout>: SingleChildNode {
    var layout: L?
    var cache: L.Cache?

    override func update(_ view: any View) {
        let (layout, content) = LayoutNode.parts(view)
        self.layout = layout
        cache = nil
        child = reconcile(child, with: content)
    }

    /// The layout and content of a view this node shows.
    class func parts(_ view: any View) -> (L, any View) {
        let view = view as! any _LayoutViewProtocol
        return (view.anyLayout as! L, view.anyContent)
    }

    func subviews(_ placement: LayoutPlacement?) -> LayoutSubviews {
        LayoutSubviews(items: (child?.layoutItems ?? []).map { LayoutSubview(node: $0, context: placement) })
    }

    private func withCache<R>(_ subviews: LayoutSubviews, _ body: (inout L.Cache) -> R) -> R {
        guard let layout else { fatalError("layout node without a layout") }
        var cache = self.cache ?? layout.makeCache(subviews: subviews)
        if self.cache != nil { layout.updateCache(&cache, subviews: subviews) }
        let result = body(&cache)
        self.cache = cache
        return result
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize {
        guard let layout else { return .zero }
        let subviews = subviews(nil)
        return withCache(subviews) { layout.sizeThatFits(proposal: proposal, subviews: subviews, cache: &$0) }
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        guard let layout else { return }
        let subviews = subviews(LayoutPlacement(container: container))
        withCache(subviews) { layout.placeSubviews(in: rect, proposal: proposal.placing(rect.size), subviews: subviews, cache: &$0) }
    }

    override var layoutPriority: Double { 0 }
    override var spacerMinLength: CGFloat?? { nil }

    override func explicitAlignment(_ key: AlignmentKey, size: CGSize) -> CGFloat? {
        guard let layout else { return nil }
        let subviews = subviews(nil)
        let bounds = CGRect(origin: .zero, size: size)
        let proposal = ProposedViewSize(size)
        return withCache(subviews) { cache in
            key.axis == .horizontal
                ? layout.explicitAlignment(of: HorizontalAlignment(key), in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
                : layout.explicitAlignment(of: VerticalAlignment(key), in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
        }
    }

    override func firstBaseline(size: CGSize) -> CGFloat? { nil }
}

extension HorizontalAlignment {
    init(_ key: AlignmentKey) { self.key = key }
}

extension VerticalAlignment {
    init(_ key: AlignmentKey) { self.key = key }
}

protocol _LayoutViewProtocol {
    var anyLayout: Any { get }
    var anyContent: any View { get }
}

extension _LayoutView: _LayoutViewProtocol {
    var anyLayout: Any { layout }
    var anyContent: any View { content }
}
