import Testing
import UIKitPlatform
@testable import UIKit

@MainActor private final class SectionedModel: NSObject, UITableViewDataSource, UITableViewDelegate {
    var sections: [[String]]
    var log: [String] = []
    var movable = true
    init(_ sections: [[String]]) { self.sections = sections }
    func numberOfSections(in tableView: UITableView) -> Int { sections.count }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].count }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        cell.textLabel?.text = sections[indexPath.section][indexPath.row]
        return cell
    }
    func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete else { return }
        log.append("commit \(indexPath.section)-\(indexPath.row)")
        sections[indexPath.section].remove(at: indexPath.row)
        tableView.deleteRows(at: [indexPath], with: .automatic)
    }
    func tableView(_ tableView: UITableView, moveRowAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
        let item = sections[sourceIndexPath.section].remove(at: sourceIndexPath.row)
        sections[destinationIndexPath.section].insert(item, at: destinationIndexPath.row)
        if sourceIndexPath != destinationIndexPath { log.append("move \(sourceIndexPath.section)-\(sourceIndexPath.row)>\(destinationIndexPath.section)-\(destinationIndexPath.row)") }
    }
    func tableView(_ tableView: UITableView, willBeginEditingRowAt indexPath: IndexPath) { log.append("willBegin \(indexPath.row)") }
    func tableView(_ tableView: UITableView, didEndEditingRowAt indexPath: IndexPath?) { log.append("didEnd") }
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) { log.append("select \(indexPath.section)-\(indexPath.row)") }
}

@MainActor private func makeSectioned(_ model: SectionedModel, style: UITableView.Style = .plain) -> (UIWindow, UITableView, ScrollTouchDriver) {
    useTestFonts()
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), style: style)
    table.rowHeight = 44
    table.sectionHeaderHeight = 0
    table.sectionFooterHeight = 0
    table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
    table.dataSource = model
    table.delegate = model
    window.addSubview(table)
    window.layoutIfNeeded()
    return (window, table, ScrollTouchDriver(window: window))
}

extension SharedStateTests {
@MainActor @Suite struct ListEditingTests {
    @Test func swipeDeleteInSecondSectionCommitsThatRow() {
        let model = SectionedModel([["a", "b"], ["c", "d", "e"]])
        let (window, table, driver) = makeSectioned(model)
        let y = table.rectForRow(at: IndexPath(row: 1, section: 1)).midY
        _ = driver.drag(from: CGPoint(x: 300, y: y), to: CGPoint(x: 150, y: y), duration: 0.3)
        driver.run(table, for: 0.6)
        #expect(model.log == ["willBegin 1"])
        #expect(table.contentOffset.y == 0)
        // A tap elsewhere closes the row without selecting.
        driver.tap(CGPoint(x: 100, y: 22))
        driver.run(table, for: 0.6)
        #expect(model.log == ["willBegin 1", "didEnd"])
        #expect(!table._swipeController.isOpen)
        // Swipe again and tap Delete.
        _ = driver.drag(from: CGPoint(x: 300, y: y), to: CGPoint(x: 150, y: y), duration: 0.3)
        driver.run(table, for: 0.6)
        driver.tap(CGPoint(x: 380, y: y))
        driver.run(table, for: 0.6)
        window.layoutIfNeeded()
        #expect(model.sections == [["a", "b"], ["c", "e"]])
        #expect(model.log.contains("commit 1-1"))
        #expect(table.visibleCells.count == 4)
        #expect(table.visibleCells.allSatisfy { $0.frame.minX == 0 && $0.alpha == 1 })
        // Rows select normally afterwards.
        driver.tap(CGPoint(x: 100, y: 22))
        #expect(model.log.last == "select 0-0")
    }

    @Test func fullSwipePerformsFirstAction() {
        final class M: NSObject, UITableViewDataSource, UITableViewDelegate {
            var performed: [String] = []
            func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 3 }
            func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
                tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
            }
            func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
                let a = UIContextualAction(style: .destructive, title: "Delete") { [weak self] _, _, done in self?.performed.append("delete"); done(false) }
                let b = UIContextualAction(style: .normal, title: "More") { [weak self] _, _, done in self?.performed.append("more"); done(true) }
                return UISwipeActionsConfiguration(actions: [a, b])
            }
            func tableView(_ tableView: UITableView, leadingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
                let a = UIContextualAction(style: .normal, title: "Pin") { [weak self] _, _, done in self?.performed.append("pin"); done(true) }
                let c = UISwipeActionsConfiguration(actions: [a])
                c.performsFirstActionWithFullSwipe = false
                return c
            }
        }
        useTestFonts()
        let model = M()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), style: .plain)
        table.rowHeight = 44
        table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        table.dataSource = model
        table.delegate = model
        window.addSubview(table)
        window.layoutIfNeeded()
        let driver = ScrollTouchDriver(window: window)
        _ = driver.drag(from: CGPoint(x: 380, y: 22), to: CGPoint(x: 30, y: 22), steps: 20, duration: 0.4)
        driver.run(table, for: 0.8)
        #expect(model.performed == ["delete"])
        #expect(!table._swipeController.isOpen)
        window.layoutIfNeeded()
        #expect(table.cellForRow(at: IndexPath(row: 0, section: 0))?.frame.minX == 0)
        // Leading: a long swipe only opens it.
        _ = driver.drag(from: CGPoint(x: 20, y: 66), to: CGPoint(x: 380, y: 66), steps: 20, duration: 0.4)
        driver.run(table, for: 0.8)
        #expect(model.performed == ["delete"])
        #expect(table._swipeController.isOpen)
        // The second trailing button.
        table._swipeController.close(animated: false)
        _ = driver.drag(from: CGPoint(x: 380, y: 110), to: CGPoint(x: 200, y: 110), steps: 20, duration: 0.4)
        driver.run(table, for: 0.8)
        let cell = table.cellForRow(at: IndexPath(row: 2, section: 0))!
        #expect(cell.frame.minX < -140)
        driver.tap(CGPoint(x: 400 + cell.frame.minX + 30, y: 110))
        driver.run(table, for: 0.8)
        #expect(model.performed == ["delete", "more"])
    }

    @Test func reorderAcrossSectionsAndScrolledNewCellsGetControls() {
        let model = SectionedModel([["a", "b"], ["c", "d", "e"]])
        let (window, table, driver) = makeSectioned(model)
        table.setEditing(true, animated: false)
        window.layoutIfNeeded()
        #expect(table.visibleCells.allSatisfy { $0.isEditing && $0._canMove })
        // Drag "a" (row 0) down to the fourth slot (section 1, row 1).
        _ = driver.drag(from: CGPoint(x: 380, y: 22), to: CGPoint(x: 380, y: 22 + 44 * 3), steps: 30, duration: 0.6)
        driver.run(table, for: 0.6)
        window.layoutIfNeeded()
        #expect(model.sections.flatMap { $0 } == ["b", "c", "d", "a", "e"])
        #expect(model.log.filter { $0.hasPrefix("move") }.count == 1)
        // Every cell is back at its row.
        for cell in table.visibleCells {
            let ip = table.indexPath(for: cell)!
            #expect(abs(cell.frame.minY - table.rectForRow(at: ip).minY) < 0.5)
            #expect(cell.textLabel?.text == model.sections[ip.section][ip.row])
        }
        table.reloadData()
        window.layoutIfNeeded()
        #expect(table.visibleCells.count == 5 && table.visibleCells.allSatisfy { $0.isEditing })
        // No selection while editing by default.
        driver.tap(CGPoint(x: 150, y: 22))
        #expect(!model.log.contains { $0.hasPrefix("select") })
        table.setEditing(false, animated: false)
        #expect(table.visibleCells.allSatisfy { !$0.isEditing })
    }

    @Test func animatedBatchUpdatesKeepCellsConsistent() {
        let model = SectionedModel([["a", "b", "c", "d"]])
        let (window, table, driver) = makeSectioned(model)
        model.sections[0] = ["b", "x", "c", "d", "y"]
        table.performBatchUpdates({
            table.deleteRows(at: [IndexPath(row: 0, section: 0)], with: .fade)
            table.insertRows(at: [IndexPath(row: 1, section: 0), IndexPath(row: 4, section: 0)], with: .automatic)
        })
        window.layoutIfNeeded()
        driver.run(table, for: 0.6)
        window.layoutIfNeeded()
        #expect(table.visibleCells.count == 5)
        let texts = (0..<5).map { table.cellForRow(at: IndexPath(row: $0, section: 0))?.textLabel?.text }
        #expect(texts == ["b", "x", "c", "d", "y"])
        #expect(table.visibleCells.allSatisfy { $0.alpha == 1 })
        // Deleted rows have faded out (they're queued again when the animation completes).
        #expect(table.subviews.filter { $0 is UITableViewCell && !$0.isHidden && $0.alpha > 0 }.count == 5)
    }

    @Test func diffableTableAnimatedApplyTwice() {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), style: .insetGrouped)
        table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        window.addSubview(table)
        let ds = UITableViewDiffableDataSource<Int, String>(tableView: table) { t, ip, item in
            let c = t.dequeueReusableCell(withIdentifier: "cell", for: ip)
            c.textLabel?.text = item
            return c
        }
        var s = NSDiffableDataSourceSnapshot<Int, String>()
        s.appendSections([0])
        s.appendItems(["a", "b", "c"])
        ds.apply(s, animatingDifferences: false)
        window.layoutIfNeeded()
        s.deleteItems(["b"])
        s.insertItems(["z"], beforeItem: "a")
        ds.apply(s, animatingDifferences: true)
        s.moveItem("c", beforeItem: "z")
        s.appendSections([1])
        s.appendItems(["q"], toSection: 1)
        ds.apply(s, animatingDifferences: true)
        window.layoutIfNeeded()
        let driver = ScrollTouchDriver(window: window)
        driver.run(table, for: 0.6)
        window.layoutIfNeeded()
        #expect(table.numberOfSections == 2)
        #expect((0..<3).map { table.cellForRow(at: IndexPath(row: $0, section: 0))?.textLabel?.text } == ["c", "z", "a"])
        #expect(table.subviews.filter { $0 is UITableViewCell && !$0.isHidden && $0.alpha > 0 }.count == 4)
    }

    @Test func selfSizingListScrollsToTheEndConsistently() {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        let config = UICollectionLayoutListConfiguration(appearance: .plain)
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 800),
                                  collectionViewLayout: UICollectionViewCompositionalLayout.list(using: config))
        window.addSubview(cv)
        let registration = UICollectionView.CellRegistration<UICollectionViewListCell, Int> { cell, _, item in
            var content = cell.defaultContentConfiguration()
            content.text = "Row \(item)"
            content.secondaryText = item % 3 == 0 ? String(repeating: "long text ", count: 30) : nil
            cell.contentConfiguration = content
        }
        let ds = UICollectionViewDiffableDataSource<Int, Int>(collectionView: cv) { cv, ip, item in
            cv.dequeueConfiguredReusableCell(using: registration, for: ip, item: item)
        }
        var s = NSDiffableDataSourceSnapshot<Int, Int>()
        s.appendSections([0])
        s.appendItems(Array(0..<200))
        ds.apply(s, animatingDifferences: false)
        window.layoutIfNeeded()
        let first = cv.cellForItem(at: IndexPath(item: 0, section: 0))!
        let second = cv.cellForItem(at: IndexPath(item: 1, section: 0))!
        #expect(first.frame.height > 100)
        #expect(second.frame.height == 44)
        #expect(second.frame.minY == first.frame.maxY)
        cv.scrollToItem(at: IndexPath(item: 199, section: 0), at: .bottom, animated: false)
        window.layoutIfNeeded()
        let last = cv.cellForItem(at: IndexPath(item: 199, section: 0))
        #expect(last != nil)
        if let last {
            #expect(abs(last.frame.maxY - cv.contentSize.height) < 0.5)
            #expect(abs(cv.contentOffset.y + cv.bounds.height - cv.contentSize.height) < 0.5)
        }
        // Visible cells tile without gaps or overlaps.
        let cells = cv.indexPathsForVisibleItems.sorted().compactMap { cv.cellForItem(at: $0) }
        for (a, b) in zip(cells, cells.dropFirst()) { #expect(abs(a.frame.maxY - b.frame.minY) < 0.5) }
    }

    @Test func listCellSelectionAndHeaderToggle() {
        useTestFonts()
        final class D: NSObject, UICollectionViewDelegate {
            var selected: [IndexPath] = []
            func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) { selected.append(indexPath) }
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        var config = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
        config.headerMode = .firstItemInSection
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 800),
                                  collectionViewLayout: UICollectionViewCompositionalLayout.list(using: config))
        let d = D()
        cv.delegate = d
        window.addSubview(cv)
        let header = UICollectionView.CellRegistration<UICollectionViewListCell, String> { cell, _, item in
            var content = cell.defaultContentConfiguration()
            content.text = item
            cell.contentConfiguration = content
            cell.accessories = [.outlineDisclosure(options: .init(style: .header))]
        }
        let row = UICollectionView.CellRegistration<UICollectionViewListCell, String> { cell, _, item in
            var content = cell.defaultContentConfiguration()
            content.text = item
            cell.contentConfiguration = content
            cell.accessories = [.disclosureIndicator(), .checkmark(displayed: .whenEditing)]
        }
        let ds = UICollectionViewDiffableDataSource<Int, String>(collectionView: cv) { cv, ip, item in
            ip.item == 0 ? cv.dequeueConfiguredReusableCell(using: header, for: ip, item: item)
                : cv.dequeueConfiguredReusableCell(using: row, for: ip, item: item)
        }
        var section = NSDiffableDataSourceSectionSnapshot<String>()
        section.append(["H"])
        section.append(["x", "y"], to: "H")
        section.expand(["H"])
        ds.apply(section, to: 0, animatingDifferences: false)
        window.layoutIfNeeded()
        #expect(cv.numberOfItems(inSection: 0) == 3)
        let driver = ScrollTouchDriver(window: window)
        let x = cv.cellForItem(at: IndexPath(item: 1, section: 0))!
        driver.tap(CGPoint(x: x.frame.midX, y: x.frame.midY))
        #expect(d.selected == [IndexPath(item: 1, section: 0)])
        #expect(x.isSelected)
        // Tapping the header row collapses the section.
        let h = cv.cellForItem(at: IndexPath(item: 0, section: 0))!
        driver.tap(CGPoint(x: h.frame.midX, y: h.frame.midY))
        window.layoutIfNeeded()
        #expect(cv.numberOfItems(inSection: 0) == 1)
        #expect(!ds.snapshot(for: 0).isExpanded("H"))
        driver.run(cv, for: 0.5)
        window.layoutIfNeeded()
        #expect(cv.subviews.filter { $0 is UICollectionViewCell && !$0.isHidden && $0.alpha > 0 }.count == 1)
    }

    @Test func refreshControlRemovedWhileRefreshingRestoresInset() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        let scroll = UIScrollView(frame: window.bounds)
        scroll.contentSize = CGSize(width: 400, height: 2000)
        window.addSubview(scroll)
        let refresh = UIRefreshControl()
        var fired = 0
        refresh.addAction(UIAction { _ in fired += 1 }, for: .valueChanged)
        scroll.refreshControl = refresh
        refresh.beginRefreshing()
        #expect(fired == 0)
        #expect(scroll.adjustedContentInset.top == 60)
        scroll.refreshControl = nil
        #expect(scroll.adjustedContentInset.top == 0)
        #expect(refresh.superview == nil)
        scroll.refreshControl = refresh
        refresh.endRefreshing()
        #expect(scroll.adjustedContentInset.top == 0)
        // A pull that doesn't reach the threshold doesn't refresh.
        let driver = ScrollTouchDriver(window: window)
        _ = driver.drag(from: CGPoint(x: 200, y: 200), to: CGPoint(x: 200, y: 300), duration: 0.3)
        driver.run(scroll, for: 1)
        #expect(fired == 0 && !refresh.isRefreshing)
        #expect(scroll.contentOffset.y == 0)
    }

    @Test func compositionalHorizontalAndEmptySections() {
        let model = ListGridModel([0, 5])
        let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .absolute(100), heightDimension: .fractionalHeight(1)))
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: .init(widthDimension: .absolute(100), heightDimension: .fractionalHeight(1)), subitems: [item])
        let section = NSCollectionLayoutSection(group: group)
        section.boundarySupplementaryItems = [NSCollectionLayoutBoundarySupplementaryItem(
            layoutSize: .init(widthDimension: .absolute(30), heightDimension: .fractionalHeight(1)), elementKind: "header", alignment: .leading)]
        let config = UICollectionViewCompositionalLayoutConfiguration()
        config.scrollDirection = .horizontal
        let layout = UICollectionViewCompositionalLayout(section: section, configuration: config)
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 200), collectionViewLayout: layout)
        cv.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        cv.register(UICollectionReusableView.self, forSupplementaryViewOfKind: "header", withReuseIdentifier: "supp")
        cv.dataSource = model
        window.addSubview(cv)
        window.layoutIfNeeded()
        #expect(cv.contentSize == CGSize(width: 30 + 30 + 500, height: 200))
        #expect(cv.cellForItem(at: IndexPath(item: 0, section: 1))?.frame == CGRect(x: 60, y: 0, width: 100, height: 200))
        #expect(cv.supplementaryView(forElementKind: "header", at: IndexPath(item: 0, section: 0))?.frame == CGRect(x: 0, y: 0, width: 30, height: 200))
    }
}
}

extension SharedStateTests {
@MainActor @Suite struct ListUpdateTests {
    @Test func scrollToItemScrollsTheOrthogonalSection() {
        let model = ListGridModel([3, 20])
        let layout = UICollectionViewCompositionalLayout { index, _ in
            let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .fractionalHeight(1)))
            if index == 0 {
                let group = NSCollectionLayoutGroup.horizontal(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(700)), subitems: [item])
                return NSCollectionLayoutSection(group: group)
            }
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: .init(widthDimension: .absolute(150), heightDimension: .absolute(100)), subitems: [item])
            let section = NSCollectionLayoutSection(group: group)
            section.orthogonalScrollingBehavior = .continuous
            section.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16)
            return section
        }
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), collectionViewLayout: layout)
        cv.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        cv.dataSource = model
        window.addSubview(cv)
        window.layoutIfNeeded()
        let target = IndexPath(item: 12, section: 1)
        #expect(cv.cellForItem(at: target) == nil)
        cv.scrollToItem(at: target, at: [.centeredVertically, .centeredHorizontally], animated: false)
        window.layoutIfNeeded()
        let cell = cv.cellForItem(at: target)
        #expect(cell != nil)
        if let cell {
            let frame = cell.convert(cell.bounds, to: cv)
            #expect(abs(frame.midX - 200) < 0.5)
            #expect(frame.maxY <= cv.bounds.maxY + 0.5 && frame.minY >= cv.bounds.minY - 0.5)
        }
        // Without a position, the nearest edge; the first item goes back to the leading inset.
        cv.scrollToItem(at: IndexPath(item: 0, section: 1), at: [], animated: false)
        window.layoutIfNeeded()
        let first = cv.cellForItem(at: IndexPath(item: 0, section: 1))
        #expect(first.map { $0.convert($0.bounds, to: cv).minX } == 16)
    }

    @Test func sectionSnapshotAppendsOneAtATimeQuickly() {
        var snapshot = NSDiffableDataSourceSectionSnapshot<Int>()
        for i in 0..<20_000 { snapshot.append([i]) }
        #expect(snapshot.rootItems.count == 20_000)
        let sub = snapshot.snapshot(of: 5, includingParent: true)
        #expect(sub.contains(5) && !sub.contains(6))
        snapshot.deleteAll()
        #expect(!snapshot.contains(5))
        snapshot.append([5])
        #expect(snapshot.items == [5])
    }

    @Test func sectionProviderListsGetTheFirstSectionInset() {
        let model = ListGridModel([2, 2])
        let layout = UICollectionViewCompositionalLayout { _, environment in
            NSCollectionLayoutSection.list(using: UICollectionLayoutListConfiguration(appearance: .insetGrouped), layoutEnvironment: environment)
        }
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), collectionViewLayout: layout)
        cv.register(UICollectionViewListCell.self, forCellWithReuseIdentifier: "cell")
        cv.dataSource = model
        window.addSubview(cv)
        window.layoutIfNeeded()
        // 35 points above the first section, as with `.list(using:)`; 35 between sections.
        let first = cv.cellForItem(at: IndexPath(item: 0, section: 0))!
        #expect(first.frame.minY == 35)
        let lastOfFirst = cv.cellForItem(at: IndexPath(item: 1, section: 0))!
        let second = cv.cellForItem(at: IndexPath(item: 0, section: 1))!
        #expect(second.frame.minY - lastOfFirst.frame.maxY == 35)
    }
}
}
