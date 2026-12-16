import Testing
import UIKitPlatform
@testable import UIKit

/// A data source and delegate whose sections are row counts, recording what the table asks.
@MainActor final class TableModel: NSObject, UITableViewDataSource, UITableViewDelegate {
    var rows: [Int]
    var headerTitles: [String?] = []
    var heights: [IndexPath: CGFloat] = [:]
    var cellStyle: UITableViewCell.CellStyle = .default
    var selected: [IndexPath] = []
    var deselected: [IndexPath] = []
    var willSelect: ((IndexPath) -> IndexPath?)?
    var cellRequests = 0

    init(rows: [Int]) { self.rows = rows }

    func numberOfSections(in tableView: UITableView) -> Int { rows.count }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows[section] }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        cellRequests += 1
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        cell.textLabel?.text = "Row \(indexPath.section).\(indexPath.row)"
        return cell
    }
    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        section < headerTitles.count ? headerTitles[section] : nil
    }
    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat { heights[indexPath] ?? tableView.rowHeight }
    func tableView(_ tableView: UITableView, willSelectRowAt indexPath: IndexPath) -> IndexPath? { willSelect.map { $0(indexPath) } ?? indexPath }
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) { selected.append(indexPath) }
    func tableView(_ tableView: UITableView, didDeselectRowAt indexPath: IndexPath) { deselected.append(indexPath) }
}

/// A cell whose height comes from Auto Layout: a 90-point box pinned to its content view's edges.
final class TallCell: UITableViewCell {
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        let box = UIView()
        box.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(box)
        NSLayoutConstraint.activate([
            box.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 5),
            box.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -5),
            box.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            box.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            box.heightAnchor.constraint(equalToConstant: 80),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// A cell 60 points tall by Auto Layout, more than the 44-point estimate.
final class MediumCell: UITableViewCell {
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        let box = UIView()
        box.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(box)
        NSLayoutConstraint.activate([
            box.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 5),
            box.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -5),
            box.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            box.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            box.heightAnchor.constraint(equalToConstant: 50),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// Section headers from `viewForHeaderInSection`: dequeued reusable views, or views the model keeps.
@MainActor final class HeaderViewModel: NSObject, UITableViewDataSource, UITableViewDelegate {
    var sections: Int
    var cached: [Int: UIView]?
    var headersMade = 0
    init(sections: Int, cached: Bool = false) {
        self.sections = sections
        self.cached = cached ? [:] : nil
    }
    func numberOfSections(in tableView: UITableView) -> Int { sections }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 3 }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
    }
    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        if cached != nil {
            if let v = cached?[section] { return v }
            let v = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 30))
            cached?[section] = v
            return v
        }
        let header = tableView.dequeueReusableHeaderFooterView(withIdentifier: "header")
            ?? { headersMade += 1; return UITableViewHeaderFooterView(reuseIdentifier: "header") }()
        header.textLabel?.text = "Section \(section)"
        return header
    }
}

@MainActor private func makeTable(_ model: some UITableViewDataSource & UITableViewDelegate, style: UITableView.Style = .plain, rowHeight: CGFloat? = 44,
                                  cellClass: AnyClass = UITableViewCell.self, height: CGFloat = 800)
    -> (UIWindow, UITableView, ScrollTouchDriver) {
    useTestFonts()
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: height), style: style)
    if let rowHeight { table.rowHeight = rowHeight }
    table.register(cellClass, forCellReuseIdentifier: "cell")
    table.dataSource = model
    table.delegate = model
    window.addSubview(table)
    window.layoutIfNeeded()
    return (window, table, ScrollTouchDriver(window: window))
}

extension SharedStateTests {
@MainActor @Suite struct TableViewTests {
    @Test func indexPathRowAndSection() {
        var ip = IndexPath(row: 3, section: 2)
        #expect(ip.row == 3 && ip.section == 2 && ip.item == 3)
        ip.row = 7
        #expect(ip == IndexPath(item: 7, section: 2))
    }

    @Test func onlyVisibleRowsGetCells() {
        let model = TableModel(rows: [1000])
        let (_, table, _) = makeTable(model)
        #expect(table.contentSize == CGSize(width: 400, height: 44_000))
        #expect(table.visibleCells.count == 19)  // 800 / 44 = 18.2
        #expect(table.indexPathsForVisibleRows?.first == IndexPath(row: 0, section: 0))
        for y in stride(from: 0, through: 40_000, by: 97) + [40_000] {
            table.contentOffset = CGPoint(x: 0, y: CGFloat(y))
            table.layoutIfNeeded()
        }
        // Cells scrolled off are reused: the table never holds much more than a screenful.
        #expect(table._cellsCreated <= 21)
        let counts = table._cellCount
        #expect(counts.visible + counts.queued == table._cellsCreated)
        let first = table.indexPathsForVisibleRows!.first!
        #expect(first == IndexPath(row: 40_000 / 44, section: 0))
        #expect(table.cellForRow(at: first)?.textLabel?.text == "Row 0.\(first.row)")
        #expect(table.cellForRow(at: IndexPath(row: 0, section: 0)) == nil)
    }

    @Test func rowGeometry() {
        let model = TableModel(rows: [3, 2])
        model.heights[IndexPath(row: 1, section: 0)] = 100
        let (_, table, _) = makeTable(model)
        #expect(table.rectForRow(at: IndexPath(row: 1, section: 0)) == CGRect(x: 0, y: 44, width: 400, height: 100))
        #expect(table.rectForRow(at: IndexPath(row: 0, section: 1)) == CGRect(x: 0, y: 188, width: 400, height: 44))
        #expect(table.indexPathForRow(at: CGPoint(x: 10, y: 143)) == IndexPath(row: 1, section: 0))
        #expect(table.indexPathForRow(at: CGPoint(x: 10, y: 144)) == IndexPath(row: 2, section: 0))
        #expect(table.indexPathForRow(at: CGPoint(x: 10, y: 1000)) == nil)
        #expect(table.cellForRow(at: IndexPath(row: 1, section: 0))?.frame == CGRect(x: 0, y: 44, width: 400, height: 100))
        #expect(table.numberOfSections == 2 && table.numberOfRows(inSection: 1) == 2)
    }

    @Test func selfSizingRowsTakeTheirAutoLayoutHeight() {
        let model = TableModel(rows: [50])
        let (_, table, _) = makeTable(model, rowHeight: nil, cellClass: TallCell.self)
        #expect(table.rowHeight == UITableView.automaticDimension)
        #expect(table.rectForRow(at: IndexPath(row: 0, section: 0)).height == 90)
        #expect(table.rectForRow(at: IndexPath(row: 1, section: 0)).minY == 90)
        // Rows not yet on screen keep their estimate until they show.
        #expect(table.rectForRow(at: IndexPath(row: 40, section: 0)).height == 44)
        table.scrollToRow(at: IndexPath(row: 40, section: 0), at: .top, animated: false)
        table.layoutIfNeeded()
        #expect(table.rectForRow(at: IndexPath(row: 40, section: 0)).height == 90)
        #expect(table.cellForRow(at: IndexPath(row: 40, section: 0)) != nil)
    }

    @Test func everyVisibleSelfSizingRowIsMeasuredInTheFirstLayout() {
        let model = TableModel(rows: [100])
        let (_, table, _) = makeTable(model, rowHeight: nil, cellClass: MediumCell.self)
        let cells = table.visibleCells
        #expect(cells.count == 14)  // 800 / 60 = 13.3
        for (i, cell) in cells.enumerated() {
            #expect(cell.frame == CGRect(x: 0, y: CGFloat(i) * 60, width: 400, height: 60))
        }
    }

    @Test func emptyUpdatesResizeSelfSizingRows() {
        let model = TableModel(rows: [20])
        let (_, table, _) = makeTable(model, rowHeight: nil, cellClass: TallCell.self)
        let cell = table.cellForRow(at: IndexPath(row: 1, section: 0))!
        #expect(cell.frame.height == 90)
        // The expanding-cell pattern: change the content's constraints, then an empty update.
        let box = cell.contentView.subviews.first { !$0.translatesAutoresizingMaskIntoConstraints }!
        box.constraints.first { $0.firstAttribute == .height }?.constant = 150
        table.beginUpdates()
        table.endUpdates()
        table.layoutIfNeeded()
        #expect(table.rectForRow(at: IndexPath(row: 1, section: 0)).height == 160)
        #expect(table.rectForRow(at: IndexPath(row: 2, section: 0)).minY == 250)
        #expect(cell.frame.height == 160)
    }

    @Test func headerViewsAreMadeOnlyForVisibleSections() {
        let model = HeaderViewModel(sections: 200)
        let (_, table, _) = makeTable(model, style: .plain)
        table.register(UITableViewHeaderFooterView.self, forHeaderFooterViewReuseIdentifier: "header")
        table.reloadData()
        table.layoutIfNeeded()
        #expect(table.rectForHeader(inSection: 150).height >= 28)
        // Measuring 200 headers doesn't keep 200 views around.
        #expect(model.headersMade < 20)
        let header = table.headerView(forSection: 0)
        #expect(header?.textLabel?.text == "Section 0")
        // Plain headers pin over the rows, so they get the table's background.
        #expect(header?.backgroundColor != nil)
        table.contentOffset = CGPoint(x: 0, y: 5000)
        table.layoutIfNeeded()
        #expect(model.headersMade < 20)
        #expect(table.headerView(forSection: table.indexPathsForVisibleRows!.first!.section)?.superview === table)
    }

    @Test func cachedHeaderViewsStayThroughModelChanges() {
        let model = HeaderViewModel(sections: 3, cached: true)
        let (_, table, _) = makeTable(model, style: .plain)
        let header = model.cached?[0]
        #expect(header?.superview === table)
        // Two model rebuilds while the header shows: it stays in the table.
        table.rowHeight = 50
        table.layoutIfNeeded()
        table.rowHeight = 44
        table.layoutIfNeeded()
        #expect(header?.superview === table)
        #expect(header?.frame.height == 30)
    }

    @Test func builtInCellStyles() {
        useTestFonts()
        let value1 = UITableViewCell(style: .value1, reuseIdentifier: nil)
        #expect(value1.detailTextLabel != nil)
        #expect(UITableViewCell(style: .default, reuseIdentifier: nil).detailTextLabel == nil)
        let subtitle = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        subtitle.textLabel?.text = "Title"
        subtitle.detailTextLabel?.text = "Subtitle"
        subtitle.frame = CGRect(x: 0, y: 0, width: 320, height: 60)
        subtitle.layoutIfNeeded()
        #expect(subtitle.textLabel!.frame.maxY <= subtitle.detailTextLabel!.frame.minY)
        #expect(subtitle._preferredHeight(forWidth: 320) > 44)

        value1.textLabel?.text = "Name"
        value1.detailTextLabel?.text = "Value"
        value1.accessoryType = .disclosureIndicator
        value1.frame = CGRect(x: 0, y: 0, width: 320, height: 44)
        value1.layoutIfNeeded()
        #expect(value1.contentView.frame.width < 320)
        #expect(value1.detailTextLabel!.frame.minX > value1.textLabel!.frame.maxX)

        var config = value1.defaultContentConfiguration()
        config.text = "Configured"
        value1.contentConfiguration = config
        #expect(value1.contentView.subviews.contains { $0 is UIListContentView })
    }

    @Test func groupedHeadersAndStickyPlainHeaders() {
        let grouped = TableModel(rows: [3, 3])
        grouped.headerTitles = ["First", "Second"]
        let (_, gTable, _) = makeTable(grouped, style: .grouped)
        #expect(gTable.headerView(forSection: 0)?.textLabel?.text == "FIRST")
        #expect(gTable.rectForHeader(inSection: 0).height > 0)
        #expect(gTable.rectForRow(at: IndexPath(row: 0, section: 0)).minY == gTable.rectForHeader(inSection: 0).maxY)

        let plain = TableModel(rows: [30, 30])
        plain.headerTitles = ["A", "B"]
        let (_, table, _) = makeTable(plain)
        let headerHeight = table.rectForHeader(inSection: 0).height
        #expect(headerHeight >= 28)
        table.contentOffset = CGPoint(x: 0, y: 300)
        table.layoutIfNeeded()
        // The first section's header pins to the top of the visible area.
        #expect(table.headerView(forSection: 0)?.frame.minY == 300)
        #expect(table.headerView(forSection: 0)?.backgroundColor != nil)  // opaque while pinned over rows
        // Until the next section pushes it up.
        let next = table.rectForHeader(inSection: 1).minY
        table.contentOffset = CGPoint(x: 0, y: next - 10)
        table.layoutIfNeeded()
        #expect(table.headerView(forSection: 0)?.frame.maxY == next)
        #expect(table.headerView(forSection: 1)?.frame.minY == next)
    }

    @Test func tapOnPinnedHeaderDoesNotSelectTheRowUnderIt() {
        let model = TableModel(rows: [30, 30])
        model.headerTitles = ["A", "B"]
        let (_, table, driver) = makeTable(model)
        table.contentOffset = CGPoint(x: 0, y: 300)
        table.layoutIfNeeded()
        #expect(table.headerView(forSection: 0)?.frame.minY == 300)
        driver.tap(CGPoint(x: 100, y: 10))
        #expect(model.selected.isEmpty)
        driver.tap(CGPoint(x: 100, y: 100))
        #expect(model.selected.count == 1)
    }

    @Test func tableHeaderViewOffsetsRows() {
        useTestFonts()
        let model = TableModel(rows: [5])
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), style: .plain)
        table.rowHeight = 44
        table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        table.tableHeaderView = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 60))
        table.tableFooterView = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 30))
        table.dataSource = model
        window.addSubview(table)
        window.layoutIfNeeded()
        #expect(table.rectForRow(at: IndexPath(row: 0, section: 0)).minY == 60)
        #expect(table.tableHeaderView?.frame == CGRect(x: 0, y: 0, width: 400, height: 60))
        #expect(table.contentSize.height == CGFloat(60 + 5 * 44 + 30))
        #expect(table.tableFooterView?.frame.minY == 280)
    }

    @Test func tapHighlightsAndSelects() {
        let model = TableModel(rows: [10])
        let (_, table, driver) = makeTable(model)
        table.delaysContentTouches = false
        let id = ScrollTouchDriver.newID()
        driver.send(id, .began, CGPoint(x: 100, y: 66))
        driver.time += 0.3
        driver.run(table, for: 0.3)
        let cell = table.cellForRow(at: IndexPath(row: 1, section: 0))!
        #expect(cell.isHighlighted)
        driver.send(id, .ended, CGPoint(x: 100, y: 66))
        #expect(!cell.isHighlighted)
        #expect(cell.isSelected)
        #expect(model.selected == [IndexPath(row: 1, section: 0)])
        #expect(table.indexPathForSelectedRow == IndexPath(row: 1, section: 0))

        // A single-selection table deselects the old row.
        driver.tap(CGPoint(x: 100, y: 150))
        #expect(model.selected.last == IndexPath(row: 3, section: 0))
        #expect(model.deselected == [IndexPath(row: 1, section: 0)])
        #expect(!cell.isSelected)
        #expect(table.indexPathsForSelectedRows == [IndexPath(row: 3, section: 0)])
    }

    @Test func multipleSelectionTogglesAndWillSelectCanCancel() {
        let model = TableModel(rows: [10])
        let (_, table, driver) = makeTable(model)
        table.allowsMultipleSelection = true
        driver.tap(CGPoint(x: 100, y: 22))
        driver.tap(CGPoint(x: 100, y: 66))
        #expect(table.indexPathsForSelectedRows == [IndexPath(row: 0, section: 0), IndexPath(row: 1, section: 0)])
        driver.tap(CGPoint(x: 100, y: 22))
        #expect(table.indexPathsForSelectedRows == [IndexPath(row: 1, section: 0)])
        #expect(model.deselected == [IndexPath(row: 0, section: 0)])

        model.willSelect = { $0.row == 5 ? nil : $0 }
        driver.tap(CGPoint(x: 100, y: 5 * 44 + 10))
        #expect(table.indexPathsForSelectedRows == [IndexPath(row: 1, section: 0)])
    }

    @Test func dragDoesNotSelect() {
        let model = TableModel(rows: [100])
        let (_, table, driver) = makeTable(model)
        driver.drag(from: CGPoint(x: 100, y: 500), to: CGPoint(x: 100, y: 200))
        driver.runFrames(table)
        #expect(model.selected.isEmpty)
        #expect(table.contentOffset.y > 200)
        #expect(table.visibleCells.allSatisfy { !$0.isHighlighted })
    }

    @Test func programmaticSelectionSurvivesReuse() {
        let model = TableModel(rows: [100])
        let (_, table, _) = makeTable(model)
        table.selectRow(at: IndexPath(row: 2, section: 0), animated: false, scrollPosition: .none)
        #expect(table.cellForRow(at: IndexPath(row: 2, section: 0))?.isSelected == true)
        table.contentOffset = CGPoint(x: 0, y: 2000)
        table.layoutIfNeeded()
        #expect(table.visibleCells.allSatisfy { !$0.isSelected })
        table.contentOffset = .zero
        table.layoutIfNeeded()
        #expect(table.cellForRow(at: IndexPath(row: 2, section: 0))?.isSelected == true)
        table.deselectRow(at: IndexPath(row: 2, section: 0), animated: false)
        #expect(table.indexPathForSelectedRow == nil)
        #expect(model.selected.isEmpty)  // programmatic selection doesn't call the delegate
    }

    @Test func insertDeleteAndReload() {
        let model = TableModel(rows: [5])
        let (_, table, _) = makeTable(model)
        let cell0 = table.cellForRow(at: IndexPath(row: 0, section: 0))
        let cell2 = table.cellForRow(at: IndexPath(row: 2, section: 0))
        table.selectRow(at: IndexPath(row: 2, section: 0), animated: false, scrollPosition: .none)

        model.rows = [6]
        table.insertRows(at: [IndexPath(row: 1, section: 0)], with: .none)
        table.layoutIfNeeded()
        // Rows after the insert move down and keep their cells and selection.
        #expect(table.cellForRow(at: IndexPath(row: 0, section: 0)) === cell0)
        #expect(table.cellForRow(at: IndexPath(row: 3, section: 0)) === cell2)
        #expect(table.indexPathForSelectedRow == IndexPath(row: 3, section: 0))
        #expect(cell2?.frame.minY == CGFloat(3 * 44))
        #expect(table.contentSize.height == CGFloat(6 * 44))

        model.rows = [4]
        table.performBatchUpdates {
            table.deleteRows(at: [IndexPath(row: 0, section: 0), IndexPath(row: 1, section: 0)], with: .fade)
        }
        table.layoutIfNeeded()
        #expect(table.cellForRow(at: IndexPath(row: 1, section: 0)) === cell2)
        #expect(table.visibleCells.count == 4)

        model.rows = [4, 2]
        table.insertSections(IndexSet(integer: 1), with: .none)
        table.layoutIfNeeded()
        #expect(table.numberOfSections == 2)
        #expect(table.cellForRow(at: IndexPath(row: 1, section: 1)) != nil)

        let before = model.cellRequests
        table.reloadRows(at: [IndexPath(row: 0, section: 1)], with: .none)
        table.layoutIfNeeded()
        #expect(model.cellRequests == before + 1)

        model.rows = [1]
        table.reloadData()
        table.layoutIfNeeded()
        #expect(table.visibleCells.count == 1)
        #expect(table.indexPathForSelectedRow == nil)
    }

    @Test func scrollToRowPositions() {
        let model = TableModel(rows: [100])
        let (_, table, _) = makeTable(model)
        table.scrollToRow(at: IndexPath(row: 50, section: 0), at: .top, animated: false)
        #expect(table.contentOffset.y == CGFloat(50 * 44))
        table.scrollToRow(at: IndexPath(row: 50, section: 0), at: .bottom, animated: false)
        #expect(table.contentOffset.y == CGFloat(51 * 44 - 800))
        table.scrollToRow(at: IndexPath(row: 99, section: 0), at: .top, animated: false)
        #expect(table.contentOffset.y == CGFloat(100 * 44 - 800))  // clamped to the end
        table.scrollToRow(at: IndexPath(row: 0, section: 0), at: .none, animated: false)
        #expect(table.contentOffset.y == 0)
    }

    @Test func insetGroupedRowsAreInsetAndRounded() {
        let model = TableModel(rows: [3])
        let (_, table, _) = makeTable(model, style: .insetGrouped)
        let first = table.cellForRow(at: IndexPath(row: 0, section: 0))!
        let middle = table.cellForRow(at: IndexPath(row: 1, section: 0))!
        #expect(first.frame.minX == 16 && first.frame.width == 400 - 32)
        #expect(first.layer.cornerRadius == 10)
        #expect(first.layer.maskedCorners == [.layerMinXMinYCorner, .layerMaxXMinYCorner])
        #expect(middle.layer.cornerRadius == 0)
    }

    @Test func dequeueWithoutRegistration() {
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        #expect(table.dequeueReusableCell(withIdentifier: "missing") == nil)
        table.register(TallCell.self, forCellReuseIdentifier: "tall")
        let cell = table.dequeueReusableCell(withIdentifier: "tall")
        #expect(cell is TallCell)
        #expect(cell?.reuseIdentifier == "tall")
    }
}
}
