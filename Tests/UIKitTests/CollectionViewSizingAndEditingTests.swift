import Foundation
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct CollectionViewSizingAndEditingTests {
        init() { useTestFonts() }

        private final class CardsDelegate: NSObject, UICollectionViewDelegateFlowLayout {
            var transition: UICollectionViewTransitionLayout?
            func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                                sizeForItemAt indexPath: IndexPath) -> CGSize {
                CGSize(width: 120, height: indexPath.item == 0 ? 46 : 74)
            }
            func collectionView(_ collectionView: UICollectionView, transitionLayoutForOldLayout fromLayout: UICollectionViewLayout,
                                newLayout toLayout: UICollectionViewLayout) -> UICollectionViewTransitionLayout {
                let result = UICollectionViewTransitionLayout(currentLayout: fromLayout, nextLayout: toLayout)
                result.updateValue(12, forAnimatedKey: "gutter")
                transition = result
                return result
            }
        }

        @Test func delegateSizingOverridesEstimatesAndTransitionUsesTheDelegatesLayout() throws {
            let source = ListGridModel([2])
            let delegate = CardsDelegate()
            defer { withExtendedLifetime(source) {} }
            let original = UICollectionViewFlowLayout()
            original.estimatedItemSize = CGSize(width: 50, height: 20)
            let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 320, height: 250), collectionViewLayout: original)
            grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            grid.dataSource = source
            grid.delegate = delegate
            grid.layoutIfNeeded()
            let path = IndexPath(item: 1, section: 0)
            let before = try #require(grid.layoutAttributesForItem(at: path))
            #expect(before.frame.size == CGSize(width: 120, height: 74))
            let next = UICollectionViewFlowLayout()
            next.scrollDirection = .horizontal
            let active = grid.startInteractiveTransition(to: next, completion: nil)
            #expect(active === delegate.transition)
            #expect(active.value(forAnimatedKey: "gutter") == 12)
            active.transitionProgress = 0.5
            grid.layoutIfNeeded()
            #expect(grid.collectionViewLayout === active)
            grid._endInteractiveTransition(finish: false, animated: false)
            #expect(grid.collectionViewLayout === original)
            #expect(grid.layoutAttributesForItem(at: path)?.frame == before.frame)
        }

        @Test func siblingEstimatesShareTheTallestCardBeforeDisplay() throws {
            let small = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
                widthDimension: .absolute(90), heightDimension: .uniformAcrossSiblings(estimate: 40)))
            let large = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
                widthDimension: .absolute(90), heightDimension: .uniformAcrossSiblings(estimate: 72)))
            small.edgeSpacing = NSCollectionLayoutEdgeSpacing(leading: nil, top: nil, trailing: .fixed(8), bottom: .fixed(2))
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: NSCollectionLayoutSize(
                widthDimension: .absolute(200), heightDimension: .estimated(60)), subitems: [small, large])
            let section = NSCollectionLayoutSection(group: group)
            let layout = UICollectionViewCompositionalLayout(section: section)
            let model = ListGridModel([2])
            defer { withExtendedLifetime(model) {} }
            let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 250, height: 200), collectionViewLayout: layout)
            grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            grid.dataSource = model
            let first = try #require(grid.layoutAttributesForItem(at: IndexPath(item: 0, section: 0)))
            let second = try #require(grid.layoutAttributesForItem(at: IndexPath(item: 1, section: 0)))
            #expect(first.frame.height == 72 && second.frame.height == first.frame.height)
            #expect(second.frame.minX - first.frame.maxX == 8)
        }

        @Test func batchUpdateItemsPreserveTheOriginalAndDestinationPositions() throws {
            let first = IndexPath(item: 0, section: 0)
            let last = IndexPath(item: 2, section: 1)
            let replaced = IndexPath(item: 3, section: 2)
            var changes = _ListUpdates()
            changes.insertItems([last, first])
            changes.deleteItems([replaced])
            let items = UICollectionViewUpdateItem._items(for: changes)
            #expect(items.map(\.updateAction) == [.delete, .insert, .insert])
            #expect(items.compactMap(\.indexPathAfterUpdate) == [first, last])
            #expect(items.compactMap(\.indexPathBeforeUpdate) == [replaced])
            let deletion = try #require(items.first)
            let insertion = try #require(items.last)
            #expect(deletion.indexPathBeforeUpdate == replaced && deletion.indexPathAfterUpdate == nil)
            #expect(insertion.indexPathBeforeUpdate == nil && insertion.indexPathAfterUpdate == last)
            #expect(changes.newIndexPath(for: replaced) == nil)
            #expect(changes.newIndexPath(for: first) == IndexPath(item: 1, section: 0))
        }

        @Test func editingChangesBothPlainAndListCellsAndHidesTheGripWhenFinished() throws {
            let plain = UICollectionViewCell(frame: CGRect(x: 0, y: 0, width: 280, height: 60))
            let row = UICollectionViewListCell(frame: plain.frame)
            row.accessories = [.reorder()]
            let grip = try #require(row.subviews.compactMap { $0 as? _UICellAccessoryView }.first)
            #expect(grip.isHidden)
            for editing in [true, false] {
                plain._setEditing(editing, animated: false)
                row._setEditing(editing, animated: true)
                CALayer._advanceAnimations(to: CACurrentMediaTime() + 1)
                CATransaction._runCompletions()
                #expect(plain.configurationState.isEditing == editing && row.configurationState.isEditing == editing)
                #expect(grip.isHidden != editing)
            }
        }

        @Test func materialSidebarTypographyRespectsExplicitFontsAndListAppearance() throws {
            let config = UICollectionLayoutListConfiguration(appearance: .sidebar)
            let section = _ListSectionStyle(configuration: config, style: UITheme.material.controls.list)
            #expect(section.appearance == .sidebar)
            let look = _ListLook.of(.material)
            let preset = try #require(look.style.sidebar)
            var content = UIListContentConfiguration.sidebarCell()
            content.text = "Day trips"
            let themed = content._themed(look)
            #expect(themed.textProperties.font.pointSize == _ListLook.font(preset.title).pointSize)
            content.textProperties.font = .boldSystemFont(ofSize: 28)
            let explicit = content._themed(look)
            #expect(explicit.textProperties.font.pointSize == 28)
            #expect(themed.text == explicit.text)
        }
    }
}
