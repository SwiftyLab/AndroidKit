import Testing
import UIKitPlatform
@testable import UIKit

/// A data source and delegate for collection views, with a fixed item count per section.
@MainActor final class ListGridModel: NSObject, UICollectionViewDataSource, UICollectionViewDelegate, UICollectionViewDataSourcePrefetching {
    var counts: [Int]
    var moves: [(IndexPath, IndexPath)] = []
    var prefetched: [IndexPath] = []
    init(_ counts: [Int]) { self.counts = counts }
    func numberOfSections(in collectionView: UICollectionView) -> Int { counts.count }
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { counts[section] }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
    }
    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> UICollectionReusableView {
        collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "supp", for: indexPath)
    }
    func collectionView(_ collectionView: UICollectionView, moveItemAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
        // UIKit moves an item onto itself once to learn that the data source implements this method.
        guard sourceIndexPath != destinationIndexPath else { return }
        moves.append((sourceIndexPath, destinationIndexPath))
    }
    func collectionView(_ collectionView: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) { prefetched += indexPaths }
    var selected: [IndexPath] = []
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) { selected.append(indexPath) }
}

@MainActor private func makeCollection(_ model: ListGridModel, layout: UICollectionViewLayout, cellClass: AnyClass = UICollectionViewCell.self)
    -> (UIWindow, UICollectionView, ScrollTouchDriver) {
    useTestFonts()
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), collectionViewLayout: layout)
    cv.register(cellClass, forCellWithReuseIdentifier: "cell")
    cv.register(UICollectionReusableView.self, forSupplementaryViewOfKind: "header", withReuseIdentifier: "supp")
    cv.register(UICollectionReusableView.self, forSupplementaryViewOfKind: "badge", withReuseIdentifier: "supp")
    cv.register(UICollectionReusableView.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "supp")
    cv.dataSource = model
    cv.delegate = model
    window.addSubview(cv)
    window.layoutIfNeeded()
    return (window, cv, ScrollTouchDriver(window: window))
}

/// A table model that supports editing, moving and swipe actions.
@MainActor final class EditableTableModel: NSObject, UITableViewDataSource, UITableViewDelegate {
    var items: [String]
    var committed: [(UITableViewCell.EditingStyle, IndexPath)] = []
    var trailingTapped = false
    var styles: [IndexPath: UITableViewCell.EditingStyle] = [:]
    init(_ items: [String]) { self.items = items }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { items.count }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        cell.textLabel?.text = items[indexPath.row]
        return cell
    }
    func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        // UIKit asks with `.none` once to learn that the data source implements this method.
        guard editingStyle != .none else { return }
        committed.append((editingStyle, indexPath))
        if editingStyle == .delete {
            items.remove(at: indexPath.row)
            tableView.deleteRows(at: [indexPath], with: .automatic)
        }
    }
    func tableView(_ tableView: UITableView, moveRowAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
        let item = items.remove(at: sourceIndexPath.row)
        items.insert(item, at: destinationIndexPath.row)
    }
    func tableView(_ tableView: UITableView, editingStyleForRowAt indexPath: IndexPath) -> UITableViewCell.EditingStyle {
        styles[indexPath] ?? .delete
    }
}

@MainActor private func makeEditableTable(_ model: EditableTableModel) -> (UIWindow, UITableView, ScrollTouchDriver) {
    useTestFonts()
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), style: .plain)
    table.rowHeight = 44
    table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
    table.dataSource = model
    table.delegate = model
    window.addSubview(table)
    window.layoutIfNeeded()
    return (window, table, ScrollTouchDriver(window: window))
}

/// Whether two colors look the same in the light, default-contrast appearance.
@MainActor private func sameColor(_ a: UIColor?, _ b: UIColor) -> Bool {
    let traits = UITraitCollection(userInterfaceStyle: .light)
    return a?.resolvedColor(with: traits) == b.resolvedColor(with: traits)
}

@MainActor private func gridSection(columns: Int, height: CGFloat = 50) -> NSCollectionLayoutSection {
    let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0 / CGFloat(columns)),
                                                                         heightDimension: .fractionalHeight(1)))
    let group = NSCollectionLayoutGroup.horizontal(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1),
                                                                                       heightDimension: .absolute(height)),
                                                   subitems: [item])
    return NSCollectionLayoutSection(group: group)
}

extension SharedStateTests {
@MainActor @Suite struct CompositionalLayoutTests {
    @Test func dimensionsAndSizes() {
        let d = NSCollectionLayoutDimension.fractionalWidth(0.5)
        #expect(d.isFractionalWidth && !d.isAbsolute && d.dimension == 0.5)
        #expect(NSCollectionLayoutDimension.estimated(44).isEstimated)
        #expect(NSCollectionLayoutDimension.absolute(10).isAbsolute)
        #expect(NSCollectionLayoutSpacing.fixed(8).isFixed && NSCollectionLayoutSpacing.flexible(8).isFlexible)
    }

    @Test func gridOfFractionalItems() {
        let model = ListGridModel([10])
        let layout = UICollectionViewCompositionalLayout(section: gridSection(columns: 4))
        let (_, cv, _) = makeCollection(model, layout: layout)
        let a = layout.layoutAttributesForItem(at: IndexPath(item: 5, section: 0))!
        #expect(a.frame == CGRect(x: 100, y: 50, width: 100, height: 50))
        #expect(cv.contentSize.height == 150)
        #expect(cv.visibleCells.count == 10)
    }

    @Test func interGroupSpacingAndInsets() {
        let model = ListGridModel([4])
        let section = gridSection(columns: 2)
        section.interGroupSpacing = 10
        section.contentInsets = NSDirectionalEdgeInsets(top: 5, leading: 20, bottom: 5, trailing: 20)
        let layout = UICollectionViewCompositionalLayout(section: section)
        let (_, cv, _) = makeCollection(model, layout: layout)
        let a = layout.layoutAttributesForItem(at: IndexPath(item: 3, section: 0))!
        #expect(a.frame == CGRect(x: 200, y: 65, width: 180, height: 50))
        #expect(cv.contentSize.height == 120)
    }

    @Test func sectionProviderGetsEnvironment() {
        let model = ListGridModel([3, 3])
        var widths: [CGFloat] = []
        let layout = UICollectionViewCompositionalLayout { index, env in
            widths.append(env.container.effectiveContentSize.width)
            return gridSection(columns: index == 0 ? 3 : 1)
        }
        let (_, _, _) = makeCollection(model, layout: layout)
        #expect(widths.contains(400))
        #expect(layout.layoutAttributesForItem(at: IndexPath(item: 1, section: 0))!.frame.width.rounded() == 133)
        #expect(abs(layout.layoutAttributesForItem(at: IndexPath(item: 2, section: 1))!.frame.minY - 150) < 0.01)
    }

    @Test func boundaryHeaderAndPinning() {
        let model = ListGridModel([30])
        let section = gridSection(columns: 1)
        let header = NSCollectionLayoutBoundarySupplementaryItem(
            layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(40)),
            elementKind: "header", alignment: .top)
        header.pinToVisibleBounds = true
        section.boundarySupplementaryItems = [header]
        let layout = UICollectionViewCompositionalLayout(section: section)
        let (window, cv, _) = makeCollection(model, layout: layout)
        #expect(layout.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))!.frame.minY == 40)
        cv.contentOffset = CGPoint(x: 0, y: 300)
        window.layoutIfNeeded()
        let h = layout.layoutAttributesForElements(in: cv.bounds)!.first { $0.representedElementKind == "header" }
        #expect(h?.frame.minY == 300)
        #expect((h?.zIndex ?? 0) > 0)
    }

    @Test func decorationBackground() {
        let model = ListGridModel([2])
        let section = gridSection(columns: 1)
        section.decorationItems = [NSCollectionLayoutDecorationItem.background(elementKind: "bg")]
        let layout = UICollectionViewCompositionalLayout(section: section)
        layout.register(UICollectionReusableView.self, forDecorationViewOfKind: "bg")
        let (_, _, _) = makeCollection(model, layout: layout)
        let bg = layout.layoutAttributesForDecorationView(ofKind: "bg", at: IndexPath(item: 0, section: 0))
        #expect(bg?.frame == CGRect(x: 0, y: 0, width: 400, height: 100))
        #expect((bg?.zIndex ?? 0) < 0)
    }

    @Test func itemSupplementaryBadge() {
        let model = ListGridModel([1])
        let badge = NSCollectionLayoutSupplementaryItem(
            layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(20), heightDimension: .absolute(20)),
            elementKind: "badge", containerAnchor: NSCollectionLayoutAnchor(edges: [.top, .trailing]))
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(100), heightDimension: .absolute(100)),
                                          supplementaryItems: [badge])
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1),
                                                                                           heightDimension: .absolute(100)), subitems: [item])
        let layout = UICollectionViewCompositionalLayout(section: NSCollectionLayoutSection(group: group))
        let (_, _, _) = makeCollection(model, layout: layout)
        let b = layout.layoutAttributesForSupplementaryView(ofKind: "badge", at: IndexPath(item: 0, section: 0))
        #expect(b?.frame == CGRect(x: 80, y: 0, width: 20, height: 20))
    }

    @Test func orthogonalSectionScrollsSideways() {
        let model = ListGridModel([10, 5])
        var invalidations = 0
        let layout = UICollectionViewCompositionalLayout { index, _ in
            let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1),
                                                                                 heightDimension: .fractionalHeight(1)))
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(150),
                                                                                               heightDimension: .absolute(100)), subitems: [item])
            let section = NSCollectionLayoutSection(group: group)
            if index == 0 {
                section.orthogonalScrollingBehavior = .continuous
                section.visibleItemsInvalidationHandler = { _, _, _ in invalidations += 1 }
            }
            return section
        }
        let (window, cv, driver) = makeCollection(model, layout: layout)
        // The first section is one 100-point band; the second stacks vertically after it.
        #expect(layout.layoutAttributesForItem(at: IndexPath(item: 0, section: 1))!.frame.minY == 100)
        let cell = cv.cellForItem(at: IndexPath(item: 1, section: 0))
        #expect(cell != nil)
        let scroller = cv._orthogonalScrollers.values.first
        #expect(scroller != nil)
        #expect(scroller?.contentSize.width == 1500)
        _ = driver.drag(from: CGPoint(x: 300, y: 50), to: CGPoint(x: 100, y: 50))
        driver.run(scroller!, for: 1)
        window.layoutIfNeeded()
        #expect(scroller!.contentOffset.x > 100)
        #expect(cv.contentOffset.y == 0)
        #expect(invalidations > 0)
    }

    @Test func aTapInAnOrthogonalSectionSelectsTheItem() {
        let model = ListGridModel([10, 5])
        let layout = UICollectionViewCompositionalLayout { index, _ in
            let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1),
                                                                                 heightDimension: .fractionalHeight(1)))
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(150),
                                                                                               heightDimension: .absolute(100)), subitems: [item])
            let section = NSCollectionLayoutSection(group: group)
            if index == 0 { section.orthogonalScrollingBehavior = .continuous }
            return section
        }
        let (window, cv, driver) = makeCollection(model, layout: layout)
        driver.tap(CGPoint(x: 200, y: 50))
        #expect(model.selected == [IndexPath(item: 1, section: 0)])
        // After scrolling the band sideways, a tap selects the item now under it.
        let scroller = cv._orthogonalScrollers.values.first!
        scroller.contentOffset.x = 300
        window.layoutIfNeeded()
        driver.tap(CGPoint(x: 200, y: 50))
        #expect(model.selected.last == IndexPath(item: 3, section: 0))
    }

    @Test func groupPagingSnapsToGroups() {
        let model = ListGridModel([10])
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .fractionalHeight(1)))
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(150),
                                                                                           heightDimension: .absolute(100)), subitems: [item])
        let section = NSCollectionLayoutSection(group: group)
        section.orthogonalScrollingBehavior = .groupPaging
        let layout = UICollectionViewCompositionalLayout(section: section)
        let (window, cv, driver) = makeCollection(model, layout: layout)
        let scroller = cv._orthogonalScrollers.values.first!
        _ = driver.drag(from: CGPoint(x: 300, y: 50), to: CGPoint(x: 200, y: 50), duration: 0.5)
        driver.run(scroller, for: 2)
        window.layoutIfNeeded()
        let x = scroller.contentOffset.x
        #expect(x.truncatingRemainder(dividingBy: 150) == 0)
    }

    @Test func listLayoutStacksRows() {
        let model = ListGridModel([3])
        let layout = UICollectionViewCompositionalLayout.list(using: UICollectionLayoutListConfiguration(appearance: .plain))
        let (_, cv, _) = makeCollection(model, layout: layout, cellClass: UICollectionViewListCell.self)
        let a0 = layout.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))!
        let a1 = layout.layoutAttributesForItem(at: IndexPath(item: 1, section: 0))!
        #expect(a0.frame.width == 400)
        #expect(a1.frame.minY == a0.frame.maxY)
        #expect(a0.frame.height >= 44)
        #expect(cv.visibleCells.count == 3)
    }

    @Test func insetGroupedListInsetsAndRoundsCorners() {
        let model = ListGridModel([3])
        let layout = UICollectionViewCompositionalLayout.list(using: UICollectionLayoutListConfiguration(appearance: .insetGrouped))
        let (_, cv, _) = makeCollection(model, layout: layout, cellClass: UICollectionViewListCell.self)
        let a0 = layout.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))!
        #expect(a0.frame.minX == 16 && a0.frame.width == 368)
        let first = cv.cellForItem(at: IndexPath(item: 0, section: 0))!
        let middle = cv.cellForItem(at: IndexPath(item: 1, section: 0))!
        #expect(first.layer.cornerRadius > 0)
        #expect(middle.layer.cornerRadius == 0)
        #expect(cv.backgroundColor?.resolvedColor(with: cv.traitCollection) == UIColor.systemGroupedBackground.resolvedColor(with: cv.traitCollection))
    }

    @Test func listHeaderModeSupplementary() {
        let model = ListGridModel([2])
        var config = UICollectionLayoutListConfiguration(appearance: .grouped)
        config.headerMode = .supplementary
        let layout = UICollectionViewCompositionalLayout.list(using: config)
        let (_, cv, _) = makeCollection(model, layout: layout, cellClass: UICollectionViewListCell.self)
        let h = layout.layoutAttributesForSupplementaryView(ofKind: UICollectionView.elementKindSectionHeader, at: IndexPath(item: 0, section: 0))
        #expect(h != nil)
        #expect(layout.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))!.frame.minY >= h!.frame.maxY)
    }
}
}

extension SharedStateTests {
@MainActor @Suite struct ListCellTests {
    @Test func defaultContentConfigurationMatchesListStyle() {
        let cell = UICollectionViewListCell()
        var content = cell.defaultContentConfiguration()
        content.text = "Hello"
        cell.contentConfiguration = content
        #expect(cell.contentConfiguration is UIListContentConfiguration)
        let sidebar = UIListContentConfiguration.sidebarCell()
        #expect(sidebar.text == nil)
    }

    @Test func accessoriesTakeRoomFromContent() {
        useTestFonts()
        let cell = UICollectionViewListCell(frame: CGRect(x: 0, y: 0, width: 400, height: 44))
        cell.layoutIfNeeded()
        let fullWidth = cell.contentView.frame.width
        cell.accessories = [.disclosureIndicator(), .checkmark()]
        cell.layoutIfNeeded()
        #expect(cell.contentView.frame.width < fullWidth)
        #expect(cell.accessories.count == 2)
    }

    @Test func editingOnlyAccessoriesFollowEditing() {
        useTestFonts()
        let cell = UICollectionViewListCell(frame: CGRect(x: 0, y: 0, width: 400, height: 44))
        cell.accessories = [.delete(displayed: .whenEditing), .reorder(displayed: .whenEditing)]
        cell.layoutIfNeeded()
        let notEditing = cell.contentView.frame
        cell._setEditing(true, animated: false)
        cell.layoutIfNeeded()
        #expect(cell.contentView.frame.width < notEditing.width)
        #expect(cell.configurationState.isEditing)
    }

    @Test func configurationUpdateHandlerRunsOnStateChange() {
        let cell = UICollectionViewListCell()
        var states: [Bool] = []
        cell.configurationUpdateHandler = { _, state in states.append(state.isSelected) }
        cell.isSelected = true
        cell.layoutIfNeeded()
        #expect(states.last == true)
        cell.setNeedsUpdateConfiguration()
        cell.layoutIfNeeded()
        #expect(states.count >= 2)
    }

    @Test func backgroundConfigurationResolvesColors() {
        var bg = UIBackgroundConfiguration.listGroupedCell()
        #expect(sameColor(bg.backgroundColor, .secondarySystemGroupedBackground))
        bg.backgroundColor = .red
        bg.cornerRadius = 8
        let cell = UICollectionViewCell(frame: CGRect(x: 0, y: 0, width: 100, height: 50))
        cell.backgroundConfiguration = bg
        cell.layoutIfNeeded()
        #expect(cell.backgroundConfiguration?.cornerRadius == 8)
        let clear = UIBackgroundConfiguration.clear()
        #expect(clear.backgroundColor == .clear)
        var transformed = UIBackgroundConfiguration.listPlainCell()
        transformed.backgroundColorTransformer = UIConfigurationColorTransformer { _ in .blue }
        #expect(transformed.resolvedBackgroundColor(for: .red) == .blue)
    }

    @Test func listContentConfigurationEquality() {
        var a = UIListContentConfiguration.cell()
        a.text = "A"
        var b = a
        #expect(a == b)
        b.textProperties.color = .red
        #expect(a != b)
        let header = UIListContentConfiguration.groupedHeader()
        #expect(header.text == nil)
    }
}
}

extension SharedStateTests {
@MainActor @Suite struct SectionSnapshotTests {
    @Test func hierarchyAndVisibility() {
        var s = NSDiffableDataSourceSectionSnapshot<String>()
        s.append(["A", "B"])
        s.append(["A1", "A2"], to: "A")
        s.append(["A2x"], to: "A2")
        #expect(s.items == ["A", "A1", "A2", "A2x", "B"])
        #expect(s.rootItems == ["A", "B"])
        #expect(s.visibleItems == ["A", "B"])
        #expect(s.level(of: "A2x") == 2)
        #expect(s.parent(of: "A1") == "A")
        s.expand(["A"])
        #expect(s.visibleItems == ["A", "A1", "A2", "B"])
        #expect(s.isExpanded("A") && !s.isExpanded("A2"))
        let sub = s.snapshot(of: "A", includingParent: false)
        #expect(sub.rootItems == ["A1", "A2"])
        s.delete(["A2"])
        #expect(s.items == ["A", "A1", "B"])
        s.insert(["Z"], before: "B")
        #expect(s.rootItems == ["A", "Z", "B"])
        s.collapse(["A"])
        #expect(s.visibleItems == ["A", "Z", "B"])
        s.deleteAll()
        #expect(s.items.isEmpty)
    }

    @Test func applySectionSnapshotAndToggleOutline() {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        var config = UICollectionLayoutListConfiguration(appearance: .sidebar)
        config.showsSeparators = false
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 800),
                                  collectionViewLayout: UICollectionViewCompositionalLayout.list(using: config))
        window.addSubview(cv)
        let registration = UICollectionView.CellRegistration<UICollectionViewListCell, String> { cell, _, item in
            var content = cell.defaultContentConfiguration()
            content.text = item
            cell.contentConfiguration = content
            cell.accessories = [.outlineDisclosure()]
        }
        let ds = UICollectionViewDiffableDataSource<Int, String>(collectionView: cv) { cv, ip, item in
            cv.dequeueConfiguredReusableCell(using: registration, for: ip, item: item)
        }
        var expanded: [String] = []
        ds.sectionSnapshotHandlers.willExpandItem = { expanded.append($0) }
        var snap = NSDiffableDataSourceSnapshot<Int, String>()
        snap.appendSections([0])
        ds.apply(snap, animatingDifferences: false)
        var section = NSDiffableDataSourceSectionSnapshot<String>()
        section.append(["Fruits", "Veg"])
        section.append(["Apple", "Pear"], to: "Fruits")
        ds.apply(section, to: 0, animatingDifferences: false)
        window.layoutIfNeeded()
        #expect(cv.numberOfItems(inSection: 0) == 2)
        #expect(ds.snapshot().itemIdentifiers == ["Fruits", "Veg"])
        // Tapping the disclosure button toggles the outline.
        let driver = ScrollTouchDriver(window: window)
        let parent = cv.cellForItem(at: IndexPath(item: 0, section: 0))!
        let disclosure = parent.subviews.first { $0 is _UICellAccessoryView }!
        let frame = disclosure.convert(disclosure.bounds, to: window)
        driver.tap(CGPoint(x: frame.midX, y: frame.midY))
        window.layoutIfNeeded()
        #expect(expanded == ["Fruits"])
        #expect(ds.snapshot(for: 0).isExpanded("Fruits"))
        #expect(cv.numberOfItems(inSection: 0) == 4)
        let child = cv.cellForItem(at: IndexPath(item: 1, section: 0)) as? UICollectionViewListCell
        #expect(child?.indentationLevel == 1)
    }

    @Test func reconfigureAndReloadData() {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 800),
                                  collectionViewLayout: UICollectionViewCompositionalLayout.list(using: .init(appearance: .plain)))
        window.addSubview(cv)
        var configured: [String] = []
        let registration = UICollectionView.CellRegistration<UICollectionViewListCell, String> { _, _, item in configured.append(item) }
        let ds = UICollectionViewDiffableDataSource<Int, String>(collectionView: cv) { cv, ip, item in
            cv.dequeueConfiguredReusableCell(using: registration, for: ip, item: item)
        }
        var snap = NSDiffableDataSourceSnapshot<Int, String>()
        snap.appendSections([0])
        snap.appendItems(["a", "b", "c"])
        ds.applySnapshotUsingReloadData(snap)
        window.layoutIfNeeded()
        #expect(cv.numberOfItems(inSection: 0) == 3)
        configured.removeAll()
        snap.reconfigureItems(["b"])
        ds.apply(snap, animatingDifferences: false)
        window.layoutIfNeeded()
        #expect(configured == ["b"])
    }

    @Test func animatedApplyMovesSurvivingCells() {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 800),
                                  collectionViewLayout: UICollectionViewCompositionalLayout.list(using: .init(appearance: .plain)))
        window.addSubview(cv)
        let registration = UICollectionView.CellRegistration<UICollectionViewListCell, String> { _, _, _ in }
        let ds = UICollectionViewDiffableDataSource<Int, String>(collectionView: cv) { cv, ip, item in
            cv.dequeueConfiguredReusableCell(using: registration, for: ip, item: item)
        }
        var snap = NSDiffableDataSourceSnapshot<Int, String>()
        snap.appendSections([0])
        snap.appendItems(["a", "b", "c"])
        ds.apply(snap, animatingDifferences: false)
        window.layoutIfNeeded()
        let cellC = cv.cellForItem(at: IndexPath(item: 2, section: 0))!
        snap.deleteItems(["a"])
        ds.apply(snap, animatingDifferences: true)
        window.layoutIfNeeded()
        // The same cell now shows "c" at index 1, sliding up from its old place.
        #expect(cv.cellForItem(at: IndexPath(item: 1, section: 0)) === cellC)
        #expect(cv.numberOfItems(inSection: 0) == 2)
    }

    @Test func diffableReorderingHandlers() {
        useTestFonts()
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 800),
                                  collectionViewLayout: UICollectionViewCompositionalLayout.list(using: .init(appearance: .plain)))
        let registration = UICollectionView.CellRegistration<UICollectionViewListCell, String> { _, _, _ in }
        let ds = UICollectionViewDiffableDataSource<Int, String>(collectionView: cv) { cv, ip, item in
            cv.dequeueConfiguredReusableCell(using: registration, for: ip, item: item)
        }
        var finalItems: [String] = []
        ds.reorderingHandlers.canReorderItem = { $0 != "c" }
        ds.reorderingHandlers.didReorder = { tx in finalItems = tx.finalSnapshot.itemIdentifiers }
        var snap = NSDiffableDataSourceSnapshot<Int, String>()
        snap.appendSections([0])
        snap.appendItems(["a", "b", "c"])
        ds.apply(snap, animatingDifferences: false)
        #expect(ds.collectionView(cv, canMoveItemAt: IndexPath(item: 0, section: 0)))
        #expect(!ds.collectionView(cv, canMoveItemAt: IndexPath(item: 2, section: 0)))
        ds.collectionView(cv, moveItemAt: IndexPath(item: 0, section: 0), to: IndexPath(item: 1, section: 0))
        #expect(finalItems == ["b", "a", "c"])
        #expect(ds.snapshot().itemIdentifiers == ["b", "a", "c"])
    }
}
}

extension SharedStateTests {
@MainActor @Suite struct CollectionEditingTests {
    @Test func interactiveMovementCallsDataSource() {
        let model = ListGridModel([5])
        let layout = UICollectionViewCompositionalLayout(section: gridSection(columns: 1, height: 60))
        let (window, cv, _) = makeCollection(model, layout: layout)
        #expect(cv.beginInteractiveMovementForItem(at: IndexPath(item: 0, section: 0)))
        cv.updateInteractiveMovementTargetPosition(CGPoint(x: 200, y: 200))
        window.layoutIfNeeded()
        cv.endInteractiveMovement()
        window.layoutIfNeeded()
        #expect(model.moves.count == 1)
        #expect(model.moves.first?.0 == IndexPath(item: 0, section: 0))
        #expect(model.moves.first?.1 == IndexPath(item: 3, section: 0))
    }

    @Test func cancelledMovementLeavesOrder() {
        let model = ListGridModel([5])
        let layout = UICollectionViewCompositionalLayout(section: gridSection(columns: 1, height: 60))
        let (window, cv, _) = makeCollection(model, layout: layout)
        #expect(cv.beginInteractiveMovementForItem(at: IndexPath(item: 0, section: 0)))
        cv.updateInteractiveMovementTargetPosition(CGPoint(x: 200, y: 200))
        cv.cancelInteractiveMovement()
        window.layoutIfNeeded()
        #expect(model.moves.isEmpty)
    }

    @Test func isEditingReachesListCells() {
        let model = ListGridModel([2])
        let layout = UICollectionViewCompositionalLayout.list(using: .init(appearance: .plain))
        let (window, cv, _) = makeCollection(model, layout: layout, cellClass: UICollectionViewListCell.self)
        cv.isEditing = true
        window.layoutIfNeeded()
        #expect(cv.visibleCells.allSatisfy { $0.configurationState.isEditing })
    }

    @Test func listSwipeActionsRevealAndPerform() {
        let model = ListGridModel([3])
        var performed = false
        var config = UICollectionLayoutListConfiguration(appearance: .plain)
        config.trailingSwipeActionsConfigurationProvider = { _ in
            UISwipeActionsConfiguration(actions: [UIContextualAction(style: .destructive, title: "Delete") { _, _, done in
                performed = true
                done(true)
            }])
        }
        let layout = UICollectionViewCompositionalLayout.list(using: config)
        let (window, cv, driver) = makeCollection(model, layout: layout, cellClass: UICollectionViewListCell.self)
        let frame = cv.cellForItem(at: IndexPath(item: 0, section: 0))!.frame
        _ = driver.drag(from: CGPoint(x: 300, y: frame.midY), to: CGPoint(x: 200, y: frame.midY), duration: 0.3)
        driver.run(cv, for: 0.6)
        window.layoutIfNeeded()
        #expect(cv._swipeController.isOpen)
        let cell = cv.cellForItem(at: IndexPath(item: 0, section: 0))!
        #expect(cell.frame.minX < 0)
        // Tap the revealed action at the trailing edge.
        driver.tap(CGPoint(x: 380, y: frame.midY))
        driver.run(cv, for: 0.6)
        #expect(performed)
    }

    /// A tap on the part of the row still showing closes its open actions (without selecting it), as on iOS.
    @Test func listSwipeActionsCloseOnATapOnTheRow() {
        let model = ListGridModel([3])
        var config = UICollectionLayoutListConfiguration(appearance: .plain)
        config.trailingSwipeActionsConfigurationProvider = { _ in
            UISwipeActionsConfiguration(actions: [UIContextualAction(style: .destructive, title: "Delete") { _, _, done in done(true) }])
        }
        let layout = UICollectionViewCompositionalLayout.list(using: config)
        let (window, cv, driver) = makeCollection(model, layout: layout, cellClass: UICollectionViewListCell.self)
        let frame = cv.cellForItem(at: IndexPath(item: 0, section: 0))!.frame
        _ = driver.drag(from: CGPoint(x: 300, y: frame.midY), to: CGPoint(x: 200, y: frame.midY), duration: 0.3)
        driver.run(cv, for: 0.6)
        window.layoutIfNeeded()
        #expect(cv._swipeController.isOpen)
        driver.time += 1
        driver.tap(CGPoint(x: 60, y: frame.midY))
        driver.run(cv, for: 0.6)
        #expect(!cv._swipeController.isOpen)
        #expect(cv.indexPathsForSelectedItems?.isEmpty ?? true)
    }

    @Test func prefetchAsksForUpcomingItems() {
        let model = ListGridModel([200])
        let layout = UICollectionViewCompositionalLayout(section: gridSection(columns: 1, height: 50))
        let (window, cv, _) = makeCollection(model, layout: layout)
        cv.prefetchDataSource = model
        cv.contentOffset = CGPoint(x: 0, y: 100)
        window.layoutIfNeeded()
        cv.contentOffset = CGPoint(x: 0, y: 200)
        window.layoutIfNeeded()
        #expect(!model.prefetched.isEmpty)
        #expect(model.prefetched.allSatisfy { $0.item >= 16 })
        model.prefetched.removeAll()
        cv.isPrefetchingEnabled = false
        cv.contentOffset = CGPoint(x: 0, y: 400)
        window.layoutIfNeeded()
        #expect(model.prefetched.isEmpty)
    }
}
}

extension SharedStateTests {
@MainActor @Suite struct TableEditingTests {
    @Test func editingShowsControlsAndConfiguresCells() {
        let model = EditableTableModel(["a", "b", "c"])
        let (window, table, _) = makeEditableTable(model)
        table.setEditing(true, animated: false)
        window.layoutIfNeeded()
        #expect(table.isEditing)
        let cell = table.cellForRow(at: IndexPath(row: 0, section: 0))!
        #expect(cell.isEditing)
        #expect(cell.editingStyle == .delete)
        #expect(cell.contentView.frame.minX > 0)
        table.setEditing(false, animated: false)
        window.layoutIfNeeded()
        #expect(!cell.isEditing)
        #expect(cell.contentView.frame.minX == 0)
    }

    @Test func deleteControlThenConfirmationCommits() {
        let model = EditableTableModel(["a", "b", "c"])
        let (window, table, driver) = makeEditableTable(model)
        table.setEditing(true, animated: false)
        window.layoutIfNeeded()
        driver.tap(CGPoint(x: 20, y: 22))
        driver.run(table, for: 0.6)
        window.layoutIfNeeded()
        #expect(table.cellForRow(at: IndexPath(row: 0, section: 0))?.showingDeleteConfirmation == true)
        driver.tap(CGPoint(x: 380, y: 22))
        driver.run(table, for: 0.6)
        window.layoutIfNeeded()
        #expect(model.committed.first?.0 == .delete)
        #expect(model.items == ["b", "c"])
        #expect(table.numberOfRows(inSection: 0) == 2)
    }

    /// A data source that doesn't commit edits still gets the Delete confirmation from the delete control
    /// (as on iOS; only swipe-to-delete needs `commit`).
    @Test func deleteControlRevealsTheConfirmationWithoutCommit() {
        final class Plain: NSObject, UITableViewDataSource {
            func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 3 }
            func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
                tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
            }
        }
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), style: .plain)
        table.rowHeight = 44
        table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        let source = Plain()
        table.dataSource = source
        window.addSubview(table)
        window.layoutIfNeeded()
        let driver = ScrollTouchDriver(window: window)
        table.setEditing(true, animated: false)
        window.layoutIfNeeded()
        driver.tap(CGPoint(x: 20, y: 22))
        driver.run(table, for: 0.6)
        window.layoutIfNeeded()
        #expect(table.cellForRow(at: IndexPath(row: 0, section: 0))?.showingDeleteConfirmation == true)
        window.isHidden = true
    }

    @Test func insertStyleCommitsInsert() {
        let model = EditableTableModel(["a", "b"])
        model.styles[IndexPath(row: 1, section: 0)] = .insert
        let (window, table, driver) = makeEditableTable(model)
        table.setEditing(true, animated: false)
        window.layoutIfNeeded()
        driver.tap(CGPoint(x: 20, y: 66))
        window.layoutIfNeeded()
        #expect(model.committed.first?.0 == .insert)
        #expect(model.committed.first?.1 == IndexPath(row: 1, section: 0))
    }

    @Test func reorderControlMovesRow() {
        let model = EditableTableModel(["a", "b", "c", "d"])
        let (window, table, driver) = makeEditableTable(model)
        table.setEditing(true, animated: false)
        window.layoutIfNeeded()
        _ = driver.drag(from: CGPoint(x: 380, y: 22), to: CGPoint(x: 380, y: 120), steps: 20, duration: 0.5)
        driver.run(table, for: 0.6)
        window.layoutIfNeeded()
        #expect(model.items == ["b", "c", "a", "d"])
    }

    @Test func swipeToDeleteUsesDefaultAction() {
        let model = EditableTableModel(["a", "b", "c"])
        let (window, table, driver) = makeEditableTable(model)
        _ = driver.drag(from: CGPoint(x: 300, y: 22), to: CGPoint(x: 150, y: 22), duration: 0.3)
        driver.run(table, for: 0.6)
        window.layoutIfNeeded()
        #expect(table._swipeController.isOpen)
        driver.tap(CGPoint(x: 380, y: 22))
        driver.run(table, for: 0.6)
        window.layoutIfNeeded()
        #expect(model.items == ["b", "c"])
    }

    @Test func swipeActionsConfigurationDefaults() {
        let action = UIContextualAction(style: .normal, title: "Flag") { _, _, done in done(true) }
        #expect(sameColor(action.backgroundColor, .systemGray))
        let destructive = UIContextualAction(style: .destructive, title: "Delete") { _, _, done in done(true) }
        #expect(sameColor(destructive.backgroundColor, .systemRed))
        let config = UISwipeActionsConfiguration(actions: [action, destructive])
        #expect(config.actions.count == 2 && config.performsFirstActionWithFullSwipe)
    }

    @Test func swipeActionButtonReadsTheActionsAccessibilityLabel() {
        let delete = UIContextualAction(style: .destructive, title: nil) { _, _, done in done(true) }
        delete.accessibilityLabel = "Delete"
        delete.accessibilityHint = "Removes the item"
        let button = _UISwipeActionButton(action: delete, style: UITheme.material.controls.list)
        #expect(button.accessibilityLabel == "Delete" && button.accessibilityHint == "Removes the item")
        let flag = UIContextualAction(style: .normal, title: "Flag") { _, _, done in done(true) }
        #expect(_UISwipeActionButton(action: flag, style: UITheme.material.controls.list).accessibilityLabel == "Flag")
        let configuration = UISwipeActionsConfiguration(actions: [delete])
        configuration.accessibilityHint = "Deletes the item"
        configuration.accessibilityLabel = "Item actions"
        #expect(configuration.accessibilityHint == "Deletes the item")
        #expect(configuration.accessibilityLabel == "Item actions")
        // The action's value reaches its button too; the action itself isn't an element.
        let rating = UIContextualAction(style: .normal, title: "Rate") { _, _, done in done(true) }
        rating.accessibilityValue = "3 of 5"
        #expect(!rating.isAccessibilityElement)
        rating.isAccessibilityElement = true
        #expect(rating.isAccessibilityElement)
        #expect(_UISwipeActionButton(action: rating, style: UITheme.material.controls.list).accessibilityValue == "3 of 5")
    }

    @Test func gestureRecognizersKeepAccessibilityProperties() {
        let tap = UITapGestureRecognizer(target: nil, action: nil)
        #expect(!tap.isAccessibilityElement && tap.accessibilityLabel == nil)
        tap.isAccessibilityElement = true
        tap.accessibilityLabel = "Call"
        let press: UIGestureRecognizer = UILongPressGestureRecognizer(target: nil, action: nil)
        press.accessibilityHint = "Copies the number"
        press.accessibilityValue = "Two seconds"
        #expect(tap.isAccessibilityElement && tap.accessibilityLabel == "Call" && press.accessibilityHint == "Copies the number")
        #expect(press.accessibilityValue == "Two seconds" && tap.accessibilityValue == nil)
    }

    @Test func sectionIndexJumpsToSection() {
        final class IndexModel: NSObject, UITableViewDataSource {
            func numberOfSections(in tableView: UITableView) -> Int { 5 }
            func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 20 }
            func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
                tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
            }
            func sectionIndexTitles(for tableView: UITableView) -> [String]? { ["A", "B", "C", "D", "E"] }
        }
        useTestFonts()
        let model = IndexModel()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), style: .plain)
        table.rowHeight = 44
        table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        table.dataSource = model
        window.addSubview(table)
        window.layoutIfNeeded()
        let index = table._indexView
        #expect(index != nil && index!.frame.width > 0)
        let f = index!.convert(index!.bounds, to: window)
        let driver = ScrollTouchDriver(window: window)
        driver.tap(CGPoint(x: f.midX, y: f.maxY - 5))
        window.layoutIfNeeded()
        #expect(table.contentOffset.y > 0)
    }
}
}

extension SharedStateTests {
@MainActor @Suite struct RefreshAndContentUnavailableTests {
    @Test func refreshControlBeginEnd() {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        scroll.contentSize = CGSize(width: 400, height: 2000)
        window.addSubview(scroll)
        let refresh = UIRefreshControl()
        scroll.refreshControl = refresh
        #expect(refresh.superview === scroll)
        #expect(!refresh.isRefreshing)
        refresh.beginRefreshing()
        #expect(refresh.isRefreshing)
        refresh.endRefreshing()
        #expect(!refresh.isRefreshing)
        scroll.refreshControl = nil
        #expect(refresh.superview == nil)
    }

    @Test func pullingTriggersValueChanged() {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        scroll.contentSize = CGSize(width: 400, height: 2000)
        window.addSubview(scroll)
        let refresh = UIRefreshControl()
        var fired = 0
        refresh.addAction(UIAction { _ in fired += 1 }, for: .valueChanged)
        scroll.refreshControl = refresh
        window.layoutIfNeeded()
        let driver = ScrollTouchDriver(window: window)
        _ = driver.drag(from: CGPoint(x: 200, y: 100), to: CGPoint(x: 200, y: 700), steps: 30, duration: 0.6)
        driver.run(scroll, for: 1)
        #expect(fired == 1)
        #expect(refresh.isRefreshing)
        refresh.endRefreshing()
        driver.run(scroll, for: 1)
        #expect(abs(scroll.contentOffset.y + scroll.adjustedContentInset.top) < 1)
    }

    @Test func onePullStartsOneRefreshEvenWhenItEndsAtOnce() {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        scroll.contentSize = CGSize(width: 400, height: 2000)
        window.addSubview(scroll)
        let refresh = UIRefreshControl()
        var fired = 0
        // A refresh with nothing to load ends while the finger is still down, past the threshold.
        refresh.addAction(UIAction { _ in fired += 1; refresh.endRefreshing() }, for: .valueChanged)
        scroll.refreshControl = refresh
        window.layoutIfNeeded()
        let driver = ScrollTouchDriver(window: window)
        _ = driver.drag(from: CGPoint(x: 200, y: 100), to: CGPoint(x: 200, y: 700), steps: 30, duration: 0.6)
        driver.run(scroll, for: 1)
        #expect(fired == 1)
        #expect(!refresh.isRefreshing)
        // The next pull starts the next refresh.
        _ = driver.drag(from: CGPoint(x: 200, y: 100), to: CGPoint(x: 200, y: 700), steps: 30, duration: 0.6)
        driver.run(scroll, for: 1)
        #expect(fired == 2)
    }

    @Test func contentUnavailableConfigurations() {
        var empty = UIContentUnavailableConfiguration.empty()
        empty.text = "No Items"
        empty.secondaryText = "Add one"
        #expect(empty.text == "No Items")
        let loading = UIContentUnavailableConfiguration.loading()
        #expect(loading.text != nil)
        let search = UIContentUnavailableConfiguration.search()
        var state = UIContentUnavailableConfigurationState(traitCollection: UITraitCollection())
        state.searchText = "cats"
        let updated = search.updated(for: state)
        #expect(updated.text?.contains("cats") == true)
        let view = UIContentUnavailableView(configuration: empty)
        #expect(view.configuration as? UIContentUnavailableConfiguration == empty)
    }

    @Test func viewControllerShowsContentUnavailable() {
        useTestFonts()
        final class VC: UIViewController {
            var showEmpty = true
            override func updateContentUnavailableConfiguration(using state: UIContentUnavailableConfigurationState) {
                var c = UIContentUnavailableConfiguration.empty()
                c.text = "Nothing"
                contentUnavailableConfiguration = showEmpty ? c : nil
            }
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        let vc = VC()
        window.rootViewController = vc
        window.isHidden = false
        window.layoutIfNeeded()
        let find = { vc.view.subviews.first { $0 is UIContentUnavailableView } }
        #expect(find() != nil)
        #expect(find()?.frame == vc.view.bounds)
        vc.showEmpty = false
        vc.setNeedsUpdateContentUnavailableConfiguration()
        window.layoutIfNeeded()
        #expect(find() == nil)
    }
}
}

extension SharedStateTests {
@MainActor @Suite struct ListViewControllerTests {
    @Test func tableViewControllerOwnsTable() {
        let vc = UITableViewController(style: .insetGrouped)
        #expect(vc.tableView.style == .insetGrouped)
        #expect(vc.view === vc.tableView)
        #expect(vc.tableView.dataSource === vc && vc.tableView.delegate === vc)
        #expect(vc.clearsSelectionOnViewWillAppear)
        let refresh = UIRefreshControl()
        vc.refreshControl = refresh
        #expect(vc.tableView.refreshControl === refresh)
    }

    @Test func editButtonItemTogglesEditing() {
        let vc = UITableViewController(style: .plain)
        _ = vc.view
        let item = vc.editButtonItem
        #expect(item.title == "Edit")
        vc.setEditing(true, animated: false)
        #expect(vc.isEditing && vc.tableView.isEditing)
        #expect(item.title == "Done")
        vc.isEditing = false
        #expect(!vc.tableView.isEditing && item.title == "Edit")
    }

    @Test func editButtonTitleUpdatesInNavigationBar() {
        useTestFonts()
        let vc = UITableViewController(style: .plain)
        vc.navigationItem.rightBarButtonItem = vc.editButtonItem
        let nav = UINavigationController(rootViewController: vc)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.rootViewController = nav
        window.isHidden = false
        window.layoutIfNeeded()
        let titles = { () -> [String] in
            @MainActor func all(_ v: UIView) -> [UIView] { [v] + v.subviews.flatMap { all($0) } }
            return all(nav.navigationBar).compactMap { ($0 as? UILabel)?.text }
        }
        #expect(titles().contains("Edit"))
        vc.setEditing(true, animated: false)
        window.layoutIfNeeded()
        #expect(titles().contains("Done"))
        #expect(!titles().contains("Edit"))
    }

    @Test func collectionViewControllerOwnsCollection() {
        let layout = UICollectionViewCompositionalLayout.list(using: .init(appearance: .plain))
        let vc = UICollectionViewController(collectionViewLayout: layout)
        #expect(vc.view === vc.collectionView)
        #expect(vc.collectionViewLayout === layout)
        #expect(vc.installsStandardGestureForInteractiveMovement)
        vc.setEditing(true, animated: false)
        #expect(vc.collectionView.isEditing)
    }

    @Test func clearsSelectionOnViewWillAppear() {
        final class TVC: UITableViewController {
            override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 3 }
            override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
                tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
            }
        }
        useTestFonts()
        let vc = TVC(style: .plain)
        vc.tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.rootViewController = vc
        window.isHidden = false
        window.layoutIfNeeded()
        vc.tableView.selectRow(at: IndexPath(row: 1, section: 0), animated: false, scrollPosition: .none)
        vc.viewWillAppear(false)
        #expect(vc.tableView.indexPathForSelectedRow == nil)
    }
}
}
