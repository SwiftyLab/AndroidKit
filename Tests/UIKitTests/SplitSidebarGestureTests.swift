import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct SplitSidebarGestureTests {
        private final class Log: NSObject, UISplitViewControllerDelegate {
            var phases: [String] = []
            func splitViewControllerInteractivePresentationGestureWillBegin(_ svc: UISplitViewController) { phases.append("begin") }
            func splitViewControllerInteractivePresentationGestureDidEnd(_ svc: UISplitViewController) { phases.append("end") }
        }

        @Test func edgeSwipeOpensTheSidebarAndTappingTheBackdropClosesIt() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1000, height: 700))
            let root = UIViewController()
            let split = UISplitViewController(style: .doubleColumn)
            split.preferredSplitBehavior = .overlay
            split.preferredDisplayMode = .secondaryOnly
            split.setViewController(UIViewController(), for: .primary)
            split.setViewController(UIViewController(), for: .secondary)
            let log = Log()
            split.delegate = log
            window.rootViewController = root
            window.isHidden = false
            defer {
                window.isHidden = true
                window.rootViewController = nil
            }
            root.addChild(split)
            root.setOverrideTraitCollection(UITraitCollection(horizontalSizeClass: .regular), forChild: split)
            split.view.frame = window.bounds
            root.view.addSubview(split.view)
            split.didMove(toParent: root)
            window.layoutIfNeeded()
            #expect(!split.isCollapsed && !split.isShowing(.primary))
            let pan = try #require(split.view.gestureRecognizers?.compactMap { $0 as? UIPanGestureRecognizer }.first)
            let touch = UITouch()
            touch.window = window
            touch.view = split.view
            let event = UIEvent()
            let steps: [(UITouch.Phase, CGFloat)] = [(.began, 2), (.moved, 16), (.moved, 60), (.ended, 90)]
            for (step, sample) in steps.enumerated() {
                touch.phase = sample.0
                touch._location = CGPoint(x: sample.1, y: 300)
                event.timestamp = 1 + Double(step) / 60
                touch.timestamp = event.timestamp
                pan._deliver([touch], event: event)
            }
            window.layoutIfNeeded()
            #expect(log.phases == ["begin", "end"])
            #expect(split.isShowing(.primary))
            let backdrop = try #require(split.view.subviews.first { $0.accessibilityLabel == "Dismiss" })
            let tap = try #require(backdrop.gestureRecognizers?.compactMap { $0 as? UITapGestureRecognizer }.first)
            tap.state = .ended
            window.layoutIfNeeded()
            #expect(split.displayMode == .secondaryOnly)
        }
    }
}
