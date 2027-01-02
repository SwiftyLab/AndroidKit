import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct PresentationCallbackFlowTests {
        @Test func zoomFindsTheLoadedDestinationWhenTheCoordinatorHasNoExplicitView() async {
            useTestFonts()
            let source = UIViewController()
            let detail = UIViewController()
            detail.view.layer.cornerRadius = 6
            let container = UIView(frame: CGRect(x: 0, y: 0, width: 360, height: 640))
            let owner = _ZoomTransitioning(transition: .zoom(sourceViewProvider: { _ in nil }), zoomed: detail)
            let animator = _ZoomAnimator(owner: owner, presenting: true)
            let context = _TransitionContext(container: container, from: source, to: detail, fromView: nil, toView: nil,
                                             animated: true, style: .custom, animator: animator, interactor: nil)
            let animations = UIView.areAnimationsEnabled
            UIView.setAnimationsEnabled(false)
            defer { UIView.setAnimationsEnabled(animations) }
            animator.animateTransition(using: context)
            // Disabled animations still deliver their completion on the next main queue turn.
            await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
            #expect(context._isFinished && !context.transitionWasCancelled)
            #expect(detail.view.superview === container && container.subviews.count == 1)
            #expect(detail.view.frame == container.bounds && detail.view.transform == .identity)
            #expect(detail.view.alpha == 1 && detail.view.layer.cornerRadius == 6)
        }

        private final class Root: UIViewController {
            override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
                action == Selector("closeReview:")
            }
        }

        private final class FullPage: UIViewController {
            override var presentationController: UIPresentationController? { nil }
            override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool { false }
        }

        @Test func aPresentedControllerWithoutPresentationMetadataUsesItsModalStyleForSystemBars() {
            useTestFonts()
            let root = Root()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 420, height: 800))
            window.rootViewController = root
            window.isHidden = false
            defer { root.dismiss(animated: false); window.isHidden = true; window.rootViewController = nil }
            let page = FullPage()
            page.modalPresentationStyle = .overFullScreen
            root.present(page, animated: false)
            #expect(_SystemBars.appearanceController(in: window) === page)
            #expect(page.targetViewController(forAction: Selector("closeReview:"), sender: nil) === root)
            #expect(page.targetViewController(forAction: Selector("show:sender:"), sender: nil) == nil)
            page.dismiss(animated: false)
            #expect(_SystemBars.appearanceController(in: window) === root)
            #expect(page.targetViewController(forAction: Selector("closeReview:"), sender: nil) == nil)
        }

        private final class Arrow: UIPopoverBackgroundView {
            override class func arrowBase() -> CGFloat { 20 }
            override class func arrowHeight() -> CGFloat { 12 }
            override class func contentViewInsets() -> UIEdgeInsets { .zero }
        }

        @Test func customPopoverBackgroundsReceiveTheAllowedArrowAndACenteredOffset() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1024, height: 768))
            window.traitOverrides.horizontalSizeClass = .regular
            let root = UIViewController()
            window.rootViewController = root
            window.isHidden = false
            defer { window.isHidden = true; window.rootViewController = nil }
            window.layoutIfNeeded()
            func background(in view: UIView) -> Arrow? {
                if let background = view as? Arrow { return background }
                for child in view.subviews {
                    if let match = background(in: child) { return match }
                }
                return nil
            }
            for direction: UIPopoverArrowDirection in [.down, .left, .right] {
                let details = UIViewController()
                details.preferredContentSize = CGSize(width: 160, height: 90)
                let popover = UIPopoverController(contentViewController: details)
                popover.backgroundViewClass = Arrow.self
                popover.present(from: CGRect(x: 502, y: 374, width: 20, height: 20), in: root.view,
                                permittedArrowDirections: direction, animated: false)
                defer { popover.dismiss(animated: false) }
                window.layoutIfNeeded()
                let shape = try #require(background(in: window))
                #expect(shape.arrowDirection == direction && popover.arrowDirection == direction)
                #expect(abs(shape.arrowOffset) <= 1)
            }
        }
    }
}
