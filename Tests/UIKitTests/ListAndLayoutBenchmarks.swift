import Foundation
import Testing
import UIKit

// How long the work behind a busy screen takes: diffable updates of thousands of items, scrolling a long table,
// laying out text and a tall stack. `make bench` runs them in a release build and compares each median with
// Tests/Benchmarks/baselines.json; a result more than 20% over its baseline is reported (and fails the run with
// ANDROIDKIT_BENCHMARKS_STRICT=1). `make bench RECORD=1` writes the baselines. Record them on the machine that
// compares them, CI's runner for CI. They don't run in `make test`.

private enum Bench {
    static let environment = ProcessInfo.processInfo.environment
    static let enabled = environment["ANDROIDKIT_BENCHMARKS"] == "1"
    static let recording = environment["ANDROIDKIT_BENCHMARKS_RECORD"] == "1"
    static let strict = environment["ANDROIDKIT_BENCHMARKS_STRICT"] == "1"
    static let allowance = 1.2
    static let baselines = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Benchmarks/baselines.json")
    static let results = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("build/benchmarks.json")

    /// The median of `runs` timings in milliseconds, after one warm-up run.
    @MainActor static func measure(runs: Int = 7, _ body: () -> Void) -> Double {
        body()
        let clock = ContinuousClock()
        let times = (0..<runs).map { _ in
            let d = clock.measure(body)
            return Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15
        }.sorted()
        return times[times.count / 2]
    }

    static func read(_ url: URL) -> [String: Double] {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode([String: Double].self, from: $0) } ?? [:]
    }

    static func write(_ values: [String: Double], to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(values.mapValues { ($0 * 100).rounded() / 100 }).write(to: url)
    }

    /// Records the result, and compares it with its baseline.
    static func report(_ name: String, _ milliseconds: Double) throws {
        var results = read(Self.results)
        results[name] = milliseconds
        try write(results, to: Self.results)
        if recording {
            var baselines = read(Self.baselines)
            baselines[name] = milliseconds
            try write(baselines, to: Self.baselines)
            print("benchmark \(name): \(milliseconds) ms (recorded)")
            return
        }
        guard let baseline = read(Self.baselines)[name] else {
            print("benchmark \(name): \(milliseconds) ms (no baseline: make bench RECORD=1)")
            return
        }
        let ratio = milliseconds / baseline
        print("benchmark \(name): \(milliseconds) ms, \(Int((ratio * 100).rounded()))% of \(baseline) ms")
        if ratio > allowance {
            let message = "benchmark \(name) took \(milliseconds) ms, over \(Int(allowance * 100))% of its \(baseline) ms baseline"
            if strict { Issue.record(Comment(rawValue: message)) } else { print("warning: \(message)") }
        }
    }
}

extension SharedStateTests {
    @MainActor @Suite(.enabled(if: Bench.enabled, "Set ANDROIDKIT_BENCHMARKS=1 (make bench)"))
    struct Benchmarks {
        @Test func diffableApplyOfTenThousandItems() throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
            window.isHidden = false
            defer { window.isHidden = true }
            let grid = UICollectionView(frame: window.bounds,
                                        collectionViewLayout: UICollectionViewCompositionalLayout.list(using: .init(appearance: .plain)))
            window.addSubview(grid)
            let registration = UICollectionView.CellRegistration<UICollectionViewListCell, Int> { cell, _, item in
                var content = cell.defaultContentConfiguration()
                content.text = "Session \(item)"
                cell.contentConfiguration = content
            }
            let source = UICollectionViewDiffableDataSource<Int, Int>(collectionView: grid) { grid, indexPath, item in
                grid.dequeueConfiguredReusableCell(using: registration, for: indexPath, item: item)
            }
            var generator = SeededGenerator(seed: 3)
            let items = Array(0..<10_000)
            let shuffled = items.shuffled(using: &generator)
            var flip = false
            let ms = Bench.measure {
                var snapshot = NSDiffableDataSourceSnapshot<Int, Int>()
                snapshot.appendSections([0, 1])
                snapshot.appendItems(Array((flip ? shuffled : items).prefix(5_000)), toSection: 0)
                snapshot.appendItems(Array((flip ? shuffled : items).suffix(5_000)), toSection: 1)
                flip.toggle()
                source.apply(snapshot, animatingDifferences: true, completion: nil)
                grid.layoutIfNeeded()
            }
            try Bench.report("diffable.apply.10k", ms)
        }

        @Test func snapshotEditsAcrossAHundredSections() throws {
            let ms = Bench.measure {
                var snapshot = NSDiffableDataSourceSnapshot<Int, Int>()
                snapshot.appendSections(Array(0..<100))
                for section in 0..<100 { snapshot.appendItems(Array(section * 100..<(section + 1) * 100), toSection: section) }
                for item in stride(from: 0, to: 10_000, by: 10) { snapshot.moveItem(item, afterItem: 9_999 - item == item ? 0 : 9_999 - item) }
                snapshot.deleteItems(Array(stride(from: 1, to: 10_000, by: 10)))
                snapshot.reconfigureItems(Array(stride(from: 2, to: 10_000, by: 10)))
                _ = snapshot.itemIdentifiers(inSection: 50).count
            }
            try Bench.report("snapshot.edits.10k", ms)
        }

        @Test func scrollingALongTable() throws {
            final class Rows: NSObject, UITableViewDataSource {
                func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 10_000 }
                func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
                    let cell = tableView.dequeueReusableCell(withIdentifier: "row", for: indexPath)
                    cell.textLabel?.text = "Row \(indexPath.row)"
                    cell.detailTextLabel?.text = "Detail"
                    return cell
                }
            }
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
            window.isHidden = false
            defer { window.isHidden = true }
            let rows = Rows()
            let table = UITableView(frame: window.bounds)
            table.register(UITableViewCell.self, forCellReuseIdentifier: "row")
            table.dataSource = rows
            window.addSubview(table)
            table.layoutIfNeeded()
            let ms = Bench.measure(runs: 5) {
                for step in 0..<200 {
                    table.contentOffset.y = CGFloat(step) * 90
                    table.layoutIfNeeded()
                }
                table.contentOffset.y = 0
                table.layoutIfNeeded()
            }
            try Bench.report("table.scroll.200", ms)
        }

        @Test func layingOutWrappingText() throws {
            let words = ["pottery", "weekend", "studio", "glaze", "wheel", "beginner", "kiln", "class", "evening", "tools"]
            var generator = SeededGenerator(seed: 9)
            let texts = (0..<500).map { _ in (0..<Int.random(in: 3...60, using: &generator)).map { _ in words.randomElement(using: &generator)! }.joined(separator: " ") }
            let label = UILabel()
            label.numberOfLines = 0
            label.font = .preferredFont(forTextStyle: .body)
            let ms = Bench.measure {
                for text in texts {
                    label.text = text
                    _ = label.sizeThatFits(CGSize(width: 300, height: CGFloat.greatestFiniteMagnitude))
                }
            }
            try Bench.report("text.layout.500", ms)
        }

        @Test func layingOutATallStack() throws {
            let root = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
            let scroll = UIScrollView(frame: root.bounds)
            root.addSubview(scroll)
            let stack = UIStackView()
            stack.axis = .vertical
            stack.spacing = 8
            stack.translatesAutoresizingMaskIntoConstraints = false
            scroll.addSubview(stack)
            NSLayoutConstraint.activate([
                stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 16),
                stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -16),
                stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
                stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
                stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32),
            ])
            for i in 0..<200 {
                let row = UIStackView()
                row.spacing = 12
                let title = UILabel()
                title.text = "Workshop \(i)"
                let price = UILabel()
                price.text = "$\(20 + i % 40)"
                price.setContentHuggingPriority(.required, for: .horizontal)
                row.addArrangedSubview(title)
                row.addArrangedSubview(price)
                stack.addArrangedSubview(row)
            }
            var wide = true
            let ms = Bench.measure {
                root.frame.size.width = wide ? 390 : 360
                scroll.frame = root.bounds
                wide.toggle()
                root.layoutIfNeeded()
            }
            try Bench.report("autolayout.stack.200", ms)
        }
    }
}
