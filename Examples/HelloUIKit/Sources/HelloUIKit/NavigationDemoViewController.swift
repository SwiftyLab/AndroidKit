import UIKit

/// Navigation: a large title that collapses as the list scrolls, a search controller that filters it, bar
/// button items (system glyphs, Edit, a custom view), a toolbar, and an appearance switch. Tapping a row
/// pushes a screen whose back button reads "Fruits"; swipe from the left edge or press Android back to
/// return. Show it with `UINavigationController(rootViewController: NavigationDemoViewController())`.
final class NavigationDemoViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UISearchResultsUpdating {
    private let tableView = UITableView(frame: .zero, style: .plain)
    private var fruits = ["Apple", "Apricot", "Avocado", "Banana", "Blackberry", "Blueberry", "Cantaloupe", "Cherry",
                          "Clementine", "Coconut", "Cranberry", "Date", "Dragon fruit", "Durian", "Elderberry", "Fig",
                          "Gooseberry", "Grape", "Grapefruit", "Guava", "Honeydew", "Jackfruit", "Kiwi", "Kumquat",
                          "Lemon", "Lime", "Lychee", "Mandarin", "Mango", "Mangosteen", "Nectarine", "Olive", "Orange",
                          "Papaya", "Passion fruit", "Peach", "Pear", "Persimmon", "Pineapple", "Plum", "Pomegranate",
                          "Quince", "Raspberry", "Starfruit", "Strawberry", "Tamarind", "Tangerine", "Watermelon"]
    private var shown: [String] = []
    private let search = UISearchController(searchResultsController: nil)
    private let countLabel = UILabel()
    private var tinted = false
    private var added = 0

    override func loadView() { view = tableView }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Fruits"
        shown = fruits
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "fruit")
        tableView.dataSource = self
        tableView.delegate = self

        navigationItem.largeTitleDisplayMode = .always
        // What the next screen's back button says.
        navigationItem.backButtonTitle = "Fruits"

        search.searchResultsUpdater = self
        search.obscuresBackgroundDuringPresentation = false
        search.searchBar.placeholder = "Search fruits"
        navigationItem.searchController = search

        let add = UIBarButtonItem(systemItem: .add, primaryAction: UIAction { [weak self] _ in self?.addFruit() })
        add.accessibilityLabel = "Add fruit"
        let style = UIBarButtonItem(title: "Style", primaryAction: UIAction { [weak self] _ in self?.toggleAppearance() })
        navigationItem.rightBarButtonItems = [add, style]
        navigationItem.leftBarButtonItem = editButtonItem

        countLabel.font = .systemFont(ofSize: 13)
        countLabel.textColor = .secondaryLabel
        toolbarItems = [
            UIBarButtonItem(systemItem: .refresh, primaryAction: UIAction { [weak self] _ in self?.reset() }),
            .flexibleSpace(),
            UIBarButtonItem(customView: countLabel),
            .flexibleSpace(),
            UIBarButtonItem(systemItem: .trash, primaryAction: UIAction { [weak self] _ in self?.removeLast() }),
        ]
        updateCount()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.navigationBar.prefersLargeTitles = true
        navigationController?.setToolbarHidden(false, animated: animated)
    }

    override func setEditing(_ editing: Bool, animated: Bool) {
        super.setEditing(editing, animated: animated)
        tableView.setEditing(editing, animated: animated)
    }

    // MARK: Actions

    private func addFruit() {
        added += 1
        fruits.insert("New fruit \(added)", at: 0)
        updateSearchResults(for: search)
    }

    private func removeLast() {
        guard !fruits.isEmpty else { return }
        fruits.removeLast()
        updateSearchResults(for: search)
    }

    private func reset() {
        added = 0
        fruits.removeAll { $0.hasPrefix("New fruit") }
        updateSearchResults(for: search)
    }

    /// Switches between the default bars and indigo ones with white text, on this screen only.
    private func toggleAppearance() {
        tinted.toggle()
        guard tinted else {
            navigationItem.standardAppearance = nil
            navigationItem.scrollEdgeAppearance = nil
            navigationItem.compactAppearance = nil
            return
        }
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = .systemIndigo
        appearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        appearance.largeTitleTextAttributes = [.foregroundColor: UIColor.white]
        appearance.buttonAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor.white]
        appearance.prominentButtonAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor.white]
        navigationItem.standardAppearance = appearance
        navigationItem.scrollEdgeAppearance = appearance
        navigationItem.compactAppearance = appearance
    }

    private func updateCount() {
        countLabel.text = "\(shown.count) of \(fruits.count) fruits"
        countLabel.sizeToFit()
    }

    // MARK: Search

    func updateSearchResults(for searchController: UISearchController) {
        let query = (searchController.searchBar.text ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        shown = query.isEmpty ? fruits : fruits.filter { $0.lowercased().contains(query) }
        tableView.reloadData()
        updateCount()
    }

    // MARK: Table

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { shown.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "fruit", for: indexPath)
        var content = cell.defaultContentConfiguration()
        content.text = shown[indexPath.row]
        cell.contentConfiguration = content
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        navigationController?.pushViewController(FruitViewController(name: shown[indexPath.row]), animated: true)
    }
}

/// A pushed screen: a small title, a prompt, a Done-style item, and buttons that hide the bars.
private final class FruitViewController: UIViewController {
    private let name: String

    init(name: String) {
        self.name = name
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        title = name
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.prompt = "Swipe from the left edge to go back"
        navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in
            self?.navigationController?.popViewController(animated: true)
        })
        toolbarItems = [.flexibleSpace(), UIBarButtonItem(systemItem: .action), .flexibleSpace()]

        let toggleBar = UIButton(type: .system)
        toggleBar.setTitle("Hide or show the navigation bar", for: .normal)
        toggleBar.addAction(UIAction { [weak self] _ in
            guard let nav = self?.navigationController else { return }
            nav.setNavigationBarHidden(!nav.isNavigationBarHidden, animated: true)
        }, for: .touchUpInside)
        let toggleToolbar = UIButton(type: .system)
        toggleToolbar.setTitle("Hide or show the toolbar", for: .normal)
        toggleToolbar.addAction(UIAction { [weak self] _ in
            guard let nav = self?.navigationController else { return }
            nav.setToolbarHidden(!nav.isToolbarHidden, animated: true)
        }, for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [toggleBar, toggleToolbar])
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
        ])
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if navigationController?.isNavigationBarHidden == true { navigationController?.setNavigationBarHidden(false, animated: animated) }
    }
}
