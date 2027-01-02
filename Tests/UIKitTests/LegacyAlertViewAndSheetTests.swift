import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct LegacyAlertViewAndSheetTests {
        @MainActor private final class Log: NSObject, UIAlertViewDelegate, UIActionSheetDelegate {
            var dismissals: [Int] = []
            var clicks: [Int] = []
            func alertViewShouldEnableFirstOtherButton(_ alertView: UIAlertView) -> Bool {
                alertView.textField(at: 0)?.text?.isEmpty == false && alertView.textField(at: 1)?.text?.isEmpty == false
            }
            func alertView(_ alertView: UIAlertView, didDismissWithButtonIndex index: Int) { dismissals.append(index) }
            func alertView(_ alertView: UIAlertView, clickedButtonAt index: Int) { clicks.append(index) }
            func actionSheet(_ actionSheet: UIActionSheet, clickedButtonAt index: Int) { clicks.append(index) }
        }

        private func withPresenter(_ test: (UIViewController) throws -> Void) rethrows {
            useTestFonts()
            let old = UIApplication._shared
            UIApplication._shared = UIApplication()
            let root = UIViewController()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 680))
            window.rootViewController = root
            window.makeKeyAndVisible()
            defer {
                root.dismiss(animated: false)
                window.isHidden = true
                window.rootViewController = nil
                UIApplication._shared = old
            }
            window.layoutIfNeeded()
            try test(root)
        }

        private func buttons(_ view: UIView) -> [_AlertActionButton] {
            view.subviews.compactMap { $0 as? _AlertActionButton } + view.subviews.flatMap { buttons($0) }
        }

        @Test func changesToBothFieldsEnableTheFirstActionAndDismissalReportsItsIndex() throws {
            try withPresenter { root in
                let delegate = Log()
                let form = UIAlertView(title: nil, message: "Enter both values", delegate: delegate, cancelButtonTitle: "Close")
                let submit = form.addButton(withTitle: "Continue")
                form.alertViewStyle = .loginAndPasswordInput
                let name = try #require(form.textField(at: 0))
                let secret = try #require(form.textField(at: 1))
                #expect(!name.isSecureTextEntry && secret.isSecureTextEntry)
                form.show()
                let alert = try #require(root.presentedViewController as? UIAlertController)
                alert._transitionCoordinator?.completeTransition(true)
                let action = try #require(alert.actions.first { $0.title == "Continue" })
                #expect(!action.isEnabled)
                name.text = "Sample"
                name.sendActions(for: .editingChanged)
                #expect(!action.isEnabled)
                secret.text = "Test"
                secret.sendActions(for: .editingChanged)
                #expect(action.isEnabled)
                alert.view.layoutIfNeeded()
                let button = try #require(buttons(alert.view).first { $0.action === action })
                let background = button.backgroundColor
                button.isHighlighted = true
                #expect(button.backgroundColor != background)
                button.isHighlighted = false
                #expect(button.backgroundColor == background)
                button.sendActions(for: .touchUpInside)
                alert._transitionCoordinator?.completeTransition(true)
                #expect(delegate.clicks == [submit] && delegate.dismissals == [submit])
                #expect(!form.isVisible)
                let prompt = UIAlertView(title: "Unlock", message: nil, delegate: delegate, cancelButtonTitle: "Back")
                prompt.alertViewStyle = .secureTextInput
                #expect(prompt.textField(at: 0)?.isSecureTextEntry == true && prompt.textField(at: 1) == nil)
                prompt.show()
                root.presentedViewController?._transitionCoordinator?.completeTransition(true)
                prompt.dismiss(withClickedButtonIndex: prompt.cancelButtonIndex, animated: false)
                #expect(delegate.dismissals == [submit, prompt.cancelButtonIndex])
                #expect(delegate.clicks == [submit])
            }
        }

        @Test func sheetActionsRetainTheirOriginalIndicesAcrossAnchorChanges() throws {
            try withPresenter { root in
                let delegate = Log()
                let sheet = UIActionSheet(title: nil, delegate: delegate, cancelButtonTitle: "Cancel",
                                          destructiveButtonTitle: "Remove", otherButtonTitles: "Save")
                let rect = CGRect(x: 25, y: 100, width: 40, height: 40)
                let item = UIBarButtonItem(title: "Edit", style: .plain, target: nil, action: nil)
                for origin in 0..<3 {
                    switch origin {
                    case 0: sheet.show(from: rect, in: root.view, animated: false)
                    case 1: sheet.show(from: item, animated: false)
                    default: sheet.show(in: root.view)
                    }
                    let presentation = try #require(root.presentedViewController as? UIAlertController)
                    presentation._transitionCoordinator?.completeTransition(true)
                    let save = try #require(presentation.actions.first { $0.title == "Save" })
                    presentation._perform(save)
                    presentation._transitionCoordinator?.completeTransition(true)
                    #expect(delegate.clicks.count == origin + 1)
                    #expect(delegate.clicks.last == sheet.firstOtherButtonIndex)
                    #expect(!sheet.isVisible)
                }
            }
        }
    }
}
