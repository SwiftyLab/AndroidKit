import UIKit

/// A feed of workshops: a pill strip over pages, each page a compositional layout fed by a diffable data source.
/// The host pages a carousel sideways, filters by a chip, switches pages from the strip and by swiping, and pulls
/// an empty page to refresh it. A featured card opens a studio's profile.
final class FeedViewController: UIViewController, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
    private let pages = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
    private lazy var nearby = FeedPage(kind: .nearby) { [weak self] workshop in self?.open(workshop) }
    private lazy var week = FeedPage(kind: .week) { [weak self] workshop in self?.open(workshop) }
    private let pills = [WorkshopStyle.chip("Nearby", selected: true), WorkshopStyle.chip("This week", selected: false)]
    private let filters = UIButton(type: .custom)
    private(set) var appliedFilters = 0
    var finished: (() -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = WorkshopStyle.paper
        let title = WorkshopStyle.label("Workshops", size: 26, weight: .bold)
        title.frame = CGRect(x: 20, y: 38, width: 200, height: 36)
        view.addSubview(title)
        filters.frame = CGRect(x: 240, y: 40, width: 100, height: 32)
        filters.titleLabel?.font = .boldSystemFont(ofSize: 14)
        filters.setTitleColor(WorkshopStyle.ink, for: .normal)
        filters.layer.cornerRadius = 16
        filters.layer.borderWidth = 1
        filters.layer.borderColor = WorkshopStyle.ink.cgColor
        filters.addAction(UIAction { [weak self] _ in self?.showFilters() }, for: .touchUpInside)
        view.addSubview(filters)
        updateFilterTitle()
        let strip = UIStackView(arrangedSubviews: pills)
        strip.frame = CGRect(x: 20, y: 86, width: 220, height: 32)
        strip.spacing = 8
        strip.distribution = .fillEqually
        view.addSubview(strip)
        for (index, pill) in pills.enumerated() {
            pill.addAction(UIAction { [weak self] _ in self?.choosePage(index) }, for: .touchUpInside)
        }
        addChild(pages)
        pages.view.frame = CGRect(x: 0, y: 128, width: view.bounds.width, height: view.bounds.height - 128)
        pages.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(pages.view)
        pages.didMove(toParent: self)
        pages.dataSource = self
        pages.delegate = self
        pages.setViewControllers([nearby], direction: .forward, animated: false)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !reported else { return }
        reported = true
        view.layoutIfNeeded()
        screen("feed") {
            try check("Feed.Pages", pages.viewControllers?.first === nearby && pills[0].isSelected && !pills[1].isSelected)
            try check("Feed.DiffableSections", nearby.sectionsShown == ["Featured", "Crafts", "Open today"]
                      && nearby.itemCount(in: "Featured") == 3 && nearby.itemCount(in: "Open today") == 3)
        }
    }
    private var reported = false

    private func choosePage(_ index: Int) {
        let target = index == 0 ? nearby : week
        guard pages.viewControllers?.first !== target else { return }
        pages.setViewControllers([target], direction: index == 0 ? .reverse : .forward, animated: false)
        highlight(index)
        screen(index == 0 ? "feed-nearby" : "feed-week") {
            try check("Feed.PillSelectsPage", pages.viewControllers?.first === target && pills[index].isSelected
                      && !pills[1 - index].isSelected)
            if index == 1 {
                try check("Feed.EmptyState", week.itemCount(in: "This week") == 0 && week.showsEmptyState)
            }
        }
    }

    private func highlight(_ index: Int) {
        for (position, pill) in pills.enumerated() { WorkshopStyle.style(pill, selected: position == index) }
    }

    func pageViewController(_ pageViewController: UIPageViewController,
                            viewControllerBefore viewController: UIViewController) -> UIViewController? {
        viewController === week ? nearby : nil
    }

    func pageViewController(_ pageViewController: UIPageViewController,
                            viewControllerAfter viewController: UIViewController) -> UIViewController? {
        viewController === nearby ? week : nil
    }

    func pageViewController(_ pageViewController: UIPageViewController, didFinishAnimating finished: Bool,
                            previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
        guard completed, let shown = pageViewController.viewControllers?.first else { return }
        let index = shown === nearby ? 0 : 1
        highlight(index)
        screen(index == 0 ? "feed-swiped-back" : "feed-swiped") {
            try check("Feed.SwipeFollowsPills", pills[index].isSelected && previousViewControllers.first !== shown)
            if index == 0 {
                // The page kept its state while it was off screen.
                try check("Feed.PageKeepsState", nearby.selectedCraft == "Ceramics" && nearby.itemCount(in: "Open today") == 1)
            }
        }
    }

    private func updateFilterTitle() {
        filters.setTitle(appliedFilters == 0 ? "Filters" : "Filters  \(appliedFilters)", for: .normal)
        filters.backgroundColor = appliedFilters == 0 ? .clear : WorkshopStyle.mint
    }

    private func showFilters() {
        let sheet = FiltersViewController(applied: appliedFilters) { [weak self] count in
            guard let self else { return }
            appliedFilters = count
            updateFilterTitle()
            screen("feed-filtered") {
                try check("Filters.Applied", self.appliedFilters == 2 && self.filters.title(for: .normal) == "Filters  2"
                          && self.presentedViewController == nil)
            }
        }
        present(sheet, animated: false)
    }

    private func open(_ workshop: FeedPage.Card) {
        let profile = StudioProfileViewController(studio: workshop.studio, art: workshop.art)
        profile.finished = finished
        view.window?.rootViewController = profile
    }
}

final class FeedPage: UIViewController, UICollectionViewDelegate {
    enum Kind { case nearby, week }

    struct Card: Hashable {
        let title: String
        let studio: String
        let art: DiscoveryViewController.Workshop
        let craft: String
    }

    private let kind: Kind
    private let open: (Card) -> Void
    private var collection: UICollectionView!
    private var source: UICollectionViewDiffableDataSource<String, String>!
    private let featured = [
        Card(title: "Block print a coastline", studio: "Tide Press", art: .print, craft: "Printing"),
        Card(title: "Throw a clay cup", studio: "Ochre Studio", art: .clay, craft: "Ceramics"),
        Card(title: "Carve a stamp", studio: "Tide Press", art: .print, craft: "Printing"),
    ]
    private let crafts = ["All", "Printing", "Ceramics", "Weaving"]
    private let today = [("Morning wheel", "Ochre Studio", "Ceramics"), ("Lino basics", "Tide Press", "Printing"),
                         ("Rush seat repair", "Willow Works", "Weaving")]
    private let later = [("Glaze night", "Ochre Studio"), ("Two-colour prints", "Tide Press")]
    private(set) var selectedCraft = "All"
    private let empty = WorkshopStyle.label("Nothing booked this week.\nPull down to check again.", size: 16,
                                            color: WorkshopStyle.muted, lines: 2)

    init(kind: Kind, open: @escaping (Card) -> Void) {
        self.kind = kind
        self.open = open
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var sectionsShown: [String] { source.snapshot().sectionIdentifiers }
    func itemCount(in section: String) -> Int {
        let snapshot = source.snapshot()
        return snapshot.sectionIdentifiers.contains(section) ? snapshot.numberOfItems(inSection: section) : 0
    }
    var showsEmptyState: Bool { collection.backgroundView === empty && !empty.isHidden }

    override func viewDidLoad() {
        super.viewDidLoad()
        collection = UICollectionView(frame: view.bounds, collectionViewLayout: layout())
        collection.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collection.backgroundColor = WorkshopStyle.paper
        collection.delegate = self
        if kind == .nearby { collection.addGestureRecognizer(SlowFirstTouch()) }
        view.addSubview(collection)
        collection.register(SectionHeader.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
                            withReuseIdentifier: "header")
        let card = UICollectionView.CellRegistration<UICollectionViewCell, Card> { cell, _, item in
            cell.contentView.subviews.forEach { $0.removeFromSuperview() }
            cell.contentView.backgroundColor = .white
            cell.contentView.layer.cornerRadius = 16
            cell.contentView.clipsToBounds = true
            let art = UIImageView(image: DiscoveryViewController.banner(item.art))
            art.frame = CGRect(x: 0, y: 0, width: 300, height: 100)
            art.contentMode = .scaleAspectFill
            art.clipsToBounds = true
            cell.contentView.addSubview(art)
            let title = WorkshopStyle.label(item.title, size: 17, weight: .bold)
            title.frame = CGRect(x: 14, y: 106, width: 272, height: 22)
            cell.contentView.addSubview(title)
            let studio = WorkshopStyle.label(item.studio, size: 13, color: WorkshopStyle.muted)
            studio.frame = CGRect(x: 14, y: 128, width: 272, height: 18)
            cell.contentView.addSubview(studio)
            cell.accessibilityLabel = "\(item.title), \(item.studio)"
        }
        let chip = UICollectionView.CellRegistration<ChipCell, String> { cell, _, craft in cell.title.text = craft }
        let row = UICollectionView.CellRegistration<UICollectionViewListCell, String> { [weak self] cell, _, title in
            var content = UIListContentConfiguration.subtitleCell()
            content.text = title
            content.secondaryText = self?.studio(of: title)
            content.textProperties.font = .boldSystemFont(ofSize: 16)
            content.textProperties.color = WorkshopStyle.ink
            content.secondaryTextProperties.color = WorkshopStyle.muted
            cell.contentConfiguration = content
            cell.backgroundConfiguration = .clear()
        }
        source = UICollectionViewDiffableDataSource(collectionView: collection) { [weak self] view, path, item in
            guard let self else { return nil }
            switch self.source.snapshot().sectionIdentifiers[path.section] {
            case "Featured":
                return view.dequeueConfiguredReusableCell(using: card, for: path, item: self.featured.first { $0.title == item })
            case "Crafts": return view.dequeueConfiguredReusableCell(using: chip, for: path, item: item)
            default: return view.dequeueConfiguredReusableCell(using: row, for: path, item: item)
            }
        }
        source.supplementaryViewProvider = { [weak self] view, kind, path in
            let header = view.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "header", for: path) as? SectionHeader
            header?.title.text = self?.source.snapshot().sectionIdentifiers[path.section]
            return header
        }
        switch kind {
        case .nearby:
            var snapshot = NSDiffableDataSourceSnapshot<String, String>()
            snapshot.appendSections(["Featured", "Crafts", "Open today"])
            snapshot.appendItems(featured.map(\.title), toSection: "Featured")
            snapshot.appendItems(crafts, toSection: "Crafts")
            snapshot.appendItems(today.map(\.0), toSection: "Open today")
            source.apply(snapshot, animatingDifferences: false)
            collection.selectItem(at: IndexPath(item: 0, section: 1), animated: false, scrollPosition: [])
        case .week:
            var snapshot = NSDiffableDataSourceSnapshot<String, String>()
            snapshot.appendSections(["This week"])
            source.apply(snapshot, animatingDifferences: false)
            collection.backgroundView = empty
            empty.textAlignment = .center
            let refresh = UIRefreshControl()
            refresh.addAction(UIAction { [weak self] _ in self?.refresh() }, for: .valueChanged)
            collection.refreshControl = refresh
        }
    }

    private func studio(of title: String) -> String? {
        (today.first { $0.0 == title }?.1) ?? later.first { $0.0 == title }?.1
    }

    private func layout() -> UICollectionViewCompositionalLayout {
        let configuration = UICollectionViewCompositionalLayoutConfiguration()
        configuration.interSectionSpacing = 10
        let layout = UICollectionViewCompositionalLayout(sectionProvider: { [weak self] index, environment in
            guard let self, let source = self.source else { return nil }
            let name = source.snapshot().sectionIdentifiers[index]
            let section: NSCollectionLayoutSection
            switch name {
            case "Featured": section = self.carousel()
            case "Crafts":
                let size = NSCollectionLayoutSize(widthDimension: .estimated(88), heightDimension: .absolute(32))
                let group = NSCollectionLayoutGroup.horizontal(layoutSize: size, subitems: [NSCollectionLayoutItem(layoutSize: size)])
                section = NSCollectionLayoutSection(group: group)
                section.orthogonalScrollingBehavior = .continuous
                section.interGroupSpacing = 8
                section.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20)
            default:
                var list = UICollectionLayoutListConfiguration(appearance: .plain)
                list.backgroundColor = .clear
                list.showsSeparators = false
                section = .list(using: list, layoutEnvironment: environment)
                section.contentInsets.leading = 4
            }
            if name != "Crafts" {
                let size = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(30))
                let header = NSCollectionLayoutBoundarySupplementaryItem(
                    layoutSize: size, elementKind: UICollectionView.elementKindSectionHeader, alignment: .top)
                header.pinToVisibleBounds = true
                section.boundarySupplementaryItems = [header]
            }
            return section
        }, configuration: configuration)
        layout.register(TintedBackground.self, forDecorationViewOfKind: "tint")
        return layout
    }

    private func carousel() -> NSCollectionLayoutSection {
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1),
                                                                             heightDimension: .fractionalHeight(1)))
        let group = NSCollectionLayoutGroup.horizontal(
            layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(300), heightDimension: .absolute(150)), subitems: [item])
        let section = NSCollectionLayoutSection(group: group)
        section.orthogonalScrollingBehavior = .groupPaging
        section.interGroupSpacing = 12
        section.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 20, bottom: 14, trailing: 20)
        let tint = NSCollectionLayoutDecorationItem.background(elementKind: "tint")
        section.decorationItems = [tint]
        section.supplementariesFollowContentInsets = false
        // Cards away from the middle shrink a little, as a carousel shows which card it rests on.
        section.visibleItemsInvalidationHandler = { [weak self] items, offset, environment in
            let middle = offset.x + environment.container.contentSize.width / 2
            for item in items where item.representedElementCategory == .cell {
                let distance = min(abs(item.center.x - middle) / 300, 1)
                let scale = 1 - 0.08 * distance
                item.transform = CGAffineTransform(scaleX: scale, y: scale)
            }
            self?.carouselMoved(to: offset.x, items: items)
        }
        return section
    }

    private var pagedOnce = false

    // A group page is the group's width and the spacing after it.
    private func carouselMoved(to offset: CGFloat, items: [any NSCollectionLayoutVisibleItem]) {
        guard !pagedOnce, abs(offset - 312) < 0.5 else { return }
        pagedOnce = true
        let middle = items.first { $0.indexPath == IndexPath(item: 1, section: 0) }
        DispatchQueue.main.async {
            screen("feed-carousel") {
                try check("Feed.GroupPaging", abs((middle?.transform.a ?? 0) - 1) < 0.01)
            }
        }
    }

    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
        indexPath.section != 2
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let section = source.snapshot().sectionIdentifiers[indexPath.section]
        guard let item = source.itemIdentifier(for: indexPath) else { return }
        if section == "Featured" {
            collectionView.deselectItem(at: indexPath, animated: false)
            if let card = featured.first(where: { $0.title == item }) { open(card) }
            return
        }
        guard section == "Crafts" else { return }
        selectedCraft = item
        var snapshot = source.snapshot()
        snapshot.deleteItems(snapshot.itemIdentifiers(inSection: "Open today"))
        snapshot.appendItems(today.filter { item == "All" || $0.2 == item }.map(\.0), toSection: "Open today")
        source.apply(snapshot, animatingDifferences: false)
        screen("feed-" + item.lowercased()) {
            try check("Feed.ChipFilters", collectionView.indexPathsForSelectedItems == [indexPath]
                      && source.snapshot().itemIdentifiers(inSection: "Open today")
                         == today.filter { item == "All" || $0.2 == item }.map(\.0))
        }
    }

    private func refresh() {
        // As a reload would, the rows arrive after the gesture has ended.
        DispatchQueue.main.async { [self] in
            var snapshot = source.snapshot()
            snapshot.appendItems(later.map(\.0), toSection: "This week")
            source.apply(snapshot, animatingDifferences: false)
            empty.isHidden = true
            collection.refreshControl?.endRefreshing()
            screen("feed-refreshed") {
                try check("UIRefreshControl", collection.refreshControl?.isRefreshing == false && itemCount(in: "This week") == 2
                          && !showsEmptyState)
            }
        }
    }
}

private final class SectionHeader: UICollectionReusableView {
    let title = WorkshopStyle.label("", size: 13, weight: .bold, color: WorkshopStyle.muted)

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = WorkshopStyle.paper
        title.frame = CGRect(x: 20, y: 6, width: 300, height: 20)
        addSubview(title)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

private final class TintedBackground: UICollectionReusableView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = WorkshopStyle.mint
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

private final class ChipCell: UICollectionViewCell {
    let title = WorkshopStyle.label("", size: 14, weight: .bold)

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.layer.cornerRadius = 16
        title.textAlignment = .center
        title.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(title)
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            title.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14),
            title.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
        ])
        update()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isSelected: Bool { didSet { update() } }

    private func update() {
        contentView.backgroundColor = isSelected ? WorkshopStyle.ink : WorkshopStyle.mint
        title.textColor = isSelected ? .white : WorkshopStyle.ink
    }
}

/// Keeps the main thread busy for a moment when the first touch lands, as a slow frame does, then steps aside: the
/// suite's swipe on the carousel reaches the app as one batched move, as it does on a loaded device.
private final class SlowFirstTouch: UIGestureRecognizer {
    private var done = false

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if !done {
            done = true
            let end = ContinuousClock.now + .milliseconds(400)
            while ContinuousClock.now < end {}
        }
        state = .failed
    }
}
