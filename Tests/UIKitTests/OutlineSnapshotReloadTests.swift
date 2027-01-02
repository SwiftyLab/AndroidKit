import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct OutlineSnapshotReloadTests {
        @Test func reloadKeepsAnUnchangedOutlineAndDiscardsOnlyReplacedSections() async throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 740))
            window.isHidden = false
            defer { window.isHidden = true }
            let layout = UICollectionViewCompositionalLayout.list(using: UICollectionLayoutListConfiguration(appearance: .sidebar))
            let grid = UICollectionView(frame: window.bounds, collectionViewLayout: layout)
            window.addSubview(grid)
            let registration = UICollectionView.CellRegistration<UICollectionViewListCell, String> { cell, _, item in
                var configuration = cell.defaultContentConfiguration()
                configuration.text = item
                cell.contentConfiguration = configuration
                cell.accessories = [.outlineDisclosure()]
            }
            let source = UICollectionViewDiffableDataSource<Int, String>(collectionView: grid) { grid, path, item in
                grid.dequeueConfiguredReusableCell(using: registration, for: path, item: item)
            }
            var initial = NSDiffableDataSourceSnapshot<Int, String>()
            initial.appendSections([1, 2])
            var callbacks: [String] = []
            await withCheckedContinuation { next in
                source.apply(initial, animatingDifferences: false) {
                    callbacks.append("empty")
                    next.resume()
                }
            }
            var folders = NSDiffableDataSourceSectionSnapshot<String>()
            folders.append(["Drafts"])
            folders.append(["May", "June"], to: "Drafts")
            folders.expand(["Drafts"])
            await source.apply(folders, to: 1, animatingDifferences: false)
            var archive = NSDiffableDataSourceSectionSnapshot<String>()
            archive.append(["Archive"])
            archive.append(["April"], to: "Archive")
            await source.apply(archive, to: 2, animatingDifferences: false)
            window.layoutIfNeeded()
            let draft = IndexPath(item: 0, section: 0)
            let archived = IndexPath(item: 0, section: 1)
            #expect(grid._outlineState?(draft)?.isExpanded == true)
            #expect(grid._outlineState?(archived)?.hasChildren == true)
            var replacement = source.snapshot()
            replacement.deleteItems(["Archive"])
            replacement.appendItems(["Trash"], toSection: 2)
            await withCheckedContinuation { next in
                source.applySnapshotUsingReloadData(replacement) {
                    callbacks.append("reload")
                    next.resume()
                }
            }
            window.layoutIfNeeded()
            #expect(callbacks == ["empty", "reload"])
            #expect(source.snapshot(for: 1).isExpanded("Drafts"))
            #expect(source.snapshot(for: 2).items == ["Trash"])
            #expect(grid._outlineState?(archived) == nil)
            let may = try #require(grid.cellForItem(at: IndexPath(item: 1, section: 0)) as? UICollectionViewListCell)
            #expect(may.indentationLevel == 1)
            #expect(grid._outlineToggle?(draft) == true)
            #expect(source.snapshot().itemIdentifiers == ["Drafts", "Trash"])
        }

        @Test func tableCompletionReflectsTheNewIdentityAtAReusedRow() async {
            let table = UITableView(frame: CGRect(x: 0, y: 0, width: 280, height: 400), style: .plain)
            let source = UITableViewDiffableDataSource<Int, String>(tableView: table) { _, _, name in
                let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
                cell.textLabel?.text = name
                return cell
            }
            let first = IndexPath(row: 0, section: 0)
            var observed: [String] = []
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([2])
            snapshot.appendItems(["North", "South"], toSection: 2)
            await withCheckedContinuation { next in
                source.apply(snapshot, animatingDifferences: false) {
                    if let id = source.itemIdentifier(for: first) { observed.append(id) }
                    next.resume()
                }
            }
            snapshot.insertSections([1], beforeSection: 2)
            snapshot.appendItems(["West"], toSection: 1)
            snapshot.insertSections([3], afterSection: 2)
            snapshot.moveSection(3, afterSection: 1)
            snapshot.insertItems(["East"], beforeItem: "North")
            await withCheckedContinuation { next in
                source.applySnapshotUsingReloadData(snapshot) {
                    if let id = source.itemIdentifier(for: first) { observed.append(id) }
                    next.resume()
                }
            }
            #expect(observed == ["North", "West"])
            #expect(source.snapshot().sectionIdentifiers == [1, 3, 2])
            #expect(source.indexPath(for: "North") == IndexPath(row: 1, section: 2))
        }
    }
}
