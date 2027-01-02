import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @Suite(.serialized) @MainActor struct GridContentRecoveryTests {
        private final class StackedCards: UICollectionViewLayout {
            var cards: [UICollectionViewLayoutAttributes]?
            override var collectionViewContentSize: CGSize { CGSize(width: 280, height: 240) }
            override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
                cards?.filter { $0.frame.intersects(rect) }
            }
            override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
                cards?.first { $0.indexPath == indexPath }
            }
        }

        @Test func dropAndTapHitTestingAgreeWhenAStackRevealsOrHidesCards() throws {
            let model = ListGridModel([2])
            defer { withExtendedLifetime(model) {} }
            let layout = StackedCards()
            let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 280, height: 240), collectionViewLayout: layout)
            grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            grid.dataSource = model
            grid.layoutIfNeeded()
            let rear = IndexPath(item: 0, section: 0)
            let front = IndexPath(item: 1, section: 0)
            let finger = CGPoint(x: 75, y: 72)
            #expect(grid.indexPathForItem(at: finger) == nil)
            #expect(grid._dropTarget(at: finger).insertion == IndexPath(item: 2, section: 0))
            #expect(layout.targetIndexPath(forInteractivelyMovingItem: rear, withPosition: finger) == rear)
            let lifted = layout.layoutAttributesForInteractivelyMovingItem(at: rear, withTargetPosition: finger)
            #expect(lifted.center == finger && lifted.indexPath == rear)
            let lower = UICollectionViewLayoutAttributes(forCellWith: rear)
            let upper = UICollectionViewLayoutAttributes(forCellWith: front)
            lower.frame = CGRect(x: 10, y: 10, width: 120, height: 110)
            upper.frame = lower.frame.offsetBy(dx: 15, dy: 10)
            upper.zIndex = 4
            layout.cards = [lower, upper]
            layout.invalidateLayout()
            grid.layoutIfNeeded()
            #expect(grid.indexPathForItem(at: finger) == front)
            let hit = grid._dropTarget(at: finger)
            #expect(hit.under == front && hit.inMiddle && hit.insertion == front)
            upper.isHidden = true
            #expect(grid._dropTarget(at: finger).under == rear)
            layout.cards = [upper]
            let wrapped = try #require(grid._itemSlotFrame(section: 0, item: 2))
            #expect(wrapped.minX == upper.frame.minX && wrapped.minY > upper.frame.maxY)
        }

        @Test func lonePinnedHeaderOrFooterStopsAtItsOwnSectionEdge() throws {
            useTestFonts()
            let model = ListGridModel([12])
            defer { withExtendedLifetime(model) {} }
            for vertical in [true, false] {
                for header in [true, false] {
                    let layout = UICollectionViewFlowLayout()
                    layout.scrollDirection = vertical ? .vertical : .horizontal
                    layout.itemSize = CGSize(width: 90, height: 70)
                    layout.sectionHeadersPinToVisibleBounds = header
                    layout.sectionFootersPinToVisibleBounds = !header
                    let kind = header ? UICollectionView.elementKindSectionHeader : UICollectionView.elementKindSectionFooter
                    let size = CGSize(width: 22, height: 22)
                    if header { layout.headerReferenceSize = size } else { layout.footerReferenceSize = size }
                    let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 160, height: 120), collectionViewLayout: layout)
                    grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
                    grid.register(UICollectionReusableView.self, forSupplementaryViewOfKind: kind, withReuseIdentifier: "supp")
                    grid.dataSource = model
                    grid.delegate = model
                    grid.layoutIfNeeded()
                    grid.contentOffset = vertical ? CGPoint(x: 0, y: 40) : CGPoint(x: 40, y: 0)
                    grid.layoutIfNeeded()
                    let path = IndexPath(item: 0, section: 0)
                    let pinned = try #require(layout.layoutAttributesForSupplementaryView(ofKind: kind, at: path))
                    #expect(pinned.zIndex > 0)
                    if vertical {
                        #expect(header ? pinned.frame.minY == grid.bounds.minY : pinned.frame.maxY == grid.bounds.maxY)
                    } else {
                        #expect(header ? pinned.frame.minX == grid.bounds.minX : pinned.frame.maxX == grid.bounds.maxX)
                    }
                }
            }
        }

        @Test func deletedSectionsAndExpandedLeafNodesLeaveNoStaleReferences() {
            let tree = NSDiffableDataSourceSectionSnapshotReference()
            tree.appendItems(["Hub"])
            tree.expandItems(["Hub"])
            #expect(tree.visibleItems as? [String] == ["Hub"])
            #expect(tree.ofParentItem("Hub", includingParentItem: false).rootItems.isEmpty)
            tree.appendItems(["Rail"], intoParentItem: "Hub")
            #expect(tree.visibleItems as? [String] == ["Hub", "Rail"])
            tree.deleteItems(["Rail"])
            #expect(tree.index(ofItem: "Rail") == NSNotFound)

            let snapshot = NSDiffableDataSourceSnapshotReference()
            snapshot.appendSections(withIdentifiers: ["Saved", "Archive"])
            snapshot.appendItems(withIdentifiers: ["Hub"], intoSectionWithIdentifier: "Archive")
            let table = UITableViewDiffableDataSourceReference()
            let grid = UICollectionViewDiffableDataSourceReference()
            for expected in [1, NSNotFound] {
                table.applySnapshot(snapshot, animatingDifferences: false)
                grid.applySnapshot(snapshot, animatingDifferences: false)
                #expect(table.index(forSectionIdentifier: "Archive") == expected)
                #expect(grid.index(forSectionIdentifier: "Archive") == expected)
                #expect(grid.index(forSectionIdentifier: "Saved") == 0)
                if expected == 1 { snapshot.deleteSections(withIdentifiers: ["Archive"]) }
            }
        }
    }
}

extension SharedStateTests.GridContentRecoveryTests {
    @Test func detachedDropCannotCommitAndItsPreviewKeepsTheSourceCorners() throws {
        let item = UIDragItem(itemProvider: NSItemProvider(object: "Harbor" as NSString))
        let index = IndexPath(item: 1, section: 0)
        let context = _ListPlaceholderContext(dragItem: item, insertionIndexPath: index, height: 48)
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.frame = CGRect(x: 0, y: 0, width: 220, height: context.height)
        cell.layer.cornerRadius = 8
        context.cell = cell
        let preview = _defaultParameters(for: cell)
        let path = try #require(preview.visiblePath)
        #expect(abs(path.bounds.minX - cell.bounds.minX) < 0.001)
        #expect(abs(path.bounds.minY - cell.bounds.minY) < 0.001)
        #expect(path.bounds.size == cell.bounds.size)
        #expect(path.contains(CGPoint(x: 8, y: 8)) && !path.contains(CGPoint(x: 1, y: 1)))
        context.setNeedsCellUpdate()
        var updates: [IndexPath] = []
        let committed = context.commitInsertion { updates.append($0) }
        #expect(!committed && updates.isEmpty)
        #expect(!context.deletePlaceholder())
        #expect(context.dragItem === item && context.insertionIndexPath == index)
    }
}
