import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
@MainActor @Suite struct DiffableDataSourceTests {
    @Test func snapshotEditing() {
        var s = NSDiffableDataSourceSnapshot<String, Int>()
        s.appendSections(["a", "b"])
        s.appendItems([1, 2, 3], toSection: "a")
        s.appendItems([10, 11])
        #expect(s.numberOfSections == 2 && s.numberOfItems == 5)
        #expect(s.itemIdentifiers(inSection: "b") == [10, 11])
        s.insertItems([0], beforeItem: 1)
        s.insertItems([4], afterItem: 3)
        #expect(s.itemIdentifiers(inSection: "a") == [0, 1, 2, 3, 4])
        s.deleteItems([2, 10])
        s.moveItem(11, beforeItem: 0)
        #expect(s.itemIdentifiers == [11, 0, 1, 3, 4])
        #expect(s.sectionIdentifier(containingItem: 11) == "a")
        #expect(s.indexOfItem(3) == 3)
        s.insertSections(["z"], beforeSection: "a")
        #expect(s.sectionIdentifiers == ["z", "a", "b"])
        s.deleteSections(["b"])
        s.reloadItems([1])
        #expect(s.reloadedItemIdentifiers == [1])
        s.deleteAllItems()
        #expect(s.numberOfItems == 0 && s.numberOfSections == 0)
    }

    @Test func tableDataSourceAppliesDifferences() {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), style: .plain)
        table.rowHeight = 44
        table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        window.addSubview(table)
        let ds = UITableViewDiffableDataSource<Int, String>(tableView: table) { table, ip, item in
            let cell = table.dequeueReusableCell(withIdentifier: "cell", for: ip)
            cell.textLabel?.text = item
            return cell
        }
        #expect(table.dataSource === ds)
        var s = NSDiffableDataSourceSnapshot<Int, String>()
        s.appendSections([0])
        s.appendItems(["a", "b", "c"])
        ds.apply(s, animatingDifferences: false)
        window.layoutIfNeeded()
        #expect(table.visibleCells.map { $0.textLabel?.text } == ["a", "b", "c"])
        let cellB = table.cellForRow(at: IndexPath(row: 1, section: 0))

        var next = ds.snapshot()
        next.insertItems(["x"], beforeItem: "a")
        next.deleteItems(["c"])
        next.appendSections([1])
        next.appendItems(["y"], toSection: 1)
        ds.apply(next)
        window.layoutIfNeeded()
        #expect(table.numberOfSections == 2)
        #expect(table.visibleCells.map { $0.textLabel?.text } == ["x", "a", "b", "y"])
        // Items that stayed keep their cells.
        #expect(table.cellForRow(at: IndexPath(row: 2, section: 0)) === cellB)
        #expect(ds.itemIdentifier(for: IndexPath(row: 0, section: 1)) == "y")
        #expect(ds.indexPath(for: "b") == IndexPath(row: 2, section: 0))
        #expect(ds.sectionIdentifier(for: 1) == 1)
        #expect(ds.snapshot().itemIdentifiers == ["x", "a", "b", "y"])

        var reloaded = ds.snapshot()
        reloaded.reloadItems(["b"])
        ds.apply(reloaded)
        window.layoutIfNeeded()
        #expect(table.cellForRow(at: IndexPath(row: 2, section: 0))?.textLabel?.text == "b")
    }

    @Test func tableDataSourceMovesItemsAndSections() {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), style: .plain)
        table.rowHeight = 44
        table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        window.addSubview(table)
        let ds = UITableViewDiffableDataSource<String, String>(tableView: table) { table, ip, item in
            let cell = table.dequeueReusableCell(withIdentifier: "cell", for: ip)
            cell.textLabel?.text = item
            return cell
        }
        var s = NSDiffableDataSourceSnapshot<String, String>()
        s.appendSections(["one", "two", "three"])
        s.appendItems(["a", "b", "c"], toSection: "one")
        s.appendItems(["d", "e"], toSection: "two")
        s.appendItems(["f"], toSection: "three")
        ds.apply(s, animatingDifferences: false)
        window.layoutIfNeeded()

        var next = ds.snapshot()
        next.deleteSections(["one"])
        next.moveItem("e", beforeItem: "d")
        next.appendItems(["a"], toSection: "three")
        next.moveSection("three", beforeSection: "two")
        ds.apply(next)
        window.layoutIfNeeded()
        #expect(table.numberOfSections == 2)
        #expect(table.numberOfRows(inSection: 0) == 2 && table.numberOfRows(inSection: 1) == 2)
        #expect(table.visibleCells.map { $0.textLabel?.text } == ["f", "a", "e", "d"])
        #expect(table.visibleCells.count == 4)
        #expect(ds.indexPath(for: "d") == IndexPath(row: 1, section: 1))

        // Many reloads in a large snapshot.
        var big = NSDiffableDataSourceSnapshot<String, String>()
        big.appendSections(["all"])
        big.appendItems((0..<5000).map(String.init))
        ds.apply(big, animatingDifferences: false)
        var reload = ds.snapshot()
        reload.reconfigureItems((0..<5000).map(String.init))
        ds.apply(reload, animatingDifferences: false)
        window.layoutIfNeeded()
        #expect(table.visibleCells.first?.textLabel?.text == "0")
    }

    @Test func collectionDataSourceAndRegistrations() {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        let layout = UICollectionViewFlowLayout()
        layout.itemSize = CGSize(width: 100, height: 100)
        layout.headerReferenceSize = CGSize(width: 0, height: 30)
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), collectionViewLayout: layout)
        window.addSubview(cv)
        var configured: [Int] = []
        let registration = UICollectionView.CellRegistration<UICollectionViewCell, Int> { cell, _, item in
            configured.append(item)
            cell.tag = item
        }
        let header = UICollectionView.SupplementaryRegistration<UICollectionReusableView>(elementKind: UICollectionView.elementKindSectionHeader) {
            view, _, ip in view.tag = 100 + ip.section
        }
        let ds = UICollectionViewDiffableDataSource<String, Int>(collectionView: cv) { cv, ip, item in
            cv.dequeueConfiguredReusableCell(using: registration, for: ip, item: item)
        }
        ds.supplementaryViewProvider = { cv, _, ip in cv.dequeueConfiguredReusableSupplementary(using: header, for: ip) }
        var s = NSDiffableDataSourceSnapshot<String, Int>()
        s.appendSections(["one", "two"])
        s.appendItems([1, 2, 3], toSection: "one")
        s.appendItems([4], toSection: "two")
        ds.apply(s, animatingDifferences: false)
        window.layoutIfNeeded()
        #expect(Set(configured) == [1, 2, 3, 4])
        #expect(cv.cellForItem(at: IndexPath(item: 0, section: 1))?.tag == 4)
        #expect(cv.supplementaryView(forElementKind: UICollectionView.elementKindSectionHeader, at: IndexPath(item: 0, section: 1))?.tag == 101)

        var next = ds.snapshot()
        next.deleteItems([1])
        next.moveItem(4, afterItem: 3)
        ds.apply(next)
        window.layoutIfNeeded()
        #expect(cv.numberOfItems(inSection: 0) == 3 && cv.numberOfItems(inSection: 1) == 0)
        #expect(cv.indexPathsForVisibleItems.map { cv.cellForItem(at: $0)!.tag } == [2, 3, 4])
    }
}
}
