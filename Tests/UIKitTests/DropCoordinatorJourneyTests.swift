import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct DropCoordinatorJourneyTests {
        private final class Stops: NSObject, UITableViewDataSource, UITableViewDelegate, UITableViewDropDelegate,
                                   UICollectionViewDataSource, UICollectionViewDelegate, UICollectionViewDropDelegate {
            var names = ["Central", "Museum"]
            var permitsSelection = true
            func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { names.count }
            func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
                let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
                cell.accessibilityLabel = names[indexPath.row]
                return cell
            }
            func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { names.count }
            func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
                let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "stop", for: indexPath)
                cell.accessibilityLabel = names[indexPath.item]
                return cell
            }
            func tableView(_ tableView: UITableView, shouldSpringLoadRowAt indexPath: IndexPath,
                           with context: any UISpringLoadedInteractionContext) -> Bool { permitsSelection }
            func collectionView(_ collectionView: UICollectionView, shouldSpringLoadItemAt indexPath: IndexPath,
                                with context: any UISpringLoadedInteractionContext) -> Bool { permitsSelection }
            func tableView(_ tableView: UITableView, dropSessionDidUpdate session: any UIDropSession,
                           withDestinationIndexPath destinationIndexPath: IndexPath?) -> UITableViewDropProposal {
                UITableViewDropProposal(operation: .copy, intent: .automatic)
            }
            func collectionView(_ collectionView: UICollectionView, dropSessionDidUpdate session: any UIDropSession,
                                withDestinationIndexPath destinationIndexPath: IndexPath?) -> UICollectionViewDropProposal {
                UICollectionViewDropProposal(operation: .copy, intent: .insertIntoDestinationIndexPath)
            }
            func tableView(_ tableView: UITableView, performDropWith coordinator: any UITableViewDropCoordinator) {
                Issue.record("A drag that exited the table should never be committed")
            }
            func collectionView(_ collectionView: UICollectionView, performDropWith coordinator: any UICollectionViewDropCoordinator) {
                Issue.record("A drag that exited the collection should never be committed")
            }
        }

        private let first = IndexPath(item: 0, section: 0)
        private let frame = CGRect(x: 0, y: 0, width: 320, height: 220)

        private func grid(_ stops: Stops, in window: UIWindow) -> UICollectionView {
            let layout = UICollectionViewFlowLayout()
            layout.itemSize = CGSize(width: 90, height: 64)
            let list = UICollectionView(frame: frame, collectionViewLayout: layout)
            list.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "stop")
            list.dataSource = stops
            list.delegate = stops
            list.dragInteractionEnabled = true
            list.dropDelegate = stops
            window.addSubview(list)
            list.layoutIfNeeded()
            return list
        }

        private func table(_ stops: Stops, in window: UIWindow) -> UITableView {
            let list = UITableView(frame: frame, style: .plain)
            list.rowHeight = 50
            list.dataSource = stops
            list.delegate = stops
            list.dragInteractionEnabled = true
            list.dropDelegate = stops
            window.addSubview(list)
            list.layoutIfNeeded()
            return list
        }

        @Test func hoveringRespectsTheTargetDelegateAndExitClearsTheHighlight() throws {
            let window = UIWindow(frame: frame)
            let stops = Stops()
            let rows = table(stops, in: window)
            let cells = grid(stops, in: window)
            let row = try #require(rows.cellForRow(at: first))
            let tile = try #require(cells.cellForItem(at: first))
            let drag = UIDragInteraction()
            let session = _DragSession(interaction: drag, window: window, location: .zero)
            defer { session.markEnded() }
            let drop = _DropSession(drag: session)
            let rowDrop = try #require(rows._dragDrop.dropInteraction)
            let tileDrop = try #require(cells._dragDrop.dropInteraction)
            let targets: [(UIView, UIView, UISpringLoadedInteraction, UIDropInteraction)] = [
                (rows, row, rows._listSpringLoadedInteraction(), rowDrop),
                (cells, tile, cells._listSpringLoadedInteraction(), tileDrop)
            ]
            for (list, target, spring, interaction) in targets {
                session.windowLocation = list.convert(target.center, to: window)
                let context = _SpringLoadContext(view: list, session: session)
                let behavior = spring.interactionBehavior
                stops.permitsSelection = false
                #expect(!behavior.shouldAllow(spring, with: context))
                stops.permitsSelection = true
                #expect(behavior.shouldAllow(spring, with: context))
                #expect(context.targetView === target && context.targetItem as? IndexPath == first)
                spring._handler(spring, context)
                behavior.interactionDidFinish(spring)
                let receiver = try #require(interaction.delegate)
                receiver.dropInteraction(interaction, sessionDidEnter: drop)
                let proposal = receiver.dropInteraction(interaction, sessionDidUpdate: drop)
                #expect(proposal.operation == .copy)
                #expect(rows.hasActiveDrop || cells.hasActiveDrop)
                receiver.dropInteraction(interaction, sessionDidExit: drop)
                receiver.dropInteraction(interaction, sessionDidEnd: drop)
                #expect(!rows.hasActiveDrop && !cells.hasActiveDrop)
            }
            #expect(rows.indexPathForSelectedRow == first && cells.indexPathsForSelectedItems?.contains(first) == true)
            #expect(!rows.hasActiveDrag && !cells.hasActiveDrag)
        }

        @Test func pendingCollectionDropCanBeUpdatedAndCommittedOnlyOnce() throws {
            let window = UIWindow(frame: frame)
            let stops = Stops()
            let list = grid(stops, in: window)
            let drag = UIDragInteraction()
            let session = _DragSession(interaction: drag, window: window, location: .zero)
            defer { session.markEnded() }
            let item = UIDragItem(itemProvider: NSItemProvider(object: "Square" as NSString))
            session.add([item], from: list)
            let pending = _ListDropItem(dragItem: item, previewSize: frame.size, sourceIndexPath: nil)
            let coordinator = _CollectionDropCoordinator(collectionView: list, session: _DropSession(drag: session),
                proposal: UICollectionViewDropProposal(operation: .copy), destination: first, items: [pending])
            let placeholder = UICollectionViewDropPlaceholder(insertionIndexPath: first, reuseIdentifier: "stop")
            var revision = 0
            placeholder.cellUpdateHandler = { cell in revision += 1; cell.tag = revision }
            let cancelled = coordinator.drop(item, to: placeholder)
            cancelled.setNeedsCellUpdate()
            #expect(revision == 2 && cancelled.deletePlaceholder())
            #expect(!cancelled.deletePlaceholder() && list.numberOfItems(inSection: 0) == 2)
            let committed = coordinator.drop(item, to: placeholder)
            let applied = committed.commitInsertion { index in stops.names.insert("Square", at: index.item) }
            #expect(applied && list.numberOfItems(inSection: 0) == 3 && stops.names.first == "Square")
            #expect(!committed.deletePlaceholder())
            let second = committed.commitInsertion { _ in Issue.record("Duplicate insertion") }
            #expect(!second)
            let rect = CGRect(x: 1, y: 2, width: 3, height: 4)
            let preview = UIDragPreviewTarget(container: list, center: list.center, transform: .identity)
            let into = coordinator.drop(item, intoItemAt: first, rect: rect)
            let final = coordinator.drop(item, to: preview)
            #expect(into === final)
        }

        @Test func cancelledRowReleasesItsGapAndForwardsAnimationCallbacksExactlyOnce() throws {
            let window = UIWindow(frame: frame)
            let stops = Stops()
            let rows = table(stops, in: window)
            let drag = UIDragInteraction()
            let session = _DragSession(interaction: drag, window: window, location: .zero)
            defer { session.markEnded() }
            let item = UIDragItem(itemProvider: NSItemProvider(object: "Square" as NSString))
            session.add([item], from: rows)
            let coordinator = _TableDropCoordinator(table: rows, session: _DropSession(drag: session),
                proposal: UITableViewDropProposal(operation: .copy), destination: first,
                items: [_ListDropItem(dragItem: item, previewSize: frame.size, sourceIndexPath: nil)])
            let placeholder = UITableViewDropPlaceholder(insertionIndexPath: first, reuseIdentifier: "waiting", rowHeight: 50)
            var revisions = 0
            placeholder.cellUpdateHandler = { _ in revisions += 1 }
            let context = try #require(coordinator.drop(item, to: placeholder) as? _TablePlaceholderContext)
            context.setNeedsCellUpdate()
            #expect(revisions == 2 && rows._dragDrop.placeholders.count == 1)
            var events: [String] = []
            context.addAnimations { events.append("begin") }
            context.addCompletion { position in if position == .end { events.append("finish") } }
            let animator = _DragAnimator()
            let pending = try #require(coordinator.animators[ObjectIdentifier(item)])
            pending.attach(animator)
            animator.runAnimations()
            animator.runCompletions()
            #expect(events == ["begin", "finish"])
            #expect(context.deletePlaceholder() && rows._dragDrop.placeholders.isEmpty)
            #expect(!context.deletePlaceholder() && rows.numberOfRows(inSection: 0) == 2)
            let preview = UIDragPreviewTarget(container: rows, center: rows.center, transform: .identity)
            let into = coordinator.drop(item, intoRowAt: first, rect: rows.rectForRow(at: first))
            let final = coordinator.drop(item, to: preview)
            #expect(into === final)
        }
    }
}
