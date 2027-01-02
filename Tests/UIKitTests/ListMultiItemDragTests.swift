import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ListMultiItemDragTests {
        private final class Source: NSObject, UITableViewDataSource, UITableViewDragDelegate, UICollectionViewDragDelegate {
            func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 3 }
            func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
                let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
                cell.textLabel?.text = "Stop \(indexPath.row)"
                return cell
            }
            private func items(at path: IndexPath) -> [UIDragItem] {
                let item = UIDragItem(itemProvider: NSItemProvider(object: "Stop \(path.item)" as NSString))
                item.localObject = path
                return [item]
            }
            func tableView(_ tableView: UITableView, itemsForBeginning session: any UIDragSession, at indexPath: IndexPath) -> [UIDragItem] {
                items(at: indexPath)
            }
            func tableView(_ tableView: UITableView, itemsForAddingTo session: any UIDragSession, at indexPath: IndexPath,
                           point: CGPoint) -> [UIDragItem] { items(at: indexPath) }
            func tableView(_ tableView: UITableView, dragSessionIsRestrictedToDraggingApplication session: any UIDragSession) -> Bool { true }
            func tableView(_ tableView: UITableView, dragSessionAllowsMoveOperation session: any UIDragSession) -> Bool { false }
            func collectionView(_ collectionView: UICollectionView, itemsForBeginning session: any UIDragSession,
                                at indexPath: IndexPath) -> [UIDragItem] { items(at: indexPath) }
            func collectionView(_ collectionView: UICollectionView, itemsForAddingTo session: any UIDragSession, at indexPath: IndexPath,
                                point: CGPoint) -> [UIDragItem] { items(at: indexPath) }
            func collectionView(_ collectionView: UICollectionView, dragSessionIsRestrictedToDraggingApplication session: any UIDragSession) -> Bool { true }
            func collectionView(_ collectionView: UICollectionView, dragSessionAllowsMoveOperation session: any UIDragSession) -> Bool { false }
        }

        @Test(arguments: [false, true])
        func secondFingerAddsAnItemAndCancelRestoresTheOriginalSource(useGrid: Bool) throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 420))
            window.isHidden = false
            let source = Source()
            let model = ListGridModel([3])
            let flow = UICollectionViewFlowLayout()
            flow.itemSize = CGSize(width: 90, height: 60)
            let grid = UICollectionView(frame: window.bounds, collectionViewLayout: flow)
            let table = UITableView(frame: window.bounds, style: .plain)
            let list: UIView = useGrid ? grid : table
            let state: _ListDragDropState
            if useGrid {
                grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
                grid.dataSource = model
                grid.dragDelegate = source
                grid.dragInteractionEnabled = true
                state = grid._dragDrop
            } else {
                table.dataSource = source
                table.rowHeight = 55
                table.dragDelegate = source
                table.dragInteractionEnabled = true
                state = table._dragDrop
            }
            window.addSubview(list)
            window.layoutIfNeeded()
            let drag = try #require(state.dragInteraction)
            defer {
                if drag._session != nil { drag._lift.state = .cancelled }
                window.isHidden = true
            }
            func cell(_ index: Int) throws -> UIView {
                let path = IndexPath(item: index, section: 0)
                if useGrid { return try #require(grid.cellForItem(at: path)) }
                return try #require(table.cellForRow(at: path))
            }
            func touch(_ id: Int, over cell: UIView) -> UITouch {
                let touch = UITouch(id: id)
                touch.view = cell
                touch.window = window
                touch._location = cell.convert(CGPoint(x: cell.bounds.midX, y: cell.bounds.midY), to: window)
                return touch
            }
            let first = try cell(0), second = try cell(1)
            first.alpha = 0.8
            let restingAlpha = first.alpha
            let finger = touch(1, over: first)
            drag._lift._lastTouches = [finger]
            drag._lift.state = .began
            let session = try #require(drag._session)
            #expect(state.hasActiveDrag)
            finger._location.y += 30
            drag._lift.state = .changed
            #expect(first.alpha == 0 && session.didBegin)
            let drop = session.dropSession
            #expect(!drop.allowsMoveOperation && drop.isRestrictedToDraggingApplication)
            let item = try #require(session.items.first)
            let type = try #require(item.itemProvider.registeredTypeIdentifiers.first)
            #expect(drop.hasItemsConforming(toTypeIdentifiers: [type]))
            #expect(!drop.hasItemsConforming(toTypeIdentifiers: ["example.unknown"]))
            let replacement = UIView(frame: CGRect(x: 0, y: 0, width: 70, height: 46))
            item.previewProvider = { UIDragPreview(view: replacement) }
            let preview = try #require(session.overlay.view(for: item))
            #expect(preview.bounds.size == replacement.bounds.size)
            drag._addTap._lastTouches = [touch(2, over: second)]
            drag._addTap.state = .ended
            #expect(session.items.compactMap { $0.localObject as? IndexPath } == [IndexPath(item: 0, section: 0), IndexPath(item: 1, section: 0)])
            #expect(session.overlay.badgeText?.contains("2") == true)
            #expect(!session.overlay.badgeView.isHidden)
            state.showSource(first)
            #expect(first.alpha == restingAlpha)
            state.hideSource(first)
            state.hideSource(first)
            drag._lift.state = .cancelled
            #expect(first.alpha == restingAlpha && !state.hasActiveDrag)
            #expect(session.isEnded && session.items.allSatisfy { $0._session == nil })
        }
    }
}
