import UIKit

/// Where a search result leads: a page, or a section or row on it.
enum DemoDestination: Equatable {
    /// A demo on the home screen, at its index in `HomeViewController.demos`.
    case page(Int)
    /// A section heading or a row on a home-screen demo.
    case element(page: Int, DemoLocator)
    /// A group of the Frameworks screen.
    case frameworkGroup(Int)
    /// A framework demo: its group and its row in the group.
    case frameworkDemo(group: Int, row: Int)
    /// A row of the Checks screen.
    case check(Int)
}

/// How to find a section or a row on a page again once the page is open: a page's content is the same each time
/// it's made, so the same walk (``DemoPageWalker``) gives the same items in the same order.
enum DemoLocator: Equatable {
    /// The `occurrence`th label or button (from 0) with this text, in the walk's order.
    case view(text: String, occurrence: Int)
    /// A section of the page's `table`th table view.
    case tableSection(table: Int, section: Int)
    /// A row of the page's `table`th table view.
    case tableRow(table: Int, IndexPath)
}

/// One thing search can find.
struct DemoSearchEntry {
    enum Kind { case page, section, row }

    let kind: Kind
    /// What matched: the page's, the section's or the row's text.
    let title: String
    /// Where it is, shown under the title: "Controls › Sliders", or a page's description.
    let location: String
    let destination: DemoDestination
    /// The title and the location folded for matching (case and accents ignored).
    fileprivate let folded: String
    fileprivate let foldedTitle: String

    init(kind: Kind, title: String, location: String, destination: DemoDestination) {
        self.kind = kind
        self.title = title
        self.location = location
        self.destination = destination
        foldedTitle = DemoSearchIndex.fold(title)
        folded = foldedTitle + " " + DemoSearchIndex.fold(self.location)
    }
}

/// Everything search can find. The pages (the home screen's demos, the framework demos and their groups, and the
/// checks) are known up front; the sections and rows of the home screen's demos come from making each of those
/// pages off screen and reading it, a page a main-queue turn, the first time search is used.
@MainActor
final class DemoSearchIndex {
    private(set) var entries: [DemoSearchEntry] = []
    /// The home-screen demos still to read.
    private var unread: [Int]
    /// Called when more of the index is ready, so that results on screen can be refreshed.
    var onChange: (() -> Void)?

    var isComplete: Bool { unread.isEmpty }

    init() {
        let demos = HomeViewController.demos
        // The Frameworks and Checks screens' rows come from their lists below, without making the screens (the
        // Checks screen runs checks when it's made).
        unread = demos.indices.filter { !["Frameworks", "Checks"].contains(demos[$0].title) }
        for (i, demo) in demos.enumerated() {
            entries.append(DemoSearchEntry(kind: .page, title: demo.title, location: demo.subtitle, destination: .page(i)))
        }
        for (g, group) in FrameworkDemo.sections.enumerated() {
            entries.append(DemoSearchEntry(kind: .section, title: group.title, location: "Frameworks", destination: .frameworkGroup(g)))
            for (r, demo) in group.demos.enumerated() {
                entries.append(DemoSearchEntry(kind: .page, title: demo.title, location: "Frameworks › \(group.title) · \(demo.subtitle)",
                                               destination: .frameworkDemo(group: g, row: r)))
            }
        }
        for (i, check) in ChecksViewController.all.enumerated() {
            entries.append(DemoSearchEntry(kind: .row, title: check.title, location: "Checks", destination: .check(i)))
        }
    }

    /// Starts reading the pages' sections and rows, if it hasn't yet.
    func load() {
        guard !started else { return }
        started = true
        readNext()
    }

    private var started = false

    private func readNext() {
        guard let page = unread.first else { return }
        unread.removeFirst()
        let demo = HomeViewController.demos[page]
        let controller = demo.make()
        controller.loadViewIfNeeded()
        controller.view.frame = UIScreen.main.bounds
        controller.view.layoutIfNeeded()
        var section: String?
        for item in DemoPageWalker.items(in: controller.view) {
            switch item.kind {
            case .section:
                section = item.text
                entries.append(DemoSearchEntry(kind: .section, title: item.text, location: demo.title,
                                               destination: .element(page: page, item.locator)))
            case .row:
                let location = [demo.title, item.section ?? section].compactMap { $0 }.joined(separator: " › ")
                entries.append(DemoSearchEntry(kind: .row, title: item.text, location: location,
                                               destination: .element(page: page, item.locator)))
            }
        }
        onChange?()
        DispatchQueue.main.async { [weak self] in self?.readNext() }
    }

    /// The entries that have every word of `query`, best first: pages, then sections, then rows, and within each
    /// those whose title starts with the query before those that only contain it. A section or a row must have
    /// at least one of the words in its own text, not only in where it is, so that a section's name doesn't bring
    /// up every row under it; a page also matches on its description.
    func search(_ query: String, limit: Int = 200) -> [DemoSearchEntry] {
        let words = Self.fold(query).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        let key = words.joined(separator: " ")
        func rank(_ entry: DemoSearchEntry) -> Int {
            let kind = entry.kind == .page ? 0 : entry.kind == .section ? 1 : 2
            let place = entry.foldedTitle.hasPrefix(key) ? 0 : entry.foldedTitle.contains(key) ? 1 : 2
            return place * 3 + kind
        }
        let matches = entries.enumerated().filter { _, entry in
            words.allSatisfy { entry.folded.contains($0) }
                && (entry.kind == .page || words.contains { entry.foldedTitle.contains($0) })
        }
        return matches.sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.prefix(limit).map(\.element)
    }

    nonisolated static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }
}

/// Reads a page's sections and rows, in order: a label with the header trait starts a section, and other labels
/// and buttons are rows. A table view is read through its data source, so that rows scrolled out of view count.
@MainActor
enum DemoPageWalker {
    struct Item {
        enum Kind { case section, row }
        let kind: Kind
        let text: String
        /// For a table's row, its section's title.
        let section: String?
        let locator: DemoLocator
        /// The view it was found in (a table view for a table's sections and rows).
        let view: UIView
    }

    /// The most rows read from one table view.
    static let tableRowLimit = 150
    /// Longer text (a paragraph that explains a demo) isn't a row.
    static let textLimit = 100

    /// `readingTables: false` leaves out tables' sections and rows, which don't change the other items' locators.
    static func items(in root: UIView, readingTables: Bool = true) -> [Item] {
        var items: [Item] = []
        var occurrences: [String: Int] = [:]
        var tables = 0
        func add(_ kind: Item.Kind, _ text: String?, _ view: UIView) {
            guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty, text.count <= textLimit,
                  !text.contains("\n") else { return }
            let n = occurrences[text, default: 0]
            occurrences[text] = n + 1
            items.append(Item(kind: kind, text: text, section: nil, locator: .view(text: text, occurrence: n), view: view))
        }
        func walk(_ view: UIView) {
            if view.isHidden || view.alpha == 0 { return }
            switch view {
            case let table as UITableView:
                if readingTables { read(table, index: tables, into: &items) }
                tables += 1
                return
            case is UITextView, is UITextField, is UISearchBar:
                return
            case let label as UILabel:
                // A heading drawn in capitals has its words as written in its accessibility label.
                let heading = label.accessibilityTraits.contains(.header)
                add(heading ? .section : .row, heading ? label.accessibilityLabel ?? label.text : label.text, label)
                return
            case let button as UIButton:
                add(.row, button.configuration?.title ?? button.title(for: .normal), button)
                return
            default:
                break
            }
            for subview in view.subviews { walk(subview) }
        }
        walk(root)
        return items
    }

    private static func read(_ table: UITableView, index: Int, into items: inout [Item]) {
        guard let source = table.dataSource else { return }
        var read = 0
        // The counts come from the table view, which asks the data source as it must: on Android, calling an
        // optional data source method that the data source doesn't implement traps.
        #if _runtime(_ObjC)
        func title(_ section: Int) -> String? { source.tableView?(table, titleForHeaderInSection: section) }
        #else
        func title(_ section: Int) -> String? { source.tableView(table, titleForHeaderInSection: section) }
        #endif
        for section in 0..<table.numberOfSections {
            let header = title(section)?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let header, !header.isEmpty {
                items.append(Item(kind: .section, text: header, section: nil, locator: .tableSection(table: index, section: section), view: table))
            }
            for row in 0..<table.numberOfRows(inSection: section) where read < tableRowLimit {
                read += 1
                let path = IndexPath(row: row, section: section)
                let cell = source.tableView(table, cellForRowAt: path)
                let text = (cell.contentConfiguration as? UIListContentConfiguration)?.text ?? cell.textLabel?.text
                guard let text, !text.isEmpty else { continue }
                items.append(Item(kind: .row, text: text, section: header, locator: .tableRow(table: index, path), view: table))
            }
        }
    }

    /// The view, and for a table the rectangle in it, that `locator` names on the page.
    static func find(_ locator: DemoLocator, in root: UIView) -> (view: UIView, rect: CGRect)? {
        switch locator {
        case .view:
            guard let item = items(in: root, readingTables: false).first(where: { $0.locator == locator }) else { return nil }
            return (item.view, item.view.bounds)
        case let .tableSection(table, section):
            guard let view = tables(in: root).dropFirst(table).first, section < view.numberOfSections else { return nil }
            return (view, view.rect(forSection: section))
        case let .tableRow(table, path):
            guard let view = tables(in: root).dropFirst(table).first, path.section < view.numberOfSections,
                  path.row < view.numberOfRows(inSection: path.section) else { return nil }
            return (view, view.rectForRow(at: path))
        }
    }

    /// The page's table views in the walk's order.
    static func tables(in root: UIView) -> [UITableView] {
        if root.isHidden || root.alpha == 0 { return [] }
        if let table = root as? UITableView { return [table] }
        if root is UITextView || root is UITextField || root is UILabel || root is UIButton { return [] }
        return root.subviews.flatMap { tables(in: $0) }
    }
}
