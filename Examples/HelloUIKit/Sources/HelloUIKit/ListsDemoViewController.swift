import UIKit

/// An inset-grouped list, built from a compositional list layout and a diffable data source, that leads to
/// the other list demos. Its second section shows cell accessories and swipe actions: swipe a row left to
/// flag or delete it, or right to pin it.
final class ListsDemoViewController: UIViewController {
    private enum Row: Hashable {
        case demo(String)
        case setting(String)
    }

    private static let demos: [(String, String, () -> UIViewController)] = [
        ("Sidebar", "An outline with expandable sections", { SidebarDemoViewController() }),
        ("App Store", "Sideways sections in a compositional layout", { AppStoreDemoViewController() }),
        ("Editing table", "Delete, insert, reorder and pull to refresh", { EditingTableDemoViewController(style: .insetGrouped) }),
        ("Empty state", "Content-unavailable configurations", { EmptyStateDemoViewController() }),
    ]

    private var settings = ["Wi-Fi", "Bluetooth", "Notifications", "Sounds", "Focus", "Screen Time"]
    private var flagged: Set<String> = ["Bluetooth"]
    private var pinned: Set<String> = []
    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Int, Row>!

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Lists"
        var config = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
        config.headerMode = .supplementary
        config.footerMode = .supplementary
        config.trailingSwipeActionsConfigurationProvider = { [weak self] ip in self?.trailingActions(at: ip) }
        config.leadingSwipeActionsConfigurationProvider = { [weak self] ip in self?.leadingActions(at: ip) }
        collectionView = UICollectionView(frame: view.bounds, collectionViewLayout: UICollectionViewCompositionalLayout.list(using: config))
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collectionView.delegate = self
        view.addSubview(collectionView)

        let cell = UICollectionView.CellRegistration<UICollectionViewListCell, Row> { [weak self] cell, _, row in
            guard let self else { return }
            var content = cell.defaultContentConfiguration()
            switch row {
            case .demo(let name):
                let demo = Self.demos.first { $0.0 == name }!
                content.text = demo.0
                content.secondaryText = demo.1
                cell.accessories = [.disclosureIndicator()]
            case .setting(let name):
                content.text = (pinned.contains(name) ? "• " : "") + name
                var accessories: [UICellAccessory] = [.disclosureIndicator(), .delete(displayed: .whenEditing), .reorder(displayed: .whenEditing)]
                if flagged.contains(name) {
                    accessories.insert(.label(text: "Flagged", options: .init(tintColor: .systemOrange)), at: 0)
                }
                if name == "Wi-Fi" { accessories.insert(.checkmark(displayed: .whenNotEditing), at: 0) }
                cell.accessories = accessories
            }
            cell.contentConfiguration = content
        }
        let header = UICollectionView.SupplementaryRegistration<UICollectionViewListCell>(elementKind: UICollectionView.elementKindSectionHeader) { view, _, ip in
            var content = UIListContentConfiguration.groupedHeader()
            content.text = ip.section == 0 ? "Demos" : "Settings"
            view.contentConfiguration = content
        }
        let footer = UICollectionView.SupplementaryRegistration<UICollectionViewListCell>(elementKind: UICollectionView.elementKindSectionFooter) { view, _, ip in
            var content = UIListContentConfiguration.groupedFooter()
            content.text = ip.section == 0 ? "Each demo opens on its own screen." : "Swipe a row left to flag or delete it, or right to pin it."
            view.contentConfiguration = content
        }
        dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) { cv, ip, row in
            cv.dequeueConfiguredReusableCell(using: cell, for: ip, item: row)
        }
        dataSource.supplementaryViewProvider = { cv, kind, ip in
            kind == UICollectionView.elementKindSectionHeader
                ? cv.dequeueConfiguredReusableSupplementary(using: header, for: ip)
                : cv.dequeueConfiguredReusableSupplementary(using: footer, for: ip)
        }
        dataSource.reorderingHandlers.canReorderItem = { if case .setting = $0 { return true } else { return false } }
        dataSource.reorderingHandlers.didReorder = { [weak self] transaction in
            self?.settings = transaction.finalSnapshot.itemIdentifiers(inSection: 1).compactMap {
                if case .setting(let name) = $0 { return name } else { return nil }
            }
        }
        navigationItem.rightBarButtonItem = editButtonItem
        applySnapshot(animated: false)
    }

    override func setEditing(_ editing: Bool, animated: Bool) {
        super.setEditing(editing, animated: animated)
        collectionView.isEditing = editing
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        collectionView.indexPathsForSelectedItems?.forEach { collectionView.deselectItem(at: $0, animated: animated) }
    }

    private func applySnapshot(animated: Bool) {
        var snapshot = NSDiffableDataSourceSnapshot<Int, Row>()
        snapshot.appendSections([0, 1])
        snapshot.appendItems(Self.demos.map { .demo($0.0) }, toSection: 0)
        snapshot.appendItems(settings.map { .setting($0) }, toSection: 1)
        dataSource.apply(snapshot, animatingDifferences: animated)
    }

    private func setting(at ip: IndexPath) -> String? {
        if case .setting(let name) = dataSource.itemIdentifier(for: ip) { return name }
        return nil
    }

    private func trailingActions(at ip: IndexPath) -> UISwipeActionsConfiguration? {
        guard let name = setting(at: ip) else { return nil }
        let delete = UIContextualAction(style: .destructive, title: "Delete") { [weak self] _, _, done in
            self?.settings.removeAll { $0 == name }
            self?.applySnapshot(animated: true)
            done(true)
        }
        let flag = UIContextualAction(style: .normal, title: flagged.contains(name) ? "Unflag" : "Flag") { [weak self] _, _, done in
            guard let self else { return }
            if flagged.remove(name) == nil { flagged.insert(name) }
            reconfigure(name)
            done(true)
        }
        flag.backgroundColor = .systemOrange
        return UISwipeActionsConfiguration(actions: [delete, flag])
    }

    private func leadingActions(at ip: IndexPath) -> UISwipeActionsConfiguration? {
        guard let name = setting(at: ip) else { return nil }
        let pin = UIContextualAction(style: .normal, title: pinned.contains(name) ? "Unpin" : "Pin") { [weak self] _, _, done in
            guard let self else { return }
            if pinned.remove(name) == nil { pinned.insert(name) }
            reconfigure(name)
            done(true)
        }
        pin.backgroundColor = .systemBlue
        return UISwipeActionsConfiguration(actions: [pin])
    }

    private func reconfigure(_ name: String) {
        var snapshot = dataSource.snapshot()
        snapshot.reconfigureItems([.setting(name)])
        dataSource.apply(snapshot, animatingDifferences: false)
    }
}

extension ListsDemoViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard case .demo(let name) = dataSource.itemIdentifier(for: indexPath), let demo = Self.demos.first(where: { $0.0 == name }) else {
            collectionView.deselectItem(at: indexPath, animated: true)
            return
        }
        navigationController?.pushViewController(demo.2(), animated: true)
    }
}

// MARK: - Sidebar

/// A sidebar list whose sections expand and collapse, built from section snapshots.
final class SidebarDemoViewController: UIViewController {
    private static let folders: [(String, [String])] = [
        ("Library", ["Recently Added", "Artists", "Albums", "Songs", "Music Videos"]),
        ("Playlists", ["Favourites", "Road Trip", "Focus", "Workout", "Chill"]),
        ("Devices", ["Phone", "Tablet", "Speaker"]),
    ]
    private var dataSource: UICollectionViewDiffableDataSource<String, String>!

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Sidebar"
        let layout = UICollectionViewCompositionalLayout.list(using: UICollectionLayoutListConfiguration(appearance: .sidebar))
        let collectionView = UICollectionView(frame: view.bounds, collectionViewLayout: layout)
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(collectionView)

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
        dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) { cv, ip, item in
            Self.folders.contains { $0.0 == item }
                ? cv.dequeueConfiguredReusableCell(using: header, for: ip, item: item)
                : cv.dequeueConfiguredReusableCell(using: row, for: ip, item: item)
        }
        for (title, items) in Self.folders {
            var section = NSDiffableDataSourceSectionSnapshot<String>()
            section.append([title])
            section.append(items, to: title)
            if title != "Devices" { section.expand([title]) }
            dataSource.apply(section, to: title, animatingDifferences: false)
        }
    }
}

// MARK: - App Store

/// A compositional layout like the App Store's: a paging row of large cards, a sideways-scrolling grid of
/// three-row groups, and a plain list, each section under a header.
final class AppStoreDemoViewController: UIViewController, UICollectionViewDataSource {
    private static let titles = ["Featured", "Top Free Apps", "Categories"]
    private static let colors: [UIColor] = [.systemBlue, .systemPink, .systemGreen, .systemOrange, .systemPurple, .systemTeal, .systemIndigo, .systemRed]

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "App Store"
        view.backgroundColor = .systemBackground
        let collectionView = UICollectionView(frame: view.bounds, collectionViewLayout: makeLayout())
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collectionView.register(CardCell.self, forCellWithReuseIdentifier: "card")
        collectionView.register(UICollectionViewListCell.self, forCellWithReuseIdentifier: "row")
        collectionView.register(TitleHeader.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "header")
        collectionView.dataSource = self
        view.addSubview(collectionView)
    }

    private func makeLayout() -> UICollectionViewLayout {
        UICollectionViewCompositionalLayout { section, environment in
            let header = NSCollectionLayoutBoundarySupplementaryItem(
                layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(44)),
                elementKind: UICollectionView.elementKindSectionHeader, alignment: .top)
            switch section {
            case 0:
                let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .fractionalHeight(1)))
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(0.88), heightDimension: .absolute(200)), subitems: [item])
                let section = NSCollectionLayoutSection(group: group)
                section.orthogonalScrollingBehavior = .groupPagingCentered
                section.interGroupSpacing = 10
                section.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 0, bottom: 20, trailing: 0)
                section.boundarySupplementaryItems = [header]
                return section
            case 1:
                let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(64)))
                let group = NSCollectionLayoutGroup.vertical(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(0.85), heightDimension: .absolute(64 * 3 + 16)),
                    repeatingSubitem: item, count: 3)
                group.interItemSpacing = .fixed(8)
                let section = NSCollectionLayoutSection(group: group)
                section.orthogonalScrollingBehavior = .groupPaging
                section.interGroupSpacing = 12
                section.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 20, trailing: 16)
                // The header has its own margins, as in the other sections.
                section.supplementaryContentInsetsReference = .none
                section.boundarySupplementaryItems = [header]
                return section
            default:
                var config = UICollectionLayoutListConfiguration(appearance: .plain)
                config.headerMode = .supplementary
                let section = NSCollectionLayoutSection.list(using: config, layoutEnvironment: environment)
                section.boundarySupplementaryItems = [header]
                return section
            }
        }
    }

    func numberOfSections(in collectionView: UICollectionView) -> Int { 3 }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { [6, 12, 8][section] }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let color = Self.colors[indexPath.item % Self.colors.count]
        if indexPath.section == 2 {
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "row", for: indexPath) as! UICollectionViewListCell
            var content = cell.defaultContentConfiguration()
            content.text = ["Games", "Productivity", "Photo & Video", "Music", "Travel", "Health", "Education", "Finance"][indexPath.item]
            cell.contentConfiguration = content
            cell.accessories = [.disclosureIndicator()]
            return cell
        }
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "card", for: indexPath) as! CardCell
        cell.configure(title: indexPath.section == 0 ? "Story \(indexPath.item + 1)" : "App \(indexPath.item + 1)",
                       subtitle: indexPath.section == 0 ? "Editors' choice" : "Free", color: color, large: indexPath.section == 0)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> UICollectionReusableView {
        let header = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "header", for: indexPath) as! TitleHeader
        header.label.text = Self.titles[indexPath.section]
        return header
    }

    private final class TitleHeader: UICollectionReusableView {
        let label = UILabel()
        override init(frame: CGRect) {
            super.init(frame: frame)
            label.font = .systemFont(ofSize: 22, weight: .bold)
            addSubview(label)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func layoutSubviews() {
            super.layoutSubviews()
            label.frame = bounds.inset(by: UIEdgeInsets(top: 8, left: 16, bottom: 4, right: 16))
        }
    }

    private final class CardCell: UICollectionViewCell {
        private let icon = UIView()
        private let titleLabel = UILabel()
        private let subtitleLabel = UILabel()
        private var large = false

        override init(frame: CGRect) {
            super.init(frame: frame)
            icon.layer.cornerRadius = 12
            titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
            subtitleLabel.font = .systemFont(ofSize: 14)
            subtitleLabel.textColor = .secondaryLabel
            [icon, titleLabel, subtitleLabel].forEach { contentView.addSubview($0) }
        }
        required init?(coder: NSCoder) { fatalError() }

        func configure(title: String, subtitle: String, color: UIColor, large: Bool) {
            self.large = large
            titleLabel.text = title
            subtitleLabel.text = subtitle
            icon.backgroundColor = color
            contentView.layer.cornerRadius = large ? 14 : 0
            contentView.backgroundColor = large ? color.withAlphaComponent(0.25) : .clear
            titleLabel.textColor = .label
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            let b = contentView.bounds
            if large {
                icon.frame = CGRect(x: 16, y: 16, width: 64, height: 64)
                titleLabel.frame = CGRect(x: 16, y: b.height - 64, width: b.width - 32, height: 24)
                subtitleLabel.frame = CGRect(x: 16, y: b.height - 38, width: b.width - 32, height: 20)
            } else {
                icon.frame = CGRect(x: 0, y: 4, width: 56, height: 56)
                titleLabel.frame = CGRect(x: 68, y: 12, width: b.width - 68, height: 22)
                subtitleLabel.frame = CGRect(x: 68, y: 34, width: b.width - 68, height: 18)
            }
        }
    }
}

// MARK: - Editing table

/// A table view controller to edit: Edit shows delete and insert controls and reorder handles, rows swipe
/// to delete, and pulling down refreshes (adding a row after a second).
final class EditingTableDemoViewController: UITableViewController {
    private var fruits = ["Apples", "Bananas", "Cherries", "Dates", "Elderberries", "Figs", "Grapes", "Kiwis", "Lemons", "Mangoes"]
    private var refreshCount = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Editing table"
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        navigationItem.rightBarButtonItem = editButtonItem
        let refresh = UIRefreshControl()
        refresh.addAction(UIAction { [weak self] _ in self?.refresh() }, for: .valueChanged)
        refreshControl = refresh
    }

    private func refresh() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self else { return }
            refreshCount += 1
            fruits.insert("Fresh fruit \(refreshCount)", at: 0)
            tableView.insertRows(at: [IndexPath(row: 0, section: 0)], with: .automatic)
            refreshControl?.endRefreshing()
        }
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { fruits.count + (isEditing ? 1 : 0) }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        var content = cell.defaultContentConfiguration()
        content.text = indexPath.row < fruits.count ? fruits[indexPath.row] : "Add fruit"
        content.textProperties.color = indexPath.row < fruits.count ? .label : .systemBlue
        cell.contentConfiguration = content
        return cell
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        "Tap Edit to delete, add or reorder rows. Swipe a row to delete it, or pull down to refresh."
    }

    override func setEditing(_ editing: Bool, animated: Bool) {
        super.setEditing(editing, animated: animated)
        let addRow = IndexPath(row: fruits.count, section: 0)
        if editing { tableView.insertRows(at: [addRow], with: .automatic) } else { tableView.deleteRows(at: [addRow], with: .automatic) }
    }

    override func tableView(_ tableView: UITableView, editingStyleForRowAt indexPath: IndexPath) -> UITableViewCell.EditingStyle {
        indexPath.row < fruits.count ? .delete : .insert
    }

    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        switch editingStyle {
        case .delete:
            fruits.remove(at: indexPath.row)
            tableView.deleteRows(at: [indexPath], with: .automatic)
        case .insert:
            fruits.append("New fruit \(fruits.count + 1)")
            tableView.insertRows(at: [IndexPath(row: fruits.count - 1, section: 0)], with: .automatic)
        default:
            break
        }
    }

    override func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool { indexPath.row < fruits.count }

    override func tableView(_ tableView: UITableView, targetIndexPathForMoveFromRowAt sourceIndexPath: IndexPath,
                            toProposedIndexPath proposedDestinationIndexPath: IndexPath) -> IndexPath {
        // Keeps the Add row last.
        IndexPath(row: min(proposedDestinationIndexPath.row, fruits.count - 1), section: 0)
    }

    override func tableView(_ tableView: UITableView, moveRowAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
        let fruit = fruits.remove(at: sourceIndexPath.row)
        fruits.insert(fruit, at: destinationIndexPath.row)
    }
}

// MARK: - Empty state

/// A view controller showing content-unavailable configurations: empty, loading, then a list again.
final class EmptyStateDemoViewController: UIViewController {
    private enum Phase { case empty, loading, loaded }
    private var phase = Phase.empty
    private let label = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Empty state"
        view.backgroundColor = .systemBackground
        label.numberOfLines = 0
        label.textAlignment = .center
        label.text = "Loaded! Tap Clear to empty the screen again."
        label.isHidden = true
        view.addSubview(label)
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Load", image: nil, primaryAction: UIAction { [weak self] _ in self?.advance() })
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        label.frame = view.bounds.inset(by: UIEdgeInsets(top: 0, left: 24, bottom: 0, right: 24))
    }

    private func advance() {
        switch phase {
        case .empty:
            phase = .loading
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                guard self?.phase == .loading else { return }
                self?.phase = .loaded
                self?.update()
            }
        case .loading:
            return
        case .loaded:
            phase = .empty
        }
        update()
    }

    private func update() {
        navigationItem.rightBarButtonItem?.title = phase == .loaded ? "Clear" : "Load"
        label.isHidden = phase != .loaded
        setNeedsUpdateContentUnavailableConfiguration()
    }

    override func updateContentUnavailableConfiguration(using state: UIContentUnavailableConfigurationState) {
        switch phase {
        case .empty:
            var config = UIContentUnavailableConfiguration.empty()
            config.text = "No Messages"
            config.secondaryText = "Messages you receive will appear here. Tap Load to fetch some."
            contentUnavailableConfiguration = config
        case .loading:
            var config = UIContentUnavailableConfiguration.loading()
            config.text = "Loading Messages…"
            contentUnavailableConfiguration = config
        case .loaded:
            contentUnavailableConfiguration = nil
        }
    }
}
