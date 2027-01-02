import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import UIKitPlatform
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

/// A scroll view whose layout object (`UICollectionViewFlowLayout`, or any `UICollectionViewLayout`
/// subclass) places its cells and supplementary views. As in `UITableView`, only the elements the layout
/// returns for the visible rect exist as views; the rest wait in per-identifier reuse queues.
@preconcurrency @MainActor open class UICollectionView: UIScrollView, UIDataSourceTranslating, UISpringLoadedInteractionSupporting {

    // MARK: Init

    public init(frame: CGRect, collectionViewLayout layout: UICollectionViewLayout) {
        _layout = layout
        super.init(frame: frame)
        _collectionSetup()
    }

    public override init(frame: CGRect) {
        _layout = UICollectionViewFlowLayout()
        super.init(frame: frame)
        _collectionSetup()
    }

    public required init?(coder: NSCoder) {
        // Typed, so a document's custom layout isn't read as a flow layout (the default's type).
        _layout = coder._interfaceBuilderValue("collectionViewLayout", as: UICollectionViewLayout.self) ?? UICollectionViewFlowLayout()
        super.init(coder: coder)
        _collectionSetup()
    }

    private func _collectionSetup() {
        _ListContextMenu.install(on: self)
        let background = UIColor.systemBackground
        _defaultBackgroundColor = background
        _withoutAppearanceTracking { backgroundColor = background }
        _layout._collectionView = self
    }

    // MARK: List and editing state

    /// The background the collection view started with; a list layout replaces it with its own until the
    /// app sets another.
    var _defaultBackgroundColor: UIColor?
    var _appliedLayoutBackground: UIColor?
    /// Orthogonal sections' scroll views, by section.
    var _orthogonalScrollers: [Int: _UICollectionViewOrthogonalScrollView] = [:]
    /// Set by a diffable data source with section snapshots: toggles an outline item, and reads its state.
    var _outlineToggle: ((IndexPath) -> Bool)?
    var _outlineState: ((IndexPath) -> (hasChildren: Bool, isExpanded: Bool)?)?
    /// Set by a diffable data source applying a snapshot without animating.
    var _suppressUpdateAnimation = false
    var _pendingUpdateAnimation: _CollectionUpdateAnimation?
    var _movement: _CollectionMovement?
    lazy var _swipeController = _UISwipeActionsController(owner: self)
    var _prefetched = Set<IndexPath>()
    /// The scroll position prefetching last looked from, to tell which way the content is moving.
    var _prefetchOffset: CGPoint?
    var _reorderGesture: UILongPressGestureRecognizer?
    /// The interactive layout transition in progress, and the update items of the batch update being laid out.
    var _interactiveTransition: _InteractiveLayoutTransition?
    var _pendingUpdateItems: [UICollectionViewUpdateItem]?

    // MARK: Configuration

    private var _layout: UICollectionViewLayout

    open var collectionViewLayout: UICollectionViewLayout {
        get { _layout }
        set { setCollectionViewLayout(newValue, animated: false) }
    }

    open func setCollectionViewLayout(_ layout: UICollectionViewLayout, animated: Bool) {
        setCollectionViewLayout(layout, animated: animated, completion: nil)
    }

    /// Animated, the cells glide from their places in the old layout to the new one (see
    /// `_runPendingUpdateAnimation`), and `completion` runs when they get there.
    open func setCollectionViewLayout(_ layout: UICollectionViewLayout, animated: Bool, completion: ((Bool) -> Void)? = nil) {
        guard layout !== _layout else { completion?(true); return }
        let old = _layout
        let animation = animated ? _beginUpdateAnimation() : nil
        if let animation {
            for (ip, cell) in _visibleCells {
                animation.oldFrames[ip] = cell.frame
                animation.oldSuperviews[ip] = cell.superview
            }
            old.prepareForTransition(to: layout)
            layout._collectionView = self
            layout.prepareForTransition(from: old)
        }
        _installLayout(layout)
        if let animation {
            animation.completions.append { _ in
                old.finalizeLayoutTransition()
                layout.finalizeLayoutTransition()
            }
            if let completion { animation.completions.append(completion) }
            _pendingUpdateAnimation = animation
        } else if let completion {
            DispatchQueue.main.async { completion(true) }
        }
    }

    /// Swaps the layout in, telling the on-screen views, and lays out again.
    func _installLayout(_ layout: UICollectionViewLayout) {
        let old = _layout
        if old._collectionView === self && !(layout is UICollectionViewTransitionLayout) { old._collectionView = nil }
        _layout = layout
        layout._collectionView = self
        for v in Array(_visibleCells.values) as [UICollectionReusableView] + Array(_visibleSupplementary.values) {
            v.willTransition(from: old, to: layout)
            v.didTransition(from: old, to: layout)
        }
        _layoutInvalid = true
        // A layout that cached its elements for another collection view (or none) starts over.
        layout._invalidate(everything: true, dataSourceCounts: true)
        setNeedsLayout()
    }

    open weak var dataSource: (any UICollectionViewDataSource)? {
        didSet { reloadData() }
    }

    var _delegate: (any UICollectionViewDelegate)? { delegate as? any UICollectionViewDelegate }

    open weak var prefetchDataSource: (any UICollectionViewDataSourcePrefetching)?
    open var isPrefetchingEnabled = true
    open var remembersLastFocusedIndexPath = false
    open var selectionFollowsFocus = false
    open var allowsFocus = false
    open var allowsFocusDuringEditing = false
    /// On by default, as `UIDragInteraction.isEnabledByDefault` is here (see ListDragDrop.swift).
    open var dragInteractionEnabled = UIDragInteraction.isEnabledByDefault { didSet { _updateDragDrop() } }
    open weak var dragDelegate: (any UICollectionViewDragDelegate)? { didSet { _updateDragDrop() } }
    open weak var dropDelegate: (any UICollectionViewDropDelegate)? { didSet { _updateDragDrop() } }
    open var hasActiveDrag: Bool { _dragDrop.hasActiveDrag }
    open var hasActiveDrop: Bool { _dragDrop.hasActiveDrop }
    /// Drag and drop's interactions, gaps and placeholders.
    lazy var _dragDrop = _ListDragDropState()
    /// Items pushed along to open a space for a drop, by the index path the space is at.
    var _dropGaps: [IndexPath] = []
    open var isSpringLoaded = false
    open var isEditing = false {
        didSet {
            guard isEditing != oldValue else { return }
            _swipeController.close(animated: true)
            for cell in _visibleCells.values { cell._setEditing(isEditing, animated: window != nil) }
        }
    }
    open var reorderingCadence: UICollectionView.ReorderingCadence = .immediate
    open var selfSizingInvalidation: UICollectionView.SelfSizingInvalidation = .enabled

    open var backgroundView: UIView? {
        didSet {
            guard backgroundView !== oldValue else { return }
            oldValue?.removeFromSuperview()
            if let v = backgroundView { insertSubview(v, at: 0) }
            setNeedsLayout()
        }
    }

    // MARK: Registration and reuse

    struct _ElementKey: Hashable {
        var kind: String
        var indexPath: IndexPath
    }

    private var _cellClasses: [String: UICollectionViewCell.Type] = [:]
    private var _supplementaryClasses: [String: UICollectionReusableView.Type] = [:]
    private var _cellPool: [String: [UICollectionViewCell]] = [:]
    private var _supplementaryPool: [String: [UICollectionReusableView]] = [:]
    var _reconfiguring: [IndexPath: UICollectionViewCell] = [:]
    /// The attributes of the element the collection view is asking its data source for: as on iOS, the view
    /// dequeued for it already has their frame and is in the collection view when the data source configures it.
    var _dequeueAttributes: UICollectionViewLayoutAttributes?
    /// Whether the view dequeued for `_dequeueAttributes` goes in the collection view (not while it's only measured).
    var _dequeueInserts = true

    /// How many cells this collection view has made, for tests and the demo's reuse log.
    var _cellsCreated = 0
    var _cellCount: (visible: Int, queued: Int) { (_visibleCells.count, _cellPool.values.reduce(0) { $0 + $1.count }) }

    /// Cells and supplementary views registered as nibs or prototypes: how to build each.
    private var _cellMakers: [String: () -> UICollectionViewCell] = [:]
    private var _supplementaryMakers: [String: () -> UICollectionReusableView] = [:]

    /// Registers a nib whose one top-level object is the cell (see `UINib` for how nibs load on Android).
    open func register(_ nib: UINib?, forCellWithReuseIdentifier identifier: String) {
        _cellClasses[identifier] = nil
        guard let nib else { _cellMakers[identifier] = nil; return }
        _cellMakers[identifier] = { UITableView._loadReusable(nib, identifier, as: UICollectionViewCell.self) }
    }

    open func register(_ nib: UINib?, forSupplementaryViewOfKind kind: String, withReuseIdentifier identifier: String) {
        let key = kind + "\u{1F}" + identifier
        _supplementaryClasses[key] = nil
        guard let nib else { _supplementaryMakers[key] = nil; return }
        _supplementaryMakers[key] = { UITableView._loadReusable(nib, identifier, as: UICollectionReusableView.self) }
    }

    /// A storyboard prototype cell (see InterfaceBuilder.swift).
    func _registerCellMaker(_ identifier: String, _ make: @escaping () -> UICollectionViewCell) {
        _cellClasses[identifier] = nil
        _cellMakers[identifier] = make
    }

    func _registerSupplementaryMaker(_ kind: String, _ identifier: String, _ make: @escaping () -> UICollectionReusableView) {
        let key = kind + "\u{1F}" + identifier
        _supplementaryClasses[key] = nil
        _supplementaryMakers[key] = make
    }

    func _isRegistered(cell identifier: String) -> Bool { _cellClasses[identifier] != nil || _cellMakers[identifier] != nil }
    func _isRegistered(supplementary key: String) -> Bool { _supplementaryClasses[key] != nil || _supplementaryMakers[key] != nil }

    open func register(_ cellClass: AnyClass?, forCellWithReuseIdentifier identifier: String) {
        _cellMakers[identifier] = nil
        guard let cellClass else { _cellClasses[identifier] = nil; return }
        guard let type = cellClass as? UICollectionViewCell.Type else {
            preconditionFailure("UIKit: \(cellClass) registered for \(identifier) isn't a UICollectionViewCell subclass")
        }
        _cellClasses[identifier] = type
    }

    open func register(_ viewClass: AnyClass?, forSupplementaryViewOfKind elementKind: String, withReuseIdentifier identifier: String) {
        let key = elementKind + "\u{1F}" + identifier
        _supplementaryMakers[key] = nil
        guard let viewClass else { _supplementaryClasses[key] = nil; return }
        guard let type = viewClass as? UICollectionReusableView.Type else {
            preconditionFailure("UIKit: \(viewClass) registered for \(identifier) isn't a UICollectionReusableView subclass")
        }
        _supplementaryClasses[key] = type
    }

    @discardableResult open func dequeueReusableCell(withReuseIdentifier identifier: String, for indexPath: IndexPath) -> UICollectionViewCell {
        if let cell = _reconfiguring[indexPath], cell.reuseIdentifier == identifier {
            _reconfiguring[indexPath] = nil
            return cell
        }
        let cell = _dequeueCell(withReuseIdentifier: identifier)
        _placeDequeued(cell, for: indexPath)
        return cell
    }

    private func _dequeueCell(withReuseIdentifier identifier: String) -> UICollectionViewCell {
        if var pool = _cellPool[identifier], let cell = pool.popLast() {
            _cellPool[identifier] = pool
            _dragDrop.showSource(cell)
            cell.prepareForReuse()
            return cell
        }
        if let make = _cellMakers[identifier] {
            _cellsCreated += 1
            let cell = make()
            // A nib without a reuse identifier (nil or empty) takes the registered one, as on iOS.
            if let own = cell._reuseIdentifier, !own.isEmpty, own != identifier {
                preconditionFailure("UIKit: cell reuse identifier in nib (\(own)) does not match the identifier used to register the nib (\(identifier))")
            }
            cell._reuseIdentifier = identifier
            return cell
        }
        guard let type = _cellClasses[identifier] else {
            preconditionFailure("UIKit: unable to dequeue a cell with identifier \(identifier) - register a class for it first")
        }
        _cellsCreated += 1
        let cell = type.init(_reuseIdentifier: identifier)
        return cell
    }

    /// Gives a view dequeued while the collection view asks its data source for one the element's layout
    /// attributes and puts it in the collection view, as iOS does before the data source configures it (so
    /// `bounds` and `contentView.bounds` are the item's size there).
    private func _placeDequeued(_ view: UICollectionReusableView, for indexPath: IndexPath) {
        guard let a = _dequeueAttributes, a.indexPath == indexPath || _dataIndexPath(a.indexPath) == indexPath else { return }
        if !_dequeueInserts {
            // Measured: it isn't kept unless it's already showing.
        } else if let cell = view as? UICollectionViewCell {
            if cell.superview !== _container(for: a), _movement?.cell !== cell { _insertCell(cell, attributes: a) }
        } else if view.superview !== self {
            _insertSupplementary(view)
        }
        _applyAttributes(a, to: view)
        (view as? UICollectionViewCell)?._fitContentViewToBounds()
    }

    /// Asks the data source for the cell of the item with these attributes.
    func _cellFromDataSource(_ ds: any UICollectionViewDataSource, for a: UICollectionViewLayoutAttributes,
                             measuring: Bool = false) -> UICollectionViewCell {
        let outer = (_dequeueAttributes, _dequeueInserts)
        (_dequeueAttributes, _dequeueInserts) = (a, !measuring)
        defer { (_dequeueAttributes, _dequeueInserts) = outer }
        return ds.collectionView(self, cellForItemAt: _dataIndexPath(a.indexPath))
    }

    /// Asks the data source for the supplementary view of the element with these attributes (nil when it
    /// doesn't implement the method).
    func _supplementaryFromDataSource(_ ds: any UICollectionViewDataSource, for a: UICollectionViewLayoutAttributes,
                                      measuring: Bool = false) -> UICollectionReusableView? {
        let outer = (_dequeueAttributes, _dequeueInserts)
        (_dequeueAttributes, _dequeueInserts) = (a, !measuring)
        defer { (_dequeueAttributes, _dequeueInserts) = outer }
        return _OptionalRequirement.probe({ ds.collectionView(self, viewForSupplementaryElementOfKind: a.representedElementKind ?? "", at: a.indexPath) })
    }

    @discardableResult open func dequeueReusableSupplementaryView(ofKind elementKind: String, withReuseIdentifier identifier: String,
                                                                  for indexPath: IndexPath) -> UICollectionReusableView {
        let view = _dequeueSupplementary(ofKind: elementKind, withReuseIdentifier: identifier)
        if _dequeueAttributes?.representedElementKind == elementKind { _placeDequeued(view, for: indexPath) }
        return view
    }

    private func _dequeueSupplementary(ofKind elementKind: String, withReuseIdentifier identifier: String) -> UICollectionReusableView {
        let key = elementKind + "\u{1F}" + identifier
        if var pool = _supplementaryPool[key], let view = pool.popLast() {
            _supplementaryPool[key] = pool
            view.prepareForReuse()
            return view
        }
        if let make = _supplementaryMakers[key] {
            let view = make()
            view._reuseIdentifier = identifier
            view._elementKind = elementKind
            return view
        }
        guard let type = _supplementaryClasses[key] else {
            preconditionFailure("UIKit: unable to dequeue a view of kind \(elementKind) with identifier \(identifier) - register a class for it first")
        }
        let view = type.init(_reuseIdentifier: identifier)
        view._elementKind = elementKind
        return view
    }

    func _enqueue(_ cell: UICollectionViewCell) {
        cell.removeFromSuperview()
        cell.isHighlighted = false
        cell.isSelected = false
        if let id = cell.reuseIdentifier { _cellPool[id, default: []].append(cell) }
    }

    func _enqueue(supplementary view: UICollectionReusableView) {
        view.removeFromSuperview()
        if let id = view.reuseIdentifier, let kind = view._elementKind { _supplementaryPool[kind + "\u{1F}" + id, default: []].append(view) }
    }

    // MARK: Data

    var _itemCounts: [Int] = []
    var _countsValid = false
    var _layoutInvalid = true
    private var _preparedSize = CGSize(width: -1, height: -1)
    var _sizeCache: [IndexPath: CGSize] = [:]
    var _selected = Set<IndexPath>()
    private var _visibleCells: [IndexPath: UICollectionViewCell] = [:]
    var _visibleCellsByIndexPath: [IndexPath: UICollectionViewCell] { _visibleCells }
    var _visibleSupplementary: [_ElementKey: UICollectionReusableView] = [:]
    var _supplementarySizes: [_ElementKey: CGSize] = [:]
    private var _visibleDecorations: [_ElementKey: UICollectionReusableView] = [:]

    func _ensureCounts() {
        guard !_countsValid else { return }
        // While an item is being moved, the counts follow it between sections.
        if _movement != nil { return }
        _countsValid = true
        guard let ds = dataSource else { _itemCounts = []; return }
        let sections = _OptionalRequirement.probe({ ds.numberOfSections(in: self) }) ?? 1
        _itemCounts = (0..<max(0, sections)).map { max(0, ds.collectionView(self, numberOfItemsInSection: $0)) }
    }

    open var numberOfSections: Int {
        _ensureCounts()
        return _itemCounts.count
    }

    @discardableResult open func numberOfItems(inSection section: Int) -> Int {
        _ensureCounts()
        return section >= 0 && section < _itemCounts.count ? _itemCounts[section] : 0
    }

    func _isValid(_ ip: IndexPath) -> Bool {
        ip.count == 2 && ip.section >= 0 && ip.section < _itemCounts.count && ip.item >= 0 && ip.item < _itemCounts[ip.section]
    }

    open func reloadData() { UIView._deferringResigns { _reloadData() } }

    private func _reloadData() {
        for (_, cell) in _visibleCells { _enqueue(cell) }
        for (_, v) in _visibleSupplementary { _enqueue(supplementary: v) }
        _visibleCells = [:]
        _visibleSupplementary = [:]
        _selected = []
        _sizeCache = [:]
        _supplementarySizes = [:]
        _prefetched = []
        _swipeController.close(animated: false)
        _countsValid = false
        _layoutInvalid = true
        // As UIKit does, the layout hears about the reload: one that caches its elements in `prepare()`
        // until `invalidateLayout()` would keep showing the old data otherwise.
        _layout._invalidate(everything: true, dataSourceCounts: true)
        setNeedsLayout()
    }

    func _layoutInvalidated(_ context: UICollectionViewLayoutInvalidationContext) {
        if context.invalidateDataSourceCounts { _countsValid = false }
        if context.invalidateEverything { _sizeCache = [:]; _supplementarySizes = [:] }
        _layoutInvalid = true
        setNeedsLayout()
    }

    open override func adjustedContentInsetDidChange() {
        super.adjustedContentInsetDidChange()
        _layoutInvalid = true
        setNeedsLayout()
    }

    // MARK: Updates

    private var _updateDepth = 0
    private var _pendingUpdates = _ListUpdates()

    open var hasUncommittedUpdates: Bool { _updateDepth > 0 }

    open func performBatchUpdates(_ updates: (() -> Void)?, completion: ((Bool) -> Void)? = nil) {
        _ensureCounts()
        _updateDepth += 1
        updates?()
        _updateDepth -= 1
        if _updateDepth == 0 {
            let pending = _pendingUpdates
            _pendingUpdates = _ListUpdates()
            _apply(pending)
        }
        if let completion { DispatchQueue.main.async { completion(true) } }
    }

    private func _record(_ change: (inout _ListUpdates) -> Void) {
        // As on iOS, a collection view that hasn't read its counts yet reloads instead of checking the update.
        if !_countsValid, _movement == nil, _updateDepth == 0 {
            reloadData()
            return
        }
        _ensureCounts()
        if _updateDepth > 0 {
            change(&_pendingUpdates)
        } else {
            var updates = _ListUpdates()
            change(&updates)
            _apply(updates)
        }
    }

    open func insertItems(at indexPaths: [IndexPath]) { _record { $0.insertItems(indexPaths) } }
    open func deleteItems(at indexPaths: [IndexPath]) { _record { $0.deleteItems(indexPaths) } }
    open func reloadItems(at indexPaths: [IndexPath]) { _record { $0.reloadItems(indexPaths) } }
    open func insertSections(_ sections: IndexSet) { _record { $0.insertedSections.formUnion(sections) } }
    open func deleteSections(_ sections: IndexSet) { _record { $0.deletedSections.formUnion(sections) } }
    open func reloadSections(_ sections: IndexSet) { _record { $0.reloadedSections.formUnion(sections) } }
    open func moveItem(at indexPath: IndexPath, to newIndexPath: IndexPath) { _record { $0.deleteItems([indexPath]); $0.insertItems([newIndexPath]) } }
    open func moveSection(_ section: Int, toSection newSection: Int) {
        _record { $0.deletedSections.insert(section); $0.insertedSections.insert(newSection) }
    }

    open func reconfigureItems(at indexPaths: [IndexPath]) {
        for ip in indexPaths {
            guard let cell = _visibleCells[ip], let ds = dataSource else { continue }
            _reconfiguring[ip] = cell
            let result = ds.collectionView(self, cellForItemAt: _dataIndexPath(ip))
            _reconfiguring[ip] = nil
            if result !== cell {
                _enqueue(cell)
                _visibleCells[ip] = nil
                _adopt(result, at: ip)
            }
        }
        setNeedsLayout()
    }

    /// Moves the selection and the on-screen cells to their new index paths; cells of deleted and
    /// reloaded items are recycled, and the layout is redone from the data source's new counts.
    private func _apply(_ updates: _ListUpdates) { UIView._deferringResigns { _applyUpdates(updates) } }

    private func _applyUpdates(_ updates: _ListUpdates) {
        // As on iOS, an update that leaves other counts than the data source's ends the app.
        if _countsValid, _movement == nil, let ds = dataSource {
            let expected = updates.counts(after: _itemCounts)
            let sections = max(0, _OptionalRequirement.probe({ ds.numberOfSections(in: self) }) ?? 1)
            precondition(expected.count == sections,
                         "UIKit: invalid collection view update: the data source has \(sections) sections, but the update leaves \(expected.count)")
            for (s, count) in expected.enumerated() {
                guard let count else { continue }
                let n = max(0, ds.collectionView(self, numberOfItemsInSection: s))
                precondition(count == n,
                             "UIKit: invalid collection view update: section \(s) of the data source has \(n) items, but the update leaves \(count)")
            }
        }
        _swipeController.close(animated: false)
        let animation = _beginUpdateAnimation()
        _pendingUpdateItems = (_pendingUpdateItems ?? []) + UICollectionViewUpdateItem._items(for: updates)
        var cells: [IndexPath: UICollectionViewCell] = [:]
        for (ip, cell) in _visibleCells {
            if let new = updates.newIndexPath(for: ip) {
                cells[new] = cell
                animation?.oldFrames[new] = cell.frame
                animation?.oldSuperviews[new] = cell.superview
            } else {
                _delegate?.collectionView(self, didEndDisplaying: cell, forItemAt: ip)
                if let animation, cell.superview != nil {
                    // Fades out where it was, then goes back to the reuse queue.
                    animation.removed.append(cell)
                    animation.removedIndexPaths[ObjectIdentifier(cell)] = ip
                } else {
                    _enqueue(cell)
                }
            }
        }
        _prefetched = []
        _visibleCells = cells
        _selected = Set(_selected.compactMap { updates.newIndexPath(for: $0) })
        for (_, v) in _visibleSupplementary { _enqueue(supplementary: v) }
        _visibleSupplementary = [:]
        // Items that only moved keep their measured sizes; deleted and reloaded ones are measured again.
        var sizes: [IndexPath: CGSize] = [:]
        for (ip, size) in _sizeCache { if let new = updates.newIndexPath(for: ip) { sizes[new] = size } }
        _sizeCache = sizes
        // Section supplementaries follow their sections; item ones are measured again.
        var supplementarySizes: [_ElementKey: CGSize] = [:]
        for (key, size) in _supplementarySizes where key.indexPath.count == 2 {
            if updates.deletedSections.contains(key.indexPath.section) || updates.reloadedSections.contains(key.indexPath.section) { continue }
            var section = key.indexPath.section - updates.deletedSections.count(in: 0..<key.indexPath.section)
            for s in updates.insertedSections where s <= section { section += 1 }
            if key.indexPath.item == 0 { supplementarySizes[_ElementKey(kind: key.kind, indexPath: IndexPath(item: 0, section: section))] = size }
        }
        _supplementarySizes = supplementarySizes
        _pendingUpdateAnimation = animation
        _countsValid = false
        _ensureCounts()
        // Cells left at index paths the data source no longer has.
        for (ip, cell) in _visibleCells where !_isValid(ip) { _visibleCells[ip] = nil; _enqueue(cell) }
        _selected = _selected.filter(_isValid)
        _layoutInvalid = true
        // The layout hears that the counts changed, as for a reload.
        _layout._invalidate(everything: false, dataSourceCounts: true)
        setNeedsLayout()
    }

    // MARK: Layout

    /// A new content size category lays the items out again (self-sizing items measure their new size).
    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard traitCollection.preferredContentSizeCategory != previousTraitCollection?.preferredContentSizeCategory
            else {
                if _look != nil, _ListLook.of(self) !== _look { setNeedsLayout() }
                return
            }
        _remeasure()
    }

    /// The theme's list style at the last layout.
    private var _look: _ListLook?

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil, _look != nil, _ListLook.of(self) !== _look { setNeedsLayout() }
    }

    /// Items have other sizes in another text size or theme.
    private func _remeasure() {
        _sizeCache = [:]
        _supplementarySizes = [:]
        _layout.invalidateLayout()
        setNeedsLayout()
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        let look = _ListLook.of(self)
        if look !== _look {
            if _look != nil { _remeasure() }
            _look = look
        }
        UIView._deferringResigns {
            _prepareIfNeeded()
            // A batch update's layout: the layout hears about the update items after preparing, and is told
            // the update is over once its animations are set up.
            let updateItems = _pendingUpdateItems
            _pendingUpdateItems = nil
            if let updateItems { _layout.prepare(forCollectionViewUpdates: updateItems) }
            var passes = 0
            while passes < 8, _measureVisibleItems() { passes += 1 }
            backgroundView?.frame = bounds
            _tile()
            _runPendingUpdateAnimation()
            if updateItems != nil { _layout.finalizeCollectionViewUpdates() }
            _prefetchIfNeeded()
        }
        _layoutDropPlaceholders()
    }

    private func _tile() {
        _updateOrthogonalScrollers()
        let attributes = _layout.layoutAttributesForElements(in: bounds) ?? []
        var cellAttributes: [IndexPath: UICollectionViewLayoutAttributes] = [:]
        var supplementaryAttributes: [_ElementKey: UICollectionViewLayoutAttributes] = [:]
        var decorationAttributes: [_ElementKey: UICollectionViewLayoutAttributes] = [:]
        // As on iOS, an element whose attributes are hidden gets no view: the data source isn't asked for one, and
        // one that's showing goes back to the reuse queue.
        for a in attributes where !a.isHidden {
            switch a.representedElementCategory {
            case .cell where _isValid(a.indexPath): cellAttributes[a.indexPath] = a
            case .supplementaryView: supplementaryAttributes[_ElementKey(kind: a.representedElementKind ?? "", indexPath: a.indexPath)] = a
            case .decorationView: decorationAttributes[_ElementKey(kind: a.representedElementKind ?? "", indexPath: a.indexPath)] = a
            default: break
            }
        }
        for (ip, cell) in _visibleCells where cellAttributes[ip] == nil {
            _visibleCells[ip] = nil
            _enqueue(cell)
            _delegate?.collectionView(self, didEndDisplaying: cell, forItemAt: ip)
        }
        for (key, view) in _visibleSupplementary where supplementaryAttributes[key] == nil {
            _visibleSupplementary[key] = nil
            _enqueue(supplementary: view)
            _delegate?.collectionView(self, didEndDisplayingSupplementaryView: view, forElementOfKind: key.kind, at: key.indexPath)
        }
        for (key, view) in _visibleDecorations where decorationAttributes[key] == nil {
            _visibleDecorations[key] = nil
            view.removeFromSuperview()
        }

        for (ip, a) in cellAttributes.sorted(by: { $0.key < $1.key }) {
            let cell: UICollectionViewCell
            if let existing = _visibleCells[ip] {
                cell = existing
            } else {
                guard let ds = dataSource else { continue }
                cell = _cellFromDataSource(ds, for: a)
                _adopt(cell, at: ip, attributes: a)
            }
            if cell.superview !== _container(for: a), _movement?.cell !== cell { _insertCell(cell, attributes: a) }
            _applyAttributes(a, to: cell)
        }
        for (key, a) in supplementaryAttributes {
            var view = _visibleSupplementary[key]
            if view == nil, let ds = dataSource, let made = _supplementaryFromDataSource(ds, for: a) {
                made._elementKind = key.kind
                _visibleSupplementary[key] = made
                _insertSupplementary(made)
                _delegate?.collectionView(self, willDisplaySupplementaryView: made, forElementKind: key.kind, at: key.indexPath)
                view = made
            }
            if let view { _applyAttributes(a, to: view) }
        }
        for (key, a) in decorationAttributes {
            var view = _visibleDecorations[key]
            if view == nil, let made = _layout._decorationMakers[key.kind]?() ?? _layout._decorationClasses[key.kind].map({ $0.init(_reuseIdentifier: key.kind) }) {
                _visibleDecorations[key] = made
                insertSubview(made, at: backgroundView == nil ? 0 : 1)
                view = made
            }
            if let view { _applyAttributes(a, to: view) }
        }
    }

    private func _applyAttributes(_ original: UICollectionViewLayoutAttributes, to view: UICollectionReusableView) {
        let a = _presented(original, for: view)
        if let cell = view as? UICollectionViewCell { cell._listInfo = a._listInfo }
        if a.transform == .identity {
            if view.transform != .identity { view.transform = .identity }
            if view.frame != a.frame { view.frame = a.frame }
        } else {
            view.bounds = a.bounds
            view.center = a.center
            view.transform = a.transform
        }
        if view.alpha != a.alpha { view.alpha = a.alpha }
        if view.isHidden != a.isHidden { view.isHidden = a.isHidden }
        let z = CGFloat(a.zIndex)
        if view.layer.zPosition != z { view.layer.zPosition = z }
        view.apply(a)
    }

    private func _adopt(_ cell: UICollectionViewCell, at ip: IndexPath, attributes: UICollectionViewLayoutAttributes? = nil) {
        _visibleCells[ip] = cell
        if let attributes, cell.superview === _container(for: attributes) {
            // Already put in place when it was dequeued.
        } else {
            _insertCell(cell)
        }
        cell.isHighlighted = false
        cell.isSelected = _selected.contains(ip)
        cell._setEditing(isEditing, animated: false)
        cell._isSwiped = false
        cell.setNeedsLayout()
        _delegate?.collectionView(self, willDisplay: cell, forItemAt: ip)
    }

    private func _isSupplementaryOrIndicator(_ v: UIView) -> Bool {
        v is _UIScrollViewScrollIndicator || _visibleSupplementary.values.contains { $0 === v }
    }

    /// Cells go below supplementary views (headers pin over them) and the scroll indicators; cells of an
    /// orthogonal section go in its scroll view.
    private func _insertCell(_ cell: UICollectionViewCell, attributes: UICollectionViewLayoutAttributes? = nil) {
        if let a = attributes, let s = a._orthogonalSection, let scroller = _orthogonalScrollers[s] {
            scroller.addSubview(cell)
            return
        }
        if let i = subviews.firstIndex(where: _isSupplementaryOrIndicator) { insertSubview(cell, at: i) } else { addSubview(cell) }
    }

    /// The view a cell with these attributes goes in.
    private func _container(for a: UICollectionViewLayoutAttributes) -> UIView {
        if let s = a._orthogonalSection, let scroller = _orthogonalScrollers[s] { return scroller }
        return self
    }

    private func _insertSupplementary(_ view: UICollectionReusableView) {
        if let i = subviews.firstIndex(where: { $0 is _UIScrollViewScrollIndicator }) { insertSubview(view, at: i) } else { addSubview(view) }
    }

    /// A self-sizing item's measured size, if it has been measured.
    func _measuredItemSize(at ip: IndexPath) -> CGSize? { _sizeCache[ip] }

    /// Measures the self-sizing items about to show that the flow layout placed at their estimated size.
    /// When one's size differs, lays out again, keeping the first visible item where it was on screen (so
    /// items above it that change size don't move the content). Returns whether it laid out again.
    private func _measureVisibleItems() -> Bool {
        if let compositional = _layout as? UICollectionViewCompositionalLayout { return _measureCompositionalItems(compositional) }
        guard let flow = _layout as? UICollectionViewFlowLayout, !flow._unmeasuredItems.isEmpty else { return false }
        let vertical = flow.scrollDirection == .vertical
        let visible = (_layout.layoutAttributesForElements(in: bounds) ?? [])
            .filter { $0.representedElementCategory == .cell && _isValid($0.indexPath) }
            .sorted { $0.indexPath < $1.indexPath }
        var changed = false
        for a in visible {
            guard let length = flow._unmeasuredItems[a.indexPath],
                  let size = _preferredItemSize(at: a.indexPath, estimated: flow.estimatedItemSize, fittingLength: length, vertical: vertical)
            else { continue }
            if abs(size.width - a.size.width) > 0.01 || abs(size.height - a.size.height) > 0.01 { changed = true }
        }
        guard changed else { return false }
        let anchor = visible.first.map { ($0.indexPath, $0.frame.origin) }
        _layoutInvalid = true
        _prepareIfNeeded()
        if let (ip, old) = anchor, let new = _layout.layoutAttributesForItem(at: ip)?.frame.origin {
            var o = contentOffset
            if vertical { o.y += new.y - old.y } else { o.x += new.x - old.x }
            if o != contentOffset { contentOffset = o }
        }
        return true
    }

    /// The size a self-sizing cell wants (`estimatedItemSize`): the data source configures a cell, which
    /// `preferredLayoutAttributesFitting(_:)` measures. Sizes are kept until the data or width changes.
    func _preferredItemSize(at ip: IndexPath, estimated: CGSize, fittingLength: CGFloat, vertical: Bool) -> CGSize? {
        if let size = _sizeCache[ip] { return size }
        guard let ds = dataSource else { return nil }
        let visible = _visibleCells[ip]
        if let visible { _reconfiguring[ip] = visible }
        let placed = _layout.layoutAttributesForItem(at: ip) ?? UICollectionViewLayoutAttributes(forCellWith: ip)
        let cell = _cellFromDataSource(ds, for: placed, measuring: true)
        _reconfiguring[ip] = nil
        var proposed = estimated
        if estimated == UICollectionViewFlowLayout.automaticSize {
            proposed = vertical ? CGSize(width: fittingLength, height: 50) : CGSize(width: 50, height: fittingLength)
        }
        let attributes = UICollectionViewLayoutAttributes(forCellWith: ip)
        attributes.size = proposed
        cell.frame = CGRect(origin: .zero, size: proposed)
        cell.layoutIfNeeded()
        var size = cell.preferredLayoutAttributesFitting(attributes).size
        size.width = min(size.width, vertical ? fittingLength : size.width)
        size.height = min(size.height, vertical ? size.height : fittingLength)
        if cell !== visible { _enqueue(cell) }
        _sizeCache[ip] = size
        return size
    }

    // MARK: Queries

    @discardableResult open func cellForItem(at indexPath: IndexPath) -> UICollectionViewCell? { _visibleCells[indexPath] }

    open var visibleCells: [UICollectionViewCell] { _visibleCells.sorted { $0.key < $1.key }.map(\.value) }

    open var indexPathsForVisibleItems: [IndexPath] { _visibleCells.keys.sorted() }

    @discardableResult open func indexPath(for cell: UICollectionViewCell) -> IndexPath? { _visibleCells.first { $0.value === cell }?.key }

    @discardableResult open func indexPath(forSupplementaryView supplementaryView: UICollectionReusableView) -> IndexPath? {
        _visibleSupplementary.first { $0.value === supplementaryView }?.key.indexPath
    }

    @discardableResult open func supplementaryView(forElementKind elementKind: String, at indexPath: IndexPath) -> UICollectionReusableView? {
        _visibleSupplementary[_ElementKey(kind: elementKind, indexPath: indexPath)]
    }

    @discardableResult open func visibleSupplementaryViews(ofKind elementKind: String) -> [UICollectionReusableView] {
        _visibleSupplementary.filter { $0.key.kind == elementKind }.sorted { $0.key.indexPath < $1.key.indexPath }.map(\.value)
    }

    @discardableResult open func indexPathsForVisibleSupplementaryElements(ofKind elementKind: String) -> [IndexPath] {
        _visibleSupplementary.keys.filter { $0.kind == elementKind }.map(\.indexPath).sorted()
    }

    /// UIKit asks the layout about new bounds before they take effect (so `shouldInvalidateLayout(forBoundsChange:)`
    /// can compare them with `collectionView.bounds`) and, when it says so, invalidates it with its
    /// `invalidationContext(forBoundsChange:)`.
    open override var bounds: CGRect {
        get { super.bounds }
        set {
            _boundsWillChange(to: newValue)
            super.bounds = newValue
        }
    }

    open override var frame: CGRect {
        get { super.frame }
        set {
            if transform == .identity { _boundsWillChange(to: CGRect(origin: bounds.origin, size: newValue.size)) }
            super.frame = newValue
        }
    }

    private func _boundsWillChange(to new: CGRect) {
        // Before the first layout there's nothing to invalidate.
        guard _preparedSize.width >= 0, new != bounds, _layout.shouldInvalidateLayout(forBoundsChange: new) else { return }
        _layout._invalidate(with: _layout.invalidationContext(forBoundsChange: new))
    }

    /// Runs the layout's `prepare()` when the data, the layout or the size changed since it last ran.
    func _prepareIfNeeded() {
        _ensureCounts()
        // Prepared before the view had a size (Android lays views out at zero size before their real
        // one, where iOS rarely does): the layout starts over at the real size, even if it doesn't ask
        // for bounds changes, so a layout that caches its elements doesn't keep empty ones.
        if _preparedSize.width >= 0, _preparedSize.width <= 0 || _preparedSize.height <= 0,
           bounds.width > 0, bounds.height > 0 {
            _layout._invalidate(with: _layout.invalidationContext(forBoundsChange: bounds))
        }
        guard _layoutInvalid || bounds.size != _preparedSize || _layout.shouldInvalidateLayout(forBoundsChange: bounds) else { return }
        if bounds.size.width != _preparedSize.width && _preparedSize.width >= 0 { _sizeCache = [:] }
        _layoutInvalid = false
        _preparedSize = bounds.size
        _layout.prepare()
        let size = _layout.collectionViewContentSize
        if contentSize != size { contentSize = size }
    }

    @discardableResult open func indexPathForItem(at point: CGPoint) -> IndexPath? {
        _prepareIfNeeded()
        let probe = CGRect(x: point.x - 0.5, y: point.y - 0.5, width: 1, height: 1)
        let hits = (_layout.layoutAttributesForElements(in: probe) ?? [])
            .filter { $0.representedElementCategory == .cell && !$0.isHidden && $0.frame.contains(point) && _isValid($0.indexPath) }
        return hits.max { $0.zIndex < $1.zIndex }?.indexPath
    }

    @discardableResult open func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        _prepareIfNeeded()
        return _layout.layoutAttributesForItem(at: indexPath)
    }

    @discardableResult open func layoutAttributesForSupplementaryElement(ofKind kind: String, at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        _prepareIfNeeded()
        return _layout.layoutAttributesForSupplementaryView(ofKind: kind, at: indexPath)
    }

    // MARK: Scrolling

    open func scrollToItem(at indexPath: IndexPath, at scrollPosition: UICollectionView.ScrollPosition, animated: Bool) {
        _ensureCounts()
        precondition(_isValid(indexPath),
                     "UIKit: can't scroll the collection view to \(indexPath): section \(indexPath.count == 2 ? indexPath.section : -1) has \(indexPath.count == 2 ? numberOfItems(inSection: indexPath.section) : 0) items")
        /// The offset that puts the item where `scrollPosition` asks, with the layout as it stands.
        func target() -> CGPoint? {
            guard let a = layoutAttributesForItem(at: indexPath) else { return nil }
            let f = a.frame, inset = adjustedContentInset
            var o = contentOffset
            let width = bounds.width - inset.left - inset.right, height = bounds.height - inset.top - inset.bottom
            if scrollPosition.contains(.top) { o.y = f.minY - inset.top }
            else if scrollPosition.contains(.centeredVertically) { o.y = f.midY - inset.top - height / 2 }
            else if scrollPosition.contains(.bottom) { o.y = f.maxY - bounds.height + inset.bottom }
            if scrollPosition.contains(.left) { o.x = f.minX - inset.left }
            else if scrollPosition.contains(.centeredHorizontally) { o.x = f.midX - inset.left - width / 2 }
            else if scrollPosition.contains(.right) { o.x = f.maxX - bounds.width + inset.right }
            o.x = min(max(o.x, _minOffset.x), _maxOffset.x)
            o.y = min(max(o.y, _minOffset.y), _maxOffset.y)
            return o
        }
        _scrollOrthogonalSection(toItemAt: indexPath, at: scrollPosition, animated: animated)
        if scrollPosition.isEmpty {
            guard let a = layoutAttributesForItem(at: indexPath) else { return }
            scrollRectToVisible(a.frame, animated: animated)
            return
        }
        guard var o = target() else { return }
        setContentOffset(o, animated: animated)
        guard !animated, _hasUnmeasuredItems else { return }
        // Self-sizing items on the way are still at their estimates: measuring the ones that come on
        // screen moves the item, so go again until it stays where it was asked to be.
        for _ in 0..<8 {
            layoutIfNeeded()
            guard let next = target(), abs(next.x - o.x) > 0.5 || abs(next.y - o.y) > 0.5 else { break }
            o = next
            setContentOffset(o, animated: false)
        }
    }

    private var _hasUnmeasuredItems: Bool {
        if let c = _layout as? UICollectionViewCompositionalLayout { return !c._unmeasuredItems.isEmpty }
        if let f = _layout as? UICollectionViewFlowLayout { return !f._unmeasuredItems.isEmpty }
        return false
    }

    // MARK: Selection

    open var allowsSelection = true { didSet { if !allowsSelection { for ip in _selected { deselectItem(at: ip, animated: false) } } } }
    open var allowsMultipleSelection = false
    open var allowsSelectionDuringEditing = false
    open var allowsMultipleSelectionDuringEditing = false
    /// Whether a tap selects, and whether more than one can be selected, in the current editing state
    /// (`allowsMultipleSelectionDuringEditing` allows selecting while editing by itself, as on iOS).
    var _selectionAllowed: Bool { isEditing ? allowsSelectionDuringEditing || allowsMultipleSelectionDuringEditing : allowsSelection }
    var _multipleSelectionAllowed: Bool { isEditing ? allowsMultipleSelectionDuringEditing : allowsMultipleSelection }

    open var indexPathsForSelectedItems: [IndexPath]? { _selected.sorted() }

    open func selectItem(at indexPath: IndexPath?, animated: Bool, scrollPosition: UICollectionView.ScrollPosition) {
        guard let indexPath else {
            for ip in _selected { deselectItem(at: ip, animated: animated) }
            return
        }
        _ensureCounts()
        precondition(_isValid(indexPath),
                     "UIKit: can't select \(indexPath): section \(indexPath.count == 2 ? indexPath.section : -1) has \(indexPath.count == 2 ? numberOfItems(inSection: indexPath.section) : 0) items")
        guard allowsSelection else { return }
        if !_multipleSelectionAllowed { for ip in _selected where ip != indexPath { deselectItem(at: ip, animated: animated) } }
        _selected.insert(indexPath)
        _visibleCells[indexPath]?.isSelected = true
        if !scrollPosition.isEmpty { scrollToItem(at: indexPath, at: scrollPosition, animated: animated) }
    }

    open func deselectItem(at indexPath: IndexPath, animated: Bool) {
        guard _selected.remove(indexPath) != nil else { return }
        _visibleCells[indexPath]?.isSelected = false
    }

    func _userSelect(_ ip: IndexPath) {
        let d = _delegate
        if _selected.contains(ip), _multipleSelectionAllowed {
            guard d.flatMap({ d in _OptionalRequirement.probe { d.collectionView(self, shouldDeselectItemAt: ip) } }) ?? true else { return }
            deselectItem(at: ip, animated: false)
            d?.collectionView(self, didDeselectItemAt: ip)
            return
        }
        guard d.flatMap({ d in _OptionalRequirement.probe { d.collectionView(self, shouldSelectItemAt: ip) } }) ?? true else { return }
        if !_multipleSelectionAllowed {
            for other in _selected where other != ip {
                deselectItem(at: other, animated: false)
                d?.collectionView(self, didDeselectItemAt: other)
            }
        }
        _selected.insert(ip)
        _visibleCells[ip]?.isSelected = true
        d?.collectionView(self, didSelectItemAt: ip)
    }

    /// A screen reader's double tap on a cell: selects (or toggles) its item as a tap does.
    func _accessibilitySelect(_ cell: UICollectionViewCell) -> Bool {
        guard _accessibilityCanSelect(cell), let ip = indexPath(for: cell) else { return false }
        _userSelect(ip)
        return true
    }

    /// Whether a tap would select the cell's item: the collection view allows selection and the delegate
    /// lets it highlight.
    func _accessibilityCanSelect(_ cell: UICollectionViewCell) -> Bool {
        guard allowsSelection, let ip = indexPath(for: cell) else { return false }
        return _delegate.flatMap { d in _OptionalRequirement.probe { d.collectionView(self, shouldHighlightItemAt: ip) } } ?? true
    }

    // MARK: Touches

    private var _touchedItem: IndexPath?
    private var _touchSwallowed = false
    private weak var _touchedCell: UICollectionViewCell?

    open override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        _swipeController.hitTest(point, hit: super.hitTest(point, with: event))
    }

    open override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // A touch outside an open swipe's actions closes it, and does nothing else.
        if _swipeController.isOpen, let touch = touches.first, !_swipeController.contains(touch) {
            _swipeController.close(animated: true)
            _touchSwallowed = true
            return
        }
        _touchSwallowed = false
        guard _touchedItem == nil, _selectionAllowed, let touch = touches.first,
              let ip = indexPathForItem(at: touch.location(in: self)), let cell = _visibleCells[ip],
              // A touch on a header pinned over the item isn't the item's.
              touch.view.map({ $0.isDescendant(of: cell) }) ?? true else {
            super.touchesBegan(touches, with: event)
            return
        }
        _touchedItem = ip
        _touchedCell = cell
        guard _delegate.flatMap({ d in _OptionalRequirement.probe { d.collectionView(self, shouldHighlightItemAt: ip) } }) ?? true else { return }
        cell.isHighlighted = true
        _delegate?.collectionView(self, didHighlightItemAt: ip)
    }

    open override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let ip = _touchedItem, let cell = _touchedCell, let touch = touches.first else { super.touchesMoved(touches, with: event); return }
        if cell.isHighlighted, !cell.bounds.contains(touch.location(in: cell)) {
            cell.isHighlighted = false
            _delegate?.collectionView(self, didUnhighlightItemAt: ip)
        }
    }

    open override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if _touchSwallowed { _touchSwallowed = false; return }
        guard let ip = _touchedItem, let touch = touches.first else { super.touchesEnded(touches, with: event); return }
        let cell = _touchedCell
        _touchedItem = nil
        _touchedCell = nil
        guard let cell, cell.isHighlighted else { return }
        cell.isHighlighted = false
        _delegate?.collectionView(self, didUnhighlightItemAt: ip)
        guard cell.bounds.contains(touch.location(in: cell)), _visibleCells[ip] === cell else { return }
        // Tapping an outline header (a header-style outline disclosure) expands or collapses it.
        if let list = cell as? UICollectionViewListCell, list._togglesOutlineOnTap, _toggleOutline(at: ip) { return }
        _userSelect(ip)
    }

    open override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let ip = _touchedItem else { super.touchesCancelled(touches, with: event); return }
        if let cell = _touchedCell, cell.isHighlighted {
            cell.isHighlighted = false
            _delegate?.collectionView(self, didUnhighlightItemAt: ip)
        }
        _touchedItem = nil
        _touchedCell = nil
    }

    // MARK: Registrations

    /// Dequeues a cell of the registration's class and runs its handler with the item.
    @preconcurrency @MainActor public func dequeueConfiguredReusableCell<Cell, Item>(using registration: UICollectionView.CellRegistration<Cell, Item>,
                                                                     for indexPath: IndexPath, item: Item?) -> Cell where Cell: UICollectionViewCell {
        if !_isRegistered(cell: registration._reuseIdentifier) {
            if let nib = registration._nib, nib._entry != nil {
                register(nib, forCellWithReuseIdentifier: registration._reuseIdentifier)
            } else {
                register(Cell.self, forCellWithReuseIdentifier: registration._reuseIdentifier)
            }
        }
        let cell = dequeueReusableCell(withReuseIdentifier: registration._reuseIdentifier, for: indexPath) as! Cell
        registration._handler(cell, indexPath, item!)
        return cell
    }

    @preconcurrency @MainActor public func dequeueConfiguredReusableSupplementary<Supplementary>(using registration: UICollectionView.SupplementaryRegistration<Supplementary>,
                                                                                 for indexPath: IndexPath) -> Supplementary where Supplementary: UICollectionReusableView {
        let key = registration._elementKind + "\u{1F}" + registration._reuseIdentifier
        if !_isRegistered(supplementary: key) {
            if let nib = registration._nib, nib._entry != nil {
                register(nib, forSupplementaryViewOfKind: registration._elementKind, withReuseIdentifier: registration._reuseIdentifier)
            } else {
                register(Supplementary.self, forSupplementaryViewOfKind: registration._elementKind, withReuseIdentifier: registration._reuseIdentifier)
            }
        }
        let view = dequeueReusableSupplementaryView(ofKind: registration._elementKind, withReuseIdentifier: registration._reuseIdentifier,
                                                    for: indexPath) as! Supplementary
        registration._handler(view, registration._elementKind, indexPath)
        return view
    }

    // MARK: Interactive movement

    @discardableResult open func beginInteractiveMovementForItem(at indexPath: IndexPath) -> Bool { _beginMovement(at: indexPath) }
    open func updateInteractiveMovementTargetPosition(_ targetPosition: CGPoint) { _updateMovement(to: targetPosition) }
    open func endInteractiveMovement() { _endMovement(commit: true) }
    open func cancelInteractiveMovement() { _endMovement(commit: false) }

    /// Called by the movement code to change the presented counts while an item moves between sections.
    func _setMovementCounts(_ counts: [Int]) { _itemCounts = counts }

    /// Remaps on-screen cells, selection and sizes for an update without asking the data source for counts
    /// (an item moving under the finger).
    func _remapPresentation(_ updates: _ListUpdates) {
        let animation = _beginUpdateAnimation()
        var cells: [IndexPath: UICollectionViewCell] = [:]
        for (ip, cell) in _visibleCells {
            guard let new = updates.newIndexPath(for: ip) ?? _movementRemap(ip, updates) else { _enqueue(cell); continue }
            cells[new] = cell
            animation?.oldFrames[new] = cell.frame
            animation?.oldSuperviews[new] = cell.superview
        }
        _visibleCells = cells
        _selected = Set(_selected.compactMap { updates.newIndexPath(for: $0) ?? _movementRemap($0, updates) })
        var sizes: [IndexPath: CGSize] = [:]
        for (ip, size) in _sizeCache { if let new = updates.newIndexPath(for: ip) ?? _movementRemap(ip, updates) { sizes[new] = size } }
        _sizeCache = sizes
        _pendingUpdateAnimation = animation
        _layoutInvalid = true
        setNeedsLayout()
    }

    /// The moving item itself: deleted at its old index path and inserted at the new one.
    private func _movementRemap(_ ip: IndexPath, _ updates: _ListUpdates) -> IndexPath? {
        guard let m = _movement, ip == m.previous else { return nil }
        return m.current
    }

    // MARK: Interactive layout transitions (see UICollectionViewTransitionLayout.swift)

    @discardableResult open func startInteractiveTransition(to layout: UICollectionViewLayout,
                                                            completion: UICollectionView.LayoutInteractiveTransitionCompletion? = nil) -> UICollectionViewTransitionLayout {
        _startInteractiveTransition(to: layout, completion: completion)
    }

    open func finishInteractiveTransition() { _endInteractiveTransition(finish: true) }
    open func cancelInteractiveTransition() { _endInteractiveTransition(finish: false) }

    // MARK: Index path translation (the identity)

    open func dataSourceIndexPath(forPresentationIndexPath presentationIndexPath: IndexPath?) -> IndexPath? { presentationIndexPath }
    open func dataSourceSectionIndex(forPresentationSectionIndex presentationSectionIndex: Int) -> Int { presentationSectionIndex }
    open func performUsingPresentationValues(_ actionsToTranslate: () -> Void) { actionsToTranslate() }
    open func presentationIndexPath(forDataSourceIndexPath dataSourceIndexPath: IndexPath?) -> IndexPath? { dataSourceIndexPath }
    open func presentationSectionIndex(forDataSourceSectionIndex dataSourceSectionIndex: Int) -> Int { dataSourceSectionIndex }

    // MARK: @generated stubs begin UICollectionView
    public static let elementKindSectionFooter: String = "UICollectionElementKindSectionFooter"
    public static let elementKindSectionHeader: String = "UICollectionElementKindSectionHeader"
    // MARK: @generated stubs end
}

extension UICollectionView {
    /// A cell class and the handler that configures it for an item, for `dequeueConfiguredReusableCell`.
    public struct CellRegistration<Cell, Item> where Cell: UICollectionViewCell {
        public typealias Handler = (Cell, IndexPath, Item) -> Void
        let _handler: Handler
        let _nib: UINib?
        let _reuseIdentifier = "_CellRegistration." + UUID().uuidString

        public init(handler: @escaping UICollectionView.CellRegistration<Cell, Item>.Handler) {
            _handler = handler
            _nib = nil
        }
        /// Cells come from the nib when it's registered (see `UINib`), else from `Cell(frame:)`.
        public init(cellNib: UINib, handler: @escaping UICollectionView.CellRegistration<Cell, Item>.Handler) {
            _handler = handler
            _nib = cellNib
        }
    }

    public struct SupplementaryRegistration<Supplementary> where Supplementary: UICollectionReusableView {
        public typealias Handler = (Supplementary, String, IndexPath) -> Void
        let _handler: Handler
        let _elementKind: String
        let _nib: UINib?
        let _reuseIdentifier = "_SupplementaryRegistration." + UUID().uuidString

        public init(elementKind: String, handler: @escaping UICollectionView.SupplementaryRegistration<Supplementary>.Handler) {
            _elementKind = elementKind
            _handler = handler
            _nib = nil
        }
        /// As with `CellRegistration(cellNib:)`, views come from the nib when it's registered.
        public init(supplementaryNib: UINib, elementKind: String, handler: @escaping UICollectionView.SupplementaryRegistration<Supplementary>.Handler) {
            _elementKind = elementKind
            _handler = handler
            _nib = supplementaryNib
        }
    }
}

/// Insertions, deletions and reloads of sections and items, mapped as iOS orders them: deletions and
/// reloads in the old index paths, insertions in the new ones.
struct _ListUpdates {
    var deletedSections = IndexSet()
    var insertedSections = IndexSet()
    var reloadedSections = IndexSet()
    var deletedItems: [Int: IndexSet] = [:]
    var insertedItems: [Int: IndexSet] = [:]
    var reloadedItems = Set<IndexPath>()

    mutating func deleteItems(_ ips: [IndexPath]) { for ip in ips { deletedItems[ip.section, default: []].insert(ip.item) } }
    mutating func insertItems(_ ips: [IndexPath]) { for ip in ips { insertedItems[ip.section, default: []].insert(ip.item) } }
    mutating func reloadItems(_ ips: [IndexPath]) { reloadedItems.formUnion(ips) }

    /// Each section's item count after these updates, from the counts before: nil for a section that was inserted
    /// or reloaded, whose count comes from the data source.
    func counts(after old: [Int]) -> [Int?] {
        var result: [Int?] = []
        for (s, count) in old.enumerated() where !deletedSections.contains(s) {
            if reloadedSections.contains(s) { result.append(nil); continue }
            result.append(count - (deletedItems[s]?.count ?? 0))
        }
        for s in insertedSections { result.insert(nil, at: min(s, result.count)) }
        for (s, items) in insertedItems where s < result.count {
            if let count = result[s] { result[s] = count + items.count }
        }
        return result
    }

    /// Where an item at an old index path ends up, or nil when it was deleted or reloaded.
    func newIndexPath(for old: IndexPath) -> IndexPath? {
        if deletedSections.contains(old.section) || reloadedSections.contains(old.section) || reloadedItems.contains(old) { return nil }
        if deletedItems[old.section]?.contains(old.item) == true { return nil }
        var section = old.section - deletedSections.count(in: 0..<old.section)
        var item = old.item - (deletedItems[old.section]?.count(in: 0..<old.item) ?? 0)
        for s in insertedSections where s <= section { section += 1 }
        if let inserted = insertedItems[section] { for i in inserted where i <= item { item += 1 } }
        return IndexPath(item: item, section: section)
    }
}
