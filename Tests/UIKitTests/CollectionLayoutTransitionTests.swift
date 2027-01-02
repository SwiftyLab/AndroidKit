import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct CollectionLayoutTransitionTests {
        private final class CardLayout: UICollectionViewLayout {
            var preparations = 0
            let card = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: 0, section: 0))
            override func prepare() { preparations += 1 }
            override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
                card.frame.intersects(rect) ? [card] : []
            }
            override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
                indexPath == card.indexPath ? card : nil
            }
        }

        @Test func newlyAppearingCardFadesInAndResizesWithoutRepeatingPreparation() throws {
            let old = UICollectionViewLayout()
            let layout = CardLayout()
            layout.card.frame = CGRect(x: 20, y: 40, width: 64, height: 40)
            let transition = UICollectionViewTransitionLayout(currentLayout: old, nextLayout: layout)
            let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 260, height: 250), collectionViewLayout: transition)
            transition.prepare()
            let count = layout.preparations
            #expect(count > 0)
            #expect(transition.value(forAnimatedKey: "corner") == 0)
            transition.transitionProgress = 0.25
            transition.prepare()
            let appearing = try #require(transition.layoutAttributesForElements(in: grid.bounds)?.first)
            #expect(appearing.alpha == 0.25 && appearing.frame == layout.card.frame)
            #expect(layout.preparations == count)
            let progress = CGFloat(0.75)
            transition.transitionProgress = progress
            let later = try #require(transition.layoutAttributesForItem(at: layout.card.indexPath))
            #expect(later.alpha == progress && appearing.alpha == 0.25)
            #expect(layout.card.alpha == 1)
            grid.bounds.size.width += 30
            transition.prepare()
            #expect(layout.preparations > count)
        }

        @Test func hiddenCardsOnlyStayHiddenIfBothEndpointsAreHidden() throws {
            let first = CardLayout()
            let next = CardLayout()
            first.card.frame = CGRect(x: 0, y: 8, width: 80, height: 40)
            next.card.frame = CGRect(x: 20, y: 8, width: 120, height: 60)
            first.card.isHidden = true
            next.card.isHidden = true
            let transition = UICollectionViewTransitionLayout(currentLayout: first, nextLayout: next)
            transition.transitionProgress = 0.5
            let midpoint = try #require(transition.layoutAttributesForItem(at: first.card.indexPath))
            #expect(midpoint.isHidden && midpoint.size == CGSize(width: 100, height: 50))
            next.card.isHidden = false
            let visible = try #require(transition.layoutAttributesForItem(at: first.card.indexPath))
            #expect(!visible.isHidden && midpoint.isHidden)
        }

        @Test func emptyCustomGroupDefersItsCellsUntilTheProviderIsInstalled() {
            let size = NSCollectionLayoutSize(widthDimension: .absolute(200), heightDimension: .absolute(44))
            let group = NSCollectionLayoutGroup(_layoutSize: size, axis: 2, subitems: [], count: nil, itemProvider: nil)
            let layout = UICollectionViewCompositionalLayout(section: NSCollectionLayoutSection(group: group))
            let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 240, height: 140), collectionViewLayout: layout)
            let source = ListGridModel([2])
            defer { withExtendedLifetime(source) {} }
            grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            grid.dataSource = source
            grid.layoutIfNeeded()
            #expect(grid.numberOfItems(inSection: 0) == 2 && grid.visibleCells.isEmpty)
            let replacement = NSCollectionLayoutGroup.custom(layoutSize: size) { _ in
                [NSCollectionLayoutGroupCustomItem(frame: CGRect(x: 0, y: 0, width: 200, height: 44))]
            }
            let active = UICollectionViewCompositionalLayout(section: NSCollectionLayoutSection(group: replacement))
            grid.setCollectionViewLayout(active, animated: false)
            grid.layoutIfNeeded()
            #expect(grid.visibleCells.count == 2)
            #expect(grid.layoutAttributesForItem(at: IndexPath(item: 1, section: 0))?.frame.minY == 44)
        }
    }
}

extension SharedStateTests.CollectionLayoutTransitionTests {
    private final class DeferredFlow: UICollectionViewFlowLayout {
        var loaded = false
        override class var invalidationContextClass: AnyClass { NSObject.self }
        override class var layoutAttributesClass: AnyClass { NSObject.self }
        override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
            loaded ? super.layoutAttributesForElements(in: rect) : nil
        }
        override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
            loaded ? super.layoutAttributesForItem(at: indexPath) : nil
        }
    }

    private final class PlainLayout: UICollectionViewCompositionalLayout {
        override class var layoutAttributesClass: AnyClass { NSObject.self }
    }

    @Test func measurementWithoutAttributesDoesNotInstallAVisibleCellUntilLayoutIsReady() throws {
        let layout = DeferredFlow()
        layout.estimatedItemSize = CGSize(width: 80, height: 44)
        let model = ListGridModel([2])
        defer { withExtendedLifetime(model) {} }
        let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 270, height: 180), collectionViewLayout: layout)
        grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        grid.dataSource = model
        grid.layoutIfNeeded()
        let path = IndexPath(item: 0, section: 0)
        #expect(grid.visibleCells.isEmpty)
        let estimated = try #require(grid._preferredItemSize(at: path, estimated: layout.estimatedItemSize,
                                                            fittingLength: 270, vertical: true))
        #expect(estimated.width > 0 && estimated.height > 0)
        #expect(grid.cellForItem(at: path) == nil)
        layout.loaded = true
        let context = layout._makeInvalidationContext()
        #expect(type(of: context) == UICollectionViewLayoutInvalidationContext.self)
        layout.invalidateLayout(with: context)
        grid.layoutIfNeeded()
        let first = try #require(grid.layoutAttributesForItem(at: path))
        #expect(type(of: first) == UICollectionViewLayoutAttributes.self)
        #expect(grid.visibleCells.count == 2)
    }

    @Test func decodingWithoutDocumentKeysUsesThePlainTableAndFlowLayout() throws {
        let table = try #require(UITableView(coder: NSCoder()))
        let grid = try #require(UICollectionView(coder: NSCoder()))
        #expect(table.style == .plain && table.alwaysBounceVertical)
        #expect(grid.collectionViewLayout is UICollectionViewFlowLayout)
        grid.frame = CGRect(x: 0, y: 0, width: 250, height: 180)
        let size = NSCollectionLayoutSize(widthDimension: .absolute(200), heightDimension: .absolute(52))
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: size, subitems: [NSCollectionLayoutItem(layoutSize: size)])
        let layout = PlainLayout(section: NSCollectionLayoutSection(group: group))
        let model = ListGridModel([1])
        defer { withExtendedLifetime(model) {} }
        grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        grid.dataSource = model
        grid.setCollectionViewLayout(layout, animated: false)
        grid.layoutIfNeeded()
        let attrs = try #require(grid.layoutAttributesForItem(at: IndexPath(item: 0, section: 0)))
        #expect(type(of: attrs) == UICollectionViewLayoutAttributes.self)
        #expect(attrs.frame.size == CGSize(width: 200, height: 52))
    }

    @Test func aStaleOutlineTapDoesNotExpandTheReplacementDataSource() throws {
        let grid = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout())
        func install() -> UICollectionViewDiffableDataSource<Int, String> {
            UICollectionViewDiffableDataSource<Int, String>(collectionView: grid) { _, _, _ in
                UICollectionViewCell(frame: .zero)
            }
        }
        var original: UICollectionViewDiffableDataSource<Int, String>? = install()
        let released = { [weak original] in original == nil }
        let tap = try #require(grid._outlineToggle)
        let replacement = install()
        original = nil
        #expect(released())
        let path = IndexPath(item: 0, section: 0)
        var outline = NSDiffableDataSourceSectionSnapshot<String>()
        outline.append(["Travel"])
        outline.append(["Route"], to: "Travel")
        replacement.apply(outline, to: 0, animatingDifferences: false)
        #expect(!tap(path))
        #expect(replacement.snapshot().itemIdentifiers == ["Travel"])
        #expect(grid._outlineToggle?(path) == true)
        #expect(replacement.snapshot().itemIdentifiers == ["Travel", "Route"])
    }
}
