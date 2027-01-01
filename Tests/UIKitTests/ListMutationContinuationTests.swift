import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ListMutationContinuationTests {
        private final class Rows: NSObject, UITableViewDataSource, UITableViewDelegate {
            var counts = [4, 2]
            var dismissed = Set<IndexPath>()
            func numberOfSections(in tableView: UITableView) -> Int { counts.count }
            func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { counts[section] }
            func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
                let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
                cell.tag = indexPath.section * 10 + indexPath.row
                return cell
            }
            func tableView(_ tableView: UITableView, didEndDisplaying cell: UITableViewCell, forRowAt path: IndexPath) {
                dismissed.insert(path)
            }
        }

        private func table(_ rows: Rows) -> UITableView {
            let table = UITableView(frame: CGRect(x: 0, y: 0, width: 300, height: 450), style: .plain)
            table.dataSource = rows
            table.delegate = rows
            table.rowHeight = 48
            table.reloadData()
            table.layoutIfNeeded()
            return table
        }

        @Test func lateDataRefreshDuringATapDiscardsObsoleteRowsAndSections() throws {
            useTestFonts()
            let rows = Rows()
            let list = table(rows)
            let last = IndexPath(row: 3, section: 0)
            let first = IndexPath(row: 0, section: 0)
            let survivor = try #require(list.cellForRow(at: first))
            let finger = UITouch()
            let event = UIEvent()
            finger._location = CGPoint(x: 20, y: list.rectForRow(at: last).midY)
            list.touchesBegan([finger], with: event)
            #expect(list.cellForRow(at: last)?.isHighlighted == true)
            finger._location.y = 500
            list.touchesMoved([finger], with: event)
            #expect(list.cellForRow(at: last)?.isHighlighted == false)
            list.touchesEnded([finger], with: event)
            #expect(list.indexPathForSelectedRow == nil)
            finger._location.y = list.rectForRow(at: last).midY
            list.touchesBegan([finger], with: event)
            // The update says what went, as iOS requires: counts that change without it end the app.
            list.beginUpdates()
            rows.counts = [2]
            list.deleteRows(at: [IndexPath(row: 2, section: 0), last], with: .none)
            list.deleteSections([1], with: .none)
            list.endUpdates()
            list.layoutIfNeeded()
            list.touchesEnded([finger], with: event)
            #expect(list.numberOfSections == 1 && list.numberOfRows(inSection: 0) == 2)
            #expect(list.indexPathForSelectedRow == nil && list.cellForRow(at: last) == nil)
            #expect(list.cellForRow(at: first) === survivor)
            #expect(rows.dismissed.contains(last))
            #expect(rows.dismissed.contains(IndexPath(row: 1, section: 1)))
        }

        @Test func cancelledReorderRestoresThePresentationToDataSourceMapping() throws {
            useTestFonts()
            let rows = Rows()
            let list = table(rows)
            defer { withExtendedLifetime(rows) {} }
            let items = (0..<4).map { IndexPath(row: $0, section: 0) }
            let cell = try #require(list.cellForRow(at: items[0]))
            list._beginReorder(cell, at: cell.center)
            list._updateReorder(to: CGPoint(x: 140, y: list.rectForRow(at: items[2]).midY))
            let during = items.map { list._dataIndexPath($0).row }
            #expect(during == [1, 2, 0, 3])
            list._endReorder(commit: false)
            #expect(items.map { list._dataIndexPath($0) } == items)
            #expect(list.cellForRow(at: items[0]) === cell)
            #expect(cell.alpha == 1 && cell.layer.shadowOpacity == 0)
        }

        @Test func collectionReorderKeepsTheOriginalSelectionWhenCancelled() throws {
            useTestFonts()
            let rows = ListGridModel([4])
            let flow = UICollectionViewFlowLayout()
            flow.itemSize = CGSize(width: 80, height: 48)
            let list = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 200), collectionViewLayout: flow)
            list.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            list.dataSource = rows
            list.layoutIfNeeded()
            let items = (0..<4).map { IndexPath(item: $0, section: 0) }
            let first = try #require(list.cellForItem(at: items[0]))
            let third = try #require(list.cellForItem(at: items[2]))
            let finger = UITouch()
            finger._location = first.center
            list.touchesBegan([finger], with: UIEvent())
            #expect(first.isHighlighted)
            list.touchesEnded([finger], with: UIEvent())
            #expect(!first.isHighlighted && first.isSelected)
            #expect(!list._toggleOutline(at: items[0]))
            #expect(list.beginInteractiveMovementForItem(at: items[0]))
            list.updateInteractiveMovementTargetPosition(third.center)
            let mapping = items.map { list._dataIndexPath($0).item }
            #expect(mapping == [1, 2, 0, 3])
            list.cancelInteractiveMovement()
            #expect(rows.moves.isEmpty)
            #expect(list.indexPathsForSelectedItems == [items[0]])
            list.reloadItems(at: [items[3]])
            list.layoutIfNeeded()
            #expect(list.cellForItem(at: items[0]) === first && first.isSelected)
        }

        private final class UnavailableLayout: UICollectionViewLayout {
            override var collectionViewContentSize: CGSize { CGSize(width: 200, height: 600) }
        }

        @Test func pendingLayoutDoesNotPrefetchOrMoveUnmeasuredItems() {
            let source = ListGridModel([12])
            let list = UICollectionView(frame: CGRect(x: 0, y: 0, width: 200, height: 160), collectionViewLayout: UnavailableLayout())
            list.dataSource = source
            list.prefetchDataSource = source
            list.layoutIfNeeded()
            let last = IndexPath(item: 11, section: 0)
            #expect(list.visibleCells.isEmpty && source.prefetched.isEmpty)
            #expect(list.beginInteractiveMovementForItem(at: last))
            list.updateInteractiveMovementTargetPosition(CGPoint(x: 30, y: 30))
            list.cancelInteractiveMovement()
            #expect(source.moves.isEmpty && list.numberOfItems(inSection: 0) == 12)
        }

        private final class AnonymousAttributes: UICollectionViewLayoutAttributes {
            override var representedElementKind: String? { nil }
        }

        private final class AccessoryLayout: UICollectionViewLayout {
            override var collectionViewContentSize: CGSize { CGSize(width: 220, height: 100) }
            override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
                let first = IndexPath(item: 0, section: 0)
                let background = AnonymousAttributes(forDecorationViewOfKind: "panel", with: first)
                background.frame = CGRect(origin: .zero, size: collectionViewContentSize)
                let title = AnonymousAttributes(forSupplementaryViewOfKind: "title", with: first)
                title.frame = CGRect(x: 0, y: 0, width: 220, height: 34)
                return [background, title]
            }
        }

        @Test func supplementaryAndDecorationViewsFromACustomLayoutHaveSeparateReusePools() throws {
            let rows = ListGridModel([1])
            defer { withExtendedLifetime(rows) {} }
            let layout = AccessoryLayout()
            layout.register(UICollectionReusableView.self, forDecorationViewOfKind: "")
            let list = UICollectionView(frame: CGRect(x: 0, y: 0, width: 220, height: 140), collectionViewLayout: layout)
            list.register(UICollectionReusableView.self, forSupplementaryViewOfKind: "", withReuseIdentifier: "supp")
            list.dataSource = rows
            list.layoutIfNeeded()
            let header = try #require(list.supplementaryView(forElementKind: "", at: IndexPath(item: 0, section: 0)))
            #expect(header.bounds.height == 34)
            let views = list.subviews.compactMap { $0 as? UICollectionReusableView }
            #expect(views.contains { $0 !== header && $0.bounds.height == 100 })
            #expect(list.visibleCells.isEmpty)
        }
    }
}

extension SharedStateTests.ListMutationContinuationTests {
    @Test(arguments: [true, false])
    func repeatingEstimatedCardsFillTheirAssignedSlotsInsideANestedGroup(vertical: Bool) throws {
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
            widthDimension: .estimated(40), heightDimension: .estimated(28)))
        item.edgeSpacing = NSCollectionLayoutEdgeSpacing(leading: vertical ? .fixed(5) : nil,
                                                         top: vertical ? nil : .fixed(5), trailing: nil, bottom: nil)
        let innerSize = NSCollectionLayoutSize(widthDimension: vertical ? .estimated(80) : .absolute(160),
                                               heightDimension: vertical ? .absolute(160) : .estimated(80))
        let inner = vertical
            ? NSCollectionLayoutGroup.vertical(layoutSize: innerSize, repeatingSubitem: item, count: 2)
            : NSCollectionLayoutGroup.horizontal(layoutSize: innerSize, repeatingSubitem: item, count: 2)
        let container = NSCollectionLayoutGroup.horizontal(layoutSize: NSCollectionLayoutSize(
            widthDimension: .absolute(200), heightDimension: .absolute(180)), subitems: [inner])
        let layout = UICollectionViewCompositionalLayout(section: NSCollectionLayoutSection(group: container))
        let source = ListGridModel([2])
        defer { withExtendedLifetime(source) {} }
        let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 220, height: 300), collectionViewLayout: layout)
        grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        grid.dataSource = source
        let first = try #require(grid.layoutAttributesForItem(at: IndexPath(item: 0, section: 0)))
        let second = try #require(grid.layoutAttributesForItem(at: IndexPath(item: 1, section: 0)))
        if vertical {
            #expect(first.frame.height == 80 && first.frame.maxY == second.frame.minY)
            #expect(first.frame.minX == 5 && first._fixedHeight && !first._fixedWidth)
        } else {
            #expect(first.frame.width == 80 && first.frame.maxX == second.frame.minX)
            #expect(first.frame.minY == 5 && first._fixedWidth && !first._fixedHeight)
        }
    }
}

extension SharedStateTests.ListMutationContinuationTests {
    @Test func horizontalSectionsRetainTheirPinnedHeaderAndScrollVerticallyWithinEachBand() throws {
        let config = UICollectionViewCompositionalLayoutConfiguration()
        config.scrollDirection = .horizontal
        let banner = NSCollectionLayoutBoundarySupplementaryItem(
            layoutSize: .init(widthDimension: .absolute(32), heightDimension: .fractionalHeight(1)),
            elementKind: "header", alignment: .leading)
        banner.pinToVisibleBounds = true
        config.boundarySupplementaryItems = [banner]
        let size = NSCollectionLayoutSize(widthDimension: .absolute(140), heightDimension: .absolute(60))
        let group = NSCollectionLayoutGroup.vertical(layoutSize: size, subitems: [NSCollectionLayoutItem(layoutSize: size)])
        let section = NSCollectionLayoutSection(group: group)
        section.orthogonalScrollingBehavior = .continuous
        let layout = UICollectionViewCompositionalLayout(section: section, configuration: config)
        let model = ListGridModel([12, 12, 12])
        defer { withExtendedLifetime(model) {} }
        let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 240, height: 300), collectionViewLayout: layout)
        grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        grid.register(UICollectionReusableView.self, forSupplementaryViewOfKind: "header", withReuseIdentifier: "supp")
        grid.dataSource = model
        grid.layoutIfNeeded()
        let band = try #require(grid._orthogonalScrollers[0])
        #expect(band.showsVerticalScrollIndicator && !band.showsHorizontalScrollIndicator)
        #expect(band.contentSize.height == 720)
        grid.contentOffset.x = 70
        grid.layoutIfNeeded()
        let shown = layout.layoutAttributesForElements(in: grid.bounds) ?? []
        let header = try #require(shown.first { $0.representedElementKind == "header" })
        #expect(header.frame.minX == grid.bounds.minX + grid.adjustedContentInset.left)
        #expect(header.frame.width == 32)
    }
}
