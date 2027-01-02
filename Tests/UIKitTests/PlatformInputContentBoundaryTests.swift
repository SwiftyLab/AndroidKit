import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct PlatformInputContentBoundaryTests {
        private final class MotionTarget: UIResponder {
            var received = [String]()
            override var canBecomeFirstResponder: Bool { true }
            override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) { received.append("end") }
            override func motionCancelled(_ motion: UIEvent.EventSubtype, with event: UIEvent?) { received.append("cancel") }
        }

        @Test func shakeWithoutAnInitialResponderEndsAtTheNewResponder() throws {
            let saved = UIApplication._shared
            UIApplication._shared = nil
            defer { UIApplication._shared = saved }
            let detector = _ShakeDetector()
            let target = MotionTarget()
            var time = 0.0
            for cancel in [false, true] {
                detector.reset()
                func send(_ x: Float) {
                    time += 0.05
                    detector.sample(AccelerometerSample(x: x, y: 9.8, z: 0, timestamp: time))
                }
                for _ in 0..<5 { send(0) }
                send(25)
                send(-25)
                send(25)
                try #require(detector.isShaking)
                try #require(target.becomeFirstResponder())
                if cancel {
                    detector.cancel()
                } else {
                    for _ in 0..<15 { send(0) }
                }
                UIInputViewController().dismissKeyboard()
                #expect(!target.isFirstResponder && !detector.isShaking)
            }
            #expect(target.received == ["end", "cancel"])
        }

        @MainActor private final class BeamPointer: NSObject, UIPointerInteractionDelegate {
            func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
                UIPointerStyle(shape: .verticalBeam(length: 22))
            }
        }

        @Test func bottomEdgeTooltipWithoutSourceRectAndEventsAfterWindowShutdown() throws {
            useTestFonts()
            let saved = UIApplication._shared
            let app = UIApplication()
            UIApplication._shared = app
            let host = _AppHost(app: app, platform: HeadlessPlatform())
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
            window.isHidden = false
            let control = UIView(frame: CGRect(x: 20, y: 350, width: 260, height: 50))
            window.addSubview(control)
            let pointer = BeamPointer()
            control.addInteraction(UIPointerInteraction(delegate: pointer))
            control.addInteraction(UIToolTipInteraction(defaultToolTip: "Show departures"))
            let router = _HoverRouter.shared
            let original = router.pointerIconOverride
            router.pointerIconOverride = nil
            defer {
                router.handle(PlatformHover(phase: .exited, x: 0, y: 0, timestamp: 5), windows: [], scale: 1)
                router.pointerIconOverride = original
                window.isHidden = true
                UIApplication._shared = saved
                withExtendedLifetime(pointer) {}
            }
            router.handle(PlatformHover(phase: .entered, x: 120, y: 390, timestamp: 1), windows: [window], scale: 1)
            router.showToolTip()
            let tip = try #require(router.toolTipView)
            #expect(tip.text == "Show departures" && tip.frame.maxY < 390)
            #expect(router.pointerIcon == .text)
            UIApplication._shared = nil
            host.platformHover(PlatformHover(phase: .moved, x: 120, y: 390, timestamp: 3))
            #expect(router.toolTipView == nil && router.pointerIcon == .arrow)
            #expect(!host.platformScroll(PlatformScroll(x: 120, y: 390, vertical: -1, timestamp: 4)))
        }

        @Test func subpixelStretchSettlesAtEitherEdgeAfterALongFrame() {
            for direction in [CGFloat(-1), 1] {
                var edge = _EdgeStretch()
                edge.pull(to: direction * 0.2)
                #expect(edge.isActive && edge.intensity > 0)
                edge.step(1.4, size: 1200)
                #expect(edge.distance == 0 && !edge.isActive)
            }
        }

        private final class UnstyledLinks: UITextView {
            override var linkTextAttributes: [NSAttributedString.Key: Any]! {
                get { nil }
                set {}
            }
        }

        @Test func caretGeometryAndLayoutManagerSurviveContainerDetachment() throws {
            useTestFonts()
            let editor = UnstyledLinks(frame: CGRect(x: 0, y: 0, width: 280, height: 200), textContainer: nil)
            editor.attributedText = NSAttributedString(string: "Next train", attributes: [.link: "route:green"])
            editor.layoutIfNeeded()
            let offset = try #require(editor.position(from: editor.beginningOfDocument, offset: 5))
            let empty = try #require(editor.textRange(from: offset, to: offset))
            #expect(editor.firstRect(for: empty) == editor.caretRect(for: offset))
            #expect(editor.attributedText.attribute(.link, at: 1, effectiveRange: nil) as? String == "route:green")
            let manager = editor.layoutManager
            manager.removeTextContainer(at: 0)
            #expect(editor.layoutManager === manager)
            #expect(editor.textStorage.string == "Next train")
        }

        private final class NoTextSearch: UISearchTextField {
            override var text: String? {
                get { nil }
                set {}
            }
        }

        private final class AccessorySearch: UISearchBar {
            weak var source: UIWindow?
            override var window: UIWindow? { source ?? super.window }
        }

        @Test func searchAccessoryHasItsOwnLayoutAndTokensRemainAccessibleWithoutText() {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 390))
            let search = AccessorySearch(frame: CGRect(x: 0, y: 0, width: 300, height: 120))
            search.source = window
            search.scopeButtonTitles = ["Nearby", "Recent"]
            search.setShowsScope(true, animated: true)
            #expect(search.showsScopeBar)
            search.selectedScopeButtonIndex = 1
            #expect(search.selectedScopeButtonIndex == 1)
            search.setShowsScope(false, animated: true)
            #expect(!search.showsScopeBar)
            let field = NoTextSearch(frame: .zero)
            field.tokens = [UISearchToken(icon: nil, text: "North"), UISearchToken(icon: nil, text: "Express")]
            #expect(field.accessibilityValue == "North, Express")
        }

        @Test func monthGridWithNoLocaleStillLabelsEveryLeapDay() throws {
            useTestFonts()
            let grid = _CalendarGridView(frame: CGRect(x: 0, y: 0, width: 350, height: 410))
            var cal = Calendar(identifier: .gregorian)
            cal.locale = nil
            grid.calendar = cal
            grid.setMonth(year: 2024, month: 2, notify: false)
            grid.layoutIfNeeded()
            let entries = try #require(grid.daysView.accessibilityElements as? [UIAccessibilityElement])
            #expect(entries.count == 29)
            #expect(entries.allSatisfy { $0.accessibilityLabel?.isEmpty == false })
            #expect(Set(entries.compactMap { $0.accessibilityLabel }).count == 29)
        }
    }
}

extension SharedStateTests.PlatformInputContentBoundaryTests {
    @MainActor private final class CancelAtStart: NSObject, UIFindInteractionDelegate {
        var calls = [String]()
        func findInteraction(_ interaction: UIFindInteraction, sessionFor view: UIView) -> UIFindSession? {
            calls.append("request")
            return UIFindSession()
        }
        func findInteraction(_ interaction: UIFindInteraction, didBegin session: UIFindSession) {
            calls.append("start")
            interaction.dismissFindNavigator()
        }
        func findInteraction(_ interaction: UIFindInteraction, didEnd session: UIFindSession) {
            calls.append("finish")
        }
    }

    @Test func findSessionCancelledByItsOwnDelegateEndsOnlyOnce() throws {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 350, height: 500))
        window.isHidden = false
        defer { window.isHidden = true }
        let content = UIView(frame: window.bounds)
        window.addSubview(content)
        let delegate = CancelAtStart()
        let interaction = UIFindInteraction(sessionDelegate: delegate)
        content.addInteraction(interaction)
        interaction.presentFindNavigator(showingReplace: true)
        #expect(interaction.activeFindSession == nil)
        #expect(delegate.calls == ["request", "start", "finish"])
        interaction.dismissFindNavigator()
        content.removeInteraction(interaction)
        #expect(delegate.calls == ["request", "start", "finish"])
    }
}
