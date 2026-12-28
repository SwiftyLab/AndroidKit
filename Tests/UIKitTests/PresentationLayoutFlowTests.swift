import Foundation
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct PresentationLayoutFlowTests {
        private final class Panel: UIPresentationController, @preconcurrency SelectorPerforming {
            var previousStyles: [UIUserInterfaceStyle] = []

            override var frameOfPresentedViewInContainerView: CGRect {
                super.frameOfPresentedViewInContainerView.insetBy(dx: 40, dy: 80)
            }

            func perform(_ selector: Selector, with object: Any?) {
                if let traits = object as? UITraitCollection { previousStyles.append(traits.userInterfaceStyle) }
            }
        }

        private final class Presenter: NSObject, UIViewControllerTransitioningDelegate, UIPopoverPresentationControllerDelegate,
                                       @preconcurrency SelectorPerforming {
            var actions: [String] = []
            var replacement: UIViewController?
            weak var prepared: UIPresentationController?

            func perform(_ selector: Selector, with object: Any?) {
                if object is UITraitCollection { actions.append(selector.name) }
            }
            func presentationController(forPresented presented: UIViewController, presenting: UIViewController?,
                                        source: UIViewController) -> UIPresentationController? {
                Panel(presentedViewController: presented, presenting: presenting)
            }
            func adaptivePresentationStyle(for controller: UIPresentationController,
                                           traitCollection: UITraitCollection) -> UIModalPresentationStyle {
                replacement == nil ? .none : .formSheet
            }
            func presentationController(_ controller: UIPresentationController,
                                        viewControllerForAdaptivePresentationStyle style: UIModalPresentationStyle) -> UIViewController? {
                style == .formSheet ? replacement : nil
            }
            func presentationController(_ presentationController: UIPresentationController,
                                        prepare adaptivePresentationController: UIPresentationController) {
                prepared = adaptivePresentationController
                (prepared as? UISheetPresentationController)?.prefersGrabberVisible = true
            }
        }

        private func host(_ root: UIViewController) -> UIWindow {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 540, height: 800))
            window.rootViewController = root
            window.isHidden = false
            window.layoutIfNeeded()
            return window
        }

        @Test func compactPresentationPreparesTheReplacementControllerBeforeDisplayingIt() throws {
            let root = UIViewController()
            let window = host(root)
            window.traitOverrides.horizontalSizeClass = .compact
            let menu = UIViewController()
            let replacement = UIViewController()
            let delegate = Presenter()
            delegate.replacement = replacement
            menu.modalPresentationStyle = .overFullScreen
            menu.presentationController?.delegate = delegate
            root.present(menu, animated: false)
            defer {
                root.dismiss(animated: false)
                window.isHidden = true
                window.rootViewController = nil
            }
            let sheet = try #require(delegate.prepared as? UISheetPresentationController)
            #expect(sheet.prefersGrabberVisible)
            #expect(sheet.presentedViewController === replacement)
            #expect(root.presentedViewController === replacement)
            #expect(replacement.view.window === window)
            #expect(menu.viewIfLoaded?.window == nil)
        }

        @Test func popoverArrowTracksItsAnchorAndOnlyTheSourceAcceptsTouchesThroughTheBackdrop() throws {
            let root = UIViewController()
            let window = host(root)
            let anchor = UIView(frame: CGRect(x: 245, y: 320, width: 50, height: 40))
            root.view.addSubview(anchor)
            let menu = UIViewController()
            menu.modalPresentationStyle = .popover
            menu.preferredContentSize = CGSize(width: 145, height: 120)
            let delegate = Presenter()
            let popover = try #require(menu.popoverPresentationController)
            popover.delegate = delegate
            popover.sourceView = anchor
            popover.sourceRect = anchor.bounds
            popover.passthroughViews = [anchor]
            root.present(menu, animated: false)
            defer {
                menu.dismiss(animated: false)
                window.isHidden = true
                window.rootViewController = nil
            }
            let container = try #require(popover.containerView)
            let shell = try #require(popover.presentedView as? _PopoverView)
            let point = container.convert(anchor.center, from: root.view)
            let directions: [UIPopoverArrowDirection] = [.up, .down, .left, .right]
            for direction in directions {
                popover.permittedArrowDirections = direction
                container.layoutIfNeeded()
                #expect(popover.arrowDirection == direction && shell.arrow.direction == direction)
                #expect(!shell.frame.contains(point))
                #expect(container.hitTest(point, with: nil) == nil)
                #expect(container.hitTest(CGPoint(x: 15, y: 35), with: nil) != nil)
                let arrow = shell.arrow
                let renderer = UIGraphicsImageRenderer(size: arrow.bounds.size)
                let rendered = renderer.image { _ in arrow.draw(arrow.bounds) }
                let empty = renderer.image { _ in }
                #expect(rendered.pngData() != empty.pngData())
            }
            popover.passthroughViews = []
            popover.permittedArrowDirections = []
            container.layoutIfNeeded()
            #expect(popover.arrowDirection == .up)
            #expect(container.hitTest(point, with: nil) != nil)
        }

        @Test func aCustomPresentationDeliversPreviousTraitsAndInterceptsOutsideTaps() throws {
            let root = UIViewController()
            root.overrideUserInterfaceStyle = .light
            let window = host(root)
            let shown = UIViewController()
            let presenter = Presenter()
            shown.transitioningDelegate = presenter
            shown.modalPresentationStyle = .custom
            root.present(shown, animated: false)
            defer {
                shown.dismiss(animated: false)
                window.isHidden = true
                window.rootViewController = nil
            }
            let panel = try #require(shown.activePresentationController as? Panel)
            let container = try #require(panel.containerView)
            #expect(shown.view.frame == container.bounds.insetBy(dx: 40, dy: 80))
            #expect(container.hitTest(CGPoint(x: 10, y: 10), with: nil) === container)
            #expect(container.hitTest(CGPoint(x: 120, y: 140), with: nil) === shown.view)
            panel.traitOverrides.userInterfaceStyle = .light
            _TraitChanges.visit(window, nil)
            var inherited: [UIUserInterfaceStyle] = []
            panel.registerForTraitChanges([UITraitUserInterfaceStyle.self], action: "style:")
            let target = panel.registerForTraitChanges([UITraitUserInterfaceStyle.self], target: presenter, action: "inherited:")
            panel.registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (owner: Panel, _: UITraitCollection) in
                inherited.append(owner.traitCollection.userInterfaceStyle)
            }
            panel.traitOverrides.userInterfaceStyle = .dark
            _TraitChanges.visit(window, nil)
            #expect(shown.traitCollection.userInterfaceStyle == .dark)
            panel.unregisterForTraitChanges(target)
            panel.traitOverrides.userInterfaceStyle = .light
            _TraitChanges.visit(window, nil)
            #expect(panel.previousStyles == [.light, .dark])
            #expect(inherited == [.dark, .light])
            #expect(presenter.actions == ["inherited:"])
        }

        @Test func coordinatorReportsInteractionBoundariesAndTheSelectedCompletionCurve() {
            let root = UIViewController()
            let window = host(root)
            defer { window.isHidden = true; window.rootViewController = nil }
            let rotation = _TransitionContext(sizeTransitionIn: window)
            #expect(!rotation.isInterruptible && rotation.transitionDuration == 0)
            #expect(rotation.completionVelocity == 1 && rotation.completionCurve == .easeInOut)
            #expect(rotation.initialFrame(for: root) == .zero && rotation.finalFrame(for: root) == .zero)

            let next = UIViewController()
            let driver = UIPercentDrivenInteractiveTransition()
            driver.completionSpeed = 0.7
            driver.completionCurve = .linear
            let transition = _TransitionContext(container: window, from: root, to: next, fromView: root.view,
                                                toView: next.view, animated: true, style: .custom,
                                                animator: nil, interactor: driver)
            var changes: [Bool] = []
            var cancelled: [Bool] = []
            transition.notifyWhenInteractionEnds { changes.append($0.isInteractive) }
            transition.animate(alongsideTransition: nil) { cancelled.append($0.isCancelled) }
            transition.pauseInteractiveTransition()
            transition.pauseInteractiveTransition()
            transition.updateInteractiveTransition(1.5)
            #expect(transition.percentComplete == 1)
            #expect(transition.completionVelocity == 0.7 && transition.completionCurve == .linear)
            transition.cancelInteractiveTransition()
            transition.completeTransition(false)
            transition.completeTransition(true)
            #expect(changes == [true, false] && cancelled == [true])
            #expect(!transition.animate(alongsideTransition: nil))
        }

        private func settleFlip() async {
            // Both halves schedule their own completion, including a main-queue callback for unrendered layers.
            let start = CACurrentMediaTime()
            for step in 1...4 {
                CALayer._advanceAnimations(to: start + Double(step))
                CATransaction._runCompletions()
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
        }

        @Test func aHorizontalFlipRestoresBothTransformsAndThePresentersPosition() async {
            let root = UIViewController()
            let window = host(root)
            defer { window.isHidden = true; window.rootViewController = nil }
            let next = UIViewController()
            next.modalPresentationStyle = .fullScreen
            next.modalTransitionStyle = .flipHorizontal
            let original = root.view.frame
            var events: [String] = []
            root.present(next, animated: true) { events.append("shown") }
            await settleFlip()
            #expect(events == ["shown"])
            #expect(root.view.transform == .identity && next.view.transform == .identity)
            #expect(next.view.window === window)
            next.dismiss(animated: true) { events.append("dismissed") }
            await settleFlip()
            #expect(events == ["shown", "dismissed"])
            #expect(root.view.transform == .identity && next.view.transform == .identity)
            #expect(root.view.window === window && root.view.frame == original)
            #expect(root.presentedViewController == nil)
        }
    }
}

extension SharedStateTests.PresentationLayoutFlowTests {
    private final class Gate: NSObject, UINavigationBarDelegate {
        var accepted = [String]()
        func navigationBar(_ navigationBar: UINavigationBar, shouldPush item: UINavigationItem) -> Bool {
            item.title != "Locked"
        }
        func navigationBar(_ navigationBar: UINavigationBar, didPush item: UINavigationItem) {
            accepted.append(item.title ?? "")
        }
    }

    @Test func aRejectedPushPreservesTheTopItemAndAnAcceptedPushMergesBarAttributes() throws {
        let root = UIViewController()
        let window = host(root)
        defer { window.isHidden = true }
        let bar = UINavigationBar(frame: CGRect(x: 0, y: 0, width: 500, height: 132))
        root.view.addSubview(bar)
        let delegate = Gate()
        bar.delegate = delegate
        bar.prefersLargeTitles = true
        let style = UINavigationBarAppearance()
        style.largeTitleTextAttributes = [.foregroundColor: UIColor.green]
        style.largeSubtitleTextAttributes = [.foregroundColor: UIColor.blue]
        style.subtitleTextAttributes = [.foregroundColor: UIColor.red]
        style.backButtonAppearance.normal.titleTextAttributes = [.font: UIFont.systemFont(ofSize: 14)]
        bar.standardAppearance = style
        bar.scrollEdgeAppearance = style
        let first = UINavigationItem(title: "Files")
        let back = UIBarButtonItem(title: "All", style: .plain, target: nil, action: nil)
        back.setTitleTextAttributes([.font: UIFont.systemFont(ofSize: 19)], for: .normal)
        first.backBarButtonItem = back
        bar.pushItem(first, animated: false)
        bar.pushItem(UINavigationItem(title: "Locked"), animated: false)
        #expect(bar.topItem === first)
        let second = UINavigationItem(title: "Drafts")
        second.largeTitleDisplayMode = .always
        second.subtitle = "Today"
        second.largeSubtitle = "All dates"
        bar.pushItem(second, animated: false)
        bar.layoutIfNeeded()
        #expect(delegate.accepted == ["Files", "Drafts"])
        let content = try #require(bar._content)
        func color(_ label: UILabel?) -> UIColor? {
            label?.attributedText?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor
        }
        #expect(color(content.largeTitleLabel) == .green)
        #expect(color(content.subtitleLabel) == .red)
        #expect(color(content.largeSubtitleLabel) == .blue)
        let font = try #require(content.backButton?._titleAttributes[.font] as? UIFont)
        #expect(font.pointSize == 19)
    }

    @Test func animatedReplacementOnlyDetachesTheRemovedToolbarItems() async {
        let root = UIViewController()
        let window = host(root)
        defer { window.isHidden = true }
        let bar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 400, height: 48))
        root.view.addSubview(bar)
        let controls = (0..<3).map { _ in UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 30)) }
        let items = controls.map { UIBarButtonItem(customView: $0) }
        bar.items = [items[0], items[1]]
        bar.layoutIfNeeded()
        bar.setItems([items[1], items[2]], animated: true)
        await settleFlip()
        #expect(controls[0].superview == nil && items[0]._host == nil)
        for i in 1...2 {
            #expect(controls[i].isDescendant(of: bar) && controls[i].alpha == 1)
            #expect(items[i]._host === bar)
        }
    }
}
