// LazyVGrid, LazyHGrid, Grid and GridRow, and ViewThatFits.
import UIKit

/// A column of a vertical grid, or a row of a horizontal one.
public struct GridItem: Sendable {
    public enum Size: Sendable {
        case fixed(CGFloat)
        case flexible(minimum: CGFloat = 10, maximum: CGFloat = .infinity)
        case adaptive(minimum: CGFloat, maximum: CGFloat = .infinity)
    }

    public var size: Size
    public var spacing: CGFloat?
    public var alignment: Alignment?

    public init(_ size: Size = .flexible(), spacing: CGFloat? = nil, alignment: Alignment? = nil) {
        self.size = size
        self.spacing = spacing
        self.alignment = alignment
    }
}

/// The lengths of a lazy grid's tracks along `available`: fixed ones first, then flexible ones share what's left,
/// and an adaptive one becomes as many tracks as fit.
func gridTracks(_ items: [GridItem], available: CGFloat) -> [(length: CGFloat, spacing: CGFloat, alignment: Alignment?)] {
    var tracks: [(item: GridItem, length: CGFloat?)] = []
    var fixed: CGFloat = 0
    var flexibleCount = 0
    let gaps = items.dropLast().reduce(CGFloat(0)) { $0 + ($1.spacing ?? StackAlgorithm.defaultSpacing) }
    for item in items {
        switch item.size {
        case .fixed(let length):
            tracks.append((item, length))
            fixed += length
        case .flexible, .adaptive:
            tracks.append((item, nil))
            flexibleCount += 1
        }
    }
    var remaining = max(0, available - fixed - gaps)
    var result: [(CGFloat, CGFloat, Alignment?)] = []
    var left = flexibleCount
    for (item, length) in tracks {
        let spacing = item.spacing ?? StackAlgorithm.defaultSpacing
        if let length {
            result.append((length, spacing, item.alignment))
            continue
        }
        let share = left > 0 ? remaining / CGFloat(left) : 0
        left -= 1
        switch item.size {
        case .flexible(let minimum, let maximum):
            let length = min(max(share, minimum), maximum)
            remaining -= length
            result.append((length, spacing, item.alignment))
        case .adaptive(let minimum, let maximum):
            let count = max(1, Int((share + spacing) / (minimum + spacing)))
            let length = min(maximum, (share - spacing * CGFloat(count - 1)) / CGFloat(count))
            remaining -= share
            for _ in 0..<count { result.append((max(0, length), spacing, item.alignment)) }
        case .fixed: break
        }
    }
    return result
}

protocol _LazyGridProtocol {
    var anyContent: any View { get }
    var gridItems: [GridItem] { get }
    var isVertical: Bool { get }
    var lineSpacing: CGFloat? { get }
    var gridAlignment: Alignment { get }
}

/// A grid that grows down, its columns described by grid items. AndroidKit makes all the cells at once.
public struct LazyVGrid<Content: View>: View, _PrimitiveView, _LazyGridProtocol {
    let columns: [GridItem]
    let alignment: HorizontalAlignment
    let spacing: CGFloat?
    let content: Content
    public typealias Body = Never
    func _makeNode() -> ViewNode { LazyGridNode() }

    public init(columns: [GridItem], alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil,
                pinnedViews: PinnedScrollableViews = .init(), @ViewBuilder content: () -> Content) {
        self.columns = columns
        self.alignment = alignment
        self.spacing = spacing
        self.content = content()
    }

    var anyContent: any View { content }
    var gridItems: [GridItem] { columns }
    var isVertical: Bool { true }
    var lineSpacing: CGFloat? { spacing }
    var gridAlignment: Alignment { Alignment(horizontal: alignment, vertical: .center) }
}

/// A grid that grows sideways, its rows described by grid items.
public struct LazyHGrid<Content: View>: View, _PrimitiveView, _LazyGridProtocol {
    let rows: [GridItem]
    let alignment: VerticalAlignment
    let spacing: CGFloat?
    let content: Content
    public typealias Body = Never
    func _makeNode() -> ViewNode { LazyGridNode() }

    public init(rows: [GridItem], alignment: VerticalAlignment = .center, spacing: CGFloat? = nil,
                pinnedViews: PinnedScrollableViews = .init(), @ViewBuilder content: () -> Content) {
        self.rows = rows
        self.alignment = alignment
        self.spacing = spacing
        self.content = content()
    }

    var anyContent: any View { content }
    var gridItems: [GridItem] { rows }
    var isVertical: Bool { false }
    var lineSpacing: CGFloat? { spacing }
    var gridAlignment: Alignment { Alignment(horizontal: .center, vertical: alignment) }
}

@MainActor final class LazyGridNode: SingleChildNode {
    private var grid: (any _LazyGridProtocol)?

    override func update(_ view: any View) {
        let grid = view as! any _LazyGridProtocol
        self.grid = grid
        child = reconcile(child, with: grid.anyContent)
    }

    /// The tracks, each line's length and the cells' frames, for a grid as long across as `across`.
    private func layout(across: CGFloat) -> (frames: [CGRect], size: CGSize) {
        guard let grid else { return ([], .zero) }
        let vertical = grid.isVertical
        let tracks = gridTracks(grid.gridItems, available: across)
        guard !tracks.isEmpty else { return ([], .zero) }
        let items = child?.layoutItems ?? []
        let lineGap = grid.lineSpacing ?? StackAlgorithm.defaultSpacing
        var frames: [CGRect] = []
        var along: CGFloat = 0
        var index = 0
        let usedAcross = tracks.reduce(CGFloat(0)) { $0 + $1.length } + tracks.dropLast().reduce(CGFloat(0)) { $0 + $1.spacing }
        while index < items.count {
            let line = Array(items[index..<min(items.count, index + tracks.count)])
            let sizes = zip(line, tracks).map { item, track in
                item.sizeThatFits(vertical ? ProposedViewSize(width: track.length, height: nil) : ProposedViewSize(width: nil, height: track.length))
            }
            let lineLength = sizes.map { vertical ? $0.height : $0.width }.max() ?? 0
            var offset: CGFloat = 0
            for (i, size) in sizes.enumerated() {
                let track = tracks[i]
                let cell = vertical ? CGRect(x: offset, y: along, width: track.length, height: lineLength)
                                    : CGRect(x: along, y: offset, width: lineLength, height: track.length)
                let alignment = track.alignment ?? .center
                let origin = line[i].aligned(size, in: cell, alignment: alignment)
                frames.append(CGRect(origin: origin, size: size))
                offset += track.length + track.spacing
            }
            along += lineLength + lineGap
            index += tracks.count
        }
        along = max(0, along - lineGap)
        return (frames, vertical ? CGSize(width: usedAcross, height: along) : CGSize(width: along, height: usedAcross))
    }

    private func across(_ proposal: ProposedViewSize) -> CGFloat {
        guard let grid else { return 0 }
        let value = grid.isVertical ? proposal.width : proposal.height
        if let value, value.isFinite { return value }
        // Without a length, flexible tracks take their minimum.
        return grid.gridItems.reduce(CGFloat(0)) { total, item in
            switch item.size {
            case .fixed(let length): total + length + (item.spacing ?? StackAlgorithm.defaultSpacing)
            case .flexible(let minimum, _), .adaptive(let minimum, _): total + minimum + (item.spacing ?? StackAlgorithm.defaultSpacing)
            }
        }
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize {
        guard let grid else { return .zero }
        let across = across(proposal)
        let size = layout(across: across).size
        return grid.isVertical ? CGSize(width: max(size.width, proposal.width.map { $0.isFinite ? $0 : size.width } ?? size.width), height: size.height)
                               : CGSize(width: size.width, height: max(size.height, proposal.height.map { $0.isFinite ? $0 : size.height } ?? size.height))
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        guard let grid else { return }
        let result = layout(across: grid.isVertical ? rect.width : rect.height)
        // The tracks are centered (or aligned) across the grid's frame.
        let extra = grid.isVertical ? rect.width - result.size.width : rect.height - result.size.height
        let shift: CGFloat
        if grid.isVertical {
            shift = grid.gridAlignment.horizontal == .leading ? 0 : grid.gridAlignment.horizontal == .trailing ? extra : extra / 2
        } else {
            shift = grid.gridAlignment.vertical == .top ? 0 : grid.gridAlignment.vertical == .bottom ? extra : extra / 2
        }
        for (item, frame) in zip(child?.layoutItems ?? [], result.frames) {
            let moved = frame.offsetBy(dx: rect.minX + (grid.isVertical ? shift : 0), dy: rect.minY + (grid.isVertical ? 0 : shift))
            item.place(in: moved, proposal: ProposedViewSize(frame.size), container: container)
        }
    }

    override var layoutPriority: Double { 0 }
    override var spacerMinLength: CGFloat?? { nil }
    override func layoutValue(_ key: ObjectIdentifier) -> Any? { nil }
    override func firstBaseline(size: CGSize) -> CGFloat? { nil }
}

// MARK: Grid

/// A grid whose rows are `GridRow`s, with columns as wide as their widest cell. Other views span all the columns.
public struct Grid<Content: View>: View, _PrimitiveView {
    let alignment: Alignment
    let horizontalSpacing: CGFloat?
    let verticalSpacing: CGFloat?
    let content: Content
    public typealias Body = Never
    func _makeNode() -> ViewNode { GridNode() }

    public init(alignment: Alignment = .center, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
        self.content = content()
    }
}

/// A row of a `Grid`.
public struct GridRow<Content: View>: View, _PrimitiveView {
    let alignment: VerticalAlignment?
    let content: Content
    public typealias Body = Never
    func _makeNode() -> ViewNode { GridRowNode() }

    public init(alignment: VerticalAlignment? = nil, @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.content = content()
    }
}

protocol _GridProtocol {
    var anyContent: any View { get }
    var gridAlignment: Alignment { get }
    var spacing: (CGFloat?, CGFloat?) { get }
}

extension Grid: _GridProtocol {
    var anyContent: any View { content }
    var gridAlignment: Alignment { alignment }
    var spacing: (CGFloat?, CGFloat?) { (horizontalSpacing, verticalSpacing) }
}

protocol _GridRowProtocol {
    var anyContent: any View { get }
    var rowAlignment: VerticalAlignment? { get }
}

extension GridRow: _GridRowProtocol {
    var anyContent: any View { content }
    var rowAlignment: VerticalAlignment? { alignment }
}

@MainActor final class GridRowNode: SingleChildNode {
    var alignment: VerticalAlignment?

    override func update(_ view: any View) {
        let row = view as! any _GridRowProtocol
        alignment = row.rowAlignment
        child = reconcile(child, with: row.anyContent)
    }

    var cells: [ViewNode] { child?.layoutItems ?? [] }

    override func layoutValue(_ key: ObjectIdentifier) -> Any? { nil }
}

enum _GridCellColumnsKey: LayoutValueKey { static let defaultValue = 1 }

extension View {
    /// How many columns of a grid this cell spans.
    public func gridCellColumns(_ count: Int) -> some View {
        modifier(_LayoutValueModifier(key: ObjectIdentifier(_GridCellColumnsKey.self), value: count))
    }

    public func gridColumnAlignment(_ guide: HorizontalAlignment) -> some View { self }
    public func gridCellAnchor(_ anchor: UnitPoint) -> some View { self }
    public func gridCellUnsizedAxes(_ axes: Axis.Set) -> some View { self }
}

@MainActor final class GridNode: SingleChildNode {
    private var grid: (any _GridProtocol)?

    override func update(_ view: any View) {
        let grid = view as! any _GridProtocol
        self.grid = grid
        child = reconcile(child, with: grid.anyContent)
    }

    private enum Row {
        case cells(GridRowNode, [ViewNode])
        case spanning(ViewNode)
    }

    private var rows: [Row] {
        (child?.layoutItems ?? []).map { item in
            if let row = item as? GridRowNode { return .cells(row, row.cells) }
            return .spanning(item)
        }
    }

    private func span(_ cell: ViewNode) -> Int { max(1, (cell.layoutValue(ObjectIdentifier(_GridCellColumnsKey.self)) as? Int) ?? 1) }

    private var hGap: CGFloat { grid?.spacing.0 ?? StackAlgorithm.defaultSpacing }
    private var vGap: CGFloat { grid?.spacing.1 ?? StackAlgorithm.defaultSpacing }

    /// Column widths for a grid offered `width`: each column's widest cell, with flexible columns sharing what's left.
    private func columns(_ width: CGFloat?) -> [CGFloat] {
        var widths: [CGFloat] = []
        var flexible: Set<Int> = []
        for case .cells(_, let cells) in rows {
            var column = 0
            for cell in cells {
                let span = span(cell)
                while widths.count < column + span { widths.append(0) }
                if span == 1 {
                    let ideal = cell.sizeThatFits(.unspecified).width
                    widths[column] = max(widths[column], ideal)
                    if cell.sizeThatFits(ProposedViewSize(width: .infinity, height: nil)).width > ideal + 0.5 { flexible.insert(column) }
                }
                column += span
            }
        }
        guard let width, width.isFinite, !widths.isEmpty else { return widths }
        let used = widths.reduce(0, +) + hGap * CGFloat(widths.count - 1)
        let extra = width - used
        if extra > 0, !flexible.isEmpty {
            for column in flexible { widths[column] += extra / CGFloat(flexible.count) }
        } else if extra < 0 {
            // Too wide: shrink every column in proportion.
            let scale = max(0, (width - hGap * CGFloat(widths.count - 1)) / max(1, widths.reduce(0, +)))
            widths = widths.map { $0 * scale }
        }
        return widths
    }

    private func cellWidth(_ widths: [CGFloat], from column: Int, span: Int) -> CGFloat {
        let end = min(widths.count, column + span)
        guard column < end else { return 0 }
        return widths[column..<end].reduce(0, +) + hGap * CGFloat(end - column - 1)
    }

    private func layout(_ width: CGFloat?) -> (frames: [(ViewNode, CGRect, CGRect)], size: CGSize) {
        let widths = columns(width)
        let total = widths.isEmpty ? 0 : widths.reduce(0, +) + hGap * CGFloat(widths.count - 1)
        let alignment = grid?.gridAlignment ?? .center
        var y: CGFloat = 0
        var frames: [(ViewNode, CGRect, CGRect)] = []
        var maxWidth = total
        for row in rows {
            switch row {
            case .cells(let rowNode, let cells):
                var column = 0
                var sized: [(ViewNode, CGSize, CGRect)] = []
                var height: CGFloat = 0
                var x: CGFloat = 0
                for cell in cells {
                    let span = span(cell)
                    let w = cellWidth(widths, from: column, span: span)
                    let size = cell.sizeThatFits(ProposedViewSize(width: w, height: nil))
                    height = max(height, size.height)
                    sized.append((cell, size, CGRect(x: x, y: 0, width: w, height: 0)))
                    x += w + hGap
                    column += span
                }
                let cellAlignment = Alignment(horizontal: alignment.horizontal, vertical: rowNode.alignment ?? alignment.vertical)
                for (cell, size, slot) in sized {
                    let bounds = CGRect(x: slot.minX, y: y, width: slot.width, height: height)
                    let origin = cell.aligned(size, in: bounds, alignment: cellAlignment)
                    frames.append((cell, CGRect(origin: origin, size: size), bounds))
                }
                y += height + vGap
            case .spanning(let node):
                let size = node.sizeThatFits(ProposedViewSize(width: width ?? (total > 0 ? total : nil), height: nil))
                maxWidth = max(maxWidth, total > 0 ? total : size.width)
                let bounds = CGRect(x: 0, y: y, width: max(total, size.width), height: size.height)
                let origin = node.aligned(size, in: bounds, alignment: alignment)
                frames.append((node, CGRect(origin: origin, size: size), bounds))
                y += size.height + vGap
            }
        }
        return (frames, CGSize(width: maxWidth, height: max(0, y - vGap)))
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize { layout(proposal.width).size }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        for (node, frame, _) in layout(rect.width).frames {
            node.place(in: frame.offsetBy(dx: rect.minX, dy: rect.minY), proposal: ProposedViewSize(frame.size), container: container)
        }
    }

    override var layoutPriority: Double { 0 }
    override var spacerMinLength: CGFloat?? { nil }
    override func layoutValue(_ key: ObjectIdentifier) -> Any? { nil }
    override func firstBaseline(size: CGSize) -> CGFloat? { nil }
}

// MARK: ViewThatFits

/// The first of its views that fits the space offered, along the axes given; the last one if none fits.
public struct ViewThatFits<Content: View>: View, _PrimitiveView {
    let axes: Axis.Set
    let content: Content
    public typealias Body = Never
    func _makeNode() -> ViewNode { ViewThatFitsNode() }

    public init(in axes: Axis.Set = [.horizontal, .vertical], @ViewBuilder content: () -> Content) {
        self.axes = axes
        self.content = content()
    }
}

protocol _ViewThatFitsProtocol {
    var anyContent: any View { get }
    var fitAxes: Axis.Set { get }
}

extension ViewThatFits: _ViewThatFitsProtocol {
    var anyContent: any View { content }
    var fitAxes: Axis.Set { axes }
}

@MainActor final class ViewThatFitsNode: SingleChildNode {
    private var axes: Axis.Set = [.horizontal, .vertical]
    private var shown: ViewNode?

    override func update(_ view: any View) {
        let fits = view as! any _ViewThatFitsProtocol
        axes = fits.fitAxes
        child = reconcile(child, with: fits.anyContent)
    }

    private func choice(_ proposal: ProposedViewSize) -> ViewNode? {
        let items = child?.layoutItems ?? []
        for item in items {
            // A view fits if its ideal size along each axis is within what's offered.
            let ideal = item.sizeThatFits(ProposedViewSize(width: axes.contains(.horizontal) ? nil : proposal.width,
                                                           height: axes.contains(.vertical) ? nil : proposal.height))
            let fitsWidth = !axes.contains(.horizontal) || proposal.width.map { ideal.width <= $0 + 0.5 } ?? true
            let fitsHeight = !axes.contains(.vertical) || proposal.height.map { ideal.height <= $0 + 0.5 } ?? true
            if fitsWidth, fitsHeight { return item }
        }
        return items.last
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize { choice(proposal)?.sizeThatFits(proposal) ?? .zero }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        let chosen = choice(proposal)
        for item in child?.layoutItems ?? [] where item !== chosen { item.removeViewsInside() }
        chosen?.place(in: rect, proposal: proposal, container: container)
    }

    override func layoutValue(_ key: ObjectIdentifier) -> Any? { nil }
}

extension ViewNode {
    /// Takes the views of this node and those inside out of their containers, keeping the nodes.
    func removeViewsInside() {
        removeViews()
        for child in children { child.removeViewsInside() }
    }
}
