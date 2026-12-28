import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct RoutingControllerPathTests {
        private final class Library: UIViewController {
            var unwinds = 0
            override func canPerformUnwindSegueAction(_ action: Selector, from source: UIViewController, sender: Any?) -> Bool {
                action == Selector("returnToLibrary:")
            }
            override func segueForUnwinding(to destination: UIViewController, from source: UIViewController,
                                             identifier: String?) -> UIStoryboardSegue? {
                unwinds += 1
                return nil
            }
        }

        private func withWindow(_ test: (UIWindow) throws -> Void) rethrows {
            useTestFonts()
            let previous = UIApplication._shared
            let animated = UIView.areAnimationsEnabled
            UIApplication._shared = UIApplication()
            UIView.setAnimationsEnabled(false)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 768, height: 900))
            defer {
                window.rootViewController?.dismiss(animated: false)
                window.isHidden = true
                window.rootViewController = nil
                UIView.setAnimationsEnabled(animated)
                UIApplication._shared = previous
            }
            try test(window)
        }

        @Test func unwindingToASiblingTabResolvesAnUnnamedRouteAfterAnUnknownAction() {
            withWindow { window in
                let root = UITabBarController()
                let library = Library()
                let source = UIViewController()
                let editing = UINavigationController(rootViewController: source)
                root.viewControllers = [library, editing]
                root.selectedViewController = editing
                window.rootViewController = root
                window.isHidden = false
                window.layoutIfNeeded()
                source._performUnwind(identifier: nil, action: Selector("unknown:"), sender: nil)
                #expect(library.unwinds == 0 && root.selectedViewController === editing)
                source._performUnwind(identifier: nil, action: Selector("returnToLibrary:"), sender: nil)
                #expect(library.unwinds == 1)
                #expect(root.selectedViewController === library)
                #expect(editing.topViewController === source)
            }
        }

        @Test func aPopoverSegueWithoutASenderAnchorsToThePresentingView() throws {
            try withWindow { window in
                let root = UIViewController()
                window.rootViewController = root
                window.traitOverrides.horizontalSizeClass = .regular
                window.isHidden = false
                window.layoutIfNeeded()
                let details = UIViewController()
                details.preferredContentSize = CGSize(width: 160, height: 240)
                let segue = UIStoryboardPopoverSegue(identifier: nil, source: root, destination: details)
                segue.perform()
                #expect(root.presentedViewController == nil)
                segue._kind = .popover
                segue.perform()
                details._transitionCoordinator?.completeTransition(true)
                let popover = try #require(details.popoverPresentationController)
                #expect(root.presentedViewController === details)
                #expect(popover.sourceView === root.view)
                #expect(popover.sourceRect == root.view.bounds)
                #expect(segue.popoverController.isPopoverVisible)
                segue.popoverController.dismiss(animated: false)
                #expect(root.presentedViewController == nil)
            }
        }

        @Test func anOptInExtendsContentUnderBothOpaqueBars() {
            withWindow { window in
                let child = UIViewController()
                let nav = UINavigationController(rootViewController: child)
                child.edgesForExtendedLayout = .all
                nav.navigationBar.isTranslucent = false
                nav.toolbar.isTranslucent = false
                nav.setToolbarHidden(false, animated: false)
                window.rootViewController = nav
                window.isHidden = false
                window.layoutIfNeeded()
                nav.view.layoutIfNeeded()
                let inset = child.view.frame
                child.extendedLayoutIncludesOpaqueBars = true
                nav.view.setNeedsLayout()
                nav.view.layoutIfNeeded()
                #expect(child.view.frame.minY < inset.minY)
                #expect(child.view.frame.maxY > inset.maxY)
                #expect(child.view.frame.height == nav.view.bounds.height)
            }
        }
    }
}
