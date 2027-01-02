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

// MARK: - Layout attributes

/// Where and how a collection view shows one element: a cell, a supplementary view or a decoration.
@preconcurrency @MainActor open class UICollectionViewLayoutAttributes: NSObject, UIDynamicItem, @preconcurrency NSCopying {
    public override init() { super.init() }

    /// How `copy()` makes an instance of the same class: see `UITableViewCell.init(_reuseIdentifier:)`.
    public required convenience init(_copying: Void) { self.init() }

    public convenience init(forCellWith indexPath: IndexPath) {
        self.init()
        self.indexPath = indexPath
        _category = .cell
    }

    public convenience init(forSupplementaryViewOfKind elementKind: String, with indexPath: IndexPath) {
        self.init()
        self.indexPath = indexPath
        _category = .supplementaryView
        _kind = elementKind
    }

    public convenience init(forDecorationViewOfKind decorationViewKind: String, with indexPath: IndexPath) {
        self.init()
        self.indexPath = indexPath
        _category = .decorationView
        _kind = decorationViewKind
    }

    private var _category: UICollectionView.ElementCategory = .cell
    private var _kind: String?
    open var representedElementCategory: UICollectionView.ElementCategory { _category }
    open var representedElementKind: String? { _kind }

    func _setIdentity(category: UICollectionView.ElementCategory, kind: String?) {
        _category = category
        _kind = kind
    }

    open var indexPath = IndexPath(item: 0, section: 0)

    private var _center = CGPoint.zero
    private var _size = CGSize.zero

    open var frame: CGRect {
        get { CGRect(x: _center.x - _size.width / 2, y: _center.y - _size.height / 2, width: _size.width, height: _size.height) }
        set { _size = newValue.size; _center = CGPoint(x: newValue.midX, y: newValue.midY) }
    }
    open var center: CGPoint {
        get { _center }
        set { _center = newValue }
    }
    open var size: CGSize {
        get { _size }
        set { _size = newValue }
    }
    open var bounds: CGRect {
        get { CGRect(origin: .zero, size: _size) }
        set { _size = newValue.size }
    }
    open var transform: CGAffineTransform = .identity
    open var transform3D: CATransform3D {
        get { CATransform3DMakeAffineTransform(transform) }
        set { transform = CATransform3DGetAffineTransform(newValue) }
    }
    open var alpha: CGFloat = 1
    open var zIndex = 0
    open var isHidden = false

    /// The orthogonal section whose scroll view shows the element, if any.
    var _orthogonalSection: Int?
    /// A list section's styling for the element.
    var _listInfo: _ListItemInfo?
    /// Whether the layout decides the element's width and height (false: the view sizes itself).
    var _fixedWidth = false
    var _fixedHeight = false

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = type(of: self).init(_copying: ())
        copy._category = _category
        copy._kind = _kind
        copy.indexPath = indexPath
        copy._center = _center
        copy._size = _size
        copy.transform = transform
        copy.alpha = alpha
        copy.zIndex = zIndex
        copy.isHidden = isHidden
        copy._orthogonalSection = _orthogonalSection
        copy._listInfo = _listInfo
        copy._fixedWidth = _fixedWidth
        copy._fixedHeight = _fixedHeight
        return copy
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let o = object as? UICollectionViewLayoutAttributes else { return false }
        return MainActor.assumeIsolated {
            o._category == _category && o._kind == _kind && o.indexPath == indexPath && o._center == _center && o._size == _size
            && o.transform == transform && o.alpha == alpha && o.zIndex == zIndex && o.isHidden == isHidden
        }
    }

    // MARK: @generated stubs begin UICollectionViewLayoutAttributes
    // MARK: @generated stubs end
}

// MARK: - Invalidation contexts

@preconcurrency @MainActor open class UICollectionViewLayoutInvalidationContext: NSObject {
    public override init() { super.init() }

    /// How layouts make a context of their `invalidationContextClass`: see `UITableViewCell.init(_reuseIdentifier:)`.
    public required convenience init(_layoutInvalidation: Void) { self.init() }

    var _invalidateEverything = false
    var _invalidateDataSourceCounts = false
    open var invalidateEverything: Bool { _invalidateEverything }
    open var invalidateDataSourceCounts: Bool { _invalidateDataSourceCounts }
    open var contentOffsetAdjustment = CGPoint.zero
    open var contentSizeAdjustment = CGSize.zero

    private var _items: [IndexPath] = []
    private var _supplementary: [String: [IndexPath]] = [:]
    private var _decoration: [String: [IndexPath]] = [:]
    open var invalidatedItemIndexPaths: [IndexPath]? { _items.isEmpty ? nil : _items }
    open var invalidatedSupplementaryIndexPaths: [String: [IndexPath]]? { _supplementary.isEmpty ? nil : _supplementary }
    open var invalidatedDecorationIndexPaths: [String: [IndexPath]]? { _decoration.isEmpty ? nil : _decoration }
    open func invalidateItems(at indexPaths: [IndexPath]) { _items += indexPaths }
    open func invalidateSupplementaryElements(ofKind elementKind: String, at indexPaths: [IndexPath]) { _supplementary[elementKind, default: []] += indexPaths }
    open func invalidateDecorationElements(ofKind elementKind: String, at indexPaths: [IndexPath]) { _decoration[elementKind, default: []] += indexPaths }

    // Interactive movement: set by the layout's movement contexts.
    var _interactiveMovementTarget = CGPoint.zero
    var _previousMovingIndexPaths: [IndexPath]?
    var _targetMovingIndexPaths: [IndexPath]?
    open var interactiveMovementTarget: CGPoint { _interactiveMovementTarget }
    open var previousIndexPathsForInteractivelyMovingItems: [IndexPath]? { _previousMovingIndexPaths }
    open var targetIndexPathsForInteractivelyMovingItems: [IndexPath]? { _targetMovingIndexPaths }

    // MARK: @generated stubs begin UICollectionViewLayoutInvalidationContext
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UICollectionViewFlowLayoutInvalidationContext: UICollectionViewLayoutInvalidationContext {
    open var invalidateFlowLayoutDelegateMetrics = true
    open var invalidateFlowLayoutAttributes = true

    // MARK: @generated stubs begin UICollectionViewFlowLayoutInvalidationContext
    // MARK: @generated stubs end
}

// MARK: - UICollectionViewLayout

/// The base of collection view layouts. A subclass computes its elements in `prepare()` and answers
/// `collectionViewContentSize`, `layoutAttributesForElements(in:)` and `layoutAttributesForItem(at:)`
/// (and, for headers and footers, `layoutAttributesForSupplementaryView(ofKind:at:)`).
@preconcurrency @MainActor open class UICollectionViewLayout: NSObject {
    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init() }

    weak var _collectionView: UICollectionView?
    open var collectionView: UICollectionView? { _collectionView }

    open var collectionViewContentSize: CGSize { .zero }

    open func prepare() {}

    @discardableResult open func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? { nil }
    @discardableResult open func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? { nil }
    @discardableResult open func layoutAttributesForSupplementaryView(ofKind elementKind: String, at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? { nil }
    @discardableResult open func layoutAttributesForDecorationView(ofKind elementKind: String, at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? { nil }

    open class var layoutAttributesClass: AnyClass { UICollectionViewLayoutAttributes.self }
    open class var invalidationContextClass: AnyClass { UICollectionViewLayoutInvalidationContext.self }

    func _makeInvalidationContext() -> UICollectionViewLayoutInvalidationContext {
        let type = (Self.invalidationContextClass as? UICollectionViewLayoutInvalidationContext.Type) ?? UICollectionViewLayoutInvalidationContext.self
        return type.init(_layoutInvalidation: ())
    }

    /// Lays everything out again before the next frame. The collection view's own invalidations (a reload,
    /// batch updates, a new layout, a bounds change the layout asks for) come through here too, with their
    /// context, so a subclass that clears a cache in either method hears about all of them.
    open func invalidateLayout() {
        let context: UICollectionViewLayoutInvalidationContext
        if let pending = _pendingInvalidation {
            _pendingInvalidation = nil
            context = pending
        } else {
            context = _makeInvalidationContext()
            context._invalidateEverything = true
        }
        invalidateLayout(with: context)
    }

    /// The context of the collection view's invalidation that `invalidateLayout()` passes on.
    private var _pendingInvalidation: UICollectionViewLayoutInvalidationContext?

    /// Invalidates for the collection view: through `invalidateLayout()`, which hands `context` on to
    /// `invalidateLayout(with:)`.
    func _invalidate(with context: UICollectionViewLayoutInvalidationContext) {
        _pendingInvalidation = context
        invalidateLayout()
        _pendingInvalidation = nil
    }

    /// Invalidates for the collection view, with a context of the layout's `invalidationContextClass`.
    func _invalidate(everything: Bool, dataSourceCounts: Bool) {
        let context = _makeInvalidationContext()
        context._invalidateEverything = everything
        context._invalidateDataSourceCounts = dataSourceCounts
        _invalidate(with: context)
    }

    open func invalidateLayout(with context: UICollectionViewLayoutInvalidationContext) {
        _collectionView?._layoutInvalidated(context)
    }

    /// Whether scrolling or resizing to `newBounds` needs a new layout (then the collection view invalidates
    /// it with `invalidationContext(forBoundsChange:)`). The collection view prepares again when its size
    /// changes anyway, without invalidating.
    @discardableResult open func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool { false }

    @discardableResult open func invalidationContext(forBoundsChange newBounds: CGRect) -> UICollectionViewLayoutInvalidationContext {
        _makeInvalidationContext()
    }

    @discardableResult open func shouldInvalidateLayout(forPreferredLayoutAttributes preferredAttributes: UICollectionViewLayoutAttributes,
                                                       withOriginalAttributes originalAttributes: UICollectionViewLayoutAttributes) -> Bool { false }

    @discardableResult open func invalidationContext(forPreferredLayoutAttributes preferredAttributes: UICollectionViewLayoutAttributes,
                                                     withOriginalAttributes originalAttributes: UICollectionViewLayoutAttributes) -> UICollectionViewLayoutInvalidationContext {
        _makeInvalidationContext()
    }

    @discardableResult open func targetContentOffset(forProposedContentOffset proposedContentOffset: CGPoint) -> CGPoint { proposedContentOffset }

    @discardableResult open func targetContentOffset(forProposedContentOffset proposedContentOffset: CGPoint,
                                                     withScrollingVelocity velocity: CGPoint) -> CGPoint { proposedContentOffset }

    // Updates and transitions: the collection view calls these around batch updates and layout changes.
    open func prepare(forCollectionViewUpdates updateItems: [UICollectionViewUpdateItem]) {}
    open func finalizeCollectionViewUpdates() {}
    open func prepare(forAnimatedBoundsChange oldBounds: CGRect) {}
    open func finalizeAnimatedBoundsChange() {}
    open func prepareForTransition(to newLayout: UICollectionViewLayout) {}
    open func prepareForTransition(from oldLayout: UICollectionViewLayout) {}
    open func finalizeLayoutTransition() {}
    @discardableResult open func initialLayoutAttributesForAppearingItem(at itemIndexPath: IndexPath) -> UICollectionViewLayoutAttributes? { nil }
    @discardableResult open func finalLayoutAttributesForDisappearingItem(at itemIndexPath: IndexPath) -> UICollectionViewLayoutAttributes? { nil }

    open var developmentLayoutDirection: UIUserInterfaceLayoutDirection { .leftToRight }
    open var flipsHorizontallyInOppositeLayoutDirection: Bool { false }

    // MARK: Decoration views

    var _decorationClasses: [String: UICollectionReusableView.Type] = [:]
    /// Decoration views registered from a nib, made from its one top-level view.
    var _decorationMakers: [String: () -> UICollectionReusableView] = [:]

    open func register(_ viewClass: AnyClass?, forDecorationViewOfKind elementKind: String) {
        _decorationMakers[elementKind] = nil
        _decorationClasses[elementKind] = viewClass as? UICollectionReusableView.Type
    }

    open func register(_ nib: UINib?, forDecorationViewOfKind elementKind: String) {
        _decorationClasses[elementKind] = nil
        guard let nib else { _decorationMakers[elementKind] = nil; return }
        _decorationMakers[elementKind] = { UITableView._loadReusable(nib, elementKind, as: UICollectionReusableView.self) }
    }

    // MARK: Supplementary and decoration updates (none by default, as on iOS)

    @discardableResult open func indexPathsToInsertForSupplementaryView(ofKind elementKind: String) -> [IndexPath] { [] }
    @discardableResult open func indexPathsToDeleteForSupplementaryView(ofKind elementKind: String) -> [IndexPath] { [] }
    @discardableResult open func indexPathsToInsertForDecorationView(ofKind elementKind: String) -> [IndexPath] { [] }
    @discardableResult open func indexPathsToDeleteForDecorationView(ofKind elementKind: String) -> [IndexPath] { [] }

    @discardableResult open func initialLayoutAttributesForAppearingSupplementaryElement(ofKind elementKind: String, at elementIndexPath: IndexPath) -> UICollectionViewLayoutAttributes? { nil }
    @discardableResult open func finalLayoutAttributesForDisappearingSupplementaryElement(ofKind elementKind: String, at elementIndexPath: IndexPath) -> UICollectionViewLayoutAttributes? { nil }
    @discardableResult open func initialLayoutAttributesForAppearingDecorationElement(ofKind elementKind: String, at decorationIndexPath: IndexPath) -> UICollectionViewLayoutAttributes? { nil }
    @discardableResult open func finalLayoutAttributesForDisappearingDecorationElement(ofKind elementKind: String, at decorationIndexPath: IndexPath) -> UICollectionViewLayoutAttributes? { nil }

    // MARK: Interactive movement

    /// The item under the position (other than the moving one), where the moving item would go; the item's
    /// own index path when there's none.
    @discardableResult open func targetIndexPath(forInteractivelyMovingItem previousIndexPath: IndexPath, withPosition position: CGPoint) -> IndexPath {
        let probe = CGRect(x: position.x - 0.5, y: position.y - 0.5, width: 1, height: 1)
        let hit = (layoutAttributesForElements(in: probe) ?? []).first {
            $0.representedElementCategory == .cell && $0.indexPath != previousIndexPath && $0.frame.contains(position)
        }
        return hit?.indexPath ?? previousIndexPath
    }

    /// The moving item's attributes: its own, centered on the finger and above the others.
    @discardableResult open func layoutAttributesForInteractivelyMovingItem(at indexPath: IndexPath, withTargetPosition position: CGPoint) -> UICollectionViewLayoutAttributes {
        let attributes = (layoutAttributesForItem(at: indexPath)?.copy() as? UICollectionViewLayoutAttributes) ?? UICollectionViewLayoutAttributes(forCellWith: indexPath)
        attributes.center = position
        attributes.zIndex = Int.max / 2
        return attributes
    }

    @discardableResult open func invalidationContext(forInteractivelyMovingItems targetIndexPaths: [IndexPath], withTargetPosition targetPosition: CGPoint,
                                                     previousIndexPaths: [IndexPath], previousPosition: CGPoint) -> UICollectionViewLayoutInvalidationContext {
        let context = _makeInvalidationContext()
        context._interactiveMovementTarget = targetPosition
        context._targetMovingIndexPaths = targetIndexPaths
        context._previousMovingIndexPaths = previousIndexPaths
        context.invalidateItems(at: Array(Set(targetIndexPaths + previousIndexPaths)))
        return context
    }

    @discardableResult open func invalidationContextForEndingInteractiveMovementOfItems(toFinalIndexPaths indexPaths: [IndexPath], previousIndexPaths: [IndexPath],
                                                                                        movementCancelled: Bool) -> UICollectionViewLayoutInvalidationContext {
        let context = _makeInvalidationContext()
        context._targetMovingIndexPaths = indexPaths
        context._previousMovingIndexPaths = previousIndexPaths
        context.invalidateItems(at: Array(Set(indexPaths + previousIndexPaths)))
        return context
    }

    // MARK: @generated stubs begin UICollectionViewLayout
    // MARK: @generated stubs end
}

// MARK: - UICollectionViewFlowLayout

/// Lays items out in lines, wrapping like text: rows that scroll down (`.vertical`) or columns that scroll
/// across (`.horizontal`), with a header and footer per section. Sizes and spacing come from the
/// properties, or per section and item from a `UICollectionViewDelegateFlowLayout` delegate.
@preconcurrency @MainActor open class UICollectionViewFlowLayout: UICollectionViewLayout {
    open var scrollDirection: UICollectionView.ScrollDirection = .vertical { didSet { invalidateLayout() } }
    open var itemSize = CGSize(width: 50, height: 50) { didSet { invalidateLayout() } }
    open var estimatedItemSize = CGSize.zero { didSet { invalidateLayout() } }
    open var minimumLineSpacing: CGFloat = 10 { didSet { invalidateLayout() } }
    open var minimumInteritemSpacing: CGFloat = 10 { didSet { invalidateLayout() } }
    open var sectionInset = UIEdgeInsets.zero { didSet { invalidateLayout() } }
    open var headerReferenceSize = CGSize.zero { didSet { invalidateLayout() } }
    open var footerReferenceSize = CGSize.zero { didSet { invalidateLayout() } }
    open var sectionInsetReference: UICollectionViewFlowLayout.SectionInsetReference = .fromContentInset { didSet { invalidateLayout() } }
    open var sectionHeadersPinToVisibleBounds = false { didSet { invalidateLayout() } }
    open var sectionFootersPinToVisibleBounds = false { didSet { invalidateLayout() } }

    public class var automaticSize: CGSize { CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude) }

    open override class var invalidationContextClass: AnyClass { UICollectionViewFlowLayoutInvalidationContext.self }

    private struct _SectionLayout {
        var header: UICollectionViewLayoutAttributes?
        var footer: UICollectionViewLayoutAttributes?
        var items: [UICollectionViewLayoutAttributes] = []
        /// The section's extent along the scrolling axis, header to footer.
        var start: CGFloat = 0
        var end: CGFloat = 0
    }

    private var _sections: [_SectionLayout] = []
    private var _contentSize = CGSize.zero
    /// Self-sizing items laid out at their estimated size, not measured yet, with the line length they
    /// fit in. The collection view measures those it is about to show, then lays out again.
    var _unmeasuredItems: [IndexPath: CGFloat] = [:]

    open override var collectionViewContentSize: CGSize { _contentSize }

    open override func prepare() {
        super.prepare()
        _sections = []
        _contentSize = .zero
        _unmeasuredItems = [:]
        guard let cv = collectionView else { return }
        let delegate = cv.delegate as? any UICollectionViewDelegateFlowLayout
        let vertical = scrollDirection == .vertical
        // The area items wrap in: the collection view's bounds less its content (or safe area) insets.
        let inset: UIEdgeInsets
        switch sectionInsetReference {
        case .fromContentInset: inset = cv.adjustedContentInset
        case .fromSafeArea: inset = cv.safeAreaInsets
        case .fromLayoutMargins: inset = cv.layoutMargins
        }
        let crossLength = vertical ? cv.bounds.width - inset.left - inset.right : cv.bounds.height - inset.top - inset.bottom
        let crossOrigin: CGFloat = vertical ? (sectionInsetReference == .fromContentInset ? 0 : inset.left - cv.adjustedContentInset.left)
            : (sectionInsetReference == .fromContentInset ? 0 : inset.top - cv.adjustedContentInset.top)
        var position: CGFloat = 0
        let attributesClass = (Self.layoutAttributesClass as? UICollectionViewLayoutAttributes.Type) ?? UICollectionViewLayoutAttributes.self
        func make(_ category: UICollectionView.ElementCategory, _ kind: String?, _ ip: IndexPath) -> UICollectionViewLayoutAttributes {
            let a = attributesClass.init(_copying: ())
            a.indexPath = ip
            a._setIdentity(category: category, kind: kind)
            return a
        }

        for s in 0..<cv.numberOfSections {
            var section = _SectionLayout()
            section.start = position
            let sInset = delegate.flatMap { d in _OptionalRequirement.probe { d.collectionView(cv, layout: self, insetForSectionAt: s) } } ?? sectionInset
            let lineSpacing = delegate.flatMap { d in _OptionalRequirement.probe { d.collectionView(cv, layout: self, minimumLineSpacingForSectionAt: s) } } ?? minimumLineSpacing
            let itemSpacing = delegate.flatMap { d in _OptionalRequirement.probe { d.collectionView(cv, layout: self, minimumInteritemSpacingForSectionAt: s) } } ?? minimumInteritemSpacing
            let headerSize = delegate.flatMap { d in _OptionalRequirement.probe { d.collectionView(cv, layout: self, referenceSizeForHeaderInSection: s) } } ?? headerReferenceSize
            let footerSize = delegate.flatMap { d in _OptionalRequirement.probe { d.collectionView(cv, layout: self, referenceSizeForFooterInSection: s) } } ?? footerReferenceSize

            // Header.
            let headerLength = vertical ? headerSize.height : headerSize.width
            if headerLength > 0 {
                let a = make(.supplementaryView, UICollectionView.elementKindSectionHeader, IndexPath(item: 0, section: s))
                a.frame = vertical ? CGRect(x: crossOrigin, y: position, width: crossLength, height: headerLength)
                    : CGRect(x: position, y: crossOrigin, width: headerLength, height: crossLength)
                section.header = a
                position += headerLength
            }

            // Items, line by line.
            position += vertical ? sInset.top : sInset.left
            let lineStart = crossOrigin + (vertical ? sInset.left : sInset.top)
            let lineLength = max(0, crossLength - (vertical ? sInset.left + sInset.right : sInset.top + sInset.bottom))
            let count = cv.numberOfItems(inSection: s)
            var line: [(UICollectionViewLayoutAttributes, CGSize)] = []
            var lineUsed: CGFloat = 0
            var firstLine = true
            // The gap of the last full line and its item size: a shorter last line of equal items keeps it, so
            // its items stay in the columns above.
            var fullLine: (gap: CGFloat, size: CGFloat)?
            func flush(isLast: Bool = false) {
                guard !line.isEmpty else { return }
                if !firstLine { position += lineSpacing }
                firstLine = false
                let thickness = line.map { vertical ? $0.1.height : $0.1.width }.max() ?? 0
                let total = line.reduce(0) { $0 + (vertical ? $1.1.width : $1.1.height) }
                // Lines are justified: a single item is centered, more spread to both ends.
                var gap = line.count > 1 ? max(itemSpacing, (lineLength - total) / CGFloat(line.count - 1)) : 0
                var cross = line.count == 1 ? lineStart + max(0, (lineLength - total) / 2) : lineStart
                let lengths = line.map { vertical ? $0.1.width : $0.1.height }
                let equal = lengths.allSatisfy { abs($0 - lengths[0]) < 0.01 }
                if isLast, equal, let full = fullLine, abs(full.size - lengths[0]) < 0.01 {
                    gap = full.gap
                    cross = lineStart
                } else if isLast, equal {
                    // A last line with no full line above it starts at the leading edge, spaced as a full line
                    // of its items would be, as on iOS.
                    let fit = max(1, Int(((lineLength + itemSpacing) / (lengths[0] + itemSpacing)).rounded(.down)))
                    gap = fit > 1 ? max(itemSpacing, (lineLength - CGFloat(fit) * lengths[0]) / CGFloat(fit - 1)) : itemSpacing
                    cross = lineStart
                }
                fullLine = equal && line.count > 1 ? (gap, lengths[0]) : nil
                for (a, size) in line {
                    let along = vertical ? size.height : size.width
                    let offset = (thickness - along) / 2
                    a.frame = vertical ? CGRect(x: cross, y: position + offset, width: size.width, height: size.height)
                        : CGRect(x: position + offset, y: cross, width: size.width, height: size.height)
                    cross += (vertical ? size.width : size.height) + gap
                    section.items.append(a)
                }
                position += thickness
                line = []
                lineUsed = 0
            }
            for i in 0..<count {
                let ip = IndexPath(item: i, section: s)
                var size = delegate.flatMap { d in _OptionalRequirement.probe { d.collectionView(cv, layout: self, sizeForItemAt: ip) } } ?? itemSize
                if estimatedItemSize != .zero, delegate == nil || _OptionalRequirement.probe({ delegate!.collectionView(cv, layout: self, sizeForItemAt: ip) }) == nil {
                    // Measured sizes are kept; the rest start at the estimate (`itemSize` for an automatic
                    // one) and are measured as they come on screen, as on iOS.
                    if let measured = cv._measuredItemSize(at: ip) {
                        size = measured
                    } else {
                        let estimate = estimatedItemSize == UICollectionViewFlowLayout.automaticSize ? itemSize : estimatedItemSize
                        size = vertical ? CGSize(width: min(estimate.width, lineLength), height: estimate.height)
                            : CGSize(width: estimate.width, height: min(estimate.height, lineLength))
                        _unmeasuredItems[ip] = lineLength
                    }
                }
                size = CGSize(width: max(0, size.width), height: max(0, size.height))
                let along = vertical ? size.width : size.height
                let needed = line.isEmpty ? along : lineUsed + itemSpacing + along
                if !line.isEmpty && needed > lineLength + 0.001 { flush() }
                lineUsed = line.isEmpty ? along : lineUsed + itemSpacing + along
                line.append((make(.cell, nil, ip), size))
            }
            flush(isLast: true)
            position += vertical ? sInset.bottom : sInset.right

            // Footer.
            let footerLength = vertical ? footerSize.height : footerSize.width
            if footerLength > 0 {
                let a = make(.supplementaryView, UICollectionView.elementKindSectionFooter, IndexPath(item: 0, section: s))
                a.frame = vertical ? CGRect(x: crossOrigin, y: position, width: crossLength, height: footerLength)
                    : CGRect(x: position, y: crossOrigin, width: footerLength, height: crossLength)
                section.footer = a
                position += footerLength
            }
            section.end = position
            _sections.append(section)
        }
        // The content spans the collection view across the scrolling axis.
        _contentSize = vertical ? CGSize(width: max(0, crossLength), height: position) : CGSize(width: position, height: max(0, crossLength))
    }

    /// The headers' and footers' frames with pinning applied.
    private func _pinned(_ a: UICollectionViewLayoutAttributes, header: Bool, in section: _SectionLayout) -> UICollectionViewLayoutAttributes {
        guard let cv = collectionView, header ? sectionHeadersPinToVisibleBounds : sectionFootersPinToVisibleBounds else { return a }
        let vertical = scrollDirection == .vertical
        let inset = cv.adjustedContentInset
        let b = cv.bounds
        let copy = a.copy() as! UICollectionViewLayoutAttributes
        var f = copy.frame
        if vertical {
            if header {
                let limit = (section.footer?.frame.minY ?? section.end) - f.height
                f.origin.y = min(max(f.minY, b.minY + inset.top), max(f.minY, limit))
            } else {
                let limit = (section.header?.frame.maxY ?? section.start)
                f.origin.y = max(min(f.minY, b.maxY - inset.bottom - f.height), limit)
            }
        } else {
            if header {
                let limit = (section.footer?.frame.minX ?? section.end) - f.width
                f.origin.x = min(max(f.minX, b.minX + inset.left), max(f.minX, limit))
            } else {
                let limit = (section.header?.frame.maxX ?? section.start)
                f.origin.x = max(min(f.minX, b.maxX - inset.right - f.width), limit)
            }
        }
        copy.frame = f
        copy.zIndex = 1024
        return copy
    }

    open override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        let vertical = scrollDirection == .vertical
        let lo = vertical ? rect.minY : rect.minX, hi = vertical ? rect.maxY : rect.maxX
        var result: [UICollectionViewLayoutAttributes] = []
        for section in _sections where section.end >= lo && section.start <= hi {
            if let h = section.header {
                let a = _pinned(h, header: true, in: section)
                if a.frame.intersects(rect) { result.append(a) }
            }
            // Items are in order along the scrolling axis: binary search the first that may show.
            let items = section.items
            var first = 0, last = items.count
            while first < last {
                let mid = (first + last) / 2
                if (vertical ? items[mid].frame.maxY : items[mid].frame.maxX) < lo { first = mid + 1 } else { last = mid }
            }
            // Items in a line can differ in size, so step back to the start of that line.
            while first > 0, (vertical ? items[first - 1].frame.maxY : items[first - 1].frame.maxX) >= lo { first -= 1 }
            var i = first
            while i < items.count, (vertical ? items[i].frame.minY : items[i].frame.minX) <= hi {
                if items[i].frame.intersects(rect) { result.append(items[i]) }
                i += 1
            }
            if let f = section.footer {
                let a = _pinned(f, header: false, in: section)
                if a.frame.intersects(rect) { result.append(a) }
            }
        }
        return result
    }

    open override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        guard indexPath.section < _sections.count, indexPath.item < _sections[indexPath.section].items.count else { return nil }
        return _sections[indexPath.section].items[indexPath.item]
    }

    open override func layoutAttributesForSupplementaryView(ofKind elementKind: String, at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        guard indexPath.section < _sections.count else { return nil }
        let section = _sections[indexPath.section]
        switch elementKind {
        case UICollectionView.elementKindSectionHeader: return section.header.map { _pinned($0, header: true, in: section) }
        case UICollectionView.elementKindSectionFooter: return section.footer.map { _pinned($0, header: false, in: section) }
        default: return nil
        }
    }

    /// Pinned headers and footers move as the content scrolls.
    open override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        guard let cv = collectionView else { return false }
        return newBounds.size != cv.bounds.size
    }

    // MARK: @generated stubs begin UICollectionViewFlowLayout
    // MARK: @generated stubs end
}
