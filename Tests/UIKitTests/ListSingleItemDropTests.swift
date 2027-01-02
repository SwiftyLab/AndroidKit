import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct ListSingleItemDropTests {
        init() { useTestFonts() }

        private final class Stops: NSObject, UITableViewDataSource, UICollectionViewDataSource,
                                   UITableViewDragDelegate, UICollectionViewDragDelegate {
            let names = ["Park", "Station", "Circle"]
            func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { names.count }
            func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
                let row = UITableViewCell(style: .default, reuseIdentifier: nil)
                row.textLabel?.text = names[indexPath.row]
                return row
            }
            func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { names.count }
            func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
                let tile = collectionView.dequeueReusableCell(withReuseIdentifier: "tile", for: indexPath)
                tile.accessibilityLabel = names[indexPath.item]
                return tile
            }
            func tableView(_ tableView: UITableView, itemsForBeginning session: any UIDragSession,
                           at indexPath: IndexPath) -> [UIDragItem] {
                [UIDragItem(itemProvider: NSItemProvider(object: names[indexPath.row] as NSString))]
            }
            func collectionView(_ collectionView: UICollectionView, itemsForBeginning session: any UIDragSession,
                                at indexPath: IndexPath) -> [UIDragItem] {
                [UIDragItem(itemProvider: NSItemProvider(object: names[indexPath.item] as NSString))]
            }
        }

        private class Receiver: NSObject, UITableViewDropDelegate, UICollectionViewDropDelegate {
            var sizes = [CGSize]()
            var sources = [IndexPath]()
            var destination: IndexPath?
            func tableView(_ tableView: UITableView, performDropWith coordinator: any UITableViewDropCoordinator) {
                sizes = coordinator.items.map(\.previewSize)
                sources = coordinator.items.compactMap(\.sourceIndexPath)
                destination = coordinator.destinationIndexPath
            }
            func collectionView(_ collectionView: UICollectionView, performDropWith coordinator: any UICollectionViewDropCoordinator) {
                sizes = coordinator.items.map(\.previewSize)
                sources = coordinator.items.compactMap(\.sourceIndexPath)
                destination = coordinator.destinationIndexPath
            }
        }

        private final class MovingReceiver: NSObject, UITableViewDropDelegate, UICollectionViewDropDelegate {
            let received = Receiver()
            func tableView(_ tableView: UITableView, dropSessionDidUpdate session: any UIDropSession,
                           withDestinationIndexPath destinationIndexPath: IndexPath?) -> UITableViewDropProposal {
                UITableViewDropProposal(operation: .move, intent: .insertAtDestinationIndexPath)
            }
            func collectionView(_ collectionView: UICollectionView, dropSessionDidUpdate session: any UIDropSession,
                                withDestinationIndexPath destinationIndexPath: IndexPath?) -> UICollectionViewDropProposal {
                UICollectionViewDropProposal(operation: .move, intent: .insertAtDestinationIndexPath)
            }
            func tableView(_ tableView: UITableView, performDropWith coordinator: any UITableViewDropCoordinator) {
                received.tableView(tableView, performDropWith: coordinator)
            }
            func collectionView(_ collectionView: UICollectionView, performDropWith coordinator: any UICollectionViewDropCoordinator) {
                received.collectionView(collectionView, performDropWith: coordinator)
            }
        }

        @Test(arguments: [false, true])
        func singleItemLiftFallsBackToItsPreviewAndRequiresAnExplicitDropPolicy(grid: Bool) throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 360))
            let table = UITableView(frame: window.bounds, style: .plain)
            let flow = UICollectionViewFlowLayout()
            flow.itemSize = CGSize(width: 88, height: 54)
            let collection = UICollectionView(frame: window.bounds, collectionViewLayout: flow)
            let list: UIView = grid ? collection : table
            let model = Stops()
            let receiver = Receiver()
            let moving = MovingReceiver()
            defer { withExtendedLifetime(model) {} }
            let state: _ListDragDropState
            if grid {
                collection.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "tile")
                collection.dataSource = model
                collection.dragDelegate = model
                collection.dropDelegate = receiver
                collection.dragInteractionEnabled = true
                state = collection._dragDrop
            } else {
                table.rowHeight = 54
                table.dataSource = model
                table.dragDelegate = model
                table.dropDelegate = receiver
                table.dragInteractionEnabled = true
                state = table._dragDrop
            }
            window.addSubview(list)
            list.layoutIfNeeded()
            let first = IndexPath(item: 0, section: 0)
            let cell: UIView
            if grid { cell = try #require(collection.cellForItem(at: first)) }
            else { cell = try #require(table.cellForRow(at: first)) }
            let drag = try #require(state.dragInteraction)
            let source = try #require(drag.delegate)
            let location = list.convert(cell.center, to: window)
            let session = _DragSession(interaction: drag, window: window, location: location)
            defer { session.markEnded() }
            let items = source.dragInteraction(drag, itemsForBeginning: session)
            let item = try #require(items.first)
            session.add(items, from: list)
            #expect(items.count == 1 && item._sourceIndexPath == first)
            #expect(source.dragInteraction(drag, sessionAllowsMoveOperation: session))
            #expect(!source.dragInteraction(drag, sessionIsRestrictedToDraggingApplication: session))
            let extra = source.dragInteraction(drag, itemsForAddingTo: session, withTouchAt: cell.center)
            #expect(extra.isEmpty)
            let preview = try #require(source.dragInteraction(drag, previewForLifting: item, session: session))
            let unrelated = UIDragItem(itemProvider: NSItemProvider(object: "Lake" as NSString))
            let returning = source.dragInteraction(drag, previewForCancelling: unrelated, withDefault: preview)
            #expect(returning === preview)
            let drop = _DropSession(drag: session)
            let interaction = try #require(state.dropInteraction)
            let target = try #require(interaction.delegate)
            target.dropInteraction(interaction, sessionDidEnter: drop)
            let cancelled = target.dropInteraction(interaction, sessionDidUpdate: drop)
            #expect(cancelled.operation == .cancel)
            target.dropInteraction(interaction, sessionDidExit: drop)
            target.dropInteraction(interaction, sessionDidEnd: drop)
            #expect(receiver.sizes.isEmpty && !state.hasActiveDrop)

            if grid { collection.dropDelegate = moving } else { table.dropDelegate = moving }
            let accepted = try #require(state.dropInteraction)
            let destination = try #require(accepted.delegate)
            session.windowLocation = CGPoint(x: 350, y: 315)
            destination.dropInteraction(accepted, sessionDidEnter: drop)
            let proposal = destination.dropInteraction(accepted, sessionDidUpdate: drop)
            #expect(proposal.operation == .move)
            destination.dropInteraction(accepted, performDrop: drop)
            destination.dropInteraction(accepted, sessionDidEnd: drop)
            #expect(moving.received.sources == [first])
            #expect(moving.received.sizes == [.zero])
            #expect(moving.received.destination == IndexPath(item: 3, section: 0))
            #expect(!state.hasActiveDrop)
        }
    }
}
