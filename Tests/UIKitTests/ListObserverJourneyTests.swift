import Foundation
import Testing
@testable import UIKit
import UIKitThemes

extension SharedStateTests {
    @MainActor @Suite struct ListObserverJourneyTests {
        @Test func perRowSeparatorsOverridePresetWithoutAffectingOtherRows() {
            var list = UICollectionLayoutListConfiguration(appearance: .plain)
            var separator = list.separatorConfiguration
            separator.color = .red
            separator.bottomSeparatorVisibility = .visible
            list.separatorConfiguration = separator
            list.itemSeparatorHandler = { index, defaultValue in
                var row = defaultValue
                if index.item == 1 { row.bottomSeparatorVisibility = .hidden }
                return row
            }
            for theme in [UITheme.oneUI, .hyperOS, .colorOS, .oxygenOS, .originOS, .nothingOS] {
                let style = _ListSectionStyle(configuration: list, style: theme.controls.list)
                for item in [1, 0] {
                    let info = style.info(role: .cell, first: item == 0, last: item == 1, indexPath: IndexPath(item: item, section: 0))
                    #expect(info.separator?.color == .red)
                    #expect(info.separator?.bottomSeparatorVisibility == (item == 1 ? .hidden : .visible))
                }
            }
        }

        @Test func disablingSelectionRemovesTheVisibleSelectionAndKeepsRows() throws {
            let flow = UICollectionViewFlowLayout()
            let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 300, height: 400), collectionViewLayout: flow)
            let empty = UIContentUnavailableView(configuration: .empty())
            empty.isScrollEnabled = false
            grid.backgroundView = empty
            let scroll = try #require(empty.subviews.compactMap { $0 as? UIScrollView }.first)
            #expect(!scroll.isScrollEnabled)
            grid.register(UICollectionViewListCell.self, forCellWithReuseIdentifier: "stop")
            let items = UICollectionViewDiffableDataSource<String, Int>(collectionView: grid) { view, index, _ in
                view.dequeueReusableCell(withReuseIdentifier: "stop", for: index)
            }
            var snapshot = NSDiffableDataSourceSnapshot<String, Int>()
            snapshot.appendSections(["Stations"])
            snapshot.appendItems([1, 2])
            items.apply(snapshot, animatingDifferences: false)
            grid.backgroundView = nil
            grid.layoutIfNeeded()
            #expect(empty.superview == nil)
            let path = IndexPath(item: 0, section: 0)
            let cell = try #require(grid.cellForItem(at: path) as? UICollectionViewListCell)
            cell.indentationWidth = 16
            cell.indentsAccessories = false
            cell.automaticallyUpdatesBackgroundConfiguration = false
            let highlight = UIView()
            cell.selectedBackgroundView = highlight
            grid.selectItem(at: path, animated: false, scrollPosition: [])
            #expect(highlight.superview === cell)
            grid.allowsSelection = false
            #expect(grid.indexPathsForSelectedItems == [])
            #expect(highlight.superview == nil && !cell.isSelected)
            flow.sectionInsetReference = .fromSafeArea
            flow.sectionFootersPinToVisibleBounds = true
            flow.footerReferenceSize = CGSize(width: 300, height: 40)
            #expect(flow.footerReferenceSize.height == 40 && flow.sectionFootersPinToVisibleBounds)
            #expect(items.snapshot().itemIdentifiers == [1, 2])
        }

        @Test func tableReplacesAccessoryAndRefreshesHeader() {
            let table = UITableView(frame: CGRect(x: 0, y: 0, width: 300, height: 400), style: .plain)
            let empty = UIView()
            table.backgroundView = empty
            #expect(empty.superview === table)
            let header = UITableViewHeaderFooterView(reuseIdentifier: "stations")
            header.configurationUpdateHandler = { header, _ in header.accessibilityLabel = "Stations" }
            header.layoutIfNeeded()
            #expect(header.accessibilityLabel == "Stations")
            let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
            cell.frame = CGRect(x: 0, y: 0, width: 300, height: 44)
            let icon = UIView(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
            cell.accessoryView = icon
            cell.indentationLevel = 2
            cell.layoutIfNeeded()
            #expect(icon.superview != nil)
            cell.accessoryView = nil
            table.backgroundView = nil
            #expect(icon.superview == nil && empty.superview == nil)
        }
    }
}
