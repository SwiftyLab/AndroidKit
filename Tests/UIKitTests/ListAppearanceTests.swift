import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
@MainActor @Suite struct ListAppearanceTests {
    @Test func expandedOutlineChevronsKeepTheirSize() {
        useTestFonts()
        let folders: [(String, [String])] = [("Library", ["a", "b"]), ("Playlists", ["c", "d"]), ("Devices", ["e"])]
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        let layout = UICollectionViewCompositionalLayout.list(using: UICollectionLayoutListConfiguration(appearance: .sidebar))
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), collectionViewLayout: layout)
        window.addSubview(cv)
        let header = UICollectionView.CellRegistration<UICollectionViewListCell, String> { cell, _, title in
            var content = UIListContentConfiguration.sidebarHeader()
            content.text = title
            cell.contentConfiguration = content
            cell.accessories = [.outlineDisclosure()]
        }
        let row = UICollectionView.CellRegistration<UICollectionViewListCell, String> { cell, _, title in
            var content = UIListContentConfiguration.sidebarCell()
            content.text = title
            cell.contentConfiguration = content
        }
        let ds = UICollectionViewDiffableDataSource<String, String>(collectionView: cv) { cv, ip, item in
            folders.contains { $0.0 == item } ? cv.dequeueConfiguredReusableCell(using: header, for: ip, item: item)
                : cv.dequeueConfiguredReusableCell(using: row, for: ip, item: item)
        }
        for (title, items) in folders {
            var section = NSDiffableDataSourceSectionSnapshot<String>()
            section.append([title])
            section.append(items, to: title)
            if title != "Devices" { section.expand([title]) }
            ds.apply(section, to: title, animatingDifferences: false)
        }
        window.layoutIfNeeded()
        // Lay out again, as scrolling and updates do: the rotated chevron of an expanded header keeps its size.
        for _ in 0..<3 { cv.visibleCells.forEach { $0.setNeedsLayout() }; window.layoutIfNeeded() }
        for s in 0..<3 {
            let cell = cv.cellForItem(at: IndexPath(item: 0, section: s)) as! UICollectionViewListCell
            let chevron = cell.subviews.compactMap { $0 as? _UICellAccessoryView }.first!
            #expect(chevron.bounds.size == CGSize(width: 22, height: 44))
            #expect(abs(chevron.center.x - 357) < 0.5 && abs(chevron.center.y - 22) < 0.5)
            #expect(chevron.isExpanded == (s != 2))
            #expect(!chevron.isHidden && chevron.alpha == 1)
        }
    }

    @Test func swipedInsetRowStaysInsideItsSection() {
        final class M: NSObject, UITableViewDataSource {
            var rows = 3
            func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows }
            func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
                tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
            }
            func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
                guard editingStyle == .delete else { return }
                rows -= 1
                tableView.deleteRows(at: [indexPath], with: .automatic)
            }
        }
        useTestFonts()
        let model = M()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), style: .insetGrouped)
        table.rowHeight = 44
        table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        table.dataSource = model
        window.addSubview(table)
        window.layoutIfNeeded()
        let row = table.rectForRow(at: IndexPath(row: 1, section: 0))
        #expect(table.cellForRow(at: IndexPath(row: 1, section: 0))?.frame.minX == 16)
        let driver = ScrollTouchDriver(window: window)
        _ = driver.drag(from: CGPoint(x: 300, y: row.midY), to: CGPoint(x: 150, y: row.midY), duration: 0.3)
        driver.run(table, for: 0.6)
        let cell = table.cellForRow(at: IndexPath(row: 1, section: 0))!
        #expect(cell.frame.minX < 0)
        // The margin beside the row is covered in the table's background, above the cell.
        let covers = table.subviews.filter { !($0 is UITableViewCell) && $0.frame.height < 50 && abs($0.frame.midY - row.midY) < 0.5
            && ($0.frame.minX == 0 && $0.frame.maxX == 16 || $0.frame.minX == 384 && $0.frame.maxX == 400) }
        #expect(covers.count == 2)
        let order = table.subviews
        #expect(covers.allSatisfy { c in order.firstIndex { $0 === c }! > order.firstIndex { $0 === cell }! })
        // Deleting through the action leaves nothing behind.
        table._swipeController.close(animated: false)
        #expect(table.subviews.filter { covers.contains($0) }.isEmpty)
    }

    @Test func multipleSelectionDuringEditing() {
        let model = ListGridModel([4])
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        let layout = UICollectionViewCompositionalLayout.list(using: UICollectionLayoutListConfiguration(appearance: .plain))
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), collectionViewLayout: layout)
        cv.register(UICollectionViewListCell.self, forCellWithReuseIdentifier: "cell")
        cv.dataSource = model
        cv.allowsMultipleSelectionDuringEditing = true
        window.addSubview(cv)
        window.layoutIfNeeded()
        let driver = ScrollTouchDriver(window: window)
        driver.tap(CGPoint(x: 200, y: 22))
        driver.tap(CGPoint(x: 200, y: 66))
        #expect(cv.indexPathsForSelectedItems == [IndexPath(item: 1, section: 0)])
        cv.isEditing = true
        driver.tap(CGPoint(x: 200, y: 22))
        driver.tap(CGPoint(x: 200, y: 110))
        #expect(cv.indexPathsForSelectedItems?.sorted() == [IndexPath(item: 0, section: 0), IndexPath(item: 1, section: 0), IndexPath(item: 2, section: 0)])
        // A second tap deselects.
        driver.tap(CGPoint(x: 200, y: 22))
        #expect(cv.indexPathsForSelectedItems?.sorted() == [IndexPath(item: 1, section: 0), IndexPath(item: 2, section: 0)])
        // Without the option, editing takes no selection.
        cv.allowsMultipleSelectionDuringEditing = false
        driver.tap(CGPoint(x: 200, y: 22))
        #expect(cv.indexPathsForSelectedItems?.count == 2)
    }
}
}
