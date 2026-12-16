import UIKit

/// The container view controllers: a tab bar controller (badges, a navigation controller tab whose pushed
/// screen hides the bar, a scrolling tab for the scroll edge appearance), one with seven tabs and a More tab,
/// a page view controller with page dots, and a split view controller that collapses into one stack on a
/// phone held upright and shows its columns side by side when the window is wide (a phone held sideways).
final class ContainersDemoViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let table = UITableView(frame: .zero, style: .insetGrouped)

    private let demos: [(title: String, subtitle: String, make: () -> UIViewController)] = [
        ("Tab bar controller", "Four tabs with badges; one is a navigation controller", { ContainersDemo.makeTabBarController(tabCount: 4) }),
        ("Seven tabs", "The last ones move to the More tab", { ContainersDemo.makeTabBarController(tabCount: 7) }),
        ("Page view controller", "Swipe between pages, with page dots", { ContainersDemo.makePageViewController() }),
        ("Split view controller", "Collapsed when upright, side by side when wide", { ContainersDemo.makeSplitViewController() }),
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Containers"
        view.backgroundColor = .systemGroupedBackground
        table.dataSource = self
        table.delegate = self
        view.addSubview(table)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        table.frame = view.bounds
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { demos.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "demo") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "demo")
        cell.textLabel?.text = demos[indexPath.row].title
        cell.detailTextLabel?.text = demos[indexPath.row].subtitle
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let vc = demos[indexPath.row].make()
        vc.modalPresentationStyle = .fullScreen
        present(vc, animated: true)
    }
}

/// The demo's screens.
@MainActor enum ContainersDemo {
    static func doneButton() -> UIBarButtonItem {
        UIBarButtonItem(systemItem: .done, primaryAction: UIAction { _ in
            // The button's view controller is inside the presented container: dismiss that.
            Presented.current?.dismiss(animated: true)
        })
    }

    /// The container on screen, for the Done buttons.
    @MainActor enum Presented {
        static weak var current: UIViewController?
    }

    // MARK: Tab bar

    static func makeTabBarController(tabCount: Int) -> UITabBarController {
        let tabs = UITabBarController()
        var controllers: [UIViewController] = []

        let home = ListViewController(rows: ["Push a screen", "Push a screen that hides the tab bar", "Hide the tab bar", "Show the tab bar"])
        home.title = "Home"
        home.navigationItem.leftBarButtonItem = doneButton()
        let homeNav = UINavigationController(rootViewController: home)
        homeNav.tabBarItem = UITabBarItem(title: "Home", image: Glyph.house, tag: 0)
        home.onSelect = { [weak tabs] row, vc in
            switch row {
            case 0, 1:
                let next = ColorViewController(color: row == 0 ? .systemTeal : .systemOrange,
                                               text: row == 0 ? "The tab bar stays" : "No tab bar here: go back to see it slide in")
                next.hidesBottomBarWhenPushed = row == 1
                vc.navigationController?.pushViewController(next, animated: true)
            case 2: tabs?.setTabBarHidden(true, animated: true)
            default: tabs?.setTabBarHidden(false, animated: true)
            }
        }
        controllers.append(homeNav)

        let inbox = ListViewController(rows: (1...40).map { "Message \($0)" })
        inbox.title = "Inbox"
        inbox.tabBarItem = UITabBarItem(title: "Inbox", image: Glyph.envelope, tag: 1)
        inbox.tabBarItem.badgeValue = "3"
        inbox.onSelect = { _, vc in
            // Reading a message clears one from the badge.
            let count = Int(vc.tabBarItem.badgeValue ?? "") ?? 0
            vc.tabBarItem.badgeValue = count > 1 ? "\(count - 1)" : nil
        }
        controllers.append(inbox)

        let favorites = ColorViewController(color: .systemYellow, text: "A system item with a blue badge")
        favorites.tabBarItem = UITabBarItem(tabBarSystemItem: .favorites, tag: 2)
        favorites.tabBarItem.badgeValue = "New"
        favorites.tabBarItem.badgeColor = .systemBlue
        controllers.append(favorites)

        let settings = ColorViewController(color: .systemGray5, text: "Settings")
        settings.tabBarItem = UITabBarItem(title: "Settings", image: Glyph.gear, selectedImage: Glyph.gearFilled)
        controllers.append(settings)

        let more: [(String, UITabBarItem.SystemItem, UIColor)] = [
            ("Search", .search, .systemPurple), ("History", .history, .systemGreen), ("Downloads", .downloads, .systemPink),
        ]
        for (title, item, color) in more.prefix(max(0, tabCount - 4)) {
            let vc = ColorViewController(color: color, text: title)
            vc.tabBarItem = UITabBarItem(tabBarSystemItem: item, tag: controllers.count)
            controllers.append(vc)
        }
        if tabCount > 4 {
            // A Done button for the More tab, which has no Home tab bar button of its own.
            tabs.moreNavigationController.viewControllers.first?.navigationItem.leftBarButtonItem = doneButton()
        }
        tabs.viewControllers = controllers
        Presented.current = tabs
        return tabs
    }

    // MARK: Pages

    static func makePageViewController() -> UIViewController {
        let pvc = PagesViewController(transitionStyle: .scroll, navigationOrientation: .horizontal, options: [.interPageSpacing: 16])
        let pages = pvc.source
        pvc.dataSource = pages
        pvc.delegate = pages
        pvc.view.backgroundColor = .systemBackground
        pvc.setViewControllers([pages.pages[0]], direction: .forward, animated: false)
        pvc.title = "Page 1"
        pvc.navigationItem.leftBarButtonItem = doneButton()
        pvc.navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Next", primaryAction: UIAction { [weak pvc] _ in
            guard let pvc, let current = pvc.viewControllers?.first,
                  let next = pages.pageViewController(pvc, viewControllerAfter: current) ?? pages.pages.first else { return }
            let forward = pages.pages.firstIndex(of: next)! > pages.pages.firstIndex(of: current)!
            pvc.setViewControllers([next], direction: forward ? .forward : .reverse, animated: true) { _ in pages.updateTitle(pvc) }
        })
        let nav = UINavigationController(rootViewController: pvc)
        Presented.current = nav
        return nav
    }

    final class PageSource: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        let pages: [UIViewController] = [
            (UIColor.systemBlue, "Swipe left"), (.systemGreen, "Page two"), (.systemOrange, "Page three"), (.systemPink, "The last page"),
        ].map { ColorViewController(color: $0.0, text: $0.1, inset: true) }

        func pageViewController(_ pageViewController: UIPageViewController, viewControllerBefore viewController: UIViewController) -> UIViewController? {
            guard let i = pages.firstIndex(of: viewController), i > 0 else { return nil }
            return pages[i - 1]
        }

        func pageViewController(_ pageViewController: UIPageViewController, viewControllerAfter viewController: UIViewController) -> UIViewController? {
            guard let i = pages.firstIndex(of: viewController), i + 1 < pages.count else { return nil }
            return pages[i + 1]
        }

        func presentationCount(for pageViewController: UIPageViewController) -> Int { pages.count }

        func presentationIndex(for pageViewController: UIPageViewController) -> Int {
            pageViewController.viewControllers?.first.flatMap { pages.firstIndex(of: $0) } ?? 0
        }

        func pageViewController(_ pageViewController: UIPageViewController, didFinishAnimating finished: Bool,
                                previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
            if completed { updateTitle(pageViewController) }
        }

        func updateTitle(_ pvc: UIPageViewController) {
            pvc.title = "Page \(presentationIndex(for: pvc) + 1)"
        }
    }

    // MARK: Split view

    static func makeSplitViewController() -> UISplitViewController {
        let split = UISplitViewController(style: .doubleColumn)
        let colors: [(String, UIColor)] = [
            ("Blue", .systemBlue), ("Green", .systemGreen), ("Indigo", .systemIndigo), ("Orange", .systemOrange),
            ("Pink", .systemPink), ("Purple", .systemPurple), ("Red", .systemRed), ("Teal", .systemTeal),
        ]
        let list = ListViewController(rows: colors.map(\.0))
        list.title = "Colors"
        list.navigationItem.rightBarButtonItem = doneButton()
        list.onSelect = { row, vc in
            let detail = ColorViewController(color: colors[row].1, text: colors[row].0)
            detail.title = colors[row].0
            vc.showDetailViewController(detail, sender: nil)
        }
        let first = ColorViewController(color: .systemGray, text: "Pick a color")
        first.title = SplitDelegate.placeholderTitle
        split.setViewController(list, for: .primary)
        split.setViewController(first, for: .secondary)
        split.preferredDisplayMode = .oneBesideSecondary
        split.delegate = SplitDelegate.shared
        Presented.current = split
        return split
    }

    /// Starts a collapsed split view controller on its list, as apps do: iOS would show the secondary column.
    final class SplitDelegate: UISplitViewControllerDelegate {
        static let shared = SplitDelegate()
        func splitViewController(_ svc: UISplitViewController,
                                 topColumnForCollapsingToProposedTopColumn proposedTopColumn: UISplitViewController.Column) -> UISplitViewController.Column {
            // Keep a detail the user opened on top; before that, the list.
            svc.viewController(for: .secondary)?.title == SplitDelegate.placeholderTitle ? .primary : proposedTopColumn
        }
        static let placeholderTitle = "Pick a color"
    }
}

/// A page view controller that keeps its data source (which it holds weakly).
private final class PagesViewController: UIPageViewController {
    let source = ContainersDemo.PageSource()
}

/// A plain list whose rows call `onSelect`.
private final class ListViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let rows: [String]
    private let table = UITableView(frame: .zero, style: .plain)
    var onSelect: ((Int, UIViewController) -> Void)?

    init(rows: [String]) {
        self.rows = rows
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        table.dataSource = self
        table.delegate = self
        view.addSubview(table)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        table.frame = view.bounds
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "row") ?? UITableViewCell(style: .default, reuseIdentifier: "row")
        cell.textLabel?.text = rows[indexPath.row]
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        onSelect?(indexPath.row, self)
    }
}

/// A screen of one color with a centered caption.
private final class ColorViewController: UIViewController {
    private let color: UIColor
    private let text: String
    private let inset: Bool

    init(color: UIColor, text: String, inset: Bool = false) {
        self.color = color
        self.text = text
        self.inset = inset
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let card = UIView()
        card.backgroundColor = color
        card.layer.cornerRadius = inset ? 24 : 0
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)
        view.backgroundColor = inset ? .systemBackground : color
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .title2)
        label.textColor = .white
        label.numberOfLines = 0
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(label)
        let margin: CGFloat = inset ? 24 : 0
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: margin),
            card.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -margin),
            card.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: margin),
            card.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -margin),
            label.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            label.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            label.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
        ])
    }
}

/// Tab bar glyphs, drawn as templates since SF Symbols aren't available on Android.
@MainActor private enum Glyph {
    static let house = draw { _ in
        let roof = UIBezierPath()
        roof.move(to: CGPoint(x: 2, y: 13))
        roof.addLine(to: CGPoint(x: 14, y: 3))
        roof.addLine(to: CGPoint(x: 26, y: 13))
        roof.lineWidth = 2.4
        roof.lineCapStyle = .round
        roof.lineJoinStyle = .round
        roof.stroke()
        UIBezierPath(roundedRect: CGRect(x: 6, y: 12, width: 16, height: 13), cornerRadius: 2).fill()
    }

    static let envelope = draw { _ in
        let body = UIBezierPath(roundedRect: CGRect(x: 2, y: 6, width: 24, height: 17), cornerRadius: 3)
        body.lineWidth = 2.2
        body.stroke()
        let flap = UIBezierPath()
        flap.move(to: CGPoint(x: 3, y: 8))
        flap.addLine(to: CGPoint(x: 14, y: 16))
        flap.addLine(to: CGPoint(x: 25, y: 8))
        flap.lineWidth = 2.2
        flap.lineJoinStyle = .round
        flap.stroke()
    }

    static let gear = gearImage(filled: false)
    static let gearFilled = gearImage(filled: true)

    private static func gearImage(filled: Bool) -> UIImage {
        draw { _ in
            let c = CGPoint(x: 14, y: 14)
            let teeth = UIBezierPath()
            for i in 0..<8 {
                let a = CGFloat(i) * .pi / 4
                let tooth = UIBezierPath(roundedRect: CGRect(x: -2.5, y: -12.5, width: 5, height: 6), cornerRadius: 1)
                tooth.apply(CGAffineTransform(rotationAngle: a).concatenating(CGAffineTransform(translationX: c.x, y: c.y)))
                teeth.append(tooth)
            }
            teeth.fill()
            let ring = UIBezierPath(ovalIn: CGRect(x: 5, y: 5, width: 18, height: 18))
            if filled {
                // A disc with a hole in the middle.
                ring.append(UIBezierPath(ovalIn: CGRect(x: 10.5, y: 10.5, width: 7, height: 7)))
                ring.usesEvenOddFillRule = true
                ring.fill()
            } else {
                ring.lineWidth = 3
                ring.append(UIBezierPath(ovalIn: CGRect(x: 6.5, y: 6.5, width: 15, height: 15)))
                ring.stroke()
            }
        }
    }

    private static func draw(_ actions: @escaping (UIGraphicsImageRendererContext) -> Void) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 28, height: 28)).image { context in
            UIColor.black.setFill()
            UIColor.black.setStroke()
            actions(context)
        }.withRenderingMode(.alwaysTemplate)
    }
}
