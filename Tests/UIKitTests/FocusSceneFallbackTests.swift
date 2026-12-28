// lint-allow: internals: the accessibility tree and focus engine are what TalkBack and Android key focus see; iOS has no API for them.
import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct FocusSceneFallbackTests {
        private final class VirtualGroup: UIView {
            var entries: [UIAccessibilityElement?] = []
            override func accessibilityElementCount() -> Int { entries.count }
            override func accessibilityElement(at index: Int) -> Any? { entries[index] }
        }

        @Test func aVirtualGroupUsesItsChildrenForPositionAndPreservesItsDeclaredOrder() throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
            window.isHidden = false
            defer { window.isHidden = true }
            let group = VirtualGroup(frame: .zero)
            window.addSubview(group)
            let first = UIAccessibilityElement(accessibilityContainer: group)
            first.accessibilityLabel = "Offline"
            first.accessibilityTraits = [.toggleButton, .selected]
            first.accessibilityFrameInContainerSpace = CGRect(x: 20, y: 130, width: 60, height: 40)
            let second = UIAccessibilityElement(accessibilityContainer: group)
            second.accessibilityLabel = "Nearby"
            second.accessibilityTraits = [.toggleButton]
            second.accessibilityFrameInContainerSpace = CGRect(x: 20, y: 80, width: 60, height: 40)
            group.entries = [first, nil, second]
            let heading = UIView(frame: CGRect(x: 0, y: 20, width: 100, height: 40))
            heading.accessibilityLabel = "Filters"
            heading.isAccessibilityElement = true
            window.addSubview(heading)
            let tree = _AccessibilityTree.shared.build(windows: [window], scale: 1)
            let elements = tree.ordered.filter(\.isFocusable)
            try #require(elements.count == 3)
            #expect(elements.compactMap(\.label) == ["Filters", "Offline", "Nearby"])
            #expect(elements[1].role == .toggle && elements[1].isChecked)
            #expect(elements[2].role == .toggle && !elements[2].isChecked)
            let rotor = UIAccessibilityCustomRotor()
            #expect(!rotor._move(from: first, direction: .next))
            rotor.name = "Choices"
            group.accessibilityCustomRotors = [rotor, UIAccessibilityCustomRotor()]
            first.accessibilityCustomRotors = [rotor]
            #expect(_AccessibilityActions.rotors(of: first) == [rotor])
            #expect(_AccessibilityActions.rotorActions(of: first).map(\.name) == ["Next Choices", "Previous Choices"])
        }

        @Test func horizontalPagingFromAVirtualElementStopsAtBothEnds() {
            let strip = UIScrollView(frame: CGRect(x: 0, y: 0, width: 120, height: 60))
            strip.contentInsetAdjustmentBehavior = .never
            strip.contentSize = CGSize(width: 300, height: 60)
            let entry = UIAccessibilityElement(accessibilityContainer: strip)
            #expect(!_AccessibilityActions.scroll(from: entry, forward: false))
            #expect(_AccessibilityActions.scroll(from: entry, forward: true))
            #expect(strip.contentOffset == CGPoint(x: 120, y: 0))
            #expect(_AccessibilityActions.scroll(from: entry, forward: true))
            #expect(strip.contentOffset == CGPoint(x: 180, y: 0))
            #expect(!_AccessibilityActions.scroll(from: entry, forward: true))
            #expect(_AccessibilityActions.scroll(from: entry, forward: false))
            #expect(strip.contentOffset == CGPoint(x: 60, y: 0))
        }

        private final class Tile: UIView {
            override var canBecomeFocused: Bool { true }
        }

        @Test func focusCrossesOverlappingTilesAndItsHaloIsClippedToTheScroller() throws {
            let previousApp = UIApplication._shared
            let previousPlatform = Platforms.current
            Platforms.current = HeadlessPlatform()
            let app = UIApplication()
            UIApplication._shared = app
            _FocusEngine.reset()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 500))
            defer {
                window.isHidden = true
                window.rootViewController = nil
                _FocusEngine.reset()
                UIApplication._shared = previousApp
                Platforms.current = previousPlatform
            }
            #expect(_FocusEngine.preferredEnvironments(of: window).isEmpty)
            let root = UIViewController()
            window.rootViewController = root
            window.makeKeyAndVisible()
            let presentation = UIPresentationController(presentedViewController: root, presenting: nil)
            #expect(_FocusEngine.window(of: presentation) === window)
            let strip = UIScrollView(frame: CGRect(x: 12, y: 56, width: 300, height: 300))
            root.view.addSubview(strip)
            let tiles = [CGPoint(x: 24, y: 24), CGPoint(x: 84, y: 24), CGPoint(x: 84, y: 84), CGPoint(x: 24, y: 84)].map {
                Tile(frame: CGRect(origin: $0, size: CGSize(width: 80, height: 80)))
            }
            for tile in tiles { strip.addSubview(tile) }
            window.layoutIfNeeded()
            _FocusEngine.engage()
            #expect(_FocusEngine.update(to: tiles[0], heading: .next))
            let halo = try #require(_FocusEngine.halo())
            #expect(halo.clip == strip.convert(strip.bounds, to: nil))
            let steps: [UIFocusHeading] = [.right, .down, .left, .up]
            for (index, heading) in steps.enumerated() {
                #expect(_FocusEngine.move(from: tiles[index], heading: heading))
                #expect(_FocusEngine.focusedItem === tiles[(index + 1) % tiles.count])
            }
            #expect(_FocusEngine.moveGroup(from: tiles[0], forward: true))
            #expect(_FocusEngine.focusedItem === tiles[0])
            let guide = UIFocusGuide()
            guide.preferredFocusEnvironments = [tiles[2]]
            #expect(guide.preferredFocusEnvironments.first === tiles[2])
            guide.preferredFocusEnvironments = nil
            #expect(guide.preferredFocusEnvironments.isEmpty)
        }
    }
}
