import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct AdaptivePresentationContentBoundaryTests {
        private func withHost(_ root: UIViewController, perform: (UIWindow) throws -> Void) rethrows {
            useTestFonts()
            let saved = UIApplication._shared
            let animations = UIView.areAnimationsEnabled
            UIApplication._shared = UIApplication()
            UIView.setAnimationsEnabled(false)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
            window.traitOverrides.horizontalSizeClass = .compact
            window.rootViewController = root
            window.makeKeyAndVisible()
            defer {
                root.dismiss(animated: false)
                window.isHidden = true
                window.rootViewController = nil
                UIView.setAnimationsEnabled(animations)
                UIApplication._shared = saved
            }
            try perform(window)
        }

        @Test func removingTheActiveOverflowTabReturnsItsNavigationStackAndSelectsTheFirstTab() {
            let tabs = UITabBarController()
            withHost(tabs) { window in
                let visible = (0..<5).map { index in
                    let screen = UIViewController()
                    screen.title = "Route \(index)"
                    return screen
                }
                let origin = UIViewController()
                let route = UIViewController()
                let overflow = UINavigationController(rootViewController: origin)
                overflow.pushViewController(route, animated: false)
                tabs.setViewControllers(visible + [overflow], animated: false)
                tabs.selectedViewController = overflow
                window.layoutIfNeeded()
                #expect(tabs.selectedViewController === overflow)
                #expect(tabs.moreNavigationController.topViewController === route)
                tabs.setViewControllers(visible, animated: false)
                window.layoutIfNeeded()
                #expect(overflow.viewControllers == [origin, route])
                #expect(overflow.parent == nil)
                #expect(tabs.selectedIndex == 0 && tabs.selectedViewController === visible.first)
                #expect(visible[0].view.window === window)
                overflow.loadViewIfNeeded()
                let geometry = overflow._barGeometry(for: visible[0])
                #expect(geometry.height > 0)
            }
        }

        private final class YieldingPresentation: UIPresentationController {
            var released = false
            override var presentedView: UIView? { released ? nil : super.presentedView }
        }

        private final class Presenter: NSObject, UIViewControllerTransitioningDelegate {
            var controller: YieldingPresentation?
            func presentationController(forPresented presented: UIViewController, presenting: UIViewController?,
                                        source: UIViewController) -> UIPresentationController? {
                let created = YieldingPresentation(presentedViewController: presented, presenting: presenting)
                controller = created
                return created
            }
        }

        @Test func dismissalCompletesWhenThePresentationControllerRetiresItsViewEarly() throws {
            let root = UIViewController()
            try withHost(root) { window in
                let presenter = Presenter()
                let detail = UIViewController()
                detail.modalPresentationStyle = .custom
                detail.transitioningDelegate = presenter
                root.present(detail, animated: false)
                let presentation = try #require(presenter.controller)
                #expect(detail.view.window === window)
                detail.view.removeFromSuperview()
                presentation.released = true
                var count = 0
                detail.dismiss(animated: false) { count += 1 }
                #expect(count == 1)
                #expect(root.presentedViewController == nil && detail.presentingViewController == nil)
                #expect(root.view.window === window)
            }
        }

        private final class FontSelection: NSObject, UITextFormattingCoordinatorDelegate, UITextFormattingViewController.Delegate {
            var chosen: UIFont?
            func updateTextAttributes(conversionHandler: ([NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any]) {
                chosen = conversionHandler([:])[.font] as? UIFont
            }
            func textFormattingViewController(_ panel: UITextFormattingViewController,
                                              didChangeValue change: UITextFormattingViewController.ChangeValue) {
                if case .font(let font) = change { chosen = font }
            }
        }

        @Test func fontPanelAndFormattingDelegateSupplyTheSystemSizeForAnUnstyledSelection() throws {
            let panel = UITextFormattingViewController()
            let receiver = FontSelection()
            panel.delegate = receiver
            try withHost(panel) { _ in
                @MainActor func findButton(_ view: UIView) -> UIButton? {
                    if let button = view as? UIButton, button.accessibilityLabel == "Font" { return button }
                    for subview in view.subviews {
                        if let button = findButton(subview) { return button }
                    }
                    return nil
                }
                let button = try #require(findButton(panel.view))
                button.sendActions(for: .touchUpInside)
                panel._transitionCoordinator?.completeTransition(true)
                let picker = try #require(panel.presentedViewController as? UIFontPickerViewController)
                picker.selectedFontDescriptor = UIFont.systemFont(ofSize: 30).fontDescriptor
                picker.delegate?.fontPickerViewControllerDidPickFont(picker)
                panel._transitionCoordinator?.completeTransition(true)
                #expect(receiver.chosen?.pointSize == UIFont.systemFontSize)
                let coordinator = UITextFormattingCoordinator()
                coordinator.delegate = receiver
                receiver.chosen = nil
                coordinator.fontPickerViewControllerDidPickFont(picker)
                #expect(receiver.chosen?.pointSize == UIFont.systemFontSize)
                UITextFormattingCoordinator.toggleFontPanel(NSObject())
                panel._transitionCoordinator?.completeTransition(true)
                #expect(UITextFormattingCoordinator.isFontPanelVisible)
                UITextFormattingCoordinator.toggleFontPanel(NSObject())
                panel._transitionCoordinator?.completeTransition(true)
                #expect(!UITextFormattingCoordinator.isFontPanelVisible)
                let preserved = UIFont.systemFont(ofSize: 18)._with(.traitVertical, true)
                #expect(preserved.pointSize == 18)
                #expect(!preserved.fontDescriptor.symbolicTraits.contains(.traitVertical))
            }
        }

        @Test func orphanWheelRecalculatesItsCenterAndIgnoresAnAlreadyCenteredTap() throws {
            try withHost(UIViewController()) { window in
                var picker: UIPickerView? = UIPickerView()
                let wheel = _PickerWheel(picker: try #require(picker), component: 0)
                wheel.rowCount = 3
                picker = nil
                wheel.frame = CGRect(x: 0, y: 0, width: 160, height: 160)
                window.addSubview(wheel)
                wheel.layoutIfNeeded()
                #expect(wheel.picker == nil && wheel.centeredRow == 0)
                let initial = wheel.contentOffset
                let tap = try #require(wheel.gestureRecognizers?.compactMap { $0 as? UITapGestureRecognizer }.first)
                let touch = UITouch(id: 21)
                touch.view = wheel
                touch.window = window
                touch._location = wheel.convert(CGPoint(x: wheel.bounds.midX, y: wheel.bounds.midY), to: window)
                tap._lastTouches = [touch]
                tap.state = .ended
                #expect(wheel.contentOffset == initial)
            }
        }

        @Test func themeColorReplacementRejectsAnIncompletePalette() {
            let colors = UITheme.material.colors
            let incomplete = colors._withEach { $0.removeAll() }
            #expect(incomplete == colors)
        }
    }
}
