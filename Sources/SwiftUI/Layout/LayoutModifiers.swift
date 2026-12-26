// The modifiers that change only layout: padding, frames, fixed size, priority, offsets, aspect ratios and
// alignment guides.
import UIKit

// MARK: Padding

struct _PaddingModifier: ViewModifier, _PrimitiveModifier {
    let edges: Edge.Set
    let insets: EdgeInsets?
    let length: CGFloat?
    typealias Body = Never
    func makeNode() -> ViewNode { PaddingNode() }

    /// The default padding: 16 points.
    static let defaultLength: CGFloat = 16

    var resolved: EdgeInsets { insets ?? EdgeInsets(edges, length ?? _PaddingModifier.defaultLength) }
}

@MainActor final class PaddingNode: ModifierNode<_PaddingModifier> {
    override func measure(_ proposal: ProposedViewSize) -> CGSize {
        let insets = modifier.resolved
        let inner = ProposedViewSize(width: proposal.width.map { max(0, $0 - insets.horizontal) },
                                     height: proposal.height.map { max(0, $0 - insets.vertical) })
        let size = child?.sizeThatFits(inner) ?? .zero
        return CGSize(width: size.width + insets.horizontal, height: size.height + insets.vertical)
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        let insets = modifier.resolved
        let inner = CGRect(x: rect.minX + insets.leading, y: rect.minY + insets.top,
                           width: max(0, rect.width - insets.horizontal), height: max(0, rect.height - insets.vertical))
        child?.place(in: inner, proposal: proposal.placing(inner.size), container: container)
    }

    override func firstBaseline(size: CGSize) -> CGFloat? {
        let insets = modifier.resolved
        return child?.firstBaseline(size: CGSize(width: size.width - insets.horizontal, height: size.height - insets.vertical)).map { $0 + insets.top }
    }

    override func explicitAlignment(_ key: AlignmentKey, size: CGSize) -> CGFloat? { nil }
}

nonisolated extension View {
    /// Adds space around the view: 16 points on `edges` when `length` is nil.
    public func padding(_ edges: Edge.Set = .all, _ length: CGFloat? = nil) -> some View {
        modifier(_PaddingModifier(edges: edges, insets: nil, length: length))
    }

    /// Adds `length` points around the view.
    public func padding(_ length: CGFloat) -> some View {
        modifier(_PaddingModifier(edges: .all, insets: nil, length: length))
    }

    /// Adds space around the view, different on each side.
    public func padding(_ insets: EdgeInsets) -> some View {
        modifier(_PaddingModifier(edges: .all, insets: insets, length: nil))
    }
}

// MARK: Frames

struct _FrameModifier: ViewModifier, _PrimitiveModifier {
    var width: CGFloat?
    var height: CGFloat?
    var minWidth: CGFloat?, idealWidth: CGFloat?, maxWidth: CGFloat?
    var minHeight: CGFloat?, idealHeight: CGFloat?, maxHeight: CGFloat?
    var isFlexible: Bool
    var alignment: Alignment
    typealias Body = Never
    func makeNode() -> ViewNode { FrameNode() }
}

@MainActor final class FrameNode: ModifierNode<_FrameModifier> {
    /// The proposal the child gets, along one axis.
    private func childProposal(_ proposed: CGFloat?, fixed: CGFloat?, min: CGFloat?, ideal: CGFloat?, max: CGFloat?, flexible: Bool) -> CGFloat? {
        if !flexible { return fixed ?? proposed }
        var p = proposed ?? ideal
        if let value = p {
            var v = value
            if let min { v = Swift.max(v, min) }
            if let max { v = Swift.min(v, max) }
            p = v
        }
        return p
    }

    /// The frame's length along one axis, given the child's.
    private func length(_ proposed: CGFloat?, child: CGFloat, fixed: CGFloat?, min: CGFloat?, ideal: CGFloat?, max: CGFloat?, flexible: Bool) -> CGFloat {
        if !flexible { return fixed ?? child }
        guard min != nil || max != nil else { return child }
        guard let p = proposed ?? ideal else {
            var v = child
            if let min { v = Swift.max(v, min) }
            if let max { v = Swift.min(v, max) }
            return v
        }
        let lower = min ?? Swift.min(child, max ?? child)
        let upper = Swift.max(lower, max ?? Swift.max(child, lower))
        return Swift.min(Swift.max(p, lower), upper)
    }

    private func sizes(_ proposal: ProposedViewSize) -> (child: CGSize, frame: CGSize, childProposal: ProposedViewSize) {
        let m = modifier!
        let cp = ProposedViewSize(
            width: childProposal(proposal.width, fixed: m.width, min: m.minWidth, ideal: m.idealWidth, max: m.maxWidth, flexible: m.isFlexible),
            height: childProposal(proposal.height, fixed: m.height, min: m.minHeight, ideal: m.idealHeight, max: m.maxHeight, flexible: m.isFlexible))
        let child = self.child?.sizeThatFits(cp) ?? .zero
        let frame = CGSize(
            width: length(proposal.width, child: child.width, fixed: m.width, min: m.minWidth, ideal: m.idealWidth, max: m.maxWidth, flexible: m.isFlexible),
            height: length(proposal.height, child: child.height, fixed: m.height, min: m.minHeight, ideal: m.idealHeight, max: m.maxHeight, flexible: m.isFlexible))
        return (child, frame, cp)
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize { sizes(proposal).frame }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        guard let child else { return }
        let (childSize, _, cp) = sizes(proposal.placing(rect.size))
        let origin = aligned(childSize, in: rect, alignment: modifier.alignment, child: child)
        child.place(in: CGRect(origin: origin, size: childSize), proposal: cp, container: container)
    }

    override func firstBaseline(size: CGSize) -> CGFloat? {
        guard let child else { return nil }
        let (childSize, _, _) = sizes(ProposedViewSize(size))
        let origin = aligned(childSize, in: CGRect(origin: .zero, size: size), alignment: modifier.alignment, child: child)
        return child.firstBaseline(size: childSize).map { $0 + origin.y }
    }

    override func explicitAlignment(_ key: AlignmentKey, size: CGSize) -> CGFloat? { nil }
}

nonisolated extension View {
    /// Gives the view a fixed width, height or both; the content is aligned inside.
    public func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View {
        modifier(_FrameModifier(width: width, height: height, isFlexible: false, alignment: alignment))
    }

    /// Limits the view's size, or lets it grow (`maxWidth: .infinity`); the content is aligned inside.
    public func frame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil,
                      minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil,
                      alignment: Alignment = .center) -> some View {
        modifier(_FrameModifier(minWidth: minWidth, idealWidth: idealWidth, maxWidth: maxWidth,
                                minHeight: minHeight, idealHeight: idealHeight, maxHeight: maxHeight,
                                isFlexible: true, alignment: alignment))
    }

    /// Deprecated on iOS: a frame without a size changes nothing.
    public func frame() -> some View { frame(width: nil, height: nil) }
}

// MARK: Fixed size, priority, offset

struct _FixedSizeModifier: ViewModifier, _PrimitiveModifier {
    let horizontal: Bool
    let vertical: Bool
    typealias Body = Never
    func makeNode() -> ViewNode { FixedSizeNode() }
}

@MainActor final class FixedSizeNode: ModifierNode<_FixedSizeModifier> {
    private func fixed(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: modifier.horizontal ? nil : proposal.width, height: modifier.vertical ? nil : proposal.height)
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize { child?.sizeThatFits(fixed(proposal)) ?? .zero }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        guard let child else { return }
        let size = child.sizeThatFits(fixed(ProposedViewSize(rect.size)))
        let origin = CGPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2)
        child.place(in: CGRect(origin: origin, size: size), proposal: fixed(proposal), container: container)
    }
}

nonisolated extension View {
    /// Gives the view its ideal size, whatever it's offered.
    public func fixedSize() -> some View { fixedSize(horizontal: true, vertical: true) }

    /// Gives the view its ideal size along the chosen axes.
    public func fixedSize(horizontal: Bool, vertical: Bool) -> some View {
        modifier(_FixedSizeModifier(horizontal: horizontal, vertical: vertical))
    }
}

struct _LayoutPriorityModifier: ViewModifier, _PrimitiveModifier {
    let priority: Double
    typealias Body = Never
    func makeNode() -> ViewNode { LayoutPriorityNode() }
}

@MainActor final class LayoutPriorityNode: ModifierNode<_LayoutPriorityModifier> {
    override var layoutPriority: Double { modifier.priority }
}

nonisolated extension View {
    /// The view's priority for space in a stack: higher ones are offered space first.
    public func layoutPriority(_ value: Double) -> some View { modifier(_LayoutPriorityModifier(priority: value)) }
}

struct _OffsetModifier: ViewModifier, _PrimitiveModifier {
    let offset: CGSize
    typealias Body = Never
    func makeNode() -> ViewNode { OffsetNode() }
}

@MainActor final class OffsetNode: ModifierNode<_OffsetModifier> {
    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        child?.place(in: rect.offsetBy(dx: modifier.offset.width, dy: modifier.offset.height), proposal: proposal, container: container)
    }
}

nonisolated extension View {
    /// Moves the view by `offset` without changing its layout.
    public func offset(_ offset: CGSize) -> some View { modifier(_OffsetModifier(offset: offset)) }

    /// Moves the view without changing its layout.
    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some View { offset(CGSize(width: x, height: y)) }
}

// MARK: Aspect ratio

/// How content fills a space of another shape.
public enum ContentMode: Hashable, CaseIterable, Sendable {
    /// All of it shows, letterboxed.
    case fit
    /// It covers the space, cropped.
    case fill
}

struct _AspectRatioModifier: ViewModifier, _PrimitiveModifier {
    let ratio: CGFloat?
    let contentMode: ContentMode
    typealias Body = Never
    func makeNode() -> ViewNode { AspectRatioNode() }
}

@MainActor final class AspectRatioNode: ModifierNode<_AspectRatioModifier> {
    private func target(_ proposal: ProposedViewSize) -> ProposedViewSize {
        guard let child else { return proposal }
        let ideal = child.sizeThatFits(.unspecified)
        let ratio = modifier.ratio ?? (ideal.height > 0 ? ideal.width / ideal.height : 1)
        guard ratio > 0, ratio.isFinite else { return proposal }
        switch (proposal.width, proposal.height) {
        case let (w?, h?) where w.isFinite && h.isFinite:
            let fitWidth = modifier.contentMode == .fit ? min(w, h * ratio) : max(w, h * ratio)
            return ProposedViewSize(width: fitWidth, height: fitWidth / ratio)
        case let (w?, _) where w.isFinite:
            return ProposedViewSize(width: w, height: w / ratio)
        case let (_, h?) where h.isFinite:
            return ProposedViewSize(width: h * ratio, height: h)
        default:
            let w = ideal.width > 0 ? ideal.width : 10
            return ProposedViewSize(width: w, height: w / ratio)
        }
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize { child?.sizeThatFits(target(proposal)) ?? .zero }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        guard let child else { return }
        let size = child.sizeThatFits(target(ProposedViewSize(rect.size)))
        let origin = CGPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2)
        child.place(in: CGRect(origin: origin, size: size), proposal: target(proposal), container: container)
    }
}

nonisolated extension View {
    /// Keeps the view at `aspectRatio` (width over height; its ideal size's when nil), fitting or filling.
    public func aspectRatio(_ aspectRatio: CGFloat? = nil, contentMode: ContentMode) -> some View {
        modifier(_AspectRatioModifier(ratio: aspectRatio, contentMode: contentMode))
    }

    /// Keeps the view at the aspect ratio of `aspectRatio`.
    public func aspectRatio(_ aspectRatio: CGSize, contentMode: ContentMode) -> some View {
        modifier(_AspectRatioModifier(ratio: aspectRatio.height > 0 ? aspectRatio.width / aspectRatio.height : nil, contentMode: contentMode))
    }

    /// Scales the view to fit the space, keeping its aspect ratio.
    public func scaledToFit() -> some View { aspectRatio(contentMode: .fit) }

    /// Scales the view to fill the space, keeping its aspect ratio.
    public func scaledToFill() -> some View { aspectRatio(contentMode: .fill) }
}

// MARK: Alignment guides and layout values

struct _AlignmentGuideModifier: ViewModifier, _PrimitiveModifier {
    let key: AlignmentKey
    let compute: (ViewDimensions) -> CGFloat
    typealias Body = Never
    func makeNode() -> ViewNode { AlignmentGuideNode() }
}

@MainActor final class AlignmentGuideNode: ModifierNode<_AlignmentGuideModifier> {
    override func explicitAlignment(_ key: AlignmentKey, size: CGSize) -> CGFloat? {
        if key == modifier.key {
            let child = child
            return modifier.compute(ViewDimensions(size: size) { k in MainActor.assumeIsolated { child?.alignmentValue(k, size: size) } })
        }
        return child?.explicitAlignment(key, size: size)
    }
}

nonisolated extension View {
    /// Sets where the view's `g` guide is, for aligning it with others.
    public func alignmentGuide(_ g: HorizontalAlignment, computeValue: @escaping (ViewDimensions) -> CGFloat) -> some View {
        modifier(_AlignmentGuideModifier(key: g.key, compute: computeValue))
    }

    /// Sets where the view's `g` guide is, for aligning it with others.
    public func alignmentGuide(_ g: VerticalAlignment, computeValue: @escaping (ViewDimensions) -> CGFloat) -> some View {
        modifier(_AlignmentGuideModifier(key: g.key, compute: computeValue))
    }
}

struct _LayoutValueModifier: ViewModifier, _PrimitiveModifier {
    let key: ObjectIdentifier
    let value: Any
    typealias Body = Never
    func makeNode() -> ViewNode { LayoutValueNode() }
}

@MainActor final class LayoutValueNode: ModifierNode<_LayoutValueModifier> {
    override func layoutValue(_ key: ObjectIdentifier) -> Any? { key == modifier.key ? modifier.value : child?.layoutValue(key) }
}

nonisolated extension View {
    /// Gives the view's layout container `value` for `key`.
    public func layoutValue<K: LayoutValueKey>(key: K.Type, value: K.Value) -> some View {
        modifier(_LayoutValueModifier(key: ObjectIdentifier(key), value: value))
    }
}

// MARK: Position

struct _PositionModifier: ViewModifier, _PrimitiveModifier {
    let position: CGPoint
    typealias Body = Never
    func makeNode() -> ViewNode { PositionNode() }
}

/// Takes all the space it's offered and centers the content on a point in it.
@MainActor final class PositionNode: ModifierNode<_PositionModifier> {
    override func measure(_ proposal: ProposedViewSize) -> CGSize { proposal.replacingUnspecifiedDimensions() }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        guard let child else { return }
        let size = child.sizeThatFits(proposal)
        let center = modifier.position
        child.place(in: CGRect(x: rect.minX + center.x - size.width / 2, y: rect.minY + center.y - size.height / 2,
                               width: size.width, height: size.height),
                    proposal: proposal, container: container)
    }

    override func explicitAlignment(_ key: AlignmentKey, size: CGSize) -> CGFloat? { nil }
    override func firstBaseline(size: CGSize) -> CGFloat? { nil }
    override func lastBaseline(size: CGSize) -> CGFloat? { nil }
}

nonisolated extension View {
    /// Centers the view on `position`, in the coordinates of the space the parent gives it, which it fills.
    public func position(_ position: CGPoint) -> some View { modifier(_PositionModifier(position: position)) }

    /// Centers the view on a point in the space the parent gives it, which it fills.
    public func position(x: CGFloat = 0, y: CGFloat = 0) -> some View { position(CGPoint(x: x, y: y)) }
}

// MARK: Container-relative frames

struct _ContainerRelativeFrameModifier: ViewModifier, _PrimitiveModifier {
    let axes: Axis.Set
    let alignment: Alignment
    let length: (CGFloat, Axis) -> CGFloat
    typealias Body = Never
    func makeNode() -> ViewNode { ContainerRelativeFrameNode() }
}

/// A frame sized from the nearest container: the scroll view the view is in, or else the hosting view's safe area.
@MainActor final class ContainerRelativeFrameNode: ModifierNode<_ContainerRelativeFrameModifier> {
    private var containerSize: CGSize {
        var node = parent
        while let current = node {
            if let scroll = current as? ScrollViewNode, let size = scroll.containerSize { return size }
            node = current.parent
        }
        if let view = host?.view {
            return view.bounds.inset(by: view.safeAreaInsets).size
        }
        return .zero
    }

    private func childProposal(_ proposal: ProposedViewSize) -> ProposedViewSize {
        let container = containerSize
        let axes = modifier.axes
        return ProposedViewSize(width: axes.contains(.horizontal) ? max(0, modifier.length(container.width, .horizontal)) : proposal.width,
                                height: axes.contains(.vertical) ? max(0, modifier.length(container.height, .vertical)) : proposal.height)
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize {
        let inner = childProposal(proposal)
        let size = child?.sizeThatFits(inner) ?? .zero
        return CGSize(width: modifier.axes.contains(.horizontal) ? inner.width ?? size.width : size.width,
                      height: modifier.axes.contains(.vertical) ? inner.height ?? size.height : size.height)
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        guard let child else { return }
        let inner = childProposal(proposal)
        let size = child.sizeThatFits(inner)
        let origin = aligned(size, in: rect, alignment: modifier.alignment, child: child)
        child.place(in: CGRect(origin: origin, size: size), proposal: inner, container: container)
    }
}

nonisolated extension View {
    /// Sizes the view to its container's size along `axes`: the scroll view it's in, or else the window's safe area.
    public func containerRelativeFrame(_ axes: Axis.Set, alignment: Alignment = .center) -> some View {
        modifier(_ContainerRelativeFrameModifier(axes: axes, alignment: alignment) { length, _ in length })
    }

    /// Sizes the view to `span` of `count` columns or rows of its container, with `spacing` between them.
    public func containerRelativeFrame(_ axes: Axis.Set, count: Int, span: Int = 1, spacing: CGFloat, alignment: Alignment = .center) -> some View {
        modifier(_ContainerRelativeFrameModifier(axes: axes, alignment: alignment) { length, _ in
            let count = CGFloat(max(1, count)), span = CGFloat(max(1, span))
            let cell = (length - spacing * (count - 1)) / count
            return cell * span + spacing * (span - 1)
        })
    }

    /// Sizes the view along `axes` to what `length` works out from its container's length.
    public func containerRelativeFrame(_ axes: Axis.Set, alignment: Alignment = .center, _ length: @escaping (CGFloat, Axis) -> CGFloat) -> some View {
        modifier(_ContainerRelativeFrameModifier(axes: axes, alignment: alignment, length: length))
    }
}
