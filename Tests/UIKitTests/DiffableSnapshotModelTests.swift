import Foundation
import Testing
import UIKit

// Seeded random edits of a diffable snapshot, checked step by step against a plain model of what iOS does with each
// edit: adding an item that's already there moves it, deleting a section takes its items with it, and so on. The
// same snapshots are then applied to a table and a collection view, which must show exactly the snapshot's items.

/// SplitMix64: the same seed gives the same edits on every platform, so a failure names the seed that reproduces it.
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Sections in order, each with its items in order.
struct SnapshotModel: Equatable {
    var sections: [(id: Int, items: [String])] = []

    static func == (a: SnapshotModel, b: SnapshotModel) -> Bool {
        a.sections.map(\.id) == b.sections.map(\.id) && a.sections.map(\.items) == b.sections.map(\.items)
    }

    init() {}

    init(_ snapshot: NSDiffableDataSourceSnapshot<Int, String>) {
        sections = snapshot.sectionIdentifiers.map { ($0, snapshot.itemIdentifiers(inSection: $0)) }
    }

    var items: [String] { sections.flatMap(\.items) }

    mutating func remove(_ items: [String]) {
        let doomed = Set(items)
        for s in sections.indices { sections[s].items.removeAll { doomed.contains($0) } }
    }

    func location(of item: String) -> (Int, Int)? {
        for (s, section) in sections.enumerated() { if let i = section.items.firstIndex(of: item) { return (s, i) } }
        return nil
    }
}

/// One edit, applied to both the snapshot and the model.
enum SnapshotEdit {
    case appendSections([Int]), insertSections([Int], before: Int), insertSectionsAfter([Int], after: Int)
    case deleteSections([Int]), moveSection(Int, before: Int), moveSectionAfter(Int, after: Int)
    case appendItems([String], to: Int?), insertItems([String], before: String), insertItemsAfter([String], after: String)
    case deleteItems([String]), moveItem(String, before: String), moveItemAfter(String, after: String)
    case reloadItems([String]), reconfigureItems([String]), reloadSections([Int]), deleteAll

    func apply(to snapshot: inout NSDiffableDataSourceSnapshot<Int, String>) {
        switch self {
        case .appendSections(let ids): snapshot.appendSections(ids)
        case .insertSections(let ids, let target): snapshot.insertSections(ids, beforeSection: target)
        case .insertSectionsAfter(let ids, let target): snapshot.insertSections(ids, afterSection: target)
        case .deleteSections(let ids): snapshot.deleteSections(ids)
        case .moveSection(let id, let target): snapshot.moveSection(id, beforeSection: target)
        case .moveSectionAfter(let id, let target): snapshot.moveSection(id, afterSection: target)
        case .appendItems(let ids, let section): snapshot.appendItems(ids, toSection: section)
        case .insertItems(let ids, let target): snapshot.insertItems(ids, beforeItem: target)
        case .insertItemsAfter(let ids, let target): snapshot.insertItems(ids, afterItem: target)
        case .deleteItems(let ids): snapshot.deleteItems(ids)
        case .moveItem(let id, let target): snapshot.moveItem(id, beforeItem: target)
        case .moveItemAfter(let id, let target): snapshot.moveItem(id, afterItem: target)
        case .reloadItems(let ids): snapshot.reloadItems(ids)
        case .reconfigureItems(let ids): snapshot.reconfigureItems(ids)
        case .reloadSections(let ids): snapshot.reloadSections(ids)
        case .deleteAll: snapshot.deleteAllItems()
        }
    }

    func apply(to model: inout SnapshotModel) {
        switch self {
        case .appendSections(let ids): model.sections += ids.map { ($0, []) }
        case .insertSections(let ids, let target):
            let i = model.sections.firstIndex { $0.id == target }!
            model.sections.insert(contentsOf: ids.map { ($0, []) }, at: i)
        case .insertSectionsAfter(let ids, let target):
            let i = model.sections.firstIndex { $0.id == target }!
            model.sections.insert(contentsOf: ids.map { ($0, []) }, at: i + 1)
        case .deleteSections(let ids): model.sections.removeAll { ids.contains($0.id) }
        case .moveSection(let id, let target), .moveSectionAfter(let id, let target):
            let section = model.sections.remove(at: model.sections.firstIndex { $0.id == id }!)
            let t = model.sections.firstIndex { $0.id == target }!
            if case .moveSection = self { model.sections.insert(section, at: t) } else { model.sections.insert(section, at: t + 1) }
        case .appendItems(let ids, let section):
            model.remove(ids)
            let s = section.map { id in model.sections.firstIndex { $0.id == id }! } ?? model.sections.count - 1
            model.sections[s].items += ids
        case .insertItems(let ids, let target), .insertItemsAfter(let ids, let target):
            model.remove(ids)
            let (s, i) = model.location(of: target)!
            let after: Bool = if case .insertItemsAfter = self { true } else { false }
            model.sections[s].items.insert(contentsOf: ids, at: after ? i + 1 : i)
        case .deleteItems(let ids): model.remove(ids)
        case .moveItem(let id, let target), .moveItemAfter(let id, let target):
            model.remove([id])
            let (s, i) = model.location(of: target)!
            let after: Bool = if case .moveItemAfter = self { true } else { false }
            model.sections[s].items.insert(id, at: after ? i + 1 : i)
        case .reloadItems, .reconfigureItems, .reloadSections: break
        case .deleteAll: model.sections = []
        }
    }

    /// An edit that's valid for the model as it is, so that iOS would accept it too.
    static func random(for model: SnapshotModel, next: inout Int, using rng: inout SeededGenerator) -> SnapshotEdit {
        func freshSections() -> [Int] {
            (0..<Int.random(in: 1...2, using: &rng)).map { _ in next += 1; return next }
        }
        func freshItems() -> [String] {
            (0..<Int.random(in: 1...4, using: &rng)).map { _ in next += 1; return "i\(next)" }
        }
        /// New items, with now and then one that's already in the snapshot, which then moves.
        func someItems(excluding excluded: String? = nil) -> [String] {
            var ids = freshItems()
            if let existing = model.items.filter({ $0 != excluded }).randomElement(using: &rng), Bool.random(using: &rng) {
                ids.insert(existing, at: Int.random(in: 0...ids.count, using: &rng))
            }
            return ids
        }
        let sections = model.sections.map(\.id), items = model.items
        guard !sections.isEmpty else { return .appendSections(freshSections()) }
        switch Int.random(in: 0..<16, using: &rng) {
        case 0: return .appendSections(freshSections())
        case 1: return .insertSections(freshSections(), before: sections.randomElement(using: &rng)!)
        case 2: return .insertSectionsAfter(freshSections(), after: sections.randomElement(using: &rng)!)
        case 3 where sections.count > 2: return .deleteSections([sections.randomElement(using: &rng)!])
        case 4 where sections.count > 1:
            let pair = sections.shuffled(using: &rng)
            return Bool.random(using: &rng) ? .moveSection(pair[0], before: pair[1]) : .moveSectionAfter(pair[0], after: pair[1])
        case 5, 6: return .appendItems(someItems(), to: Bool.random(using: &rng) ? sections.randomElement(using: &rng)! : nil)
        case 7 where !items.isEmpty:
            let target = items.randomElement(using: &rng)!
            return .insertItems(someItems(excluding: target), before: target)
        case 8 where !items.isEmpty:
            let target = items.randomElement(using: &rng)!
            return .insertItemsAfter(someItems(excluding: target), after: target)
        case 9 where items.count > 3: return .deleteItems(Array(items.shuffled(using: &rng).prefix(2)))
        case 10 where items.count > 1, 11 where items.count > 1:
            let pair = items.shuffled(using: &rng)
            return Bool.random(using: &rng) ? .moveItem(pair[0], before: pair[1]) : .moveItemAfter(pair[0], after: pair[1])
        case 12 where !items.isEmpty: return .reloadItems([items.randomElement(using: &rng)!])
        case 13 where !items.isEmpty: return .reconfigureItems([items.randomElement(using: &rng)!])
        case 14: return .reloadSections([sections.randomElement(using: &rng)!])
        case 15 where Int.random(in: 0..<8, using: &rng) == 0: return .deleteAll
        default: return .appendItems(freshItems(), to: sections.randomElement(using: &rng)!)
        }
    }
}

extension SharedStateTests {
    @MainActor @Suite struct DiffableSnapshotModelTests {
        static let seeds: [UInt64] = [1, 2, 3, 5, 8, 13, 21, 34, 55, 89, 144, 233]

        @Test(arguments: seeds) func randomEditsMatchTheModel(seed: UInt64) {
            var rng = SeededGenerator(seed: seed)
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            var model = SnapshotModel(), next = 0, history: [String] = []
            for _ in 0..<300 {
                let edit = SnapshotEdit.random(for: model, next: &next, using: &rng)
                history.append(String(describing: edit))
                edit.apply(to: &snapshot)
                edit.apply(to: &model)
                guard SnapshotModel(snapshot) == model else {
                    Issue.record("seed \(seed): the snapshot differs from the model after \(history.suffix(5))")
                    return
                }
                #expect(snapshot.numberOfItems == model.items.count && snapshot.itemIdentifiers == model.items)
                for (s, section) in model.sections.enumerated() {
                    #expect(snapshot.indexOfSection(section.id) == s)
                    for item in section.items { #expect(snapshot.sectionIdentifier(containingItem: item) == section.id) }
                }
                if let item = model.items.randomElement(using: &rng) { #expect(snapshot.indexOfItem(item) == model.items.firstIndex(of: item)) }
            }
        }

        @Test(arguments: seeds.prefix(6)) func listsShowEachAppliedSnapshot(seed: UInt64) {
            var rng = SeededGenerator(seed: seed)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 640))
            let table = UITableView(frame: CGRect(x: 0, y: 0, width: 320, height: 320))
            let layout = UICollectionViewFlowLayout()
            layout.itemSize = CGSize(width: 300, height: 40)
            let grid = UICollectionView(frame: CGRect(x: 0, y: 320, width: 320, height: 320), collectionViewLayout: layout)
            table.register(UITableViewCell.self, forCellReuseIdentifier: "row")
            grid.register(TitledCell.self, forCellWithReuseIdentifier: "cell")
            window.addSubview(table)
            window.addSubview(grid)
            window.isHidden = false
            defer { window.isHidden = true }
            let rows = UITableViewDiffableDataSource<Int, String>(tableView: table) { table, indexPath, item in
                let cell = table.dequeueReusableCell(withIdentifier: "row", for: indexPath)
                cell.textLabel?.text = item
                return cell
            }
            let cells = UICollectionViewDiffableDataSource<Int, String>(collectionView: grid) { grid, indexPath, item in
                let cell = grid.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath) as! TitledCell
                cell.title = item
                return cell
            }
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            var model = SnapshotModel(), next = 0
            for step in 0..<60 {
                for _ in 0..<Int.random(in: 1...4, using: &rng) {
                    let edit = SnapshotEdit.random(for: model, next: &next, using: &rng)
                    edit.apply(to: &snapshot)
                    edit.apply(to: &model)
                }
                let animated = step % 3 != 0
                rows.apply(snapshot, animatingDifferences: animated)
                cells.apply(snapshot, animatingDifferences: animated)
                table.layoutIfNeeded()
                grid.layoutIfNeeded()
                #expect(table.numberOfSections == model.sections.count && grid.numberOfSections == model.sections.count)
                for (s, section) in model.sections.enumerated() {
                    #expect(table.numberOfRows(inSection: s) == section.items.count, "seed \(seed), step \(step)")
                    #expect(grid.numberOfItems(inSection: s) == section.items.count, "seed \(seed), step \(step)")
                }
                #expect(SnapshotModel(rows.snapshot()) == model && SnapshotModel(cells.snapshot()) == model)
                for indexPath in table.indexPathsForVisibleRows ?? [] {
                    #expect(table.cellForRow(at: indexPath)?.textLabel?.text == rows.itemIdentifier(for: indexPath))
                }
                for indexPath in grid.indexPathsForVisibleItems {
                    #expect((grid.cellForItem(at: indexPath) as? TitledCell)?.title == cells.itemIdentifier(for: indexPath))
                }
                for item in model.items.prefix(3) {
                    let (s, i) = model.location(of: item)!
                    #expect(rows.indexPath(for: item) == IndexPath(row: i, section: s))
                }
            }
        }
    }
}

final class TitledCell: UICollectionViewCell {
    var title: String?
}
