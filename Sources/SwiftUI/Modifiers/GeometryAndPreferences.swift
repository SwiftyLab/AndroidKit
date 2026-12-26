// onGeometryChange, onScrollGeometryChange, safe area modifiers and preferences.
import UIKit

// MARK: Geometry changes

struct _GeometryChangeModifier: ViewModifier, _PrimitiveModifier {
    let compute: @MainActor (GeometryProxy) -> AnyHashable
    let action: @MainActor (AnyHashable?, AnyHashable) -> Void
    typealias Body = Never
    func makeNode() -> ViewNode { GeometryChangeNode() }
}

/// Works out a value from the view's frame after each layout, and calls the action when it changes.
@MainActor final class GeometryChangeNode: ModifierNode<_GeometryChangeModifier> {
    private var last: AnyHashable?

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        child?.place(in: rect, proposal: proposal, container: container)
        let global = container.window.map { container.convert(rect, to: $0) } ?? rect
        let value = modifier.compute(geometryProxy(size: rect.size, global: global))
        guard value != last else { return }
        let old = last
        last = value
        let action = modifier.action
        host?.afterLayout { [weak self] in
            guard self?.isMounted == true else { return }
            action(old, value)
        }
    }
}

extension View {
    /// Calls `action` with a value worked out from the view's geometry, when it first has one and when it changes.
    public func onGeometryChange<T: Equatable>(for type: T.Type, of transform: @escaping (GeometryProxy) -> T, action: @escaping (T) -> Void) -> some View {
        modifier(_GeometryChangeModifier(compute: { AnyHashable(_EquatableBox(transform($0))) }) { _, new in
            action((new.base as! _EquatableBox<T>).value)
        })
    }

    public func onGeometryChange<T: Equatable>(for type: T.Type, of transform: @escaping (GeometryProxy) -> T, action: @escaping (T, T) -> Void) -> some View {
        modifier(_GeometryChangeModifier(compute: { AnyHashable(_EquatableBox(transform($0))) }) { old, new in
            let new = (new.base as! _EquatableBox<T>).value
            action((old?.base as? _EquatableBox<T>)?.value ?? new, new)
        })
    }
}

/// Makes an equatable value hashable by its type alone, so it can be compared as an `AnyHashable`.
struct _EquatableBox<T: Equatable>: Hashable {
    let value: T
    init(_ value: T) { self.value = value }
    static func == (a: Self, b: Self) -> Bool { a.value == b.value }
    func hash(into hasher: inout Hasher) {}
}

/// A scroll view's geometry.
public struct ScrollGeometry: Equatable, Sendable {
    public var contentOffset: CGPoint
    public var contentSize: CGSize
    public var contentInsets: EdgeInsets
    public var containerSize: CGSize
    public init(contentOffset: CGPoint, contentSize: CGSize, contentInsets: EdgeInsets, containerSize: CGSize) {
        self.contentOffset = contentOffset
        self.contentSize = contentSize
        self.contentInsets = contentInsets
        self.containerSize = containerSize
    }
    public var visibleRect: CGRect { CGRect(origin: contentOffset, size: containerSize) }
    public var bounds: CGRect { visibleRect }
}

struct _ScrollGeometryModifier: ViewModifier, _PrimitiveModifier {
    let compute: @MainActor (ScrollGeometry) -> AnyHashable
    let action: @MainActor (AnyHashable?, AnyHashable) -> Void
    typealias Body = Never
    func makeNode() -> ViewNode { ScrollGeometryNode() }
}

@MainActor final class ScrollGeometryNode: ModifierNode<_ScrollGeometryModifier> {
    private var last: AnyHashable?
    private weak var observed: _ScrollHostView?

    private var scrollView: _ScrollHostView? {
        var queue: [ViewNode] = child.map { [$0] } ?? []
        while !queue.isEmpty {
            let node = queue.removeFirst()
            if let scroll = node as? ScrollViewNode { return scroll.scrollView }
            queue.append(contentsOf: node.children)
        }
        return nil
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        child?.place(in: rect, proposal: proposal, container: container)
        guard let scrollView else { return }
        if observed !== scrollView {
            observed?.scrollObservers[ObjectIdentifier(self)] = nil
            observed = scrollView
            scrollView.scrollObservers[ObjectIdentifier(self)] = { [weak self] in self?.check() }
        }
        check()
    }

    private func check() {
        guard let scrollView = observed, isMounted else { return }
        let insets = scrollView.adjustedContentInset
        let geometry = ScrollGeometry(contentOffset: scrollView.contentOffset, contentSize: scrollView.contentSize,
                                      contentInsets: EdgeInsets(top: insets.top, leading: insets.left, bottom: insets.bottom, trailing: insets.right),
                                      containerSize: scrollView.bounds.size)
        let value = modifier.compute(geometry)
        guard value != last else { return }
        let old = last
        last = value
        modifier.action(old, value)
    }

    override func didUnmount() { observed?.scrollObservers[ObjectIdentifier(self)] = nil }
}

extension View {
    /// Calls `action` when a value worked out from the scroll view inside changes, such as while it scrolls.
    public func onScrollGeometryChange<T: Equatable>(for type: T.Type, of transform: @escaping (ScrollGeometry) -> T, action: @escaping (T, T) -> Void) -> some View {
        modifier(_ScrollGeometryModifier(compute: { AnyHashable(_EquatableBox(transform($0))) }) { old, new in
            let new = (new.base as! _EquatableBox<T>).value
            action((old?.base as? _EquatableBox<T>)?.value ?? new, new)
        })
    }
}

// MARK: Safe area

struct _IgnoresSafeAreaModifier: ViewModifier, _PrimitiveModifier {
    let edges: Edge.Set
    typealias Body = Never
    func makeNode() -> ViewNode { IgnoresSafeAreaNode() }
}

/// Grows the view into the host's safe area on the edges where it touches the safe area's border.
@MainActor final class IgnoresSafeAreaNode: ModifierNode<_IgnoresSafeAreaModifier> {
    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        guard let hostView = host?.view else {
            child?.place(in: rect, proposal: proposal, container: container)
            return
        }
        let insets = hostView.safeAreaInsets
        let safe = hostView.bounds.inset(by: insets)
        let inHost = container.convert(rect, to: hostView)
        var grown = inHost
        let edges = modifier.edges, slack: CGFloat = 0.5
        if edges.contains(.top), insets.top > 0, inHost.minY <= safe.minY + slack {
            grown.origin.y -= insets.top + (inHost.minY - safe.minY)
            grown.size.height += insets.top + (inHost.minY - safe.minY)
        }
        if edges.contains(.bottom), insets.bottom > 0, inHost.maxY >= safe.maxY - slack {
            grown.size.height += insets.bottom + (safe.maxY - inHost.maxY)
        }
        if edges.contains(.leading), insets.left > 0, inHost.minX <= safe.minX + slack {
            grown.origin.x -= insets.left + (inHost.minX - safe.minX)
            grown.size.width += insets.left + (inHost.minX - safe.minX)
        }
        if edges.contains(.trailing), insets.right > 0, inHost.maxX >= safe.maxX - slack {
            grown.size.width += insets.right + (safe.maxX - inHost.maxX)
        }
        let target = hostView.convert(grown, to: container)
        child?.place(in: target, proposal: grown == inHost ? proposal : ProposedViewSize(target.size), container: container)
    }
}

extension View {
    /// Lets the view extend into the safe area, on the edges where it reaches it.
    public func ignoresSafeArea(_ regions: SafeAreaRegions = .all, edges: Edge.Set = .all) -> some View {
        modifier(_IgnoresSafeAreaModifier(edges: regions.contains(.container) ? edges : []))
    }

    public func edgesIgnoringSafeArea(_ edges: Edge.Set) -> some View { modifier(_IgnoresSafeAreaModifier(edges: edges)) }

    /// Shows `content` along an edge, with this view taking the rest of the space. AndroidKit stacks the two
    /// instead of insetting the view's safe area, so a scroll view doesn't scroll under the inset content.
    public func safeAreaInset<V: View>(edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View {
        let inset = content()
        return VStack(alignment: alignment, spacing: spacing ?? 0) {
            if edge == .top { inset }
            self.frame(maxWidth: .infinity, maxHeight: .infinity)
            if edge == .bottom { inset }
        }
    }

    public func safeAreaInset<V: View>(edge: HorizontalEdge, alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View {
        let inset = content()
        return HStack(alignment: alignment, spacing: spacing ?? 0) {
            if edge == .leading { inset }
            self.frame(maxWidth: .infinity, maxHeight: .infinity)
            if edge == .trailing { inset }
        }
    }

    /// A bar along an edge, such as a footer under scrolling content. On iOS 26 the content scrolls under it
    /// behind a soft edge effect; AndroidKit lays it out as `safeAreaInset` does.
    public func safeAreaBar<V: View>(edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View {
        safeAreaInset(edge: edge, alignment: alignment, spacing: spacing, content: content)
    }

    public func safeAreaBar<V: View>(edge: HorizontalEdge, alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View {
        safeAreaInset(edge: edge, alignment: alignment, spacing: spacing, content: content)
    }

    /// Padding added to the safe area: AndroidKit pads the view.
    public func safeAreaPadding(_ insets: EdgeInsets) -> some View { padding(insets) }
    public func safeAreaPadding(_ edges: Edge.Set = .all, _ length: CGFloat? = nil) -> some View { padding(edges, length) }
    public func safeAreaPadding(_ length: CGFloat) -> some View { padding(length) }
}

// MARK: Preferences

/// A value views give the views around them, combined from all the views that set it.
public protocol PreferenceKey {
    associatedtype Value
    static var defaultValue: Value { get }
    static func reduce(value: inout Value, nextValue: () -> Value)
}

extension PreferenceKey where Value: ExpressibleByNilLiteral {
    public static var defaultValue: Value { nil }
}

struct _PreferenceWriterModifier: ViewModifier, _PrimitiveModifier {
    let key: ObjectIdentifier
    let value: @MainActor (Any) -> Any
    typealias Body = Never
    func makeNode() -> ViewNode { PreferenceWriterNode() }
}

/// Sets a preference for the views inside: replaces or transforms what they set.
@MainActor final class PreferenceWriterNode: ModifierNode<_PreferenceWriterModifier> {
    override var isTransparent: Bool { true }

    override func didUpdateContent() {
        // The readers above work the value out again.
        var node = parent
        while let current = node {
            if let reader = current as? PreferenceReading { reader.preferencesChanged() }
            node = current.parent
        }
    }
}

@MainActor protocol PreferenceReading: AnyObject {
    func preferencesChanged()
}

enum Preferences {
    /// The value of `K` set in `node` and below.
    @MainActor static func value<K: PreferenceKey>(_ key: K.Type, in node: ViewNode?) -> K.Value {
        var values: [K.Value] = []
        collect(K.self, node, &values)
        guard var result = values.first else { return K.defaultValue }
        for next in values.dropFirst() { K.reduce(value: &result) { next } }
        return result
    }

    @MainActor private static func collect<K: PreferenceKey>(_ key: K.Type, _ node: ViewNode?, _ values: inout [K.Value]) {
        guard let node else { return }
        if let writer = node as? PreferenceWriterNode, writer.modifier.key == ObjectIdentifier(K.self) {
            var inner: [K.Value] = []
            collect(K.self, writer.child, &inner)
            var combined = inner.first ?? K.defaultValue
            for next in inner.dropFirst() { K.reduce(value: &combined) { next } }
            if let value = writer.modifier.value(combined) as? K.Value { values.append(value) }
            return
        }
        for child in node.children { collect(K.self, child, &values) }
    }
}

struct _PreferenceChangeModifier: ViewModifier, _PrimitiveModifier {
    let read: @MainActor (ViewNode?) -> AnyHashable
    let action: @MainActor (AnyHashable) -> Void
    typealias Body = Never
    func makeNode() -> ViewNode { PreferenceChangeNode() }
}

@MainActor final class PreferenceChangeNode: ModifierNode<_PreferenceChangeModifier>, PreferenceReading {
    override var isTransparent: Bool { true }
    private var last: AnyHashable?

    override func didUpdateContent() { preferencesChanged() }

    func preferencesChanged() {
        let value = modifier.read(child)
        guard value != last else { return }
        last = value
        let action = modifier.action
        host?.afterLayout { [weak self] in
            guard self?.isMounted == true else { return }
            action(value)
        }
    }
}

struct _PreferenceOverlayModifier: ViewModifier, _PrimitiveModifier {
    let overlay: @MainActor (ViewNode?) -> any View
    let inFront: Bool
    typealias Body = Never
    func makeNode() -> ViewNode { PreferenceOverlayNode() }
}

/// Shows a view made from a preference of the content, in front of or behind it.
@MainActor final class PreferenceOverlayNode: ModifierNode<_PreferenceOverlayModifier>, PreferenceReading {
    private var overlay: ViewNode?

    override var children: [ViewNode] { (child.map { [$0] } ?? []) + (overlay.map { [$0] } ?? []) }

    override func didUpdateContent() { overlay = reconcile(overlay, with: modifier.overlay(child)) }

    func preferencesChanged() { invalidate() }

    override func rerender() {
        needsUpdate = false
        overlay = reconcile(overlay, with: modifier.overlay(child))
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        let size = ProposedViewSize(rect.size)
        if !modifier.inFront { overlay?.place(in: rect, proposal: size, container: container) }
        child?.place(in: rect, proposal: proposal, container: container)
        if modifier.inFront { overlay?.place(in: rect, proposal: size, container: container) }
    }
}

extension View {
    /// Sets `key` to `value` for the views around this one.
    public func preference<K: PreferenceKey>(key: K.Type = K.self, value: K.Value) -> some View {
        modifier(_PreferenceWriterModifier(key: ObjectIdentifier(K.self)) { _ in value })
    }

    /// Changes the value of `key` the views inside set.
    public func transformPreference<K: PreferenceKey>(_ key: K.Type = K.self, _ callback: @escaping (inout K.Value) -> Void) -> some View {
        modifier(_PreferenceWriterModifier(key: ObjectIdentifier(K.self)) { value in
            var value = value as! K.Value
            callback(&value)
            return value
        })
    }

    /// Calls `action` when the value of `key` set inside changes.
    public func onPreferenceChange<K: PreferenceKey>(_ key: K.Type = K.self, perform action: @escaping (K.Value) -> Void) -> some View where K.Value: Equatable {
        modifier(_PreferenceChangeModifier(read: { AnyHashable(_EquatableBox(Preferences.value(K.self, in: $0))) }) {
            action(($0.base as! _EquatableBox<K.Value>).value)
        })
    }

    /// Shows a view made from the value of `key` in front of this one.
    public func overlayPreferenceValue<K: PreferenceKey, V: View>(_ key: K.Type, alignment: Alignment = .center, @ViewBuilder _ transform: @escaping (K.Value) -> V) -> some View {
        modifier(_PreferenceOverlayModifier(overlay: { transform(Preferences.value(K.self, in: $0)) }, inFront: true))
    }

    /// Shows a view made from the value of `key` behind this one.
    public func backgroundPreferenceValue<K: PreferenceKey, V: View>(_ key: K.Type, alignment: Alignment = .center, @ViewBuilder _ transform: @escaping (K.Value) -> V) -> some View {
        modifier(_PreferenceOverlayModifier(overlay: { transform(Preferences.value(K.self, in: $0)) }, inFront: false))
    }
}
