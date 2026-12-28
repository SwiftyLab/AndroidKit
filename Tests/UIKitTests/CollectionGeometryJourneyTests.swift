import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct CollectionGeometryJourneyTests {
        @Test func repeatedAndNestedGroupsKeepAnchorsAndSpacing() {
            let height = NSCollectionLayoutDimension.uniformAcrossSiblings(estimate: 45)
            let size = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: height)
            #expect(height.isUniformAcrossSiblings && height.isEstimated && size.heightDimension === height)
            let item = NSCollectionLayoutItem(layoutSize: size)
            let spacing = NSCollectionLayoutEdgeSpacing(leading: .fixed(10), top: .flexible(4),
                                                        trailing: .fixed(8), bottom: .flexible(3))
            item.edgeSpacing = spacing
            #expect(spacing.leading?.spacing == 10 && spacing.trailing?.spacing == 8)
            #expect(spacing.top?.isFlexible == true && spacing.bottom?.spacing == 3)
            let edge = NSCollectionLayoutAnchor(edges: [.top, .trailing], absoluteOffset: CGPoint(x: -3, y: 1))
            let center = NSCollectionLayoutAnchor(edges: [.bottom], fractionalOffset: CGPoint(x: 0, y: 0.5))
            let badge = NSCollectionLayoutSupplementaryItem(layoutSize: size, elementKind: "badge",
                                                             containerAnchor: edge, itemAnchor: center)
            #expect(badge.containerAnchor.isAbsoluteOffset && edge.edges.contains(.trailing))
            #expect(badge.itemAnchor?.isFractionalOffset == true && badge.itemAnchor?.offset.y == 0.5)
            let rows: [NSCollectionLayoutGroup] = [
                .horizontal(layoutSize: size, subitem: item, count: 2),
                .horizontal(layoutSize: size, repeatingSubitem: item, count: 2),
                .horizontalGroup(with: size, repeatingSubitem: item, count: 2)
            ]
            let columns: [NSCollectionLayoutGroup] = [
                .vertical(layoutSize: size, subitem: item, count: 2),
                .vertical(layoutSize: size, repeatingSubitem: item, count: 2),
                .verticalGroup(with: size, repeatingSubitem: item, count: 2)
            ]
            for group in rows + columns {
                group.supplementaryItems = [badge]
                #expect(group.subitems.first === item && group.supplementaryItems.first === badge)
            }
            let nested = NSCollectionLayoutGroup.vertical(layoutSize: size, subitems: rows)
            #expect(nested.subitems.count == 3)
        }

        @Test func customSectionLaysOutOverlappingItemsThenTracksReorderedSections() throws {
            useTestFonts()
            let size = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(100))
            let group = NSCollectionLayoutGroup.custom(layoutSize: size) { _ in
                [NSCollectionLayoutGroupCustomItem(frame: CGRect(x: 0, y: 0, width: 120, height: 80)),
                 NSCollectionLayoutGroupCustomItem(frame: CGRect(x: 90, y: 20, width: 100, height: 80), zIndex: 5)]
            }
            let section = NSCollectionLayoutSection(group: group)
            let headerSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(24))
            section.boundarySupplementaryItems = [
                NSCollectionLayoutBoundarySupplementaryItem(layoutSize: headerSize, elementKind: "header",
                                                           alignment: .top, absoluteOffset: CGPoint(x: 0, y: 1))
            ]
            let restored = try #require(UICollectionViewCompositionalLayout(coder: NSCoder()))
            let layout = UICollectionViewCompositionalLayout(sectionProvider: { _, _ in section },
                                                            configuration: restored.configuration)
            let options = UICollectionViewCompositionalLayoutConfiguration()
            options.interSectionSpacing = 8
            layout.configuration = options
            let bounds = CGRect(x: 0, y: 0, width: 320, height: 480)
            let window = UIWindow(frame: bounds)
            window.isHidden = false
            defer { window.isHidden = true }
            let grid = UICollectionView(frame: bounds, collectionViewLayout: layout)
            let model = ListGridModel([2, 2])
            grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            grid.register(UICollectionReusableView.self, forSupplementaryViewOfKind: "header", withReuseIdentifier: "supp")
            grid.dataSource = model
            window.addSubview(grid)
            window.layoutIfNeeded()
            let first = IndexPath(item: 0, section: 0)
            let second = IndexPath(item: 1, section: 0)
            let back = try #require(layout.layoutAttributesForItem(at: first))
            let front = try #require(layout.layoutAttributesForItem(at: second))
            #expect(front.zIndex == 5 && front.frame.intersects(back.frame))
            let header = try #require(grid.supplementaryView(forElementKind: "header", at: first))
            #expect(grid.indexPath(forSupplementaryView: header) == first)
            #expect(grid.indexPathsForVisibleSupplementaryElements(ofKind: "header").contains(first))
            grid.performUsingPresentationValues {
                let presented = grid.presentationIndexPath(forDataSourceIndexPath: second)
                let presentedSection = grid.presentationSectionIndex(forDataSourceSectionIndex: 1)
                #expect(grid.dataSourceIndexPath(forPresentationIndexPath: presented) == second)
                #expect(grid.dataSourceSectionIndex(forPresentationSectionIndex: presentedSection) == 1)
            }
            UIView.performWithoutAnimation {
                grid.reloadItems(at: [first])
                grid.moveItem(at: first, to: second)
                grid.reloadSections(IndexSet(integer: 1))
                grid.moveSection(0, toSection: 1)
                model.counts.removeLast()
                grid.deleteSections(IndexSet(integer: 1))
                grid.layoutIfNeeded()
            }
            #expect(grid.numberOfSections == 1 && grid.numberOfItems(inSection: 0) == 2)
            #expect(!grid.hasActiveDrag && !grid.hasActiveDrop && !grid.hasUncommittedUpdates)
        }

        @Test func invalidationSeparatesCellsHeadersAndDecorationsDuringMovement() throws {
            let layout = try #require(UICollectionViewLayout(coder: NSCoder()))
            let path = IndexPath(item: 0, section: 0)
            let newPath = IndexPath(item: 2, section: 0)
            let location = CGPoint(x: 42, y: 70)
            let movement = layout.invalidationContext(forInteractivelyMovingItems: [newPath], withTargetPosition: location,
                                                       previousIndexPaths: [path], previousPosition: .zero)
            #expect(movement.interactiveMovementTarget == location)
            let original = UICollectionViewLayoutAttributes(forDecorationViewOfKind: "stripe", with: path)
            original.bounds = CGRect(x: 0, y: 0, width: 70, height: 20)
            original.transform3D = CATransform3DMakeTranslation(2, 4, 0)
            let preferred = try #require(original.copy() as? UICollectionViewLayoutAttributes)
            preferred.size.height = 30
            #expect(original.bounds.height == 20 && preferred.transform3D.m42 == 4)
            #expect(!layout.shouldInvalidateLayout(forPreferredLayoutAttributes: preferred, withOriginalAttributes: original))
            let changes = layout.invalidationContext(forPreferredLayoutAttributes: preferred, withOriginalAttributes: original)
            changes.invalidateItems(at: [newPath])
            changes.invalidateSupplementaryElements(ofKind: "header", at: [path])
            changes.invalidateDecorationElements(ofKind: "stripe", at: [path, newPath])
            #expect(changes.invalidatedItemIndexPaths == [newPath])
            #expect(changes.invalidatedSupplementaryIndexPaths?["header"] == [path])
            #expect(changes.invalidatedDecorationIndexPaths?["stripe"] == [path, newPath])
            layout.invalidateLayout(with: changes)
            #expect(layout.targetContentOffset(forProposedContentOffset: location) == location)
            #expect(layout.targetContentOffset(forProposedContentOffset: location, withScrollingVelocity: .zero) == location)
        }

        @Test func transitioningAnEmptyLayoutDoesNotInventSupplementaryElements() throws {
            let layout = UICollectionViewLayout()
            let path = IndexPath(item: 0, section: 0)
            let update = UICollectionViewUpdateItem()
            #expect(update.indexPathBeforeUpdate == nil && update.indexPathAfterUpdate == nil)
            let nib = UINib(nibName: "Ribbon", bundle: nil)
            layout.register(nib, forDecorationViewOfKind: "stripe")
            layout.prepare(forAnimatedBoundsChange: .zero)
            #expect(layout.collectionViewContentSize == .zero && layout.layoutAttributesForElements(in: .zero) == nil)
            #expect(layout.layoutAttributesForItem(at: path) == nil)
            #expect(layout.developmentLayoutDirection == .leftToRight && !layout.flipsHorizontallyInOppositeLayoutDirection)
            #expect(layout.indexPathsToInsertForSupplementaryView(ofKind: "header").isEmpty)
            #expect(layout.indexPathsToInsertForDecorationView(ofKind: "stripe").isEmpty)
            #expect(layout.indexPathsToDeleteForDecorationView(ofKind: "stripe").isEmpty)
            #expect(layout.initialLayoutAttributesForAppearingSupplementaryElement(ofKind: "header", at: path) == nil)
            #expect(layout.finalLayoutAttributesForDisappearingSupplementaryElement(ofKind: "header", at: path) == nil)
            #expect(layout.initialLayoutAttributesForAppearingDecorationElement(ofKind: "stripe", at: path) == nil)
            #expect(layout.finalLayoutAttributesForDisappearingDecorationElement(ofKind: "stripe", at: path) == nil)
            layout.finalizeAnimatedBoundsChange()
            let restored = try #require(UICollectionViewTransitionLayout(coder: NSCoder()))
            for transition in [restored, UICollectionViewTransitionLayout()] {
                transition.transitionProgress = 0.5
                #expect(transition.layoutAttributesForSupplementaryView(ofKind: "header", at: path) == nil)
                #expect(transition.layoutAttributesForDecorationView(ofKind: "stripe", at: path) == nil)
            }
        }
    }
}
