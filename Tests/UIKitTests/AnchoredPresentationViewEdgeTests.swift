import Foundation
import QuartzCore
import Testing
@testable import UIKit
@testable import UIKitPlatform

@MainActor private final class SearchReloadGate: NSObject, UISearchDisplayDelegate {
    var queries: [String] = []
    var ended = 0
    func searchDisplayController(_ controller: UISearchDisplayController, shouldReloadTableForSearch searchString: String?) -> Bool {
        let term = searchString ?? ""
        queries.append(term)
        return term.count >= 2
    }
    func searchDisplayControllerDidEndSearch(_ controller: UISearchDisplayController) { ended += 1 }
}

extension SharedStateTests {
    @MainActor @Suite struct AnchoredPresentationViewEdgeTests {
        private func withRoot(_ body: (UIWindow, UIViewController) throws -> Void) rethrows {
            useTestFonts()
            let old = UIApplication._shared
            let app = old ?? UIApplication()
            let windows = app._windows
            let theme = UITheme.current
            let display = UIScreen.main._display
            UIApplication._shared = app
            UITheme.current = .material
            UIScreen.main._update(DisplayInfo(width: 2048, height: 2732, scale: 2))
            let window = UIWindow(frame: UIScreen.main.bounds)
            let root = UIViewController()
            defer {
                window.isHidden = true
                app._windows = windows
                UIApplication._shared = old
                UITheme.current = theme
                UIScreen.main._update(display)
            }
            window.rootViewController = root
            window.makeKeyAndVisible()
            window.layoutIfNeeded()
            try body(window, root)
        }

        private func descendants<T: UIView>(_ type: T.Type, of view: UIView) -> [T] {
            var result = [T]()
            if let match = view as? T { result.append(match) }
            for child in view.subviews { result.append(contentsOf: descendants(type, of: child)) }
            return result
        }

        @Test func legacySheetsResolveViewRectangleAndBarButtonAnchorsOnWideScreens() throws {
            try withRoot { window, root in
                let source = UIView(frame: CGRect(x: 120, y: 100, width: 120, height: 50))
                root.view.addSubview(source)
                let item = UIBarButtonItem(barButtonSystemItem: .add, target: nil, action: nil)
                let bar = UIToolbar(frame: CGRect(x: 0, y: 40, width: window.bounds.width, height: 48))
                bar.items = [item]
                root.view.addSubview(bar)
                bar.layoutIfNeeded()
                let rect = CGRect(x: 10, y: 5, width: 30, height: 20)
                for style in 0..<3 {
                    let sheet = UIActionSheet(title: "Discard changes?", delegate: nil,
                                              cancelButtonTitle: "Keep", destructiveButtonTitle: "Discard")
                    #expect(sheet.firstOtherButtonIndex == -1)
                    let blank = sheet.addButton(withTitle: nil)
                    #expect(sheet.buttonTitle(at: blank) == "" && sheet.firstOtherButtonIndex == blank)
                    switch style {
                    case 0: sheet.show(in: source)
                    case 1: sheet.show(from: rect, in: source, animated: false)
                    default: sheet.show(from: item, animated: false)
                    }
                    let alert = try #require(root.presentedViewController as? UIAlertController)
                    alert._transitionCoordinator?.completeTransition(true)
                    let popover = try #require(alert.popoverPresentationController)
                    if style == 2 {
                        #expect(popover.barButtonItem === item)
                    } else {
                        #expect(popover.sourceView === source)
                        #expect(popover.sourceRect == (style == 0 ? source.bounds : rect))
                    }
                    #expect(sheet.isVisible)
                    sheet.dismiss(withClickedButtonIndex: sheet.cancelButtonIndex, animated: false)
                    #expect(!sheet.isVisible && root.presentedViewController == nil)
                }
            }
        }

        @Test func themedAlertIgnoresTheDisabledActionAndDeliversAfterDismissal() throws {
            try withRoot { _, root in
                let prompt = UIAlertController(title: "Rename", message: "Choose a name", preferredStyle: .alert)
                prompt.addTextField { field in field.placeholder = "New title" }
                var handled: [String] = []
                let save = UIAlertAction(title: "Save", style: .default) { action in
                    #expect(root.presentedViewController == nil)
                    handled.append(action.title ?? "")
                }
                save.isEnabled = false
                prompt.addAction(save)
                prompt.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                prompt.preferredAction = save
                root.present(prompt, animated: false)
                prompt.view.layoutIfNeeded()
                let buttons = descendants(_AlertActionButton.self, of: prompt.view)
                let disabled = try #require(buttons.first { $0.action === save })
                disabled.sendActions(for: .touchUpInside)
                #expect(root.presentedViewController === prompt && handled.isEmpty)
                save.isEnabled = true
                prompt.view.layoutIfNeeded()
                let enabled = try #require(descendants(_AlertActionButton.self, of: prompt.view).first { $0.action === save })
                enabled.sendActions(for: .touchUpInside)
                prompt._transitionCoordinator?.completeTransition(true)
                #expect(handled == ["Save"])
                #expect(root.presentedViewController == nil)
            }
        }

        @Test func aSearchSessionUsesTheDelegateAndEndsFromCancelOrOutsideTap() throws {
            try withRoot { window, root in
                let bar = UISearchBar(frame: CGRect(x: 0, y: 50, width: window.bounds.width, height: 56))
                root.view.addSubview(bar)
                let gate = SearchReloadGate()
                let search = UISearchDisplayController(searchBar: bar, contentsController: root)
                search.delegate = gate
                defer { search.setActive(false, animated: false) }
                search.setActive(true, animated: true)
                for term in ["a", "ab"] {
                    bar.text = term
                    bar.searchTextField.sendActions(for: .editingChanged)
                }
                #expect(gate.queries == ["a", "ab"])
                #expect(!search.searchResultsTableView.isHidden)
                let cancel = try #require(descendants(UIButton.self, of: bar).first { $0.title(for: .normal) == "Cancel" })
                cancel.sendActions(for: .touchUpInside)
                #expect(!search.isActive && gate.ended == 1)
                #expect(search.searchResultsTableView.isHidden && bar.text == "")
                search.setActive(true, animated: false)
                window.layoutIfNeeded()
                ScrollTouchDriver(window: window).tap(CGPoint(x: 220, y: 280))
                #expect(gate.ended == 2 && !search.isActive)
            }
        }
    }
}

@MainActor private final class SheetInteraction: NSObject, UIViewControllerInteractiveTransitioning {
    var starts = 0
    func startInteractiveTransition(_ transitionContext: any UIViewControllerContextTransitioning) {
        starts += 1
        transitionContext.updateInteractiveTransition(0.25)
    }
}

extension SharedStateTests.AnchoredPresentationViewEdgeTests {
    @Test func anInteractorWithoutOptionalPreferencesDefersCompletionUntilCancellation() {
        let driver = SheetInteraction()
        let from = UIViewController()
        let to = UIViewController()
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 220, height: 460))
        let context = _TransitionContext(container: container, from: from, to: to, fromView: from.view,
                                         toView: to.view, animated: true, style: .custom, animator: nil, interactor: driver)
        var completed: [Bool] = []
        context._onComplete = { completed.append($0) }
        context._start()
        #expect(driver.starts == 1 && context.initiallyInteractive)
        #expect(context.percentComplete == 0.25 && context.isInteractive)
        #expect(context.completionVelocity == 1 && context.completionCurve == .easeInOut)
        let captured = context._runAnimatorRecording()
        #expect(captured.isEmpty && completed.isEmpty)
        context.cancelInteractiveTransition()
        context._interactionRunDidEnd()
        #expect(completed == [false] && context.transitionWasCancelled)
        context.completeTransition(true)
        #expect(completed == [false])
    }

    @Test func timingCanBeQueriedBeforeAPresentationHasAContainerOrContext() {
        let child = UIViewController()
        let presenter = UIViewController()
        let presentation = UIPresentationController(presentedViewController: child, presenting: presenter)
        let incoming = _BuiltInAnimator(controller: presentation, presenting: true)
        let outgoing = _BuiltInAnimator(controller: presentation, presenting: false)
        #expect(presentation.frameOfPresentedViewInContainerView == .zero)
        #expect(incoming.transitionDuration(using: nil) == presentation._transitionDuration(presenting: true))
        #expect(outgoing.transitionDuration(using: nil) == presentation._transitionDuration(presenting: false))
        let resize = _TransitionContext(sizeTransitionIn: UIWindow())
        #expect(incoming.transitionDuration(using: resize) == 0)
        let sheet = UISheetPresentationController(presentedViewController: child, presenting: presenter)
        let popover = UIPopoverPresentationController(presentedViewController: child, presenting: presenter)
        #expect(sheet.presentedView === child.view)
        #expect(popover.presentedView === child.view)
    }

    @Test func scrubbingFindsAnimationsInOtherWindowsOnlyOnce() throws {
        try withRoot { window, root in
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = Float(0)
            fade.toValue = Float(1)
            fade.duration = 2
            root.view.layer.add(fade, forKey: "opacity")
            let running = try #require(root.view.layer.animation(forKey: "opacity"))
            let matches = _ScrubbedAnimation.locate([running], in: [window.layer, window.layer])
            try #require(matches.count == 1)
            let animation = matches[0]
            #expect(animation.layer === root.view.layer)
            animation.hold(at: 0.25, total: 2)
            #expect(animation.animation.timeOffset == 0.5 && animation.animation.speed == 0)
            animation.end(cancelled: true)
            #expect(root.view.layer.animation(forKey: "opacity") == nil)
            #expect(root.view.layer.opacity == 0)
        }
    }
}
