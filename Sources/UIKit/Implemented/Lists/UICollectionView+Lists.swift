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

// MARK: - List backgrounds and self-sizing

extension UICollectionView {
    /// A list layout's background color, while the app hasn't set one of its own (nil: the default).
    func _applyLayoutBackgroundColor(_ color: UIColor?) {
        let current = backgroundColor
        let untouched = current === _defaultBackgroundColor || (current != nil && current === _appliedLayoutBackground)
        guard untouched else { return }
        let new = color ?? _defaultBackgroundColor
        _appliedLayoutBackground = color
        if current !== new { _withoutAppearanceTracking { backgroundColor = new } }
    }

    /// A self-sizing supplementary view's measured size, if it has been measured.
    func _measuredSupplementarySize(kind: String, at indexPath: IndexPath) -> CGSize? {
        _supplementarySizes[_ElementKey(kind: kind, indexPath: indexPath)]
    }

    /// Measures the compositional layout's estimated items and supplementaries about to show; when one's
    /// size differs from the estimate, lays out again keeping the first visible item where it was on screen.
    func _measureCompositionalItems(_ layout: UICollectionViewCompositionalLayout) -> Bool {
        guard !layout._unmeasuredItems.isEmpty || !layout._unmeasuredSupplementaries.isEmpty else { return false }
        let all = layout.layoutAttributesForElements(in: bounds) ?? []
        let visible = all.filter { $0.representedElementCategory == .cell && _isValid($0.indexPath) }.sorted { $0.indexPath < $1.indexPath }
        var changed = false
        for a in visible {
            guard layout._unmeasuredItems[a.indexPath] != nil, let size = _measureItem(a) else { continue }
            if abs(size.width - a.size.width) > 0.01 || abs(size.height - a.size.height) > 0.01 { changed = true }
        }
        for a in all where a.representedElementCategory == .supplementaryView {
            let key = UICollectionViewCompositionalLayout._SupplementaryKey(kind: a.representedElementKind ?? "", indexPath: a.indexPath)
            guard layout._unmeasuredSupplementaries[key] != nil, let size = _measureSupplementary(a) else { continue }
            if abs(size.width - a.size.width) > 0.01 || abs(size.height - a.size.height) > 0.01 { changed = true }
        }
        guard changed else { return false }
        let vertical = layout.configuration.scrollDirection == .vertical
        let anchor = visible.first(where: { $0._orthogonalSection == nil }).map { ($0.indexPath, $0.frame.origin) }
        _layoutInvalid = true
        _prepareIfNeeded()
        // Items above the visible ones that changed size don't move what's on screen (unless at the top).
        if let (ip, old) = anchor, let new = layout.layoutAttributesForItem(at: ip)?.frame.origin {
            var o = contentOffset
            let atStart = vertical ? o.y <= _minOffset.y + 0.5 : o.x <= _minOffset.x + 0.5
            if !atStart { if vertical { o.y += new.y - old.y } else { o.x += new.x - old.x } }
            if o != contentOffset { contentOffset = o }
        }
        return true
    }

    /// A cell's size for its attributes: the data source configures one, which sizes itself along the
    /// axes the layout leaves to it.
    private func _measureItem(_ a: UICollectionViewLayoutAttributes) -> CGSize? {
        if let size = _measuredItemSize(at: a.indexPath) { return size }
        guard let ds = dataSource else { return nil }
        let ip = a.indexPath
        let visible = _visibleCellsByIndexPath[ip]
        if let visible { _reconfiguring[ip] = visible }
        let cell = _cellFromDataSource(ds, for: a, measuring: true)
        _reconfiguring[ip] = nil
        cell._listInfo = a._listInfo
        cell._setEditing(isEditing, animated: false)
        cell.frame = CGRect(origin: .zero, size: a.size)
        cell.layoutIfNeeded()
        let size = cell.preferredLayoutAttributesFitting(a).size
        if cell !== visible { _enqueue(cell) }
        _sizeCache[ip] = size
        return size
    }

    private func _measureSupplementary(_ a: UICollectionViewLayoutAttributes) -> CGSize? {
        let kind = a.representedElementKind ?? ""
        let key = _ElementKey(kind: kind, indexPath: a.indexPath)
        if let size = _supplementarySizes[key] { return size }
        let view: UICollectionReusableView
        var made = false
        if let existing = _visibleSupplementary[key] {
            view = existing
        } else {
            guard let ds = dataSource, let v = _supplementaryFromDataSource(ds, for: a, measuring: true) else { return nil }
            v._elementKind = kind
            view = v
            made = true
        }
        if let cell = view as? UICollectionViewCell { cell._listInfo = a._listInfo }
        view.frame = CGRect(origin: .zero, size: a.size)
        view.layoutIfNeeded()
        let size = view.preferredLayoutAttributesFitting(a).size
        if made {
            // Kept on screen if it shows (the tiling adopts it), otherwise queued for reuse.
            _visibleSupplementary[key] = view
            _insertSupplementaryForMeasurement(view)
        }
        _supplementarySizes[key] = size
        return size
    }

    private func _insertSupplementaryForMeasurement(_ view: UICollectionReusableView) {
        if let i = subviews.firstIndex(where: { $0 is _UIScrollViewScrollIndicator }) { insertSubview(view, at: i) } else { addSubview(view) }
    }

    // MARK: Presentation

    /// The frame (and z position) a view shows at: orthogonal sections' cells in their scroll view's
    /// coordinates, a swiped row moved sideways, a moving item under the finger.
    func _presented(_ a: UICollectionViewLayoutAttributes, for view: UICollectionReusableView) -> UICollectionViewLayoutAttributes {
        var result = a
        func copy() -> UICollectionViewLayoutAttributes {
            if result === a { result = a.copy() as! UICollectionViewLayoutAttributes }
            return result
        }
        if let s = a._orthogonalSection, let scroller = _orthogonalScrollers[s], view.superview === scroller {
            let c = copy()
            c.frame = convert(a.frame, to: scroller)
        }
        let dx = _swipeController.displacement(for: view)
        if dx != 0 { let c = copy(); c.frame = c.frame.offsetBy(dx: dx, dy: 0) }
        if let m = _movement, view === m.cell {
            let moving = collectionViewLayout.layoutAttributesForInteractivelyMovingItem(at: m.current, withTargetPosition: m.position)
            let c = copy()
            c.center = moving.center
            c.size = moving.size == .zero ? c.size : moving.size
            c.alpha = moving.alpha
            c.transform = moving.transform
            c.zIndex = 1000
        }
        if !_dropGaps.isEmpty, a.representedElementCategory == .cell, let shifted = _dropGapFrame(for: a.indexPath) {
            let c = copy()
            c.frame = shifted
        }
        return result
    }

    /// The data source's index path for a presented one (they differ while an item is being moved).
    func _dataIndexPath(_ ip: IndexPath) -> IndexPath {
        guard let m = _movement, ip.count == 2 else { return ip }
        if ip == m.current { return m.original }
        // Without the moving item at its current place...
        var section = ip.section, item = ip.item
        if section == m.current.section && item > m.current.item { item -= 1 }
        // ...then with it back at its original place.
        if section == m.original.section && item >= m.original.item { item += 1 }
        section = ip.section
        return IndexPath(item: item, section: section)
    }

    // MARK: Orthogonal sections

    /// Keeps a scroll view over each orthogonal section's strip, sized to its content and scrolled to the
    /// offset the layout remembers.
    func _updateOrthogonalScrollers() {
        guard let layout = collectionViewLayout as? UICollectionViewCompositionalLayout else {
            for (_, v) in _orthogonalScrollers { v.removeFromSuperview() }
            _orthogonalScrollers = [:]
            return
        }
        let vertical = layout.configuration.scrollDirection == .vertical
        var live = Set<Int>()
        for section in layout._sections where section.orthogonal {
            live.insert(section.index)
            let scroller: _UICollectionViewOrthogonalScrollView
            if let existing = _orthogonalScrollers[section.index] {
                scroller = existing
            } else {
                scroller = _UICollectionViewOrthogonalScrollView(collectionView: self, section: section.index)
                _orthogonalScrollers[section.index] = scroller
                if let i = subviews.firstIndex(where: { v in v is _UIScrollViewScrollIndicator || (v is UICollectionReusableView && !(v is UICollectionViewCell)) }) {
                    insertSubview(scroller, at: i)
                } else {
                    addSubview(scroller)
                }
            }
            scroller._isUpdating = true
            if scroller.frame != section.band { scroller.frame = section.band }
            let content = vertical ? CGSize(width: section.contentLength, height: section.band.height)
                : CGSize(width: section.band.width, height: section.contentLength)
            if scroller.contentSize != content { scroller.contentSize = content }
            let insets = vertical ? UIEdgeInsets(top: 0, left: section.leadingInset, bottom: 0, right: section.trailingInset)
                : UIEdgeInsets(top: section.leadingInset, left: 0, bottom: section.trailingInset, right: 0)
            if scroller.contentInset != insets { scroller.contentInset = insets }
            let behavior = section.section.orthogonalScrollingBehavior
            scroller.showsHorizontalScrollIndicator = vertical && behavior == .continuous
            scroller.showsVerticalScrollIndicator = !vertical && behavior == .continuous
            scroller.alwaysBounceHorizontal = vertical
            scroller.alwaysBounceVertical = !vertical
            scroller.isPagingEnabled = behavior == .paging
            // Only a rate that isn't the theme's counts as the app's.
            let rate: UIScrollView.DecelerationRate = behavior == .continuous || behavior == .paging ? .normal : .fast
            if scroller.decelerationRate != rate { scroller.decelerationRate = rate }
            switch section.section.orthogonalScrollingProperties.bounce {
            case .never: scroller.bounces = false
            default: scroller.bounces = true
            }
            let offset = layout._orthogonalOffsets[section.index] ?? -section.leadingInset
            let wanted = vertical ? CGPoint(x: offset, y: 0) : CGPoint(x: 0, y: offset)
            if !scroller.isTracking && !scroller.isDecelerating && scroller.contentOffset != wanted { scroller.contentOffset = wanted }
            scroller._isUpdating = false
        }
        for (s, v) in _orthogonalScrollers where !live.contains(s) {
            v.removeFromSuperview()
            _orthogonalScrollers[s] = nil
        }
    }

    /// Scrolls an orthogonal section sideways so its item at `indexPath` shows where `position` asks (the
    /// nearest edge when it names no side), before the collection view itself scrolls to the section.
    func _scrollOrthogonalSection(toItemAt indexPath: IndexPath, at position: UICollectionView.ScrollPosition, animated: Bool) {
        guard let layout = collectionViewLayout as? UICollectionViewCompositionalLayout,
              let a = layoutAttributesForItem(at: indexPath), let s = a._orthogonalSection else { return }
        _updateOrthogonalScrollers()
        guard let scroller = _orthogonalScrollers[s] else { return }
        let vertical = layout.configuration.scrollDirection == .vertical
        let current = vertical ? scroller.contentOffset.x : scroller.contentOffset.y
        // The item's span in the scroller's content, and the scroller's visible length and insets.
        let shown = convert(a.frame, to: scroller)
        let lo = vertical ? shown.minX : shown.minY, hi = vertical ? shown.maxX : shown.maxY
        let length = vertical ? scroller.bounds.width : scroller.bounds.height
        let lead = vertical ? scroller.contentInset.left : scroller.contentInset.top
        let trail = vertical ? scroller.contentInset.right : scroller.contentInset.bottom
        let content = vertical ? scroller.contentSize.width : scroller.contentSize.height
        var wanted = current
        if position.contains(vertical ? .left : .top) { wanted = lo - lead }
        else if position.contains(vertical ? .centeredHorizontally : .centeredVertically) { wanted = (lo + hi) / 2 - length / 2 }
        else if position.contains(vertical ? .right : .bottom) { wanted = hi - length + trail }
        else if lo - lead < current { wanted = lo - lead }
        else if hi + trail > current + length { wanted = hi - length + trail }
        wanted = min(max(wanted, -lead), max(-lead, content + trail - length))
        guard abs(wanted - current) > 0.01 else { return }
        scroller.setContentOffset(vertical ? CGPoint(x: wanted, y: 0) : CGPoint(x: 0, y: wanted), animated: animated)
    }

    /// An orthogonal section scrolled: the layout learns the offset and the cells are placed again.
    func _orthogonalScrollerDidScroll(_ scroller: _UICollectionViewOrthogonalScrollView) {
        guard let layout = collectionViewLayout as? UICollectionViewCompositionalLayout else { return }
        let vertical = layout.configuration.scrollDirection == .vertical
        var o = vertical ? scroller.contentOffset.x : scroller.contentOffset.y
        // Moved by the app rather than a drag or an animation: a paging section goes to its nearest page at the
        // next layout, as on iOS.
        if !scroller._isUpdating, !scroller.isTracking, !scroller._isMoving {
            o = layout._snappedOrthogonalOffset(section: scroller.section, offset: o)
        }
        guard layout._orthogonalOffsets[scroller.section] != o else { return }
        layout._orthogonalOffsets[scroller.section] = o
        setNeedsLayout()
    }

    // MARK: Update animations

    /// Starts recording an update to animate, when animations apply (a view in a window, not suppressed).
    func _beginUpdateAnimation() -> _CollectionUpdateAnimation? {
        guard !_suppressUpdateAnimation, window != nil else { return nil }
        let animation = _pendingUpdateAnimation ?? _CollectionUpdateAnimation()
        animation.knownCells = Set(_visibleCellsByIndexPath.values.map(ObjectIdentifier.init))
        return animation
    }

    /// After an update's layout: surviving cells glide from their old frames, new ones fade in, removed
    /// ones fade out where they were.
    func _runPendingUpdateAnimation() {
        guard let animation = _pendingUpdateAnimation else { return }
        _pendingUpdateAnimation = nil
        var moves: [(UIView, CGRect)] = []
        var appearing: [(UIView, CGRect, CGFloat, CGAffineTransform)] = []
        for (ip, cell) in _visibleCellsByIndexPath {
            if let old = animation.oldFrames[ip], animation.knownCells.contains(ObjectIdentifier(cell)) {
                let new = cell.frame
                let oldInContainer = animation.oldSuperviews[ip].flatMap { $0 }.map { cell.superview?.convert(old, from: $0) ?? old } ?? old
                if oldInContainer != new && (_movement == nil || cell !== _movement?.cell) {
                    UIView.performWithoutAnimation { cell.frame = oldInContainer }
                    moves.append((cell, new))
                }
            } else if !animation.knownCells.contains(ObjectIdentifier(cell)) {
                // An appearing item starts from the layout's initial attributes (by default, faded out in
                // place).
                let final = (cell.frame, cell.alpha, cell.transform)
                let initial = collectionViewLayout.initialLayoutAttributesForAppearingItem(at: ip)
                UIView.performWithoutAnimation {
                    if let initial {
                        cell.frame = cell.superview?.convert(initial.frame, from: self) ?? initial.frame
                        cell.alpha = initial.alpha
                        cell.transform = initial.transform
                    } else {
                        cell.alpha = 0
                    }
                }
                appearing.append((cell, final.0, final.1, final.2))
            }
        }
        // A disappearing item ends at the layout's final attributes (by default, fading out where it was).
        let removed = animation.removed
        var disappearing: [(UIView, UICollectionViewLayoutAttributes?)] = []
        for cell in removed {
            let ip = animation.removedIndexPaths[ObjectIdentifier(cell)]
            disappearing.append((cell, ip.flatMap { collectionViewLayout.finalLayoutAttributesForDisappearingItem(at: $0) }))
        }
        let completions = animation.completions
        UIView.animate(withDuration: 0.3, delay: 0, options: .allowUserInteraction, animations: {
            for (v, f) in moves { v.frame = f }
            for (v, frame, alpha, transform) in appearing {
                v.transform = transform
                v.frame = frame
                v.alpha = alpha
            }
            for (v, final) in disappearing {
                if let final {
                    v.frame = v.superview?.convert(final.frame, from: self) ?? final.frame
                    v.alpha = final.alpha
                    v.transform = final.transform
                } else {
                    v.alpha = 0
                }
            }
        }, completion: { [weak self] finished in
            guard let self else { return }
            for cell in removed where !self._visibleCellsByIndexPath.values.contains(where: { $0 === cell }) {
                cell.alpha = 1
                cell.transform = .identity
                self._enqueue(cell)
            }
            for c in completions { c(finished) }
        })
    }

    // MARK: Prefetching

    /// Tells the prefetch data source about the items within a screen of the visible ones, and cancels the
    /// ones that left that range.
    func _prefetchIfNeeded() {
        guard isPrefetchingEnabled, let prefetcher = prefetchDataSource else { return }
        let vertical: Bool
        if let flow = collectionViewLayout as? UICollectionViewFlowLayout { vertical = flow.scrollDirection == .vertical }
        else if let c = collectionViewLayout as? UICollectionViewCompositionalLayout { vertical = c.configuration.scrollDirection == .vertical }
        else { vertical = true }
        // Like iOS, looks one screen ahead in the direction the content is scrolling; at rest, nothing changes.
        let b = bounds
        // The first look is ahead, past the visible items; after that, the way the content moved.
        let delta = _prefetchOffset.map { vertical ? b.minY - $0.y : b.minX - $0.x } ?? 1
        _prefetchOffset = b.origin
        guard delta != 0 else { return }
        let length = vertical ? b.height : b.width
        let along = delta > 0 ? length : -length
        let ahead = vertical ? b.union(b.offsetBy(dx: 0, dy: along)) : b.union(b.offsetBy(dx: along, dy: 0))
        let near = Set((collectionViewLayout.layoutAttributesForElements(in: ahead) ?? [])
            .filter { $0.representedElementCategory == .cell && _isValid($0.indexPath) }.map(\.indexPath))
            .subtracting(_visibleCellsByIndexPath.keys)
        let new = near.subtracting(_prefetched).sorted()
        let gone = _prefetched.subtracting(near).subtracting(_visibleCellsByIndexPath.keys).sorted()
        _prefetched = near
        if !new.isEmpty { prefetcher.collectionView(self, prefetchItemsAt: new) }
        if !gone.isEmpty {
            _OptionalRequirement.probe { prefetcher.collectionView(self, cancelPrefetchingForItemsAt: gone) }
        }
    }

    // MARK: Outlines

    /// Expands or collapses an outline item through the diffable data source; false when there's none.
    func _toggleOutline(at ip: IndexPath) -> Bool { _outlineToggle?(ip) ?? false }

    // MARK: Swipe actions

    func _revealSwipeActions(at ip: IndexPath, leading: Bool) { _swipeController.reveal(at: ip, leading: leading) }

    // MARK: Interactive movement

    func _beginMovement(at ip: IndexPath) -> Bool {
        guard _movement == nil, let ds = dataSource else { return false }
        _prepareIfNeeded()
        guard _isValid(ip) else { return false }
        if let can = _OptionalRequirement.probe({ ds.collectionView(self, canMoveItemAt: ip) }) {
            if !can { return false }
        } else if _OptionalRequirement.probe({ ds.collectionView(self, moveItemAt: ip, to: ip) }) == nil {
            // Without `canMoveItemAt`, items move when the data source implements `moveItemAt` (moving one
            // onto itself, to find out, changes nothing).
            return false
        }
        _swipeController.close(animated: false)
        let cell = _visibleCellsByIndexPath[ip]
        let center = cell.map { $0.superview === self ? $0.center : convert($0.center, from: $0.superview) }
            ?? layoutAttributesForItem(at: ip)?.center ?? .zero
        let counts = (0..<numberOfSections).map { numberOfItems(inSection: $0) }
        _movement = _CollectionMovement(original: ip, cell: cell, position: center, counts: counts)
        if let cell, cell.superview !== self {
            // Moves in the collection view itself, above the other cells.
            let f = convert(cell.frame, from: cell.superview)
            addSubview(cell)
            cell.frame = f
        } else if let cell {
            bringSubviewToFront(cell)
        }
        cell?._isReordering = true
        return true
    }

    func _updateMovement(to position: CGPoint) {
        guard let m = _movement else { return }
        m.position = position
        defer { setNeedsLayout() }
        // The layout says where it would go: by default, the item under the point (other than the moving one).
        let hit = collectionViewLayout.targetIndexPath(forInteractivelyMovingItem: m.current, withPosition: position)
        guard hit != m.current, _isValid(hit) else { return }
        var proposed = hit
        if let d = delegate as? any UICollectionViewDelegate {
            if let t = _OptionalRequirement.probe({ d.collectionView(self, targetIndexPathForMoveOfItemFromOriginalIndexPath: m.original,
                                                                     atCurrentIndexPath: m.current, toProposedIndexPath: hit) }) {
                proposed = t
            } else if let t = _OptionalRequirement.probe({ d.collectionView(self, targetIndexPathForMoveFromItemAt: m.current, toProposedIndexPath: hit) }) {
                proposed = t
            }
        }
        guard proposed != m.current, proposed.count == 2, proposed.section >= 0, proposed.section < m.counts.count else { return }
        var updates = _ListUpdates()
        updates.deleteItems([m.current])
        updates.insertItems([proposed])
        if proposed.section != m.current.section {
            var counts = (0..<numberOfSections).map { numberOfItems(inSection: $0) }
            counts[m.current.section] -= 1
            counts[proposed.section] += 1
            _setMovementCounts(counts)
        }
        m.previous = m.current
        m.current = proposed
        collectionViewLayout.invalidateLayout(with: collectionViewLayout.invalidationContext(
            forInteractivelyMovingItems: [proposed], withTargetPosition: position, previousIndexPaths: [m.previous], previousPosition: position))
        _remapPresentation(updates)
        layoutIfNeeded()
    }

    func _endMovement(commit: Bool) {
        guard let m = _movement else { return }
        let cell = m.cell
        let finalFrame: CGRect?
        if commit && m.current != m.original {
            _movement = nil
            _countsValid = false
            dataSource?.collectionView(self, moveItemAt: m.original, to: m.current)
            _ensureCounts()
        } else if m.current != m.original {
            var updates = _ListUpdates()
            updates.deleteItems([m.current])
            updates.insertItems([m.original])
            m.previous = m.current
            m.current = m.original
            _setMovementCounts(m.counts)
            _remapPresentation(updates)
            _movement = nil
            _countsValid = false
            _ensureCounts()
        } else {
            _movement = nil
        }
        collectionViewLayout.invalidateLayout(with: collectionViewLayout.invalidationContextForEndingInteractiveMovementOfItems(
            toFinalIndexPaths: [commit ? m.current : m.original], previousIndexPaths: [m.original], movementCancelled: !commit))
        _layoutInvalid = true
        setNeedsLayout()
        let from = cell?.frame
        layoutIfNeeded()
        finalFrame = cell?.frame
        cell?._isReordering = false
        // The cell settles into its slot.
        if let cell, let from, let finalFrame, from != finalFrame, window != nil {
            UIView.performWithoutAnimation { cell.frame = from }
            UIView.animate(withDuration: 0.25, delay: 0, options: .allowUserInteraction) { cell.frame = finalFrame }
        }
    }

    /// A list reorder control's drag: the item follows the finger vertically.
    func _beginListReorder(at ip: IndexPath, touch: CGPoint) {
        guard _beginMovement(at: ip), let m = _movement else { return }
        m.touchOffset = CGPoint(x: touch.x - m.position.x, y: touch.y - m.position.y)
        m.lockedX = m.position.x
    }

    func _reorderTarget(for point: CGPoint) -> CGPoint {
        guard let m = _movement else { return point }
        return CGPoint(x: m.lockedX ?? point.x - m.touchOffset.x, y: point.y - m.touchOffset.y)
    }

    /// The standard long press that moves items (`installsStandardGestureForInteractiveMovement`).
    func _installReorderGesture(_ install: Bool) {
        if !install {
            if let g = _reorderGesture { removeGestureRecognizer(g) }
            _reorderGesture = nil
            return
        }
        guard _reorderGesture == nil else { return }
        let g = UILongPressGestureRecognizer(target: nil, action: nil)
        g.addTarget { [weak self] g in
            guard let self else { return }
            let p = g.location(in: self)
            switch g.state {
            case .began:
                guard let ip = self.indexPathForItem(at: p) else { return }
                if self.beginInteractiveMovementForItem(at: ip), let m = self._movement {
                    m.touchOffset = CGPoint(x: p.x - m.position.x, y: p.y - m.position.y)
                }
            case .changed:
                self.updateInteractiveMovementTargetPosition(self._reorderTarget(for: p))
            case .ended:
                self.endInteractiveMovement()
            default:
                self.cancelInteractiveMovement()
            }
        }
        addGestureRecognizer(g)
        _reorderGesture = g
    }
}

/// An item being moved by the user (interactive movement).
@MainActor final class _CollectionMovement {
    let original: IndexPath
    var current: IndexPath
    var previous: IndexPath
    weak var cell: UICollectionViewCell?
    /// The moving cell's center, in the collection view's coordinates.
    var position: CGPoint
    /// The item counts when the movement began.
    let counts: [Int]
    var touchOffset = CGPoint.zero
    var lockedX: CGFloat?

    init(original: IndexPath, cell: UICollectionViewCell?, position: CGPoint, counts: [Int]) {
        self.original = original
        current = original
        previous = original
        self.cell = cell
        self.position = position
        self.counts = counts
    }
}

/// An update's cells before it happened, to animate from.
@MainActor final class _CollectionUpdateAnimation {
    var oldFrames: [IndexPath: CGRect] = [:]
    var oldSuperviews: [IndexPath: UIView?] = [:]
    var knownCells = Set<ObjectIdentifier>()
    var removed: [UICollectionViewCell] = []
    /// Where each removed cell was, for the layout's final attributes.
    var removedIndexPaths: [ObjectIdentifier: IndexPath] = [:]
    /// Run when the animation ends (a layout change's completion).
    var completions: [(Bool) -> Void] = []
}

/// The scroll view an orthogonal section's cells scroll in.
@MainActor final class _UICollectionViewOrthogonalScrollView: UIScrollView, UIScrollViewDelegate {
    private weak var collectionView: UICollectionView?
    let section: Int
    var _isUpdating = false
    private var dragStart: CGFloat = 0

    init(collectionView: UICollectionView, section: Int) {
        self.collectionView = collectionView
        self.section = section
        super.init(frame: .zero)
        backgroundColor = nil
        contentInsetAdjustmentBehavior = .never
        scrollsToTop = false
        clipsToBounds = false
        delegate = self
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) isn't supported") }

    private var vertical: Bool {
        ((collectionView?.collectionViewLayout as? UICollectionViewCompositionalLayout)?.configuration.scrollDirection ?? .vertical) == .vertical
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !_isUpdating else { return }
        collectionView?._orthogonalScrollerDidScroll(self)
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        dragStart = vertical ? contentOffset.x : contentOffset.y
    }

    /// Group paging and leading-boundary sections come to rest on a group.
    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        guard let layout = collectionView?.collectionViewLayout as? UICollectionViewCompositionalLayout else { return }
        let v = vertical
        let proposed = v ? targetContentOffset.pointee.x : targetContentOffset.pointee.y
        let current = v ? contentOffset.x : contentOffset.y
        let speed = (v ? velocity.x : velocity.y) * 1000
        let length = v ? bounds.width : bounds.height
        let target = layout._orthogonalTarget(section: section, proposed: proposed, current: current, start: dragStart, velocity: speed, visibleLength: length)
        if v { targetContentOffset.pointee.x = target } else { targetContentOffset.pointee.y = target }
    }
}

extension UICollectionViewListCell {
    /// Whether the cell is a header: the list's first-item header, or one showing a header content
    /// configuration (`sidebarHeader()` and the like). An `.automatic` outline disclosure takes the header
    /// style then, as on iOS.
    var _isConfiguredAsHeader: Bool {
        if _listInfo?.role == .header { return true }
        return (contentConfiguration as? UIListContentConfiguration)?._style == .header
    }

    /// A header-style outline disclosure makes the whole row toggle when tapped.
    var _togglesOutlineOnTap: Bool {
        accessories.contains { a in
            guard case .outlineDisclosure = a._type, a._action == nil, a._isDisplayed(editing: _isEditing) else { return false }
            switch a._outlineStyle {
            case .header: return true
            case .cell: return false
            case .automatic: return _isConfiguredAsHeader
            }
        }
    }
}

// MARK: - Swipe actions owner

extension UICollectionView: _UISwipeActionsOwner {
    package func _swipeConfiguration(at indexPath: IndexPath, leading: Bool) -> UISwipeActionsConfiguration? {
        guard let layout = collectionViewLayout as? UICollectionViewCompositionalLayout,
              let section = layout._sections.first(where: { $0.index == indexPath.section }), let list = section.section._list else { return nil }
        let provider = leading ? list.configuration.leadingSwipeActionsConfigurationProvider : list.configuration.trailingSwipeActionsConfigurationProvider
        return provider?(indexPath)
    }

    package func _swipeIndexPath(at point: CGPoint) -> IndexPath? { indexPathForItem(at: point) }

    package func _swipeCell(at indexPath: IndexPath) -> UIView? { cellForItem(at: indexPath) }

    package func _swipeStateDidChange(_ cell: UIView, swiped: Bool) {
        (cell as? UICollectionViewCell)?._isSwiped = swiped
        if !swiped { setNeedsLayout() }
    }
}
