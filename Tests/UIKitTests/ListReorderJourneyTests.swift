import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ListReorderJourneyTests {
        private let frame = CGRect(x: 0, y: 0, width: 300, height: 400)
        private let first = IndexPath(item: 0, section: 0)

        @Test func tableAndCollectionFollowTheSameReorder() async throws {
            useTestFonts()
            let table = UITableView(frame: frame, style: .plain)
            let rows = UITableViewDiffableDataSource<String, Int>(tableView: table) { _, _, id in
                let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
                cell.tag = id
                return cell
            }
            let grid = UICollectionView(frame: frame, collectionViewLayout: UICollectionViewFlowLayout())
            let tiles = UICollectionViewDiffableDataSource<String, Int>(collectionView: grid) { _, _, id in
                let cell = UICollectionViewCell(frame: .zero)
                cell.tag = id
                return cell
            }
            var snapshot = NSDiffableDataSourceSnapshot<String, Int>()
            snapshot.appendSections(["North", "South"])
            snapshot.appendItems([10, 20], toSection: "North")
            await rows.applySnapshotUsingReloadData(snapshot)
            await tiles.applySnapshotUsingReloadData(snapshot)
            snapshot.appendItems([30], toSection: "South")
            await rows.apply(snapshot, animatingDifferences: false)
            await tiles.apply(snapshot, animatingDifferences: false)
            #expect(rows.snapshot().numberOfItems == 3 && tiles.snapshot().numberOfItems == 3)
            var destination = first
            destination.section = rows.tableView(table, sectionForSectionIndexTitle: "South", at: 1)
            #expect(tiles.indexTitles(for: grid) == nil)
            #expect(tiles.collectionView(grid, indexPathForIndexTitle: "South", at: 1) == destination)
            destination.item = 1
            #expect(!rows.tableView(table, canMoveRowAt: first))
            rows.tableView(table, commit: .delete, forRowAt: first)
            #expect(rows.itemIdentifier(for: first) == 10)
            rows.tableView(table, moveRowAt: first, to: destination)

            var transaction: NSDiffableDataSourceTransaction<String, Int>?
            tiles.reorderingHandlers.didReorder = { transaction = $0 }
            tiles.collectionView(grid, moveItemAt: first, to: destination)
            let change = try #require(transaction)
            let result = change.initialSnapshot.itemIdentifiers.applying(change.difference)
            #expect(result == rows.snapshot().itemIdentifiers && result == [20, 30, 10])
            #expect(change.sectionTransactions.count == 2)
            for section in change.sectionTransactions {
                #expect(section.initialSnapshot.items.applying(section.difference) == section.finalSnapshot.items)
            }
            var outline = NSDiffableDataSourceSectionSnapshot(tiles.snapshot(for: "North"))
            outline.append([21], to: 20)
            outline.expand([20])
            await tiles.apply(outline, to: "North", animatingDifferences: false)
            #expect(tiles.snapshot().itemIdentifiers == [20, 21, 30, 10])
            table.reloadData()
            table.reloadSectionIndexTitles()
            table.beginUpdates()
            #expect(!table.hasUncommittedUpdates)
            table.reloadSections(IndexSet(integer: 0), with: .none)
            #expect(table.hasUncommittedUpdates)
            table.endUpdates()
            table.moveSection(0, toSection: 0)
            #expect(!table.hasUncommittedUpdates)
            table.isEditing = true
            table.performUsingPresentationValues {
                let ip = table.presentationIndexPath(forDataSourceIndexPath: destination)
                let section = table.presentationSectionIndex(forDataSourceSectionIndex: 1)
                #expect(table.dataSourceIndexPath(forPresentationIndexPath: ip) == destination)
                #expect(table.dataSourceSectionIndex(forPresentationSectionIndex: section) == 1)
            }
            table.selectRow(at: first, animated: false, scrollPosition: .none)
            table.scrollToNearestSelectedRow(at: .middle, animated: false)
            #expect(table.rect(forSection: 0).height >= table.rectForFooter(inSection: 0).height)
            #expect(table.footerView(forSection: 0) == nil)
            table.touchesMoved([UITouch()], with: UIEvent())
            grid.touchesMoved([UITouch()], with: UIEvent())
        }

        @Test func nibAndStoryboardTemplatesConfigureReusableViews() throws {
            let owner = UIViewController()
            let loader = IBDocumentLoader(owner: owner, bundle: nil, externalObjects: ["host": owner])
            let coder = loader.coder(["route": "local", "highlight": true, "index": 7, "spacing": 2.5])
            #expect(coder.allowsKeyedCoding && coder.containsValue(forKey: "route"))
            #expect(coder.decodeObject(forKey: "route") as? String == "local" && coder.decodeBool(forKey: "highlight"))
            #expect(coder.decodeInteger(forKey: "index") == 7 && coder.decodeInt32(forKey: "index") == 7)
            #expect(coder.decodeInt64(forKey: "index") == 7 && coder.decodeFloat(forKey: "spacing") == 2.5)
            #expect(coder.decodeDouble(forKey: "spacing") == 2.5 && loader.externalObject("host") as? UIViewController === owner)
            #expect(loader.image(named: "missing-journey-image") == nil)
            let grid = UICollectionView(frame: frame, collectionViewLayout: UICollectionViewFlowLayout())
            let header = UICollectionView.elementKindSectionHeader
            IBRuntime.registerPrototype(grid, reuseIdentifier: "stop", loader: loader, owner: owner) { context in
                let cell = UICollectionViewCell(frame: .zero)
                cell.tag = context.owner as? UIViewController === owner ? 1 : 0
                return cell
            }
            IBRuntime.registerPrototype(grid, kind: header, reuseIdentifier: "route", loader: loader, owner: owner) { _ in
                UICollectionReusableView(frame: .zero)
            }
            #expect(grid.dequeueReusableCell(withReuseIdentifier: "stop", for: first).tag == 1)
            let prototype = grid.dequeueReusableSupplementaryView(ofKind: header, withReuseIdentifier: "route", for: first)
            #expect(prototype.reuseIdentifier == "route")
            UINib.register(name: "JourneyRow") { _ in [UICollectionViewCell(frame: .zero)] }
            UINib.register(name: "JourneyHeader") { _ in [UICollectionReusableView(frame: .zero)] }
            defer {
                UINib.unregister(name: "JourneyRow")
                UINib.unregister(name: "JourneyHeader")
            }
            let rowNib = UINib(nibName: "JourneyRow", bundle: nil)
            let headerNib = UINib(nibName: "JourneyHeader", bundle: nil)
            let registration = UICollectionView.CellRegistration<UICollectionViewCell, Int>(cellNib: rowNib) { row, _, id in row.tag = id }
            let supplementary = UICollectionView.SupplementaryRegistration<UICollectionReusableView>(
                supplementaryNib: headerNib, elementKind: header
            ) { view, _, index in view.tag = index.section + 5 }
            let row = grid.dequeueConfiguredReusableCell(using: registration, for: first, item: 2)
            let section = grid.dequeueConfiguredReusableSupplementary(using: supplementary, for: first)
            #expect(row.tag == 2 && section.tag == 5 && row.sizeThatFits(frame.size) == row.bounds.size)
            grid.register(headerNib, forSupplementaryViewOfKind: header, withReuseIdentifier: "direct")
            #expect(grid.dequeueReusableSupplementaryView(ofKind: header, withReuseIdentifier: "direct", for: first).reuseIdentifier == "direct")
            let table = UITableView(frame: frame, style: .plain)
            UINib.register(name: "JourneyFooter") { _ in [UITableViewHeaderFooterView(reuseIdentifier: "footer")] }
            defer { UINib.unregister(name: "JourneyFooter") }
            table.register(UINib(nibName: "JourneyFooter", bundle: nil), forHeaderFooterViewReuseIdentifier: "footer")
            #expect(table.dequeueReusableHeaderFooterView(withIdentifier: "footer")?.reuseIdentifier == "footer")
            #expect(UINib(data: Data(), bundle: nil).instantiate(withOwner: owner).isEmpty)
            #expect(UINib().instantiate(withOwner: owner).isEmpty)
            let old = grid.collectionViewLayout
            _ = grid.startInteractiveTransition(to: UICollectionViewFlowLayout(), completion: nil)
            grid.cancelInteractiveTransition()
            #expect(grid.collectionViewLayout === old)
        }

        @Test func listCellAccessoriesRespectCustomOrderingAndSeparatorSettings() throws {
            useTestFonts()
            let cell = try #require(UICollectionViewListCell(coder: NSCoder()))
            cell.indentationLevel = 2
            let insert = UICellAccessory.insert(options: .init(tintColor: .blue))
            let multi = UICellAccessory.multiselect(options: .init(backgroundColor: .gray))
            let label = UICellAccessory.label(text: "B", options: .init(adjustsFontForContentSizeCategory: true))
            let detail = UICellAccessory.detail(options: .init(tintColor: .orange))
            let after = UICellAccessory.Placement.position(after: label)
            let before = UICellAccessory.Placement.position(before: detail)
            #expect(after([label, detail]) == 1 && before([label, detail]) == 1)
            let icon = UIView()
            let custom = UICellAccessory.customView(configuration: .init(customView: icon, placement: .trailing(at: after)))
            cell.accessories = [insert, multi, label, detail, custom]
            guard case .customView(let view) = custom.accessoryType else { Issue.record("Missing custom accessory"); return }
            #expect(view === icon && cell.indentationLevel == 2 && cell.separatorLayoutGuide.owningView === cell)
            let divider = UIListSeparatorConfiguration(listAppearance: .plain)
            var muted = divider
            muted.bottomSeparatorVisibility = .hidden
            #expect(Set([divider, muted, muted]).count == 2)
            #expect(muted.bottomSeparatorVisibility == .hidden && divider.bottomSeparatorVisibility != .hidden)
        }

        @Test func placeholderUpdatesAndEditingStateSurviveConfigurationChanges() throws {
            useTestFonts()
            let tableProposal = UITableViewDropProposal(operation: .move)
            let gridProposal = UICollectionViewDropProposal(operation: .copy)
            #expect(tableProposal.intent == .unspecified && gridProposal.intent == .unspecified)
            #expect(UICollectionViewPlaceholder()._insertionIndexPath == first)
            let placeholder = UICollectionViewPlaceholder(insertionIndexPath: first, reuseIdentifier: "row")
            #expect(placeholder._reuseIdentifier == "row")
            let row = UITableViewCell(style: .default, reuseIdentifier: nil)
            let pending = UITableViewPlaceholder()
            pending.cellUpdateHandler = { cell in
                var content = cell.defaultContentConfiguration()
                content.text = "Loading"
                cell.contentConfiguration = content
            }
            pending.cellUpdateHandler?(row)
            row.backgroundConfiguration = row.defaultBackgroundConfiguration()
            let highlight = UIView()
            row.selectedBackgroundView = highlight
            row.isSelected = true
            row.isEditing = true
            #expect(row.isSelected && row.isEditing && row.selectedBackgroundView === highlight)
            #expect((row.contentConfiguration as? UIListContentConfiguration)?.text == "Loading")
            #expect(UITableViewRowAction().style == .default)
            let footer = try #require(UITableViewHeaderFooterView(coder: NSCoder()))
            #expect(footer.detailTextLabel?.superview === footer.contentView)
            var configuration = footer.defaultContentConfiguration()
            configuration.text = "End"
            footer.contentConfiguration = configuration
            footer.setNeedsUpdateConfiguration()
            footer.updateConfiguration(using: footer.configurationState)
            #expect((footer.contentConfiguration as? UIListContentConfiguration)?.text == "End")
        }
    }
}
