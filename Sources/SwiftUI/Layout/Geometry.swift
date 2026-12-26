// Layout's value types: proposals, edges, insets, alignment, unit points and angles.
import CoreGraphics
import Foundation

/// The size a parent offers a view. A nil dimension asks for the view's ideal size in it; zero for its smallest,
/// infinity for its largest.
public struct ProposedViewSize: Hashable, Sendable {
    public var width: CGFloat?
    public var height: CGFloat?

    public static let zero = ProposedViewSize(width: 0, height: 0)
    public static let infinity = ProposedViewSize(width: .infinity, height: .infinity)
    public static let unspecified = ProposedViewSize(width: nil, height: nil)

    public init(width: CGFloat?, height: CGFloat?) {
        self.width = width
        self.height = height
    }

    public init(_ size: CGSize) {
        width = size.width
        height = size.height
    }

    /// The proposal with nil dimensions replaced, 10 points by default, as shapes and colors use.
    public func replacingUnspecifiedDimensions(by size: CGSize = CGSize(width: 10, height: 10)) -> CGSize {
        CGSize(width: width ?? size.width, height: height ?? size.height)
    }

    subscript(axis: Axis) -> CGFloat? {
        get { axis == .horizontal ? width : height }
        set { if axis == .horizontal { width = newValue } else { height = newValue } }
    }

    init(axis: Axis, main: CGFloat?, cross: CGFloat?) {
        if axis == .horizontal { self.init(width: main, height: cross) } else { self.init(width: cross, height: main) }
    }

    /// What a view placed at `size`, after being sized for this proposal, proposes to its content: `size`, except
    /// along the dimensions this proposal leaves unspecified. As in SwiftUI, a view sized for its ideal height (in
    /// a vertical scroll view) places its content at their ideal heights too, rather than sharing its height
    /// among them again, which would let a flexible view take space from the others.
    func placing(_ size: CGSize) -> ProposedViewSize {
        ProposedViewSize(width: width == nil ? nil : size.width, height: height == nil ? nil : size.height)
    }
}

/// A horizontal or vertical direction.
public enum Axis: Int8, CaseIterable, Sendable {
    case horizontal, vertical

    /// A set of axes.
    public struct Set: OptionSet, Sendable {
        public let rawValue: Int8
        public init(rawValue: Int8) { self.rawValue = rawValue }
        public static let horizontal = Set(rawValue: 1)
        public static let vertical = Set(rawValue: 2)
    }
}

/// One of a rectangle's sides.
public enum Edge: Int8, CaseIterable, Sendable {
    case top, leading, bottom, trailing

    /// A set of sides.
    public struct Set: OptionSet, Sendable {
        public let rawValue: Int8
        public init(rawValue: Int8) { self.rawValue = rawValue }
        public init(_ edge: Edge) { self.init(rawValue: 1 << edge.rawValue) }
        public static let top = Set(.top)
        public static let leading = Set(.leading)
        public static let bottom = Set(.bottom)
        public static let trailing = Set(.trailing)
        public static let all: Set = [.top, .leading, .bottom, .trailing]
        public static let horizontal: Set = [.leading, .trailing]
        public static let vertical: Set = [.top, .bottom]
    }
}

/// A horizontal side.
public enum HorizontalEdge: Int8, CaseIterable, Sendable {
    case leading, trailing
}

/// A vertical side.
public enum VerticalEdge: Int8, CaseIterable, Sendable {
    case top, bottom
}

/// Distances in from each side, with leading and trailing rather than left and right.
public struct EdgeInsets: Equatable, Sendable {
    public var top: CGFloat
    public var leading: CGFloat
    public var bottom: CGFloat
    public var trailing: CGFloat

    public init(top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) {
        self.top = top
        self.leading = leading
        self.bottom = bottom
        self.trailing = trailing
    }

    public init() { self.init(top: 0, leading: 0, bottom: 0, trailing: 0) }

    init(_ edges: Edge.Set, _ length: CGFloat) {
        self.init(top: edges.contains(.top) ? length : 0, leading: edges.contains(.leading) ? length : 0,
                  bottom: edges.contains(.bottom) ? length : 0, trailing: edges.contains(.trailing) ? length : 0)
    }

    var horizontal: CGFloat { leading + trailing }
    var vertical: CGFloat { top + bottom }
}

/// A point in a view's bounds as fractions of its size: (0, 0) is the top leading corner.
public struct UnitPoint: Hashable, Sendable {
    public var x: CGFloat
    public var y: CGFloat

    public init() { self.init(x: 0, y: 0) }
    public init(x: CGFloat, y: CGFloat) {
        self.x = x
        self.y = y
    }

    public static let zero = UnitPoint(x: 0, y: 0)
    public static let center = UnitPoint(x: 0.5, y: 0.5)
    public static let leading = UnitPoint(x: 0, y: 0.5)
    public static let trailing = UnitPoint(x: 1, y: 0.5)
    public static let top = UnitPoint(x: 0.5, y: 0)
    public static let bottom = UnitPoint(x: 0.5, y: 1)
    public static let topLeading = UnitPoint(x: 0, y: 0)
    public static let topTrailing = UnitPoint(x: 1, y: 0)
    public static let bottomLeading = UnitPoint(x: 0, y: 1)
    public static let bottomTrailing = UnitPoint(x: 1, y: 1)
}

/// An angle, in radians or degrees.
public struct Angle: Hashable, Comparable, Sendable {
    public var radians: Double
    public var degrees: Double {
        get { radians * 180 / .pi }
        set { radians = newValue * .pi / 180 }
    }

    public init() { radians = 0 }
    public init(radians: Double) { self.radians = radians }
    public init(degrees: Double) { radians = degrees * .pi / 180 }

    public static let zero = Angle()
    public static func radians(_ radians: Double) -> Angle { Angle(radians: radians) }
    public static func degrees(_ degrees: Double) -> Angle { Angle(degrees: degrees) }
    public static func < (lhs: Angle, rhs: Angle) -> Bool { lhs.radians < rhs.radians }
}

// MARK: Alignment

/// What an alignment guide computes: a position in a view of a given size.
public protocol AlignmentID {
    /// The guide's position when the view doesn't set it.
    static func defaultValue(in context: ViewDimensions) -> CGFloat
}

/// A view's size and alignment guides, for alignment guides that depend on them.
public struct ViewDimensions: Equatable {
    public let width: CGFloat
    public let height: CGFloat
    let guides: (AlignmentKey) -> CGFloat?

    init(size: CGSize, guides: @escaping (AlignmentKey) -> CGFloat? = { _ in nil }) {
        width = size.width
        height = size.height
        self.guides = guides
    }

    public subscript(guide: HorizontalAlignment) -> CGFloat { guides(guide.key) ?? guide.key.defaultValue(self) }
    public subscript(guide: VerticalAlignment) -> CGFloat { guides(guide.key) ?? guide.key.defaultValue(self) }
    public subscript(explicit guide: HorizontalAlignment) -> CGFloat? { guides(guide.key) }
    public subscript(explicit guide: VerticalAlignment) -> CGFloat? { guides(guide.key) }

    public static func == (lhs: ViewDimensions, rhs: ViewDimensions) -> Bool {
        lhs.width == rhs.width && lhs.height == rhs.height
    }
}

/// Identifies an alignment guide.
struct AlignmentKey: Hashable, Sendable {
    let id: ObjectIdentifier
    let axis: Axis
    /// A metatype holds no state, so sharing it is safe though `AlignmentID` isn't `Sendable`, as on iOS.
    nonisolated(unsafe) let type: any AlignmentID.Type

    init(_ type: any AlignmentID.Type, axis: Axis) {
        id = ObjectIdentifier(type)
        self.axis = axis
        self.type = type
    }

    func defaultValue(_ dimensions: ViewDimensions) -> CGFloat { type.defaultValue(in: dimensions) }

    static func == (lhs: AlignmentKey, rhs: AlignmentKey) -> Bool { lhs.id == rhs.id && lhs.axis == rhs.axis }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// How views line up across a vertical stack: along a horizontal position.
public struct HorizontalAlignment: Equatable, Sendable {
    let key: AlignmentKey

    public init(_ id: any AlignmentID.Type) { key = AlignmentKey(id, axis: .horizontal) }

    enum Leading: AlignmentID { static func defaultValue(in d: ViewDimensions) -> CGFloat { 0 } }
    enum Center: AlignmentID { static func defaultValue(in d: ViewDimensions) -> CGFloat { d.width / 2 } }
    enum Trailing: AlignmentID { static func defaultValue(in d: ViewDimensions) -> CGFloat { d.width } }

    public static let leading = HorizontalAlignment(Leading.self)
    public static let center = HorizontalAlignment(Center.self)
    public static let trailing = HorizontalAlignment(Trailing.self)
    public static let listRowSeparatorLeading = HorizontalAlignment(Leading.self)
    public static let listRowSeparatorTrailing = HorizontalAlignment(Trailing.self)

    public static func == (lhs: HorizontalAlignment, rhs: HorizontalAlignment) -> Bool { lhs.key == rhs.key }
}

/// How views line up across a horizontal stack: along a vertical position.
public struct VerticalAlignment: Equatable, Sendable {
    let key: AlignmentKey

    public init(_ id: any AlignmentID.Type) { key = AlignmentKey(id, axis: .vertical) }

    enum Top: AlignmentID { static func defaultValue(in d: ViewDimensions) -> CGFloat { 0 } }
    enum Center: AlignmentID { static func defaultValue(in d: ViewDimensions) -> CGFloat { d.height / 2 } }
    enum Bottom: AlignmentID { static func defaultValue(in d: ViewDimensions) -> CGFloat { d.height } }
    enum FirstTextBaseline: AlignmentID { static func defaultValue(in d: ViewDimensions) -> CGFloat { d.height } }
    enum LastTextBaseline: AlignmentID { static func defaultValue(in d: ViewDimensions) -> CGFloat { d.height } }

    public static let top = VerticalAlignment(Top.self)
    public static let center = VerticalAlignment(Center.self)
    public static let bottom = VerticalAlignment(Bottom.self)
    public static let firstTextBaseline = VerticalAlignment(FirstTextBaseline.self)
    public static let lastTextBaseline = VerticalAlignment(LastTextBaseline.self)

    public static func == (lhs: VerticalAlignment, rhs: VerticalAlignment) -> Bool { lhs.key == rhs.key }
}

/// A horizontal and a vertical alignment together.
public struct Alignment: Equatable, Sendable {
    public var horizontal: HorizontalAlignment
    public var vertical: VerticalAlignment

    public init(horizontal: HorizontalAlignment, vertical: VerticalAlignment) {
        self.horizontal = horizontal
        self.vertical = vertical
    }

    public static let center = Alignment(horizontal: .center, vertical: .center)
    public static let leading = Alignment(horizontal: .leading, vertical: .center)
    public static let trailing = Alignment(horizontal: .trailing, vertical: .center)
    public static let top = Alignment(horizontal: .center, vertical: .top)
    public static let bottom = Alignment(horizontal: .center, vertical: .bottom)
    public static let topLeading = Alignment(horizontal: .leading, vertical: .top)
    public static let topTrailing = Alignment(horizontal: .trailing, vertical: .top)
    public static let bottomLeading = Alignment(horizontal: .leading, vertical: .bottom)
    public static let bottomTrailing = Alignment(horizontal: .trailing, vertical: .bottom)
    public static let centerFirstTextBaseline = Alignment(horizontal: .center, vertical: .firstTextBaseline)
    public static let leadingFirstTextBaseline = Alignment(horizontal: .leading, vertical: .firstTextBaseline)
    public static let trailingFirstTextBaseline = Alignment(horizontal: .trailing, vertical: .firstTextBaseline)
    public static let centerLastTextBaseline = Alignment(horizontal: .center, vertical: .lastTextBaseline)
}

extension ViewNode {
    /// Where `key`'s guide is in this node at `size`: an explicit guide, the text baseline, or the default.
    func alignmentValue(_ key: AlignmentKey, size: CGSize) -> CGFloat {
        if let value = explicitAlignment(key, size: size) { return value }
        if key.id == ObjectIdentifier(VerticalAlignment.FirstTextBaseline.self), let b = firstBaseline(size: size) { return b }
        if key.id == ObjectIdentifier(VerticalAlignment.LastTextBaseline.self), let b = lastBaseline(size: size) { return b }
        return key.defaultValue(ViewDimensions(size: size) { [weak self] k in self?.explicitAlignment(k, size: size) })
    }

    /// Where a child of `size` goes in `bounds` with `alignment`.
    func aligned(_ size: CGSize, in bounds: CGRect, alignment: Alignment, child: ViewNode? = nil) -> CGPoint {
        let node = child ?? self
        let parentDims = ViewDimensions(size: bounds.size)
        let x = alignment.horizontal.key.defaultValue(parentDims) - node.alignmentValue(alignment.horizontal.key, size: size)
        let y = alignment.vertical.key.id == ObjectIdentifier(VerticalAlignment.FirstTextBaseline.self)
            || alignment.vertical.key.id == ObjectIdentifier(VerticalAlignment.LastTextBaseline.self)
            ? (bounds.height - size.height) / 2
            : alignment.vertical.key.defaultValue(parentDims) - node.alignmentValue(alignment.vertical.key, size: size)
        return CGPoint(x: bounds.minX + x, y: bounds.minY + y)
    }
}

extension EdgeInsets {
    /// The insets of UIKit's leading and trailing insets.
    public init(_ nsEdgeInsets: NSDirectionalEdgeInsets) {
        self.init(top: nsEdgeInsets.top, leading: nsEdgeInsets.leading, bottom: nsEdgeInsets.bottom, trailing: nsEdgeInsets.trailing)
    }
}

extension NSDirectionalEdgeInsets {
    /// UIKit's leading and trailing insets of SwiftUI's.
    public init(_ edgeInsets: EdgeInsets) {
        self.init(top: edgeInsets.top, leading: edgeInsets.leading, bottom: edgeInsets.bottom, trailing: edgeInsets.trailing)
    }
}
