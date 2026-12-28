import Dispatch
import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct SectionDecorationAndMenuTests {
        init() { useTestFonts() }

        @Test func registeredDecorationNibInstantiatesOneBackgroundPerSection() throws {
            let name = "ShadedSection"
            UINib.register(name: name) { _ in
                let background = UICollectionReusableView(frame: .zero)
                background.tag = 247
                background.accessibilityLabel = "Section background"
                return [background]
            }
            defer { UINib.unregister(name: name) }
            let size = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(48))
            let item = NSCollectionLayoutItem(layoutSize: size)
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: size, subitems: [item])
            let section = NSCollectionLayoutSection(group: group)
            section.decorationItems = [.background(elementKind: "shade")]
            let layout = UICollectionViewCompositionalLayout(section: section)
            layout.register(UINib(nibName: name, bundle: nil), forDecorationViewOfKind: "shade")
            let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 280, height: 340), collectionViewLayout: layout)
            let source = ListGridModel([2, 1])
            defer { withExtendedLifetime(source) {} }
            grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            grid.dataSource = source
            grid.layoutIfNeeded()
            func shades() -> [UIView] {
                grid.subviews.filter { $0.tag == 247 }.sorted { $0.frame.minY < $1.frame.minY }
            }
            #expect(shades().map { $0.frame.height } == [96, 48])
            #expect(shades().allSatisfy { $0.accessibilityLabel == "Section background" })
            source.counts = [1]
            grid.reloadData()
            grid.layoutIfNeeded()
            #expect(shades().map { $0.frame.height } == [48])
            layout.register(nil as UINib?, forDecorationViewOfKind: "shade")
            #expect(layout._decorationMakers["shade"] == nil)
        }

        @Test func emptyInlineHeadingsRemainButEmptyTilesAndPalettesDisappear() throws {
            let unavailable = UIAction(title: "Archived", attributes: .hidden) { _ in }
            let heading = UIMenu(title: "Seasonal", options: .displayInline, children: [unavailable])
            let tiles = UIMenu(title: "More", options: .displayInline, children: [unavailable])
            tiles.preferredElementSize = .small
            let palette = UIMenu(title: "Colors", options: .displayAsPalette, children: [])
            let regular = UIAction(title: "Show all") { _ in }
            let sections = _MenuModel().sections(for: UIMenu(children: [heading, tiles, palette, regular]))
            try #require(sections.count == 2)
            guard case let .rows(header, items) = sections[0] else {
                Issue.record("Expected a titled section")
                return
            }
            #expect(header == "Seasonal" && items.isEmpty)
            #expect(sections[1].entries.first?.element === regular)
        }

        private final class Contexts: NSObject, UIContextMenuInteractionDelegate {
            var requests = 0
            func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                        configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
                requests += 1
                return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
                    UIMenu(children: [UIAction(title: "Details") { _ in }])
                }
            }
        }

        @Test func anActiveMenuBlocksASecondViewUntilTheFirstIsDismissed() throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 690))
            window.isHidden = false
            defer { _ = _MenuPresentation.dismissAll(in: window, animated: false); window.isHidden = true }
            let origin = UIView(frame: CGRect(x: 60, y: 70, width: 180, height: 60))
            let other = UIView(frame: CGRect(x: 60, y: 180, width: 180, height: 60))
            window.addSubview(origin)
            window.addSubview(other)
            let delegate = Contexts()
            let first = UIContextMenuInteraction(delegate: delegate)
            let second = UIContextMenuInteraction(delegate: delegate)
            origin.addInteraction(first)
            other.addInteraction(second)
            let gesture = UILongPressGestureRecognizer()
            other.addGestureRecognizer(gesture)
            try #require(first._presentWithoutTouch(asControlMenu: false))
            #expect(!second._prepare(gesture))
            #expect(delegate.requests == 1)
            _ = _MenuPresentation.dismissAll(in: window, animated: false)
            #expect(second._prepare(gesture))
            #expect(delegate.requests == 2)
        }
    }
}

extension SharedStateTests.SectionDecorationAndMenuTests {
}
