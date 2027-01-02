import Foundation
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct ListDeletionAnimationTests {
        @Test func deletingTheFirstSectionAndFirstRowLeavesSurvivorsVisibleAfterTheFade() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 620))
            window.isHidden = false
            let enabled = UIView.areAnimationsEnabled
            UIView.setAnimationsEnabled(true)
            defer {
                window.isHidden = true
                UIView.setAnimationsEnabled(enabled)
            }
            let rows = EditableTableModel(["First", "Second", "Last"])
            let tiles = ListGridModel([1, 2])
            defer { withExtendedLifetime((rows, tiles)) {} }
            let table = UITableView(frame: CGRect(x: 0, y: 0, width: 360, height: 240), style: .plain)
            table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
            table.rowHeight = 50
            table.dataSource = rows
            let layout = UICollectionViewFlowLayout()
            layout.itemSize = CGSize(width: 110, height: 60)
            let grid = UICollectionView(frame: CGRect(x: 0, y: 260, width: 360, height: 300), collectionViewLayout: layout)
            grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            grid.dataSource = tiles
            window.addSubview(table)
            window.addSubview(grid)
            window.layoutIfNeeded()
            let first = IndexPath(item: 0, section: 0)
            let removedRow = try #require(table.cellForRow(at: first))
            let removedTile = try #require(grid.cellForItem(at: first))
            let row = try #require(table.cellForRow(at: IndexPath(row: 1, section: 0)))
            let tile = try #require(grid.cellForItem(at: IndexPath(item: 0, section: 1)))
            rows.items.removeFirst()
            table.deleteRows(at: [first], with: .fade)
            grid.performBatchUpdates {
                tiles.counts.removeFirst()
                grid.deleteSections(IndexSet(integer: 0))
            }
            window.layoutIfNeeded()
            CALayer._advanceAnimations(to: CACurrentMediaTime() + 1)
            CATransaction._runCompletions()
            #expect(table.cellForRow(at: first) === row)
            #expect(grid.cellForItem(at: first) === tile)
            #expect(table.visibleCells.count == 2 && grid.visibleCells.count == 2)
            #expect(removedRow.superview == nil && removedTile.superview == nil)
            #expect(removedRow.alpha == 1 && removedTile.alpha == 1)
        }
    }
}
