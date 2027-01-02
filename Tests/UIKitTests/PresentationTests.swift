import Testing
import Foundation
import UIKitPlatform
@testable import UIKit

/// A controller that logs its appearance calls.
@MainActor private final class Logged: UIViewController {
    let name: String
    var log: [String]
    let record: (String) -> Void
    init(_ name: String, record: @escaping (String) -> Void) {
        self.name = name
        self.log = []
        self.record = record
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); record("\(name).willAppear") }
    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); record("\(name).didAppear") }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); record("\(name).willDisappear") }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); record("\(name).didDisappear") }
}

@MainActor private final class Delegate: NSObject, UIAdaptivePresentationControllerDelegate, UISheetPresentationControllerDelegate,
    UIPopoverPresentationControllerDelegate {
    var log: [String] = []
    var allowDismiss = true
    var adaptive: UIModalPresentationStyle?
    func presentationControllerShouldDismiss(_ presentationController: UIPresentationController) -> Bool {
        log.append("should")
        return allowDismiss
    }
    func presentationControllerWillDismiss(_ presentationController: UIPresentationController) { log.append("will") }
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { log.append("did") }
    func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) { log.append("attempt") }
    func sheetPresentationControllerDidChangeSelectedDetentIdentifier(_ sheetPresentationController: UISheetPresentationController) {
        log.append("detent:\(sheetPresentationController.selectedDetentIdentifier?.rawValue ?? "nil")")
    }
    func adaptivePresentationStyle(for controller: UIPresentationController, traitCollection: UITraitCollection) -> UIModalPresentationStyle {
        adaptive ?? .none
    }
}

/// A fade, for custom transitions.
@MainActor private final class Fade: NSObject, UIViewControllerAnimatedTransitioning, UIViewControllerTransitioningDelegate,
    UINavigationControllerDelegate {
    var interactive: UIPercentDrivenInteractiveTransition?
    var ended: [Bool] = []
    func transitionDuration(using transitionContext: (any UIViewControllerContextTransitioning)?) -> TimeInterval { 0.2 }
    func animateTransition(using ctx: any UIViewControllerContextTransitioning) {
        let to = ctx.view(forKey: .to)
        let from = ctx.view(forKey: .from)
        if let to {
            ctx.containerView.addSubview(to)
            if let vc = ctx.viewController(forKey: .to) { to.frame = ctx.finalFrame(for: vc) }
            to.alpha = 0
        }
        UIView.animate(withDuration: 0.2, animations: {
            to?.alpha = 1
            from?.alpha = 0
        }, completion: { _ in ctx.completeTransition(!ctx.transitionWasCancelled) })
    }
    func animationEnded(_ transitionCompleted: Bool) { ended.append(transitionCompleted) }
    func animationController(forPresented presented: UIViewController, presenting: UIViewController, source: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? { self }
    func animationController(forDismissed dismissed: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? { self }
    func interactionControllerForDismissal(using animator: any UIViewControllerAnimatedTransitioning) -> (any UIViewControllerInteractiveTransitioning)? { interactive }
    func navigationController(_ navigationController: UINavigationController, animationControllerFor operation: UINavigationController.Operation,
                              from fromVC: UIViewController, to toVC: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? { self }
    func navigationController(_ navigationController: UINavigationController,
                              interactionControllerFor animationController: any UIViewControllerAnimatedTransitioning) -> (any UIViewControllerInteractiveTransitioning)? { interactive }
}

/// A presentation controller that puts the presented view in the bottom quarter.
@MainActor private final class Quarter: UIPresentationController {
    var began = 0
    override var frameOfPresentedViewInContainerView: CGRect {
        guard let b = containerView?.bounds else { return .zero }
        return CGRect(x: 0, y: b.height * 0.75, width: b.width, height: b.height * 0.25)
    }
    override func presentationTransitionWillBegin() { began += 1 }
}

@MainActor private final class QuarterDelegate: NSObject, UIViewControllerTransitioningDelegate {
    func presentationController(forPresented presented: UIViewController, presenting: UIViewController?, source: UIViewController) -> UIPresentationController? {
        Quarter(presentedViewController: presented, presenting: presenting)
    }
}

@MainActor private final class FakeSharing: SharingService {
    var shared: [[ShareItem]] = []
    func share(_ items: [ShareItem], subject: String?, title: String?) -> Bool {
        shared.append(items)
        return true
    }
}

/// Apple's sample pattern: a presentation controller that wraps the presented view in a view it makes in
/// `presentationTransitionWillBegin()` and returns from `presentedView`.
@MainActor private final class Wrapping: UIPresentationController {
    var wrapper: UIView?
    override var presentedView: UIView? { wrapper }
    override func presentationTransitionWillBegin() {
        let w = UIView(frame: frameOfPresentedViewInContainerView)
        let content = super.presentedView!
        content.frame = w.bounds
        w.addSubview(content)
        wrapper = w
    }
    override func dismissalTransitionDidEnd(_ completed: Bool) { if completed { wrapper = nil } }
}

@MainActor private final class WrappingDelegate: NSObject, UIViewControllerTransitioningDelegate, UIViewControllerAnimatedTransitioning {
    var toViews: [UIView?] = []
    func presentationController(forPresented presented: UIViewController, presenting: UIViewController?, source: UIViewController) -> UIPresentationController? {
        Wrapping(presentedViewController: presented, presenting: presenting)
    }
    func animationController(forPresented presented: UIViewController, presenting: UIViewController, source: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? { self }
    func transitionDuration(using transitionContext: (any UIViewControllerContextTransitioning)?) -> TimeInterval { 0 }
    func animateTransition(using ctx: any UIViewControllerContextTransitioning) {
        let to = ctx.view(forKey: .to)
        toViews.append(to)
        if let to { ctx.containerView.addSubview(to) }
        ctx.completeTransition(true)
    }
}

@MainActor private final class OldDelegate: NSObject, UIAlertViewDelegate, UIActionSheetDelegate {
    var log: [String] = []
    var enableFirstOther = false
    func alertView(_ alertView: UIAlertView, clickedButtonAt buttonIndex: Int) { log.append("clicked \(buttonIndex) \(alertView.textField(at: 0)?.text ?? "")") }
    func alertView(_ alertView: UIAlertView, didDismissWithButtonIndex buttonIndex: Int) { log.append("did \(buttonIndex)") }
    func alertViewShouldEnableFirstOtherButton(_ alertView: UIAlertView) -> Bool { enableFirstOther }
    func willPresent(_ alertView: UIAlertView) { log.append("willPresent") }
    func actionSheet(_ actionSheet: UIActionSheet, clickedButtonAt buttonIndex: Int) { log.append("sheet \(buttonIndex)") }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct PresentationTests {
    init() { useTestFonts() }

    /// Windows the tests made, kept alive (views hold their window weakly).
    private static var kept: [UIWindow] = []

    /// A visible window filling the screen, with `root`.
    private func window(_ root: UIViewController) -> UIWindow {
        let w = UIWindow(frame: UIScreen.main.bounds)
        Self.kept.append(w)
        w.rootViewController = root
        w.isHidden = false
        w.layoutIfNeeded()
        return w
    }

    private func wait(_ seconds: Double = 0.7) async throws {
        try await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
    }

    /// Runs display-link frames (the interactive transitions' finishing animations), then lets the
    /// animators' completions through.
    private func runFrames(_ seconds: Double = 0.6) async throws {
        var t = CACurrentMediaTime()
        for _ in 0..<Int(seconds * 60) {
            t += 1.0 / 60
            CADisplayLink._tick(timestamp: t, duration: 1.0 / 60)
        }
        try await wait(0.3)
    }

    // MARK: Presenting and dismissing

    @Test func fullScreenOrdersAppearanceAndRemovesThePresentersView() {
        var log: [String] = []
        let root = Logged("root") { log.append($0) }
        let w = window(root)
        log = []
        let shown = Logged("shown") { log.append($0) }
        shown.modalPresentationStyle = .fullScreen
        var done = false
        root.present(shown, animated: false) { done = true }
        #expect(done)
        #expect(log == ["root.willDisappear", "shown.willAppear", "shown.didAppear", "root.didDisappear"])
        #expect(root.presentedViewController === shown)
        #expect(shown.presentingViewController === root)
        #expect(root.view.superview == nil)
        #expect(shown.view.window === w)
        #expect(shown.view.frame == w.bounds)
        #expect(shown.presentationController?.presentationStyle == .fullScreen)

        log = []
        shown.dismiss(animated: false)
        #expect(log == ["shown.willDisappear", "root.willAppear", "shown.didDisappear", "root.didAppear"])
        #expect(root.presentedViewController == nil)
        #expect(shown.presentingViewController == nil)
        #expect(root.view.superview === w)
        #expect(shown.viewIfLoaded?.window == nil)
    }

    @Test func automaticIsAPageSheetOverTheStillVisiblePresenter() {
        var log: [String] = []
        let root = Logged("root") { log.append($0) }
        let w = window(root)
        log = []
        let shown = Logged("shown") { log.append($0) }
        #expect(shown.sheetPresentationController != nil)
        #expect(shown.popoverPresentationController == nil)
        root.present(shown, animated: false)
        #expect(log == ["shown.willAppear", "shown.didAppear"])
        #expect(root.view.window === w)
        let frame = shown.view.convert(shown.view.bounds, to: w)
        #expect(frame.minY >= w.safeAreaInsets.top + 10 - 0.5)
        #expect(close(frame.width, w.bounds.width))
        #expect(close(frame.maxY, w.bounds.maxY))
        #expect(shown.activePresentationController is UISheetPresentationController)
        shown.dismiss(animated: false)
        #expect(root.presentedViewController == nil)
    }

    @Test func presentingFromAPresentedControllerChainsAndDismissingTheRootClearsAll() {
        let root = UIViewController()
        _ = window(root)
        let a = UIViewController(), b = UIViewController()
        a.modalPresentationStyle = .fullScreen
        b.modalPresentationStyle = .overFullScreen
        root.present(a, animated: false)
        a.present(b, animated: false)
        #expect(root.presentedViewController === a)
        #expect(a.presentedViewController === b)
        #expect(b.presentingViewController === a)
        // Presenting again from a busy presenter is refused.
        let c = UIViewController()
        a.present(c, animated: false)
        #expect(c.presentingViewController == nil)
        var done = false
        root.dismiss(animated: false) { done = true }
        #expect(done)
        #expect(root.presentedViewController == nil && a.presentingViewController == nil && b.presentingViewController == nil)
        #expect(b.viewIfLoaded?.window == nil)
    }

    @Test func childrenAskTheirPresentedAncestor() {
        let root = UIViewController()
        _ = window(root)
        let nav = UINavigationController(rootViewController: UIViewController())
        nav.modalPresentationStyle = .fullScreen
        root.present(nav, animated: false)
        let child = nav.topViewController!
        #expect(child.presentingViewController === root)
        #expect(child.presentationController === nav.presentationController)
        child.dismiss(animated: false)
        #expect(root.presentedViewController == nil)
    }

    @Test func currentContextPresentsFromTheDefiningController() {
        let root = UIViewController()
        let w = window(root)
        let context = UIViewController()
        root.addChild(context)
        context.view.frame = CGRect(x: 0, y: 200, width: w.bounds.width, height: 300)
        root.view.addSubview(context.view)
        context.didMove(toParent: root)
        context.definesPresentationContext = true
        context.providesPresentationContextTransitionStyle = true
        context.modalTransitionStyle = .crossDissolve
        let inner = UIViewController()
        context.addChild(inner)
        context.view.addSubview(inner.view)
        let shown = UIViewController()
        shown.modalPresentationStyle = .currentContext
        inner.present(shown, animated: false)
        #expect(shown.presentingViewController === context)
        #expect(shown.presentationController?._transitionStyle == .crossDissolve)
        #expect(close(shown.view.convert(shown.view.bounds, to: w), CGRect(x: 0, y: 200, width: w.bounds.width, height: 300)))
        // The context's view makes way; the root's stays.
        #expect(context.view.superview == nil)
        #expect(root.view.window === w)
        shown.dismiss(animated: false)
        #expect(context.view.superview === root.view)
        root.view.layoutIfNeeded()
    }

    @Test func overCurrentContextKeepsTheContextsView() {
        let root = UIViewController()
        _ = window(root)
        root.definesPresentationContext = true
        let shown = UIViewController()
        shown.modalPresentationStyle = .overCurrentContext
        root.present(shown, animated: false)
        #expect(root.view.superview != nil)
        shown.dismiss(animated: false)
    }

    @Test func customStyleUsesTheDelegatesPresentationController() {
        let root = UIViewController()
        let w = window(root)
        let shown = UIViewController()
        let delegate = QuarterDelegate()
        shown.modalPresentationStyle = .custom
        shown.transitioningDelegate = delegate
        root.present(shown, animated: false)
        let pc = shown.presentationController as? Quarter
        #expect(pc != nil)
        #expect(pc?.began == 1)
        #expect(close(shown.view.frame, CGRect(x: 0, y: w.bounds.height * 0.75, width: w.bounds.width, height: w.bounds.height * 0.25)))
        #expect(root.view.window === w)
        shown.dismiss(animated: false)
    }

    // MARK: Dismissal by the user

    @Test func backHonorsModalInPresentationAndTheDelegate() async throws {
        let root = UIViewController()
        _ = window(root)
        let shown = UIViewController()
        let delegate = Delegate()
        shown.presentationController?.delegate = delegate
        root.present(shown, animated: false)

        shown.isModalInPresentation = true
        #expect(shown._backDismissesPresentation())
        #expect(delegate.log == ["attempt"])
        #expect(root.presentedViewController === shown)

        shown.isModalInPresentation = false
        delegate.allowDismiss = false
        delegate.log = []
        #expect(shown._backDismissesPresentation())
        #expect(delegate.log == ["should", "attempt"])

        delegate.allowDismiss = true
        delegate.log = []
        #expect(shown._backDismissesPresentation())
        try await wait()
        #expect(delegate.log == ["should", "will", "did"])
        #expect(root.presentedViewController == nil)
    }

    @Test func backPopsANavigationStackInsideFirst() {
        let root = UIViewController()
        _ = window(root)
        let nav = UINavigationController(rootViewController: UIViewController())
        nav.pushViewController(UIViewController(), animated: false)
        root.present(nav, animated: false)
        #expect(!nav._backDismissesPresentation())
        nav.popViewController(animated: false)
        #expect(nav._backDismissesPresentation())
    }

    @Test func dismissingByCodeDoesNotTellTheDelegate() {
        let root = UIViewController()
        _ = window(root)
        let shown = UIViewController()
        let delegate = Delegate()
        shown.presentationController?.delegate = delegate
        root.present(shown, animated: false)
        shown.dismiss(animated: false)
        #expect(delegate.log.isEmpty)
    }

    @Test func animatedPresentationEndsAndQueuesWorkUntilThen() async throws {
        var log: [String] = []
        let root = Logged("root") { log.append($0) }
        _ = window(root)
        log = []
        let shown = Logged("shown") { log.append($0) }
        shown.modalPresentationStyle = .fullScreen
        var done = false
        root.present(shown, animated: true) { done = true }
        #expect(!done)
        #expect(shown.isBeingPresented)
        #expect(shown.transitionCoordinator != nil)
        var alongside = false, completed = false, inView = false
        shown.transitionCoordinator?.animate(alongsideTransition: { _ in alongside = true }, completion: { _ in completed = true })
        shown.transitionCoordinator?.animateAlongsideTransition(in: root.view) { _ in inView = true }
        // A dismissal asked for meanwhile waits for the presentation.
        shown.dismiss(animated: false)
        try await wait()
        #expect(done && alongside && completed && inView)
        #expect(log.prefix(4) == ["root.willDisappear", "shown.willAppear", "shown.didAppear", "root.didDisappear"])
        #expect(root.presentedViewController == nil)
    }

    // MARK: Sheets

    @Test func sheetDetentsDragAndReportChanges() async throws {
        let root = UIViewController()
        let w = window(root)
        let shown = UIViewController()
        let sheet = shown.sheetPresentationController!
        let delegate = Delegate()
        sheet.delegate = delegate
        sheet.detents = [.medium(), .large()]
        sheet.prefersGrabberVisible = true
        root.present(shown, animated: false)
        let wrapper = sheet.presentedView!
        let safe = w.safeAreaInsets
        let maxValue = w.bounds.maxY - safe.bottom - (safe.top + 10)
        // Rests at the smallest detent: half the largest height.
        #expect(close(wrapper.frame.minY, w.bounds.maxY - safe.bottom - (maxValue * 0.5).rounded(), 1))

        let driver = ScrollTouchDriver(window: w)
        let start = CGPoint(x: 200, y: wrapper.frame.minY + 20)
        driver.drag(from: start, to: CGPoint(x: 200, y: start.y - 300), steps: 10, duration: 0.3, pause: 0.1)
        #expect(sheet.selectedDetentIdentifier == .large)
        #expect(delegate.log == ["detent:com.apple.UIKit.large"])
        #expect(close(wrapper.frame.minY, safe.top + 10, 1))
        try await wait(0.5)

        // Over the top, the drag rubber-bands.
        let top = wrapper.frame.minY
        let id = driver.drag(from: CGPoint(x: 200, y: top + 20), to: CGPoint(x: 200, y: top - 180), steps: 10, duration: 0.3, lift: false)
        #expect(wrapper.frame.minY < top && wrapper.frame.minY > top - 180)
        driver.send(id, .ended, CGPoint(x: 200, y: top - 180))

        sheet.animateChanges { sheet.selectedDetentIdentifier = .medium }
        w.layoutIfNeeded()
        #expect(wrapper.frame.minY > w.bounds.midY - 50)
        shown.dismiss(animated: false)
    }

    @Test func customDetentsResolveAgainstTheMaximum() {
        let root = UIViewController()
        let w = window(root)
        let shown = UIViewController()
        let sheet = shown.sheetPresentationController!
        let small = UISheetPresentationController.Detent.Identifier("small")
        sheet.detents = [.custom(identifier: small) { _ in 200 }, .large()]
        sheet.largestUndimmedDetentIdentifier = small
        root.present(shown, animated: false)
        #expect(close(sheet.presentedView!.frame.minY, w.bounds.maxY - w.safeAreaInsets.bottom - 200, 1))
        #expect(UISheetPresentationController.Detent.medium().resolvedValue(in: _DetentResolutionContext(containerTraitCollection: w.traitCollection, maximumDetentValue: 600)) == 300)
        // Undimmed at the small detent: touches reach the presenter.
        var tapped = false
        let button = UIButton(frame: CGRect(x: 0, y: 100, width: 200, height: 60))
        button.addAction(UIAction { _ in tapped = true }, for: .touchUpInside)
        root.view.addSubview(button)
        ScrollTouchDriver(window: w).tap(CGPoint(x: 100, y: 130))
        #expect(tapped)
        shown.dismiss(animated: false)
    }

    @Test func swipingASheetDownDismissesItUnlessModal() async throws {
        let root = UIViewController()
        let w = window(root)
        let shown = UIViewController()
        let delegate = Delegate()
        shown.presentationController?.delegate = delegate
        shown.isModalInPresentation = true
        root.present(shown, animated: false)
        let driver = ScrollTouchDriver(window: w)
        let top = shown.presentationController!.presentedView!.frame.minY
        driver.drag(from: CGPoint(x: 200, y: top + 30), to: CGPoint(x: 200, y: top + 600), steps: 10, duration: 0.2)
        #expect(delegate.log.contains("attempt"))
        #expect(root.presentedViewController === shown)

        shown.isModalInPresentation = false
        delegate.log = []
        try await wait(0.5)
        driver.drag(from: CGPoint(x: 200, y: top + 30), to: CGPoint(x: 200, y: top + 600), steps: 10, duration: 0.2)
        try await wait()
        #expect(delegate.log.contains("will") && delegate.log.contains("did"))
        #expect(root.presentedViewController == nil)
    }

    // MARK: Popovers

    @Test func popoverAdaptsToASheetWhenCompact() {
        let root = UIViewController()
        _ = window(root)
        let shown = UIViewController()
        shown.modalPresentationStyle = .popover
        let popover = shown.popoverPresentationController!
        popover.sourceView = root.view
        popover.sourceRect = CGRect(x: 10, y: 100, width: 40, height: 40)
        root.present(shown, animated: false)
        #expect(shown.activePresentationController is UISheetPresentationController)
        #expect(shown.presentationController === popover)
        shown.dismiss(animated: false)
    }

    @Test func popoverPointsAtItsSourceWhenTheDelegateKeepsIt() {
        let root = UIViewController()
        let w = window(root)
        let shown = UIViewController()
        shown.modalPresentationStyle = .popover
        shown.preferredContentSize = CGSize(width: 200, height: 150)
        let delegate = Delegate()
        delegate.adaptive = UIModalPresentationStyle.none
        let popover = shown.popoverPresentationController!
        popover.delegate = delegate
        let source = UIView(frame: CGRect(x: 100, y: 150, width: 40, height: 40))
        root.view.addSubview(source)
        popover.sourceView = source
        popover.sourceRect = source.bounds
        root.present(shown, animated: false)
        #expect(shown.activePresentationController === popover)
        #expect(popover.arrowDirection == .up)
        let frame = shown.view.convert(shown.view.bounds, to: w)
        #expect(frame.minY >= 190)
        #expect(close(frame.width, 200, 1) && close(frame.height, 150, 1))
        shown.dismiss(animated: false)
    }

    // MARK: Alerts

    @Test func alertLaysOutActionsAndRunsTheHandlerAfterDismissing() async throws {
        let root = UIViewController()
        let w = window(root)
        let alert = UIAlertController(title: "Delete?", message: "This can't be undone.", preferredStyle: .alert)
        var chosen: [String] = []
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { a in
            chosen.append(a.title!)
            #expect(root.presentedViewController == nil)
        })
        alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { a in chosen.append(a.title!) })
        // Only one cancel action.
        alert.addAction(UIAlertAction(title: "Other cancel", style: .cancel))
        #expect(alert.actions.count == 2)
        root.present(alert, animated: false)
        let frame = alert.view.convert(alert.view.bounds, to: w)
        #expect(close(frame.width, 270, 1))
        #expect(close(frame.midX, w.bounds.midX, 1))
        // Side by side: cancel on the left.
        let buttons = alert.view.subviews.flatMap(\.subviews).flatMap(\.subviews).compactMap { $0 as? _AlertActionButton }
        #expect(buttons.map { $0.action.title ?? "" } == ["Cancel", "Delete"])
        #expect(buttons[0].frame.minY == buttons[1].frame.minY && buttons[0].frame.maxX < buttons[1].frame.minX)
        // The back gesture is the cancel action.
        #expect(alert._backDismissesPresentation())
        try await wait()
        #expect(chosen == ["Cancel"])
        #expect(root.presentedViewController == nil)
    }

    @Test func alertTextFieldsAndReturnTriggerThePreferredAction() async throws {
        let root = UIViewController()
        _ = window(root)
        let alert = UIAlertController(title: "Name", message: nil, preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "Name" }
        var result: String?
        let ok = UIAlertAction(title: "OK", style: .default) { _ in result = alert.textFields?.first?.text }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(ok)
        alert.preferredAction = ok
        root.present(alert, animated: false)
        #expect(alert.textFields?.count == 1)
        let field = alert.textFields![0]
        field.text = "Ada"
        field.sendActions(for: .primaryActionTriggered)
        try await wait()
        #expect(result == "Ada")
    }

    @Test func actionSheetsStackAndATapOutsideCancels() async throws {
        let root = UIViewController()
        let w = window(root)
        let sheet = UIAlertController(title: nil, message: "Pick one", preferredStyle: .actionSheet)
        var chosen: [String] = []
        for t in ["One", "Two", "Three"] { sheet.addAction(UIAlertAction(title: t, style: .default) { _ in chosen.append(t) }) }
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in chosen.append("Cancel") })
        root.present(sheet, animated: false)
        let frame = sheet.view.convert(sheet.view.bounds, to: w)
        #expect(frame.maxY <= w.bounds.maxY - max(w.safeAreaInsets.bottom, 8) + 1)
        #expect(frame.minY > w.bounds.midY - 100)
        ScrollTouchDriver(window: w).tap(CGPoint(x: 200, y: 100))
        try await wait()
        #expect(chosen == ["Cancel"])
        #expect(root.presentedViewController == nil)
    }

    // MARK: Custom and interactive transitions

    @Test func customAnimatorRunsAndAnInteractiveDismissalCanBeCancelled() async throws {
        let root = UIViewController()
        _ = window(root)
        let shown = UIViewController()
        let fade = Fade()
        shown.modalPresentationStyle = .fullScreen
        shown.transitioningDelegate = fade
        root.present(shown, animated: true)
        try await wait(0.5)
        #expect(fade.ended == [true])
        #expect(root.presentedViewController === shown)

        let interaction = UIPercentDrivenInteractiveTransition()
        fade.interactive = interaction
        var cancelled: Bool?
        shown.dismiss(animated: true)
        shown.transitionCoordinator?.notifyWhenInteractionChanges { cancelled = $0.isCancelled }
        interaction.update(0.5)
        #expect(interaction.percentComplete == 0.5)
        interaction.cancel()
        try await runFrames()
        #expect(cancelled == true)
        #expect(fade.ended == [true, false])
        #expect(root.presentedViewController === shown)
        #expect(shown.view.alpha == 1)

        let again = UIPercentDrivenInteractiveTransition()
        fade.interactive = again
        shown.dismiss(animated: true)
        again.update(0.3)
        again.finish()
        try await runFrames()
        #expect(fade.ended == [true, false, true])
        #expect(root.presentedViewController == nil)
        // The animator put the presenter's view in the container; it's back in the window.
        #expect(root.view.superview === root.view.window && root.view.window != nil)
    }

    @Test func regularWidthsShowCardsAndPopovers() async throws {
        let saved = UIScreen.main._display
        UIScreen.main._update(DisplayInfo(width: 2048, height: 2732, scale: 2))
        defer { UIScreen.main._update(saved) }
        let root = UIViewController()
        let w = window(root)
        let form = UIViewController()
        form.modalPresentationStyle = .formSheet
        root.present(form, animated: false)
        let f = form.view.convert(form.view.bounds, to: w)
        #expect(close(f.width, 540, 1) && close(f.midX, w.bounds.midX, 1))
        form.dismiss(animated: false)

        let sheet = UIAlertController(title: nil, message: "Pick", preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "One", style: .default))
        var cancelled = false
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in cancelled = true })
        let source = UIView(frame: CGRect(x: 100, y: 100, width: 50, height: 50))
        root.view.addSubview(source)
        sheet.popoverPresentationController?.sourceView = source
        root.present(sheet, animated: false)
        #expect(sheet.activePresentationController is UIPopoverPresentationController)
        // No cancel row in a popover: tapping outside is the cancel action.
        let buttons = sheet.view.subviews.flatMap(\.subviews).flatMap(\.subviews).compactMap { $0 as? _AlertActionButton }
        #expect(buttons.map { $0.action.title ?? "" } == ["One"])
        ScrollTouchDriver(window: w).tap(CGPoint(x: w.bounds.maxX - 20, y: w.bounds.maxY - 20))
        try await wait(0.5)
        #expect(cancelled)
        #expect(root.presentedViewController == nil)
    }

    @Test func navigationDelegateAnimatesPushAndPop() async throws {
        let first = UIViewController(), second = UIViewController()
        let nav = UINavigationController(rootViewController: first)
        let fade = Fade()
        nav.delegate = fade
        _ = window(nav)
        nav.pushViewController(second, animated: true)
        #expect(second.transitionCoordinator != nil)
        try await wait(0.5)
        #expect(fade.ended == [true])
        #expect(second.view.superview === nav.view)
        #expect(first.view.superview == nil)
        // The content is back below the bars (the navigation bar, then the toolbar, on top).
        let order = nav.view.subviews
        #expect(order.firstIndex { $0 === second.view }! < order.firstIndex { $0 === nav.navigationBar }!)
        #expect(!order.contains { $0 is _NavigationTransitionView })

        let interaction = UIPercentDrivenInteractiveTransition()
        fade.interactive = interaction
        nav.popViewController(animated: true)
        interaction.update(0.4)
        interaction.cancel()
        try await runFrames()
        #expect(nav.viewControllers.count == 2)
        #expect(nav.topViewController === second)
        #expect(second.view.superview === nav.view)
    }

    // MARK: Size transitions

    @Test func rotationTellsControllersWithACoordinator() async throws {
        final class Watcher: UIViewController {
            var sizes: [CGSize] = []
            var completed = false
            override func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
                super.viewWillTransition(to: size, with: coordinator)
                sizes.append(size)
                coordinator.animate(alongsideTransition: nil) { _ in self.completed = true }
            }
        }
        let root = Watcher()
        let w = window(root)
        let shown = Watcher()
        root.present(shown, animated: false)
        let new = CGSize(width: w.bounds.height, height: w.bounds.width)
        // As UIApplication does: ask, apply, complete.
        let c = UIViewController._sizeTransitionWillBegin(in: w, to: new, previousTraits: nil)
        w.frame = CGRect(origin: .zero, size: new)
        c?._sizeTransitionDidApply()
        try await wait(0.1)
        #expect(root.sizes == [new] && shown.sizes == [new])
        #expect(root.completed && shown.completed)
        shown.dismiss(animated: false)
    }

    // MARK: Sharing

    @Test func activityViewControllerSharesTextAndURLsAndCompletesOnReturn() async throws {
        let root = UIViewController()
        _ = window(root)
        let fake = FakeSharing()
        SharingServices.override = fake
        defer { SharingServices.override = nil }
        let share = UIActivityViewController(activityItems: ["Hello", URL(string: "https://example.com")!, 42], applicationActivities: nil)
        var result: (UIActivity.ActivityType?, Bool)?
        share.completionWithItemsHandler = { type, completed, _, _ in result = (type, completed) }
        root.present(share, animated: false)
        #expect(fake.shared == [[.text("Hello"), .url("https://example.com")]])
        #expect(result == nil)
        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        try await wait(0.1)
        #expect(result?.0 == nil && result?.1 == true)
        #expect(root.presentedViewController == nil)
    }
    // MARK: Regressions

    @Test func presentedControllersAndAlertsAreFreedAfterDismissal() {
        let root = UIViewController()
        _ = window(root)
        weak var weakSheet: UIViewController?
        weak var weakAlert: UIAlertController?
        weak var weakPopover: UIViewController?
        do {
            let sheet = UIViewController()
            sheet.sheetPresentationController?.detents = [.medium(), .large()]
            root.present(sheet, animated: false)
            sheet.dismiss(animated: false)
            weakSheet = sheet
            let alert = UIAlertController(title: "T", message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in _ = root })
            root.present(alert, animated: false)
            alert.dismiss(animated: false)
            weakAlert = alert
            let popover = UIViewController()
            popover.modalPresentationStyle = .popover
            _ = popover.popoverPresentationController?.adaptiveSheetPresentationController
            weakPopover = popover
        }
        #expect(weakSheet == nil)
        #expect(weakAlert == nil)
        #expect(weakPopover == nil)
        #expect(root.presentedViewController == nil)
    }

    @Test func theContextAsksForTheWrappingPresentedViewWhenTheAnimatorWantsIt() {
        let root = UIViewController()
        _ = window(root)
        let shown = UIViewController()
        let delegate = WrappingDelegate()
        shown.modalPresentationStyle = .custom
        shown.transitioningDelegate = delegate
        root.present(shown, animated: true)
        let pc = shown.presentationController as? Wrapping
        #expect(pc?.wrapper != nil)
        #expect(delegate.toViews.count == 1 && delegate.toViews[0] === pc?.wrapper)
        #expect(shown.view.superview === pc?.wrapper)
        shown.dismiss(animated: false)
    }

    @Test func presentingDuringARotationHappensWhenItEnds() async throws {
        final class Presenter: UIViewController {
            override func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
                super.viewWillTransition(to: size, with: coordinator)
                present(UIViewController(), animated: false)
            }
        }
        let root = Presenter()
        let w = window(root)
        let new = CGSize(width: w.bounds.height, height: w.bounds.width)
        let c = UIViewController._sizeTransitionWillBegin(in: w, to: new, previousTraits: nil)
        #expect(root.presentedViewController == nil)
        w.frame = CGRect(origin: .zero, size: new)
        c?._sizeTransitionDidApply()
        try await wait(0.1)
        #expect(root.presentedViewController != nil)
        root.dismiss(animated: false)
        w.frame = UIScreen.main.bounds
    }

    @Test func modalInPopoverKeepsAPopoverOpenOnATapOutside() async throws {
        let root = UIViewController()
        _ = window(root)
        let shown = UIViewController()
        shown.modalPresentationStyle = .popover
        let delegate = Delegate()
        shown.popoverPresentationController?.delegate = delegate
        shown.popoverPresentationController?.sourceView = root.view
        shown.isModalInPopover = true
        root.present(shown, animated: false)
        (shown.presentationController as? UIPopoverPresentationController)?._tappedOutside()
        #expect(root.presentedViewController === shown)
        try await wait()
        #expect(root.presentedViewController === shown)
        shown.isModalInPopover = false
        (shown.presentationController as? UIPopoverPresentationController)?._tappedOutside()
        try await wait()
        #expect(root.presentedViewController == nil)
    }
    @Test func deprecatedAlertViewAndActionSheetShowThroughAlertControllers() async throws {
        let savedApp = UIApplication._shared
        UIApplication._shared = UIApplication()
        defer { UIApplication._shared = savedApp }
        let root = UIViewController()
        let w = window(root)
        w.makeKey()
        let d = OldDelegate()
        let alert = UIAlertView(title: "Name", message: "Enter it", delegate: d, cancelButtonTitle: "Cancel", otherButtonTitles: "OK", "Later")
        alert.alertViewStyle = .plainTextInput
        #expect(alert.numberOfButtons == 3 && alert.cancelButtonIndex == 0 && alert.firstOtherButtonIndex == 1)
        #expect(alert.buttonTitle(at: 2) == "Later" && alert.buttonTitle(at: 3) == nil)
        alert.textField(at: 0)?.text = "Ada"
        #expect(alert.textField(at: 1) == nil)
        alert.show()
        let shown = root.presentedViewController as? UIAlertController
        #expect(shown?.actions.map { $0.title ?? "" } == ["Cancel", "OK", "Later"])
        #expect(shown?.actions.map(\.style) == [.cancel, .default, .default])
        // The delegate keeps the first other button off.
        #expect(shown?.actions[1].isEnabled == false)
        #expect(alert.isVisible)
        try await wait()
        let buttons = shown?.view.subviews.flatMap(\.subviews).flatMap(\.subviews).compactMap { $0 as? _AlertActionButton } ?? []
        buttons.first { $0.action.title == "Later" }?.sendActions(for: .touchUpInside)
        try await wait()
        #expect(d.log == ["willPresent", "clicked 2 Ada", "did 2"])
        #expect(root.presentedViewController == nil && !alert.isVisible)

        let sheet = UIActionSheet(title: "Photo", delegate: d, cancelButtonTitle: "Cancel", destructiveButtonTitle: "Delete",
                                  otherButtonTitles: "Share")
        #expect(sheet.destructiveButtonIndex == 0 && sheet.firstOtherButtonIndex == 1 && sheet.cancelButtonIndex == 2)
        sheet.show(in: root.view)
        let controller = root.presentedViewController as? UIAlertController
        #expect(controller?.preferredStyle == .actionSheet)
        #expect(controller?.actions.map(\.style) == [.destructive, .default, .cancel])
        try await wait()
        // Back (as a tap outside) is the cancel button.
        #expect(controller?._backDismissesPresentation() == true)
        try await wait()
        #expect(d.log.last == "sheet 2")
        #expect(root.presentedViewController == nil)
    }

    @Test func backFindsAPresentationOverAChildsContext() async throws {
        let root = UIViewController()
        let w = window(root)
        let context = UIViewController()
        root.addChild(context)
        context.view.frame = CGRect(x: 0, y: 200, width: w.bounds.width, height: 300)
        root.view.addSubview(context.view)
        context.didMove(toParent: root)
        context.definesPresentationContext = true
        #expect(root._topmostPresentedInHierarchy == nil)
        let shown = UIViewController()
        shown.modalPresentationStyle = .overCurrentContext
        context.present(shown, animated: false)
        // The root doesn't present it, but back still has to find it.
        #expect(root.presentedViewController == nil)
        #expect(root._topmostPresentedInHierarchy === shown)
        // It covers part of the window only, so the rest stays readable.
        #expect(shown.presentationController?.containerView?.accessibilityViewIsModal == false)
        let above = UIViewController()
        shown.present(above, animated: false)
        #expect(root._topmostPresentedInHierarchy === above)
        #expect(above.presentationController?.containerView?.accessibilityViewIsModal == true)
        above.dismiss(animated: false)
        #expect(root._topmostPresentedInHierarchy?._backDismissesPresentation() == true)
        try await wait()
        #expect(context.presentedViewController == nil)
        #expect(root._topmostPresentedInHierarchy == nil)
    }

    @Test func dismissingAChainAnimatesTheTopControllerOverThePresenter() async throws {
        var log: [String] = []
        let root = UIViewController()
        let w = window(root)
        let a = Logged("a") { log.append($0) }, b = Logged("b") { log.append($0) }, c = Logged("c") { log.append($0) }
        a.modalPresentationStyle = .fullScreen
        root.present(a, animated: false)
        a.present(b, animated: false)
        b.present(c, animated: false)
        #expect(root.view.superview == nil)
        log = []
        var done = 0
        root.dismiss(animated: true) { done += 1 }
        // The top one is on its way out, over the presenter; the ones between are out of sight.
        #expect(done == 0)
        #expect(root.view.superview === w)
        #expect(a.presentationController?.containerView?.isHidden == true)
        #expect(b.presentationController?.containerView?.isHidden == true)
        #expect(c.presentationController?.containerView?.isHidden == false)
        #expect(c.view.window === w)
        #expect(c.isBeingDismissed)
        #expect(log == ["c.willDisappear"])
        try await wait()
        #expect(done == 1)
        #expect(log == ["c.willDisappear", "c.didDisappear", "b.willDisappear", "b.didDisappear", "a.willDisappear", "a.didDisappear"])
        #expect(root.presentedViewController == nil && a.presentedViewController == nil && b.presentedViewController == nil)
        #expect(a.viewIfLoaded?.window == nil && b.viewIfLoaded?.window == nil && c.viewIfLoaded?.window == nil)
        #expect(root.view.superview === w)
        #expect(w.subviews.count == 1)
    }

    @Test func thePresentedViewHasItsFrameBeforeItAppearsAndTheAnimatorRuns() {
        final class Sized: UIViewController {
            var sizeOnWillAppear = CGSize.zero
            override func viewWillAppear(_ animated: Bool) {
                super.viewWillAppear(animated)
                sizeOnWillAppear = view.bounds.size
            }
        }
        let root = UIViewController()
        let w = window(root)
        // A custom controller with an animator that never sets a frame.
        let shown = Sized()
        shown.loadViewIfNeeded()
        shown.view.frame = .zero
        let delegate = LazyQuarterDelegate()
        shown.modalPresentationStyle = .custom
        shown.transitioningDelegate = delegate
        root.present(shown, animated: true)
        let quarter = CGRect(x: 0, y: w.bounds.height * 0.75, width: w.bounds.width, height: w.bounds.height * 0.25)
        #expect(close(shown.sizeOnWillAppear.width, quarter.width) && close(shown.sizeOnWillAppear.height, quarter.height))
        #expect(delegate.frames.count == 1)
        if let frame = delegate.frames.first { #expect(close(frame, quarter)) }
        #expect(close(shown.view.frame, quarter))
        shown.dismiss(animated: false)

        // A full-screen one whose view was made small.
        let full = Sized()
        full.loadViewIfNeeded()
        full.view.frame = CGRect(x: 0, y: 0, width: 10, height: 10)
        full.modalPresentationStyle = .overFullScreen
        root.present(full, animated: false)
        #expect(full.sizeOnWillAppear == w.bounds.size)
        full.dismiss(animated: false)

        // A page sheet's, inside the sheet.
        let paged = Sized()
        paged.loadViewIfNeeded()
        paged.view.frame = .zero
        root.present(paged, animated: true)
        #expect(close(paged.sizeOnWillAppear.width, w.bounds.width))
        #expect(close(paged.sizeOnWillAppear.height, w.bounds.height - w.safeAreaInsets.top - 10))
        paged.dismiss(animated: false)
    }

    @Test func anUndimmedSheetLeavesThePresenterToAssistiveTechnology() {
        let root = UIViewController()
        _ = window(root)
        let shown = UIViewController()
        let sheet = shown.sheetPresentationController!
        sheet.detents = [.medium(), .large()]
        root.present(shown, animated: false)
        #expect(sheet.containerView?.accessibilityViewIsModal == true)
        sheet.largestUndimmedDetentIdentifier = .medium
        #expect(sheet.containerView?.accessibilityViewIsModal == false)
        sheet.selectedDetentIdentifier = .large
        #expect(sheet.containerView?.accessibilityViewIsModal == true)
        shown.dismiss(animated: false)
    }

    @Test func aSheetUnderASheetRecedesToThePresentersPlaceNotUnderTheStatusBar() {
        let root = UIViewController()
        let w = window(root)
        let first = UIViewController()
        root.present(first, animated: false)
        let second = UIViewController()
        first.present(second, animated: false)
        guard let sheetView = first.sheetPresentationController?.presentedView,
              let anim = sheetView.layer.animation(forKey: "_uikitSheetPresenterTransform") as? CABasicAnimation,
              let t = anim.toValue as? CATransform3D else {
            Issue.record("the first sheet doesn't recede")
            return
        }
        // As the root's view does behind one sheet: 16 points in a side, its top at the safe area's top.
        let frame = sheetView.convert(sheetView.bounds, to: w)
        let shownTop = frame.minY + frame.height * (1 - t.m11) / 2 + t.m42
        #expect(close(t.m11, 1 - 32 / w.bounds.width, 0.001))
        #expect(close(shownTop, w.safeAreaInsets.top, 0.5))
        second.dismiss(animated: false)
        first.dismiss(animated: false)
    }

    @Test func aFullHeightSheetTurnsTheStatusBarContentLight() {
        let bar = FakeStatusBar()
        // Sheets other tests left up don't count.
        _StatusBarContent._reset()
        StatusBarServices.override = bar
        defer { StatusBarServices.override = nil }
        let root = UIViewController()
        _ = window(root)
        let dark = UIScreen.main.traitCollection.userInterfaceStyle == .dark
        // A medium sheet leaves the presenter (and the status bar over it) alone.
        let shown = UIViewController()
        let sheet = shown.sheetPresentationController!
        sheet.detents = [.medium(), .large()]
        root.present(shown, animated: false)
        #expect(bar.log.isEmpty)
        // At full height the presenter shrinks back over black, under the status bar.
        sheet.selectedDetentIdentifier = .large
        #expect(bar.log == [true])
        // A sheet on top changes nothing; when it goes, the first still wants light content.
        let above = UIViewController()
        shown.present(above, animated: false)
        above.dismiss(animated: false)
        #expect(bar.log.allSatisfy { $0 })
        shown.dismiss(animated: false)
        // Android hears only changes.
        #expect(bar.log == (dark ? [true] : [true, false]))
    }

    @Test func aSheetDragAsksTheDelegateOnceWhetherItMayDismiss() async throws {
        let root = UIViewController()
        let w = window(root)
        let shown = UIViewController()
        let delegate = Delegate()
        shown.presentationController?.delegate = delegate
        root.present(shown, animated: false)
        let wrapper = shown.sheetPresentationController!.presentedView!
        let driver = ScrollTouchDriver(window: w)
        let start = CGPoint(x: 200, y: wrapper.frame.minY + 20)
        driver.drag(from: start, to: CGPoint(x: 200, y: start.y + 500), steps: 10, duration: 0.2, pause: 0)
        try await wait()
        #expect(delegate.log == ["should", "will", "did"])
        #expect(root.presentedViewController == nil)
    }

    /// A sheet whose content sizes it in `viewDidLayoutSubviews`, invalidating the detents there, isn't laid out again
    /// from inside that layout (as when its traits change): the mark waits for the next pass.
    @Test func invalidatingDetentsInsideTheContentsLayoutDoesNotRecurse() {
        final class SelfSizing: UIViewController {
            var layouts = 0
            override func viewDidLayoutSubviews() {
                super.viewDidLayoutSubviews()
                layouts += 1
                guard layouts < 200 else { return }
                // What the content measures moves the sheet, which lays this view out again.
                view.setNeedsLayout()
                preferredContentSize = CGSize(width: view.bounds.width, height: 300)
                sheetPresentationController?.invalidateDetents()
            }
        }
        let root = UIViewController()
        let w = window(root)
        let shown = SelfSizing()
        shown.sheetPresentationController?.detents = [.custom { [weak shown] _ in shown?.preferredContentSize.height ?? 0 }]
        root.present(shown, animated: false)
        w.layoutIfNeeded()
        shown.layouts = 0
        shown.view.setNeedsLayout()
        w.layoutIfNeeded()
        #expect(shown.layouts > 0)
        #expect(shown.layouts < 10)
        shown.dismiss(animated: false)
    }
}
}

@MainActor private final class FakeStatusBar: StatusBarService {
    var log: [Bool] = []
    func setStatusBarContent(light: Bool) { log.append(light) }
}

/// A transitioning delegate whose presentation controller shows the bottom quarter and whose animator only
/// adds the view it's given, as many apps' animators do.
@MainActor private final class LazyQuarterDelegate: NSObject, UIViewControllerTransitioningDelegate, UIViewControllerAnimatedTransitioning {
    var frames: [CGRect] = []
    func presentationController(forPresented presented: UIViewController, presenting: UIViewController?, source: UIViewController) -> UIPresentationController? {
        Quarter(presentedViewController: presented, presenting: presenting)
    }
    func animationController(forPresented presented: UIViewController, presenting: UIViewController, source: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? { self }
    func transitionDuration(using transitionContext: (any UIViewControllerContextTransitioning)?) -> TimeInterval { 0 }
    func animateTransition(using ctx: any UIViewControllerContextTransitioning) {
        if let to = ctx.view(forKey: .to) {
            frames.append(to.frame)
            ctx.containerView.addSubview(to)
        }
        ctx.completeTransition(true)
    }
}
