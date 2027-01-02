import UIKit

/// Filters in a sheet of its own: a custom presentation controller dims what's behind and dismisses on a tap there.
/// The table is fed by a diffable data source; its sort control, price slider and craft checkmarks keep a live count
/// on the apply button, "Show 3 more" expands the crafts by changing the snapshot, and "Clear all" resets them.
final class FiltersViewController: UIViewController, UIViewControllerTransitioningDelegate, UITableViewDelegate {
    static let shownCrafts = ["Printing", "Ceramics", "Weaving"]
    static let moreCrafts = ["Dyeing", "Bookbinding", "Glass"]

    private let apply: (Int) -> Void
    private let table = UITableView(frame: .zero, style: .plain)
    private var source: FilterSource!
    private let sort = UISegmentedControl(items: ["Nearest", "Top rated", "Price"])
    private let price = UISlider()
    private let priceLabel = WorkshopStyle.label("Up to $100", size: 15)
    private let applyButton = WorkshopStyle.primary("Show results")
    private var checked: Set<String> = []
    private(set) var didApply = false
    private(set) var expanded = false
    private let startingCount: Int

    init(applied: Int, apply: @escaping (Int) -> Void) {
        self.apply = apply
        startingCount = applied
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .custom
        transitioningDelegate = self
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var count: Int { (sort.selectedSegmentIndex > 0 ? 1 : 0) + (price.value < 100 ? 1 : 0) + checked.count }

    func presentationController(forPresented presented: UIViewController, presenting: UIViewController?,
                                source: UIViewController) -> UIPresentationController? {
        FiltersPresentation(presentedViewController: presented, presenting: presenting)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        view.layer.cornerRadius = 24
        view.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        let title = WorkshopStyle.label("Filters", size: 20, weight: .bold)
        title.frame = CGRect(x: 20, y: 18, width: 200, height: 28)
        view.addSubview(title)
        let clear = UIButton(type: .system)
        clear.setTitle("Clear all", for: .normal)
        clear.setTitleColor(WorkshopStyle.clay, for: .normal)
        clear.titleLabel?.font = .boldSystemFont(ofSize: 15)
        clear.frame = CGRect(x: 240, y: 16, width: 100, height: 32)
        clear.contentHorizontalAlignment = .right
        clear.addAction(UIAction { [weak self] _ in self?.clearAll() }, for: .touchUpInside)
        view.addSubview(clear)

        table.frame = CGRect(x: 0, y: 56, width: 360, height: 276)
        table.rowHeight = 44
        table.sectionHeaderHeight = 28
        table.delegate = self
        table.register(UITableViewCell.self, forCellReuseIdentifier: "row")
        view.addSubview(table)
        sort.selectedSegmentIndex = 0
        sort.addAction(UIAction { [weak self] _ in self?.changed("filters-sort") }, for: .valueChanged)
        price.minimumValue = 20
        price.maximumValue = 100
        price.value = 100
        price.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            priceLabel.text = "Up to $\(Int(price.value))"
        }, for: .valueChanged)
        source = FilterSource(tableView: table) { [weak self] table, path, item in
            let cell = table.dequeueReusableCell(withIdentifier: "row", for: path)
            // Only the controls this provider added: the cell's own labels live in its content view too.
            for control in [self?.sort, self?.price, self?.priceLabel] where control?.superview === cell.contentView {
                control?.removeFromSuperview()
            }
            cell.textLabel?.text = nil
            cell.accessoryType = .none
            cell.selectionStyle = .none
            guard let self else { return cell }
            switch item {
            case "sort":
                sort.frame = CGRect(x: 20, y: 6, width: 320, height: 32)
                cell.contentView.addSubview(sort)
            case "price":
                priceLabel.frame = CGRect(x: 20, y: 0, width: 110, height: 44)
                price.frame = CGRect(x: 130, y: 7, width: 210, height: 30)
                cell.contentView.addSubview(priceLabel)
                cell.contentView.addSubview(price)
            case "more":
                cell.textLabel?.text = "Show 3 more"
                cell.textLabel?.textColor = WorkshopStyle.clay
                cell.textLabel?.font = .boldSystemFont(ofSize: 15)
            default:
                cell.textLabel?.text = item
                cell.textLabel?.textColor = WorkshopStyle.ink
                cell.textLabel?.font = .systemFont(ofSize: 16)
                cell.accessoryType = checked.contains(item) ? .checkmark : .none
            }
            return cell
        }
        source.apply(snapshot(), animatingDifferences: false)

        applyButton.frame = CGRect(x: 20, y: 340, width: 320, height: 52)
        applyButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let count = count
            didApply = true
            dismiss(animated: false) { self.apply(count) }
        }, for: .touchUpInside)
        view.addSubview(applyButton)
        updateApply()
    }

    private var reported = false

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !reported else { return }
        reported = true
        let container = presentationController?.containerView
        screen("filters") {
            try check("UIPresentationController", presentationController is FiltersPresentation
                      && container.map { descendants(of: $0, DimmingView.self).count == 1 } == true
                      && abs(view.frame.minY - (container?.bounds.height ?? 0) * 0.3) < 1)
            try check("Filters.StartsEmpty", count == 0 && startingCount == 0 && applyButton.title(for: .normal) == "Show results"
                      && source.snapshot().itemIdentifiers(inSection: "Crafts") == Self.shownCrafts + ["more"])
        }
    }

    private func snapshot() -> NSDiffableDataSourceSnapshot<String, String> {
        var snapshot = NSDiffableDataSourceSnapshot<String, String>()
        snapshot.appendSections(["Sort by", "Price", "Crafts"])
        snapshot.appendItems(["sort"], toSection: "Sort by")
        snapshot.appendItems(["price"], toSection: "Price")
        snapshot.appendItems(Self.shownCrafts + (expanded ? Self.moreCrafts : ["more"]), toSection: "Crafts")
        return snapshot
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard let item = source.itemIdentifier(for: indexPath) else { return }
        if item == "more" {
            expanded = true
            source.apply(snapshot(), animatingDifferences: false)
            screen("filters-expanded") {
                try check("Filters.ExpandBySnapshot", source.snapshot().numberOfItems(inSection: "Crafts") == 6
                          && tableView.numberOfRows(inSection: 2) == 6)
            }
            return
        }
        guard Self.shownCrafts.contains(item) || Self.moreCrafts.contains(item) else { return }
        if checked.contains(item) { checked.remove(item) } else { checked.insert(item) }
        var snapshot = source.snapshot()
        snapshot.reconfigureItems([item])
        source.apply(snapshot, animatingDifferences: false)
        changed("filters-craft")
    }

    private func changed(_ name: String) {
        updateApply()
        screen(name) {
            try check(name == "filters-sort" ? "Filters.SortCounts" : "Filters.CraftCounts",
                      applyButton.title(for: .normal) == "Apply \(count) filter\(count == 1 ? "" : "s")")
        }
    }

    private func updateApply() {
        applyButton.setTitle(count == 0 ? "Show results" : "Apply \(count) filter\(count == 1 ? "" : "s")", for: .normal)
    }

    private func clearAll() {
        checked = []
        sort.selectedSegmentIndex = 0
        price.value = 100
        priceLabel.text = "Up to $100"
        var snapshot = source.snapshot()
        snapshot.reconfigureItems(snapshot.itemIdentifiers(inSection: "Crafts"))
        source.apply(snapshot, animatingDifferences: false)
        updateApply()
        screen("filters-cleared") {
            try check("Filters.ClearAll", count == 0 && applyButton.title(for: .normal) == "Show results"
                      && table.visibleCells.allSatisfy { $0.accessoryType == .none } && expanded)
        }
    }
}

private final class FilterSource: UITableViewDiffableDataSource<String, String> {
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        snapshot().sectionIdentifiers[section]
    }
}

final class DimmingView: UIControl {}

/// Dims the screen behind the filters, which take the lower 70% of it. A tap on the dimmed part dismisses them.
private final class FiltersPresentation: UIPresentationController {
    private let dimming = DimmingView()

    override var frameOfPresentedViewInContainerView: CGRect {
        guard let bounds = containerView?.bounds else { return .zero }
        return CGRect(x: 0, y: bounds.height * 0.3, width: bounds.width, height: bounds.height * 0.7)
    }

    override func presentationTransitionWillBegin() {
        guard let containerView else { return }
        dimming.frame = containerView.bounds
        dimming.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        dimming.addAction(UIAction { [weak self] _ in self?.presentedViewController.dismiss(animated: false) },
                          for: .touchUpInside)
        containerView.insertSubview(dimming, at: 0)
    }

    override func dismissalTransitionDidEnd(_ completed: Bool) {
        guard completed else { return }
        dimming.removeFromSuperview()
        let presenting = presentingViewController
        let applied = (presentedViewController as? FiltersViewController)?.didApply ?? false
        if !applied, let feed = presenting as? FeedViewController, feed.presentedViewController == nil {
            screen("filters-cancelled") {
                try check("Filters.DimmingDismiss", dimming.superview == nil && feed.appliedFilters == 0)
            }
        }
    }

    override func containerViewWillLayoutSubviews() {
        presentedView?.frame = frameOfPresentedViewInContainerView
        dimming.frame = containerView?.bounds ?? .zero
    }
}
