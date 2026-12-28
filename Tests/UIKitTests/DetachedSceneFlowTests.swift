import Dispatch
import Foundation
import QuartzCore
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct DetachedSceneFlowTests {
        private final class TabPage: UIViewController {
            override var tab: UITab? { nil }
        }

        @Test func selectionRecoversFromATemporarilyClearedBarUsingTheLoadedController() throws {
            useTestFonts()
            let root = UITabBarController()
            let first = UITab(title: "Map", image: nil, identifier: "map") { _ in TabPage() }
            let second = UITab(title: "Saved", image: nil, identifier: "saved") { _ in TabPage() }
            root.tabs = [first, second]
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 780))
            window.rootViewController = root
            window.isHidden = false
            defer { window.isHidden = true; window.rootViewController = nil }
            window.layoutIfNeeded()
            root.tabBar.setItems(nil, animated: false)
            #expect(!first.hasVisiblePlacement && !second.hasVisiblePlacement)
            root._refreshTabBarItems()
            let restored = try #require(root.tabBar.items?.last)
            #expect(restored.title == "Saved" && first.hasVisiblePlacement && second.hasVisiblePlacement)
            root.tabBar(root.tabBar, didSelect: restored)
            #expect(root.selectedTab === second)
            #expect(root.selectedViewController === second._loadedViewController)
            root.tabs = []
            root._refreshTabBarItems()
            #expect(root.selectedTab == nil && root.tabBar.items?.isEmpty != false)
        }

        @Test func anInteractiveTransitionCanLocateAndCancelAnAnimationBeforeAppStartup() throws {
            let previous = UIApplication._shared
            UIApplication._shared = nil
            defer { UIApplication._shared = previous }
            let parent = CALayer(), child = CALayer()
            parent.addSublayer(child)
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.duration = 2
            fade.fromValue = Float(0.25)
            fade.toValue = Float(1)
            child.add(fade, forKey: "opacity")
            let running = try #require(child.animation(forKey: "opacity"))
            let located = _ScrubbedAnimation.locate([running], in: [parent, child])
            try #require(located.count == 1)
            let animation = located[0]
            #expect(animation.layer === child && animation.key == "opacity")
            animation.hold(at: 0.25, total: 2)
            #expect(animation.animation.speed == 0 && animation.animation.timeOffset == 0.5)
            animation.end(cancelled: true)
            #expect(child.opacity == 0.25 && child.animation(forKey: "opacity") == nil)
        }

        private final class Dismissal: NSObject, UIViewControllerTransitioningDelegate, UIViewControllerAnimatedTransitioning {
            var detached = false
            func animationController(forDismissed dismissed: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? { self }
            func transitionDuration(using transitionContext: (any UIViewControllerContextTransitioning)?) -> TimeInterval { 0.25 }
            func animateTransition(using context: any UIViewControllerContextTransitioning) {
                if let presenter = context.view(forKey: .to) {
                    presenter.removeFromSuperview()
                    detached = true
                }
                context.completeTransition(true)
            }
        }

        @Test func finishingACustomDismissalRestoresTheNestedPresentationContextAtItsOriginalIndex() throws {
            useTestFonts()
            let previous = UIApplication._shared
            let animations = UIView.areAnimationsEnabled
            UIApplication._shared = UIApplication()
            UIView.setAnimationsEnabled(true)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 780))
            let root = UIViewController()
            window.rootViewController = root
            window.isHidden = false
            defer {
                window.isHidden = true
                window.rootViewController = nil
                UIView.setAnimationsEnabled(animations)
                UIApplication._shared = previous
            }
            let child = UIViewController()
            child.definesPresentationContext = true
            root.addChild(child)
            let original = CGRect(x: 15, y: 40, width: 300, height: 360)
            child.view.frame = original
            root.view.addSubview(child.view)
            child.didMove(toParent: root)
            let sibling = UIView()
            root.view.addSubview(sibling)
            window.layoutIfNeeded()
            let destination = UIViewController()
            destination.modalPresentationStyle = .currentContext
            let animator = Dismissal()
            destination.transitioningDelegate = animator
            child.present(destination, animated: false)
            try #require(child.presentedViewController === destination && child.view.superview == nil)
            destination.dismiss(animated: true)
            #expect(animator.detached)
            #expect(child.presentedViewController == nil)
            #expect(child.view.superview === root.view && child.view.frame == original)
            #expect(root.view.subviews.last === sibling)
        }

        private final class Draft: UIDocument, @unchecked Sendable {
            var revisions: [Int] = []
            override func autosave(completionHandler: (@Sendable (Bool) -> Void)? = nil) {
                if let revision = changeCountToken(for: .forOverwriting) as? Int { revisions.append(revision) }
                completionHandler?(true)
            }
        }

        @Test func successiveEditsCancelTheOlderAutosaveAndDeliverOnlyTheLatestRevision() throws {
            let draft = Draft()
            // Drive the pending work item synchronously without waiting for the platform's autosave timer.
            func pending() throws -> DispatchWorkItem {
                let value = Mirror(reflecting: draft).superclassMirror?.descendant("_autosaveItem")
                return try #require(value as? DispatchWorkItem)
            }
            draft.updateChangeCount(.done)
            let first = try pending()
            defer { first.cancel() }
            draft.updateChangeCount(.redone)
            let latest = try pending()
            defer { latest.cancel() }
            #expect(first.isCancelled && !latest.isCancelled)
            first.perform()
            #expect(draft.revisions.isEmpty)
            latest.perform()
            #expect(draft.revisions == [2])
        }
    }
}
