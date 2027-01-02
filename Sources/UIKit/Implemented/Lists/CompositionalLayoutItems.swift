import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// The building blocks of `UICollectionViewCompositionalLayout`: sizes, items, groups, sections and their
// supplementary and decoration items. They only describe a layout; `CompositionalLayout.swift` resolves
// them against the collection view.

// MARK: - NSCollectionLayoutDimension

/// One axis of an item's size: a number of points, a fraction of the container's width or height, or an
/// estimate that the item's view refines by measuring itself.
@preconcurrency @MainActor open class NSCollectionLayoutDimension: NSObject {
    /// 0 absolute, 1 estimated, 2 fractional width, 3 fractional height, 4 uniform across siblings.
    let _kind: Int
    let _value: CGFloat

    /// How the class factories make an instance of `Self`.
    public required init(_dimensionKind kind: Int, value: CGFloat) {
        _kind = kind
        _value = value
        super.init()
    }

    @discardableResult open class func absolute(_ absoluteDimension: CGFloat) -> Self { Self(_dimensionKind: 0, value: absoluteDimension) }
    @discardableResult open class func estimated(_ estimatedDimension: CGFloat) -> Self { Self(_dimensionKind: 1, value: estimatedDimension) }
    @discardableResult open class func fractionalWidth(_ fractionalWidth: CGFloat) -> Self { Self(_dimensionKind: 2, value: fractionalWidth) }
    @discardableResult open class func fractionalHeight(_ fractionalHeight: CGFloat) -> Self { Self(_dimensionKind: 3, value: fractionalHeight) }
    @discardableResult open class func uniformAcrossSiblings(estimate estimatedDimension: CGFloat) -> Self {
        Self(_dimensionKind: 4, value: estimatedDimension)
    }

    open var dimension: CGFloat { _value }
    open var isAbsolute: Bool { _kind == 0 }
    open var isEstimated: Bool { _kind == 1 || _kind == 4 }
    open var isFractionalWidth: Bool { _kind == 2 }
    open var isFractionalHeight: Bool { _kind == 3 }
    open var isUniformAcrossSiblings: Bool { _kind == 4 }

    /// The dimension's length in a container of `container`'s size (an estimate for estimated dimensions).
    func _resolve(in container: CGSize) -> CGFloat {
        switch _kind {
        case 2: return max(0, _value * container.width)
        case 3: return max(0, _value * container.height)
        default: return max(0, _value)
        }
    }

    open override var description: String {
        let name = ["absolute", "estimated", "fractionalWidth", "fractionalHeight", "uniformAcrossSiblings"][_kind]
        return "\(name)(\(_value))"
    }

    // MARK: @generated stubs begin NSCollectionLayoutDimension
    // MARK: @generated stubs end
}

// MARK: - NSCollectionLayoutSize

@preconcurrency @MainActor open class NSCollectionLayoutSize: NSObject {
    let _width: NSCollectionLayoutDimension
    let _height: NSCollectionLayoutDimension

    init(_width width: NSCollectionLayoutDimension, height: NSCollectionLayoutDimension) {
        _width = width
        _height = height
        super.init()
    }

    public convenience init(widthDimension width: NSCollectionLayoutDimension, heightDimension height: NSCollectionLayoutDimension) {
        self.init(_width: width, height: height)
    }

    open var widthDimension: NSCollectionLayoutDimension { _width }
    open var heightDimension: NSCollectionLayoutDimension { _height }

    open override var description: String { "{\(_width), \(_height)}" }

    // MARK: @generated stubs begin NSCollectionLayoutSize
    // MARK: @generated stubs end
}

// MARK: - NSCollectionLayoutSpacing

/// Space between items in a group: exactly `fixed`, or at least `flexible` and more to fill the group.
@preconcurrency @MainActor open class NSCollectionLayoutSpacing: NSObject {
    let _flexible: Bool
    let _spacing: CGFloat

    public required init(_flexible flexible: Bool, spacing: CGFloat) {
        _flexible = flexible
        _spacing = spacing
        super.init()
    }

    @discardableResult open class func fixed(_ fixedSpacing: CGFloat) -> Self { Self(_flexible: false, spacing: fixedSpacing) }
    @discardableResult open class func flexible(_ flexibleSpacing: CGFloat) -> Self { Self(_flexible: true, spacing: flexibleSpacing) }
    open var isFixed: Bool { !_flexible }
    open var isFlexible: Bool { _flexible }
    open var spacing: CGFloat { _spacing }

    // MARK: @generated stubs begin NSCollectionLayoutSpacing
    // MARK: @generated stubs end
}

// MARK: - NSCollectionLayoutEdgeSpacing

@preconcurrency @MainActor open class NSCollectionLayoutEdgeSpacing: NSObject {
    let _leading: NSCollectionLayoutSpacing?
    let _top: NSCollectionLayoutSpacing?
    let _trailing: NSCollectionLayoutSpacing?
    let _bottom: NSCollectionLayoutSpacing?

    init(_leading leading: NSCollectionLayoutSpacing?, top: NSCollectionLayoutSpacing?, trailing: NSCollectionLayoutSpacing?, bottom: NSCollectionLayoutSpacing?) {
        _leading = leading
        _top = top
        _trailing = trailing
        _bottom = bottom
        super.init()
    }

    public convenience init(leading: NSCollectionLayoutSpacing?, top: NSCollectionLayoutSpacing?, trailing: NSCollectionLayoutSpacing?,
                            bottom: NSCollectionLayoutSpacing?) {
        self.init(_leading: leading, top: top, trailing: trailing, bottom: bottom)
    }

    open var leading: NSCollectionLayoutSpacing? { _leading }
    open var top: NSCollectionLayoutSpacing? { _top }
    open var trailing: NSCollectionLayoutSpacing? { _trailing }
    open var bottom: NSCollectionLayoutSpacing? { _bottom }

    // MARK: @generated stubs begin NSCollectionLayoutEdgeSpacing
    // MARK: @generated stubs end
}

// MARK: - NSCollectionLayoutAnchor

/// Where a supplementary item attaches to its container: the edges it lines up with, moved by an offset in
/// points or in fractions of the supplementary item's own size.
@preconcurrency @MainActor open class NSCollectionLayoutAnchor: NSObject {
    let _edges: NSDirectionalRectEdge
    let _offset: CGPoint
    let _fractional: Bool

    init(_edges edges: NSDirectionalRectEdge, offset: CGPoint, fractional: Bool) {
        _edges = edges
        _offset = offset
        _fractional = fractional
        super.init()
    }

    public convenience init(edges: NSDirectionalRectEdge) { self.init(_edges: edges, offset: .zero, fractional: false) }
    public convenience init(edges: NSDirectionalRectEdge, absoluteOffset: CGPoint) { self.init(_edges: edges, offset: absoluteOffset, fractional: false) }
    public convenience init(edges: NSDirectionalRectEdge, fractionalOffset: CGPoint) { self.init(_edges: edges, offset: fractionalOffset, fractional: true) }

    open var edges: NSDirectionalRectEdge { _edges }
    open var offset: CGPoint { _offset }
    open var isAbsoluteOffset: Bool { !_fractional }
    open var isFractionalOffset: Bool { _fractional }

    /// The point of `rect` the edges pick: an edge's side, or the middle along an axis with no edge.
    func _point(in rect: CGRect) -> CGPoint {
        let x = _edges.contains(.leading) ? rect.minX : _edges.contains(.trailing) ? rect.maxX : rect.midX
        let y = _edges.contains(.top) ? rect.minY : _edges.contains(.bottom) ? rect.maxY : rect.midY
        return CGPoint(x: x, y: y)
    }

    func _offset(for size: CGSize) -> CGPoint {
        _fractional ? CGPoint(x: _offset.x * size.width, y: _offset.y * size.height) : _offset
    }

    // MARK: @generated stubs begin NSCollectionLayoutAnchor
    // MARK: @generated stubs end
}

// MARK: - NSCollectionLayoutItem

/// A cell's place in a group: its size (relative to the group), insets and supplementary items (badges).
@preconcurrency @MainActor open class NSCollectionLayoutItem: NSObject {
    let _layoutSize: NSCollectionLayoutSize
    var _supplementaryItems: [NSCollectionLayoutSupplementaryItem]

    init(_layoutSize layoutSize: NSCollectionLayoutSize, supplementaryItems: [NSCollectionLayoutSupplementaryItem]) {
        _layoutSize = layoutSize
        _supplementaryItems = supplementaryItems
        super.init()
    }

    public convenience init(layoutSize: NSCollectionLayoutSize) { self.init(_layoutSize: layoutSize, supplementaryItems: []) }

    public convenience init(layoutSize: NSCollectionLayoutSize, supplementaryItems: [NSCollectionLayoutSupplementaryItem]) {
        self.init(_layoutSize: layoutSize, supplementaryItems: supplementaryItems)
    }

    /// Insets of the cell inside the item's area; ignored along an estimated dimension, as on iOS.
    open var contentInsets = NSDirectionalEdgeInsets.zero
    /// Space around the item inside its group, fixed or flexible.
    open var edgeSpacing: NSCollectionLayoutEdgeSpacing?
    open var layoutSize: NSCollectionLayoutSize { _layoutSize }
    open var supplementaryItems: [NSCollectionLayoutSupplementaryItem] { _supplementaryItems }

    // MARK: @generated stubs begin NSCollectionLayoutItem
    // MARK: @generated stubs end
}

// MARK: - NSCollectionLayoutGroup

/// Items laid out side by side (`horizontal`), stacked (`vertical`), or at frames a closure gives
/// (`custom`). A section repeats its group until it runs out of items.
@preconcurrency @MainActor open class NSCollectionLayoutGroup: NSCollectionLayoutItem {
    /// 0 horizontal, 1 vertical, 2 custom.
    let _axis: Int
    let _subitems: [NSCollectionLayoutItem]
    /// For the `count:` factories: exactly this many copies of the one subitem, sized to fill the group.
    let _count: Int?
    let _itemProvider: NSCollectionLayoutGroupCustomItemProvider?

    public required init(_layoutSize layoutSize: NSCollectionLayoutSize, axis: Int, subitems: [NSCollectionLayoutItem], count: Int?,
                         itemProvider: NSCollectionLayoutGroupCustomItemProvider?) {
        precondition(axis == 2 || !subitems.isEmpty, "UIKit: a layout group needs at least one subitem")
        _axis = axis
        _subitems = subitems
        _count = count
        _itemProvider = itemProvider
        super.init(_layoutSize: layoutSize, supplementaryItems: [])
    }

    @discardableResult open class func horizontal(layoutSize: NSCollectionLayoutSize, subitems: [NSCollectionLayoutItem]) -> Self {
        Self(_layoutSize: layoutSize, axis: 0, subitems: subitems, count: nil, itemProvider: nil)
    }

    @discardableResult open class func horizontal(layoutSize: NSCollectionLayoutSize, subitem: NSCollectionLayoutItem, count: Int) -> Self {
        Self(_layoutSize: layoutSize, axis: 0, subitems: [subitem], count: max(1, count), itemProvider: nil)
    }

    @discardableResult open class func horizontal(layoutSize: NSCollectionLayoutSize, repeatingSubitem subitem: NSCollectionLayoutItem, count: Int) -> Self {
        Self(_layoutSize: layoutSize, axis: 0, subitems: [subitem], count: max(1, count), itemProvider: nil)
    }

    @preconcurrency @MainActor public class func horizontalGroup(with size: NSCollectionLayoutSize, repeatingSubitem subitem: NSCollectionLayoutItem, count: Int) -> NSCollectionLayoutGroup {
        NSCollectionLayoutGroup(_layoutSize: size, axis: 0, subitems: [subitem], count: max(1, count), itemProvider: nil)
    }

    @discardableResult open class func vertical(layoutSize: NSCollectionLayoutSize, subitems: [NSCollectionLayoutItem]) -> Self {
        Self(_layoutSize: layoutSize, axis: 1, subitems: subitems, count: nil, itemProvider: nil)
    }

    @discardableResult open class func vertical(layoutSize: NSCollectionLayoutSize, subitem: NSCollectionLayoutItem, count: Int) -> Self {
        Self(_layoutSize: layoutSize, axis: 1, subitems: [subitem], count: max(1, count), itemProvider: nil)
    }

    @discardableResult open class func vertical(layoutSize: NSCollectionLayoutSize, repeatingSubitem subitem: NSCollectionLayoutItem, count: Int) -> Self {
        Self(_layoutSize: layoutSize, axis: 1, subitems: [subitem], count: max(1, count), itemProvider: nil)
    }

    @preconcurrency @MainActor public class func verticalGroup(with size: NSCollectionLayoutSize, repeatingSubitem subitem: NSCollectionLayoutItem, count: Int) -> NSCollectionLayoutGroup {
        NSCollectionLayoutGroup(_layoutSize: size, axis: 1, subitems: [subitem], count: max(1, count), itemProvider: nil)
    }

    @discardableResult open class func custom(layoutSize: NSCollectionLayoutSize, itemProvider: @escaping NSCollectionLayoutGroupCustomItemProvider) -> Self {
        Self(_layoutSize: layoutSize, axis: 2, subitems: [], count: nil, itemProvider: itemProvider)
    }

    open var interItemSpacing: NSCollectionLayoutSpacing?
    open var subitems: [NSCollectionLayoutItem] { _subitems }

    open override var supplementaryItems: [NSCollectionLayoutSupplementaryItem] {
        get { _supplementaryItems }
        set { _supplementaryItems = newValue }
    }

    /// A text picture of the group, as iOS's `visualDescription()` gives for debugging.
    @discardableResult open func visualDescription() -> String {
        func describe(_ item: NSCollectionLayoutItem, _ depth: Int) -> String {
            let pad = String(repeating: "  ", count: depth)
            guard let g = item as? NSCollectionLayoutGroup else { return pad + "item \(item.layoutSize)\n" }
            let kind = ["horizontal", "vertical", "custom"][g._axis]
            var s = pad + "\(kind) group \(g.layoutSize)" + (g._count.map { " count \($0)" } ?? "") + "\n"
            for sub in g._subitems { s += describe(sub, depth + 1) }
            return s
        }
        return describe(self, 0)
    }

    // MARK: @generated stubs begin NSCollectionLayoutGroup
    // MARK: @generated stubs end
}

// MARK: - NSCollectionLayoutGroupCustomItem

@preconcurrency @MainActor open class NSCollectionLayoutGroupCustomItem: NSObject {
    let _frame: CGRect
    let _zIndex: Int

    init(_frame frame: CGRect, zIndex: Int) {
        _frame = frame
        _zIndex = zIndex
        super.init()
    }

    public convenience init(frame: CGRect) { self.init(_frame: frame, zIndex: 0) }
    public convenience init(frame: CGRect, zIndex: Int) { self.init(_frame: frame, zIndex: zIndex) }
    open var frame: CGRect { _frame }
    open var zIndex: Int { _zIndex }

    // MARK: @generated stubs begin NSCollectionLayoutGroupCustomItem
    // MARK: @generated stubs end
}

// MARK: - Supplementary items

/// A view attached to an item or group (a badge), placed by anchors on the container's frame.
@preconcurrency @MainActor open class NSCollectionLayoutSupplementaryItem: NSCollectionLayoutItem {
    let _elementKind: String
    let _containerAnchor: NSCollectionLayoutAnchor
    let _itemAnchor: NSCollectionLayoutAnchor?

    init(_layoutSize layoutSize: NSCollectionLayoutSize, elementKind: String, containerAnchor: NSCollectionLayoutAnchor,
         itemAnchor: NSCollectionLayoutAnchor?) {
        _elementKind = elementKind
        _containerAnchor = containerAnchor
        _itemAnchor = itemAnchor
        super.init(_layoutSize: layoutSize, supplementaryItems: [])
    }

    public convenience init(layoutSize: NSCollectionLayoutSize, elementKind: String, containerAnchor: NSCollectionLayoutAnchor) {
        self.init(_layoutSize: layoutSize, elementKind: elementKind, containerAnchor: containerAnchor, itemAnchor: nil)
    }

    public convenience init(layoutSize: NSCollectionLayoutSize, elementKind: String, containerAnchor: NSCollectionLayoutAnchor,
                            itemAnchor: NSCollectionLayoutAnchor) {
        self.init(_layoutSize: layoutSize, elementKind: elementKind, containerAnchor: containerAnchor, itemAnchor: itemAnchor)
    }

    open var containerAnchor: NSCollectionLayoutAnchor { _containerAnchor }
    open var elementKind: String { _elementKind }
    open var itemAnchor: NSCollectionLayoutAnchor? { _itemAnchor }
    /// Above the item (whose cells are at 0) by default.
    open var zIndex: Int = 1

    /// The supplementary item's frame for a container (item or group) frame.
    func _frame(in container: CGRect, size: CGSize) -> CGRect {
        let p = _containerAnchor._point(in: container)
        let own = _itemAnchor ?? NSCollectionLayoutAnchor(_edges: _containerAnchor._edges, offset: .zero, fractional: false)
        // The supplementary item's own anchor point sits on the container's.
        let local = own._point(in: CGRect(origin: .zero, size: size))
        let o1 = _containerAnchor._offset(for: size), o2 = own._offset(for: size)
        return CGRect(x: p.x - local.x + o1.x - o2.x, y: p.y - local.y + o1.y - o2.y, width: size.width, height: size.height)
    }

    // MARK: @generated stubs begin NSCollectionLayoutSupplementaryItem
    // MARK: @generated stubs end
}

/// A header or footer of a section or of the whole layout, at one of its edges.
@preconcurrency @MainActor open class NSCollectionLayoutBoundarySupplementaryItem: NSCollectionLayoutSupplementaryItem {
    let _alignment: NSRectAlignment
    let _boundaryOffset: CGPoint

    init(_layoutSize layoutSize: NSCollectionLayoutSize, elementKind: String, alignment: NSRectAlignment, offset: CGPoint) {
        _alignment = alignment
        _boundaryOffset = offset
        super.init(_layoutSize: layoutSize, elementKind: elementKind, containerAnchor: NSCollectionLayoutAnchor(edges: .top), itemAnchor: nil)
    }

    public convenience init(layoutSize: NSCollectionLayoutSize, elementKind: String, alignment: NSRectAlignment) {
        self.init(_layoutSize: layoutSize, elementKind: elementKind, alignment: alignment, offset: .zero)
    }

    public convenience init(layoutSize: NSCollectionLayoutSize, elementKind: String, alignment: NSRectAlignment, absoluteOffset: CGPoint) {
        self.init(_layoutSize: layoutSize, elementKind: elementKind, alignment: alignment, offset: absoluteOffset)
    }

    open var alignment: NSRectAlignment { _alignment }
    open var offset: CGPoint { _boundaryOffset }
    /// Whether the item takes space of its own (true) or overlaps the section's content.
    open var extendsBoundary = true
    /// Whether the item stays in view while its section is (a pinned header).
    open var pinToVisibleBounds = false

    // MARK: @generated stubs begin NSCollectionLayoutBoundarySupplementaryItem
    // MARK: @generated stubs end
}

/// A view behind a section (`background(elementKind:)`), of a kind registered with the layout.
@preconcurrency @MainActor open class NSCollectionLayoutDecorationItem: NSCollectionLayoutItem {
    let _elementKind: String

    public required init(_decorationKind kind: String) {
        _elementKind = kind
        super.init(_layoutSize: NSCollectionLayoutSize(_width: .fractionalWidth(1), height: .fractionalHeight(1)), supplementaryItems: [])
    }

    @discardableResult open class func background(elementKind: String) -> Self { Self(_decorationKind: elementKind) }
    open var elementKind: String { _elementKind }
    /// Behind the section's cells by default.
    open var zIndex: Int = -1

    // MARK: @generated stubs begin NSCollectionLayoutDecorationItem
    // MARK: @generated stubs end
}

// MARK: - Orthogonal scrolling properties

@preconcurrency @MainActor open class UICollectionLayoutSectionOrthogonalScrollingProperties: NSObject {
    open var bounce: UICollectionLayoutSectionOrthogonalScrollingProperties.Bounce = .automatic
    open var decelerationRate: UICollectionLayoutSectionOrthogonalScrollingProperties.DecelerationRate = .automatic

    // MARK: @generated stubs begin UICollectionLayoutSectionOrthogonalScrollingProperties
    // MARK: @generated stubs end
}

// MARK: - NSCollectionLayoutSection

/// A section: its group, repeated for the section's items, with spacing, insets, headers and footers,
/// backgrounds and, optionally, scrolling along the other axis.
@preconcurrency @MainActor open class NSCollectionLayoutSection: NSObject {
    let _group: NSCollectionLayoutGroup

    init(_group group: NSCollectionLayoutGroup) {
        _group = group
        super.init()
    }

    public convenience init(group: NSCollectionLayoutGroup) { self.init(_group: group) }

    open var boundarySupplementaryItems: [NSCollectionLayoutBoundarySupplementaryItem] = []
    open var contentInsets = NSDirectionalEdgeInsets.zero
    open var contentInsetsReference: UIContentInsetsReference = .automatic
    open var decorationItems: [NSCollectionLayoutDecorationItem] = []
    open var interGroupSpacing: CGFloat = 0
    open var orthogonalScrollingBehavior: UICollectionLayoutSectionOrthogonalScrollingBehavior = .none
    private let _orthogonalScrollingProperties = UICollectionLayoutSectionOrthogonalScrollingProperties()
    open var orthogonalScrollingProperties: UICollectionLayoutSectionOrthogonalScrollingProperties { _orthogonalScrollingProperties }
    open var supplementariesFollowContentInsets = true
    open var supplementaryContentInsetsReference: UIContentInsetsReference = .automatic
    open var visibleItemsInvalidationHandler: NSCollectionLayoutSectionVisibleItemsInvalidationHandler?

    /// The list configuration a `list(using:layoutEnvironment:)` section was made from.
    var _list: _ListSectionStyle?
    /// Space above the section's headers (a list's `headerTopPadding`).
    var _headerTopPadding: CGFloat = 0
    /// Grouped lists leave more room above the layout's first section (35 points rather than 17.5).
    var _firstSectionExtraTop: CGFloat = 0

    // MARK: @generated stubs begin NSCollectionLayoutSection
    // MARK: @generated stubs end
}

// MARK: - Configuration

@preconcurrency @MainActor open class UICollectionViewCompositionalLayoutConfiguration: NSObject {
    open var boundarySupplementaryItems: [NSCollectionLayoutBoundarySupplementaryItem] = []
    open var contentInsetsReference: UIContentInsetsReference = .automatic
    open var interSectionSpacing: CGFloat = 0
    open var scrollDirection: UICollectionView.ScrollDirection = .vertical

    // MARK: @generated stubs begin UICollectionViewCompositionalLayoutConfiguration
    // MARK: @generated stubs end
}

// MARK: - Environment

@MainActor final class _CollectionLayoutContainer: NSObject, NSCollectionLayoutContainer {
    let contentSize: CGSize
    let contentInsets: NSDirectionalEdgeInsets

    init(contentSize: CGSize, contentInsets: NSDirectionalEdgeInsets) {
        self.contentSize = contentSize
        self.contentInsets = contentInsets
        super.init()
    }

    var effectiveContentInsets: NSDirectionalEdgeInsets { contentInsets }
    var effectiveContentSize: CGSize {
        CGSize(width: max(0, contentSize.width - contentInsets.leading - contentInsets.trailing),
               height: max(0, contentSize.height - contentInsets.top - contentInsets.bottom))
    }
}

@MainActor final class _CollectionLayoutEnvironment: NSObject, NSCollectionLayoutEnvironment {
    let container: any NSCollectionLayoutContainer
    let traitCollection: UITraitCollection

    init(container: any NSCollectionLayoutContainer, traitCollection: UITraitCollection) {
        self.container = container
        self.traitCollection = traitCollection
        super.init()
    }
}

/// An element a `visibleItemsInvalidationHandler` sees and may change (transform, alpha, zIndex...).
@MainActor final class _CollectionLayoutVisibleItem: NSObject, NSCollectionLayoutVisibleItem {
    let attributes: UICollectionViewLayoutAttributes
    let name: String

    init(attributes: UICollectionViewLayoutAttributes, name: String) {
        self.attributes = attributes
        self.name = name
        super.init()
    }

    var alpha: CGFloat { get { attributes.alpha } set { attributes.alpha = newValue } }
    var bounds: CGRect { attributes.bounds }
    var center: CGPoint { get { attributes.center } set { attributes.center = newValue } }
    var frame: CGRect { attributes.frame }
    var indexPath: IndexPath { attributes.indexPath }
    var isHidden: Bool { get { attributes.isHidden } set { attributes.isHidden = newValue } }
    var representedElementCategory: UICollectionView.ElementCategory { attributes.representedElementCategory }
    var representedElementKind: String? { attributes.representedElementKind }
    var transform: CGAffineTransform { get { attributes.transform } set { attributes.transform = newValue } }
    var transform3D: CATransform3D { get { attributes.transform3D } set { attributes.transform3D = newValue } }
    var zIndex: Int { get { attributes.zIndex } set { attributes.zIndex = newValue } }
}
