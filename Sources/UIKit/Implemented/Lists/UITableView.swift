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

/// A scroll view of rows in sections. Only the rows (and section headers and footers) in the visible
/// area exist as views: scrolling recycles the ones that leave through per-identifier reuse queues and
/// asks the data source for the ones that come in. Row heights are fixed (`rowHeight`,
/// `heightForRowAt`) or self-sizing (`automaticDimension`, measured as each row first appears, with
/// `estimatedRowHeight` standing in until then).
@preconcurrency @MainActor open class UITableView: UIScrollView, UIDataSourceTranslating, UISpringLoadedInteractionSupporting {

    // MARK: Init

    public init(frame: CGRect, style: UITableView.Style) {
        _style = style
        super.init(frame: frame)
        _tableSetup()
    }

    public override init(frame: CGRect) {
        _style = .plain
        super.init(frame: frame)
        _tableSetup()
    }

    public required init?(coder: NSCoder) {
        _style = coder._interfaceBuilderValue("style") ?? .plain
        super.init(coder: coder)
        _tableSetup()
    }

    private func _tableSetup() {
        _ListContextMenu.install(on: self)
        alwaysBounceVertical = true
        _withoutAppearanceTracking { backgroundColor = _style == .plain ? .systemBackground : .systemGroupedBackground }
    }

    // MARK: Editing state

    lazy var _swipeController = _UISwipeActionsController(owner: self)
    var _reorder: _TableReorder?
    /// Set by updates with an animation other than `.none`: rows that stay glide to their new places.
    var _updateAnimated = false
    var _pendingRowAnimation: _TableUpdateAnimation?
    var _indexTitles: [String]?
    var _indexView: _UITableViewIndexView?
    /// Whether the data source implements `commit` and `moveRowAt`, each probed the first time it matters.
    var _probedDataSource: (id: ObjectIdentifier, commits: Bool?, moves: Bool?)?
    /// Rows handed to the prefetch data source, and the offset prefetching last looked from.
    var _prefetched = Set<IndexPath>()
    var _prefetchOffset: CGPoint?

    // MARK: Configuration

    private let _style: UITableView.Style
    open var style: UITableView.Style { _style }

    open weak var dataSource: (any UITableViewDataSource)? {
        didSet {
            UIView._deferringResigns {
                for (_, cell) in _visibleCells { _enqueue(cell) }
                _visibleCells = [:]
                _recycleHeadersAndFooters()
                _selected = []
                _invalidateModel()
            }
        }
    }

    /// The scroll view's delegate, as a table view delegate.
    var _delegate: (any UITableViewDelegate)? { delegate as? any UITableViewDelegate }

    public class var automaticDimension: CGFloat { -1 }

    open var rowHeight: CGFloat = UITableView.automaticDimension { didSet { _invalidateModel() } }
    open var estimatedRowHeight: CGFloat = UITableView.automaticDimension { didSet { _invalidateModel() } }
    open var sectionHeaderHeight: CGFloat = UITableView.automaticDimension { didSet { _invalidateModel() } }
    open var sectionFooterHeight: CGFloat = UITableView.automaticDimension { didSet { _invalidateModel() } }
    open var estimatedSectionHeaderHeight: CGFloat = UITableView.automaticDimension
    open var estimatedSectionFooterHeight: CGFloat = UITableView.automaticDimension
    open var sectionHeaderTopPadding: CGFloat = UITableView.automaticDimension {
        didSet {
            _appearanceDidSet(.tableHeaderTopPadding, \UITableView.sectionHeaderTopPadding)
        }
    }
    open var fillerRowHeight: CGFloat = UITableView.automaticDimension

    open var separatorStyle: UITableViewCell.SeparatorStyle = .singleLine { didSet { _separatorsDidSet() } }
    open var separatorColor: UIColor? = .separator {
        didSet {
            _separatorsDidSet()
            _appearanceDidSet(.tableSeparatorColor, \UITableView.separatorColor)
        }
    }
    open var separatorEffect: UIVisualEffect? { didSet { _appearanceDidSet(.tableSeparatorEffect, \UITableView.separatorEffect) } }
    open var separatorInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 0) {
        didSet {
            _hasOwnSeparatorInset = true
            _restyleVisibleCells()
            _appearanceDidSet(.tableSeparatorInset, \UITableView.separatorInset)
        }
    }
    /// Whether the app set `separatorInset`: with `.fromAutomaticInsets`, the default adds nothing to the
    /// automatic insets.
    private(set) var _hasOwnSeparatorInset = false
    /// With `.fromAutomaticInsets`, `separatorInset` (the table's or a cell's) adds to the automatic insets,
    /// the cell content's layout margins on both sides; with `.fromCellEdges`, it's from the cell's edges.
    open var separatorInsetReference: UITableView.SeparatorInsetReference = .fromCellEdges {
        didSet { if separatorInsetReference != oldValue { _restyleVisibleCells() } }
    }

    /// Whether the app chose the separators' style or color. Then they show in every theme.
    private var _hasOwnSeparators = false

    private func _separatorsDidSet() {
        _hasOwnSeparators = true
        if _hasModel, _rowGap != _laidOutGap { _invalidateModel() }
        _restyleVisibleCells()
    }

    private var _showsSeparators: Bool { separatorStyle != .none && (_hasOwnSeparators || _look.style.showsSeparators) }

    /// The space between a section's rows, where the theme has it in place of separators.
    private var _rowGap: CGFloat { _style == .plain || _showsSeparators ? 0 : _look.style.segments?.gap ?? 0 }

    /// The gap the model has.
    private var _laidOutGap: CGFloat = 0

    // MARK: Theme

    /// The theme's list style, looked up once for each layout and handed to the cells, headers and footers.
    private(set) lazy var _look = _ListLook.of(self)

    /// Looks up the theme. Another one than before has other rows on screen and other heights.
    private func _updateLook() {
        let look = _ListLook.of(self)
        guard look !== _look else { return }
        _look = look
        _lookChanged = _hasModel
        _remeasure = true
    }

    private var _lookChanged = false

    open var cellLayoutMarginsFollowReadableWidth = false
    open var insetsContentViewsToSafeArea = true
    open var isPrefetchingEnabled = true
    open weak var prefetchDataSource: (any UITableViewDataSourcePrefetching)?
    open var remembersLastFocusedIndexPath = false
    open var selectionFollowsFocus = false
    open var allowsFocus = false
    open var allowsFocusDuringEditing = false
    /// On by default, as `UIDragInteraction.isEnabledByDefault` is here (see ListDragDrop.swift).
    open var dragInteractionEnabled = UIDragInteraction.isEnabledByDefault { didSet { _updateDragDrop() } }
    open weak var dragDelegate: (any UITableViewDragDelegate)? { didSet { _updateDragDrop() } }
    open weak var dropDelegate: (any UITableViewDropDelegate)? { didSet { _updateDragDrop() } }
    open var hasActiveDrag: Bool { _dragDrop.hasActiveDrag }
    open var hasActiveDrop: Bool { _dragDrop.hasActiveDrop }
    /// Drag and drop's interactions, gaps and placeholders.
    lazy var _dragDrop = _ListDragDropState()
    /// Space opened between rows for a drop, by the index path it opens before.
    var _dropGaps: [IndexPath: CGFloat] = [:]
    /// Stored: section headers always span the table's width here (see docs/uikit/limits.md).
    open var contentHuggingElements: UITableViewContentHuggingElements = []
    open var isSpringLoaded = false
    open var selfSizingInvalidation: UITableView.SelfSizingInvalidation = .enabled
    open var sectionIndexMinimumDisplayRowCount = 0
    open var sectionIndexColor: UIColor? { didSet { _appearanceDidSet(.tableIndexColor, \UITableView.sectionIndexColor) } }
    open var sectionIndexBackgroundColor: UIColor? { didSet { _appearanceDidSet(.tableIndexBackground, \UITableView.sectionIndexBackgroundColor) } }
    open var sectionIndexTrackingBackgroundColor: UIColor? {
        didSet {
            _appearanceDidSet(.tableIndexTrackingBackground, \UITableView.sectionIndexTrackingBackgroundColor)
        }
    }

    open var backgroundView: UIView? {
        didSet {
            guard backgroundView !== oldValue else { return }
            oldValue?.removeFromSuperview()
            if let v = backgroundView { insertSubview(v, at: 0) }
            setNeedsLayout()
        }
    }

    open var tableHeaderView: UIView? {
        didSet {
            guard tableHeaderView !== oldValue else { return }
            oldValue?.removeFromSuperview()
            if let v = tableHeaderView { insertSubview(v, at: backgroundView == nil ? 0 : 1) }
            _invalidateModel()
        }
    }

    open var tableFooterView: UIView? {
        didSet {
            guard tableFooterView !== oldValue else { return }
            oldValue?.removeFromSuperview()
            if let v = tableFooterView { insertSubview(v, at: backgroundView == nil ? 0 : 1) }
            _invalidateModel()
        }
    }

    // MARK: Registration and reuse

    private var _cellClasses: [String: UITableViewCell.Type] = [:]
    private var _headerFooterClasses: [String: UITableViewHeaderFooterView.Type] = [:]
    private var _cellPool: [String: [UITableViewCell]] = [:]
    private var _headerFooterPool: [String: [UITableViewHeaderFooterView]] = [:]
    /// Cells being reconfigured: dequeuing for their index path hands back the cell itself.
    private var _reconfiguring: [IndexPath: UITableViewCell] = [:]
    /// The row (the data source's index path) and frame the table is asking its data source for a cell for: as
    /// on iOS, the cell dequeued for it already has the row's frame and is in the table when it's configured.
    private var _dequeueRow: (indexPath: IndexPath, frame: CGRect)?
    private static let titleHeaderIdentifier = "_UITableViewTitleHeaderFooter"

    /// Cells registered as nibs or prototypes: how to build each.
    private var _cellMakers: [String: () -> UITableViewCell] = [:]
    private var _headerFooterMakers: [String: () -> UITableViewHeaderFooterView] = [:]

    open func register(_ cellClass: AnyClass?, forCellReuseIdentifier identifier: String) {
        _cellMakers[identifier] = nil
        guard let cellClass else { _cellClasses[identifier] = nil; return }
        guard let type = cellClass as? UITableViewCell.Type else {
            preconditionFailure("UIKit: \(cellClass) registered for \(identifier) isn't a UITableViewCell subclass")
        }
        _cellClasses[identifier] = type
    }

    /// Registers a nib whose one top-level object is the cell (see `UINib` for how nibs load on Android).
    open func register(_ nib: UINib?, forCellReuseIdentifier identifier: String) {
        _cellClasses[identifier] = nil
        guard let nib else { _cellMakers[identifier] = nil; return }
        _cellMakers[identifier] = { UITableView._loadReusable(nib, identifier, as: UITableViewCell.self) }
    }

    open func register(_ nib: UINib?, forHeaderFooterViewReuseIdentifier identifier: String) {
        _headerFooterClasses[identifier] = nil
        guard let nib else { _headerFooterMakers[identifier] = nil; return }
        _headerFooterMakers[identifier] = { UITableView._loadReusable(nib, identifier, as: UITableViewHeaderFooterView.self) }
    }

    /// A storyboard prototype cell (see InterfaceBuilder.swift).
    func _registerCellMaker(_ identifier: String, _ make: @escaping () -> UITableViewCell) {
        _cellClasses[identifier] = nil
        _cellMakers[identifier] = make
    }

    /// The one top-level object of a registered nib, which must be a `T`, as iOS requires.
    static func _loadReusable<T: UIView>(_ nib: UINib, _ identifier: String, as type: T.Type) -> T {
        let objects = nib.instantiate(withOwner: nil, options: nil)
        guard objects.count == 1, let view = objects[0] as? T else {
            preconditionFailure("UIKit: invalid nib registered for identifier (\(identifier)) - nib must contain exactly one top level object which must be a \(T.self) instance")
        }
        return view
    }

    open func register(_ aClass: AnyClass?, forHeaderFooterViewReuseIdentifier identifier: String) {
        _headerFooterMakers[identifier] = nil
        guard let aClass else { _headerFooterClasses[identifier] = nil; return }
        guard let type = aClass as? UITableViewHeaderFooterView.Type else {
            preconditionFailure("UIKit: \(aClass) registered for \(identifier) isn't a UITableViewHeaderFooterView subclass")
        }
        _headerFooterClasses[identifier] = type
    }

    /// A recycled cell with this identifier, or a new one of the registered class, or nil.
    @discardableResult open func dequeueReusableCell(withIdentifier identifier: String) -> UITableViewCell? {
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
        guard let type = _cellClasses[identifier] else { return nil }
        _cellsCreated += 1
        return type.init(_reuseIdentifier: identifier)
    }

    @discardableResult open func dequeueReusableCell(withIdentifier identifier: String, for indexPath: IndexPath) -> UITableViewCell {
        if let cell = _reconfiguring[indexPath], cell.reuseIdentifier == identifier {
            _reconfiguring[indexPath] = nil
            return cell
        }
        guard let cell = dequeueReusableCell(withIdentifier: identifier) else {
            preconditionFailure("UIKit: unable to dequeue a cell with identifier \(identifier) - register a class for it first")
        }
        if let row = _dequeueRow, row.indexPath == indexPath {
            if cell.superview !== self { _insertCell(cell) }
            let old = cell.bounds.size
            if cell.frame != row.frame { cell.frame = row.frame }
            cell._contentViewFollowSize(from: old)
        }
        return cell
    }

    @discardableResult open func dequeueReusableHeaderFooterView(withIdentifier identifier: String) -> UITableViewHeaderFooterView? {
        if var pool = _headerFooterPool[identifier], let view = pool.popLast() {
            _headerFooterPool[identifier] = pool
            view.prepareForReuse()
            return view
        }
        if let make = _headerFooterMakers[identifier] {
            let view = make()
            view._reuseIdentifier = identifier
            return view
        }
        guard let type = _headerFooterClasses[identifier] else { return nil }
        return type.init(_reuseIdentifier: identifier)
    }

    /// How many cells this table has made, for tests and the demo's reuse log.
    var _cellsCreated = 0
    /// Every cell the table holds: on screen and waiting for reuse.
    var _cellCount: (visible: Int, queued: Int) { (_visibleCells.count, _cellPool.values.reduce(0) { $0 + $1.count }) }

    func _enqueue(_ cell: UITableViewCell) {
        cell.removeFromSuperview()
        UIView.performWithoutAnimation {
            cell.setHighlighted(false, animated: false)
            cell.setSelected(false, animated: false)
            cell.alpha = 1
        }
        if let id = cell.reuseIdentifier { _cellPool[id, default: []].append(cell) }
    }

    private func _enqueue(headerFooter view: UIView) {
        view.removeFromSuperview()
        if let v = view as? UITableViewHeaderFooterView, let id = v.reuseIdentifier { _headerFooterPool[id, default: []].append(v) }
    }

    // MARK: Model

    struct _Section {
        var rowHeights: [CGFloat] = []
        /// Self-sizing rows not yet measured at the current width (their height is an estimate).
        var rowEstimated: [Bool] = []
        var rowTops: [CGFloat] = []
        var headerHeight: CGFloat = 0
        var footerHeight: CGFloat = 0
        var top: CGFloat = 0
        var footerTop: CGFloat = 0
        var bottom: CGFloat = 0
        var headerTitle: String?
        var footerTitle: String?
        var rowCount: Int { rowHeights.count }
        var rowsTop: CGFloat { top + headerHeight }
    }

    /// What a row brings through an update: its height and whether that's an estimate, whether it's
    /// selected, and its cell if it's on screen.
    struct _RowState {
        var height: CGFloat
        var estimated: Bool
        var selected = false
        var cell: UITableViewCell?
        var fadeIn = false
    }

    var _sections: [_Section] = []
    var _hasModel = false
    private var _modelWidth: CGFloat = -1
    var _contentHeight: CGFloat = 0
    var _selected = Set<IndexPath>()
    var _visibleCells: [IndexPath: UITableViewCell] = [:]
    private var _visibleHeaders: [Int: UIView] = [:]
    private var _visibleFooters: [Int: UIView] = [:]
    private var _fadeInRows = Set<IndexPath>()

    private func _invalidateModel() {
        _hasModel = false
        setNeedsLayout()
    }

    func _ensureModel() {
        if !_hasModel { _rebuildModel(carrying: nil) }
    }

    var _rowWidth: CGFloat {
        let safe = safeAreaInsets
        return max(0, bounds.width - safe.left - safe.right - (_style == .insetGrouped ? 2 * Self.insetGroupedMargin : 0))
    }

    static let insetGroupedMargin: CGFloat = 16

    /// The height a row has before it's measured.
    private func _estimatedHeight(_ indexPath: IndexPath) -> CGFloat {
        if let d = _delegate, let h = _OptionalRequirement.probe({ d.tableView(self, estimatedHeightForRowAt: indexPath) }), h > 0 { return h }
        if estimatedRowHeight > 0 { return estimatedRowHeight }
        return rowHeight > 0 ? rowHeight : _look.style.height
    }

    /// A row's fixed height, or nil for a self-sizing one.
    private func _fixedHeight(_ indexPath: IndexPath) -> CGFloat? {
        if let d = _delegate, let h = _OptionalRequirement.probe({ d.tableView(self, heightForRowAt: indexPath) }) {
            return h == UITableView.automaticDimension ? nil : max(0, h)
        }
        return rowHeight == UITableView.automaticDimension ? nil : max(0, rowHeight)
    }

    /// Queries the data source and delegate for the sections, rows and heights. `carrying` keeps rows'
    /// measured heights, selection and cells through an update (indexed by the new index paths).
    func _rebuildModel(carrying carried: [[_RowState]]?) {
        _hasModel = true
        _modelWidth = bounds.width
        let sectionCount = dataSource.map { ds in _OptionalRequirement.probe({ ds.numberOfSections(in: self) }) ?? 1 } ?? 0
        var sections: [_Section] = []
        sections.reserveCapacity(sectionCount)
        var selected = Set<IndexPath>()
        var visible: [IndexPath: UITableViewCell] = [:]
        var fadeIn = Set<IndexPath>()
        for s in 0..<sectionCount {
            var section = _Section()
            let rows = max(0, dataSource?.tableView(self, numberOfRowsInSection: s) ?? 0)
            let carriedRows = carried.flatMap { s < $0.count ? $0[s] : nil }
            if let carriedRows, carriedRows.count != rows {
                Platforms.current?.log(.warning, "UIKit: invalid table update: section \(s) has \(rows) rows, but the update leaves \(carriedRows.count)")
            }
            section.rowHeights.reserveCapacity(rows)
            section.rowEstimated.reserveCapacity(rows)
            for r in 0..<rows {
                let ip = IndexPath(row: r, section: s)
                let state = carriedRows.flatMap { r < $0.count ? $0[r] : nil }
                if let fixed = _fixedHeight(ip) {
                    section.rowHeights.append(fixed)
                    section.rowEstimated.append(false)
                } else if let state {
                    section.rowHeights.append(state.height)
                    section.rowEstimated.append(state.estimated)
                } else {
                    section.rowHeights.append(_estimatedHeight(ip))
                    section.rowEstimated.append(true)
                }
                if let state {
                    if state.selected { selected.insert(ip) }
                    if let cell = state.cell { visible[ip] = cell }
                    if state.fadeIn { fadeIn.insert(ip) }
                }
            }
            section.headerTitle = dataSource?.tableView(self, titleForHeaderInSection: s)
            section.footerTitle = dataSource?.tableView(self, titleForFooterInSection: s)
            sections.append(section)
        }
        // Cells of rows that went away.
        if let carried {
            let kept = Set(visible.values.map(ObjectIdentifier.init))
            for cell in carried.joined().compactMap(\.cell) where !kept.contains(ObjectIdentifier(cell)) { _enqueue(cell) }
        }
        _sections = sections
        if carried != nil {
            _selected = selected
            _visibleCells = visible
            _fadeInRows.formUnion(fadeIn)
        }
        for s in 0..<_sections.count {
            _sections[s].headerHeight = _headerFooterHeight(s, footer: false)
            _sections[s].footerHeight = _headerFooterHeight(s, footer: true)
        }
        _recomputeOffsets()
        _loadIndexTitles()
    }

    /// A section header's or footer's height: the delegate's, `sectionHeaderHeight`, or measured.
    private func _headerFooterHeight(_ s: Int, footer: Bool) -> CGFloat {
        let explicit: CGFloat?
        if let d = _delegate {
            explicit = footer ? _OptionalRequirement.probe({ d.tableView(self, heightForFooterInSection: s) })
                : _OptionalRequirement.probe({ d.tableView(self, heightForHeaderInSection: s) })
        } else {
            explicit = nil
        }
        if let explicit, explicit != UITableView.automaticDimension { return max(0, explicit) }
        let title = footer ? _sections[s].footerTitle : _sections[s].headerTitle
        let view = footer ? _delegate?.tableView(self, viewForFooterInSection: s) : _delegate?.tableView(self, viewForHeaderInSection: s)
        let fixed = footer ? sectionFooterHeight : sectionHeaderHeight
        // A reusable view made just to measure goes back to its queue: the delegate is asked again when the
        // section shows, so only the visible sections' views exist.
        defer { if let hf = view as? UITableViewHeaderFooterView, hf.superview == nil, hf.reuseIdentifier != nil { _enqueue(headerFooter: hf) } }
        if explicit == nil, fixed != UITableView.automaticDimension, _style != .plain || view != nil || title != nil {
            return max(0, fixed)
        }
        let width = _headerWidth
        if let view {
            if let hf = view as? UITableViewHeaderFooterView {
                hf._look = _look
                hf._tableStyle = _style
                hf._isFooter = footer
                return hf._preferredHeight(forWidth: width)
            }
            // A cell as the header (dequeued from the table, say) has its constraints in its content view.
            if !view.constraints.isEmpty || view.subviews.contains(where: { !$0.translatesAutoresizingMaskIntoConstraints })
                || (view as? UITableViewCell)?._contentUsesAutoLayout == true {
                return ceil(view.systemLayoutSizeFitting(CGSize(width: width, height: 0), withHorizontalFittingPriority: .required,
                                                         verticalFittingPriority: .fittingSizeLevel).height)
            }
            return view.frame.height
        }
        if let title, !title.isEmpty {
            let measurer = _titleMeasurer
            measurer._look = _look
            measurer._tableStyle = _style
            measurer._isFooter = footer
            measurer._title = title
            return measurer._preferredHeight(forWidth: width)
        }
        guard _style != .plain else { return 0 }
        // Grouped sections are spaced apart even without titles.
        return !footer && s == 0 && tableHeaderView == nil ? 35 : 17.5
    }

    private lazy var _titleMeasurer = UITableViewHeaderFooterView(reuseIdentifier: nil)

    var _headerWidth: CGFloat {
        let safe = safeAreaInsets
        return max(0, bounds.width - safe.left - safe.right)
    }

    func _recomputeOffsets() {
        let gaps = _dropGaps, rowGap = _rowGap
        _laidOutGap = rowGap
        var y = tableHeaderView?.frame.height ?? 0
        for s in 0..<_sections.count {
            _sections[s].top = y
            y += _sections[s].headerHeight
            let n = _sections[s].rowCount
            if _sections[s].rowTops.count != n { _sections[s].rowTops = Array(repeating: 0, count: n) }
            _sections[s].rowHeights.withUnsafeBufferPointer { heights in
                _sections[s].rowTops.withUnsafeMutableBufferPointer { tops in
                    for r in 0..<n {
                        if !gaps.isEmpty, let gap = gaps[IndexPath(row: r, section: s)] { y += gap }
                        if r > 0 { y += rowGap }
                        tops[r] = y
                        y += heights[r]
                    }
                }
            }
            if !gaps.isEmpty, let gap = gaps[IndexPath(row: n, section: s)] { y += gap }
            _sections[s].footerTop = y
            y += _sections[s].footerHeight
            _sections[s].bottom = y
        }
        _contentHeight = y + (tableFooterView?.frame.height ?? 0)
    }

    // MARK: Data

    open var numberOfSections: Int {
        _ensureModel()
        return _sections.count
    }

    @discardableResult open func numberOfRows(inSection section: Int) -> Int {
        _ensureModel()
        return section >= 0 && section < _sections.count ? _sections[section].rowCount : 0
    }

    func _isValid(_ indexPath: IndexPath) -> Bool {
        indexPath.count == 2 && indexPath.section >= 0 && indexPath.section < _sections.count
            && indexPath.row >= 0 && indexPath.row < _sections[indexPath.section].rowCount
    }

    open func reloadData() { UIView._deferringResigns { _reloadData() } }

    private func _reloadData() {
        _swipeController.close(animated: false)
        for (_, cell) in _visibleCells { _enqueue(cell) }
        _visibleCells = [:]
        _recycleHeadersAndFooters()
        _selected = []
        _fadeInRows = []
        _prefetched = []
        _rebuildModel(carrying: nil)
        setNeedsLayout()
    }

    private func _recycleHeadersAndFooters() {
        for (_, v) in _visibleHeaders { _enqueue(headerFooter: v) }
        for (_, v) in _visibleFooters { _enqueue(headerFooter: v) }
        _visibleHeaders = [:]
        _visibleFooters = [:]
    }

    // MARK: Updates

    private enum _Update {
        case insertRows([IndexPath], UITableView.RowAnimation)
        case deleteRows([IndexPath])
        case reloadRows([IndexPath])
        case insertSections(IndexSet, UITableView.RowAnimation)
        case deleteSections(IndexSet)
        case reloadSections(IndexSet)
        case moveRow(IndexPath, IndexPath)
        case moveSection(Int, Int)
    }

    private var _updateDepth = 0
    private var _pendingUpdates: [_Update] = []

    open var hasUncommittedUpdates: Bool { _updateDepth > 0 && !_pendingUpdates.isEmpty }

    open func beginUpdates() { _updateDepth += 1 }

    open func endUpdates() {
        guard _updateDepth > 0 else { return }
        _updateDepth -= 1
        guard _updateDepth == 0 else { return }
        let updates = _pendingUpdates
        _pendingUpdates = []
        _apply(updates)
    }

    open func performBatchUpdates(_ updates: (() -> Void)?, completion: ((Bool) -> Void)? = nil) {
        beginUpdates()
        updates?()
        endUpdates()
        if let completion { DispatchQueue.main.async { completion(true) } }
    }

    private func _record(_ update: _Update) {
        if _updateDepth > 0 { _pendingUpdates.append(update) } else { _apply([update]) }
    }

    open func insertRows(at indexPaths: [IndexPath], with animation: UITableView.RowAnimation) { _noteAnimation(animation); _record(.insertRows(indexPaths, animation)) }
    open func deleteRows(at indexPaths: [IndexPath], with animation: UITableView.RowAnimation) { _noteAnimation(animation); _record(.deleteRows(indexPaths)) }
    open func reloadRows(at indexPaths: [IndexPath], with animation: UITableView.RowAnimation) { _noteAnimation(animation); _record(.reloadRows(indexPaths)) }
    open func insertSections(_ sections: IndexSet, with animation: UITableView.RowAnimation) { _noteAnimation(animation); _record(.insertSections(sections, animation)) }
    open func deleteSections(_ sections: IndexSet, with animation: UITableView.RowAnimation) { _noteAnimation(animation); _record(.deleteSections(sections)) }
    open func reloadSections(_ sections: IndexSet, with animation: UITableView.RowAnimation) { _noteAnimation(animation); _record(.reloadSections(sections)) }
    open func moveRow(at indexPath: IndexPath, to newIndexPath: IndexPath) { _noteAnimation(.automatic); _record(.moveRow(indexPath, newIndexPath)) }
    open func moveSection(_ section: Int, toSection newSection: Int) { _noteAnimation(.automatic); _record(.moveSection(section, newSection)) }

    /// Asks the data source again for the cells of these rows, reusing the cells on screen.
    open func reconfigureRows(at indexPaths: [IndexPath]) {
        _ensureModel()
        for ip in indexPaths {
            guard _isValid(ip), let cell = _visibleCells[ip], let ds = dataSource else { continue }
            _reconfiguring[ip] = cell
            let result = ds.tableView(self, cellForRowAt: ip)
            _reconfiguring[ip] = nil
            if result !== cell {
                _enqueue(cell)
                _visibleCells[ip] = nil
                _adopt(result, at: ip)
            }
            if _sections[ip.section].rowEstimated[ip.row] == false, _fixedHeight(ip) == nil {
                _sections[ip.section].rowEstimated[ip.row] = true
            }
        }
        setNeedsLayout()
    }

    /// Applies updates as iOS orders them: reloads and deletes in the old index paths, then inserts in
    /// the new ones. Rows keep their measured heights, selection and on-screen cells; the counts must
    /// match the data source afterwards.
    private func _apply(_ updates: [_Update]) { UIView._deferringResigns { _applyUpdates(updates) } }

    private func _applyUpdates(_ updates: [_Update]) {
        let animated = _updateAnimated
        _updateAnimated = false
        _swipeController.close(animated: false)
        _prefetched = []
        guard _hasModel else { _rebuildModel(carrying: nil); setNeedsLayout(); return }
        let animation = animated ? _beginRowAnimation() : nil
        // Self-sizing rows on screen are measured again, as on iOS, so an empty `beginUpdates()` /
        // `endUpdates()` pair resizes a cell whose content changed.
        // Sections whose rows come from the data source afterwards (inserted or reloaded), kept in step with `rows`.
        var fromDataSource = [Bool](repeating: false, count: _sections.count)
        var rows: [[_RowState]] = _sections.enumerated().map { s, section in
            (0..<section.rowCount).map { r in
                let ip = IndexPath(row: r, section: s)
                let cell = _visibleCells[ip]
                return _RowState(height: section.rowHeights[r], estimated: section.rowEstimated[r] || cell != nil,
                                 selected: _selected.contains(ip), cell: cell)
            }
        }
        var discarded: [UITableViewCell] = []
        func fresh(_ ip: IndexPath, fade: Bool) -> _RowState {
            _RowState(height: _estimatedHeight(ip), estimated: true, fadeIn: fade)
        }
        // Reloads.
        for update in updates {
            switch update {
            case .reloadRows(let ips):
                for ip in ips where ip.section < rows.count && ip.row < rows[ip.section].count {
                    if let c = rows[ip.section][ip.row].cell { discarded.append(c) }
                    rows[ip.section][ip.row].cell = nil
                    rows[ip.section][ip.row].estimated = true
                }
            case .reloadSections(let set):
                for s in set where s < rows.count {
                    discarded += rows[s].compactMap(\.cell)
                    rows[s] = []
                    fromDataSource[s] = true
                }
            default: break
            }
        }
        // Deletes (and the old ends of moves), last first.
        var movedRows: [(IndexPath, _RowState)] = []
        var movedSections: [(Int, [_RowState])] = []
        var rowDeletes: [IndexPath] = []
        var sectionDeletes = IndexSet()
        for update in updates {
            switch update {
            case .deleteRows(let ips): rowDeletes += ips
            case .moveRow(let from, _): rowDeletes.append(from)
            case .deleteSections(let set): sectionDeletes.formUnion(set)
            case .moveSection(let from, _): sectionDeletes.insert(from)
            default: break
            }
        }
        var removedRows: [IndexPath: _RowState] = [:]
        for ip in rowDeletes.sorted(by: >) where ip.section < rows.count && ip.row < rows[ip.section].count {
            removedRows[ip] = rows[ip.section].remove(at: ip.row)
        }
        var removedSections: [Int: [_RowState]] = [:]
        for s in sectionDeletes.reversed() where s < rows.count {
            removedSections[s] = rows.remove(at: s)
            fromDataSource.remove(at: s)
        }
        for update in updates {
            if case .moveRow(let from, let to) = update, let state = removedRows.removeValue(forKey: from) { movedRows.append((to, state)) }
            if case .moveSection(let from, let to) = update, let state = removedSections.removeValue(forKey: from) { movedSections.append((to, state)) }
        }
        for state in removedRows.values { if let c = state.cell { discarded.append(c) } }
        for states in removedSections.values { discarded += states.compactMap(\.cell) }
        // Inserts (and the new ends of moves), first first.
        var sectionInserts: [(Int, [_RowState])] = movedSections
        var rowInserts: [(IndexPath, _RowState)] = movedRows
        for update in updates {
            switch update {
            case .insertSections(let set, _): for s in set { sectionInserts.append((s, [])) }
            case .insertRows(let ips, let animation): for ip in ips { rowInserts.append((ip, fresh(ip, fade: animation != .none))) }
            default: break
            }
        }
        let moved = Set(movedSections.map(\.0))
        for (s, states) in sectionInserts.sorted(by: { $0.0 < $1.0 }) {
            let at = min(s, rows.count)
            rows.insert(states, at: at)
            fromDataSource.insert(!moved.contains(s), at: at)
        }
        for (ip, state) in rowInserts.sorted(by: { $0.0 < $1.0 }) where ip.section < rows.count {
            rows[ip.section].insert(state, at: min(ip.row, rows[ip.section].count))
        }
        // Sections that were reloaded or inserted empty take the data source's rows, as new ones.
        let sectionCount = dataSource.map { ds in _OptionalRequirement.probe({ ds.numberOfSections(in: self) }) ?? 1 } ?? 0
        // As on iOS, an update that leaves other counts than the data source's ends the app.
        if let ds = dataSource {
            precondition(rows.count == sectionCount,
                         "UIKit: invalid table update: the data source has \(sectionCount) sections, but the update leaves \(rows.count)")
            for s in 0..<rows.count where !fromDataSource[s] {
                let n = max(0, ds.tableView(self, numberOfRowsInSection: s))
                precondition(rows[s].count == n,
                             "UIKit: invalid table update: section \(s) of the data source has \(n) rows, but the update leaves \(rows[s].count)")
            }
        }
        while rows.count < sectionCount { rows.append([]) }
        if rows.count > sectionCount {
            for states in rows[sectionCount...] { discarded += states.compactMap(\.cell) }
            rows.removeLast(rows.count - sectionCount)
        }
        for s in 0..<rows.count {
            let n = max(0, dataSource?.tableView(self, numberOfRowsInSection: s) ?? 0)
            if rows[s].count > n {
                discarded += rows[s][n...].compactMap(\.cell)
                rows[s].removeLast(rows[s].count - n)
            }
            while rows[s].count < n { rows[s].append(fresh(IndexPath(row: rows[s].count, section: s), fade: true)) }
        }
        for c in discarded {
            if let ip = _visibleCells.first(where: { $0.value === c })?.key { _delegate?.tableView(self, didEndDisplaying: c, forRowAt: ip) }
            // Deleted rows fade out where they were, then go back to the queue.
            if let animation, c.superview === self { animation.removed.append(c) } else { _enqueue(c) }
        }
        _recycleHeadersAndFooters()
        _rebuildModel(carrying: rows)
        if let animation {
            // Cells in the queue now (deleted ones) aren't animated as survivors.
            _pendingRowAnimation = animation
        }
        setNeedsLayout()
    }

    // MARK: Geometry

    @discardableResult open func rectForRow(at indexPath: IndexPath) -> CGRect {
        _ensureModel()
        guard _isValid(indexPath) else { return .zero }
        let s = _sections[indexPath.section]
        return CGRect(x: 0, y: s.rowTops[indexPath.row], width: bounds.width, height: s.rowHeights[indexPath.row])
    }

    @discardableResult open func rect(forSection section: Int) -> CGRect {
        _ensureModel()
        guard section >= 0 && section < _sections.count else { return .zero }
        let s = _sections[section]
        return CGRect(x: 0, y: s.top, width: bounds.width, height: s.bottom - s.top)
    }

    @discardableResult open func rectForHeader(inSection section: Int) -> CGRect {
        _ensureModel()
        guard section >= 0 && section < _sections.count else { return .zero }
        let s = _sections[section]
        return CGRect(x: 0, y: s.top, width: bounds.width, height: s.headerHeight)
    }

    @discardableResult open func rectForFooter(inSection section: Int) -> CGRect {
        _ensureModel()
        guard section >= 0 && section < _sections.count else { return .zero }
        let s = _sections[section]
        return CGRect(x: 0, y: s.footerTop, width: bounds.width, height: s.footerHeight)
    }

    /// The last row in `section` whose top is at or above `y`.
    private func _row(in section: _Section, atY y: CGFloat) -> Int {
        var lo = 0, hi = section.rowCount - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if section.rowTops[mid] <= y { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    @discardableResult open func indexPathForRow(at point: CGPoint) -> IndexPath? {
        _ensureModel()
        for (i, s) in _sections.enumerated() where point.y >= s.rowsTop && point.y < s.footerTop && s.rowCount > 0 {
            let r = _row(in: s, atY: point.y)
            if point.y < s.rowTops[r] + s.rowHeights[r] { return IndexPath(row: r, section: i) }
        }
        return nil
    }

    @discardableResult open func indexPathsForRows(in rect: CGRect) -> [IndexPath]? {
        _ensureModel()
        var result: [IndexPath] = []
        for (i, s) in _sections.enumerated() where s.rowCount > 0 && s.rowsTop < rect.maxY && s.footerTop > rect.minY {
            var r = _row(in: s, atY: rect.minY)
            while r < s.rowCount && s.rowTops[r] < rect.maxY {
                if s.rowTops[r] + s.rowHeights[r] > rect.minY { result.append(IndexPath(row: r, section: i)) }
                r += 1
            }
        }
        return result
    }

    @discardableResult open func cellForRow(at indexPath: IndexPath) -> UITableViewCell? { _visibleCells[indexPath] }

    @discardableResult open func indexPath(for cell: UITableViewCell) -> IndexPath? {
        _visibleCells.first { $0.value === cell }?.key
    }

    open var visibleCells: [UITableViewCell] {
        _visibleCells.sorted { $0.key < $1.key }.map(\.value)
    }

    open var indexPathsForVisibleRows: [IndexPath]? {
        _visibleCells.keys.sorted()
    }

    @discardableResult open func headerView(forSection section: Int) -> UITableViewHeaderFooterView? {
        _visibleHeaders[section] as? UITableViewHeaderFooterView
    }

    @discardableResult open func footerView(forSection section: Int) -> UITableViewHeaderFooterView? {
        _visibleFooters[section] as? UITableViewHeaderFooterView
    }

    // MARK: Scrolling

    open func scrollToRow(at indexPath: IndexPath, at scrollPosition: UITableView.ScrollPosition, animated: Bool) {
        _ensureModel()
        guard _isValid(indexPath) else {
            let rows = indexPath.count == 2 ? numberOfRows(inSection: indexPath.section) : 0
            preconditionFailure("UIKit: can't scroll the table view to \(indexPath): section \(indexPath.count == 2 ? indexPath.section : -1) has \(rows) rows")
        }
        layoutIfNeeded()
        var rect = rectForRow(at: indexPath)
        // A pinned header covers the top of the visible area in plain tables.
        if _style == .plain { rect.origin.y -= _sections[indexPath.section].headerHeight; rect.size.height += _sections[indexPath.section].headerHeight }
        let inset = adjustedContentInset
        let visibleHeight = bounds.height - inset.top - inset.bottom
        var y = contentOffset.y
        switch scrollPosition {
        case .top: y = rect.minY - inset.top
        case .middle: y = rect.midY - inset.top - visibleHeight / 2
        case .bottom: y = rect.maxY - bounds.height + inset.bottom
        case .none:
            if rect.minY < contentOffset.y + inset.top { y = rect.minY - inset.top }
            else if rect.maxY > contentOffset.y + bounds.height - inset.bottom { y = rect.maxY - bounds.height + inset.bottom }
        }
        y = min(max(y, _minOffset.y), _maxOffset.y)
        setContentOffset(CGPoint(x: contentOffset.x, y: y), animated: animated)
    }

    open func scrollToNearestSelectedRow(at scrollPosition: UITableView.ScrollPosition, animated: Bool) {
        guard let first = _selected.min() else { return }
        scrollToRow(at: first, at: scrollPosition, animated: animated)
    }

    // MARK: Selection

    open var allowsSelection = true { didSet { if !allowsSelection { _deselectAll(animated: false) } } }
    open var allowsMultipleSelection = false
    open var allowsSelectionDuringEditing = false
    open var allowsMultipleSelectionDuringEditing = false
    /// Whether a tap selects, and whether more than one can be selected, in the current editing state
    /// (`allowsMultipleSelectionDuringEditing` allows selecting while editing by itself, as on iOS).
    var _selectionAllowed: Bool { isEditing ? allowsSelectionDuringEditing || allowsMultipleSelectionDuringEditing : allowsSelection }
    var _multipleSelectionAllowed: Bool { isEditing ? allowsMultipleSelectionDuringEditing : allowsMultipleSelection }
    private var _isEditing = false
    open var isEditing: Bool {
        get { _isEditing }
        set { setEditing(newValue, animated: false) }
    }

    /// Editing shows the rows' delete, insert and reorder controls (and closes any swiped row).
    open func setEditing(_ editing: Bool, animated: Bool) {
        _swipeController.close(animated: false)
        guard editing != _isEditing else { return }
        _isEditing = editing
        if !editing, _reorder != nil { _endReorder(commit: false) }
        for (ip, cell) in _visibleCells {
            _configureEditing(cell, at: ip)
            cell.setEditing(editing, animated: animated && window != nil)
        }
        // Selections made while not editing don't carry over, and vice versa (as on iOS).
        _deselectAll(animated: false)
    }

    open var indexPathForSelectedRow: IndexPath? { _selected.min() }
    open var indexPathsForSelectedRows: [IndexPath]? { _selected.isEmpty ? nil : _selected.sorted() }

    open func selectRow(at indexPath: IndexPath?, animated: Bool, scrollPosition: UITableView.ScrollPosition) {
        _ensureModel()
        guard let indexPath else { _deselectAll(animated: animated); return }
        // As on iOS, a row the table doesn't have is selected all the same; scrolling to it ends the app.
        guard indexPath.count == 2, allowsSelection else { return }
        if !_multipleSelectionAllowed { _deselectAll(animated: animated, except: indexPath) }
        _selected.insert(indexPath)
        _visibleCells[indexPath]?.setSelected(true, animated: animated)
        if scrollPosition != .none { scrollToRow(at: indexPath, at: scrollPosition, animated: animated) }
    }

    open func deselectRow(at indexPath: IndexPath, animated: Bool) {
        guard _selected.remove(indexPath) != nil else { return }
        _visibleCells[indexPath]?.setSelected(false, animated: animated)
    }

    private func _deselectAll(animated: Bool, except keep: IndexPath? = nil) {
        for ip in _selected where ip != keep { deselectRow(at: ip, animated: animated) }
    }

    /// A tap on a row: the delegate's will/did select and deselect, as on iOS.
    func _userSelect(_ indexPath: IndexPath) {
        let d = _delegate
        if _multipleSelectionAllowed, _selected.contains(indexPath) {
            let target = d.flatMap { d in _OptionalRequirement.probe { d.tableView(self, willDeselectRowAt: indexPath) } } ?? indexPath
            guard let target else { return }
            deselectRow(at: target, animated: false)
            d?.tableView(self, didDeselectRowAt: target)
            NotificationCenter.default.post(name: UITableView.selectionDidChangeNotification, object: self)
            return
        }
        let proposed = d.flatMap { d in _OptionalRequirement.probe { d.tableView(self, willSelectRowAt: indexPath) } } ?? indexPath
        guard let target = proposed, _isValid(target) else { return }
        if !_multipleSelectionAllowed {
            for other in _selected where other != target {
                let t = d.flatMap { d in _OptionalRequirement.probe { d.tableView(self, willDeselectRowAt: other) } } ?? other
                guard let t else { continue }
                deselectRow(at: t, animated: false)
                d?.tableView(self, didDeselectRowAt: t)
            }
        }
        _selected.insert(target)
        _visibleCells[target]?.setSelected(true, animated: false)
        d?.tableView(self, didSelectRowAt: target)
        NotificationCenter.default.post(name: UITableView.selectionDidChangeNotification, object: self)
    }

    /// A screen reader's double tap on a cell: selects (or toggles) its row as a tap does. False when the
    /// cell isn't a visible row or rows can't be selected.
    func _accessibilitySelect(_ cell: UITableViewCell) -> Bool {
        guard _accessibilityCanSelect(cell), let ip = indexPath(for: cell) else { return false }
        _userSelect(ip)
        return true
    }

    /// Whether a tap would select the cell's row: the table allows selection and the delegate lets it highlight.
    func _accessibilityCanSelect(_ cell: UITableViewCell) -> Bool {
        guard _selectionAllowed, let ip = indexPath(for: cell) else { return false }
        return _delegate.flatMap { d in _OptionalRequirement.probe { d.tableView(self, shouldHighlightRowAt: ip) } } ?? true
    }

    // MARK: Touches

    private var _touchedRow: IndexPath?
    private var _touchSwallowed = false
    private weak var _touchedCell: UITableViewCell?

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
        guard _touchedRow == nil, _selectionAllowed, let touch = touches.first,
              let ip = indexPathForRow(at: touch.location(in: self)), let cell = _visibleCells[ip],
              // A touch on a section header pinned over the row isn't the row's.
              touch.view.map({ $0.isDescendant(of: cell) }) ?? true else {
            super.touchesBegan(touches, with: event)
            return
        }
        let should = _delegate.flatMap { d in _OptionalRequirement.probe { d.tableView(self, shouldHighlightRowAt: ip) } } ?? true
        _touchedRow = ip
        _touchedCell = cell
        guard should else { return }
        cell.setHighlighted(true, animated: false)
        _delegate?.tableView(self, didHighlightRowAt: ip)
    }

    open override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let ip = _touchedRow, let cell = _touchedCell, let touch = touches.first else { super.touchesMoved(touches, with: event); return }
        let inside = cell.bounds.contains(touch.location(in: cell))
        if !inside && cell.isHighlighted {
            cell.setHighlighted(false, animated: false)
            _delegate?.tableView(self, didUnhighlightRowAt: ip)
        }
    }

    open override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if _touchSwallowed { _touchSwallowed = false; return }
        guard let ip = _touchedRow, let touch = touches.first else { super.touchesEnded(touches, with: event); return }
        let cell = _touchedCell
        _touchedRow = nil
        _touchedCell = nil
        let wasHighlighted = cell?.isHighlighted ?? false
        if wasHighlighted {
            cell?.setHighlighted(false, animated: false)
            _delegate?.tableView(self, didUnhighlightRowAt: ip)
        }
        guard wasHighlighted, let cell, cell.bounds.contains(touch.location(in: cell)), _visibleCells[ip] === cell else { return }
        _userSelect(ip)
    }

    open override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let ip = _touchedRow else { super.touchesCancelled(touches, with: event); return }
        if let cell = _touchedCell, cell.isHighlighted {
            cell.setHighlighted(false, animated: false)
            _delegate?.tableView(self, didUnhighlightRowAt: ip)
        }
        _touchedRow = nil
        _touchedCell = nil
    }

    // MARK: Layout

    /// A new content size category re-measures self-sizing rows and title headers, as a new width does.
    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if _ListLook.of(self) !== _look { setNeedsLayout() }
        guard traitCollection.preferredContentSizeCategory != previousTraitCollection?.preferredContentSizeCategory, _hasModel else { return }
        _remeasure = true
        setNeedsLayout()
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        // As on iOS, a table reads its counts when it comes on screen: updates from then on must match them.
        _ensureModel()
        if _ListLook.of(self) !== _look { setNeedsLayout() }
    }

    private var _remeasure = false

    open override func layoutSubviews() {
        super.layoutSubviews()
        UIView._deferringResigns { _layoutRows() }
        _layoutDropPlaceholders()
    }

    private func _layoutRows() {
        _updateLook()
        if !_hasModel || _modelWidth != bounds.width || _remeasure {
            _remeasure = false
            // A new width re-measures self-sizing rows (their current heights become the estimates).
            if _hasModel {
                let rows = _sections.enumerated().map { s, section in
                    (0..<section.rowCount).map { r in
                        _RowState(height: _lookChanged && section.rowEstimated[r] ? _estimatedHeight(IndexPath(row: r, section: s)) : section.rowHeights[r],
                                  estimated: true, selected: _selected.contains(IndexPath(row: r, section: s)),
                                  cell: _visibleCells[IndexPath(row: r, section: s)])
                    }
                }
                _lookChanged = false
                _recycleHeadersAndFooters()
                _rebuildModel(carrying: rows)
            } else {
                _rebuildModel(carrying: nil)
            }
        }
        backgroundView?.frame = bounds
        var passes = 0
        while _tile() {
            passes += 1
            if passes == 8 { _tileHeadersAndFooters(in: bounds); break }
        }
        _runPendingRowAnimation()
        _layoutIndex()
        _prefetchIfNeeded()
    }

    /// Places the table header and footer, the visible rows and the visible section headers and footers,
    /// recycling what scrolled away. Returns true when measuring a row changed the layout, so it has
    /// to run again.
    private func _tile() -> Bool {
        let width = bounds.width
        if let v = tableHeaderView { v.frame = CGRect(x: 0, y: 0, width: width, height: v.frame.height) }
        let size = CGSize(width: width, height: _contentHeight)
        if contentSize != size { contentSize = size }
        if let v = tableFooterView {
            v.frame = CGRect(x: 0, y: _contentHeight - v.frame.height, width: width, height: v.frame.height)
        }

        let visible = bounds
        let safe = safeAreaInsets
        let rowX = safe.left + (_style == .insetGrouped ? Self.insetGroupedMargin : 0)
        let rowWidth = _rowWidth
        var wanted = indexPathsForRows(in: visible) ?? []
        // As on iOS, the row holding the first responder (a text field being edited) isn't recycled while it is
        // off screen (behind the keyboard, or after a rotation), so editing doesn't end.
        if let responder = UIResponder._firstResponder as? UIView,
           let held = _visibleCells.first(where: { responder.isDescendant(of: $0.value) })?.key, !wanted.contains(held),
           held.section < _sections.count, held.row < _sections[held.section].rowCount {
            wanted.append(held)
        }
        let wantedSet = Set(wanted)
        var heightsChanged = false
        var shift: CGFloat = 0
        for (ip, cell) in _visibleCells where !wantedSet.contains(ip) && _reorder?.cell !== cell {
            _visibleCells[ip] = nil
            _enqueue(cell)
            _delegate?.tableView(self, didEndDisplaying: cell, forRowAt: ip)
        }
        for ip in wanted {
            let section = _sections[ip.section]
            let cell: UITableViewCell
            if let existing = _visibleCells[ip] {
                cell = existing
                if cell.superview !== self { _insertCell(cell) }
            } else {
                guard let ds = dataSource else { continue }
                let dataIP = _dataIndexPath(ip)
                _dequeueRow = (dataIP, CGRect(x: rowX, y: section.rowTops[ip.row], width: rowWidth, height: section.rowHeights[ip.row]))
                cell = ds.tableView(self, cellForRowAt: dataIP)
                _dequeueRow = nil
                _adopt(cell, at: ip)
            }
            _style(cell, at: ip)
            // The row being dragged follows the finger; a swiped row is moved sideways.
            if _reorder?.cell === cell { continue }
            cell.frame = CGRect(x: rowX + _swipeController.displacement(for: cell), y: section.rowTops[ip.row], width: rowWidth, height: section.rowHeights[ip.row])
            if section.rowEstimated[ip.row] {
                _sections[ip.section].rowEstimated[ip.row] = false
                let measured = cell._preferredHeight(forWidth: rowWidth)
                let old = section.rowHeights[ip.row]
                if abs(measured - old) > 0.01 {
                    _sections[ip.section].rowHeights[ip.row] = measured
                    cell.frame.size.height = measured
                    heightsChanged = true
                    // Rows above the visible area don't push the visible ones around.
                    if section.rowTops[ip.row] < visible.minY - 0.5 { shift += measured - old }
                }
            }
        }
        // Every newly shown row is measured before the offsets are redone once (not once per row).
        if heightsChanged {
            _recomputeOffsets()
            _shiftContentOffset(by: CGPoint(x: 0, y: shift))
            return true
        }

        _tileHeadersAndFooters(in: visible)
        return false
    }

    /// Takes a cell the data source returned for `ip` into the table.
    private func _adopt(_ cell: UITableViewCell, at ip: IndexPath) {
        _visibleCells[ip] = cell
        cell._tableView = self
        // Indexed dequeue may already have inserted the cell below a pinned header or footer.
        // Inserting it again at the section view's index would move it above that view.
        if cell.superview !== self { _insertCell(cell) }
        UIView.performWithoutAnimation {
            cell.setSelected(_selected.contains(ip), animated: false)
            cell.setHighlighted(false, animated: false)
        }
        cell.setNeedsLayout()
        _configureEditing(cell, at: ip)
        cell._showingDeleteConfirmation = false
        cell.setEditing(isEditing, animated: false)
        _delegate?.tableView(self, willDisplay: cell, forRowAt: ip)
        if _fadeInRows.remove(ip) != nil {
            UIView.performWithoutAnimation { cell.alpha = 0 }
            UIView.animate(withDuration: 0.25, delay: 0, options: .allowUserInteraction) { cell.alpha = 1 }
        }
    }

    /// The table style's look for a cell: background, separator and inset-grouped corners.
    private func _style(_ cell: UITableViewCell, at ip: IndexPath) {
        let count = _sections[ip.section].rowCount
        let isFirst = ip.row == 0, isLast = ip.row == count - 1
        cell._look = _look
        cell._tableStyle = _style
        cell._applyDefaultBackgroundColor(_style == .plain ? .systemBackground : .secondarySystemGroupedBackground)
        cell._separatorColor = separatorColor
        let separated = _showsSeparators
        cell._showsSeparator = separated && !(isLast && _style != .plain)
        cell._showsTopSeparator = false
        if _style == .insetGrouped {
            // The first row's separator is drawn by the second row (see `_showsTopSeparator`).
            if isFirst && !isLast { cell._showsSeparator = false }
            if ip.row == 1 { cell._showsTopSeparator = separated }
            if _look.style.segments != nil {
                cell._segment = .init(isFirst: isFirst, isLast: isLast, isJoined: separated)
                return
            }
            cell._segment = nil
            var corners: CACornerMask = []
            if isFirst { corners.formUnion([.layerMinXMinYCorner, .layerMaxXMinYCorner]) }
            if isLast { corners.formUnion([.layerMinXMaxYCorner, .layerMaxXMaxYCorner]) }
            // Runs for every visible cell on every frame: only touch the layer when something changes.
            let radius: CGFloat = corners.isEmpty ? 0 : _look.groupRadius
            let masked: CACornerMask = corners.isEmpty ? [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner] : corners
            if cell.layer.cornerRadius != radius { cell.layer.cornerRadius = radius }
            if cell.layer.maskedCorners != masked { cell.layer.maskedCorners = masked }
        } else if cell.layer.cornerRadius != 0 {
            cell.layer.cornerRadius = 0
        }
    }

    private func _restyleVisibleCells() {
        for (ip, cell) in _visibleCells where _isValid(ip) { _style(cell, at: ip); cell.setNeedsLayout() }
    }

    private func _isSectionView(_ v: UIView) -> Bool {
        v is _UIScrollViewScrollIndicator || _visibleHeaders.values.contains { $0 === v } || _visibleFooters.values.contains { $0 === v }
    }

    /// Cells go below the section headers and footers (which pin over them) and the scroll indicators.
    func _insertCell(_ cell: UITableViewCell) {
        if let i = subviews.firstIndex(where: _isSectionView) { insertSubview(cell, at: i) } else { addSubview(cell) }
    }

    private func _insertHeaderFooter(_ view: UIView) {
        if let i = subviews.firstIndex(where: { $0 is _UIScrollViewScrollIndicator }) { insertSubview(view, at: i) } else { addSubview(view) }
    }

    /// The header or footer view for a section: the delegate's, or a title view.
    private func _makeHeaderFooter(_ s: Int, footer: Bool) -> UIView? {
        if let v = footer ? _delegate?.tableView(self, viewForFooterInSection: s) : _delegate?.tableView(self, viewForHeaderInSection: s) { return v }
        guard let title = footer ? _sections[s].footerTitle : _sections[s].headerTitle, !title.isEmpty else { return nil }
        let view = dequeueReusableHeaderFooterView(withIdentifier: Self.titleHeaderIdentifier)
            ?? UITableViewHeaderFooterView(reuseIdentifier: Self.titleHeaderIdentifier)
        view._title = title
        return view
    }

    private func _tileHeadersAndFooters(in visible: CGRect) {
        let safe = safeAreaInsets
        let x = safe.left, width = _headerWidth
        let pinTop = visible.minY + adjustedContentInset.top
        let pinBottom = visible.maxY - adjustedContentInset.bottom
        var keepHeaders = Set<Int>(), keepFooters = Set<Int>()
        for (s, section) in _sections.enumerated() {
            guard section.bottom > visible.minY && section.top < visible.maxY else { continue }
            if section.headerHeight > 0 {
                var y = section.top
                if _style == .plain { y = max(section.top, min(pinTop, section.footerTop - section.headerHeight)) }
                let frame = CGRect(x: x, y: y, width: width, height: section.headerHeight)
                if frame.intersects(visible) {
                    if _visibleHeaders[s] == nil, let v = _makeHeaderFooter(s, footer: false) {
                        _visibleHeaders[s] = v
                        _prepareHeaderFooter(v, footer: false)
                        _insertHeaderFooter(v)
                        _delegate?.tableView(self, willDisplayHeaderView: v, forSection: s)
                    }
                    if let v = _visibleHeaders[s] { v.frame = frame; keepHeaders.insert(s) }
                }
            }
            if section.footerHeight > 0 {
                var y = section.footerTop
                if _style == .plain { y = min(section.footerTop, max(pinBottom - section.footerHeight, section.rowsTop)) }
                let frame = CGRect(x: x, y: y, width: width, height: section.footerHeight)
                if frame.intersects(visible) {
                    if _visibleFooters[s] == nil, let v = _makeHeaderFooter(s, footer: true) {
                        _visibleFooters[s] = v
                        _prepareHeaderFooter(v, footer: true)
                        _insertHeaderFooter(v)
                        _delegate?.tableView(self, willDisplayFooterView: v, forSection: s)
                    }
                    if let v = _visibleFooters[s] { v.frame = frame; keepFooters.insert(s) }
                }
            }
        }
        for (s, v) in _visibleHeaders where !keepHeaders.contains(s) {
            _visibleHeaders[s] = nil
            _enqueue(headerFooter: v)
            _delegate?.tableView(self, didEndDisplayingHeaderView: v, forSection: s)
        }
        for (s, v) in _visibleFooters where !keepFooters.contains(s) {
            _visibleFooters[s] = nil
            _enqueue(headerFooter: v)
            _delegate?.tableView(self, didEndDisplayingFooterView: v, forSection: s)
        }
    }

    private func _prepareHeaderFooter(_ v: UIView, footer: Bool) {
        guard let hf = v as? UITableViewHeaderFooterView else { return }
        hf._look = _look
        hf._tableStyle = _style
        hf._isFooter = footer
        // Plain tables pin headers and footers over the rows, so they need a background (unless the app set one).
        hf._applyDefaultBackgroundColor(_style == .plain ? .systemBackground : nil)
        hf.setNeedsLayout()
    }

    /// Asks the data source for the section index titles again.
    open func reloadSectionIndexTitles() {
        _loadIndexTitles()
        setNeedsLayout()
    }

    // MARK: Index path translation (no diffable data source reordering: the identity)

    open func dataSourceIndexPath(forPresentationIndexPath presentationIndexPath: IndexPath?) -> IndexPath? { presentationIndexPath }
    open func dataSourceSectionIndex(forPresentationSectionIndex presentationSectionIndex: Int) -> Int { presentationSectionIndex }
    open func performUsingPresentationValues(_ actionsToTranslate: () -> Void) { actionsToTranslate() }
    open func presentationIndexPath(forDataSourceIndexPath dataSourceIndexPath: IndexPath?) -> IndexPath? { dataSourceIndexPath }
    open func presentationSectionIndex(forDataSourceSectionIndex dataSourceSectionIndex: Int) -> Int { dataSourceSectionIndex }

    // MARK: @generated stubs begin UITableView
    public static let indexSearch: String = "{search}"
    nonisolated public static let selectionDidChangeNotification: NSNotification.Name = NSNotification.Name(rawValue: "UITableViewSelectionDidChangeNotification")
    // MARK: @generated stubs end
}

/// Returns nil from an optional requirement that returns an optional, and tells a probe the conformer
/// lacks it, for requirements whose nil means something (`willSelectRowAt`'s nil cancels the selection).
func _optionalRequirementNil<T>() -> T? {
    if _OptionalRequirement.probing { _OptionalRequirement.missing = true }
    return nil
}

extension UITableViewDelegate {
    public func tableView(_ tableView: UITableView, willSelectRowAt indexPath: IndexPath) -> IndexPath? { _optionalRequirementNil() }
    public func tableView(_ tableView: UITableView, willDeselectRowAt indexPath: IndexPath) -> IndexPath? { _optionalRequirementNil() }
}
