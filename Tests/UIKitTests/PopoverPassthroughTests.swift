import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct PopoverPassthroughTests {
        @MainActor private final class Editor: NSObject, UIPopoverControllerDelegate {
            var hasChanges = true
            var dismissals = 0

            func popoverControllerShouldDismissPopover(_ popoverController: UIPopoverController) -> Bool {
                !hasChanges
            }

            func popoverControllerDidDismissPopover(_ popoverController: UIPopoverController) {
                dismissals += 1
            }
        }

        @Test func outsideTapsRespectPassthroughViewsAndUnsavedChanges() throws {
            let root = UIViewController()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 380, height: 720))
            window.rootViewController = root
            window.isHidden = false
            defer {
                window.isHidden = true
                window.rootViewController = nil
            }
            window.layoutIfNeeded()
            let button = UIButton(frame: CGRect(x: 100, y: 200, width: 80, height: 44))
            root.view.addSubview(button)
            let content = UIViewController()
            content.preferredContentSize = CGSize(width: 220, height: 160)
            let popover = UIPopoverController(contentViewController: content)
            let editor = Editor()
            popover.delegate = editor
            popover.passthroughViews = [button]
            popover.present(from: button.bounds, in: button, permittedArrowDirections: .any, animated: false)
            window.layoutIfNeeded()
            let presentation = try #require(content.popoverPresentationController)
            #expect(presentation._passesThrough(button.center, in: root.view))
            #expect(!presentation._passesThrough(.zero, in: root.view))
            presentation._tappedOutside()
            #expect(popover.isPopoverVisible && !content.isBeingDismissed)
            #expect(editor.dismissals == 0)
            editor.hasChanges = false
            presentation._tappedOutside()
            content._transitionCoordinator?.completeTransition(true)
            #expect(root.presentedViewController == nil && !popover.isPopoverVisible)
            #expect(editor.dismissals == 1)
        }
    }
}
