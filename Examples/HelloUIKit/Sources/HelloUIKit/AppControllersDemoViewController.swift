#if os(Android)
import UIKit

/// App-level controllers: the status bar and immersive mode from view controller preferences, a storyboard
/// registered in code with a segue run from code, the color picker from a color well, a popover with a custom
/// background view, bar button item badges, a panel styled by appearance proxies, and keyboard shortcuts (hold
/// Ctrl on a hardware keyboard to see them listed).
final class AppControllersDemoViewController: UIViewController, SelectorPerforming {
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let statusLabel = UILabel()
    private let colorWell = UIColorWell()
    private let swatch = UIView()
    private var hidesStatusBar = false
    private var immersive = false
    private var inboxCount = 3
    private let panelRow = UIStackView()
    private var usesWarmTheme = false
    private lazy var inboxItem = UIBarButtonItem(image: UIImage(systemName: "tray"), style: .plain, target: nil, action: nil)
    private lazy var alertsItem = UIBarButtonItem(image: UIImage(systemName: "bell"), style: .plain, target: nil, action: nil)

    override var prefersStatusBarHidden: Bool { hidesStatusBar || immersive }
    override var prefersHomeIndicatorAutoHidden: Bool { immersive }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { immersive ? [.left, .right] : [] }

    override var keyCommands: [UIKeyCommand]? {
        [
            UIKeyCommand(title: "Toggle Status Bar", action: "toggleStatusBar:", input: "b", modifierFlags: .command),
            UIKeyCommand(title: "Immersive Mode", action: "toggleImmersive:", input: "i", modifierFlags: .command),
            UIKeyCommand(title: "Add to Inbox", action: "addToInbox:", input: "n", modifierFlags: [.command, .shift]),
            UIKeyCommand(title: "Show Card", action: "showCard:", input: UIKeyCommand.inputRightArrow, modifierFlags: .command),
        ]
    }

    func perform(_ selector: Selector, with sender: Any?) {
        switch selector {
        case "toggleStatusBar:": toggleStatusBar()
        case "toggleImmersive:": toggleImmersive()
        case "addToInbox:": addToInbox()
        case "showCard:": performSegue(withIdentifier: "showCard", sender: nil)
        case "doneWithCard:": statusLabel.text = "Unwound from the card"
        case "resetDemo:":
            inboxCount = 0
            updateBadges()
            statusLabel.text = "Reset from the main menu's shortcut"
        default: break
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "App Controllers"
        view.backgroundColor = .systemGroupedBackground
        registerStoryboard()

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        stack.axis = .vertical
        stack.spacing = 12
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
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -16),
        ])

        statusLabel.numberOfLines = 0
        statusLabel.font = .preferredFont(forTextStyle: .footnote)
        statusLabel.textColor = .secondaryLabel
        statusLabel.text = "Hold Ctrl on a hardware keyboard to list the shortcuts."
        stack.addArrangedSubview(statusLabel)

        stack.addArrangedSubview(section("System bars"))
        stack.addArrangedSubview(row([
            button("Toggle status bar") { [weak self] in self?.toggleStatusBar() },
            button("Immersive mode") { [weak self] in self?.toggleImmersive() },
        ]))

        stack.addArrangedSubview(section("Storyboard"))
        stack.addArrangedSubview(row([
            button("Instantiate card") { [weak self] in
                let board = UIStoryboard(name: "Demo", bundle: nil)
                let card = board.instantiateViewController(withIdentifier: "card")
                self?.navigationController?.pushViewController(card, animated: true)
            },
            button("Perform segue") { [weak self] in self?.performSegue(withIdentifier: "showCard", sender: nil) },
        ]))

        stack.addArrangedSubview(section("Color"))
        colorWell.selectedColor = .systemTeal
        colorWell.title = "Card Color"
        colorWell.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            swatch.backgroundColor = colorWell.selectedColor
        }, for: .valueChanged)
        swatch.backgroundColor = .systemTeal
        swatch.layer.cornerRadius = 8
        swatch.heightAnchor.constraint(equalToConstant: 32).isActive = true
        let wellRow = UIStackView(arrangedSubviews: [colorWell, swatch])
        wellRow.spacing = 16
        wellRow.alignment = .center
        colorWell.widthAnchor.constraint(equalToConstant: 44).isActive = true
        colorWell.heightAnchor.constraint(equalToConstant: 44).isActive = true
        stack.addArrangedSubview(wellRow)

        stack.addArrangedSubview(section("Popover"))
        let popoverButton = UIButton(type: .system)
        popoverButton.setTitle("Popover with custom background", for: .normal)
        popoverButton.addAction(UIAction { [weak self, weak popoverButton] _ in
            guard let self, let popoverButton else { return }
            showPopover(from: popoverButton)
        }, for: .touchUpInside)
        stack.addArrangedSubview(popoverButton)

        stack.addArrangedSubview(section("Badges"))
        stack.addArrangedSubview(row([
            button("Add to inbox") { [weak self] in self?.addToInbox() },
            button("Clear") { [weak self] in
                self?.inboxCount = 0
                self?.updateBadges()
            },
        ]))

        stack.addArrangedSubview(section("Appearance proxies"))
        stack.addArrangedSubview(panelRow)
        stack.addArrangedSubview(button("Change theme") { [weak self] in
            guard let self else { return }
            usesWarmTheme.toggle()
            showThemedPanel()
        })
        showThemedPanel()

        inboxItem.accessibilityLabel = "Inbox"
        alertsItem.accessibilityLabel = "Alerts"
        navigationItem.rightBarButtonItems = [inboxItem, alertsItem]
        updateBadges()

        // A main menu command: performed from a hardware keyboard and listed with the shortcuts.
        UIMainMenuSystem.shared.setBuildConfiguration(UIMainMenuSystem.Configuration()) { builder in
            let refresh = UIKeyCommand(title: "Reset Demo", action: "resetDemo:", input: "r", modifierFlags: .command)
            builder.insertChild(UIMenu(title: "", options: .displayInline, children: [refresh]), atStartOfMenu: .file)
        }
    }

    private func registerStoryboard() {
        guard !UIStoryboard.isRegistered(name: "Demo") else { return }
        UIStoryboard.register(name: "Demo", initialViewControllerIdentifier: "card") { board in
            board.viewController("card") { CardViewController() }
            board.unwindSegue("done", from: "card", action: "doneWithCard:")
        }
    }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        if let card = segue.destination as? CardViewController {
            card.cardColor = colorWell.selectedColor ?? .systemTeal
            statusLabel.text = "Prepared segue '\(segue.identifier ?? "")'"
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // The segue runs from this controller: its destination comes from the storyboard.
        if registeredSegue == false {
            registerSegue(withIdentifier: "showCard", kind: .show) {
                UIStoryboard(name: "Demo", bundle: nil).instantiateViewController(withIdentifier: "card")
            }
            registeredSegue = true
        }
    }
    private var registeredSegue = false

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent {
            hidesStatusBar = false
            immersive = false
            setNeedsStatusBarAppearanceUpdate()
            setNeedsUpdateOfHomeIndicatorAutoHidden()
        }
    }

    private func toggleStatusBar() {
        hidesStatusBar.toggle()
        setNeedsStatusBarAppearanceUpdate()
        statusLabel.text = hidesStatusBar ? "Status bar hidden" : "Status bar shown"
    }

    private func toggleImmersive() {
        immersive.toggle()
        setNeedsStatusBarAppearanceUpdate()
        setNeedsUpdateOfHomeIndicatorAutoHidden()
        setNeedsUpdateOfScreenEdgesDeferringSystemGestures()
        statusLabel.text = immersive ? "Immersive: swipe from an edge to show the bars for a moment" : "Immersive mode off"
    }

    private func addToInbox() {
        inboxCount += 1
        updateBadges()
    }

    private func updateBadges() {
        inboxItem.badge = inboxCount > 0 ? .count(inboxCount) : nil
        alertsItem.badge = inboxCount > 5 ? .string("!") : .indicator()
    }

    /// Styles the panel and what it contains through appearance proxies, then shows a new one: views take the
    /// proxies' values as they enter a window. The proxies are scoped to the panel, so other screens keep their look.
    private func showThemedPanel() {
        let accent: UIColor = usesWarmTheme ? .systemOrange : .systemIndigo
        ThemedPanel.appearance().backgroundColor = accent.withAlphaComponent(0.15)
        ThemedPanel.appearance(for: UITraitCollection(userInterfaceStyle: .dark)).backgroundColor = accent.withAlphaComponent(0.4)
        UILabel.appearance(whenContainedInInstancesOf: [ThemedPanel.self]).textColor = accent
        UISwitch.appearance(whenContainedInInstancesOf: [ThemedPanel.self]).onTintColor = accent
        let slider = UISlider.appearance(whenContainedInInstancesOf: [ThemedPanel.self])
        slider.minimumTrackTintColor = accent
        slider.thumbTintColor = accent

        panelRow.arrangedSubviews.forEach { $0.removeFromSuperview() }
        panelRow.addArrangedSubview(ThemedPanel())
    }

    private func showPopover(from source: UIView) {
        let content = UIViewController()
        let label = UILabel()
        label.text = "A popover drawn by a\nUIPopoverBackgroundView subclass."
        label.numberOfLines = 0
        label.textAlignment = .center
        label.textColor = .white
        label.translatesAutoresizingMaskIntoConstraints = false
        content.view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: content.view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: content.view.centerYAnchor),
        ])
        content.preferredContentSize = CGSize(width: 320, height: 120)
        content.modalPresentationStyle = .popover
        guard let popover = content.popoverPresentationController else { return }
        popover.sourceView = source
        popover.sourceRect = source.bounds
        popover.popoverBackgroundViewClass = RibbonPopoverBackground.self
        popover.delegate = self
        present(content, animated: true)
    }

    private func section(_ title: String) -> UILabel {
        let label = UILabel()
        label.text = title.uppercased()
        // Read (and found by search) as written, not spelled out in capitals.
        label.accessibilityLabel = title
        label.accessibilityTraits = .header
        label.font = .preferredFont(forTextStyle: .caption1)
        label.textColor = .secondaryLabel
        return label
    }

    private func button(_ title: String, _ action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .system)
        b.setTitle(title, for: .normal)
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return b
    }

    private func row(_ views: [UIView]) -> UIStackView {
        let r = UIStackView(arrangedSubviews: views)
        r.axis = .horizontal
        r.distribution = .fillEqually
        r.spacing = 12
        return r
    }
}

extension AppControllersDemoViewController: UIPopoverPresentationControllerDelegate {
    /// Keeps the popover a popover on a phone.
    func adaptivePresentationStyle(for controller: UIPresentationController, traitCollection: UITraitCollection) -> UIModalPresentationStyle {
        .none
    }
}

/// A card scene from the registered storyboard; its Done button runs the storyboard's unwind segue.
private final class CardViewController: UIViewController {
    var cardColor: UIColor = .systemTeal

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Card"
        view.backgroundColor = .systemBackground
        let card = UIView()
        card.backgroundColor = cardColor
        card.layer.cornerRadius = 16
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)
        let label = UILabel()
        label.text = "From storyboard 'Demo'\nidentifier '\(storyboardIdentifierText)'"
        label.numberOfLines = 0
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(label)
        let done = UIButton(type: .system)
        done.setTitle("Done (unwind)", for: .normal)
        done.addAction(UIAction { [weak self] _ in self?.performSegue(withIdentifier: "done", sender: nil) }, for: .touchUpInside)
        done.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(done)
        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            card.widthAnchor.constraint(equalToConstant: 260),
            card.heightAnchor.constraint(equalToConstant: 160),
            label.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            done.topAnchor.constraint(equalTo: card.bottomAnchor, constant: 24),
            done.centerXAnchor.constraint(equalTo: view.centerXAnchor),
        ])
    }

    private var storyboardIdentifierText: String { storyboard == nil ? "none" : "card" }
}

/// Controls with no colors of their own, except the last switch, which keeps the one it's given.
private final class ThemedPanel: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 12
        let label = UILabel()
        label.text = "Styled by proxies"
        let on = UISwitch(), own = UISwitch()
        on.isOn = true
        own.isOn = true
        own.onTintColor = .systemGreen
        let slider = UISlider()
        slider.value = 0.6
        let top = UIStackView(arrangedSubviews: [label, on, own])
        top.alignment = .center
        top.spacing = 12
        let rows = UIStackView(arrangedSubviews: [top, slider])
        rows.axis = .vertical
        rows.spacing = 12
        rows.translatesAutoresizingMaskIntoConstraints = false
        addSubview(rows)
        NSLayoutConstraint.activate([
            rows.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            rows.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            rows.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            rows.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// A popover background: an indigo bubble with a wide, short arrow.
private final class RibbonPopoverBackground: UIPopoverBackgroundView {
    private let bubble = UIView()
    private let arrow = CAShapeLayer()

    override class func arrowBase() -> CGFloat { 36 }
    override class func arrowHeight() -> CGFloat { 14 }
    override class func contentViewInsets() -> UIEdgeInsets { UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8) }
    override class var wantsDefaultContentAppearance: Bool { false }

    required init(frame: CGRect) {
        super.init(frame: frame)
        bubble.backgroundColor = .systemIndigo
        bubble.layer.cornerRadius = 18
        addSubview(bubble)
        arrow.fillColor = UIColor.systemIndigo.cgColor
        layer.addSublayer(arrow)
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = Self.arrowHeight(), base = Self.arrowBase()
        var bubbleFrame = bounds
        let path = UIBezierPath()
        switch arrowDirection {
        case .down:
            bubbleFrame.size.height -= h
            let x = bounds.midX + arrowOffset
            path.move(to: CGPoint(x: x - base / 2, y: bubbleFrame.maxY))
            path.addLine(to: CGPoint(x: x, y: bounds.maxY))
            path.addLine(to: CGPoint(x: x + base / 2, y: bubbleFrame.maxY))
        case .left:
            bubbleFrame.origin.x += h; bubbleFrame.size.width -= h
            let y = bounds.midY + arrowOffset
            path.move(to: CGPoint(x: h, y: y - base / 2))
            path.addLine(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: h, y: y + base / 2))
        case .right:
            bubbleFrame.size.width -= h
            let y = bounds.midY + arrowOffset
            path.move(to: CGPoint(x: bubbleFrame.maxX, y: y - base / 2))
            path.addLine(to: CGPoint(x: bounds.maxX, y: y))
            path.addLine(to: CGPoint(x: bubbleFrame.maxX, y: y + base / 2))
        default:
            bubbleFrame.origin.y += h; bubbleFrame.size.height -= h
            let x = bounds.midX + arrowOffset
            path.move(to: CGPoint(x: x - base / 2, y: h))
            path.addLine(to: CGPoint(x: x, y: 0))
            path.addLine(to: CGPoint(x: x + base / 2, y: h))
        }
        path.close()
        bubble.frame = bubbleFrame
        arrow.path = path.cgPath
    }
}
#endif
