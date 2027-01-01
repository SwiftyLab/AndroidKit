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

// MARK: - Optional data source requirements that return nothing

/// A `Void` optional requirement's default: does nothing, but tells a probe the method isn't implemented
/// (so a table knows whether rows can be deleted or moved).
func _optionalRequirementVoid() {
    if _OptionalRequirement.probing { _OptionalRequirement.missing = true }
}

/// The default of an optional requirement that adjusts a proposed value: hands the proposal back, and
/// tells a probe the conformer lacks it (so a move goes where the finger is, as on iOS).
func _optionalRequirementProposal<T>(_ proposed: T) -> T {
    if _OptionalRequirement.probing { _OptionalRequirement.missing = true }
    return proposed
}

extension UITableViewDelegate {
    public func tableView(_ tableView: UITableView, targetIndexPathForMoveFromRowAt sourceIndexPath: IndexPath,
                          toProposedIndexPath proposedDestinationIndexPath: IndexPath) -> IndexPath {
        _optionalRequirementProposal(proposedDestinationIndexPath)
    }
}

extension UICollectionViewDelegate {
    public func collectionView(_ collectionView: UICollectionView, targetIndexPathForMoveFromItemAt currentIndexPath: IndexPath,
                               toProposedIndexPath proposedIndexPath: IndexPath) -> IndexPath {
        _optionalRequirementProposal(proposedIndexPath)
    }

    public func collectionView(_ collectionView: UICollectionView, targetIndexPathForMoveOfItemFromOriginalIndexPath originalIndexPath: IndexPath,
                               atCurrentIndexPath currentIndexPath: IndexPath, toProposedIndexPath proposedIndexPath: IndexPath) -> IndexPath {
        _optionalRequirementProposal(proposedIndexPath)
    }
}

extension UITableViewDataSource {
    public func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        _optionalRequirementVoid()
    }

    public func tableView(_ tableView: UITableView, moveRowAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
        _optionalRequirementVoid()
    }
}

extension UICollectionViewDataSource {
    public func collectionView(_ collectionView: UICollectionView, moveItemAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
        _optionalRequirementVoid()
    }
}

// MARK: - Editing

extension UITableView {
    func _noteAnimation(_ animation: UITableView.RowAnimation) {
        if animation != .none { _updateAnimated = true }
    }

    /// Whether the data source implements `commit` (so rows can be deleted or inserted) and `moveRowAt`
    /// (so rows can be reordered). Each is found once per data source, only when it first matters (a swipe;
    /// editing), by calling it with no effect: `commit` with the `.none` style, and `moveRowAt` moving the
    /// first row onto itself.
    private func _dataSourceImplements(commit: Bool) -> Bool {
        guard let ds = dataSource else { return false }
        let id = ObjectIdentifier(ds)
        if _probedDataSource?.id != id { _probedDataSource = (id, nil, nil) }
        if let known = commit ? _probedDataSource?.commits : _probedDataSource?.moves { return known }
        guard let s = _sections.firstIndex(where: { $0.rowCount > 0 }) else { return false }
        let ip = IndexPath(row: 0, section: s)
        if commit {
            let found = _OptionalRequirement.probe({ ds.tableView(self, commit: .none, forRowAt: ip) }) != nil
            _probedDataSource?.commits = found
            return found
        }
        let found = _OptionalRequirement.probe({ ds.tableView(self, moveRowAt: ip, to: ip) }) != nil
        _probedDataSource?.moves = found
        return found
    }

    var _dataSourceCommits: Bool { _dataSourceImplements(commit: true) }
    var _dataSourceMoves: Bool { _dataSourceImplements(commit: false) }

    /// The row's editing style: the delegate's, or delete for rows the data source lets be edited.
    func _editingStyle(at ip: IndexPath) -> UITableViewCell.EditingStyle {
        guard let ds = dataSource else { return .none }
        let canEdit = _OptionalRequirement.probe({ ds.tableView(self, canEditRowAt: ip) }) ?? true
        guard canEdit else { return .none }
        if let d = delegate as? any UITableViewDelegate, let style = _OptionalRequirement.probe({ d.tableView(self, editingStyleForRowAt: ip) }) {
            return style
        }
        return .delete
    }

    /// Whether the row shows a reorder control while editing.
    func _canMoveRow(at ip: IndexPath) -> Bool {
        guard let ds = dataSource else { return false }
        if let can = _OptionalRequirement.probe({ ds.tableView(self, canMoveRowAt: ip) }), !can { return false }
        return _dataSourceMoves
    }

    /// Tells a cell its editing style and whether it can move, for its controls.
    func _configureEditing(_ cell: UITableViewCell, at ip: IndexPath) {
        let data = _dataIndexPath(ip)
        cell._editingStyle = _editingStyle(at: data)
        // Reorder controls only show while editing, so the data source is only asked then.
        cell._canMove = isEditing && _canMoveRow(at: data)
        if let d = delegate as? any UITableViewDelegate, let indent = _OptionalRequirement.probe({ d.tableView(self, shouldIndentWhileEditingRowAt: data) }) {
            cell.shouldIndentWhileEditing = indent
        }
    }

    /// The data source commits an edit (a delete from the delete control or swipe, or an insert).
    func _commit(_ style: UITableViewCell.EditingStyle, at ip: IndexPath) {
        dataSource?.tableView(self, commit: style, forRowAt: ip)
    }

    func _revealDeleteConfirmation(at ip: IndexPath) { _swipeController.reveal(at: ip, leading: false) }

    // MARK: Update animations

    func _beginRowAnimation() -> _TableUpdateAnimation? {
        guard window != nil else { return nil }
        let animation = _pendingRowAnimation ?? _TableUpdateAnimation()
        for cell in _visibleCells.values where animation.oldFrames[ObjectIdentifier(cell)] == nil {
            animation.oldFrames[ObjectIdentifier(cell)] = cell.frame
        }
        return animation
    }

    /// After an animated update's layout: rows that stayed glide from where they were, removed ones fade out.
    func _runPendingRowAnimation() {
        guard let animation = _pendingRowAnimation else { return }
        _pendingRowAnimation = nil
        var moves: [(UIView, CGRect)] = []
        for cell in _visibleCells.values {
            guard let old = animation.oldFrames[ObjectIdentifier(cell)], old != cell.frame, _reorder?.cell !== cell else { continue }
            let new = cell.frame
            UIView.performWithoutAnimation { cell.frame = old }
            moves.append((cell, new))
        }
        let removed = animation.removed
        guard !moves.isEmpty || !removed.isEmpty else { return }
        for v in removed { sendSubviewToBack(v) }
        if let bg = backgroundView { sendSubviewToBack(bg) }
        UIView.animate(withDuration: 0.3, delay: 0, options: .allowUserInteraction, animations: {
            for (v, f) in moves { v.frame = f }
            for v in removed { v.alpha = 0 }
        }, completion: { [weak self] _ in
            guard let self else { return }
            for cell in removed where !self._visibleCells.values.contains(where: { $0 === cell }) {
                cell.alpha = 1
                self._enqueue(cell)
            }
        })
    }

    // MARK: Reordering

    /// The data source's index path for a presented row (they differ while a row is being dragged).
    func _dataIndexPath(_ ip: IndexPath) -> IndexPath {
        guard let r = _reorder, ip.count == 2 else { return ip }
        if ip == r.current { return r.original }
        var row = ip.row
        if ip.section == r.current.section && row > r.current.row { row -= 1 }
        if ip.section == r.original.section && row >= r.original.row { row += 1 }
        return IndexPath(row: row, section: ip.section)
    }

    func _beginReorder(_ cell: UITableViewCell, at point: CGPoint) {
        guard _reorder == nil, let ip = indexPath(for: cell) else { return }
        _reorder = _TableReorder(original: ip, cell: cell, touchOffset: point.y - cell.center.y)
        cell._isReordering = true
        bringSubviewToFront(cell)
        UIView.animate(withDuration: 0.2, delay: 0, options: .allowUserInteraction) {
            cell.alpha = 0.9
            cell.layer.shadowOpacity = 0.25
            cell.layer.shadowRadius = 8
            cell.layer.shadowOffset = CGSize(width: 0, height: 2)
        }
    }

    func _updateReorder(to point: CGPoint) {
        guard let r = _reorder, let cell = r.cell else { return }
        // The row follows the finger vertically, within the content.
        let half = cell.bounds.height / 2
        let y = min(max(point.y - r.touchOffset, half), max(half, contentSize.height - half))
        cell.center = CGPoint(x: cell.center.x, y: y)
        _autoscrollForReorder(point)
        // The row it's over (by its center) is where it would go.
        guard let proposedRaw = _reorderSlot(forCenterY: y) else { return }
        var proposed = proposedRaw
        if let d = delegate as? any UITableViewDelegate,
           let t = _OptionalRequirement.probe({ d.tableView(self, targetIndexPathForMoveFromRowAt: r.original, toProposedIndexPath: proposedRaw) }) {
            proposed = t
        }
        guard proposed != r.current, proposed.section < _sections.count, proposed.row <= _sections[proposed.section].rowCount else { return }
        _moveRowInModel(from: r.current, to: proposed)
        r.current = proposed
    }

    /// The slot (index path) whose row contains `y`, among the rows other than the dragged one.
    private func _reorderSlot(forCenterY y: CGFloat) -> IndexPath? {
        guard let r = _reorder else { return nil }
        for (s, section) in _sections.enumerated() {
            guard y >= section.top && y < section.bottom || s == _sections.count - 1 && y >= section.bottom else { continue }
            if section.rowCount == 0 { return IndexPath(row: 0, section: s) }
            for row in 0..<section.rowCount {
                let top = section.rowTops[row], h = section.rowHeights[row]
                if y < top + h || row == section.rowCount - 1 {
                    let ip = IndexPath(row: row, section: s)
                    if ip == r.current { return r.current }
                    return ip
                }
            }
        }
        return nil
    }

    /// Moves a row's height (and its cell and selection) in the table's model, so the other rows make
    /// room for the dragged one.
    private func _moveRowInModel(from: IndexPath, to: IndexPath) {
        let animation = _beginRowAnimation()
        let height = _sections[from.section].rowHeights.remove(at: from.row)
        let estimated = _sections[from.section].rowEstimated.remove(at: from.row)
        let toRow = min(to.row, _sections[to.section].rowCount)
        _sections[to.section].rowHeights.insert(height, at: toRow)
        _sections[to.section].rowEstimated.insert(estimated, at: toRow)
        func remap(_ ip: IndexPath) -> IndexPath {
            if ip == from { return IndexPath(row: toRow, section: to.section) }
            var row = ip.row
            if ip.section == from.section && row > from.row { row -= 1 }
            if ip.section == to.section && row >= toRow { row += 1 }
            return IndexPath(row: row, section: ip.section)
        }
        var cells: [IndexPath: UITableViewCell] = [:]
        for (ip, cell) in _visibleCells { cells[remap(ip)] = cell }
        _visibleCells = cells
        _selected = Set(_selected.map(remap))
        _recomputeOffsets()
        _pendingRowAnimation = animation
        setNeedsLayout()
        layoutIfNeeded()
    }

    /// Scrolls while the dragged row is near the top or bottom edge.
    private func _autoscrollForReorder(_ point: CGPoint) {
        let inset = adjustedContentInset
        let top = bounds.minY + inset.top, bottom = bounds.maxY - inset.bottom
        var dy: CGFloat = 0
        if point.y < top + 40 { dy = -8 } else if point.y > bottom - 40 { dy = 8 }
        guard dy != 0 else { return }
        let o = CGPoint(x: contentOffset.x, y: min(max(contentOffset.y + dy, _minOffset.y), _maxOffset.y))
        if o != contentOffset { contentOffset = o }
    }

    func _endReorder(commit: Bool) {
        guard let r = _reorder else { return }
        let cell = r.cell
        if !commit && r.current != r.original {
            _moveRowInModel(from: r.current, to: r.original)
            r.current = r.original
        }
        _reorder = nil
        if r.current != r.original { dataSource?.tableView(self, moveRowAt: r.original, to: r.current) }
        cell?._isReordering = false
        setNeedsLayout()
        let from = cell?.frame
        layoutIfNeeded()
        if let cell, let ip = indexPath(for: cell) {
            let section = _sections[ip.section]
            let target = CGRect(x: cell.frame.minX, y: section.rowTops[ip.row], width: cell.frame.width, height: section.rowHeights[ip.row])
            if let from { UIView.performWithoutAnimation { cell.frame = from } }
            UIView.animate(withDuration: 0.25, delay: 0, options: .allowUserInteraction) {
                cell.frame = target
                cell.alpha = 1
                cell.layer.shadowOpacity = 0
            }
        }
    }

    // MARK: Prefetching

    /// Tells the prefetch data source about the rows within a screen of the visible ones, in the direction
    /// the content is scrolling, and cancels the ones that left that range (as iOS does).
    func _prefetchIfNeeded() {
        guard isPrefetchingEnabled, let prefetcher = prefetchDataSource else { return }
        let b = bounds
        // The first look is ahead, below the rows; after that, the way the content moved.
        let delta = _prefetchOffset.map { b.minY - $0.y } ?? 1
        _prefetchOffset = b.origin
        guard delta != 0 else { return }
        let ahead = b.union(b.offsetBy(dx: 0, dy: delta > 0 ? b.height : -b.height))
        let visible = Set(_visibleCells.keys)
        let near = Set(indexPathsForRows(in: ahead) ?? []).subtracting(visible)
        let new = near.subtracting(_prefetched).sorted()
        let gone = _prefetched.subtracting(near).subtracting(visible).sorted()
        _prefetched = near
        if !new.isEmpty { prefetcher.tableView(self, prefetchRowsAt: new) }
        if !gone.isEmpty { prefetcher.tableView(self, cancelPrefetchingForRowsAt: gone) }
    }

    // MARK: Section index

    func _loadIndexTitles() {
        let titles = dataSource.flatMap { $0.sectionIndexTitles(for: self) }
        _indexTitles = titles?.isEmpty == true ? nil : titles
    }

    /// The section index along the trailing edge, over the visible rows.
    func _layoutIndex() {
        let total = _sections.reduce(0) { $0 + $1.rowCount }
        guard let titles = _indexTitles, total >= sectionIndexMinimumDisplayRowCount else {
            _indexView?.removeFromSuperview()
            _indexView = nil
            return
        }
        let view = _indexView ?? _UITableViewIndexView(table: self)
        _indexView = view
        if view.superview !== self { addSubview(view) }
        view.titles = titles
        view.textColor = sectionIndexColor
        view.normalBackground = sectionIndexBackgroundColor
        view.trackingBackground = sectionIndexTrackingBackgroundColor
        let inset = adjustedContentInset
        let width: CGFloat = 16
        let frame = CGRect(x: bounds.maxX - safeAreaInsets.right - width, y: bounds.minY + inset.top,
                           width: width, height: max(0, bounds.height - inset.top - inset.bottom))
        if view.frame != frame { view.frame = frame }
        bringSubviewToFront(view)
    }

    /// The index's title at `index` was touched: scroll its section to the top.
    func _indexSelected(_ title: String, at index: Int) {
        guard let ds = dataSource else { return }
        let section = _OptionalRequirement.probe({ ds.tableView(self, sectionForSectionIndexTitle: title, at: index) }) ?? index
        guard section >= 0, section < _sections.count else { return }
        let y = min(max(_sections[section].top - adjustedContentInset.top, _minOffset.y), _maxOffset.y)
        setContentOffset(CGPoint(x: contentOffset.x, y: y), animated: false)
    }
}

/// A row being dragged by its reorder control.
@MainActor final class _TableReorder {
    let original: IndexPath
    var current: IndexPath
    weak var cell: UITableViewCell?
    let touchOffset: CGFloat

    init(original: IndexPath, cell: UITableViewCell, touchOffset: CGFloat) {
        self.original = original
        current = original
        self.cell = cell
        self.touchOffset = touchOffset
    }
}

/// An animated update's rows before it happened.
@MainActor final class _TableUpdateAnimation {
    var oldFrames: [ObjectIdentifier: CGRect] = [:]
    var removed: [UITableViewCell] = []
}

// MARK: - Swipe actions owner

extension UITableView: _UISwipeActionsOwner {
    package func _swipeConfiguration(at indexPath: IndexPath, leading: Bool) -> UISwipeActionsConfiguration? {
        let d = delegate as? any UITableViewDelegate
        if leading { return d?.tableView(self, leadingSwipeActionsConfigurationForRowAt: indexPath) }
        if let config = d?.tableView(self, trailingSwipeActionsConfigurationForRowAt: indexPath) { return config }
        // The deprecated row actions become swipe actions, as on iOS.
        if let rowActions = d?.tableView(self, editActionsForRowAt: indexPath), !rowActions.isEmpty {
            return UISwipeActionsConfiguration(actions: rowActions.map { $0._contextualAction(for: indexPath) })
        }
        // Without one, rows the data source can delete get a Delete action (swipe to delete). In editing mode the
        // delete control's tap reveals it whether or not the data source commits, as on iOS.
        guard _editingStyle(at: indexPath) == .delete, _dataSourceCommits || isEditing else { return nil }
        let title = d?.tableView(self, titleForDeleteConfirmationButtonForRowAt: indexPath) ?? "Delete"
        let action = UIContextualAction(style: .destructive, title: title) { [weak self] _, _, done in
            guard let self else { return }
            self._commit(.delete, at: indexPath)
            done(true)
        }
        return UISwipeActionsConfiguration(actions: [action])
    }

    package func _swipeIndexPath(at point: CGPoint) -> IndexPath? {
        guard _reorder == nil else { return nil }
        return indexPathForRow(at: point)
    }

    package func _swipeCell(at indexPath: IndexPath) -> UIView? { cellForRow(at: indexPath) }

    package func _swipeStateDidChange(_ cell: UIView, swiped: Bool) {
        guard let cell = cell as? UITableViewCell else { return }
        cell._showingDeleteConfirmation = swiped
        let ip = indexPath(for: cell)
        if let d = delegate as? any UITableViewDelegate {
            if swiped, let ip { d.tableView(self, willBeginEditingRowAt: ip) } else if !swiped { d.tableView(self, didEndEditingRowAt: ip) }
        }
        if !swiped { setNeedsLayout() }
    }
}

// MARK: - Section index view

/// The column of section index titles at a table's trailing edge; touching or dragging along it jumps
/// to the sections.
@MainActor final class _UITableViewIndexView: UIControl {
    private weak var table: UITableView?
    var titles: [String] = [] { didSet { if titles != oldValue { _rebuild() } } }
    // Set on every layout pass (each scrolled frame): only a change does any work.
    var textColor: UIColor? { didSet { if textColor != oldValue { _rebuild() } } }
    var normalBackground: UIColor? { didSet { if normalBackground != oldValue { _updateBackground() } } }
    var trackingBackground: UIColor? { didSet { if trackingBackground != oldValue { _updateBackground() } } }
    private var labels: [UILabel] = []
    private var lastIndex: Int?

    init(table: UITableView) {
        self.table = table
        super.init(frame: .zero)
        isAccessibilityElement = true
        accessibilityLabel = "Table index"
        accessibilityTraits = .adjustable
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) isn't supported") }

    private func _rebuild() {
        for l in labels { l.removeFromSuperview() }
        labels = titles.map { t in
            let l = UILabel()
            l.text = t
            l.font = .systemFont(ofSize: 11, weight: .semibold)
            l.textAlignment = .center
            l.textColor = textColor ?? tintColor
            addSubview(l)
            return l
        }
        setNeedsLayout()
    }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        if textColor == nil { for l in labels { l.textColor = tintColor } }
    }

    private func _updateBackground() { backgroundColor = isTracking ? trackingBackground : normalBackground }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !labels.isEmpty else { return }
        let lineHeight: CGFloat = 14
        let total = lineHeight * CGFloat(labels.count)
        var y = max(0, (bounds.height - total) / 2)
        for l in labels {
            l.frame = CGRect(x: 0, y: y, width: bounds.width, height: lineHeight)
            y += lineHeight
        }
    }

    private func _select(at point: CGPoint) {
        guard !labels.isEmpty else { return }
        let lineHeight: CGFloat = 14
        let top = max(0, (bounds.height - lineHeight * CGFloat(labels.count)) / 2)
        let i = min(max(Int((point.y - top) / lineHeight), 0), labels.count - 1)
        guard i != lastIndex else { return }
        lastIndex = i
        table?._indexSelected(titles[i], at: i)
    }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        lastIndex = nil
        _select(at: touch.location(in: self))
        backgroundColor = trackingBackground
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        _select(at: touch.location(in: self))
        return true
    }

    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        backgroundColor = normalBackground
    }

    override func cancelTracking(with event: UIEvent?) {
        backgroundColor = normalBackground
    }
}
