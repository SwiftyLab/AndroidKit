import UIKit

/// Every way to present a view controller: sheets (with detents and swipe-down dismissal), full-screen and
/// current-context presentations with each transition style, a popover, custom and interactive transitions,
/// alerts, an action sheet and the system share sheet. A status line reports delegate callbacks and the
/// actions chosen.
final class PresentationDemoViewController: UIViewController, UIAdaptivePresentationControllerDelegate,
    UISheetPresentationControllerDelegate, UIPopoverPresentationControllerDelegate {
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let status = UILabel()
    private let contextBox = UIView()
    private let contextHost = UIViewController()
    private let fade = DemoFadeTransition()
    private var popoverButton: UIButton?
    private var keptPopoverButton: UIButton?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Presentation"
        view.backgroundColor = .systemBackground

        scrollView.alwaysBounceVertical = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
        ])

        status.text = "Pick a presentation."
        status.font = .preferredFont(forTextStyle: .footnote)
        status.textColor = .secondaryLabel
        status.numberOfLines = 0
        stack.addArrangedSubview(status)

        section("Sheets")
        button("Page sheet (automatic)") { [unowned self] in
            self.present(DemoContentViewController(title: "Page sheet", color: .systemBlue), animated: true)
        }
        button("Sheet with detents") { [unowned self] in self.presentDetentSheet() }
        button("Form sheet") { [unowned self] in
            let vc = DemoContentViewController(title: "Form sheet", color: .systemIndigo)
            vc.modalPresentationStyle = .formSheet
            self.present(vc, animated: true)
        }
        button("Sheet that can't be swiped away") { [unowned self] in
            let vc = DemoContentViewController(title: "Unsaved changes", color: .systemOrange)
            vc.isModalInPresentation = true
            vc.presentationController?.delegate = self
            self.present(vc, animated: true)
        }

        section("Full screen")
        for (name, style, transition) in [("Full screen, cover vertical", UIModalPresentationStyle.fullScreen, UIModalTransitionStyle.coverVertical),
                                          ("Over full screen, cross dissolve", .overFullScreen, .crossDissolve),
                                          ("Full screen, flip horizontal", .fullScreen, .flipHorizontal)] {
            button(name) { [unowned self] in
                let vc = DemoContentViewController(title: name, color: .systemTeal, translucent: style == .overFullScreen)
                vc.modalPresentationStyle = style
                vc.modalTransitionStyle = transition
                self.present(vc, animated: true)
            }
        }

        section("Current context")
        contextBox.backgroundColor = .secondarySystemBackground
        contextBox.layer.cornerRadius = 12
        contextBox.clipsToBounds = true
        contextBox.heightAnchor.constraint(equalToConstant: 160).isActive = true
        addChild(contextHost)
        contextHost.view.backgroundColor = .clear
        contextHost.definesPresentationContext = true
        contextHost.view.translatesAutoresizingMaskIntoConstraints = false
        contextBox.addSubview(contextHost.view)
        NSLayoutConstraint.activate([
            contextHost.view.topAnchor.constraint(equalTo: contextBox.topAnchor),
            contextHost.view.leadingAnchor.constraint(equalTo: contextBox.leadingAnchor),
            contextHost.view.trailingAnchor.constraint(equalTo: contextBox.trailingAnchor),
            contextHost.view.bottomAnchor.constraint(equalTo: contextBox.bottomAnchor),
        ])
        contextHost.didMove(toParent: self)
        let contextLabel = UILabel()
        contextLabel.text = "This box defines a presentation context."
        contextLabel.font = .preferredFont(forTextStyle: .subheadline)
        contextLabel.textColor = .secondaryLabel
        contextLabel.textAlignment = .center
        contextLabel.numberOfLines = 0
        contextLabel.translatesAutoresizingMaskIntoConstraints = false
        contextHost.view.addSubview(contextLabel)
        NSLayoutConstraint.activate([
            contextLabel.centerYAnchor.constraint(equalTo: contextHost.view.centerYAnchor),
            contextLabel.leadingAnchor.constraint(equalTo: contextHost.view.leadingAnchor, constant: 16),
            contextLabel.trailingAnchor.constraint(equalTo: contextHost.view.trailingAnchor, constant: -16),
        ])
        stack.addArrangedSubview(contextBox)
        button("Over current context, in the box") { [unowned self] in
            let vc = DemoContentViewController(title: "In context", color: .systemPurple, compact: true)
            vc.modalPresentationStyle = .overCurrentContext
            vc.modalTransitionStyle = .crossDissolve
            self.contextHost.present(vc, animated: true)
        }

        section("Popover")
        popoverButton = button("Popover (a sheet in compact widths)") { [unowned self] in self.presentPopover(keep: false) }
        keptPopoverButton = button("Popover that stays a popover") { [unowned self] in self.presentPopover(keep: true) }

        section("Custom transitions")
        button("Fade, swipe down to dismiss interactively") { [unowned self] in
            let vc = DemoContentViewController(title: "Custom fade", color: .systemPink, interactiveDismissal: self.fade)
            vc.modalPresentationStyle = .fullScreen
            vc.transitioningDelegate = self.fade
            self.present(vc, animated: true)
        }
        button("Custom presentation controller") { [unowned self] in
            let vc = DemoContentViewController(title: "Bottom card", color: .systemGreen, compact: true)
            vc.modalPresentationStyle = .custom
            vc.transitioningDelegate = DemoCardTransitioning.shared
            self.present(vc, animated: true)
        }
        button("Push with a custom navigation transition") { [unowned self] in
            guard let nav = self.navigationController else { return }
            let previous = nav.delegate
            let pushed = DemoContentViewController(title: "Faded in", color: .systemMint, compact: true)
            pushed.onDisappear = { [weak nav] in if nav?.delegate === self.fade { nav?.delegate = previous } }
            nav.delegate = self.fade
            nav.pushViewController(pushed, animated: true)
        }

        section("Alerts")
        button("Alert") { [unowned self] in
            let alert = UIAlertController(title: "Delete photo?", message: "This photo will be deleted from all your devices.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [unowned self] _ in self.report("Alert: Cancel") })
            alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { [unowned self] _ in self.report("Alert: Delete") })
            self.present(alert, animated: true)
        }
        button("Alert with text fields") { [unowned self] in
            let alert = UIAlertController(title: "Sign in", message: "Enter your name and password.", preferredStyle: .alert)
            alert.addTextField { $0.placeholder = "Name" }
            alert.addTextField { $0.placeholder = "Password"; $0.isSecureTextEntry = true }
            let ok = UIAlertAction(title: "Sign In", style: .default) { [unowned self, unowned alert] _ in
                self.report("Signed in as \(alert.textFields?.first?.text ?? "")")
            }
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            alert.addAction(ok)
            alert.preferredAction = ok
            self.present(alert, animated: true)
        }
        button("Alert with stacked actions") { [unowned self] in
            let alert = UIAlertController(title: "Save changes?", message: nil, preferredStyle: .alert)
            for title in ["Save", "Save as Copy", "Discard"] {
                alert.addAction(UIAlertAction(title: title, style: title == "Discard" ? .destructive : .default) { [unowned self] _ in self.report("Alert: \(title)") })
            }
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [unowned self] _ in self.report("Alert: Cancel") })
            self.present(alert, animated: true)
        }
        button("Action sheet") { [unowned self] in
            let sheet = UIAlertController(title: "Share photo", message: "Choose where it goes.", preferredStyle: .actionSheet)
            for title in ["Messages", "Mail", "Copy Link"] {
                sheet.addAction(UIAlertAction(title: title, style: .default) { [unowned self] _ in self.report("Action sheet: \(title)") })
            }
            sheet.addAction(UIAlertAction(title: "Delete", style: .destructive) { [unowned self] _ in self.report("Action sheet: Delete") })
            sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [unowned self] _ in self.report("Action sheet: Cancel") })
            sheet.popoverPresentationController?.sourceView = self.popoverButton
            self.present(sheet, animated: true)
        }
        button("Deprecated UIAlertView") { [unowned self] in
            let alert = UIAlertView(title: "Rename", message: "Enter a new name.", delegate: self,
                                    cancelButtonTitle: "Cancel", otherButtonTitles: "Rename")
            alert.alertViewStyle = .plainTextInput
            alert.textField(at: 0)?.placeholder = "Name"
            alert.show()
        }

        section("Sharing")
        button("Share sheet") { [unowned self] in
            let share = UIActivityViewController(activityItems: ["Made with AndroidKit", URL(string: "https://swift.org")!], applicationActivities: nil)
            share.completionWithItemsHandler = { [weak self] _, completed, _, _ in self?.report("Share sheet closed (shown: \(completed))") }
            self.present(share, animated: true)
        }
    }

    // MARK: Presentations

    private func presentDetentSheet() {
        let vc = DemoListViewController()
        guard let sheet = vc.sheetPresentationController else { return }
        sheet.detents = [.medium(), .large()]
        sheet.prefersGrabberVisible = true
        sheet.largestUndimmedDetentIdentifier = .medium
        sheet.delegate = self
        present(vc, animated: true)
    }

    private func presentPopover(keep: Bool) {
        let vc = DemoContentViewController(title: keep ? "Popover" : "Adaptive popover", color: .systemYellow, compact: true)
        vc.modalPresentationStyle = .popover
        vc.preferredContentSize = CGSize(width: 280, height: 220)
        if let popover = vc.popoverPresentationController {
            // Anchored to the button that was tapped.
            let source = keep ? keptPopoverButton : popoverButton
            popover.sourceView = source
            popover.sourceRect = source?.bounds ?? .zero
            popover.permittedArrowDirections = [.up, .down]
            popover.delegate = keep ? self : nil
        }
        present(vc, animated: true)
    }

    // MARK: Delegates

    func adaptivePresentationStyle(for controller: UIPresentationController, traitCollection: UITraitCollection) -> UIModalPresentationStyle {
        .none
    }

    func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
        let alert = UIAlertController(title: "Discard changes?", message: nil, preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "Discard", style: .destructive) { [weak presentationController] _ in
            presentationController?.presentedViewController.dismiss(animated: true)
        })
        alert.addAction(UIAlertAction(title: "Keep Editing", style: .cancel))
        presentationController.presentedViewController.present(alert, animated: true)
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        report("Swiped away")
    }

    func sheetPresentationControllerDidChangeSelectedDetentIdentifier(_ sheetPresentationController: UISheetPresentationController) {
        report("Detent: \(sheetPresentationController.selectedDetentIdentifier?.rawValue.split(separator: ".").last ?? "none")")
    }

    // MARK: Helpers

    private func report(_ text: String) { status.text = text }

    private func section(_ title: String) {
        let label = UILabel()
        label.text = title.uppercased()
        // Read (and found by search) as written, not spelled out in capitals.
        label.accessibilityLabel = title
        label.font = .preferredFont(forTextStyle: .caption1)
        label.textColor = .secondaryLabel
        label.accessibilityTraits = .header
        stack.setCustomSpacing(18, after: stack.arrangedSubviews.last ?? status)
        stack.addArrangedSubview(label)
    }

    @discardableResult
    private func button(_ title: String, action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .system)
        b.setTitle(title, for: .normal)
        b.titleLabel?.font = .preferredFont(forTextStyle: .body)
        b.contentHorizontalAlignment = .leading
        b.backgroundColor = .secondarySystemBackground
        b.layer.cornerRadius = 10
        b.contentEdgeInsets = UIEdgeInsets(top: 12, left: 14, bottom: 12, right: 14)
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        stack.addArrangedSubview(b)
        return b
    }
}

/// What the demo presents: a title, a Dismiss button, a button that presents another sheet on top and one
/// that dismisses the whole chain.
final class DemoContentViewController: UIViewController {
    private let color: UIColor
    private let translucent: Bool
    private let compact: Bool
    private weak var interactive: DemoFadeTransition?
    var onDisappear: (() -> Void)?

    init(title: String, color: UIColor, translucent: Bool = false, compact: Bool = false, interactiveDismissal: DemoFadeTransition? = nil) {
        self.color = color
        self.translucent = translucent
        self.compact = compact
        self.interactive = interactiveDismissal
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = translucent ? color.withAlphaComponent(0.85) : color
        let label = UILabel()
        label.text = title
        label.font = .preferredFont(forTextStyle: compact ? .headline : .largeTitle)
        label.textColor = .white
        label.textAlignment = .center
        label.numberOfLines = 0
        label.accessibilityTraits = .header
        let dismiss = UIButton(type: .system)
        dismiss.setTitle("Dismiss", for: .normal)
        dismiss.setTitleColor(.white, for: .normal)
        dismiss.titleLabel?.font = .boldSystemFont(ofSize: 18)
        dismiss.addAction(UIAction { [weak self] _ in self?.dismiss(animated: true) }, for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [label, dismiss])
        if !compact {
            let another = UIButton(type: .system)
            another.setTitle("Present a sheet on top", for: .normal)
            another.setTitleColor(.white, for: .normal)
            another.addAction(UIAction { [weak self] _ in
                self?.present(DemoContentViewController(title: "On top", color: .systemBrown), animated: true)
            }, for: .touchUpInside)
            stack.addArrangedSubview(another)
            // Dismissing from the bottom of a chain takes every controller above along; the top one animates.
            let all = UIButton(type: .system)
            all.setTitle("Dismiss everything", for: .normal)
            all.setTitleColor(.white, for: .normal)
            all.addAction(UIAction { [weak self] _ in
                self?.view.window?.rootViewController?.dismiss(animated: true)
            }, for: .touchUpInside)
            stack.addArrangedSubview(all)
        }
        if interactive != nil {
            let hint = UILabel()
            hint.text = "Drag down anywhere to dismiss; let go early to cancel."
            hint.textColor = .white
            hint.numberOfLines = 0
            hint.textAlignment = .center
            hint.font = .preferredFont(forTextStyle: .footnote)
            stack.addArrangedSubview(hint)
            view.addGestureRecognizer(UIPanGestureRecognizer { [weak self] in self?.pan($0 as! UIPanGestureRecognizer) })
        }
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
        ])
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        onDisappear?()
    }

    private func pan(_ g: UIPanGestureRecognizer) {
        guard let fade = interactive else { return }
        let progress = max(0, min(1, g.translation(in: view).y / max(1, view.bounds.height * 0.6)))
        switch g.state {
        case .began:
            fade.interaction = UIPercentDrivenInteractiveTransition()
            dismiss(animated: true)
        case .changed:
            fade.interaction?.update(progress)
        case .ended, .cancelled:
            if progress > 0.35 || g.velocity(in: view).y > 800 { fade.interaction?.finish() } else { fade.interaction?.cancel() }
            fade.interaction = nil
        default:
            break
        }
    }
}

/// A list in a sheet with detents: dragging it at the top moves the sheet.
final class DemoListViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Detents"
        view.backgroundColor = .systemBackground
        let scroll = UIScrollView()
        scroll.alwaysBounceVertical = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        let stack = UIStackView()
        stack.axis = .vertical
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.topAnchor, constant: 16),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
        ])
        let header = UILabel()
        header.text = "Drag the grabber between medium and large. The list scrolls once the sheet is large; pulled down at its top, it moves the sheet."
        header.numberOfLines = 0
        header.font = .preferredFont(forTextStyle: .subheadline)
        header.textColor = .secondaryLabel
        stack.addArrangedSubview(header)
        for i in 1...30 {
            let row = UILabel()
            row.text = "Row \(i)"
            row.font = .preferredFont(forTextStyle: .body)
            row.heightAnchor.constraint(equalToConstant: 44).isActive = true
            stack.addArrangedSubview(row)
        }
    }
}

/// A cross-fade for presentations and navigation pushes, interactive while `interaction` is set.
final class DemoFadeTransition: NSObject, UIViewControllerTransitioningDelegate, UIViewControllerAnimatedTransitioning,
    UINavigationControllerDelegate {
    var interaction: UIPercentDrivenInteractiveTransition?

    func transitionDuration(using transitionContext: (any UIViewControllerContextTransitioning)?) -> TimeInterval { 0.35 }

    func animateTransition(using ctx: any UIViewControllerContextTransitioning) {
        let to = ctx.view(forKey: .to), from = ctx.view(forKey: .from)
        if let to, let vc = ctx.viewController(forKey: .to) {
            ctx.containerView.addSubview(to)
            to.frame = ctx.finalFrame(for: vc) == .zero ? ctx.containerView.bounds : ctx.finalFrame(for: vc)
            to.alpha = 0
            to.transform = CGAffineTransform(scaleX: 0.92, y: 0.92)
        }
        UIView.animate(withDuration: transitionDuration(using: ctx), delay: 0, options: [.curveEaseInOut], animations: {
            to?.alpha = 1
            to?.transform = .identity
            from?.alpha = 0
            from?.transform = CGAffineTransform(scaleX: 0.92, y: 0.92)
        }, completion: { _ in
            from?.transform = .identity
            if ctx.transitionWasCancelled { from?.alpha = 1 }
            ctx.completeTransition(!ctx.transitionWasCancelled)
        })
    }

    func animationController(forPresented presented: UIViewController, presenting: UIViewController, source: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? { self }
    func animationController(forDismissed dismissed: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? { self }
    func interactionControllerForDismissal(using animator: any UIViewControllerAnimatedTransitioning) -> (any UIViewControllerInteractiveTransitioning)? { interaction }

    func navigationController(_ navigationController: UINavigationController, animationControllerFor operation: UINavigationController.Operation,
                              from fromVC: UIViewController, to toVC: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? { self }
}

/// A presentation controller that shows the presented view as a card at the bottom, over a dimmed backdrop
/// that dismisses it when tapped.
final class DemoCardPresentationController: UIPresentationController {
    private let dimming = UIView()

    override var frameOfPresentedViewInContainerView: CGRect {
        guard let container = containerView else { return .zero }
        let b = container.bounds.inset(by: container.safeAreaInsets)
        let height: CGFloat = 260
        return CGRect(x: b.minX + 12, y: b.maxY - height - 12, width: b.width - 24, height: height)
    }

    override func presentationTransitionWillBegin() {
        guard let container = containerView else { return }
        dimming.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        dimming.alpha = 0
        dimming.frame = container.bounds
        dimming.addGestureRecognizer(UITapGestureRecognizer { [weak self] _ in self?.presentedViewController.dismiss(animated: true) })
        container.insertSubview(dimming, at: 0)
        presentedView?.layer.cornerRadius = 20
        presentedView?.clipsToBounds = true
        presentedViewController.transitionCoordinator?.animate(alongsideTransition: { _ in self.dimming.alpha = 1 })
    }

    override func dismissalTransitionWillBegin() {
        presentedViewController.transitionCoordinator?.animate(alongsideTransition: { _ in self.dimming.alpha = 0 })
    }

    override func containerViewWillLayoutSubviews() {
        super.containerViewWillLayoutSubviews()
        dimming.frame = containerView?.bounds ?? .zero
        presentedView?.frame = frameOfPresentedViewInContainerView
    }
}

final class DemoCardTransitioning: NSObject, UIViewControllerTransitioningDelegate {
    static let shared = DemoCardTransitioning()
    func presentationController(forPresented presented: UIViewController, presenting: UIViewController?, source: UIViewController) -> UIPresentationController? {
        DemoCardPresentationController(presentedViewController: presented, presenting: presenting)
    }
}

extension PresentationDemoViewController: UIAlertViewDelegate {
    func alertView(_ alertView: UIAlertView, clickedButtonAt buttonIndex: Int) {
        report(buttonIndex == alertView.cancelButtonIndex ? "UIAlertView: Cancel"
            : "UIAlertView: renamed to \(alertView.textField(at: 0)?.text ?? "")")
    }
}
