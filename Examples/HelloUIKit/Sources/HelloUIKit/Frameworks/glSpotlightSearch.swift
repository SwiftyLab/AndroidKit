import CoreSpotlight
import UIKit

/// Indexes a few sample notes in the app's Spotlight index, then searches them: as the user types, with CSUserQuery
/// (ranked results and suggestions), or with a query string such as `rating >= 4`. Tapping a result counts as
/// picking it, which ranks it higher next time.
final class GlSpotlightSearchViewController: UITableViewController, UISearchResultsUpdating {
    private static let domain = "demo.notes"
    private static let notes: [(id: String, title: String, text: String, keywords: [String], rating: Int)] = [
        ("n1", "Grocery list", "Apples, oat milk, basil and coffee beans", ["shopping", "food"], 3),
        ("n2", "Garden plan", "Tomatoes along the fence, basil by the door", ["garden", "spring"], 5),
        ("n3", "Trip to the coast", "Book the ferry and pack the camera", ["travel", "summer"], 4),
        ("n4", "Café ideas", "A quiet corner café with good coffee", ["coffee", "places"], 2),
        ("n5", "Reading list", "Three novels and a gardening guide", ["books"], 4),
        ("n6", "Workout", "Run on Monday, swim on Thursday", ["health"], 1),
    ]

    private let search = UISearchController(searchResultsController: nil)
    private let mode = UISegmentedControl(items: ["Typed text", "Query string"])
    private var suggestions: [CSSuggestion] = []
    private var results: [CSSearchableItem] = []
    private var status = "Index the notes, then search."
    private var userItems: [CSUserQuery.Item] = []
    private var query: CSSearchQuery?
    private var task: Task<Void, Never>?

    init() { super.init(style: .insetGrouped) }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "row")
        search.searchResultsUpdater = self
        search.obscuresBackgroundDuringPresentation = false
        search.searchBar.placeholder = "Search notes"
        // Query strings name attributes in lowercase: keep the keyboard from capitalizing or correcting them.
        search.searchBar.autocapitalizationType = .none
        search.searchBar.autocorrectionType = .no
        navigationItem.searchController = search
        mode.selectedSegmentIndex = 0
        mode.addAction(UIAction { [weak self] _ in self?.runSearch() }, for: .valueChanged)
        navigationItem.titleView = mode
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(title: "Index", primaryAction: UIAction { [weak self] _ in self?.indexNotes() }),
            UIBarButtonItem(title: "Clear", primaryAction: UIAction { [weak self] _ in self?.clearNotes() }),
        ]
    }

    private func indexNotes() {
        let items = Self.notes.map { note -> CSSearchableItem in
            let attributes = CSSearchableItemAttributeSet(contentType: .text)
            attributes.title = note.title
            attributes.contentDescription = note.text
            attributes.keywords = note.keywords
            attributes.rating = NSNumber(value: note.rating)
            attributes.contentModificationDate = Date()
            return CSSearchableItem(uniqueIdentifier: note.id, domainIdentifier: Self.domain, attributeSet: attributes)
        }
        let index = CSSearchableIndex.default()
        Task {
            do {
                // A batch: the items and the client state are saved together.
                index.beginIndexBatch()
                index.indexSearchableItems(items, completionHandler: nil)
                try await index.endIndexBatch(withClientState: Data("indexed \(Date())".utf8))
                let saved = try await index.fetchLastClientState()
                status = "Indexed \(items.count) notes. Client state: \(String(decoding: saved, as: UTF8.self))"
            } catch {
                status = "Indexing failed: \(error)"
            }
            runSearch()
        }
    }

    private func clearNotes() {
        Task {
            do {
                try await CSSearchableIndex.default().deleteSearchableItems(withDomainIdentifiers: [Self.domain])
                status = "Deleted the notes from the index."
            } catch {
                status = "Deleting failed: \(error)"
            }
            runSearch()
        }
    }

    func updateSearchResults(for searchController: UISearchController) { runSearch() }

    private func runSearch() {
        query?.cancel()
        task?.cancel()
        let text = search.searchBar.text ?? ""
        suggestions = []
        if mode.selectedSegmentIndex == 0 {
            // The async sequence: suggestions, then items, which userEngaged(_:visibleItems:interaction:) takes.
            let context = CSUserQueryContext()
            context.fetchAttributes = ["title", "contentDescription", "rating"]
            context.filterQueries = ["domainIdentifier == \"\(Self.domain)\""]
            context.enableRankedResults = true
            context.maxSuggestionCount = 3
            let userQuery = CSUserQuery(userQueryString: text, userQueryContext: context)
            query = userQuery
            task = Task { [weak self] in
                var suggestions: [CSSuggestion] = []
                var items: [CSUserQuery.Item] = []
                do {
                    for try await response in userQuery.responses {
                        switch response {
                        case .suggestion(let suggestion): suggestions.append(suggestion.suggestion)
                        case .item(let item): items.append(item)
                        }
                    }
                } catch {
                    self?.show([], [], status: "Query failed: \(error)")
                    return
                }
                self?.show(suggestions, items, status: "\(items.count) result(s) for \"\(text)\"")
            }
        } else {
            // The handlers: found items arrive in batches, then the completion handler runs.
            let context = CSSearchQueryContext()
            context.fetchAttributes = ["title", "contentDescription", "rating"]
            context.filterQueries = ["domainIdentifier == \"\(Self.domain)\""]
            let found = CSSearchQuery(queryString: text.isEmpty ? "true" : text, queryContext: context)
            var collected: [CSSearchableItem] = []
            let lock = NSLock()
            found.foundItemsHandler = { items in lock.withLock { collected += items } }
            found.completionHandler = { [weak self, weak found] error in
                let items = lock.withLock { collected }
                DispatchQueue.main.async {
                    guard let self, let found, self.query === found else { return }
                    self.userItems = []
                    self.results = error == nil ? items : []
                    self.status = error.map { "Query failed: \($0)" } ?? "\(items.count) result(s) for \"\(text)\""
                    self.tableView.reloadData()
                }
            }
            query = found
            found.start()
        }
    }

    private func show(_ suggestions: [CSSuggestion], _ items: [CSUserQuery.Item], status: String) {
        guard !Task.isCancelled else { return }
        self.suggestions = suggestions
        userItems = items
        results = items.map(\.item)
        self.status = status
        tableView.reloadData()
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 3 }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        ["Status", "Suggestions", "Results"][section]
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        section == 2 && mode.selectedSegmentIndex == 1
            ? "Try: title == \"*coffee*\"cd, rating >= 4, keywords == \"garden\" || rating < 2" : nil
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        [1, suggestions.count, results.count][section]
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "row", for: indexPath)
        var content = cell.defaultContentConfiguration()
        switch indexPath.section {
        case 0:
            content.text = status
            content.textProperties.numberOfLines = 0
        case 1:
            content.text = String(suggestions[indexPath.row].localizedAttributedSuggestion.characters)
            content.image = UIImage(systemName: "magnifyingglass")
        default:
            let attributes = results[indexPath.row].attributeSet
            content.text = attributes.title
            content.secondaryText = "\(attributes.contentDescription ?? "") · rating \(attributes.rating ?? 0)"
        }
        cell.contentConfiguration = content
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch indexPath.section {
        case 1:
            search.searchBar.text = String(suggestions[indexPath.row].localizedAttributedSuggestion.characters)
            runSearch()
        case 2:
            guard let userQuery = query as? CSUserQuery, indexPath.row < userItems.count else { return }
            userQuery.userEngaged(userItems[indexPath.row], visibleItems: userItems, interaction: .select)
            status = "Picked \"\(results[indexPath.row].attributeSet.title ?? "")\": it ranks higher next time."
            tableView.reloadSections(IndexSet(integer: 0), with: .none)
        default:
            break
        }
    }
}
