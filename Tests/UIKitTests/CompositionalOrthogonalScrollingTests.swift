import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct CompositionalOrthogonalScrollingTests {
        private func collection(_ layout: UICollectionViewLayout, _ model: ListGridModel, in window: UIWindow) -> UICollectionView {
            let view = UICollectionView(frame: window.bounds, collectionViewLayout: layout)
            view.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            for kind in ["header", "footer"] {
                view.register(UICollectionReusableView.self, forSupplementaryViewOfKind: kind, withReuseIdentifier: "supp")
            }
            view.dataSource = model
            view.delegate = model
            window.addSubview(view)
            view.reloadData()
            window.layoutIfNeeded()
            return view
        }

        @Test func orthogonalBandsSnapToTheirOwnGroupsAndIgnoreVerticalGaps() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 360))
            window.isHidden = false
            defer { window.isHidden = true }
            let model = ListGridModel([10, 10, 10])
            let modes: [UICollectionLayoutSectionOrthogonalScrollingBehavior] = [
                .continuousGroupLeadingBoundary, .groupPaging, .groupPagingCentered
            ]
            let layout = UICollectionViewCompositionalLayout { index, _ in
                let size = NSCollectionLayoutSize(widthDimension: .absolute(120), heightDimension: .absolute(80))
                let item = NSCollectionLayoutItem(layoutSize: size)
                let section = NSCollectionLayoutSection(group: .horizontal(layoutSize: size, subitems: [item]))
                section.orthogonalScrollingBehavior = modes[index]
                return section
            }
            let view = collection(layout, model, in: window)
            for index in modes.indices {
                let center = CGPoint(x: 20, y: index * 80 + 40)
                let band = try #require(layout._orthogonalSection(at: center))
                #expect(band.index == index)
                #expect(view._orthogonalScrollers[index]?.contentSize.width == 1200)
            }
            #expect(layout._orthogonalSection(at: CGPoint(x: 60, y: 300)) == nil)
            @MainActor func snap(_ index: Int, _ proposal: CGFloat, _ current: CGFloat, _ start: CGFloat, _ velocity: CGFloat) -> CGFloat {
                layout._orthogonalTarget(section: index, proposed: proposal, current: current, start: start,
                                         velocity: velocity, visibleLength: view.bounds.width)
            }
            #expect(snap(0, 214, 50, 0, 50) == 240)
            #expect(snap(0, 1200, 850, 720, 500) == 880)
            #expect(snap(1, 810, 450, 240, 680) == 360)
            #expect(snap(1, 0, 180, 240, -450) == 120)
            #expect(snap(1, 365, 310, 240, 60) == 360)
            #expect(snap(2, 118, 110, 20, 50) == 140)
            #expect(snap(2, 80, 30, 20, -450) == -100)
            let driver = ScrollTouchDriver(window: window)
            let strip = try #require(view._orthogonalScrollers[1])
            _ = driver.drag(from: CGPoint(x: 290, y: 120), to: CGPoint(x: 145, y: 120))
            driver.run(strip, for: 1)
            window.layoutIfNeeded()
            #expect(strip.contentOffset.x > 0)
            #expect(view.contentOffset.y == 0)
            #expect(view._orthogonalScrollers[0]?.contentOffset.x == 0)
        }

        @Test func globalHeadersStayPinnedAboveNestedGroupsWithFlexibleEdges() throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 260))
            window.isHidden = false
            defer { window.isHidden = true }
            let model = ListGridModel([42])
            let badge = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
                widthDimension: .absolute(60), heightDimension: .absolute(28)))
            badge.edgeSpacing = NSCollectionLayoutEdgeSpacing(leading: .fixed(6), top: .flexible(2),
                                                              trailing: nil, bottom: .flexible(2))
            let half = NSCollectionLayoutSize(widthDimension: .fractionalWidth(0.5), heightDimension: .absolute(52))
            let inner = NSCollectionLayoutGroup.horizontal(layoutSize: half, subitems: [badge])
            inner.interItemSpacing = .flexible(4)
            let full = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(52))
            let outer = NSCollectionLayoutGroup.horizontal(layoutSize: full, repeatingSubitem: inner, count: 2)
            let config = UICollectionViewCompositionalLayoutConfiguration()
            let banner = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(24))
            let header = NSCollectionLayoutBoundarySupplementaryItem(layoutSize: banner, elementKind: "header", alignment: .top)
            let footer = NSCollectionLayoutBoundarySupplementaryItem(layoutSize: banner, elementKind: "footer", alignment: .bottom)
            header.pinToVisibleBounds = true
            footer.pinToVisibleBounds = true
            footer.extendsBoundary = false
            config.boundarySupplementaryItems = [header, footer]
            let layout = UICollectionViewCompositionalLayout(section: NSCollectionLayoutSection(group: outer), configuration: config)
            let grid = collection(layout, model, in: window)
            let first = try #require(layout.layoutAttributesForItem(at: IndexPath(item: 0, section: 0)))
            let second = try #require(layout.layoutAttributesForItem(at: IndexPath(item: 1, section: 0)))
            #expect(first.frame.minX == 6 && first.frame.midY == 50)
            #expect(second.frame.minX > first.frame.maxX)
            grid.contentOffset = CGPoint(x: 0, y: 80)
            window.layoutIfNeeded()
            let top = try #require(layout.layoutAttributesForSupplementaryView(ofKind: "header", at: IndexPath(index: 0)))
            let bottom = try #require(layout.layoutAttributesForSupplementaryView(ofKind: "footer", at: IndexPath(index: 1)))
            #expect(top.frame.minY == grid.bounds.minY)
            #expect(bottom.frame.maxY == grid.bounds.maxY)
        }
    }
}
