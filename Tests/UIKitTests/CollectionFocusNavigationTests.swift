import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct CollectionFocusNavigationTests {
        private final class Gate: NSObject, UICollectionViewDelegate {
            var blocked: IndexPath?
            var transitions: [(IndexPath?, IndexPath?)] = []
            var selected: [IndexPath] = []

            func collectionView(_ collectionView: UICollectionView, shouldUpdateFocusIn context: UICollectionViewFocusUpdateContext) -> Bool {
                blocked == nil || context.nextFocusedIndexPath != blocked
            }
            func collectionView(_ collectionView: UICollectionView, didUpdateFocusIn context: UICollectionViewFocusUpdateContext,
                                with coordinator: UIFocusAnimationCoordinator) {
                transitions.append((context.previouslyFocusedIndexPath, context.nextFocusedIndexPath))
            }
            func collectionView(_ collectionView: UICollectionView, selectionFollowsFocusForItemAt indexPath: IndexPath) -> Bool {
                indexPath.item != 1
            }
            func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
                selected.append(indexPath)
            }
        }

        private final class Choice: UIView {
            override var canBecomeFocused: Bool { true }
        }

        private func withWindow(_ body: (UIWindow, UIView, UIApplication) throws -> Void) rethrows {
            let priorApp = UIApplication._shared
            let priorPlatform = Platforms.current
            let platform = HeadlessPlatform()
            Platforms.current = platform
            let app = UIApplication()
            UIApplication._shared = app
            _FocusEngine.reset()
            _ = UIResponder._firstResponder?.resignFirstResponder()
            let root = UIViewController()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 620))
            window.rootViewController = root
            window.makeKeyAndVisible()
            defer {
                _ = UIResponder._firstResponder?.resignFirstResponder()
                _FocusEngine.reset()
                window.isHidden = true
                window.rootViewController = nil
                UIApplication._shared = priorApp
                Platforms.current = priorPlatform
            }
            try body(window, root.view, app)
        }

        @Test func arrowKeysRespectIndependentFocusAndSelectionVetoes() throws {
            try withWindow { window, root, app in
                let model = ListGridModel([3])
                let gate = Gate()
                let layout = UICollectionViewFlowLayout()
                layout.itemSize = CGSize(width: 300, height: 64)
                let grid = UICollectionView(frame: root.bounds, collectionViewLayout: layout)
                grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
                grid.dataSource = model
                grid.delegate = gate
                grid.allowsFocus = true
                grid.selectionFollowsFocus = true
                root.addSubview(grid)
                window.layoutIfNeeded()
                let paths = (0..<3).map { IndexPath(item: $0, section: 0) }
                let first = try #require(grid.cellForItem(at: paths[0]))
                let second = try #require(grid.cellForItem(at: paths[1]))
                let third = try #require(grid.cellForItem(at: paths[2]))
                @MainActor func key(_ code: Int32) {
                    for isDown in [true, false] {
                        let key = PlatformKey(code: code, isDown: isDown, characters: "", modifiers: 0, timestamp: 1)
                        _ = _KeyRouter.handle(key, app: app)
                    }
                }
                key(61)
                #expect(first.isFocused && first.isSelected)
                gate.blocked = paths[1]
                key(20)
                #expect(first.isFocused && !second.isFocused)
                gate.blocked = nil
                key(20)
                #expect(second.isFocused && !second.isSelected)
                #expect(gate.transitions.last?.0 == paths[0] && gate.transitions.last?.1 == paths[1])
                key(20)
                #expect(third.isFocused && third.isSelected)
                #expect(gate.selected == [paths[0], paths[2]])
                withExtendedLifetime(model) {}
            }
        }

        @Test func leavingAnEditorEntersTheHighestPriorityChoiceThenRemembersItsReplacement() {
            withWindow { window, root, _ in
                let field = UITextField(frame: CGRect(x: 20, y: 40, width: 300, height: 44))
                field.focusGroupIdentifier = "form"
                let strip = UIView(frame: CGRect(x: 10, y: 160, width: 330, height: 100))
                strip.focusGroupIdentifier = "choices"
                let first = Choice(frame: CGRect(x: 10, y: 10, width: 100, height: 80))
                let second = Choice(frame: CGRect(x: 160, y: 10, width: 100, height: 80))
                first.focusGroupPriority = .previouslyFocused
                second.focusGroupPriority = .prioritized
                strip.addSubview(first)
                strip.addSubview(second)
                root.addSubview(field)
                root.addSubview(strip)
                window.layoutIfNeeded()
                #expect(_FocusEngine.leave(field, forward: true))
                #expect(second.isFocused)
                #expect(_FocusEngine.move(from: second, heading: .left))
                #expect(first.isFocused)
                #expect(_FocusEngine.leave(field, forward: false))
                #expect(first.isFocused)
                strip.focusGroupIdentifier = "form"
                #expect(_FocusEngine.leave(field, forward: false))
                #expect(second.isFocused)
            }
        }
    }
}

extension SharedStateTests.CollectionFocusNavigationTests {
    private final class VirtualItem: NSObject, UIFocusItem {
        let canBecomeFocused = true
        let frame = CGRect(x: 70, y: 10, width: 80, height: 20)
        let focusGroupIdentifier: String? = "schedule"
        var focusItemContainer: (any UIFocusItemContainer)? { nil }
        var parentFocusEnvironment: (any UIFocusEnvironment)? { nil }
        var preferredFocusEnvironments: [any UIFocusEnvironment] { [] }
        func setNeedsFocusUpdate() {}
        func updateFocusIfNeeded() {}
        func shouldUpdateFocus(in context: UIFocusUpdateContext) -> Bool { true }
        func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {}
    }

    private final class PreferredRow: NSObject, UICollectionViewDelegate {
        func indexPathForPreferredFocusedView(in collectionView: UICollectionView) -> IndexPath? {
            IndexPath(item: 1, section: 0)
        }
    }

    @Test func enteringFromAVirtualFocusItemHonorsTheGridsPreferredRow() throws {
        try withWindow { window, root, _ in
            let model = ListGridModel([2])
            let delegate = PreferredRow()
            defer { withExtendedLifetime((model, delegate)) {} }
            let layout = UICollectionViewFlowLayout()
            layout.itemSize = CGSize(width: 280, height: 64)
            let grid = UICollectionView(frame: CGRect(x: 0, y: 90, width: 320, height: 280), collectionViewLayout: layout)
            grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            grid.dataSource = model
            grid.delegate = delegate
            grid.allowsFocus = true
            grid.focusGroupIdentifier = "schedule"
            root.addSubview(grid)
            window.layoutIfNeeded()
            let preferred = try #require(grid.cellForItem(at: IndexPath(item: 1, section: 0)))
            #expect(_FocusEngine.move(from: VirtualItem(), heading: .down))
            #expect(preferred.isFocused)
        }
    }
}
