import Testing
import UIKitPlatform
@testable import UIKit

/// A table data source that counts the calls UIKit makes to learn what it implements.
@MainActor private final class CountingTableModel: NSObject, UITableViewDataSource, UITableViewDataSourcePrefetching {
    var count: Int
    var moveCalls = 0
    var commitCalls = 0
    var prefetched: [IndexPath] = []
    var cancelled: [IndexPath] = []
    init(_ count: Int) { self.count = count }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { count }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
    }
    func tableView(_ tableView: UITableView, moveRowAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) { moveCalls += 1 }
    func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) { commitCalls += 1 }
    func tableView(_ tableView: UITableView, prefetchRowsAt indexPaths: [IndexPath]) { prefetched += indexPaths }
    func tableView(_ tableView: UITableView, cancelPrefetchingForRowsAt indexPaths: [IndexPath]) { cancelled += indexPaths }
}

@MainActor private func makeTable(_ model: CountingTableModel) -> (UIWindow, UITableView) {
    useTestFonts()
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), style: .plain)
    table.rowHeight = 44
    table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
    table.dataSource = model
    window.addSubview(table)
    window.layoutIfNeeded()
    return (window, table)
}

extension SharedStateTests {
@MainActor @Suite struct ListDataSourceTests {
    @Test func dataSourceIsNotProbedUntilEditingOrSwiping() {
        let model = CountingTableModel(30)
        let (window, table) = makeTable(model)
        table.contentOffset = CGPoint(x: 0, y: 200)
        window.layoutIfNeeded()
        #expect(model.moveCalls == 0)
        #expect(model.commitCalls == 0)
        table.setEditing(true, animated: false)
        window.layoutIfNeeded()
        // Asked once, then remembered.
        #expect(model.moveCalls == 1)
        #expect(table.cellForRow(at: IndexPath(row: 5, section: 0))?._canMove == true)
        table.setEditing(false, animated: false)
        table.setEditing(true, animated: false)
        #expect(model.moveCalls == 1)
    }

    @Test func tablePrefetchesRowsAheadAndCancelsThem() {
        let model = CountingTableModel(500)
        let (window, table) = makeTable(model)
        table.prefetchDataSource = model
        table.contentOffset = CGPoint(x: 0, y: 440)
        window.layoutIfNeeded()
        // Visible rows 10..<29; the next screen down is prefetched.
        #expect(!model.prefetched.isEmpty)
        #expect(model.prefetched.allSatisfy { $0.row >= 28 && $0.row < 50 })
        // Jumping far away cancels what's no longer near.
        table.contentOffset = CGPoint(x: 0, y: 8000)
        window.layoutIfNeeded()
        #expect(!model.cancelled.isEmpty)
        model.prefetched.removeAll()
        table.isPrefetchingEnabled = false
        table.contentOffset = CGPoint(x: 0, y: 9000)
        window.layoutIfNeeded()
        #expect(model.prefetched.isEmpty)
    }

    @Test func sectionIndexKeepsItsLabelsWhileScrolling() {
        final class IndexModel: NSObject, UITableViewDataSource {
            func numberOfSections(in tableView: UITableView) -> Int { 5 }
            func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 20 }
            func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
                tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
            }
            func sectionIndexTitles(for tableView: UITableView) -> [String]? { ["A", "B", "C", "D", "E"] }
        }
        useTestFonts()
        let model = IndexModel()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), style: .plain)
        table.rowHeight = 44
        table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        table.dataSource = model
        window.addSubview(table)
        window.layoutIfNeeded()
        let labels = table._indexView!.subviews.map(ObjectIdentifier.init)
        #expect(labels.count == 5)
        table.contentOffset = CGPoint(x: 0, y: 300)
        window.layoutIfNeeded()
        #expect(table._indexView!.subviews.map(ObjectIdentifier.init) == labels)
    }

    @Test func refreshControlIsGrayUnlessTinted() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        window.tintColor = .systemPink
        let scroll = UIScrollView(frame: window.bounds)
        window.addSubview(scroll)
        let refresh = UIRefreshControl()
        scroll.refreshControl = refresh
        // The app's tint doesn't color the spinner (it draws in the secondary label color).
        #expect(refresh._spinner.color == nil)
        refresh.tintColor = .systemGreen
        let traits = UITraitCollection(userInterfaceStyle: .light)
        #expect(refresh._spinner.color?.resolvedColor(with: traits) == UIColor.systemGreen.resolvedColor(with: traits))
    }

    @Test func sectionSnapshotHandlesManyRoots() {
        var snapshot = NSDiffableDataSourceSectionSnapshot<Int>()
        snapshot.append(Array(0..<20_000))
        snapshot.append([100_000], to: 5)
        #expect(snapshot.contains(19_999) && snapshot.contains(100_000))
        snapshot.delete([5])
        #expect(!snapshot.contains(5) && !snapshot.contains(100_000))
        #expect(snapshot.rootItems.count == 19_999)
        snapshot.insert([-1], before: 0)
        #expect(snapshot.contains(-1) && snapshot.index(of: -1) == 0)
    }
}
}
