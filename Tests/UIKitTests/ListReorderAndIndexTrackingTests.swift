import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ListReorderAndIndexTrackingTests {
        @Test func grabbingAListRowClosesActionsAndLocksTheDragToItsColumn() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 600))
            window.isHidden = false
            defer { window.isHidden = true }
            let model = ListGridModel([5])
            var actionInvoked = false
            var config = UICollectionLayoutListConfiguration(appearance: .plain)
            config.trailingSwipeActionsConfigurationProvider = { _ in
                UISwipeActionsConfiguration(actions: [
                    UIContextualAction(style: .normal, title: "Pin") { _, _, done in
                        actionInvoked = true
                        done(true)
                    }
                ])
            }
            let layout = UICollectionViewCompositionalLayout.list(using: config)
            let grid = UICollectionView(frame: window.bounds, collectionViewLayout: layout)
            grid.register(UICollectionViewListCell.self, forCellWithReuseIdentifier: "cell")
            grid.dataSource = model
            grid.delegate = model
            window.addSubview(grid)
            window.layoutIfNeeded()
            let start = IndexPath(item: 0, section: 0)
            let next = IndexPath(item: 1, section: 0)
            let cell = try #require(grid.cellForItem(at: start) as? UICollectionViewListCell)
            let target = try #require(grid.cellForItem(at: next))
            let center = target.center
            #expect(grid._cellCount.visible == 5)
            cell._revealTrailingSwipeActions()
            #expect(grid._swipeController.isOpen)
            grid._beginListReorder(at: next, touch: CGPoint(x: center.x + 110, y: center.y + 8))
            #expect(!grid._swipeController.isOpen)
            let finger = CGPoint(x: center.x - 30, y: center.y + 68)
            let projected = grid._reorderTarget(for: finger)
            #expect(projected == CGPoint(x: center.x, y: center.y + 60))
            grid.updateInteractiveMovementTargetPosition(projected)
            grid.cancelInteractiveMovement()
            #expect(grid._reorderTarget(for: finger) == finger)
            #expect(model.moves.isEmpty && !actionInvoked)
            model.counts = [1]
            grid.reloadData()
            window.layoutIfNeeded()
            #expect(grid._cellCount.visible == 1)
        }

        private final class IndexSource: NSObject, UITableViewDataSource {
            var selections: [String] = []
            func numberOfSections(in tableView: UITableView) -> Int { 3 }
            func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 8 }
            func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
                UITableViewCell(style: .default, reuseIdentifier: nil)
            }
            func tableView(_ tableView: UITableView, sectionForSectionIndexTitle title: String, at index: Int) -> Int {
                selections.append(title)
                return index
            }
        }

        @Test func indexTrackingClampsBeyondTheEndsAndCancelsItsHighlight() {
            useTestFonts()
            let table = UITableView(frame: CGRect(x: 0, y: 0, width: 280, height: 180), style: .plain)
            let source = IndexSource()
            table.dataSource = source
            table.reloadData()
            table.layoutIfNeeded()
            let index = _UITableViewIndexView(table: table)
            index.frame = CGRect(x: 0, y: 0, width: 20, height: 90)
            index.normalBackground = .white
            index.trackingBackground = .blue
            index.titles = ["A", "B", "C"]
            index.layoutIfNeeded()
            let touch = UITouch()
            touch._location = CGPoint(x: 10, y: -40)
            #expect(index.beginTracking(touch, with: nil))
            #expect(index.backgroundColor == .blue)
            touch._location = CGPoint(x: 10, y: 110)
            #expect(index.continueTracking(touch, with: nil))
            #expect(index.continueTracking(touch, with: nil))
            #expect(source.selections == ["A", "C"])
            #expect(table.contentOffset.y > 0)
            index.cancelTracking(with: nil)
            #expect(index.backgroundColor == .white)
        }
    }
}
