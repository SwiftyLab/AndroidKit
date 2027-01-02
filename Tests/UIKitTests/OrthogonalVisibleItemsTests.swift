import Testing
@testable import UIKit

extension SharedStateTests {
    /// What an orthogonal section's `visibleItemsInvalidationHandler` sees, with the values iOS gives: frames in the
    /// section's own coordinates (its leading inset included), and the offset they show moved back by.
    @MainActor @Suite struct OrthogonalVisibleItemsTests {
        struct Report { var offset: CGPoint; var frames: [Int: CGFloat] }

        func grid(_ behavior: UICollectionLayoutSectionOrthogonalScrollingBehavior, leading: CGFloat, spacing: CGFloat,
                  report: @escaping (Report) -> Void) -> (UICollectionView, ListGridModel) {
            let layout = UICollectionViewCompositionalLayout { _, _ in
                let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .fractionalHeight(1)))
                let group = NSCollectionLayoutGroup.horizontal(layoutSize: .init(widthDimension: .absolute(300), heightDimension: .absolute(150)), subitems: [item])
                let section = NSCollectionLayoutSection(group: group)
                section.orthogonalScrollingBehavior = behavior
                section.interGroupSpacing = spacing
                section.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: leading, bottom: 14, trailing: leading)
                section.visibleItemsInvalidationHandler = { items, offset, _ in
                    var frames: [Int: CGFloat] = [:]
                    for cell in items where cell.representedElementCategory == .cell { frames[cell.indexPath.item] = cell.frame.minX }
                    report(Report(offset: offset, frames: frames))
                }
                return section
            }
            let view = UICollectionView(frame: CGRect(x: 0, y: 0, width: 360, height: 200), collectionViewLayout: layout)
            view.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            let model = ListGridModel([3])
            view.dataSource = model
            view.layoutIfNeeded()
            return (view, model)
        }

        func shownMinX(_ view: UICollectionView, item: Int) throws -> CGFloat {
            let all = try #require(view.collectionViewLayout.layoutAttributesForElements(in: CGRect(x: -1000, y: 0, width: 3000, height: 200)))
            return try #require(all.first { $0.representedElementCategory == .cell && $0.indexPath.item == item }).frame.minX
        }

        @Test func pagingSectionReportsFramesWithItsLeadingInset() throws {
            var last: Report?
            let (view, model) = grid(.groupPaging, leading: 20, spacing: 12) { last = $0 }
            _ = view.collectionViewLayout.layoutAttributesForElements(in: view.bounds)
            let rest = try #require(last)
            #expect(rest.offset == .zero)
            #expect(rest.frames[0] == 20 && rest.frames[1] == 332)
            #expect(try shownMinX(view, item: 0) == 20)

            // One page on: the second group's leading edge sits where the first one did.
            let scroller = try #require(view._orthogonalScrollers[0])
            scroller.contentOffset.x += 312
            view.layoutIfNeeded()
            _ = view.collectionViewLayout.layoutAttributesForElements(in: view.bounds)
            let paged = try #require(last)
            #expect(paged.offset == CGPoint(x: 312, y: 0))
            #expect(paged.frames[1] == 332)
            #expect(try shownMinX(view, item: 1) == 20)
            withExtendedLifetime(model) {}
        }

        @Test func continuousSectionReportsHowFarItScrolled() throws {
            var last: Report?
            let (view, model) = grid(.continuous, leading: 0, spacing: 0) { last = $0 }
            _ = view.collectionViewLayout.layoutAttributesForElements(in: view.bounds)
            #expect(last?.offset == .zero)
            #expect(last?.frames[0] == 0 && last?.frames[1] == 300)

            let scroller = try #require(view._orthogonalScrollers[0])
            scroller.contentOffset.x += 140
            view.layoutIfNeeded()
            _ = view.collectionViewLayout.layoutAttributesForElements(in: view.bounds)
            #expect(last?.offset == CGPoint(x: 140, y: 0))
            #expect(last?.frames[0] == 0 && last?.frames[1] == 300)
            #expect(try shownMinX(view, item: 0) == -140)
            withExtendedLifetime(model) {}
        }

        @Test func handlerChangesShowWhereTheItemIs() throws {
            let layout = UICollectionViewCompositionalLayout { _, _ in
                let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .fractionalHeight(1)))
                let group = NSCollectionLayoutGroup.horizontal(layoutSize: .init(widthDimension: .absolute(300), heightDimension: .absolute(150)), subitems: [item])
                let section = NSCollectionLayoutSection(group: group)
                section.orthogonalScrollingBehavior = .groupPaging
                section.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20)
                section.visibleItemsInvalidationHandler = { items, offset, environment in
                    // A carousel scaling each card by its distance from the middle, the way apps write it.
                    let middle = offset.x + environment.container.contentSize.width / 2
                    for cell in items {
                        let distance = abs(cell.frame.midX - middle)
                        let scale = max(0.8, 1 - distance / environment.container.contentSize.width)
                        cell.transform = CGAffineTransform(scaleX: scale, y: scale)
                    }
                }
                return section
            }
            let model = ListGridModel([3])
            let view = UICollectionView(frame: CGRect(x: 0, y: 0, width: 340, height: 200), collectionViewLayout: layout)
            view.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            view.dataSource = model
            view.layoutIfNeeded()
            let all = try #require(layout.layoutAttributesForElements(in: view.bounds))
            let first = try #require(all.first { $0.indexPath.item == 0 })
            // The card fills the middle of the 340-point section: full size, at its inset.
            #expect(first.transform.a == 1)
            #expect(first.center.x == 170)
        }
    }
}
