import Foundation
import QuartzCore
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct InteractiveSheetControllerPathTests {
        private final class Pan: UIPanGestureRecognizer {
            var displacement: CGFloat = 0
            var speed: CGFloat = 0
            override func location(in view: UIView?) -> CGPoint { CGPoint(x: 90, y: 80) }
            override func translation(in view: UIView?) -> CGPoint { CGPoint(x: 0, y: displacement) }
            override func velocity(in view: UIView?) -> CGPoint { CGPoint(x: 0, y: speed) }

            func send(_ state: UIGestureRecognizer.State, to sheet: UISheetPresentationController,
                      distance: CGFloat, speed: CGFloat = 0) {
                displacement = distance
                self.speed = speed
                self.state = state
                sheet._handlePan(self)
            }
        }

        private final class Confirmation: NSObject, UISheetPresentationControllerDelegate {
            var allow = false
            var decisions = 0
            var attempts = 0
            func presentationControllerShouldDismiss(_ presentationController: UIPresentationController) -> Bool {
                decisions += 1
                return allow
            }
            func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
                attempts += 1
            }
        }

        private func withSheet(_ body: (UIViewController, UIViewController, UISheetPresentationController, UIScrollView) throws -> Void) throws {
            useTestFonts()
            let animations = UIView.areAnimationsEnabled
            let original = UIApplication._shared
            UIApplication._shared = UIApplication()
            UIView.setAnimationsEnabled(false)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
            let root = UIViewController()
            window.traitOverrides.horizontalSizeClass = .compact
            window.traitOverrides.verticalSizeClass = .regular
            window.rootViewController = root
            window.isHidden = false
            defer {
                root.dismiss(animated: false)
                window.isHidden = true
                window.rootViewController = nil
                UIView.setAnimationsEnabled(animations)
                UIApplication._shared = original
            }
            let content = UIViewController()
            let list = UIScrollView()
            list.contentInsetAdjustmentBehavior = .never
            list.contentSize = CGSize(width: 160, height: 80)
            list.alwaysBounceVertical = true
            content.view = list
            content.modalPresentationStyle = .pageSheet
            let sheet = try #require(content.sheetPresentationController)
            sheet.detents = [.medium(), .large()]
            sheet.selectedDetentIdentifier = .medium
            root.present(content, animated: false)
            window.layoutIfNeeded()
            try body(root, content, sheet, list)
        }

        @Test func upwardScrollOverShortContentExpandsTheSheetFromItsMediumDetent() throws {
            try withSheet { root, content, sheet, list in
                let wrapper = try #require(sheet.presentedView as? _SheetWrapperView)
                wrapper.traitCollectionDidChange(wrapper.traitCollection)
                let initial = wrapper.frame.minY
                try #require(initial > 100)
                let drag = Pan(target: nil, action: nil)
                drag.send(.began, to: sheet, distance: -12)
                drag.send(.changed, to: sheet, distance: -60)
                #expect(abs(wrapper.frame.minY - (initial - 48)) < 1)
                #expect(list.contentOffset.y == 0)
                drag.send(.ended, to: sheet, distance: -60, speed: -1600)
                #expect(sheet.selectedDetentIdentifier == .large)
                #expect(root.presentedViewController === content)
                sheet.selectedDetentIdentifier = .init(rawValue: "removed")
                sheet._cycleDetent()
                #expect(sheet.selectedDetentIdentifier == .large)
                sheet._cycleDetent()
                #expect(sheet.selectedDetentIdentifier == .medium)
            }
        }

        @Test func shortDownwardPullReturnsToRestAndAFastFlickRequestsPermissionOnce() throws {
            try withSheet { root, content, sheet, _ in
                let confirmation = Confirmation()
                confirmation.allow = true
                sheet.delegate = confirmation
                let drag = Pan(target: nil, action: nil)
                drag.send(.began, to: sheet, distance: 6)
                drag.send(.changed, to: sheet, distance: 30)
                drag.send(.ended, to: sheet, distance: 30)
                #expect(confirmation.decisions == 1 && confirmation.attempts == 0)
                #expect(root.presentedViewController === content)
                let flick = Pan(target: nil, action: nil)
                flick.send(.began, to: sheet, distance: 4)
                flick.send(.ended, to: sheet, distance: 4, speed: 3800)
                content._transitionCoordinator?.completeTransition(true)
                #expect(confirmation.decisions == 2 && confirmation.attempts == 0)
                #expect(root.presentedViewController == nil)
            }
        }

        @Test func projectedDismissalWithoutPriorOverscrollStillHonorsAVeto() throws {
            try withSheet { root, content, sheet, _ in
                let confirmation = Confirmation()
                sheet.delegate = confirmation
                let flick = Pan(target: nil, action: nil)
                flick.send(.began, to: sheet, distance: 8)
                flick.send(.ended, to: sheet, distance: 8, speed: 3800)
                #expect(confirmation.decisions == 1)
                #expect(confirmation.attempts == 1)
                #expect(root.presentedViewController === content)
            }
        }

        @Test func recreatingAPresenterEffectBeforeAttachmentRestoresItsMask() {
            let presenter = UIView(frame: CGRect(x: 10, y: 20, width: 320, height: 720))
            let content = UIViewController()
            let sheet = UISheetPresentationController(presentedViewController: content, presenting: nil)
            let effect = _PresenterEffect(view: presenter)
            let geometry = sheet._geometry(in: presenter)
            let mask = presenter.layer.masksToBounds
            effect.set(progress: 0.6, geometry: geometry)
            #expect(presenter.layer.masksToBounds)
            #expect(presenter.layer.animationKeys()?.count == 2)
            effect.remove()
            #expect(presenter.layer.masksToBounds == mask)
            #expect((presenter.layer.animationKeys() ?? []).isEmpty)
        }
    }
}
