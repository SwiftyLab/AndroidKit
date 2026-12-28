import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ReferenceSnapshotJourneyTests {
        @Test func reassignedRowsKeepTheirIdentityWhenASectionMoves() throws {
            let snapshot = NSDiffableDataSourceSnapshotReference()
            snapshot.appendSections(withIdentifiers: ["Today"])
            snapshot.insertSections(withIdentifiers: ["Drafts"], beforeSectionWithIdentifier: "Today")
            snapshot.insertSections(withIdentifiers: ["Later", "Trash"], afterSectionWithIdentifier: "Today")
            snapshot.moveSection(withIdentifier: "Later", beforeSectionWithIdentifier: "Today")
            snapshot.moveSection(withIdentifier: "Drafts", afterSectionWithIdentifier: "Today")
            snapshot.deleteSections(withIdentifiers: ["Trash"])
            #expect(snapshot.sectionIdentifiers as? [String] == ["Later", "Today", "Drafts"])
            #expect(snapshot.index(ofSectionIdentifier: "Trash") == NSNotFound)
            snapshot.appendItems(withIdentifiers: [2], intoSectionWithIdentifier: "Today")
            snapshot.insertItems(withIdentifiers: [1], beforeItemWithIdentifier: 2)
            snapshot.insertItems(withIdentifiers: [3, 4], afterItemWithIdentifier: 2)
            snapshot.appendItems(withIdentifiers: [5], intoSectionWithIdentifier: "Later")
            snapshot.moveItem(withIdentifier: 3, afterItemWithIdentifier: 5)
            snapshot.deleteItems(withIdentifiers: [4])
            #expect(snapshot.numberOfItems(inSection: "Today") == 2)
            #expect(snapshot.itemIdentifiers as? [Int] == [5, 3, 1, 2])
            let table = UITableView(frame: CGRect(x: 0, y: 0, width: 300, height: 320), style: .plain)
            let source = UITableViewDiffableDataSourceReference(tableView: table) { _, _, id in
                let cell = UITableViewCell(style: .default, reuseIdentifier: "task")
                cell.tag = id as? Int ?? -1
                return cell
            }
            source.defaultRowAnimation = .fade
            source.applySnapshot(snapshot, animatingDifferences: false)
            #expect(source.defaultRowAnimation == .fade)
            #expect(source.sectionIdentifier(for: 1) as? String == "Today")
            #expect(source.index(forSectionIdentifier: "Later") == 0)
            let path = try #require(source.indexPath(forItemIdentifier: 3))
            #expect(path == IndexPath(row: 1, section: 0))
            #expect(source.tableView(table, cellForRowAt: path).tag == 3)

            let edited = source.snapshot()
            edited.reloadItems(withIdentifiers: [5])
            edited.reconfigureItems(withIdentifiers: [3])
            edited.reloadSections(withIdentifiers: ["Today"])
            #expect(edited.reloadedItemIdentifiers as? [Int] == [5])
            #expect(edited.reconfiguredItemIdentifiers as? [Int] == [3])
            #expect(edited.reloadedSectionIdentifiers as? [String] == ["Today"])
            #expect(source.snapshot().reloadedItemIdentifiers.isEmpty)
            let detached = UITableViewDiffableDataSourceReference()
            detached.applySnapshot(edited, animatingDifferences: false)
            #expect(detached.snapshot().itemIdentifiers as? [Int] == [5, 3, 1, 2])
        }

        @Test func collectionProjectsOnlyExpandedDescendantsIntoTheFlatSnapshot() throws {
            let tree = NSDiffableDataSourceSectionSnapshotReference()
            tree.appendItems(["Folders"])
            tree.appendItems(["Books"], intoParentItem: "Folders")
            tree.insertItems(["Audio"], beforeItem: "Books")
            tree.insertItems(["Notes"], afterItem: "Books")
            tree.expandItems(["Folders"])
            #expect(tree.rootItems as? [String] == ["Folders"])
            #expect(tree.expandedItems() as? [String] == ["Folders"])
            #expect(tree.isExpanded("Folders") && tree.index(ofItem: "Books") == 2)
            #expect(tree.visualDescription().contains("Books"))
            let original = try #require(tree.copy(with: nil) as? NSDiffableDataSourceSectionSnapshotReference)
            let before = NSDiffableDataSourceSectionSnapshotReference()
            before.appendItems(["Art"])
            let after = NSDiffableDataSourceSectionSnapshotReference()
            after.appendItems(["Maps"])
            tree.insert(before, beforeItem: "Books")
            tree.insert(after, afterItem: "Books")
            tree.deleteItems(["Notes", "Audio"])
            #expect(tree.visibleItems as? [String] == ["Folders", "Art", "Books", "Maps"])
            #expect(original.containsItem("Notes") && !original.containsItem("Maps"))
            tree.replaceChildren(ofParentItem: "Folders", with: after)
            tree.expandItems(["Folders"])
            after.deleteAllItems()
            #expect(tree.visibleItems as? [String] == ["Folders", "Maps"])
            let collection = UICollectionView(frame: CGRect(x: 0, y: 0, width: 300, height: 240),
                                              collectionViewLayout: UICollectionViewFlowLayout())
            let source = UICollectionViewDiffableDataSourceReference(collectionView: collection) { _, _, item in
                let cell = UICollectionViewCell(frame: .zero)
                cell.accessibilityLabel = item as? String
                return cell
            }
            source.supplementaryViewProvider = { _, kind, path in
                let view = UICollectionReusableView(frame: .zero)
                view.accessibilityLabel = "\(kind)-\(path.section)"
                return view
            }
            #expect(source.supplementaryViewProvider != nil)
            let snapshot = NSDiffableDataSourceSnapshotReference()
            snapshot.appendSections(withIdentifiers: ["Library"])
            source.applySnapshot(snapshot, animatingDifferences: false)
            source.applySnapshot(tree, toSection: "Library", animatingDifferences: false)
            let path = try #require(source.indexPath(forItemIdentifier: "Maps"))
            #expect(source.itemIdentifier(for: path) as? String == "Maps")
            #expect(source.sectionIdentifier(for: path.section) as? String == "Library")
            #expect(source.index(forSectionIdentifier: "Library") == 0)
            #expect(source.numberOfSections(in: collection) == 1)
            #expect(source.collectionView(collection, numberOfItemsInSection: 0) == 2)
            #expect(source.collectionView(collection, cellForItemAt: path).accessibilityLabel == "Maps")
            let header = source.collectionView(collection, viewForSupplementaryElementOfKind: "title", at: path)
            #expect(header.accessibilityLabel == "title-0")
            let reduced = source.snapshot(forSection: "Library")
            reduced.collapseItems(["Folders"])
            source.applySnapshot(reduced, toSection: "Library", animatingDifferences: false)
            #expect(source.indexPath(forItemIdentifier: "Maps") == nil)
            #expect(source.snapshot(forSection: "Library").containsItem("Maps"))
            let restored = UICollectionViewDiffableDataSourceReference()
            restored.applySnapshot(usingReloadData: source.snapshot())
            #expect(restored.snapshot().itemIdentifiers as? [String] == ["Folders"])
        }
    }
}
