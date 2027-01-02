import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

private final class ArchiveRoute: UIActivity {
    var prepared: [Any] = []
    var performed = false
    override var activityTitle: String? { "Archive" }
    override var activityType: UIActivity.ActivityType? { UIActivity.ActivityType(rawValue: "example.archive") }
    override func canPerform(withActivityItems activityItems: [Any]) -> Bool { activityItems.contains { $0 is String } }
    override func prepare(withActivityItems activityItems: [Any]) { prepared = activityItems }
    override func perform() { performed = true }
}

extension SharedStateTests {
    @MainActor @Suite struct PresentationDismissalTests {
        private func host(_ controller: UIViewController) -> UIWindow {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
            window.rootViewController = controller
            window.isHidden = false
            window.layoutIfNeeded()
            return window
        }

        @Test(arguments: ["Archive", "Copy", "Cancel"])
        func choosingAnInAppShareActionCompletesOnce(_ title: String) throws {
            let prior = Platforms.current
            Platforms.current = HeadlessPlatform()
            defer { Platforms.current = prior }
            let root = UIViewController()
            let window = host(root)
            defer { window.isHidden = true; window.rootViewController = nil }
            let saved = UIPasteboard.general.items
            defer { UIPasteboard.general.items = saved }
            let activity = ArchiveRoute()
            let file = URL(fileURLWithPath: "/example/schedule.pdf")
            let symbol = UIGraphicsImageRenderer(size: CGSize(width: 14, height: 12)).image { _ in }
            let share = UIActivityViewController(activityItems: ["Departures", file, symbol], applicationActivities: [activity])
            share.excludedActivityTypes = [.saveToCameraRoll]
            var results: [Bool] = []
            var chosen: UIActivity.ActivityType?
            share.completionWithItemsHandler = { type, completed, _, _ in
                chosen = type
                results.append(completed)
            }
            root.present(share, animated: false)
            share._transitionCoordinator?.completeTransition(true)
            let sheet = try #require(share.presentedViewController as? UIAlertController)
            sheet._transitionCoordinator?.completeTransition(true)
            let command = try #require(sheet.actions.first { $0.title == title })
            sheet._perform(command)
            sheet._transitionCoordinator?.completeTransition(true)
            if title == "Archive" {
                #expect(activity.performed && activity.prepared.first as? String == "Departures")
                #expect(results.isEmpty)
                share._activityDidFinish(activity, completed: true)
                #expect(chosen == activity.activityType)
            } else if title == "Copy" {
                #expect(chosen == .copyToPasteboard)
                #expect(UIPasteboard.general.items.count == 3)
                #expect(UIPasteboard.general.string == "Departures")
            } else {
                #expect(chosen == nil && !activity.performed)
            }
            #expect(results == [title != "Cancel"])
            #expect(root.presentedViewController == nil)
        }

        @Test func returnKeyHonorsDisabledThenEnabledSingleAlertAction() throws {
            let root = UIViewController()
            let window = host(root)
            defer { window.isHidden = true; window.rootViewController = nil }
            let prompt = UIAlertController(title: "Route", message: "Add a destination", preferredStyle: .alert)
            prompt.addTextField { $0.placeholder = "Town" }
            var count = 0
            let submit = UIAlertAction(title: "Add", style: .default) { _ in count += 1 }
            submit.isEnabled = false
            prompt.addAction(submit)
            root.present(prompt, animated: false)
            let field = try #require(prompt.textFields?.first)
            defer { _ = field.resignFirstResponder() }
            #expect(field.placeholderRect(forBounds: field.bounds) == field.textRect(forBounds: field.bounds))
            field.sendActions(for: .primaryActionTriggered)
            #expect(count == 0 && root.presentedViewController === prompt)
            field.text = "Hilltop"
            submit.isEnabled = true
            field.sendActions(for: .primaryActionTriggered)
            prompt._transitionCoordinator?.completeTransition(true)
            #expect(count == 1 && root.presentedViewController == nil)
        }

        private final class SheetDelegate: NSObject, UISheetPresentationControllerDelegate {
            var attempts = 0
            var changes = 0
            func presentationControllerShouldDismiss(_ presentationController: UIPresentationController) -> Bool { false }
            func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) { attempts += 1 }
            func sheetPresentationControllerDidChangeSelectedDetentIdentifier(_ sheetPresentationController: UISheetPresentationController) {
                changes += 1
            }
        }

        @Test func scrollHandoffAndAccessibleGrabberRespectTheDismissalVeto() throws {
            let root = UIViewController()
            let window = host(root)
            defer { window.isHidden = true; window.rootViewController = nil }
            let detail = UIViewController()
            let scroll = UIScrollView()
            scroll.alwaysBounceVertical = true
            scroll.contentSize = CGSize(width: 300, height: 1700)
            detail.view = scroll
            let sheet = try #require(detail.sheetPresentationController)
            let delegate = SheetDelegate()
            sheet.delegate = delegate
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
            root.present(detail, animated: false)
            window.layoutIfNeeded()
            let wrapper = try #require(sheet.presentedView as? _SheetWrapperView)
            let grabber = try #require(wrapper.clip.subviews.compactMap { $0 as? _SheetGrabberView }.first)
            #expect(grabber.accessibilityActivate() && sheet.selectedDetentIdentifier == .large)
            #expect(grabber.accessibilityActivate() && sheet.selectedDetentIdentifier == .medium)
            #expect(delegate.changes == 2)
            wrapper.layer.removeAllAnimations()
            let pan = try #require(wrapper.gestureRecognizers?.compactMap { $0 as? UIPanGestureRecognizer }.first)
            #expect(pan.delegate?.gestureRecognizer(pan, shouldRecognizeSimultaneouslyWith: scroll.panGestureRecognizer) == true)
            let touch = UITouch(id: 14)
            touch.window = window
            touch.view = scroll
            touch._location = wrapper.convert(CGPoint(x: 100, y: 80), to: window)
            pan._lastTouches = [touch]
            scroll.contentOffset.y = 45
            pan.setTranslation(CGPoint(x: 0, y: 14), in: wrapper)
            pan.state = .began
            scroll.contentOffset.y = -scroll.adjustedContentInset.top
            pan.setTranslation(CGPoint(x: 0, y: 70), in: wrapper)
            pan.state = .changed
            pan.setTranslation(CGPoint(x: 0, y: 630), in: wrapper)
            pan.state = .changed
            pan.state = .ended
            #expect(delegate.attempts == 1)
            #expect(root.presentedViewController === detail && sheet.selectedDetentIdentifier == .medium)
            detail.dismiss(animated: false)
        }
    }
}
