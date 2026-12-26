// GeometryReader: content built from the size it's given.
import UIKit

/// A space's coordinate system, for `GeometryProxy.frame(in:)`.
public enum CoordinateSpace: Hashable, Sendable {
    case global
    case local
    case named(AnyHashable)

    public static func named<H: Hashable>(_ name: H) -> CoordinateSpace { .named(AnyHashable(name)) }
}

/// Coordinate spaces as values (`.global`, `.local`, `.named(_:)`, `.scrollView`).
public protocol CoordinateSpaceProtocol {
    var coordinateSpace: CoordinateSpace { get }
}

public struct GlobalCoordinateSpace: CoordinateSpaceProtocol {
    public init() {}
    public var coordinateSpace: CoordinateSpace { .global }
}

public struct LocalCoordinateSpace: CoordinateSpaceProtocol {
    public init() {}
    public var coordinateSpace: CoordinateSpace { .local }
}

public struct NamedCoordinateSpace: CoordinateSpaceProtocol {
    let name: AnyHashable
    public var coordinateSpace: CoordinateSpace { .named(name) }
}

extension CoordinateSpaceProtocol where Self == GlobalCoordinateSpace {
    public static var global: GlobalCoordinateSpace { GlobalCoordinateSpace() }
}

extension CoordinateSpaceProtocol where Self == LocalCoordinateSpace {
    public static var local: LocalCoordinateSpace { LocalCoordinateSpace() }
}

extension CoordinateSpaceProtocol where Self == NamedCoordinateSpace {
    public static func named<H: Hashable>(_ name: H) -> NamedCoordinateSpace { NamedCoordinateSpace(name: AnyHashable(name)) }
    public static var scrollView: NamedCoordinateSpace { NamedCoordinateSpace(name: ScrollViewNode.coordinateSpaceName) }
}

/// The size and position of a geometry reader's space.
public struct GeometryProxy {
    public let size: CGSize
    public let safeAreaInsets: EdgeInsets
    /// The space's frame in window coordinates.
    let globalFrame: CGRect
    let namedFrames: [AnyHashable: CGRect]

    /// The space's frame in a coordinate space: the window's (`.global`), its own (`.local`) or a named one.
    public func frame(in coordinateSpace: CoordinateSpace) -> CGRect {
        switch coordinateSpace {
        case .global: return globalFrame
        case .local: return CGRect(origin: .zero, size: size)
        case .named(let name):
            guard let space = namedFrames[name] else { return globalFrame }
            return globalFrame.offsetBy(dx: -space.minX, dy: -space.minY)
        }
    }

    public func frame(in coordinateSpace: some CoordinateSpaceProtocol) -> CGRect { frame(in: coordinateSpace.coordinateSpace) }

    /// An anchor's value here. AndroidKit's anchors are rectangles and points in this space's coordinates.
    public subscript<T>(anchor: Anchor<T>) -> T { anchor.value }

    /// The parts of the screen in this space that content should avoid, such as a foldable's hinge. Android
    /// reports none to native code (a hinge is only in Jetpack WindowManager), so there are none, as on a device
    /// without them; UIKit's `UIView.reservedRegions(kind:options:)` says the same.
    public func reservedRegions(kind: ReservedRegion.Kind, options: ReservedRegion.QueryOptions = [],
                                layoutDirectionBehavior: LayoutDirectionBehavior = .mirrors) -> [ReservedRegion] {
        []
    }

    /// The bounds of a named coordinate space in this one's coordinates.
    public func bounds(of coordinateSpace: NamedCoordinateSpace) -> CGRect? {
        guard let space = namedFrames[coordinateSpace.name] else { return nil }
        return space.offsetBy(dx: -globalFrame.minX, dy: -globalFrame.minY)
    }
}

/// A position or rectangle in a view, for preferences.
public struct Anchor<Value> {
    let value: Value

    /// Where an anchor comes from.
    public struct Source {
        let resolve: (CGRect) -> Value
    }
}

extension Anchor.Source where Value == CGRect {
    public static var bounds: Anchor<CGRect>.Source { Anchor.Source { $0 } }
}

/// Content made from the size it's offered, which it fills. The content is placed at its top leading corner.
public struct GeometryReader<Content: View>: View, _PrimitiveView {
    public var content: (GeometryProxy) -> Content

    public init(@ViewBuilder content: @escaping (GeometryProxy) -> Content) { self.content = content }

    public typealias Body = Never
    func _makeNode() -> ViewNode { GeometryReaderNode() }
}

protocol _GeometryReaderProtocol {
    @MainActor func makeContent(_ proxy: GeometryProxy) -> any View
}

extension GeometryReader: _GeometryReaderProtocol {
    func makeContent(_ proxy: GeometryProxy) -> any View { content(proxy) }
}

@MainActor final class GeometryReaderNode: SingleChildNode {
    private var reader: (any _GeometryReaderProtocol)?
    private var lastProxy: (CGSize, CGRect)?
    let space = _SwiftUIContainerView()

    private var generation = 0

    override func update(_ view: any View) {
        reader = (view as! any _GeometryReaderProtocol)
        // Build with the last size now, so the content exists for measuring; layout builds it again if the size
        // changed.
        needsUpdate = false
        let proxy = makeProxy(size: lastProxy?.0 ?? .zero, global: lastProxy?.1 ?? .zero)
        child = reconcile(child, with: makeContent(reader!, proxy))
    }

    /// The content closure is a body of its own, as in SwiftUI: what it reads of an `@Observable` model updates it.
    override func rerender() {
        needsUpdate = false
        guard let reader else { return }
        let proxy = makeProxy(size: lastProxy?.0 ?? .zero, global: lastProxy?.1 ?? .zero)
        child = reconcile(child, with: makeContent(reader, proxy))
        child?.clearLayoutCache()
    }

    private func makeContent(_ reader: any _GeometryReaderProtocol, _ proxy: GeometryProxy) -> any View {
        generation += 1
        let current = generation
        return withObservationTracking {
            reader.makeContent(proxy)
        } onChange: { [weak self] in
            Graph.onMain {
                guard let self, self.generation == current else { return }
                self.invalidate()
            }
        }
    }

    private func makeProxy(size: CGSize, global: CGRect) -> GeometryProxy { geometryProxy(size: size, global: global) }

    override func measure(_ proposal: ProposedViewSize) -> CGSize { proposal.replacingUnspecifiedDimensions() }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        attach(space, to: container, rect: rect)
        let global = space.window.map { space.convert(space.bounds, to: $0) } ?? rect
        if lastProxy?.0 != rect.size || lastProxy?.1 != global, let reader {
            lastProxy = (rect.size, global)
            child = reconcile(child, with: makeContent(reader, makeProxy(size: rect.size, global: global)))
            child?.clearLayoutCache()
        }
        guard let child else { return }
        let size = child.sizeThatFits(ProposedViewSize(rect.size))
        child.place(in: CGRect(origin: .zero, size: size), proposal: ProposedViewSize(rect.size), container: space)
    }

    override func removeViews() { space.removeFromSuperview() }
    override var layoutPriority: Double { 0 }
    override var spacerMinLength: CGFloat?? { nil }
    override func firstBaseline(size: CGSize) -> CGFloat? { nil }
}

/// Names a coordinate space for the views inside.
struct _CoordinateSpaceModifier: ViewModifier, _PrimitiveModifier {
    let name: AnyHashable
    typealias Body = Never
    func makeNode() -> ViewNode { CoordinateSpaceNode() }
}

@MainActor final class CoordinateSpaceNode: EffectNode<_CoordinateSpaceModifier> {
    var name: AnyHashable? { modifier?.name }
    var globalFrame: CGRect? { wrapper.window.map { wrapper.convert(wrapper.bounds, to: $0) } }
}

extension View {
    /// Names this view's coordinate space, for `GeometryProxy.frame(in: .named(name))`.
    public func coordinateSpace<T: Hashable>(name: T) -> some View { modifier(_CoordinateSpaceModifier(name: AnyHashable(name))) }

    /// Names this view's coordinate space.
    public func coordinateSpace(_ name: NamedCoordinateSpace) -> some View { modifier(_CoordinateSpaceModifier(name: name.name)) }
}


extension ViewNode {
    /// A geometry proxy for a view of `size` at `global` in the window, with the named spaces around this node.
    func geometryProxy(size: CGSize, global: CGRect) -> GeometryProxy {
        var named: [AnyHashable: CGRect] = [:]
        var node: ViewNode? = parent
        while let current = node {
            if let space = current as? CoordinateSpaceNode, let name = space.name, named[name] == nil, let frame = space.globalFrame {
                named[name] = frame
            }
            // `.scrollView`: the visible part of the nearest scroll view.
            if let scroll = current as? ScrollViewNode, named[ScrollViewNode.coordinateSpaceName] == nil, let window = scroll.scrollView.window {
                let view = scroll.scrollView
                named[ScrollViewNode.coordinateSpaceName] = view.convert(view.bounds, to: window)
            }
            node = current.parent
        }
        return GeometryProxy(size: size, safeAreaInsets: EdgeInsets(), globalFrame: global, namedFrames: named)
    }
}

/// A part of the screen content should avoid, such as a hinge, in a geometry proxy's coordinates.
public struct ReservedRegion: Hashable, Identifiable, Sendable {
    public let id: ID
    public let kind: Kind
    public let frame: CGRect
    /// How far the region reaches in from each edge of the space.
    public let margins: EdgeInsets
    /// Whether the region is in use now, as a hinge is while the device is folded.
    public let isActive: Bool

    public static func == (a: ReservedRegion, b: ReservedRegion) -> Bool {
        a.id == b.id && a.kind == b.kind && a.frame == b.frame && a.margins == b.margins && a.isActive == b.isActive
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(kind)
    }

    public struct ID: Hashable, Sendable {
        let value: Int
    }

    /// What a region is.
    public struct Kind: Hashable, Sendable {
        let name: String
        /// Where something covers the screen, such as a camera housing.
        public static var occlusion: Kind { Kind(name: "occlusion") }
        /// Where the screen folds or divides, such as a hinge.
        public static var division: Kind { Kind(name: "division") }
    }

    /// Which regions a query returns.
    @frozen public struct QueryOptions: OptionSet, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        /// Regions not in use now too.
        public static var includeInactive: QueryOptions { QueryOptions(rawValue: 1) }
    }
}

/// Whether a view's coordinates mirror in a right-to-left layout.
public enum LayoutDirectionBehavior: Hashable, Sendable {
    /// Never mirrored.
    case fixed
    /// Mirrored when the layout direction is the one given.
    case mirrors(in: LayoutDirection)
    /// Mirrored in a right-to-left layout.
    public static var mirrors: LayoutDirectionBehavior { .mirrors(in: .rightToLeft) }
}
