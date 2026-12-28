import Foundation
import QuartzCore
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct TraitOverrideAndCoordinateTests {
        @Test func transformingVisibleItemsLeavesCachedFramesUnchanged() throws {
            let model = ListGridModel([5])
            var displayed = Set<IndexPath>()
            let layout = UICollectionViewCompositionalLayout { _, _ in
                let size = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(60))
                let item = NSCollectionLayoutItem(layoutSize: size)
                let section = NSCollectionLayoutSection(group: .horizontal(layoutSize: size, subitems: [item]))
                section.visibleItemsInvalidationHandler = { items, _, environment in
                    let container = environment.container
                    let insets = container.effectiveContentInsets
                    #expect(container.effectiveContentSize.width == container.contentSize.width - insets.leading - insets.trailing)
                    for cell in items where cell.representedElementCategory == .cell {
                        displayed.insert(cell.indexPath)
                        #expect(cell.representedElementKind == nil)
                        #expect(cell.frame.size == cell.bounds.size)
                        let index = cell.indexPath.item
                        cell.alpha = index == 0 ? 0.5 : 1
                        cell.zIndex = 10 - index
                        cell.isHidden = index == 2
                        cell.center = CGPoint(x: cell.center.x + 3, y: cell.center.y)
                        cell.transform3D = CATransform3DMakeScale(0.9, 0.9, 1)
                        let transform = cell.transform3D
                        cell.transform = CATransform3DGetAffineTransform(transform)
                        #expect(abs(cell.transform.a - 0.9) < 0.001)
                        #expect(cell.zIndex == 10 - index && cell.isHidden == (index == 2))
                        #expect(cell.alpha == (index == 0 ? 0.5 : 1))
                    }
                }
                return section
            }
            let view = UICollectionView(frame: CGRect(x: 0, y: 0, width: 300, height: 240), collectionViewLayout: layout)
            view.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            view.dataSource = model
            view.reloadData()
            view.layoutIfNeeded()
            let path = IndexPath(item: 0, section: 0)
            let original = try #require(layout.layoutAttributesForItem(at: path))
            let visible = try #require(layout.layoutAttributesForElements(in: view.bounds))
            let first = try #require(visible.first { $0.indexPath == path })
            #expect(displayed.contains(path) && first.center.x == original.center.x + 3)
            #expect(first.alpha == 0.5 && original.alpha == 1)
            #expect(first.zIndex == 10 && original.zIndex == 0)
        }

        @Test func screenAndFrozenSceneConvertToAndFromAnOffsetContentView() {
            let screen = UIScreen.main
            let fixed = screen.fixedCoordinateSpace
            let previous = _FrozenCoordinateSpace(bounds: CGRect(x: 0, y: 0, width: 400, height: 800))
            let window = UIWindow(frame: previous.bounds)
            let content = UIView(frame: CGRect(x: 38, y: 44, width: 200, height: 200))
            window.addSubview(content)
            let rect = CGRect(x: 6, y: 12, width: 27, height: 40)
            let sceneRect = previous.convert(rect, from: content)
            #expect(sceneRect == rect.offsetBy(dx: 38, dy: 44))
            #expect(previous.convert(sceneRect, to: content) == rect)
            let portrait = fixed.convert(sceneRect, from: screen.coordinateSpace)
            #expect(fixed.convert(portrait, to: screen.coordinateSpace) == sceneRect)
            #expect(previous.convert(rect.origin, from: content) == sceneRect.origin)
            #expect(previous.convert(sceneRect.origin, to: content) == rect.origin)
            #expect(screen.availableModes.first?.size == screen.currentMode?.size)
        }

        private enum Speed: Double { case slow = 0.5, normal = 1 }
        private enum Pace: UITraitDefinition { static var defaultValue: Speed { .normal } }
        private enum Weight: UITraitDefinition { static var defaultValue: UIFont.Weight { .regular } }
        private enum Zoom: UITraitDefinition { static var defaultValue: CGFloat? { nil } }
        private enum Distance: UITraitDefinition { static var defaultValue: Double { 1 } }
        private enum Limit: UITraitDefinition { static var defaultValue: Double? { nil } }
        private enum Page: UITraitDefinition { static var defaultValue: Int { 1 } }
        private enum Selection: UITraitDefinition { static var defaultValue: Int? { nil } }

        @Test func traitMutationsReadBackOptionalNumbersAndTypedValues() {
            let compact = UITraitCollection { traits in
                traits[Zoom.self] = 1.5
                traits[Weight.self] = .bold
                traits[Pace.self] = .slow
                traits[Distance.self] = 7.5
                traits[Page.self] = 4
                traits[Limit.self] = traits[Distance.self] * 2
                traits[Selection.self] = traits[Page.self] + 1
            }
            let enlarged = compact.modifyingTraits { traits in
                let zoom = traits[Zoom.self] ?? 1
                let speed = traits[Pace.self].rawValue
                let selection = traits[Selection.self] ?? 0
                let limit = traits[Limit.self] ?? 0
                if traits[Weight.self] == .bold { traits[Zoom.self] = zoom * 2 }
                traits[Distance.self] = limit * speed
                traits[Page.self] = selection
                traits[Selection.self] = nil
            }
            #expect(compact[Zoom.self] == 1.5 && enlarged[Zoom.self] == 3)
            #expect(enlarged[Distance.self] == 7.5 && enlarged[Page.self] == 5)
            #expect(compact[Selection.self] == 5 && enlarged[Selection.self] == nil)
        }

        private final class TraitView: UIView, SelectorPerforming {
            var previousPages: [Int] = []
            func perform(_ selector: Selector, with object: Any?) {
                if let prior = object as? UITraitCollection { previousPages.append(prior[Page.self]) }
            }
        }

        private final class TraitController: UIViewController, SelectorPerforming {
            var previousPages: [Int] = []
            func perform(_ selector: Selector, with object: Any?) {
                if let prior = object as? UITraitCollection { previousPages.append(prior[Page.self]) }
            }
        }

        @Test func controllerAndViewObserveEachOthersInheritedOverrides() {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 440))
            let controller = TraitController()
            let child = TraitView()
            controller.view.addSubview(child)
            window.rootViewController = controller
            window.isHidden = false
            defer { window.isHidden = true; window.rootViewController = nil }
            controller.traitOverrides[Page.self] = 3
            controller.traitOverrides.resolvesNaturalAlignmentWithBaseWritingDirection = true
            controller.updateTraitsIfNeeded()
            #expect(controller.traitOverrides.resolvesNaturalAlignmentWithBaseWritingDirection)
            let names = controller.traitOverrides.customMirror.children.compactMap(\.label)
            #expect(names == names.sorted() && names.contains(Page.name))
            controller.registerForTraitChanges([Page.self], action: "page:")
            controller.registerForTraitChanges([Page.self], target: child, action: "parentPage:")
            child.registerForTraitChanges([Page.self], action: "page:")
            child.registerForTraitChanges([Page.self], target: controller, action: "childPage:")
            var updates: [Int] = []
            controller.registerForTraitChanges([Page.self]) { (owner: UIViewController, _) in
                updates.append(owner.traitCollection[Page.self])
            }
            controller.traitOverrides[Page.self] = 6
            controller.updateTraitsIfNeeded()
            #expect(controller.previousPages == [3, 3] && child.previousPages == [3, 3])
            #expect(updates == [6])
        }
    }
}
