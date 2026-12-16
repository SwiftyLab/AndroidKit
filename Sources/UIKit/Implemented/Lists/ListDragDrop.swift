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

// Table and collection view drag and drop. A list with a `dragDelegate` gets a `UIDragInteraction` whose
// delegate turns the lift point into an index path and asks the list's delegate for items; one with a
// `dropDelegate` gets a `UIDropInteraction` that works out the destination index path, opens a gap between
// rows (`insertAtDestinationIndexPath`) or highlights a row (`insertIntoDestinationIndexPath`), and hands the
// drop to the delegate through a drop coordinator. A single row or item moved within the same list with
// `.move` is reordered through the data source's `moveRowAt` / `moveItemAt` (and a diffable data source's
// reordering handlers), as on iOS.

/// A list's drag and drop bookkeeping.
@MainActor final class _ListDragDropState {
    var dragInteraction: UIDragInteraction?
    var dropInteraction: UIDropInteraction?
    var hasActiveDrop = false
    var hasActiveDrag: Bool { dragInteraction?._session.map { _DragSession.active.contains($0) } ?? false }
    /// The row or item a drop goes into, highlighted.
    var highlight: UIView?
    var placeholders: [_ListPlaceholderContext] = []
    /// The cells being dragged, hidden meanwhile, with their own alphas.
    private var hiddenSources: [(cell: UIView, alpha: CGFloat)] = []

    func hideSource(_ cell: UIView) {
        guard !hiddenSources.contains(where: { $0.cell === cell }) else { return }
        hiddenSources.append((cell, cell.alpha))
        cell.alpha = 0
    }

    func showSources() {
        for (cell, alpha) in hiddenSources { cell.alpha = alpha }
        hiddenSources = []
    }

    /// A dragged cell that scrolled away is about to show another row.
    func showSource(_ cell: UIView) {
        guard let i = hiddenSources.firstIndex(where: { $0.cell === cell }) else { return }
        cell.alpha = hiddenSources.remove(at: i).alpha
    }
}

/// What a drop coordinator lists for each item.
@MainActor final class _ListDropItem: NSObject, UITableViewDropItem, UICollectionViewDropItem {
    let dragItem: UIDragItem
    let previewSize: CGSize
    let sourceIndexPath: IndexPath?

    init(dragItem: UIDragItem, previewSize: CGSize, sourceIndexPath: IndexPath?) {
        self.dragItem = dragItem
        self.previewSize = previewSize
        self.sourceIndexPath = sourceIndexPath
        super.init()
    }
}

/// An animator handed out before the drop animation exists: it keeps what it's given and passes it on.
final class _PendingDragAnimator: NSObject, UIDragAnimating {
    private var animations: [() -> Void] = []
    private var completions: [(UIViewAnimatingPosition) -> Void] = []
    private var real: (any UIDragAnimating)?

    func addAnimations(_ animations: @escaping () -> Void) {
        if let real { real.addAnimations(animations) } else { self.animations.append(animations) }
    }

    func addCompletion(_ completion: @escaping (UIViewAnimatingPosition) -> Void) {
        if let real { real.addCompletion(completion) } else { completions.append(completion) }
    }

    func attach(_ animator: any UIDragAnimating) {
        real = animator
        for a in animations { animator.addAnimations(a) }
        for c in completions { animator.addCompletion(c) }
        animations = []
        completions = []
    }
}

/// Where a coordinator was told to drop an item.
enum _ListDropAction {
    case indexPath(IndexPath)
    case into(IndexPath, CGRect)
    case target(UIDragPreviewTarget)
    case placeholder(_ListPlaceholderContext)
}

/// The cell for a drop that's still loading, standing in a gap the list opened for it.
@MainActor class _ListPlaceholderContext: NSObject, UITableViewDropPlaceholderContext, UICollectionViewDropPlaceholderContext {
    let dragItem: UIDragItem
    let insertionIndexPath: IndexPath
    let animator = _PendingDragAnimator()
    var cell: UIView?
    var isActive = true
    let height: CGFloat

    init(dragItem: UIDragItem, insertionIndexPath: IndexPath, height: CGFloat) {
        self.dragItem = dragItem
        self.insertionIndexPath = insertionIndexPath
        self.height = height
        super.init()
    }

    func addAnimations(_ animations: @escaping () -> Void) { animator.addAnimations(animations) }
    func addCompletion(_ completion: @escaping (UIViewAnimatingPosition) -> Void) { animator.addCompletion(completion) }

    func commitInsertion(dataSourceUpdates: (IndexPath) -> Void) -> Bool { false }
    func deletePlaceholder() -> Bool { false }
    func setNeedsCellUpdate() {}
}

// MARK: - Destination

/// Works out a drop's destination from the finger: the row or item under it, and where a gap would open.
struct _ListDropTarget {
    /// The row or item under the finger, if any.
    var under: IndexPath?
    /// Where the dropped item would be inserted: before the item under the finger, or after it when the
    /// finger is past its middle; the end of the nearest section otherwise.
    var insertion: IndexPath?
    /// Whether the finger is in the middle half of the row or item under it.
    var inMiddle = false
}

// MARK: - Table view

extension UITableView {
    /// Adds or removes the drag and drop interactions the delegates and `dragInteractionEnabled` call for.
    func _updateDragDrop() {
        let wantsDrag = dragDelegate != nil && dragInteractionEnabled
        if wantsDrag, _dragDrop.dragInteraction == nil {
            let source = _TableDragSource(table: self)
            let interaction = UIDragInteraction(delegate: source)
            interaction._retainedDelegate = source
            addInteraction(interaction)
            _dragDrop.dragInteraction = interaction
        } else if !wantsDrag, let interaction = _dragDrop.dragInteraction {
            removeInteraction(interaction)
            _dragDrop.dragInteraction = nil
        }
        let wantsDrop = dropDelegate != nil && dragInteractionEnabled
        if wantsDrop, _dragDrop.dropInteraction == nil {
            let target = _TableDropTarget(table: self)
            let interaction = UIDropInteraction(delegate: target)
            interaction._retainedDelegate = target
            addInteraction(interaction)
            _dragDrop.dropInteraction = interaction
        } else if !wantsDrop, let interaction = _dragDrop.dropInteraction {
            removeInteraction(interaction)
            _dragDrop.dropInteraction = nil
        }
    }

    func _dropTarget(at p: CGPoint) -> _ListDropTarget {
        _ensureModel()
        var t = _ListDropTarget()
        if let ip = indexPathForRow(at: p) {
            let r = rectForRow(at: ip)
            t.under = ip
            t.inMiddle = p.y > r.minY + r.height / 4 && p.y < r.maxY - r.height / 4
            t.insertion = p.y < r.midY ? ip : IndexPath(row: ip.row + 1, section: ip.section)
            return t
        }
        guard !_sections.isEmpty else { return t }
        // Off the rows: the end of the section the point is in (or the last one below it).
        var section = _sections.count - 1
        for (i, s) in _sections.enumerated() where p.y < s.bottom { section = i; break }
        if p.y < _sections[section].rowsTop, _sections[section].rowCount > 0 {
            t.insertion = IndexPath(row: 0, section: section)
        } else {
            t.insertion = IndexPath(row: _sections[section].rowCount, section: section)
        }
        return t
    }

    /// Opens (or closes, with nil) the gap a drop between rows makes.
    func _setDropGap(at ip: IndexPath?, height: CGFloat, animated: Bool) {
        var gaps: [IndexPath: CGFloat] = [:]
        for p in _dragDrop.placeholders where p.isActive { gaps[p.insertionIndexPath, default: 0] += p.height }
        if let ip { gaps[ip, default: 0] += height }
        guard gaps != _dropGaps else { return }
        _dropGaps = gaps
        _recomputeOffsets()
        setNeedsLayout()
        if animated && window != nil {
            UIView.animate(withDuration: 0.25, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) { self.layoutIfNeeded() }
        } else {
            layoutIfNeeded()
        }
    }

    /// Highlights the row a drop goes into (nil clears it).
    func _setDropHighlight(_ ip: IndexPath?) {
        guard let ip, let cell = cellForRow(at: ip) else {
            _dragDrop.highlight?.removeFromSuperview()
            _dragDrop.highlight = nil
            return
        }
        let h = _dragDrop.highlight ?? UIView()
        h.isUserInteractionEnabled = false
        h.backgroundColor = UIColor.tintColor.withAlphaComponent(0.2)
        h.layer.borderColor = UIColor.tintColor.cgColor
        h.layer.borderWidth = 2
        h.layer.cornerRadius = 8
        h.frame = cell.frame
        if h.superview !== self { addSubview(h) }
        bringSubviewToFront(h)
        _dragDrop.highlight = h
    }

    /// Puts placeholder cells in their gaps.
    func _layoutDropPlaceholders() {
        guard !_dragDrop.placeholders.isEmpty else { return }
        let safe = safeAreaInsets
        let x = safe.left + (style == .insetGrouped ? Self.insetGroupedMargin : 0)
        for p in _dragDrop.placeholders where p.isActive {
            guard let cell = p.cell else { continue }
            let ip = p.insertionIndexPath
            guard ip.section < _sections.count else { continue }
            let s = _sections[ip.section]
            let bottom = ip.row < s.rowCount ? s.rowTops[ip.row] : s.footerTop
            cell.frame = CGRect(x: x, y: bottom - p.height, width: _rowWidth, height: p.height)
        }
    }

    func _listSpringLoadedInteraction() -> UISpringLoadedInteraction {
        let behavior = _ListSpringLoadBehavior { [weak self] context in
            guard let self else { return nil }
            let p = context.location(in: self)
            guard let ip = self.indexPathForRow(at: p) else { return nil }
            if let d = self._delegate, _OptionalRequirement.probe({ d.tableView(self, shouldSpringLoadRowAt: ip, with: context) }) == false { return nil }
            return (ip, self.cellForRow(at: ip))
        }
        return _springLoadedInteraction(behavior: behavior) { [weak self] _, context in
            guard let self, let ip = self.indexPathForRow(at: context.location(in: self)) else { return }
            self._userSelect(ip)
        }
    }
}

/// A list's spring loading: only over a row or item the delegate allows, which becomes the target view.
final class _ListSpringLoadBehavior: NSObject, UISpringLoadedInteractionBehavior {
    let target: (any UISpringLoadedInteractionContext) -> (IndexPath, UIView?)?

    init(target: @escaping (any UISpringLoadedInteractionContext) -> (IndexPath, UIView?)?) {
        self.target = target
        super.init()
    }

    func shouldAllow(_ interaction: UISpringLoadedInteraction, with context: any UISpringLoadedInteractionContext) -> Bool {
        guard let (ip, view) = target(context) else { return false }
        let c = context
        c.targetView = view
        c.targetItem = ip
        return true
    }

    func interactionDidFinish(_ interaction: UISpringLoadedInteraction) {}
}

/// The table's drag interaction delegate.
final class _TableDragSource: NSObject, UIDragInteractionDelegate {
    weak var table: UITableView?

    init(table: UITableView) {
        self.table = table
        super.init()
    }

    private func mark(_ items: [UIDragItem], at ip: IndexPath, in table: UITableView) {
        for item in items {
            item._sourceIndexPath = ip
            item._sourceList = table
        }
    }

    func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: any UIDragSession) -> [UIDragItem] {
        guard let t = table, let d = t.dragDelegate, t._reorder == nil, !t._swipeController.isOpen,
              let ip = t.indexPathForRow(at: session.location(in: t)) else { return [] }
        let items = d.tableView(t, itemsForBeginning: session, at: ip)
        mark(items, at: ip, in: t)
        return items
    }

    private func preview(for item: UIDragItem) -> UITargetedDragPreview? {
        guard let t = table, let ip = item._sourceIndexPath, item._sourceList === t, let cell = t.cellForRow(at: ip) else { return nil }
        let parameters = t.dragDelegate?.tableView(t, dragPreviewParametersForRowAt: ip) ?? UIDragPreviewParameters()
        return UITargetedDragPreview(view: cell, parameters: parameters)
    }

    func dragInteraction(_ interaction: UIDragInteraction, previewForLifting item: UIDragItem, session: any UIDragSession) -> UITargetedDragPreview? {
        if let t = table, let ip = item._sourceIndexPath, let cell = t.cellForRow(at: ip) { cell.dragStateDidChange(.lifting) }
        return preview(for: item)
    }

    func dragInteraction(_ interaction: UIDragInteraction, sessionWillBegin session: any UIDragSession) {
        guard let t = table else { return }
        for item in session.items {
            guard let ip = item._sourceIndexPath, let cell = t.cellForRow(at: ip) else { continue }
            cell.dragStateDidChange(.dragging)
            // The drag carries it: its place in the list stays empty until the drop.
            t._dragDrop.hideSource(cell)
        }
        t.dragDelegate?.tableView(t, dragSessionWillBegin: session)
    }

    func dragInteraction(_ interaction: UIDragInteraction, itemsForAddingTo session: any UIDragSession, withTouchAt point: CGPoint) -> [UIDragItem] {
        guard let t = table, let d = t.dragDelegate, let ip = t.indexPathForRow(at: point) else { return [] }
        let items = _OptionalRequirement.probe { d.tableView(t, itemsForAddingTo: session, at: ip, point: point) } ?? []
        mark(items, at: ip, in: t)
        return items
    }

    func dragInteraction(_ interaction: UIDragInteraction, sessionAllowsMoveOperation session: any UIDragSession) -> Bool {
        guard let t = table, let d = t.dragDelegate else { return true }
        return _OptionalRequirement.probe { d.tableView(t, dragSessionAllowsMoveOperation: session) } ?? true
    }

    func dragInteraction(_ interaction: UIDragInteraction, sessionIsRestrictedToDraggingApplication session: any UIDragSession) -> Bool {
        guard let t = table, let d = t.dragDelegate else { return false }
        return _OptionalRequirement.probe { d.tableView(t, dragSessionIsRestrictedToDraggingApplication: session) } ?? false
    }

    func dragInteraction(_ interaction: UIDragInteraction, previewForCancelling item: UIDragItem, withDefault defaultPreview: UITargetedDragPreview) -> UITargetedDragPreview? {
        preview(for: item) ?? defaultPreview
    }

    func dragInteraction(_ interaction: UIDragInteraction, item: UIDragItem, willAnimateCancelWith animator: any UIDragAnimating) {
        guard let t = table, let ip = item._sourceIndexPath, let cell = t.cellForRow(at: ip) else { return }
        animator.addCompletion { _ in cell.dragStateDidChange(.none) }
    }

    func dragInteraction(_ interaction: UIDragInteraction, session: any UIDragSession, willEndWith operation: UIDropOperation) {
        table?._dragDrop.showSources()
    }

    func dragInteraction(_ interaction: UIDragInteraction, session: any UIDragSession, didEndWith operation: UIDropOperation) {
        guard let t = table else { return }
        t._dragDrop.showSources()
        for cell in t.visibleCells { cell.dragStateDidChange(.none) }
        t.dragDelegate?.tableView(t, dragSessionDidEnd: session)
    }
}

/// The table's drop interaction delegate.
final class _TableDropTarget: NSObject, UIDropInteractionDelegate {
    weak var table: UITableView?
    private var proposal: UITableViewDropProposal?
    private var destination: IndexPath?
    private var coordinator: _TableDropCoordinator?

    init(table: UITableView) {
        self.table = table
        super.init()
    }

    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: any UIDropSession) -> Bool {
        guard let t = table, let d = t.dropDelegate else { return false }
        return _OptionalRequirement.probe { d.tableView(t, canHandle: session) } ?? true
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnter session: any UIDropSession) {
        guard let t = table else { return }
        t._dragDrop.hasActiveDrop = true
        t.dropDelegate?.tableView(t, dropSessionDidEnter: session)
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: any UIDropSession) -> UIDropProposal {
        guard let t = table, let d = t.dropDelegate else { return UIDropProposal(operation: .cancel) }
        let target = t._dropTarget(at: session.location(in: t))
        let asked = target.under ?? target.insertion
        let proposal = _OptionalRequirement.probe { d.tableView(t, dropSessionDidUpdate: session, withDestinationIndexPath: asked) }
            ?? UITableViewDropProposal(operation: .cancel)
        self.proposal = proposal
        var intent = proposal.intent
        if intent == .automatic { intent = target.under != nil && target.inMiddle ? .insertIntoDestinationIndexPath : .insertAtDestinationIndexPath }
        let accepting = proposal.operation == .copy || proposal.operation == .move
        switch intent {
        case .insertAtDestinationIndexPath where accepting:
            destination = target.insertion
            t._setDropHighlight(nil)
            let height = session.items.first.flatMap { ($0._session?.overlay.view(for: $0)?.bounds.height) } ?? t.rowHeight
            t._setDropGap(at: target.insertion, height: min(max(44, height), 120), animated: true)
        case .insertIntoDestinationIndexPath where accepting:
            destination = target.under ?? target.insertion
            t._setDropGap(at: nil, height: 0, animated: true)
            t._setDropHighlight(target.under)
        default:
            destination = asked
            t._setDropGap(at: nil, height: 0, animated: true)
            t._setDropHighlight(nil)
        }
        return proposal
    }

    private func clear(animated: Bool) {
        guard let t = table else { return }
        t._setDropHighlight(nil)
        t._setDropGap(at: nil, height: 0, animated: animated)
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidExit session: any UIDropSession) {
        guard let t = table else { return }
        clear(animated: true)
        t.dropDelegate?.tableView(t, dropSessionDidExit: session)
    }

    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: any UIDropSession) {
        guard let t = table, let d = t.dropDelegate, let proposal else { return }
        clear(animated: false)
        let items = session.items.map { item in
            _ListDropItem(dragItem: item, previewSize: item._session?.overlay.view(for: item)?.bounds.size ?? .zero,
                          sourceIndexPath: item._sourceList === t ? item._sourceIndexPath : nil)
        }
        let coordinator = _TableDropCoordinator(table: t, session: session, proposal: proposal, destination: destination, items: items)
        self.coordinator = coordinator
        // A row moved within the table: the data source moves it, as on iOS.
        if proposal.operation == .move, proposal.intent != .insertIntoDestinationIndexPath, items.count == 1,
           let source = items[0].sourceIndexPath, let destination, let ds = t.dataSource,
           _OptionalRequirement.probe({ ds.tableView(t, canMoveRowAt: source) }) ?? true,
           _OptionalRequirement.probe({ ds.tableView(t, moveRowAt: source, to: source) }) != nil {
            var to = destination
            if to.section == source.section && to.row > source.row { to.row -= 1 }
            to.row = min(to.row, max(0, t.numberOfRows(inSection: to.section) - (to.section == source.section ? 1 : 0)))
            if to != source {
                ds.tableView(t, moveRowAt: source, to: to)
                t.moveRow(at: source, to: to)
            }
            _ = coordinator.drop(items[0].dragItem, toRowAt: to)
            return
        }
        d.tableView(t, performDropWith: coordinator)
    }

    func dropInteraction(_ interaction: UIDropInteraction, previewForDropping item: UIDragItem, withDefault defaultPreview: UITargetedDragPreview) -> UITargetedDragPreview? {
        guard let t = table, let action = coordinator?.actions[ObjectIdentifier(item)] else { return nil }
        t.layoutIfNeeded()
        switch action {
        case .indexPath(let ip):
            guard let cell = t.cellForRow(at: ip) else { return nil }
            let parameters = t.dropDelegate?.tableView(t, dropPreviewParametersForRowAt: ip) ?? UIDragPreviewParameters()
            return UITargetedDragPreview(view: cell, parameters: parameters)
        case .into(let ip, let rect):
            guard let cell = t.cellForRow(at: ip) else { return nil }
            let size = defaultPreview.size
            let scale = size.width > 0 && size.height > 0 ? min(rect.width / size.width, rect.height / size.height) : 1
            return defaultPreview.retargetedPreview(with: UIDragPreviewTarget(container: cell, center: CGPoint(x: rect.midX, y: rect.midY),
                                                                              transform: CGAffineTransform(scaleX: scale, y: scale)))
        case .target(let target):
            return defaultPreview.retargetedPreview(with: target)
        case .placeholder(let context):
            guard let cell = context.cell as? UITableViewCell else { return nil }
            let parameters = ((context as? _TablePlaceholderContext)?.placeholder as? UITableViewDropPlaceholder)?.previewParametersProvider?(cell) ?? UIDragPreviewParameters()
            return UITargetedDragPreview(view: cell, parameters: parameters)
        }
    }

    func dropInteraction(_ interaction: UIDropInteraction, item: UIDragItem, willAnimateDropWith animator: any UIDragAnimating) {
        coordinator?.animators[ObjectIdentifier(item)]?.attach(animator)
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnd session: any UIDropSession) {
        guard let t = table else { return }
        clear(animated: true)
        t._dragDrop.hasActiveDrop = false
        proposal = nil
        destination = nil
        coordinator = nil
        t.dropDelegate?.tableView(t, dropSessionDidEnd: session)
    }
}

/// What a table's drop delegate performs the drop through.
final class _TableDropCoordinator: NSObject, UITableViewDropCoordinator {
    weak var table: UITableView?
    let session: any UIDropSession
    let proposal: UITableViewDropProposal
    let destinationIndexPath: IndexPath?
    let items: [any UITableViewDropItem]
    var actions: [ObjectIdentifier: _ListDropAction] = [:]
    var animators: [ObjectIdentifier: _PendingDragAnimator] = [:]

    init(table: UITableView, session: any UIDropSession, proposal: UITableViewDropProposal, destination: IndexPath?, items: [_ListDropItem]) {
        self.table = table
        self.session = session
        self.proposal = proposal
        destinationIndexPath = destination
        self.items = items
        super.init()
    }

    private func record(_ item: UIDragItem, _ action: _ListDropAction) -> _PendingDragAnimator {
        actions[ObjectIdentifier(item)] = action
        let animator = animators[ObjectIdentifier(item)] ?? _PendingDragAnimator()
        animators[ObjectIdentifier(item)] = animator
        return animator
    }

    func drop(_ dragItem: UIDragItem, toRowAt indexPath: IndexPath) -> any UIDragAnimating { record(dragItem, .indexPath(indexPath)) }
    func drop(_ dragItem: UIDragItem, intoRowAt indexPath: IndexPath, rect: CGRect) -> any UIDragAnimating { record(dragItem, .into(indexPath, rect)) }
    func drop(_ dragItem: UIDragItem, to target: UIDragPreviewTarget) -> any UIDragAnimating { record(dragItem, .target(target)) }

    func drop(_ dragItem: UIDragItem, to placeholder: UITableViewDropPlaceholder) -> any UITableViewDropPlaceholderContext {
        let context = _TablePlaceholderContext(dragItem: dragItem, placeholder: placeholder, table: table)
        animators[ObjectIdentifier(dragItem)] = context.animator
        actions[ObjectIdentifier(dragItem)] = .placeholder(context)
        context.insert()
        return context
    }
}

/// A table placeholder row: a gap with the placeholder's cell in it until committed or deleted.
final class _TablePlaceholderContext: _ListPlaceholderContext {
    let placeholder: UITableViewPlaceholder
    weak var table: UITableView?

    init(dragItem: UIDragItem, placeholder: UITableViewPlaceholder, table: UITableView?) {
        self.placeholder = placeholder
        self.table = table
        super.init(dragItem: dragItem, insertionIndexPath: placeholder._insertionIndexPath,
                   height: placeholder._rowHeight == UITableView.automaticDimension ? 44 : placeholder._rowHeight)
    }

    func insert() {
        guard let t = table else { return }
        let cell = t.dequeueReusableCell(withIdentifier: placeholder._reuseIdentifier) ?? UITableViewCell(style: .default, reuseIdentifier: nil)
        cell._tableView = t
        placeholder.cellUpdateHandler?(cell)
        self.cell = cell
        t._insertCell(cell)
        t._dragDrop.placeholders.append(self)
        t._setDropGap(at: nil, height: 0, animated: false)
        t._layoutDropPlaceholders()
    }

    private func remove() {
        isActive = false
        cell?.removeFromSuperview()
        guard let t = table else { return }
        t._dragDrop.placeholders.removeAll { $0 === self }
        t._setDropGap(at: nil, height: 0, animated: false)
    }

    override func commitInsertion(dataSourceUpdates: (IndexPath) -> Void) -> Bool {
        guard isActive, let t = table else { return false }
        remove()
        dataSourceUpdates(insertionIndexPath)
        t.insertRows(at: [insertionIndexPath], with: .automatic)
        return true
    }

    override func deletePlaceholder() -> Bool {
        guard isActive else { return false }
        remove()
        return true
    }

    override func setNeedsCellUpdate() {
        if let cell = cell as? UITableViewCell { placeholder.cellUpdateHandler?(cell) }
    }
}

// MARK: - Collection view

extension UICollectionView {
    func _updateDragDrop() {
        let wantsDrag = dragDelegate != nil && dragInteractionEnabled
        if wantsDrag, _dragDrop.dragInteraction == nil {
            let source = _CollectionDragSource(collectionView: self)
            let interaction = UIDragInteraction(delegate: source)
            interaction._retainedDelegate = source
            addInteraction(interaction)
            _dragDrop.dragInteraction = interaction
        } else if !wantsDrag, let interaction = _dragDrop.dragInteraction {
            removeInteraction(interaction)
            _dragDrop.dragInteraction = nil
        }
        let wantsDrop = dropDelegate != nil && dragInteractionEnabled
        if wantsDrop, _dragDrop.dropInteraction == nil {
            let target = _CollectionDropTarget(collectionView: self)
            let interaction = UIDropInteraction(delegate: target)
            interaction._retainedDelegate = target
            addInteraction(interaction)
            _dragDrop.dropInteraction = interaction
        } else if !wantsDrop, let interaction = _dragDrop.dropInteraction {
            removeInteraction(interaction)
            _dragDrop.dropInteraction = nil
        }
    }

    /// The frame an item would have at `item` in `section` (past the last one, where the next would go).
    func _itemSlotFrame(section: Int, item: Int) -> CGRect? {
        let count = numberOfItems(inSection: section)
        if item < count { return layoutAttributesForItem(at: IndexPath(item: item, section: section))?.frame }
        guard count > 0, let last = layoutAttributesForItem(at: IndexPath(item: count - 1, section: section))?.frame else { return nil }
        let extra = CGFloat(item - count + 1)
        if count > 1, let prev = layoutAttributesForItem(at: IndexPath(item: count - 2, section: section))?.frame {
            let dx = last.minX - prev.minX, dy = last.minY - prev.minY
            let next = last.offsetBy(dx: dx * extra, dy: dy * extra)
            if dx >= 0, dy >= 0, next.maxX <= max(contentSize.width, bounds.width) + 0.5, next != last { return next }
        }
        // Wrap to a new line at the section's first item's position across.
        let first = layoutAttributesForItem(at: IndexPath(item: 0, section: section))?.frame ?? last
        if last.width >= bounds.width / 2 {
            return last.offsetBy(dx: 0, dy: (last.height + 10) * extra)
        }
        return CGRect(x: first.minX, y: last.maxY + 10 + (last.height + 10) * (extra - 1), width: last.width, height: last.height)
    }

    /// A cell's frame pushed along past the drop gaps before it.
    func _dropGapFrame(for ip: IndexPath) -> CGRect? {
        let shift = _dropGaps.filter { $0.section == ip.section && $0.item <= ip.item }.count
        guard shift > 0 else { return nil }
        return _itemSlotFrame(section: ip.section, item: ip.item + shift)
    }

    func _dropTarget(at p: CGPoint) -> _ListDropTarget {
        var t = _ListDropTarget()
        _prepareIfNeeded()
        let cells = (collectionViewLayout.layoutAttributesForElements(in: bounds.insetBy(dx: -50, dy: -50)) ?? [])
            .filter { $0.representedElementCategory == .cell && _isValid($0.indexPath) && !$0.isHidden }
        func before(_ a: UICollectionViewLayoutAttributes) -> Bool {
            // Rows (items at least half the width) split top and bottom; tiles left and right.
            a.frame.width >= bounds.width / 2 ? p.y < a.frame.midY : p.x < a.frame.midX
        }
        if let hit = cells.filter({ $0.frame.contains(p) }).max(by: { $0.zIndex < $1.zIndex }) {
            let f = hit.frame
            t.under = hit.indexPath
            t.inMiddle = f.insetBy(dx: f.width / 4, dy: f.height / 4).contains(p)
            t.insertion = before(hit) ? hit.indexPath : IndexPath(item: hit.indexPath.item + 1, section: hit.indexPath.section)
            return t
        }
        if let nearest = cells.min(by: { hypot($0.center.x - p.x, $0.center.y - p.y) < hypot($1.center.x - p.x, $1.center.y - p.y) }) {
            t.insertion = before(nearest) ? nearest.indexPath : IndexPath(item: nearest.indexPath.item + 1, section: nearest.indexPath.section)
            return t
        }
        if numberOfSections > 0 { t.insertion = IndexPath(item: numberOfItems(inSection: 0), section: 0) }
        return t
    }

    func _setDropGap(at ip: IndexPath?, animated: Bool) {
        var gaps = _dragDrop.placeholders.filter(\.isActive).map(\.insertionIndexPath)
        if let ip { gaps.append(ip) }
        guard gaps != _dropGaps else { return }
        _dropGaps = gaps
        setNeedsLayout()
        if animated && window != nil {
            UIView.animate(withDuration: 0.25, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) { self.layoutIfNeeded() }
        } else {
            layoutIfNeeded()
        }
    }

    func _setDropHighlight(_ ip: IndexPath?) {
        guard let ip, let cell = cellForItem(at: ip) else {
            _dragDrop.highlight?.removeFromSuperview()
            _dragDrop.highlight = nil
            return
        }
        let h = _dragDrop.highlight ?? UIView()
        h.isUserInteractionEnabled = false
        h.backgroundColor = UIColor.tintColor.withAlphaComponent(0.2)
        h.layer.borderColor = UIColor.tintColor.cgColor
        h.layer.borderWidth = 2
        h.layer.cornerRadius = max(8, cell.layer.cornerRadius)
        h.frame = cell.bounds
        h.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        if h.superview !== cell { cell.addSubview(h) }
        _dragDrop.highlight = h
    }

    func _layoutDropPlaceholders() {
        for p in _dragDrop.placeholders where p.isActive {
            guard let cell = p.cell, let frame = _itemSlotFrame(section: p.insertionIndexPath.section, item: p.insertionIndexPath.item) else { continue }
            cell.frame = frame
        }
    }

    func _listSpringLoadedInteraction() -> UISpringLoadedInteraction {
        let behavior = _ListSpringLoadBehavior { [weak self] context in
            guard let self else { return nil }
            guard let ip = self.indexPathForItem(at: context.location(in: self)) else { return nil }
            if let d = self._delegate, _OptionalRequirement.probe({ d.collectionView(self, shouldSpringLoadItemAt: ip, with: context) }) == false { return nil }
            return (ip, self.cellForItem(at: ip))
        }
        return _springLoadedInteraction(behavior: behavior) { [weak self] _, context in
            guard let self, let ip = self.indexPathForItem(at: context.location(in: self)) else { return }
            self._userSelect(ip)
        }
    }
}

/// The collection view's drag interaction delegate.
final class _CollectionDragSource: NSObject, UIDragInteractionDelegate {
    weak var collectionView: UICollectionView?

    init(collectionView: UICollectionView) {
        self.collectionView = collectionView
        super.init()
    }

    private func mark(_ items: [UIDragItem], at ip: IndexPath, in cv: UICollectionView) {
        for item in items {
            item._sourceIndexPath = ip
            item._sourceList = cv
        }
    }

    func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: any UIDragSession) -> [UIDragItem] {
        guard let cv = collectionView, let d = cv.dragDelegate, cv._movement == nil, !cv._swipeController.isOpen,
              let ip = cv.indexPathForItem(at: session.location(in: cv)) else { return [] }
        let items = d.collectionView(cv, itemsForBeginning: session, at: ip)
        mark(items, at: ip, in: cv)
        return items
    }

    private func preview(for item: UIDragItem) -> UITargetedDragPreview? {
        guard let cv = collectionView, let ip = item._sourceIndexPath, item._sourceList === cv, let cell = cv.cellForItem(at: ip) else { return nil }
        let parameters = cv.dragDelegate?.collectionView(cv, dragPreviewParametersForItemAt: ip) ?? _defaultParameters(for: cell)
        return UITargetedDragPreview(view: cell, parameters: parameters)
    }

    func dragInteraction(_ interaction: UIDragInteraction, previewForLifting item: UIDragItem, session: any UIDragSession) -> UITargetedDragPreview? {
        if let cv = collectionView, let ip = item._sourceIndexPath, let cell = cv.cellForItem(at: ip) { cell.dragStateDidChange(.lifting) }
        return preview(for: item)
    }

    func dragInteraction(_ interaction: UIDragInteraction, sessionWillBegin session: any UIDragSession) {
        guard let cv = collectionView else { return }
        for item in session.items {
            guard let ip = item._sourceIndexPath, let cell = cv.cellForItem(at: ip) else { continue }
            cell.dragStateDidChange(.dragging)
            // The drag carries it: its place in the list stays empty until the drop.
            cv._dragDrop.hideSource(cell)
        }
        cv.dragDelegate?.collectionView(cv, dragSessionWillBegin: session)
    }

    func dragInteraction(_ interaction: UIDragInteraction, itemsForAddingTo session: any UIDragSession, withTouchAt point: CGPoint) -> [UIDragItem] {
        guard let cv = collectionView, let d = cv.dragDelegate, let ip = cv.indexPathForItem(at: point) else { return [] }
        let items = _OptionalRequirement.probe { d.collectionView(cv, itemsForAddingTo: session, at: ip, point: point) } ?? []
        mark(items, at: ip, in: cv)
        return items
    }

    func dragInteraction(_ interaction: UIDragInteraction, sessionAllowsMoveOperation session: any UIDragSession) -> Bool {
        guard let cv = collectionView, let d = cv.dragDelegate else { return true }
        return _OptionalRequirement.probe { d.collectionView(cv, dragSessionAllowsMoveOperation: session) } ?? true
    }

    func dragInteraction(_ interaction: UIDragInteraction, sessionIsRestrictedToDraggingApplication session: any UIDragSession) -> Bool {
        guard let cv = collectionView, let d = cv.dragDelegate else { return false }
        return _OptionalRequirement.probe { d.collectionView(cv, dragSessionIsRestrictedToDraggingApplication: session) } ?? false
    }

    func dragInteraction(_ interaction: UIDragInteraction, previewForCancelling item: UIDragItem, withDefault defaultPreview: UITargetedDragPreview) -> UITargetedDragPreview? {
        preview(for: item) ?? defaultPreview
    }

    func dragInteraction(_ interaction: UIDragInteraction, session: any UIDragSession, willEndWith operation: UIDropOperation) {
        collectionView?._dragDrop.showSources()
    }

    func dragInteraction(_ interaction: UIDragInteraction, session: any UIDragSession, didEndWith operation: UIDropOperation) {
        guard let cv = collectionView else { return }
        cv._dragDrop.showSources()
        for cell in cv.visibleCells { cell.dragStateDidChange(.none) }
        cv.dragDelegate?.collectionView(cv, dragSessionDidEnd: session)
    }
}

/// A cell's default drag preview shape: its bounds, rounded as the cell is.
@MainActor func _defaultParameters(for cell: UIView) -> UIDragPreviewParameters {
    let p = UIDragPreviewParameters()
    let radius = max(cell.layer.cornerRadius, (cell as? UICollectionViewCell)?.contentView.layer.cornerRadius ?? 0)
    if radius > 0 { p.visiblePath = UIBezierPath(roundedRect: cell.bounds, cornerRadius: radius) }
    return p
}

/// The collection view's drop interaction delegate.
final class _CollectionDropTarget: NSObject, UIDropInteractionDelegate {
    weak var collectionView: UICollectionView?
    private var proposal: UICollectionViewDropProposal?
    private var destination: IndexPath?
    private var coordinator: _CollectionDropCoordinator?

    init(collectionView: UICollectionView) {
        self.collectionView = collectionView
        super.init()
    }

    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: any UIDropSession) -> Bool {
        guard let cv = collectionView, let d = cv.dropDelegate else { return false }
        return _OptionalRequirement.probe { d.collectionView(cv, canHandle: session) } ?? true
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnter session: any UIDropSession) {
        guard let cv = collectionView else { return }
        cv._dragDrop.hasActiveDrop = true
        cv.dropDelegate?.collectionView(cv, dropSessionDidEnter: session)
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: any UIDropSession) -> UIDropProposal {
        guard let cv = collectionView, let d = cv.dropDelegate else { return UIDropProposal(operation: .cancel) }
        let target = cv._dropTarget(at: session.location(in: cv))
        let asked = target.under ?? target.insertion
        let proposal = _OptionalRequirement.probe { d.collectionView(cv, dropSessionDidUpdate: session, withDestinationIndexPath: asked) }
            ?? UICollectionViewDropProposal(operation: .cancel)
        self.proposal = proposal
        let accepting = proposal.operation == .copy || proposal.operation == .move
        switch proposal.intent {
        case .insertAtDestinationIndexPath where accepting:
            destination = target.insertion
            cv._setDropHighlight(nil)
            cv._setDropGap(at: target.insertion, animated: true)
        case .insertIntoDestinationIndexPath where accepting:
            destination = target.under ?? target.insertion
            cv._setDropGap(at: nil, animated: true)
            cv._setDropHighlight(target.under)
        default:
            destination = asked
            cv._setDropGap(at: nil, animated: true)
            cv._setDropHighlight(nil)
        }
        return proposal
    }

    private func clear(animated: Bool) {
        guard let cv = collectionView else { return }
        cv._setDropHighlight(nil)
        cv._setDropGap(at: nil, animated: animated)
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidExit session: any UIDropSession) {
        guard let cv = collectionView else { return }
        clear(animated: true)
        cv.dropDelegate?.collectionView(cv, dropSessionDidExit: session)
    }

    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: any UIDropSession) {
        guard let cv = collectionView, let d = cv.dropDelegate, let proposal else { return }
        clear(animated: false)
        let items = session.items.map { item in
            _ListDropItem(dragItem: item, previewSize: item._session?.overlay.view(for: item)?.bounds.size ?? .zero,
                          sourceIndexPath: item._sourceList === cv ? item._sourceIndexPath : nil)
        }
        let coordinator = _CollectionDropCoordinator(collectionView: cv, session: session, proposal: proposal, destination: destination, items: items)
        self.coordinator = coordinator
        // An item moved within the collection view: the data source (and a diffable one's reordering
        // handlers) moves it, as on iOS.
        if proposal.operation == .move, proposal.intent == .insertAtDestinationIndexPath, items.count == 1,
           let source = items[0].sourceIndexPath, let destination, let ds = cv.dataSource,
           _OptionalRequirement.probe({ ds.collectionView(cv, canMoveItemAt: source) }) == true {
            var to = destination
            if to.section == source.section && to.item > source.item { to.item -= 1 }
            to.item = min(to.item, max(0, cv.numberOfItems(inSection: to.section) - (to.section == source.section ? 1 : 0)))
            if to != source {
                ds.collectionView(cv, moveItemAt: source, to: to)
                cv.moveItem(at: source, to: to)
            }
            _ = coordinator.drop(items[0].dragItem, toItemAt: to)
            return
        }
        d.collectionView(cv, performDropWith: coordinator)
    }

    func dropInteraction(_ interaction: UIDropInteraction, previewForDropping item: UIDragItem, withDefault defaultPreview: UITargetedDragPreview) -> UITargetedDragPreview? {
        guard let cv = collectionView, let action = coordinator?.actions[ObjectIdentifier(item)] else { return nil }
        cv.layoutIfNeeded()
        switch action {
        case .indexPath(let ip):
            guard let cell = cv.cellForItem(at: ip) else { return nil }
            let parameters = cv.dropDelegate?.collectionView(cv, dropPreviewParametersForItemAt: ip) ?? _defaultParameters(for: cell)
            return UITargetedDragPreview(view: cell, parameters: parameters)
        case .into(let ip, let rect):
            guard let cell = cv.cellForItem(at: ip) else { return nil }
            let size = defaultPreview.size
            let scale = size.width > 0 && size.height > 0 ? min(rect.width / size.width, rect.height / size.height) : 1
            return defaultPreview.retargetedPreview(with: UIDragPreviewTarget(container: cell, center: CGPoint(x: rect.midX, y: rect.midY),
                                                                              transform: CGAffineTransform(scaleX: scale, y: scale)))
        case .target(let target):
            return defaultPreview.retargetedPreview(with: target)
        case .placeholder(let context):
            guard let cell = context.cell as? UICollectionViewCell else { return nil }
            let parameters = ((context as? _CollectionPlaceholderContext)?.placeholder as? UICollectionViewDropPlaceholder)?.previewParametersProvider?(cell) ?? _defaultParameters(for: cell)
            return UITargetedDragPreview(view: cell, parameters: parameters)
        }
    }

    func dropInteraction(_ interaction: UIDropInteraction, item: UIDragItem, willAnimateDropWith animator: any UIDragAnimating) {
        coordinator?.animators[ObjectIdentifier(item)]?.attach(animator)
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnd session: any UIDropSession) {
        guard let cv = collectionView else { return }
        clear(animated: true)
        cv._dragDrop.hasActiveDrop = false
        proposal = nil
        destination = nil
        coordinator = nil
        cv.dropDelegate?.collectionView(cv, dropSessionDidEnd: session)
    }
}

final class _CollectionDropCoordinator: NSObject, UICollectionViewDropCoordinator {
    weak var collectionView: UICollectionView?
    let session: any UIDropSession
    let proposal: UICollectionViewDropProposal
    let destinationIndexPath: IndexPath?
    let items: [any UICollectionViewDropItem]
    var actions: [ObjectIdentifier: _ListDropAction] = [:]
    var animators: [ObjectIdentifier: _PendingDragAnimator] = [:]

    init(collectionView: UICollectionView, session: any UIDropSession, proposal: UICollectionViewDropProposal, destination: IndexPath?, items: [_ListDropItem]) {
        self.collectionView = collectionView
        self.session = session
        self.proposal = proposal
        destinationIndexPath = destination
        self.items = items
        super.init()
    }

    private func record(_ item: UIDragItem, _ action: _ListDropAction) -> _PendingDragAnimator {
        actions[ObjectIdentifier(item)] = action
        let animator = animators[ObjectIdentifier(item)] ?? _PendingDragAnimator()
        animators[ObjectIdentifier(item)] = animator
        return animator
    }

    func drop(_ dragItem: UIDragItem, toItemAt indexPath: IndexPath) -> any UIDragAnimating { record(dragItem, .indexPath(indexPath)) }
    func drop(_ dragItem: UIDragItem, intoItemAt indexPath: IndexPath, rect: CGRect) -> any UIDragAnimating { record(dragItem, .into(indexPath, rect)) }
    func drop(_ dragItem: UIDragItem, to target: UIDragPreviewTarget) -> any UIDragAnimating { record(dragItem, .target(target)) }

    func drop(_ dragItem: UIDragItem, to placeholder: UICollectionViewDropPlaceholder) -> any UICollectionViewDropPlaceholderContext {
        let context = _CollectionPlaceholderContext(dragItem: dragItem, placeholder: placeholder, collectionView: collectionView)
        animators[ObjectIdentifier(dragItem)] = context.animator
        actions[ObjectIdentifier(dragItem)] = .placeholder(context)
        context.insert()
        return context
    }
}

final class _CollectionPlaceholderContext: _ListPlaceholderContext {
    let placeholder: UICollectionViewPlaceholder
    weak var collectionView: UICollectionView?

    init(dragItem: UIDragItem, placeholder: UICollectionViewPlaceholder, collectionView: UICollectionView?) {
        self.placeholder = placeholder
        self.collectionView = collectionView
        super.init(dragItem: dragItem, insertionIndexPath: placeholder._insertionIndexPath, height: 0)
    }

    func insert() {
        guard let cv = collectionView else { return }
        let cell = cv.dequeueReusableCell(withReuseIdentifier: placeholder._reuseIdentifier, for: insertionIndexPath)
        placeholder.cellUpdateHandler?(cell)
        self.cell = cell
        cv.addSubview(cell)
        cv._dragDrop.placeholders.append(self)
        cv._setDropGap(at: nil, animated: false)
        cv._layoutDropPlaceholders()
    }

    private func remove() {
        isActive = false
        if let cell = cell as? UICollectionViewCell, let cv = collectionView { cv._enqueue(cell) } else { cell?.removeFromSuperview() }
        guard let cv = collectionView else { return }
        cv._dragDrop.placeholders.removeAll { $0 === self }
        cv._setDropGap(at: nil, animated: false)
    }

    override func commitInsertion(dataSourceUpdates: (IndexPath) -> Void) -> Bool {
        guard isActive, let cv = collectionView else { return false }
        remove()
        let ip = insertionIndexPath
        withoutActuallyEscaping(dataSourceUpdates) { updates in
            cv.performBatchUpdates {
                updates(ip)
                cv.insertItems(at: [ip])
            }
        }
        return true
    }

    override func deletePlaceholder() -> Bool {
        guard isActive else { return false }
        remove()
        return true
    }

    override func setNeedsCellUpdate() {
        if let cell = cell as? UICollectionViewCell { placeholder.cellUpdateHandler?(cell) }
    }
}
