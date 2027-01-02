import UIKit

/// Both tabs own a navigation stack. The host switches tabs while a detail is still visible,
/// then uses Android Back and the navigation bar's back button on different stacks.
final class StudioTabs: UITabBarController, UITabBarControllerDelegate, UINavigationControllerDelegate {
    private let directory = StudioDirectory(style: .plain)
    private let saved = UIViewController()
    private lazy var places = UINavigationController(rootViewController: directory)
    private lazy var visits = UINavigationController(rootViewController: saved)
    private weak var detail: UIViewController?
    private weak var pass: UIViewController?
    private var selections: [Int] = []
    private var returningFromPass = false
    private var returningFromDetail = false

    func start(in window: UIWindow) {
        directory.title = "Studios"
        directory.navigationItem.backButtonTitle = "Studios"
        directory.navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Next", primaryAction: UIAction { [weak self] _ in
            self?.finish()
        })
        directory.open = { [weak self] name in self?.open(name) }
        places.tabBarItem = UITabBarItem(title: "Studios", image: tabIcon(calendar: false), tag: 1)
        visits.tabBarItem = UITabBarItem(title: "Visits", image: tabIcon(calendar: true), tag: 2)
        saved.title = "Upcoming visits"
        saved.view.backgroundColor = .systemBackground
        visitCard(in: saved, title: "Tide Press", subtitle: "Saturday 18 May   /   10:00", artwork: false)
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 28, y: 170, width: 304, height: 56)
        button.setTitle("Open visit pass", for: .normal)
        button.backgroundColor = UIColor(red: 0.07, green: 0.24, blue: 0.23, alpha: 1)
        button.setTitleColor(.white, for: .normal)
        button.layer.cornerRadius = 12
        button.addAction(UIAction { [weak self] _ in self?.openPass() }, for: .touchUpInside)
        saved.view.addSubview(button)
        viewControllers = [places, visits]
        delegate = self
        places.delegate = self
        visits.delegate = self
        window.rootViewController = self
        window.layoutIfNeeded()
        report("screen studios")
    }

    private func tabIcon(calendar: Bool) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24)).image { context in
            UIColor.black.setFill()
            if calendar {
                UIBezierPath(roundedRect: CGRect(x: 3, y: 5, width: 18, height: 16), cornerRadius: 3).stroke()
                context.fill(CGRect(x: 3, y: 9, width: 18, height: 2))
                for x in [7, 15] {
                    context.fill(CGRect(x: x, y: 2, width: 2, height: 5))
                    context.fill(CGRect(x: x, y: 14, width: 2, height: 2))
                }
            } else {
                for x in [3, 13] {
                    for y in [3, 13] {
                        UIBezierPath(roundedRect: CGRect(x: x, y: y, width: 8, height: 8), cornerRadius: 2).fill()
                    }
                }
            }
        }.withRenderingMode(.alwaysTemplate)
    }

    private func visitCard(in page: UIViewController, title: String, subtitle: String, artwork: Bool) {
        let top: CGFloat = artwork ? 234 : 92
        if artwork {
            let print = UIImageView(image: DiscoveryViewController.banner(.print))
            print.frame.origin = CGPoint(x: 20, y: 92)
            print.clipsToBounds = true
            print.layer.cornerRadius = 16
            page.view.addSubview(print)
        }
        let heading = UILabel(frame: CGRect(x: 28, y: top, width: 304, height: 32))
        heading.text = title
        heading.font = .boldSystemFont(ofSize: 22)
        page.view.addSubview(heading)
        let detail = UILabel(frame: CGRect(x: 28, y: top + 34, width: 304, height: 24))
        detail.font = .systemFont(ofSize: 15)
        detail.textColor = .secondaryLabel
        detail.text = subtitle
        page.view.addSubview(detail)
    }

    private func open(_ name: String) {
        let page = UIViewController()
        page.title = name
        page.view.backgroundColor = .systemBackground
        visitCard(in: page, title: "Block print a coastline", subtitle: "One visit on Saturday   /   90 min", artwork: true)
        detail = page
        visits.tabBarItem.badgeValue = "1"
        places.pushViewController(page, animated: false)
        do {
            try check("UITableViewController", name == "Tide Press" && directory.tableView.indexPathForSelectedRow?.row == 0)
            try check("UINavigationBar", places.navigationBar.topItem === page.navigationItem
                      && places.navigationBar.backItem === directory.navigationItem && page.title == name)
            report("screen studio-detail")
        } catch { report("FAIL \(error)") }
    }

    func tabBarController(_ tabBarController: UITabBarController, shouldSelect viewController: UIViewController) -> Bool {
        selections.append(viewController.tabBarItem.tag)
        return true
    }

    func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        do {
            if viewController === visits {
                try check("UITabBar", tabBar.selectedItem === visits.tabBarItem && visits.tabBarItem.badgeValue == "1"
                          && selectedIndex == 1 && selections == [2])
                visits.tabBarItem.badgeValue = nil
                report("screen visits")
            } else {
                try check("UITabBarController", selectedViewController === places && selections == [2, 1]
                          && places.visibleViewController === detail && detail?.view.window != nil
                          && visits.tabBarItem.badgeValue == nil && saved.view.window == nil)
                returningFromDetail = true
                report("screen studio-restored")
            }
        } catch { report("FAIL \(error)") }
    }

    private func openPass() {
        let page = UIViewController()
        page.title = "Visit pass"
        page.hidesBottomBarWhenPushed = true
        page.view.backgroundColor = .systemBackground
        visitCard(in: page, title: "Tide Press   /   1 guest", subtitle: "Saturday 18 May   /   10:00 – 11:30", artwork: true)
        pass = page
        visits.pushViewController(page, animated: false)
        view.layoutIfNeeded()
        do {
            try check("UIKit.HiddenBottomBar", tabBar.frame.minY >= view.bounds.maxY
                      && visits.topViewController === page && page.tabBarController === self)
            returningFromPass = true
            report("screen visit-pass")
        } catch { report("FAIL \(error)") }
    }

    func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController,
                              animated: Bool) {
        do {
            if returningFromPass && viewController === saved {
                returningFromPass = false
                try check("UIKit.AndroidBack", visits.viewControllers.count == 1 && pass?.parent == nil
                          && places.topViewController === detail)
                report("screen visit-return")
            } else if returningFromDetail && viewController === directory {
                returningFromDetail = false
                try check("UINavigationController", places.viewControllers.count == 1 && detail?.parent == nil
                          && places.navigationBar.topItem === directory.navigationItem && places.navigationBar.backItem == nil)
                report("screen directory-return")
            }
        } catch { report("FAIL \(error)") }
    }

    private func finish() {
        do {
            try check("UIBarButtonItem", directory.navigationItem.rightBarButtonItem?.title == "Next"
                      && tabBar.frame.minY < view.bounds.maxY && directory.tableView.indexPathForSelectedRow == nil)
            guard let window = view.window else { return }
            let feed = FeedViewController()
            feed.finished = { [weak window] in window?.rootViewController = DiscoveryViewController() }
            window.rootViewController = feed
        } catch { report("FAIL \(error)") }
    }
}

private final class StudioDirectory: UITableViewController, UISearchControllerDelegate, UISearchResultsUpdating {
    var open: ((String) -> Void)?
    private let catalog = [("Tide Press", "Printmaking"), ("Ochre Studio", "Ceramics"), ("Willow Works", "Basketry")]
    private lazy var studios = catalog
    private let search = UISearchController(searchResultsController: nil)

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.rowHeight = 76
        search.delegate = self
        search.searchResultsUpdater = self
        search.obscuresBackgroundDuringPresentation = false
        search.searchBar.placeholder = "Search studios"
        navigationItem.searchController = search
        navigationItem.hidesSearchBarWhenScrolling = false
    }

    func didPresentSearchController(_ searchController: UISearchController) {
        report("screen searching")
    }

    func updateSearchResults(for searchController: UISearchController) {
        let query = searchController.searchBar.text?.lowercased() ?? ""
        studios = query.isEmpty ? catalog : catalog.filter { $0.0.lowercased().contains(query) }
        tableView.reloadData()
        // The keyboard's first letter, which the suite deletes once it's in the field.
        if query == "z" { report("screen search-typed") }
        if query == "ochre" {
            do {
                try check("UISearchController", searchController.isActive && searchController.searchBar.showsCancelButton
                          && studios.map { $0.0 } == ["Ochre Studio"] && tableView.numberOfRows(inSection: 0) == 1)
                report("screen filtered")
            } catch { report("FAIL \(error)") }
        }
    }

    func didDismissSearchController(_ searchController: UISearchController) {
        do {
            try check("UISearchResultsUpdating", !searchController.isActive && studios.count == catalog.count
                      && (searchController.searchBar.text ?? "").isEmpty && !searchController.searchBar.showsCancelButton)
            report("screen search-dismissed")
        } catch { report("FAIL \(error)") }
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { studios.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.text = studios[indexPath.row].0
        cell.detailTextLabel?.text = studios[indexPath.row].1
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        open?(studios[indexPath.row].0)
    }
}
