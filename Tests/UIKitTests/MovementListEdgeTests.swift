import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @Suite(.serialized) @MainActor struct MovementListEdgeTests {
        @MainActor private final class Board: NSObject, UICollectionViewDataSource, UICollectionViewDelegate,
            UICollectionViewDataSourcePrefetching, UITableViewDataSource {
            var sections = [[1, 2], [3, 4]]
            var requested = Set<IndexPath>()
            var cancelled = Set<IndexPath>()
            var canDeselect = false

            func numberOfSections(in collectionView: UICollectionView) -> Int { sections.count }
            func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
                sections[section].count
            }
            func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
                let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "tile", for: indexPath)
                cell.tag = sections[indexPath.section][indexPath.item]
                return cell
            }
            func collectionView(_ collectionView: UICollectionView, shouldDeselectItemAt indexPath: IndexPath) -> Bool {
                canDeselect
            }
            func collectionView(_ collectionView: UICollectionView, canMoveItemAt indexPath: IndexPath) -> Bool { true }
            func collectionView(_ collectionView: UICollectionView, moveItemAt source: IndexPath, to destination: IndexPath) {
                guard source != destination else { return }
                let value = sections[source.section].remove(at: source.item)
                sections[destination.section].insert(value, at: destination.item)
            }
            func collectionView(_ collectionView: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
                requested.formUnion(indexPaths)
            }
            func collectionView(_ collectionView: UICollectionView, cancelPrefetchingForItemsAt indexPaths: [IndexPath]) {
                cancelled.formUnion(indexPaths)
            }
            func numberOfSections(in tableView: UITableView) -> Int { sections.count }
            func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].count }
            func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
                let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
                cell.tag = sections[indexPath.section][indexPath.row]
                return cell
            }
        }

        private func grid(_ model: Board) -> UICollectionView {
            let layout = UICollectionViewFlowLayout()
            layout.itemSize = CGSize(width: 260, height: 40)
            let list = UICollectionView(frame: CGRect(x: 0, y: 0, width: 280, height: 300), collectionViewLayout: layout)
            list.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "tile")
            list.dataSource = model
            list.delegate = model
            return list
        }

        @Test func longPressCarriesSelectionAcrossSectionsAndHonorsDeselectionVeto() throws {
            useTestFonts()
            let board = Board()
            let list = grid(board)
            let window = UIWindow(frame: list.frame)
            window.isHidden = false
            defer { window.isHidden = true }
            window.addSubview(list)
            window.layoutIfNeeded()
            let from = IndexPath(item: 0, section: 0)
            let to = IndexPath(item: 1, section: 1)
            list.allowsMultipleSelection = true
            list._userSelect(from)
            list._userSelect(from)
            #expect(list.indexPathsForSelectedItems == [from])
            list._installReorderGesture(true)
            defer { list._installReorderGesture(false) }
            let gesture = try #require(list._reorderGesture)
            let source = try #require(list.cellForItem(at: from))
            let target = try #require(list.cellForItem(at: to))
            let touch = UITouch(id: ScrollTouchDriver.newID())
            touch.window = window
            touch.view = source
            touch._location = list.convert(source.center, to: window)
            gesture._lastTouches = [touch]
            gesture.state = .began
            defer { if list._movement != nil { list.cancelInteractiveMovement() } }
            #expect(list._movement?.original == from)
            touch._location = list.convert(target.center, to: window)
            gesture.state = .changed
            #expect(list.numberOfItems(inSection: 0) == 1 && list.numberOfItems(inSection: 1) == 3)
            #expect(list.indexPathsForSelectedItems == [to])
            gesture.state = .ended
            #expect(board.sections == [[2], [3, 1, 4]])
            #expect(list.cellForItem(at: to)?.tag == 1)
            board.canDeselect = true
            list._userSelect(to)
            #expect(list.indexPathsForSelectedItems?.isEmpty ?? true)
        }

        @Test func switchingLayoutsPreservesTheSelectedTileAndCompletesEachTransitionOnce() async {
            let board = Board()
            let list = grid(board)
            let window = UIWindow(frame: list.frame)
            window.isHidden = false
            defer { window.isHidden = true }
            window.addSubview(list)
            window.layoutIfNeeded()
            let index = IndexPath(item: 1, section: 0)
            list.selectItem(at: index, animated: false, scrollPosition: [])
            let original = list.collectionViewLayout
            let tiles = UICollectionViewFlowLayout()
            tiles.itemSize = CGSize(width: 100, height: 40)
            var callbacks = [Bool]()
            UIView.performWithoutAnimation {
                list.setCollectionViewLayout(tiles, animated: true) { callbacks.append($0) }
                list.layoutIfNeeded()
            }
            await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
            #expect(callbacks == [true])
            #expect(list.cellForItem(at: index)?.frame.width == 100)
            list.setCollectionViewLayout(original, animated: false) { callbacks.append($0) }
            list.layoutIfNeeded()
            await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
            #expect(callbacks == [true, true])
            #expect(list.cellForItem(at: index)?.frame.width == 260)
            #expect(list.indexPathsForSelectedItems == [index])
        }

        @Test func jumpingPastAWholePrefetchWindowCancelsStaleRequests() {
            let board = Board()
            board.sections = [Array(1...100)]
            let list = grid(board)
            list.prefetchDataSource = board
            list.layoutIfNeeded()
            let initial = board.requested
            #expect(!initial.isEmpty)
            list.contentOffset = CGPoint(x: 0, y: 1300)
            list.layoutIfNeeded()
            #expect(initial.isSubset(of: board.cancelled))
            #expect(!board.requested.subtracting(initial).isEmpty)
            #expect(board.cancelled.isDisjoint(with: list.indexPathsForVisibleItems))
        }

        @Test func batchInsertionsInTwoSectionsCompleteAfterBothListsUpdate() async {
            useTestFonts()
            let board = Board()
            let table = UITableView(frame: CGRect(x: 0, y: 0, width: 280, height: 500), style: .plain)
            table.dataSource = board
            let list = grid(board)
            table.layoutIfNeeded()
            list.layoutIfNeeded()
            var completions: [String] = []
            table.performBatchUpdates({
                board.sections.insert([8], at: 0)
                board.sections.insert([9], at: 2)
                table.insertSections(IndexSet([0, 2]), with: .none)
            }, completion: { if $0 { completions.append("rows") } })
            list.performBatchUpdates({
                list.insertSections(IndexSet([0, 2]))
            }, completion: { if $0 { completions.append("tiles") } })
            #expect(completions.isEmpty)
            await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
            #expect(completions == ["rows", "tiles"])
            #expect(table.numberOfSections == 4 && list.numberOfSections == 4)
            for section in 0..<4 {
                #expect(table.numberOfRows(inSection: section) == list.numberOfItems(inSection: section))
            }
        }
    }
}
