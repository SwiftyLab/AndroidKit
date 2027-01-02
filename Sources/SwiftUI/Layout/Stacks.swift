// Stacks, spacers and dividers.
import UIKit

/// Lays nodes out in a row or column, sharing the space as SwiftUI's stacks do: the least flexible views get their
/// share first, higher layout priorities before lower, and spacers take what's left.
struct StackAlgorithm {
    let axis: Axis
    let spacing: CGFloat?
    /// The cross-axis alignment's key.
    let alignment: AlignmentKey
    /// Lazy stacks fill the cross axis they're offered.
    var fillsCrossAxis = false

    static let defaultSpacing: CGFloat = 8

    private var cross: Axis { axis == .horizontal ? .vertical : .horizontal }

    private func main(_ size: CGSize) -> CGFloat { axis == .horizontal ? size.width : size.height }
    private func crossOf(_ size: CGSize) -> CGFloat { axis == .horizontal ? size.height : size.width }
    private func size(main: CGFloat, cross: CGFloat) -> CGSize {
        axis == .horizontal ? CGSize(width: main, height: cross) : CGSize(width: cross, height: main)
    }

    private func gap(_ items: [ViewNode]) -> CGFloat { spacing ?? StackAlgorithm.defaultSpacing }

    /// Each item's size, for `proposal`.
    @MainActor func sizes(_ proposal: ProposedViewSize, _ items: [ViewNode]) -> [CGSize] {
        let crossProposal = proposal[cross]
        let totalGap = gap(items) * CGFloat(max(0, items.count - 1))
        var result = [CGSize](repeating: .zero, count: items.count)
        guard let available = proposal[axis] else {
            for (i, item) in items.enumerated() {
                if let spacer = item.spacerMinLength {
                    result[i] = size(main: spacer ?? StackAlgorithm.defaultSpacing, cross: 0)
                } else {
                    result[i] = item.sizeThatFits(ProposedViewSize(axis: axis, main: nil, cross: crossProposal))
                }
            }
            return result
        }
        // How far each item can shrink and grow along the axis.
        var minimums = [CGFloat](repeating: 0, count: items.count)
        var maximums = [CGFloat](repeating: 0, count: items.count)
        for (i, item) in items.enumerated() {
            if let spacer = item.spacerMinLength {
                minimums[i] = spacer ?? StackAlgorithm.defaultSpacing
                maximums[i] = .infinity
            } else {
                minimums[i] = main(item.sizeThatFits(ProposedViewSize(axis: axis, main: 0, cross: crossProposal)))
                maximums[i] = main(item.sizeThatFits(ProposedViewSize(axis: axis, main: .infinity, cross: crossProposal)))
            }
        }
        var remaining = max(0, available - totalGap)
        let priorities = Set(items.map(\.layoutPriority)).sorted(by: >)
        for priority in priorities {
            let group = items.indices.filter { items[$0].layoutPriority == priority }
            let reservedBelow = items.indices.filter { items[$0].layoutPriority < priority }.reduce(0) { $0 + minimums[$1] }
            var space = max(0, remaining - reservedBelow)
            let ordered = group.sorted { (maximums[$0] - minimums[$0]) < (maximums[$1] - minimums[$1]) }
            var count = CGFloat(ordered.count)
            var used: CGFloat = 0
            for i in ordered {
                let share = max(0, space / count)
                if items[i].spacerMinLength != nil {
                    result[i] = size(main: max(minimums[i], share), cross: 0)
                } else {
                    result[i] = items[i].sizeThatFits(ProposedViewSize(axis: axis, main: share, cross: crossProposal))
                }
                let length = main(result[i])
                space -= length
                used += length
                count -= 1
            }
            remaining = max(0, remaining - used)
        }
        return result
    }

    /// Each item's offset across the stack, and the stack's cross length, for alignment.
    @MainActor private func crossOffsets(_ sizes: [CGSize], _ items: [ViewNode]) -> ([CGFloat], CGFloat) {
        let guides = zip(items, sizes).map { item, size in
            item.spacerMinLength != nil ? alignment.defaultValue(ViewDimensions(size: size)) : item.alignmentValue(alignment, size: size)
        }
        let maxGuide = guides.max() ?? 0
        let offsets = guides.map { maxGuide - $0 }
        let extent = zip(offsets, sizes).map { $0 + crossOf($1) }.max() ?? 0
        return (offsets, extent)
    }

    @MainActor func size(_ proposal: ProposedViewSize, _ items: [ViewNode]) -> CGSize {
        let sizes = sizes(proposal, items)
        let totalGap = gap(items) * CGFloat(max(0, items.count - 1))
        let length = sizes.reduce(0) { $0 + main($1) } + totalGap
        var crossLength = crossOffsets(sizes, items).1
        if fillsCrossAxis, let c = proposal[cross], c.isFinite { crossLength = max(crossLength, c) }
        return size(main: length, cross: crossLength)
    }

    /// - Parameter given: the proposal the stack was sized with; nil for its size.
    @MainActor func place(in rect: CGRect, _ items: [ViewNode], container: UIView, proposal given: ProposedViewSize? = nil) {
        let proposal = given?.placing(rect.size) ?? ProposedViewSize(rect.size)
        let sizes = sizes(proposal, items)
        let (offsets, extent) = crossOffsets(sizes, items)
        let crossRect = crossOf(rect.size)
        let shift = alignment.defaultValue(ViewDimensions(size: size(main: 0, cross: crossRect)))
            - alignment.defaultValue(ViewDimensions(size: size(main: 0, cross: extent)))
        var position = axis == .horizontal ? rect.minX : rect.minY
        let crossStart = (axis == .horizontal ? rect.minY : rect.minX) + shift
        for (i, item) in items.enumerated() {
            let itemSize = sizes[i]
            let origin = axis == .horizontal
                ? CGPoint(x: position, y: crossStart + offsets[i])
                : CGPoint(x: crossStart + offsets[i], y: position)
            // An item sized for its ideal length (the stack's was unspecified) is placed for it too.
            let itemProposal = ProposedViewSize(axis: axis, main: proposal[axis] == nil ? nil : main(itemSize), cross: proposal[cross])
            item.place(in: CGRect(origin: origin, size: itemSize), proposal: itemProposal, container: container)
            position += main(itemSize) + gap(items)
        }
    }

    @MainActor func baseline(_ items: [ViewNode], size: CGSize, last: Bool) -> CGFloat? {
        let sizes = sizes(ProposedViewSize(size), items)
        if axis == .horizontal {
            let (offsets, _) = crossOffsets(sizes, items)
            for i in (last ? Array(items.indices.reversed()) : Array(items.indices)) {
                if let b = last ? items[i].lastBaseline(size: sizes[i]) : items[i].firstBaseline(size: sizes[i]) { return offsets[i] + b }
            }
            return nil
        }
        var y: CGFloat = 0
        var positions: [CGFloat] = []
        for s in sizes { positions.append(y); y += s.height + gap(items) }
        for i in (last ? Array(items.indices.reversed()) : Array(items.indices)) {
            if let b = last ? items[i].lastBaseline(size: sizes[i]) : items[i].firstBaseline(size: sizes[i]) { return positions[i] + b }
        }
        return nil
    }
}

/// A layout that stacks subviews in a row.
public struct HStackLayout: Layout {
    public var alignment: VerticalAlignment
    public var spacing: CGFloat?

    public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }

    public static var layoutProperties: LayoutProperties {
        var properties = LayoutProperties()
        properties.stackOrientation = .horizontal
        return properties
    }

    var algorithm: StackAlgorithm { StackAlgorithm(axis: .horizontal, spacing: spacing, alignment: alignment.key) }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        MainActor.assumeIsolated { algorithm.size(proposal, subviews.map(\.node)) }
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        MainActor.assumeIsolated {
            guard let container = subviews.first?.context?.container else { return }
            algorithm.place(in: bounds, subviews.map(\.node), container: container, proposal: proposal)
        }
    }
}

/// A layout that stacks subviews in a column.
public struct VStackLayout: Layout {
    public var alignment: HorizontalAlignment
    public var spacing: CGFloat?

    public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }

    public static var layoutProperties: LayoutProperties {
        var properties = LayoutProperties()
        properties.stackOrientation = .vertical
        return properties
    }

    var algorithm: StackAlgorithm { StackAlgorithm(axis: .vertical, spacing: spacing, alignment: alignment.key) }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        MainActor.assumeIsolated { algorithm.size(proposal, subviews.map(\.node)) }
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        MainActor.assumeIsolated {
            guard let container = subviews.first?.context?.container else { return }
            algorithm.place(in: bounds, subviews.map(\.node), container: container, proposal: proposal)
        }
    }
}

/// A layout that puts subviews on top of each other, aligned.
public struct ZStackLayout: Layout {
    public var alignment: Alignment

    public init(alignment: Alignment = .center) { self.alignment = alignment }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        MainActor.assumeIsolated { ZStackAlgorithm(alignment: alignment).size(proposal, subviews.map(\.node)) }
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        MainActor.assumeIsolated {
            guard let container = subviews.first?.context?.container else { return }
            ZStackAlgorithm(alignment: alignment).place(in: bounds, subviews.map(\.node), container: container)
        }
    }
}

struct ZStackAlgorithm {
    let alignment: Alignment

    @MainActor private func frames(_ proposal: ProposedViewSize, _ items: [ViewNode]) -> ([CGRect], CGSize) {
        let sizes = items.map { $0.sizeThatFits(proposal) }
        let hGuides = zip(items, sizes).map { $0.alignmentValue(alignment.horizontal.key, size: $1) }
        let vGuides = zip(items, sizes).map { $0.alignmentValue(alignment.vertical.key, size: $1) }
        let maxH = hGuides.max() ?? 0, maxV = vGuides.max() ?? 0
        var frames: [CGRect] = []
        var extent = CGSize.zero
        for i in items.indices {
            let frame = CGRect(x: maxH - hGuides[i], y: maxV - vGuides[i], width: sizes[i].width, height: sizes[i].height)
            frames.append(frame)
            extent.width = max(extent.width, frame.maxX)
            extent.height = max(extent.height, frame.maxY)
        }
        return (frames, extent)
    }

    @MainActor func size(_ proposal: ProposedViewSize, _ items: [ViewNode]) -> CGSize { frames(proposal, items).1 }

    @MainActor func place(in rect: CGRect, _ items: [ViewNode], container: UIView) {
        let proposal = ProposedViewSize(rect.size)
        let (frames, extent) = frames(proposal, items)
        let dx = alignment.horizontal.key.defaultValue(ViewDimensions(size: rect.size)) - alignment.horizontal.key.defaultValue(ViewDimensions(size: extent))
        let dy = alignment.vertical.key.defaultValue(ViewDimensions(size: rect.size)) - alignment.vertical.key.defaultValue(ViewDimensions(size: extent))
        for (item, frame) in zip(items, frames) {
            item.place(in: frame.offsetBy(dx: rect.minX + dx, dy: rect.minY + dy), proposal: proposal, container: container)
        }
    }
}

/// A stack's view and node.
@MainActor final class StackNode: SingleChildNode {
    var algorithm = StackAlgorithm(axis: .vertical, spacing: nil, alignment: HorizontalAlignment.center.key)
    var zAlignment: Alignment?

    override func update(_ view: any View) {
        let stack = view as! any _StackView
        algorithm = stack.algorithm
        zAlignment = stack.zAlignment
        child = reconcile(child, with: stack.anyContent)
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize {
        let items = child?.layoutItems ?? []
        if let zAlignment { return ZStackAlgorithm(alignment: zAlignment).size(proposal, items) }
        return algorithm.size(proposal, items)
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        let items = child?.layoutItems ?? []
        if let zAlignment { return ZStackAlgorithm(alignment: zAlignment).place(in: rect, items, container: container) }
        algorithm.place(in: rect, items, container: container, proposal: proposal)
    }

    override var layoutPriority: Double { 0 }
    override var spacerMinLength: CGFloat?? { nil }
    override func explicitAlignment(_ key: AlignmentKey, size: CGSize) -> CGFloat? { nil }
    override func layoutValue(_ key: ObjectIdentifier) -> Any? { nil }

    override func firstBaseline(size: CGSize) -> CGFloat? {
        guard zAlignment == nil else { return nil }
        return algorithm.baseline(child?.layoutItems ?? [], size: size, last: false)
    }

    override func lastBaseline(size: CGSize) -> CGFloat? {
        guard zAlignment == nil else { return nil }
        return algorithm.baseline(child?.layoutItems ?? [], size: size, last: true)
    }
}

protocol _StackView {
    var algorithm: StackAlgorithm { get }
    var zAlignment: Alignment? { get }
    var anyContent: any View { get }
}

/// Views in a row.
public struct HStack<Content: View>: View, _PrimitiveView, _StackView {
    let alignment: VerticalAlignment
    let spacing: CGFloat?
    let content: Content

    public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.spacing = spacing
        self.content = content()
    }

    public typealias Body = Never
    func _makeNode() -> ViewNode { StackNode() }
    var algorithm: StackAlgorithm { StackAlgorithm(axis: .horizontal, spacing: spacing, alignment: alignment.key) }
    var zAlignment: Alignment? { nil }
    var anyContent: any View { content }
}

/// Views in a column.
public struct VStack<Content: View>: View, _PrimitiveView, _StackView {
    let alignment: HorizontalAlignment
    let spacing: CGFloat?
    let content: Content

    public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.spacing = spacing
        self.content = content()
    }

    public typealias Body = Never
    func _makeNode() -> ViewNode { StackNode() }
    var algorithm: StackAlgorithm { StackAlgorithm(axis: .vertical, spacing: spacing, alignment: alignment.key) }
    var zAlignment: Alignment? { nil }
    var anyContent: any View { content }
}

/// Views on top of each other, the first at the back.
public struct ZStack<Content: View>: View, _PrimitiveView, _StackView {
    let alignment: Alignment
    let content: Content

    public init(alignment: Alignment = .center, @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.content = content()
    }

    public typealias Body = Never
    func _makeNode() -> ViewNode { StackNode() }
    var algorithm: StackAlgorithm { StackAlgorithm(axis: .vertical, spacing: nil, alignment: alignment.horizontal.key) }
    var zAlignment: Alignment? { alignment }
    var anyContent: any View { content }
}

/// A column that fills the width it's offered. AndroidKit makes all its views at once, not as they scroll into
/// view.
public struct LazyVStack<Content: View>: View, _PrimitiveView, _StackView {
    let alignment: HorizontalAlignment
    let spacing: CGFloat?
    let content: Content

    public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil,
                pinnedViews: PinnedScrollableViews = .init(), @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.spacing = spacing
        self.content = content()
    }

    public typealias Body = Never
    func _makeNode() -> ViewNode { StackNode() }
    var algorithm: StackAlgorithm {
        var algorithm = StackAlgorithm(axis: .vertical, spacing: spacing, alignment: alignment.key)
        algorithm.fillsCrossAxis = true
        return algorithm
    }
    var zAlignment: Alignment? { nil }
    var anyContent: any View { content }
}

/// A row that fills the height it's offered. AndroidKit makes all its views at once.
public struct LazyHStack<Content: View>: View, _PrimitiveView, _StackView {
    let alignment: VerticalAlignment
    let spacing: CGFloat?
    let content: Content

    public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil,
                pinnedViews: PinnedScrollableViews = .init(), @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.spacing = spacing
        self.content = content()
    }

    public typealias Body = Never
    func _makeNode() -> ViewNode { StackNode() }
    var algorithm: StackAlgorithm {
        var algorithm = StackAlgorithm(axis: .horizontal, spacing: spacing, alignment: alignment.key)
        algorithm.fillsCrossAxis = true
        return algorithm
    }
    var zAlignment: Alignment? { nil }
    var anyContent: any View { content }
}

/// Section headers and footers a lazy stack pins while scrolling. AndroidKit doesn't pin them.
public struct PinnedScrollableViews: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let sectionHeaders = PinnedScrollableViews(rawValue: 1)
    public static let sectionFooters = PinnedScrollableViews(rawValue: 2)
}

/// Empty space that grows along its stack's axis, pushing the other views apart.
public struct Spacer: View, _PrimitiveView {
    public var minLength: CGFloat?

    public init(minLength: CGFloat? = nil) { self.minLength = minLength }

    public typealias Body = Never
    func _makeNode() -> ViewNode { SpacerNode() }
}

@MainActor final class SpacerNode: ViewNode {
    var minLength: CGFloat?

    override func update(_ view: any View) { minLength = (view as! Spacer).minLength }

    override var spacerMinLength: CGFloat?? { .some(minLength) }

    override func measure(_ proposal: ProposedViewSize) -> CGSize {
        let length = minLength ?? StackAlgorithm.defaultSpacing
        return CGSize(width: max(length, proposal.width.map { $0.isFinite ? $0 : length } ?? length),
                      height: max(length, proposal.height.map { $0.isFinite ? $0 : length } ?? length))
    }
}
