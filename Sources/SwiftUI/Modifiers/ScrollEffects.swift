// Effects that follow the view's geometry and scrolling (visualEffect, scrollTransition, the scroll visibility
// callbacks), iOS 26's glass and scroll edge effects, scene padding, and the shapes' static members.
import UIKit

// MARK: Visual effects

/// Changes to how a view is drawn that don't change its layout, worked out from its geometry by `visualEffect` or
/// from its scroll phase by `scrollTransition`. AndroidKit applies offset, scale, rotation, opacity, the color filters
/// and blur; `blendMode` does nothing.
public protocol VisualEffect: Sendable {}

/// The visual effect that changes nothing, the start of a chain of effects.
public struct EmptyVisualEffect: VisualEffect {
    public init() {}
}

/// A chain of visual effects.
public struct _VisualEffectChain: VisualEffect {
    enum Step: Sendable {
        case offset(CGSize)
        case scale(CGSize, UnitPoint)
        case rotation(Angle, UnitPoint)
        case opacity(Double)
        case filter(_FilterKind)
    }

    var steps: [Step]
}

extension VisualEffect {
    var _steps: [_VisualEffectChain.Step] { (self as? _VisualEffectChain)?.steps ?? [] }

    private func adding(_ step: _VisualEffectChain.Step) -> _VisualEffectChain { _VisualEffectChain(steps: _steps + [step]) }

    public func offset(_ offset: CGSize) -> some VisualEffect { adding(.offset(offset)) }
    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some VisualEffect { adding(.offset(CGSize(width: x, height: y))) }
    public func scaleEffect(_ scale: CGSize, anchor: UnitPoint = .center) -> some VisualEffect { adding(.scale(scale, anchor)) }
    public func scaleEffect(_ s: CGFloat, anchor: UnitPoint = .center) -> some VisualEffect { adding(.scale(CGSize(width: s, height: s), anchor)) }
    public func scaleEffect(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> some VisualEffect {
        adding(.scale(CGSize(width: x, height: y), anchor))
    }
    public func rotationEffect(_ angle: Angle, anchor: UnitPoint = .center) -> some VisualEffect { adding(.rotation(angle, anchor)) }
    public func opacity(_ opacity: Double) -> some VisualEffect { adding(.opacity(opacity)) }
    /// Blurs the view, as `View.blur(radius:opaque:)` does.
    public func blur(radius: CGFloat, opaque: Bool = false) -> some VisualEffect { adding(.filter(.blur(radius: radius, opaque: opaque))) }
    public func brightness(_ amount: Double) -> some VisualEffect { adding(.filter(.brightness(amount))) }
    public func contrast(_ amount: Double) -> some VisualEffect { adding(.filter(.contrast(amount))) }
    public func saturation(_ amount: Double) -> some VisualEffect { adding(.filter(.saturation(amount))) }
    public func grayscale(_ amount: Double) -> some VisualEffect { adding(.filter(.grayscale(amount))) }
    public func hueRotation(_ angle: Angle) -> some VisualEffect { adding(.filter(.hueRotation(angle))) }
    public func colorMultiply(_ color: Color) -> some VisualEffect { adding(.filter(.colorMultiply(color))) }
}

/// A node whose effect depends on where the view is, recomputed after each layout and as the scroll view it's in
/// scrolls.
@MainActor class ScrollTrackingNode<M>: EffectNode<M> {
    private weak var observed: _ScrollHostView?

    /// The scroll view this node is in.
    var enclosingScrollView: _ScrollHostView? {
        var node = parent
        while let current = node {
            if let scroll = current as? ScrollViewNode { return scroll.scrollView }
            node = current.parent
        }
        return nil
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        defer { super.placeContent(in: rect, proposal: proposal, container: container) }
        let scrollView = enclosingScrollView
        if observed !== scrollView {
            observed?.scrollObservers[ObjectIdentifier(self)] = nil
            observed = scrollView
            scrollView?.scrollObservers[ObjectIdentifier(self)] = { [weak self] in
                guard let self, self.isMounted else { return }
                self.geometryChanged()
            }
        }
    }

    /// The view's frame in the outermost view it's in, for views outside a window.
    var rootFrame: CGRect? {
        guard let rect = lastRect, let container = lastContainer else { return nil }
        var root: UIView = container
        while let parent = root.superview { root = parent }
        return container.convert(rect, to: root)
    }

    /// Called after layout (from `applyEffect`) and whenever the scroll view scrolls.
    func geometryChanged() {}

    override func applyEffect(to view: _SwiftUIContainerView) { geometryChanged() }

    override func didUnmount() { observed?.scrollObservers[ObjectIdentifier(self)] = nil }

    /// How much of the view the scroll view shows along `axis` (0 to 1), and whether it's past the leading edge.
    func visibility(along axis: Axis?) -> (fraction: Double, leading: Bool)? {
        guard let scrollView = observed, let window = scrollView.window, let frame = windowFrame else { return nil }
        let visible = scrollView.convert(scrollView.bounds, to: window)
        let horizontal = axis.map { $0 == .horizontal } ?? (scrollView.contentSize.width > scrollView.bounds.width + 0.5)
        let (minV, maxV, minF, maxF) = horizontal
            ? (visible.minX, visible.maxX, frame.minX, frame.maxX)
            : (visible.minY, visible.maxY, frame.minY, frame.maxY)
        let length = maxF - minF
        guard length > 0 else { return (minF >= minV && minF <= maxV ? 1 : 0, minF < minV) }
        let overlap = max(0, min(maxV, maxF) - max(minV, minF))
        return (Double(overlap / length), (minF + maxF) / 2 < (minV + maxV) / 2)
    }

    /// Applies `steps` to `view`, about its center. The filters apply in order, to the view's drawing before its
    /// transform.
    func apply(_ steps: [_VisualEffectChain.Step], to view: UIView) {
        var transform = CGAffineTransform.identity
        var alpha: CGFloat = 1
        var filters: [_CALayerFilter] = []
        let bounds = view.bounds
        func about(_ anchor: UnitPoint, _ t: CGAffineTransform) -> CGAffineTransform {
            let dx = (anchor.x - 0.5) * bounds.width, dy = (anchor.y - 0.5) * bounds.height
            return CGAffineTransform(translationX: -dx, y: -dy).concatenating(t).concatenating(CGAffineTransform(translationX: dx, y: dy))
        }
        for step in steps {
            switch step {
            case .offset(let offset): transform = transform.concatenating(CGAffineTransform(translationX: offset.width, y: offset.height))
            case let .scale(scale, anchor): transform = transform.concatenating(about(anchor, CGAffineTransform(scaleX: scale.width, y: scale.height)))
            case let .rotation(angle, anchor): transform = transform.concatenating(about(anchor, CGAffineTransform(rotationAngle: CGFloat(angle.radians))))
            case .opacity(let opacity): alpha *= CGFloat(max(0, min(1, opacity)))
            case .filter(let filter): filters.append(filter.layerFilter(in: environment))
            }
        }
        if view.layer._filters != filters { view.layer._filters = filters }
        if view.transform != transform { view.transform = transform }
        if view.alpha != alpha { view.alpha = alpha }
    }
}

struct _VisualEffectModifier: ViewModifier, _PrimitiveModifier {
    let effect: @MainActor (GeometryProxy) -> [_VisualEffectChain.Step]
    typealias Body = Never
    func makeNode() -> ViewNode { VisualEffectNode() }
}

@MainActor final class VisualEffectNode: ScrollTrackingNode<_VisualEffectModifier> {
    override func geometryChanged() {
        // Outside a window (an `ImageRenderer`'s content), the frame in the outermost view.
        guard let size = lastRect?.size, let frame = windowFrame ?? rootFrame else { return }
        apply(modifier.effect(geometryProxy(size: size, global: frame)), to: wrapper)
    }
}

extension View {
    /// Draws the view with effects worked out from its geometry, such as its frame in the scroll view, without
    /// changing its layout. AndroidKit works them out after each layout and as the scroll view it's in scrolls.
    public func visualEffect(_ effect: @escaping @Sendable (EmptyVisualEffect, GeometryProxy) -> some VisualEffect) -> some View {
        modifier(_VisualEffectModifier { proxy in effect(EmptyVisualEffect(), proxy)._steps })
    }
}

// MARK: Scroll transitions

/// Where a view is relative to the visible part of the scroll view it's in.
public enum ScrollTransitionPhase: Hashable, Sendable {
    /// Past the top or leading edge.
    case topLeading
    /// Visible, as far as the threshold asks.
    case identity
    /// Past the bottom or trailing edge.
    case bottomTrailing

    /// -1 past the leading edge, 0 visible, 1 past the trailing edge. Interactive transitions blend the effects
    /// of two phases as the view moves.
    public var value: Double {
        switch self {
        case .topLeading: -1
        case .identity: 0
        case .bottomTrailing: 1
        }
    }

    public var isIdentity: Bool { self == .identity }
}

/// When a scroll transition is at its identity phase, and whether it follows the scrolling or animates.
public struct ScrollTransitionConfiguration: Sendable {
    var threshold: Threshold = .visible
    var interactive = true
    /// How an interactive transition's progress follows the scrolling.
    var timingCurve: UnitCurve = .linear

    public static var interactive: ScrollTransitionConfiguration { ScrollTransitionConfiguration() }
    public static var animated: ScrollTransitionConfiguration { ScrollTransitionConfiguration(interactive: false) }
    public static func animated(_ animation: Animation = .default) -> ScrollTransitionConfiguration { .animated }
    public static var identity: ScrollTransitionConfiguration { ScrollTransitionConfiguration(threshold: .hidden) }

    public func threshold(_ threshold: Threshold) -> ScrollTransitionConfiguration {
        var copy = self
        copy.threshold = threshold
        return copy
    }

    public func animation(_ animation: Animation) -> ScrollTransitionConfiguration { self }

    /// How much of the view must show for the identity phase.
    public struct Threshold: Sendable {
        let fraction: Double

        /// When the whole view is visible.
        public static var visible: Threshold { Threshold(fraction: 1) }
        /// When any of it is visible.
        public static var hidden: Threshold { Threshold(fraction: 0) }
        /// When it's at the middle; AndroidKit treats it as half visible.
        public static var centered: Threshold { Threshold(fraction: 0.5) }
        public static func visible(_ amount: Double) -> Threshold { Threshold(fraction: max(0, min(1, amount))) }
        public static func hidden(_ amount: Double) -> Threshold { Threshold(fraction: max(0, min(1, 1 - amount))) }
        public func interpolated(towards other: Threshold, amount: Double) -> Threshold {
            Threshold(fraction: fraction + (other.fraction - fraction) * amount)
        }
        public func inset(by distance: Double) -> Threshold { self }
    }
}

struct _ScrollTransitionModifier: ViewModifier, _PrimitiveModifier {
    let configuration: ScrollTransitionConfiguration
    let axis: Axis?
    let transition: @MainActor (ScrollTransitionPhase) -> [_VisualEffectChain.Step]
    typealias Body = Never
    func makeNode() -> ViewNode { ScrollTransitionNode() }
}

@MainActor final class ScrollTransitionNode: ScrollTrackingNode<_ScrollTransitionModifier> {
    override func geometryChanged() {
        let identity = modifier.transition(.identity)
        guard let (fraction, leading) = visibility(along: modifier.axis) else {
            apply(identity, to: wrapper)
            return
        }
        let threshold = modifier.configuration.threshold.fraction
        if fraction > 0, fraction >= threshold {
            apply(identity, to: wrapper)
            return
        }
        let edge = modifier.transition(leading ? .topLeading : .bottomTrailing)
        // Interactive transitions move from the identity effect to the edge's as the view goes past the threshold,
        // as iOS interpolates between the phases' effects.
        let linear = modifier.configuration.interactive && threshold > 0 ? 1 - min(1, fraction / threshold) : 1
        let progress = modifier.configuration.timingCurve.value(at: linear)
        apply(ScrollTransitionNode.interpolate(identity, edge, progress), to: wrapper)
    }

    static func interpolate(_ from: [_VisualEffectChain.Step], _ to: [_VisualEffectChain.Step], _ t: Double) -> [_VisualEffectChain.Step] {
        guard t < 1 else { return to }
        guard from.count == to.count else { return t < 0.5 ? from : to }
        let f = CGFloat(t)
        func lerp(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * f }
        var result: [_VisualEffectChain.Step] = []
        for (a, b) in zip(from, to) {
            switch (a, b) {
            case let (.offset(x), .offset(y)):
                result.append(.offset(CGSize(width: lerp(x.width, y.width), height: lerp(x.height, y.height))))
            case let (.scale(x, anchor), .scale(y, _)):
                result.append(.scale(CGSize(width: lerp(x.width, y.width), height: lerp(x.height, y.height)), anchor))
            case let (.rotation(x, anchor), .rotation(y, _)):
                result.append(.rotation(.radians(Double(lerp(CGFloat(x.radians), CGFloat(y.radians)))), anchor))
            case let (.opacity(x), .opacity(y)):
                result.append(.opacity(Double(lerp(CGFloat(x), CGFloat(y)))))
            case let (.filter(x), .filter(y)):
                guard let mixed = x.interpolated(to: y, t) else { return t < 0.5 ? from : to }
                result.append(.filter(mixed))
            default:
                return t < 0.5 ? from : to
            }
        }
        return result
    }
}

extension View {
    /// Draws the view with effects worked out from where it is in the scroll view it's in.
    public func scrollTransition(_ configuration: ScrollTransitionConfiguration = .interactive, axis: Axis? = nil,
                                 transition: @escaping @Sendable (EmptyVisualEffect, ScrollTransitionPhase) -> some VisualEffect) -> some View {
        modifier(_ScrollTransitionModifier(configuration: configuration, axis: axis) { phase in
            transition(EmptyVisualEffect(), phase)._steps
        })
    }

    /// A scroll transition with its own configuration for each edge. AndroidKit uses the top leading one.
    public func scrollTransition(topLeading: ScrollTransitionConfiguration, bottomTrailing: ScrollTransitionConfiguration, axis: Axis? = nil,
                                 transition: @escaping @Sendable (EmptyVisualEffect, ScrollTransitionPhase) -> some VisualEffect) -> some View {
        scrollTransition(topLeading, axis: axis, transition: transition)
    }
}

// MARK: Scroll visibility

struct _ScrollVisibilityModifier: ViewModifier, _PrimitiveModifier {
    let threshold: Double
    let action: @MainActor (Bool) -> Void
    typealias Body = Never
    func makeNode() -> ViewNode { ScrollVisibilityNode() }
}

@MainActor final class ScrollVisibilityNode: ScrollTrackingNode<_ScrollVisibilityModifier> {
    private var visible = false

    override func geometryChanged() {
        let fraction = visibility(along: nil)?.fraction ?? (windowFrame != nil ? 1 : 0)
        let now = fraction > 0 && fraction >= modifier.threshold
        guard now != visible else { return }
        visible = now
        let action = modifier.action
        host?.afterLayout { [weak self] in
            guard self?.isMounted == true else { return }
            action(now)
        }
    }
}

extension View {
    /// Calls `action` when the view starts or stops showing at least `threshold` of itself in the scroll view it's
    /// in.
    public func onScrollVisibilityChange(threshold: Double = 0.5, _ action: @escaping (Bool) -> Void) -> some View {
        modifier(_ScrollVisibilityModifier(threshold: threshold, action: action))
    }
}

struct _ScrollTargetVisibilityModifier: ViewModifier, _PrimitiveModifier {
    let threshold: Double
    let ids: @MainActor ([AnyHashable]) -> Void
    typealias Body = Never
    func makeNode() -> ViewNode { ScrollTargetVisibilityNode() }
}

/// Reports which `ForEach` elements in the scroll view inside are visible, by id.
@MainActor final class ScrollTargetVisibilityNode: ModifierNode<_ScrollTargetVisibilityModifier> {
    private weak var observed: _ScrollHostView?
    private var last: [AnyHashable]?

    private var scrollNode: ScrollViewNode? {
        var queue: [ViewNode] = child.map { [$0] } ?? []
        while !queue.isEmpty {
            let node = queue.removeFirst()
            if let scroll = node as? ScrollViewNode { return scroll }
            queue.append(contentsOf: node.children)
        }
        return nil
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        child?.place(in: rect, proposal: proposal, container: container)
        guard let scroll = scrollNode else { return }
        if observed !== scroll.scrollView {
            observed?.scrollObservers[ObjectIdentifier(self)] = nil
            observed = scroll.scrollView
            scroll.scrollView.scrollObservers[ObjectIdentifier(self)] = { [weak self] in self?.check() }
        }
        check()
    }

    private func check() {
        guard isMounted, let scroll = scrollNode, scroll.scrollView.window != nil else { return }
        let scrollView = scroll.scrollView
        var visible: [AnyHashable] = []
        var queue: [ViewNode] = [scroll]
        while !queue.isEmpty {
            let node = queue.removeFirst()
            if let forEach = node as? ForEachNode {
                for (id, item) in zip(forEach.ids, forEach.items) {
                    guard let frame = item.lastFrame(in: scrollView), frame.width > 0 || frame.height > 0 else { continue }
                    let shown = frame.intersection(scrollView.bounds)
                    let area = frame.width * frame.height
                    let fraction = area > 0 ? (shown.isNull ? 0 : shown.width * shown.height / area) : (shown.isNull ? 0 : 1)
                    if fraction > 0, fraction >= modifier.threshold { visible.append(id) }
                }
                continue
            }
            queue.append(contentsOf: node.children)
        }
        guard visible != last else { return }
        last = visible
        let report = modifier.ids
        host?.afterLayout { [weak self] in
            guard self?.isMounted == true else { return }
            report(visible)
        }
    }

    override func didUnmount() { observed?.scrollObservers[ObjectIdentifier(self)] = nil }
}

extension View {
    /// Calls `action` with the ids of the `ForEach` elements in the scroll view inside that show at least
    /// `threshold` of themselves, when that list changes.
    public func onScrollTargetVisibilityChange<ID: Hashable>(idType: ID.Type, threshold: Double = 0.5, _ action: @escaping ([ID]) -> Void) -> some View {
        modifier(_ScrollTargetVisibilityModifier(threshold: threshold) { ids in action(ids.compactMap { $0.base as? ID }) })
    }
}

// MARK: Scroll edge effects

/// How a scroll view's content fades under bars at its edges (iOS 26). AndroidKit doesn't draw the effect.
public struct ScrollEdgeEffectStyle: Hashable, Sendable {
    let rawValue: Int
    public static let automatic = ScrollEdgeEffectStyle(rawValue: 0)
    public static let hard = ScrollEdgeEffectStyle(rawValue: 1)
    public static let soft = ScrollEdgeEffectStyle(rawValue: 2)
}

extension View {
    /// The style of the scroll edge effect on `edges`. AndroidKit draws no edge effect.
    public func scrollEdgeEffectStyle(_ style: ScrollEdgeEffectStyle?, for edges: Edge.Set) -> some View { self }

    /// Hides the scroll edge effect on `edges`. AndroidKit draws no edge effect.
    public func scrollEdgeEffectHidden(_ hidden: Bool = true, for edges: Edge.Set = .all) -> some View { self }
}

// MARK: Scene padding

/// The padding `scenePadding` adds.
public struct ScenePadding: Equatable, Sendable {
    let rawValue: Int
    /// The platform's padding around a scene's content: 16 points on phones.
    public static let minimum = ScenePadding(rawValue: 0)
    public static let navigationBar = ScenePadding(rawValue: 1)
}

extension View {
    /// Pads the view on `edges` by the platform's scene padding: 16 points, as on an iPhone.
    public func scenePadding(_ edges: Edge.Set = .all) -> some View { padding(edges, 16) }

    public func scenePadding(_ padding: ScenePadding, edges: Edge.Set = .all) -> some View { self.padding(edges, 16) }
}

// MARK: Glass

/// iOS 26's glass material. AndroidKit draws glass as a translucent fill of the system background, tinted when a
/// tint is given; it doesn't blur or refract what's behind.
public struct Glass: Equatable, Sendable {
    var tintColor: Color?
    var isInteractive = false
    var isClear = false
    var isIdentity = false

    public static var regular: Glass { Glass() }
    public static var clear: Glass { Glass(isClear: true) }
    public static var identity: Glass { Glass(isIdentity: true) }

    /// The glass tinted with `color`.
    public func tint(_ color: Color?) -> Glass {
        var copy = self
        copy.tintColor = color
        return copy
    }

    /// Glass that reacts to touches on iOS. AndroidKit draws it the same.
    public func interactive(_ isEnabled: Bool = true) -> Glass {
        var copy = self
        copy.isInteractive = isEnabled
        return copy
    }
}

/// The shape glass takes when none is given: a capsule.
public struct DefaultGlassEffectShape: Shape {
    public typealias AnimatableData = EmptyAnimatableData
    public init() {}
    public func path(in rect: CGRect) -> Path { Capsule().path(in: rect) }
}

struct _GlassBackground<S: Shape>: View {
    let glass: Glass
    let shape: S
    @Environment(\.self) private var environment

    var body: some View {
        if glass.isIdentity {
            EmptyView()
        } else if let tint = glass.tintColor {
            shape.fill(tint)
        } else {
            shape.fill(Color(uiColor: .systemBackground).opacity(glass.isClear ? 0.35 : 0.75))
        }
    }
}

extension View {
    /// Puts the view on glass in `shape`. AndroidKit draws a translucent fill (see `Glass`).
    public func glassEffect(_ glass: Glass = .regular, in shape: some Shape = DefaultGlassEffectShape()) -> some View {
        background(_GlassBackground(glass: glass, shape: shape))
    }

    /// Names this view's glass, so glass in a container can morph between views on iOS. AndroidKit doesn't morph.
    public func glassEffectID<ID: Hashable & Sendable>(_ id: ID?, in namespace: Namespace.ID) -> some View { self }

    /// Joins this view's glass with others with the same id on iOS. AndroidKit draws each view's glass alone.
    public func glassEffectUnion<ID: Hashable & Sendable>(id: ID?, namespace: Namespace.ID) -> some View { self }
}

/// Groups views with glass, so their glass can blend and morph on iOS. AndroidKit lays out the content as it is.
public struct GlassEffectContainer<Content: View>: View {
    let content: Content
    public init(spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) { self.content = content() }
    public var body: some View { content }
}

// MARK: Shapes as static members

extension Shape where Self == Rectangle {
    public static var rect: Rectangle { Rectangle() }
}

extension Shape where Self == RoundedRectangle {
    public static func rect(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: style)
    }

    public static func rect(cornerSize: CGSize, style: RoundedCornerStyle = .continuous) -> RoundedRectangle {
        RoundedRectangle(cornerSize: cornerSize, style: style)
    }
}

extension Shape where Self == UnevenRoundedRectangle {
    public static func rect(cornerRadii: RectangleCornerRadii, style: RoundedCornerStyle = .continuous) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(cornerRadii: cornerRadii, style: style)
    }

    public static func rect(topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0,
                            topTrailingRadius: CGFloat = 0, style: RoundedCornerStyle = .continuous) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: topLeadingRadius, bottomLeadingRadius: bottomLeadingRadius,
                               bottomTrailingRadius: bottomTrailingRadius, topTrailingRadius: topTrailingRadius, style: style)
    }
}

extension Shape where Self == Circle {
    public static var circle: Circle { Circle() }
}

extension Shape where Self == Capsule {
    public static var capsule: Capsule { Capsule() }
}

extension Shape where Self == Ellipse {
    public static var ellipse: Ellipse { Ellipse() }
}

extension Shape where Self == ContainerRelativeShape {
    public static var containerRelative: ContainerRelativeShape { ContainerRelativeShape() }
}
