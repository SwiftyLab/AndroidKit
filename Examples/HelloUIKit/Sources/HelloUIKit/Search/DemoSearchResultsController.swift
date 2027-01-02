import UIKit

/// The home screen's search results: each row is a page, a section or a row of a demo, with where it is under it.
/// Choosing one calls `onChoose`.
final class DemoSearchResultsController: UITableViewController, UISearchResultsUpdating {
    private let index: DemoSearchIndex
    private var results: [DemoSearchEntry] = []
    private var query = ""
    var onChoose: ((DemoSearchEntry) -> Void)?

    init(index: DemoSearchIndex) {
        self.index = index
        super.init(style: .plain)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.keyboardDismissMode = .onDrag
        index.onChange = { [weak self] in self?.refresh() }
    }

    func updateSearchResults(for searchController: UISearchController) {
        index.load()
        query = searchController.searchBar.text ?? ""
        refresh()
    }

    private func refresh() {
        results = index.search(query)
        guard isViewLoaded else { return }
        tableView.reloadData()
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        results.isEmpty && !query.trimmingCharacters(in: .whitespaces).isEmpty ? 1 : results.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "result") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "result")
        var content = UIListContentConfiguration.subtitleCell()
        guard indexPath.row < results.count else {
            content.text = index.isComplete ? "No demo, section or row matches" : "Looking through the demos…"
            content.textProperties.color = .secondaryLabel
            cell.contentConfiguration = content
            cell.accessoryType = .none
            cell.selectionStyle = .none
            return cell
        }
        let result = results[indexPath.row]
        content.text = result.title
        content.secondaryText = result.location
        content.secondaryTextProperties.color = .secondaryLabel
        content.secondaryTextProperties.numberOfLines = 2
        switch result.kind {
        case .page: content.textProperties.font = .preferredFont(forTextStyle: .headline)
        case .section: content.textProperties.font = .preferredFont(forTextStyle: .subheadline)
        case .row: content.textProperties.font = .preferredFont(forTextStyle: .body)
        }
        cell.contentConfiguration = content
        cell.accessoryType = .disclosureIndicator
        cell.selectionStyle = .default
        let kind = result.kind == .page ? "Page" : result.kind == .section ? "Section" : "Row"
        cell.accessibilityLabel = "\(result.title), \(kind), \(result.location)"
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        guard indexPath.row < results.count else { return }
        onChoose?(results[indexPath.row])
    }
}

/// Shows where a search result is, once its page is on screen: scrolls it into view, flashes a highlight over it,
/// and moves VoiceOver's and TalkBack's focus to it.
@MainActor
enum DemoReveal {
    /// Runs `body` once `controller` is on screen with no transition under way, trying for up to two seconds.
    static func whenSettled(_ controller: UIViewController, tries: Int = 40, _ body: @escaping @MainActor () -> Void) {
        let settled = controller.viewIfLoaded?.window != nil && controller.transitionCoordinator == nil
            && controller.navigationController?.transitionCoordinator == nil
        if settled || tries == 0 {
            controller.view.layoutIfNeeded()
            body()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { whenSettled(controller, tries: tries - 1, body) }
    }

    static func reveal(_ locator: DemoLocator, in controller: UIViewController) {
        whenSettled(controller) {
            guard let (view, rect) = DemoPageWalker.find(locator, in: controller.view) else { return }
            scroll(to: locator, view: view, rect: rect, animated: true)
            // Once the scroll has moved: a table lays out the rows it passed, whose heights were estimates until
            // then, so scroll again to the now exact place, then find the element afresh (a table may also have
            // reloaded its cells meanwhile) and highlight it where it is.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                guard let (view, rect) = DemoPageWalker.find(locator, in: controller.view) else { return }
                if view is UITableView {
                    scroll(to: locator, view: view, rect: rect, animated: false)
                    view.layoutIfNeeded()
                }
                guard let (view, rect) = DemoPageWalker.find(locator, in: controller.view) else { return }
                flash(rect, in: view)
                if case let .tableRow(_, path) = locator, let cell = (view as? UITableView)?.cellForRow(at: path) {
                    UIAccessibility.post(notification: .layoutChanged, argument: cell)
                } else {
                    UIAccessibility.post(notification: .layoutChanged, argument: view)
                }
            }
        }
    }

    private static func scroll(to locator: DemoLocator, view: UIView, rect: CGRect, animated: Bool) {
        switch locator {
        case let .tableRow(_, path):
            (view as? UITableView)?.scrollToRow(at: path, at: .middle, animated: animated)
        case let .tableSection(_, section):
            // The section's header at the top of what shows, as far as the table can scroll.
            guard let table = view as? UITableView else { return }
            let inset = table.adjustedContentInset
            let lowest = max(-inset.top, table.contentSize.height + inset.bottom - table.bounds.height)
            let y = min(max(table.rect(forSection: section).minY - inset.top, -inset.top), lowest)
            table.setContentOffset(CGPoint(x: table.contentOffset.x, y: y), animated: animated)
        case .view:
            scrollIntoView(view, rect: rect, animated: animated)
        }
    }

    /// Scrolls each scroll view around `view`, innermost first, until `rect` of it shows with some room around it.
    private static func scrollIntoView(_ view: UIView, rect: CGRect, animated: Bool) {
        var ancestor = view.superview
        while let current = ancestor {
            if let scroll = current as? UIScrollView, scroll.isScrollEnabled {
                scroll.scrollRectToVisible(view.convert(rect, to: scroll).insetBy(dx: 0, dy: -48), animated: animated)
            }
            ancestor = current.superview
        }
    }

    /// A rounded tint over `rect` of `view` that fades away.
    private static func flash(_ rect: CGRect, in view: UIView) {
        let highlight = UIView(frame: rect.insetBy(dx: -6, dy: -4))
        highlight.backgroundColor = UIColor.systemYellow.withAlphaComponent(0.45)
        highlight.layer.cornerRadius = 8
        highlight.isUserInteractionEnabled = false
        highlight.isAccessibilityElement = false
        highlight.alpha = 0
        // Above the cells a table adds or reuses while it shows.
        highlight.layer.zPosition = 1000
        view.addSubview(highlight)
        UIView.animate(withDuration: 0.2) {
            highlight.alpha = 1
        } completion: { _ in
            UIView.animate(withDuration: 0.6, delay: 1.2, options: []) {
                highlight.alpha = 0
            } completion: { _ in
                highlight.removeFromSuperview()
            }
        }
    }
}
