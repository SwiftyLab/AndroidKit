import Foundation
import Testing
import UIKitPlatform
@testable import QuartzCore
@testable import UIKit

// MARK: - Helpers

@MainActor private final class Source: NSObject, UIDragInteractionDelegate {
    var events: [String] = []
    var text = "Hello"
    var allowsMove = true
    var ended: UIDropOperation?
    func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: any UIDragSession) -> [UIDragItem] {
        events.append("items")
        let item = UIDragItem(itemProvider: NSItemProvider(object: text as NSString))
        item.localObject = text
        return [item]
    }
    func dragInteraction(_ interaction: UIDragInteraction, sessionWillBegin session: any UIDragSession) { events.append("willBegin") }
    func dragInteraction(_ interaction: UIDragInteraction, sessionAllowsMoveOperation session: any UIDragSession) -> Bool { allowsMove }
    func dragInteraction(_ interaction: UIDragInteraction, session: any UIDragSession, willEndWith operation: UIDropOperation) { events.append("willEnd") }
    func dragInteraction(_ interaction: UIDragInteraction, session: any UIDragSession, didEndWith operation: UIDropOperation) {
        events.append("didEnd")
        ended = operation
    }
}

@MainActor private final class Target: NSObject, UIDropInteractionDelegate {
    var events: [String] = []
    var operation: UIDropOperation = .copy
    var accepts = true
    var received: [String] = []
    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: any UIDropSession) -> Bool {
        events.append("canHandle")
        return accepts && session.canLoadObjects(ofClass: NSString.self)
    }
    func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnter session: any UIDropSession) { events.append("enter") }
    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: any UIDropSession) -> UIDropProposal {
        if events.last != "update" { events.append("update") }
        return UIDropProposal(operation: operation)
    }
    func dropInteraction(_ interaction: UIDropInteraction, sessionDidExit session: any UIDropSession) { events.append("exit") }
    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: any UIDropSession) {
        events.append("perform")
        _ = session.loadObjects(ofClass: String.self) { self.received += $0 }
    }
    func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnd session: any UIDropSession) { events.append("end") }
}

@MainActor private final class Rows: NSObject, UITableViewDataSource, UITableViewDelegate, UITableViewDragDelegate, UITableViewDropDelegate {
    var rows: [String]
    var moves: [(IndexPath, IndexPath)] = []
    var dropped: [String] = []
    var placeholder = false
    var context: (any UITableViewDropPlaceholderContext)?
    init(_ rows: [String]) { self.rows = rows }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.text = rows[indexPath.row]
        return cell
    }
    func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool { true }
    func tableView(_ tableView: UITableView, moveRowAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
        moves.append((sourceIndexPath, destinationIndexPath))
        rows.insert(rows.remove(at: sourceIndexPath.row), at: destinationIndexPath.row)
    }
    func tableView(_ tableView: UITableView, itemsForBeginning session: any UIDragSession, at indexPath: IndexPath) -> [UIDragItem] {
        let item = UIDragItem(itemProvider: NSItemProvider(object: rows[indexPath.row] as NSString))
        item.localObject = rows[indexPath.row]
        return [item]
    }
    func tableView(_ tableView: UITableView, dropSessionDidUpdate session: any UIDropSession, withDestinationIndexPath destinationIndexPath: IndexPath?) -> UITableViewDropProposal {
        session.localDragSession != nil && !placeholder
            ? UITableViewDropProposal(operation: .move, intent: .insertAtDestinationIndexPath)
            : UITableViewDropProposal(operation: .copy, intent: .insertAtDestinationIndexPath)
    }
    func tableView(_ tableView: UITableView, performDropWith coordinator: any UITableViewDropCoordinator) {
        let destination = coordinator.destinationIndexPath ?? IndexPath(row: rows.count, section: 0)
        for item in coordinator.items {
            if placeholder {
                context = coordinator.drop(item.dragItem, to: UITableViewDropPlaceholder(insertionIndexPath: destination, reuseIdentifier: "P", rowHeight: 44))
            } else if let s = item.dragItem.localObject as? String {
                dropped.append(s)
                rows.insert(s, at: destination.row)
                tableView.insertRows(at: [destination], with: .automatic)
                coordinator.drop(item.dragItem, toRowAt: destination)
            }
        }
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct DragDropTests {
    let platform = HeadlessPlatform()
    let app = UIApplication()

    private func install() {
        Platforms.current = platform
        _Fonts._collection = nil
        for s in _DragSession.active { s.markEnded() }
    }

    private func window() -> (UIWindow, ScrollTouchDriver) {
        let w = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        w.isHidden = false
        return (w, ScrollTouchDriver(window: w))
    }

    /// Runs the animation clock (and the main queue) on, so drag animations finish.
    private func settle(_ seconds: Double = 1) async throws {
        let start = CACurrentMediaTime()
        var t = start
        while t < start + seconds {
            t += 1.0 / 60
            CADisplayLink._tick(timestamp: t, duration: 1.0 / 60)
            CALayer._advanceAnimations(to: t)
        }
        CATransaction._runCompletions()
        try await Task.sleep(for: .milliseconds(30))
    }

    /// Presses at `from` until the items lift, drags to `to` and lets go.
    private func dragAndDrop(_ d: ScrollTouchDriver, from: CGPoint, to: CGPoint, hold: Int = 650, linger: Int = 0) async throws {
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, from)
        try await Task.sleep(for: .milliseconds(hold))
        for i in 1...10 {
            d.time += 0.02
            let f = CGFloat(i) / 10
            d.send(id, .moved, CGPoint(x: from.x + (to.x - from.x) * f, y: from.y + (to.y - from.y) * f))
        }
        if linger > 0 { try await Task.sleep(for: .milliseconds(linger)) }
        d.send(id, .moved, to)
        d.send(id, .ended, to)
        try await settle()
    }

    // MARK: Views

    @Test func dragsBetweenViewsAndDropsACopy() async throws {
        install()
        let (w, d) = window()
        let a = UIView(frame: CGRect(x: 20, y: 100, width: 100, height: 100)), b = UIView(frame: CGRect(x: 200, y: 400, width: 150, height: 150))
        w.addSubview(a); w.addSubview(b)
        let source = Source(), target = Target()
        let drag = UIDragInteraction(delegate: source)
        a.addInteraction(drag)
        b.addInteraction(UIDropInteraction(delegate: target))
        #expect(drag.isEnabled == UIDragInteraction.isEnabledByDefault)
        try await dragAndDrop(d, from: CGPoint(x: 70, y: 150), to: CGPoint(x: 275, y: 475))
        // The item provider loads the text on another thread, which takes longer on a busy machine.
        for _ in 0..<500 where target.received.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(source.events == ["items", "willBegin", "willEnd", "didEnd"])
        #expect(target.events.prefix(4) == ["canHandle", "enter", "update", "perform"])
        #expect(target.events.last == "end")
        #expect(target.received == ["Hello"])
        #expect(source.ended == .copy)
        #expect(_DragSession.active.isEmpty)
    }

    @Test func aTargetThatCantHandleTheItemsIsSkippedAndTheDragCancels() async throws {
        install()
        let (w, d) = window()
        let a = UIView(frame: CGRect(x: 20, y: 100, width: 100, height: 100)), b = UIView(frame: CGRect(x: 200, y: 400, width: 150, height: 150))
        w.addSubview(a); w.addSubview(b)
        let source = Source(), target = Target()
        target.accepts = false
        a.addInteraction(UIDragInteraction(delegate: source))
        b.addInteraction(UIDropInteraction(delegate: target))
        try await dragAndDrop(d, from: CGPoint(x: 70, y: 150), to: CGPoint(x: 275, y: 475))
        #expect(target.events == ["canHandle"])
        #expect(source.ended == .cancel)
    }

    @Test func aMoveTheSourceDisallowsBecomesACopy() async throws {
        install()
        let (w, d) = window()
        let a = UIView(frame: CGRect(x: 20, y: 100, width: 100, height: 100)), b = UIView(frame: CGRect(x: 200, y: 400, width: 150, height: 150))
        w.addSubview(a); w.addSubview(b)
        let source = Source(), target = Target()
        source.allowsMove = false
        target.operation = .move
        a.addInteraction(UIDragInteraction(delegate: source))
        b.addInteraction(UIDropInteraction(delegate: target))
        try await dragAndDrop(d, from: CGPoint(x: 70, y: 150), to: CGPoint(x: 275, y: 475))
        #expect(source.ended == .copy)
    }

    @Test func aLiftWithoutMovingIsNotADrag() async throws {
        install()
        let (w, d) = window()
        let a = UIView(frame: CGRect(x: 20, y: 100, width: 100, height: 100))
        w.addSubview(a)
        let source = Source()
        a.addInteraction(UIDragInteraction(delegate: source))
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 70, y: 150))
        try await Task.sleep(for: .milliseconds(650))
        d.send(id, .ended, CGPoint(x: 70, y: 150))
        try await settle()
        #expect(source.events == ["items"])
        #expect(_DragSession.active.isEmpty)
    }

    @Test func aDisabledInteractionNeverLifts() async throws {
        install()
        let (w, d) = window()
        let a = UIView(frame: CGRect(x: 20, y: 100, width: 100, height: 100))
        w.addSubview(a)
        let source = Source()
        let drag = UIDragInteraction(delegate: source)
        drag.isEnabled = false
        a.addInteraction(drag)
        try await dragAndDrop(d, from: CGPoint(x: 70, y: 150), to: CGPoint(x: 275, y: 475))
        #expect(source.events.isEmpty)
    }

    @Test func springLoadingActivatesAfterHovering() async throws {
        install()
        let (w, d) = window()
        let a = UIView(frame: CGRect(x: 20, y: 100, width: 100, height: 100)), folder = UIView(frame: CGRect(x: 200, y: 400, width: 150, height: 150))
        w.addSubview(a); w.addSubview(folder)
        let source = Source()
        a.addInteraction(UIDragInteraction(delegate: source))
        var activated = 0
        let spring = UISpringLoadedInteraction { _, _ in activated += 1 }
        folder.addInteraction(spring)
        let target = Target()
        folder.addInteraction(UIDropInteraction(delegate: target))
        let old = _SpringLoadTracker.activationDelay
        _SpringLoadTracker.activationDelay = 0.1
        defer { _SpringLoadTracker.activationDelay = old }
        try await dragAndDrop(d, from: CGPoint(x: 70, y: 150), to: CGPoint(x: 275, y: 475), linger: 400)
        #expect(activated == 1)
        try await Task.sleep(for: .milliseconds(100))
        #expect(target.events.contains("perform"))
        #expect(target.received == ["Hello"])
        withExtendedLifetime((source, target)) {}
    }

    // MARK: Items, previews and proposals

    @Test func itemsPreviewsAndProposalsKeepTheirValues() {
        install()
        let provider = NSItemProvider(object: "x" as NSString)
        let item = UIDragItem(itemProvider: provider)
        #expect(item.itemProvider === provider)
        item.localObject = 42
        #expect(item.localObject as? Int == 42)
        let v = UIView(frame: CGRect(x: 0, y: 0, width: 40, height: 20))
        let preview = UIDragPreview(view: v)
        #expect(preview.view === v)
        let proposal = UIDropProposal(operation: .move)
        #expect(proposal.operation == .move)
        #expect(!proposal.isPrecise && !proposal.prefersFullSizePreview)
        let table = UITableViewDropProposal(operation: .copy, intent: .insertIntoDestinationIndexPath)
        #expect(table.intent == .insertIntoDestinationIndexPath)
        let collection = UICollectionViewDropProposal(operation: .copy, intent: .insertAtDestinationIndexPath)
        #expect(collection.intent == .insertAtDestinationIndexPath)
        let text = UITextDropProposal(operation: .copy)
        #expect(text.dropAction == .insert && text.dropPerformer == .view && text.dropProgressMode == .system && !text.useFastSameViewOperations)
    }

    @Test func itemProvidersRegisterAndLoadRepresentations() async {
        install()
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: "public.plain-text", visibility: .all) { done in
            done("plain".data(using: .utf8), nil)
            return nil
        }
        #expect(provider.hasItemConformingToTypeIdentifier("public.text"))
        #expect(provider.canLoadObject(ofClass: NSString.self))
        // The handler runs on another thread.
        let loaded = await withCheckedContinuation { done in
            _ = provider.loadDataRepresentation(forTypeIdentifier: "public.plain-text") { data, _ in
                done.resume(returning: data.flatMap { String(data: $0, encoding: .utf8) })
            }
        }
        #expect(loaded == "plain")
        #expect(!provider.hasItemConformingToTypeIdentifier("public.image"))
    }

    // MARK: Lists

    @Test func tableRowsReorderByDragging() async throws {
        install()
        let (w, d) = window()
        let table = UITableView(frame: w.bounds, style: .plain)
        let rows = Rows(["A", "B", "C", "D"])
        table.dataSource = rows
        table.delegate = rows
        table.dragDelegate = rows
        table.dropDelegate = rows
        w.addSubview(table)
        table.layoutIfNeeded()
        #expect(table.dragInteractionEnabled)
        let from = table.rectForRow(at: IndexPath(row: 0, section: 0))
        let to = table.rectForRow(at: IndexPath(row: 2, section: 0))
        try await dragAndDrop(d, from: CGPoint(x: from.midX, y: from.midY), to: CGPoint(x: to.midX, y: to.maxY - 4))
        #expect(rows.rows == ["B", "C", "A", "D"])
        #expect(!table.hasActiveDrag && !table.hasActiveDrop)
    }

    @Test func tableDropsGoThroughThePlaceholderContext() async throws {
        install()
        let (w, d) = window()
        let source = UIView(frame: CGRect(x: 0, y: 600, width: 400, height: 100))
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 500), style: .plain)
        let rows = Rows(["A", "B"])
        rows.placeholder = true
        table.dataSource = rows
        table.dropDelegate = rows
        w.addSubview(table); w.addSubview(source)
        let dragSource = Source()
        source.addInteraction(UIDragInteraction(delegate: dragSource))
        table.layoutIfNeeded()
        let to = table.rectForRow(at: IndexPath(row: 1, section: 0))
        try await dragAndDrop(d, from: CGPoint(x: 200, y: 650), to: CGPoint(x: to.midX, y: to.maxY - 4))
        let context = try #require(rows.context)
        #expect(context.commitInsertion { ip in rows.rows.insert("New", at: ip.row) })
        #expect(rows.rows == ["A", "B", "New"])
        #expect(table.numberOfRows(inSection: 0) == 3)
        withExtendedLifetime(dragSource) {}
    }

    @Test func rowActionsBecomeSwipeActions() {
        install()
        final class Old: NSObject, UITableViewDataSource, UITableViewDelegate {
            var tapped: [String] = []
            func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 2 }
            func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell { UITableViewCell() }
            func tableView(_ tableView: UITableView, editActionsForRowAt indexPath: IndexPath) -> [UITableViewRowAction]? {
                [UITableViewRowAction(style: .destructive, title: "Delete") { _, _ in self.tapped.append("Delete") },
                 UITableViewRowAction(style: .normal, title: "More") { _, _ in self.tapped.append("More") }]
            }
        }
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 400), style: .plain)
        let source = Old()
        table.dataSource = source
        table.delegate = source
        let action = UITableViewRowAction(style: .normal, title: "Flag") { _, _ in }
        #expect(action.title == "Flag" && action.style == .normal)
        #expect(UITableViewRowAction.Style.destructive == .default)
        let configuration = table._swipeConfiguration(at: IndexPath(row: 0, section: 0), leading: false)
        #expect(configuration?.actions.map(\.title) == ["Delete", "More"])
        #expect(configuration?.actions.first?.style == .destructive)
        #expect(configuration?.actions.last?.style == .normal)
    }

    @Test func selectionMessagesWrapTheNotification() {
        install()
        let table = UITableView(frame: .zero, style: .plain)
        let message = UITableView.SelectionDidChangeMessage(tableView: table)
        let note = UITableView.SelectionDidChangeMessage.makeNotification(message)
        #expect(note.name == UITableView.selectionDidChangeNotification)
        #expect(UITableView.SelectionDidChangeMessage.makeMessage(note)?.tableView === table)
        #expect(UITableView.SelectionDidChangeMessage.makeMessage(Notification(name: .init("Other"), object: table)) == nil)
    }

    @Test func collectionViewsTakeItemsFromEachOther() async throws {
        install()
        final class Cells: NSObject, UICollectionViewDataSource, UICollectionViewDragDelegate, UICollectionViewDropDelegate {
            var items: [String]
            init(_ items: [String]) { self.items = items }
            func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { items.count }
            func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
                collectionView.dequeueReusableCell(withReuseIdentifier: "c", for: indexPath)
            }
            func collectionView(_ collectionView: UICollectionView, itemsForBeginning session: any UIDragSession, at indexPath: IndexPath) -> [UIDragItem] {
                let item = UIDragItem(itemProvider: NSItemProvider(object: items[indexPath.item] as NSString))
                item.localObject = items[indexPath.item]
                return [item]
            }
            func collectionView(_ collectionView: UICollectionView, dropSessionDidUpdate session: any UIDropSession,
                                withDestinationIndexPath destinationIndexPath: IndexPath?) -> UICollectionViewDropProposal {
                UICollectionViewDropProposal(operation: .copy, intent: .insertAtDestinationIndexPath)
            }
            func collectionView(_ collectionView: UICollectionView, performDropWith coordinator: any UICollectionViewDropCoordinator) {
                let destination = coordinator.destinationIndexPath ?? IndexPath(item: items.count, section: 0)
                for item in coordinator.items {
                    guard let s = item.dragItem.localObject as? String else { continue }
                    collectionView.performBatchUpdates {
                        self.items.insert(s, at: destination.item)
                        collectionView.insertItems(at: [destination])
                    }
                    coordinator.drop(item.dragItem, toItemAt: destination)
                }
            }
        }
        let (w, d) = window()
        func make(_ y: CGFloat, _ items: [String]) -> (UICollectionView, Cells) {
            let layout = UICollectionViewFlowLayout()
            layout.itemSize = CGSize(width: 80, height: 80)
            let cv = UICollectionView(frame: CGRect(x: 0, y: y, width: 400, height: 300), collectionViewLayout: layout)
            cv.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "c")
            let cells = Cells(items)
            cv.dataSource = cells
            cv.dragDelegate = cells
            cv.dropDelegate = cells
            w.addSubview(cv)
            cv.layoutIfNeeded()
            return (cv, cells)
        }
        let (top, topCells) = make(0, ["A", "B"])
        let (bottom, bottomCells) = make(400, ["X"])
        let from = top.layoutAttributesForItem(at: IndexPath(item: 1, section: 0))!.center
        try await dragAndDrop(d, from: top.convert(from, to: w), to: CGPoint(x: 350, y: 450))
        #expect(bottomCells.items == ["X", "B"])
        #expect(topCells.items == ["A", "B"])
        #expect(bottom.numberOfItems(inSection: 0) == 2)
    }

    @Test func headerFootersTakeBackgroundConfigurations() {
        install()
        let header = UITableViewHeaderFooterView(reuseIdentifier: nil)
        header.frame = CGRect(x: 0, y: 0, width: 300, height: 40)
        header.automaticallyUpdatesBackgroundConfiguration = false
        var background = header.defaultBackgroundConfiguration()
        background.backgroundColor = .red
        header.backgroundConfiguration = background
        #expect(header.backgroundConfiguration?.backgroundColor == .red)
        #expect(header.subviews.contains { $0 is _UIBackgroundConfigurationView })
        header.backgroundConfiguration = nil
        #expect(!header.subviews.contains { $0 is _UIBackgroundConfigurationView })
    }

    @Test func listContentViewsHaveLayoutGuidesForTheirParts() {
        install()
        var config = UIListContentConfiguration.cell()
        config.text = "Title"
        let view = UIListContentView(configuration: config)
        #expect(view.textLayoutGuide != nil)
        #expect(view.imageLayoutGuide == nil)
        #expect(view.secondaryTextLayoutGuide == nil)
        #expect(view.textLayoutGuide === view.textLayoutGuide)
    }

    @Test func textDropsOnReadOnlyViewsAreForbidden() async throws {
        install()
        let (w, d) = window()
        let a = UIView(frame: CGRect(x: 20, y: 100, width: 100, height: 100))
        let readOnly = UITextView(frame: CGRect(x: 20, y: 400, width: 360, height: 200))
        readOnly.text = "Fixed"
        readOnly.isEditable = false
        w.addSubview(a); w.addSubview(readOnly)
        let source = Source()
        a.addInteraction(UIDragInteraction(delegate: source))
        try await dragAndDrop(d, from: CGPoint(x: 70, y: 150), to: CGPoint(x: 200, y: 500))
        #expect(readOnly.text == "Fixed")
        #expect(source.ended == .cancel)
    }

    // MARK: Diffable references

    @Test func referenceSnapshotsMapOntoTheSwiftOnes() {
        install()
        let snapshot = NSDiffableDataSourceSnapshotReference()
        snapshot.appendSections(withIdentifiers: ["main", "more"])
        snapshot.appendItems(withIdentifiers: [1, 2, 3], intoSectionWithIdentifier: "main")
        snapshot.appendItems(withIdentifiers: [4])
        snapshot.moveItem(withIdentifier: 3, beforeItemWithIdentifier: 1)
        #expect(snapshot.numberOfSections == 2)
        #expect(snapshot.itemIdentifiersInSection(withIdentifier: "main") as? [Int] == [3, 1, 2])
        #expect(snapshot.sectionIdentifier(forSectionContainingItemIdentifier: 4) as? String == "more")
        #expect(snapshot.index(ofItemIdentifier: 99) == NSNotFound)
        let copy = snapshot.copy() as! NSDiffableDataSourceSnapshotReference
        snapshot.deleteAllItems()
        #expect(copy.numberOfItems == 4 && snapshot.numberOfItems == 0)

        let outline = NSDiffableDataSourceSectionSnapshotReference()
        outline.appendItems(["Fruit", "Veg"])
        outline.appendItems(["Apple", "Pear"], intoParentItem: "Fruit")
        #expect(outline.level(ofItem: "Apple") == 1)
        #expect(outline.isVisible("Apple") == false)
        outline.expandItems(["Fruit"])
        #expect(outline.visibleItems as? [String] == ["Fruit", "Apple", "Pear", "Veg"])
        #expect(outline.parent(ofChildItem: "Pear") as? String == "Fruit")
        #expect(outline.ofParentItem("Fruit").items as? [String] == ["Apple", "Pear"])
    }

    @Test func referenceDataSourcesDriveTheirLists() {
        install()
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 400), style: .plain)
        let source = UITableViewDiffableDataSourceReference(tableView: table) { _, _, item in
            let cell = UITableViewCell()
            cell.textLabel?.text = item as? String
            return cell
        }
        #expect(table.dataSource === source)
        let snapshot = NSDiffableDataSourceSnapshotReference()
        snapshot.appendSections(withIdentifiers: [0])
        snapshot.appendItems(withIdentifiers: ["a", "b"])
        source.applySnapshot(usingReloadData: snapshot)
        table.layoutIfNeeded()
        #expect(table.numberOfRows(inSection: 0) == 2)
        #expect(source.itemIdentifier(for: IndexPath(row: 1, section: 0)) as? String == "b")
        #expect(source.indexPath(forItemIdentifier: "a") == IndexPath(row: 0, section: 0))
        #expect(table.cellForRow(at: IndexPath(row: 0, section: 0))?.textLabel?.text == "a")

        let detached = UICollectionViewDiffableDataSource<Int, Int>()
        #expect(detached.snapshot().numberOfItems == 0)
        let detachedTable = UITableViewDiffableDataSource<Int, Int>()
        var s = NSDiffableDataSourceSnapshot<Int, Int>()
        s.appendSections([0]); s.appendItems([1])
        detachedTable.apply(s, animatingDifferences: false)
        #expect(detachedTable.snapshot().numberOfItems == 1)
    }

    // MARK: Collection view layouts

    private func collection(items: Int = 6) -> (UICollectionView, DnDItems) {
        let layout = UICollectionViewFlowLayout()
        layout.itemSize = CGSize(width: 100, height: 100)
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), collectionViewLayout: layout)
        let source = DnDItems(count: items)
        cv.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "c")
        cv.dataSource = source
        return (cv, source)
    }

    @Test func transitionLayoutsInterpolateBetweenLayouts() {
        install()
        let (cv, items) = collection()
        defer { withExtendedLifetime(items) {} }
        cv.layoutIfNeeded()
        let big = UICollectionViewFlowLayout()
        big.itemSize = CGSize(width: 200, height: 200)
        var completion: (Bool, Bool)?
        let transition = cv.startInteractiveTransition(to: big) { completion = ($0, $1) }
        #expect(cv.collectionViewLayout === transition)
        #expect(transition.currentLayout is UICollectionViewFlowLayout && transition.nextLayout === big)
        transition.transitionProgress = 0.5
        cv.layoutIfNeeded()
        let size = cv.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))?.size
        #expect(size == CGSize(width: 150, height: 150))
        transition.updateValue(3, forAnimatedKey: "k")
        #expect(transition.value(forAnimatedKey: "k") == 3)
        cv.finishInteractiveTransition()
        #expect(cv.collectionViewLayout === big)
        #expect(completion.map { $0.0 && $0.1 } == true)
    }

    @Test func layoutsHearAboutUpdateItems() {
        install()
        final class Recording: UICollectionViewFlowLayout {
            var updates: [UICollectionViewUpdateItem.Action] = []
            var finalized = 0
            override func prepare(forCollectionViewUpdates updateItems: [UICollectionViewUpdateItem]) {
                updates += updateItems.map(\.updateAction)
            }
            override func finalizeCollectionViewUpdates() { finalized += 1 }
        }
        let layout = Recording()
        layout.itemSize = CGSize(width: 100, height: 100)
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), collectionViewLayout: layout)
        let source = DnDItems(count: 3)
        cv.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "c")
        cv.dataSource = source
        cv.layoutIfNeeded()
        source.count = 4
        cv.insertItems(at: [IndexPath(item: 1, section: 0)])
        cv.layoutIfNeeded()
        #expect(layout.updates == [.insert])
        #expect(layout.finalized == 1)
    }

    @Test func layoutDefaultsForInteractiveMovement() {
        install()
        let (cv, items) = collection()
        defer { withExtendedLifetime(items) {} }
        cv.layoutIfNeeded()
        let layout = cv.collectionViewLayout
        let target = cv.layoutAttributesForItem(at: IndexPath(item: 2, section: 0))!.center
        #expect(layout.targetIndexPath(forInteractivelyMovingItem: IndexPath(item: 0, section: 0), withPosition: target) == IndexPath(item: 2, section: 0))
        let moving = layout.layoutAttributesForInteractivelyMovingItem(at: IndexPath(item: 0, section: 0), withTargetPosition: CGPoint(x: 10, y: 10))
        #expect(moving.center == CGPoint(x: 10, y: 10))
        let context = layout.invalidationContext(forInteractivelyMovingItems: [IndexPath(item: 1, section: 0)], withTargetPosition: .zero,
                                                 previousIndexPaths: [IndexPath(item: 0, section: 0)], previousPosition: .zero)
        #expect(context.targetIndexPathsForInteractivelyMovingItems == [IndexPath(item: 1, section: 0)])
        #expect(context.previousIndexPathsForInteractivelyMovingItems == [IndexPath(item: 0, section: 0)])
        #expect(layout.indexPathsToDeleteForSupplementaryView(ofKind: "x").isEmpty)
    }

    // MARK: Controls

    @Test func sliderTicksSnapTheValue() {
        install()
        let (w, d) = window()
        let slider = UISlider(frame: CGRect(x: 20, y: 100, width: 360, height: 31))
        w.addSubview(slider)
        slider.trackConfiguration = UISlider.TrackConfiguration(numberOfTicks: 5)
        #expect(slider.trackConfiguration?.ticks.map(\.position) == [0, 0.25, 0.5, 0.75, 1])
        slider.layoutIfNeeded()
        #expect(slider.subviews.filter { $0 is _UISliderTickView }.count == 5)
        let track = slider.trackRect(forBounds: slider.bounds)
        // Touch the track a little past the middle: the thumb lands on the 0.5 tick.
        d.drag(from: CGPoint(x: 20 + track.minX + track.width * 0.55, y: 115), to: CGPoint(x: 20 + track.minX + track.width * 0.56, y: 115), steps: 2)
        #expect(abs(slider.value - 0.5) < 0.0001)

        let free = UISlider.TrackConfiguration(allowsTickValuesOnly: false, neutralValue: 0.5, enabledRange: 0.2...0.8, ticks: [])
        slider.trackConfiguration = free
        slider.value = 0.9
        slider.trackConfiguration = free
        #expect(abs(slider.value - 0.8) < 0.0001)
        #expect(free.neutralValue == 0.5)
    }

    @Test func timerProgressAdvancesThePages() async throws {
        install()
        final class Watcher: NSObject, UIPageControlTimerProgressDelegate {
            var stopAt: Int?
            func pageControlTimerProgress(_ progress: UIPageControlTimerProgress, shouldAdvanceToPage page: Int) -> Bool { page != stopAt }
        }
        let (w, _) = window()
        let pages = UIPageControl(frame: CGRect(x: 0, y: 100, width: 400, height: 30))
        pages.numberOfPages = 3
        w.addSubview(pages)
        var changes = 0
        pages.addAction(UIAction { _ in changes += 1 }, for: .valueChanged)
        let progress = UIPageControlTimerProgress(preferredDuration: 0.15)
        let watcher = Watcher()
        watcher.stopAt = 2
        progress.delegate = watcher
        pages.progress = progress
        #expect(!progress.isRunning && !progress.isProgressVisible)
        progress.resumeTimer()
        #expect(progress.isRunning && progress.isProgressVisible)
        try await Task.sleep(for: .milliseconds(260))
        #expect(pages.currentPage == 1)
        #expect(changes == 1)
        try await Task.sleep(for: .milliseconds(300))
        // The delegate refused page 2: the timer stops on page 1.
        #expect(pages.currentPage == 1)
        #expect(!progress.isRunning)
        progress.setDuration(2, forPage: 1)
        #expect(progress.duration(forPage: 1) == 2 && progress.duration(forPage: 0) == 0.15)
        let plain = UIPageControlProgress()
        pages.progress = plain
        plain.currentProgress = 0.5
        pages.layoutIfNeeded()
        let fill = pages.subviews.flatMap(\.subviews).first { $0 is _UIPageControlProgressFill }
        #expect(fill != nil)
    }

    // MARK: Search suggestions

    @Test func searchSuggestionsListUnderTheFieldAndReportTheChoice() {
        install()
        final class Updater: NSObject, UISearchResultsUpdating {
            var selected: String?
            func updateSearchResults(for searchController: UISearchController) {}
            func updateSearchResults(for searchController: UISearchController, selecting searchSuggestion: any UISearchSuggestion) {
                selected = searchSuggestion.localizedSuggestion
            }
        }
        let (w, d) = window()
        let search = UISearchController(searchResultsController: nil)
        let updater = Updater()
        search.searchResultsUpdater = updater
        search.searchBar.frame = CGRect(x: 0, y: 50, width: 400, height: 56)
        w.addSubview(search.searchBar)
        search.searchBar.layoutIfNeeded()
        defer {
            search.isActive = false
            _ = search.searchBar.searchTextField.resignFirstResponder()
            search.viewIfLoaded?.removeFromSuperview()
            w.isHidden = true
        }
        let item = UISearchSuggestionItem(localizedSuggestion: "Apples", localizedDescription: "Fruit")
        item.representedObject = 7
        #expect(item.localizedSuggestion == "Apples" && item.localizedDescription == "Fruit" && item.representedObject as? Int == 7)
        search.searchSuggestions = [item, UISearchSuggestionItem(localizedSuggestion: "Pears")]
        #expect(search.searchBar.searchTextField.searchSuggestions?.count == 2)
        #expect(search.searchBar.searchTextField.becomeFirstResponder())
        let card = try? #require(w.subviews.compactMap { $0 as? _SearchSuggestionsView }.first)
        #expect(card != nil)
        guard let card else { return }
        card.layoutIfNeeded()
        let row = card.convert(CGRect(x: 0, y: 0, width: card.bounds.width, height: 44), to: w)
        d.tap(CGPoint(x: row.midX, y: row.midY))
        #expect(updater.selected == "Apples")
        #expect(!w.subviews.contains { $0 is _SearchSuggestionsView })
    }

    // MARK: Band selection

    @Test func bandSelectionFollowsAMouseButNotAFinger() {
        install()
        let (w, d) = window()
        let canvas = UIView(frame: w.bounds)
        w.addSubview(canvas)
        var states: [UIBandSelectionInteraction.State] = []
        var last: CGRect?
        let band = UIBandSelectionInteraction { i in
            states.append(i.state)
            last = i.selectionRect ?? last
        }
        canvas.addInteraction(band)
        // A finger drag doesn't start it, as on a device without a pointer.
        d.drag(from: CGPoint(x: 50, y: 50), to: CGPoint(x: 200, y: 200))
        #expect(states.isEmpty)
        func mouse(_ id: Int, _ phase: TouchPhase, _ p: CGPoint) {
            let t = PlatformTouch(id: id, phase: phase, x: Float(p.x), y: Float(p.y), timestamp: d.time, tool: .mouse)
            _TouchRouter.shared.handle([t], windows: [w], scale: 1) { w.sendEvent($0) }
        }
        let id = ScrollTouchDriver.newID()
        mouse(id, .began, CGPoint(x: 50, y: 50))
        for i in 1...5 {
            d.time += 0.02
            mouse(id, .moved, CGPoint(x: 50 + 30 * CGFloat(i), y: 50 + 20 * CGFloat(i)))
        }
        mouse(id, .ended, CGPoint(x: 200, y: 150))
        #expect(states.first == .began)
        #expect(states.contains(.selecting))
        #expect(states.last == .ended)
        #expect(last == CGRect(x: 50, y: 50, width: 150, height: 100))
        #expect(band.selectionRect == nil)

        band.shouldBeginHandler = { _, _ in false }
        states = []
        let id2 = ScrollTouchDriver.newID()
        mouse(id2, .began, CGPoint(x: 50, y: 50))
        for i in 1...5 { d.time += 0.02; mouse(id2, .moved, CGPoint(x: 50 + 30 * CGFloat(i), y: 50)) }
        mouse(id2, .ended, CGPoint(x: 200, y: 50))
        #expect(states.isEmpty)
    }

    // MARK: Text

    @Test func textViewsDragTheirSelectionIntoAnotherField() async throws {
        install()
        let (w, d) = window()
        let textView = UITextView(frame: CGRect(x: 20, y: 100, width: 360, height: 200))
        textView.text = "Hello world"
        let field = UITextField(frame: CGRect(x: 20, y: 500, width: 360, height: 40))
        field.text = "Say: "
        w.addSubview(textView); w.addSubview(field)
        #expect(textView.textDragInteraction != nil && textView.textDropInteraction != nil)
        #expect(field.textDragInteraction != nil && field.textDropInteraction != nil)
        #expect(!textView.isTextDragActive && !field.isTextDropActive)
        textView.layoutIfNeeded()
        textView.selectedRange = NSRange(location: 6, length: 5)
        let range = try #require(textView.selectedTextRange)
        let rect = textView.firstRect(for: range)
        let start = textView.convert(CGPoint(x: rect.midX, y: rect.midY), to: w)
        let end = field.convert(CGPoint(x: field.bounds.maxX - 10, y: field.bounds.midY), to: w)
        try await dragAndDrop(d, from: start, to: end, hold: 450)
        try await Task.sleep(for: .milliseconds(50))
        #expect(field.text == "Say: world")
        // Between views the text is copied, as on iOS.
        #expect(textView.text == "Hello world")
        // Inside the view it moves: drag "Hello" to the end.
        textView.selectedRange = NSRange(location: 0, length: 5)
        let first = textView.firstRect(for: try #require(textView.selectedTextRange))
        let endCaret = textView.caretRect(for: textView.endOfDocument)
        try await dragAndDrop(d, from: textView.convert(CGPoint(x: first.midX, y: first.midY), to: w),
                              to: textView.convert(CGPoint(x: endCaret.maxX + 20, y: endCaret.midY), to: w), hold: 450)
        try await Task.sleep(for: .milliseconds(50))
        #expect(textView.text == " worldHello")
    }

    /// Drags the text view's selection to a point in the window.
    private func dragSelection(of v: UITextView, to end: CGPoint, in w: UIWindow, _ d: ScrollTouchDriver) async throws {
        let rect = v.firstRect(for: try #require(v.selectedTextRange))
        try await dragAndDrop(d, from: v.convert(CGPoint(x: rect.midX, y: rect.midY), to: w), to: end, hold: 450)
        try await Task.sleep(for: .milliseconds(50))
    }

    @Test(arguments: [false, true]) func passwordsCantBeDraggedOut(secure: Bool) async throws {
        install()
        let (w, d) = window()
        let source = UITextField(frame: CGRect(x: 20, y: 100, width: 360, height: 40))
        source.text = "hunter2"
        source.isSecureTextEntry = secure
        let field = UITextField(frame: CGRect(x: 20, y: 500, width: 360, height: 40))
        w.addSubview(source); w.addSubview(field)
        source.layoutIfNeeded()
        source.selectedTextRange = source.textRange(from: source.beginningOfDocument, to: source.endOfDocument)
        let rect = source.firstRect(for: try #require(source.selectedTextRange))
        try await dragAndDrop(d, from: source.convert(CGPoint(x: rect.midX, y: rect.midY), to: w),
                              to: CGPoint(x: 100, y: 520), hold: 450)
        try await Task.sleep(for: .milliseconds(50))
        #expect((field.text ?? "") == (secure ? "" : "hunter2"))
        #expect(source.text == "hunter2")
    }

    @Test func movesThatReplaceTextKeepTheMovedText() async throws {
        install()
        final class Drop: NSObject, UITextDropDelegate {
            var action = UITextDropProposal.Action.replaceAll
            func textDroppableView(_ textDroppableView: any UIView & UITextDroppable, proposalForDrop drop: any UITextDropRequest) -> UITextDropProposal {
                let proposal = UITextDropProposal(operation: .move)
                proposal.dropAction = action
                return proposal
            }
        }
        let (w, d) = window()
        let v = UITextView(frame: CGRect(x: 20, y: 100, width: 360, height: 200))
        let drop = Drop()
        v.text = "Hello world"
        v.textDropDelegate = drop
        w.addSubview(v)
        v.layoutIfNeeded()
        let end = v.convert(CGPoint(x: 300, y: 150), to: w)
        drop.action = .replaceSelection
        v.selectedRange = NSRange(location: 6, length: 5)
        try await dragSelection(of: v, to: end, in: w, d)
        #expect(v.text == "Hello world")
        drop.action = .replaceAll
        v.selectedRange = NSRange(location: 6, length: 5)
        try await dragSelection(of: v, to: end, in: w, d)
        #expect(v.text == "world")
    }

    @Test func aMoveTheDelegateRefusesLosesNoText() async throws {
        install()
        final class Refuser: NSObject, UITextViewDelegate {
            var refused = 0
            func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
                if !text.isEmpty { refused += 1 }
                return text.isEmpty
            }
        }
        let (w, d) = window()
        let v = UITextView(frame: CGRect(x: 20, y: 100, width: 360, height: 200))
        let delegate = Refuser()
        v.text = "Hello world"
        v.delegate = delegate
        w.addSubview(v)
        v.layoutIfNeeded()
        v.selectedRange = NSRange(location: 0, length: 5)
        try await dragSelection(of: v, to: v.convert(CGPoint(x: 300, y: 150), to: w), in: w, d)
        #expect(delegate.refused == 1)
        #expect(v.text == "Hello world")
    }

    @Test func movingTextTowardsTheStartSelectsItThere() async throws {
        install()
        let (w, d) = window()
        let v = UITextView(frame: CGRect(x: 20, y: 100, width: 360, height: 200))
        v.text = "Hello world"
        w.addSubview(v)
        v.layoutIfNeeded()
        v.selectedRange = NSRange(location: 6, length: 5)
        let caret = v.caretRect(for: v.beginningOfDocument)
        try await dragSelection(of: v, to: v.convert(CGPoint(x: caret.minX, y: caret.midY), to: w), in: w, d)
        #expect(v.text == "worldHello ")
        #expect(v.selectedRange == NSRange(location: 0, length: 5))
    }

    @Test func cursorAnimatorPlacesTheCursorView() {
        install()
        final class Cursor: UIView, UITextCursorView {
            var isBlinking = true
            var resets = 0
            func resetBlinkAnimation() { resets += 1 }
        }
        let (w, _) = window()
        let field = UITextField(frame: CGRect(x: 20, y: 100, width: 300, height: 40))
        field.text = "abc"
        w.addSubview(field)
        field.layoutIfNeeded()
        let cursor = Cursor()
        field.addSubview(cursor)
        let animator = UITextCursorDropPositionAnimator(textCursorView: cursor, textInput: field)!
        #expect(animator.cursorView === cursor)
        animator.placeCursor(at: field.endOfDocument, animated: false)
        #expect(cursor.frame == field.caretRect(for: field.endOfDocument))
        animator.setCursorVisible(true, animated: false)
        #expect(cursor.resets == 1 && cursor.alpha == 1)
    }
}
}

@MainActor private final class DnDItems: NSObject, UICollectionViewDataSource {
    var count: Int
    init(count: Int) { self.count = count }
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { count }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        collectionView.dequeueReusableCell(withReuseIdentifier: "c", for: indexPath)
    }
}

// MARK: - Regressions

extension SharedStateTests.DragDropTests {
    @Test func rowActionHandlersRunAfterTheDelegatesRowActionsAreGone() {
        install()
        final class Old: NSObject, UITableViewDataSource, UITableViewDelegate {
            var tapped: [IndexPath] = []
            func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 2 }
            func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell { UITableViewCell() }
            func tableView(_ tableView: UITableView, editActionsForRowAt indexPath: IndexPath) -> [UITableViewRowAction]? {
                [UITableViewRowAction(style: .normal, title: "Flag") { [weak self] _, ip in self?.tapped.append(ip) }]
            }
        }
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 400), style: .plain)
        let source = Old()
        table.dataSource = source
        table.delegate = source
        let action = try? #require(table._swipeConfiguration(at: IndexPath(row: 1, section: 0), leading: false)?.actions.first)
        var completed: Bool?
        action?.handler(action!, UIView()) { completed = $0 }
        #expect(source.tapped == [IndexPath(row: 1, section: 0)])
        #expect(completed == true)
    }

    @Test func removingAPageControlsProgressGivesTheCurrentDotItsColorBack() {
        install()
        let (w, _) = window()
        let pages = UIPageControl(frame: CGRect(x: 0, y: 100, width: 400, height: 30))
        pages.numberOfPages = 3
        pages.currentPageIndicatorTintColor = .red
        pages.pageIndicatorTintColor = .blue
        w.addSubview(pages)
        let progress = UIPageControlProgress()
        progress.currentProgress = 0.5
        pages.progress = progress
        pages.layoutIfNeeded()
        let dots = pages.subviews.compactMap { $0 as? UIImageView }
        #expect(dots.count == 3)
        #expect(dots.first?.backgroundColor == UIColor.blue)
        pages.progress = nil
        pages.layoutIfNeeded()
        #expect(dots.first?.backgroundColor == UIColor.red)
        #expect(!dots.flatMap(\.subviews).contains { $0 is _UIPageControlProgressFill })
    }

    @Test func aMouseDragsWithoutWaitingForTheLift() async throws {
        install()
        let (w, d) = window()
        let a = UIView(frame: CGRect(x: 20, y: 100, width: 100, height: 100)), b = UIView(frame: CGRect(x: 200, y: 400, width: 150, height: 150))
        w.addSubview(a); w.addSubview(b)
        let source = Source(), target = Target()
        let drag = UIDragInteraction(delegate: source)
        a.addInteraction(drag)
        b.addInteraction(UIDropInteraction(delegate: target))
        func mouse(_ id: Int, _ phase: TouchPhase, _ p: CGPoint) {
            let t = PlatformTouch(id: id, phase: phase, x: Float(p.x), y: Float(p.y), timestamp: d.time, tool: .mouse)
            _TouchRouter.shared.handle([t], windows: [w], scale: 1) { w.sendEvent($0) }
        }
        func mouseDrag() async throws {
            let id = ScrollTouchDriver.newID()
            mouse(id, .began, CGPoint(x: 70, y: 150))
            for i in 1...10 {
                d.time += 0.02
                let f = CGFloat(i) / 10
                mouse(id, .moved, CGPoint(x: 70 + 205 * f, y: 150 + 325 * f))
            }
            mouse(id, .ended, CGPoint(x: 275, y: 475))
            try await settle()
        }
        try await mouseDrag()
        #expect(source.events == ["items", "willBegin", "willEnd", "didEnd"])
        #expect(target.received == ["Hello"])
        // Without it, a mouse waits for the press like a finger.
        source.events = []
        drag.allowsPointerDragBeforeLiftDelay = false
        try await mouseDrag()
        #expect(source.events.isEmpty)
        // A finger that doesn't wait doesn't drag either.
        _ = d.drag(from: CGPoint(x: 70, y: 150), to: CGPoint(x: 275, y: 475))
        try await settle()
        #expect(source.events.isEmpty)
        withExtendedLifetime(drag) {}
    }

    @Test func aSpringLoadedButtonIsntKeptAlive() {
        install()
        let (w, _) = window()
        let a = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        w.addSubview(a)
        let source = Source()
        let drag = UIDragInteraction(delegate: source)
        a.addInteraction(drag)
        let session = _DragSession(interaction: drag, window: w, location: CGPoint(x: 60, y: 60))
        weak var weakButton: UIButton?
        do {
            let button = UIButton(frame: CGRect(x: 20, y: 20, width: 100, height: 100))
            button.isSpringLoaded = true
            w.addSubview(button)
            #expect(_SpringLoadTracker.interaction(at: CGPoint(x: 60, y: 60), in: w, session: session) != nil)
            button.removeFromSuperview()
            weakButton = button
        }
        #expect(weakButton == nil)
        withExtendedLifetime((source, drag)) {}
    }

    @Test func aLinksPreviewIsShapedToItsCard() {
        install()
        let url = URL(string: "https://example.com/page")!
        for title in [nil, "Example"] as [String?] {
            let preview = UIDragPreview(for: url, title: title)
            #expect(preview.parameters.visiblePath?.bounds.size == preview.view.bounds.size)
        }
    }

    @Test func listContentLayoutGuidesFollowTheirViews() {
        install()
        var config = UIListContentConfiguration.subtitleCell()
        config.text = "Title"
        config.secondaryText = "Subtitle"
        let view = UIListContentView(configuration: config)
        view.frame = CGRect(x: 0, y: 0, width: 320, height: 60)
        let guide = try? #require(view.textLayoutGuide)
        view.layoutIfNeeded()
        let label = view.subviews.compactMap { $0 as? UILabel }.first { $0.text == "Title" }
        #expect(label != nil)
        #expect(guide?.layoutFrame == label?.frame)
        // A guide asked for later follows from the next layout on.
        let secondary = view.secondaryTextLayoutGuide
        view.layoutIfNeeded()
        #expect(secondary?.layoutFrame == view.subviews.compactMap { $0 as? UILabel }.first { $0.text == "Subtitle" }?.frame)
    }
}
