import UIKit

/// Interaction: gesture recognizers with a live readout of their states, a context menu with a lifted
/// preview, buttons and a bar button item with menus, the text edit menu and selection handles, haptics,
/// and keyboard shortcuts (Ctrl+R resets the readout, Tab moves between the text fields).
final class InteractionDemoViewController: UIViewController, UIGestureRecognizerDelegate {
    private let pad = UIView()
    private let padLabel = UILabel()
    private let edgeLabel = UILabel()
    private var lines: [String: String] = [:]
    private let card = UIView()
    private let menuLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Interaction"
        view.backgroundColor = .systemGroupedBackground

        let sortMenu = UIMenu(title: "Sort By", options: .singleSelection, children: [
            UIAction(title: "Name", state: .on) { [weak self] _ in self?.note("Sorted by name") },
            UIAction(title: "Date") { [weak self] _ in self?.note("Sorted by date") },
        ])
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Sort", menu: sortMenu)

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.alwaysBounceVertical = true
        view.addSubview(scroll)
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -16),
        ])

        stack.addArrangedSubview(header("Gestures"))
        stack.addArrangedSubview(makePad())
        stack.addArrangedSubview(header("Context menu (press and hold the card)"))
        stack.addArrangedSubview(makeCard())
        stack.addArrangedSubview(header("Menus"))
        stack.addArrangedSubview(makeMenuButtons())
        menuLabel.font = .preferredFont(forTextStyle: .footnote)
        menuLabel.textColor = .secondaryLabel
        menuLabel.text = "Choose something from a menu"
        stack.addArrangedSubview(menuLabel)
        stack.addArrangedSubview(header("Edit menu (double tap or press and hold a word)"))
        stack.addArrangedSubview(makeText())
        stack.addArrangedSubview(header("Haptics"))
        stack.addArrangedSubview(makeHaptics())

        // The screen edge pan reports from the screen's right edge; the left one belongs to the navigation
        // controller's back swipe, which takes it first, as on iOS.
        let edge = UIScreenEdgePanGestureRecognizer { [weak self] g in
            self?.show("Edge pan", "\(g.state.name) x \(Int(g.location(in: self?.view).x))")
        }
        edge.edges = .right
        view.addGestureRecognizer(edge)
        addKeyCommand(UIKeyCommand(title: "Reset", action: "reset:", input: "r", modifierFlags: .command))
    }

    #if !os(Android)
    @objc(reset:)
    #endif
    func reset(_ sender: Any?) {
        lines = [:]
        render()
        note("Reset with a keyboard shortcut")
    }

    // MARK: Sections

    private func header(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text.uppercased()
        // Read (and found by search) as written, not spelled out in capitals.
        label.accessibilityLabel = text
        label.accessibilityTraits = .header
        label.font = .systemFont(ofSize: 13)
        label.textColor = .secondaryLabel
        return label
    }

    private func makePad() -> UIView {
        pad.backgroundColor = .secondarySystemGroupedBackground
        pad.layer.cornerRadius = 12
        pad.heightAnchor.constraint(equalToConstant: 260).isActive = true
        padLabel.numberOfLines = 0
        padLabel.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        padLabel.textColor = .label
        padLabel.translatesAutoresizingMaskIntoConstraints = false
        pad.addSubview(padLabel)
        NSLayoutConstraint.activate([
            padLabel.topAnchor.constraint(equalTo: pad.topAnchor, constant: 12),
            padLabel.leadingAnchor.constraint(equalTo: pad.leadingAnchor, constant: 12),
            padLabel.trailingAnchor.constraint(equalTo: pad.trailingAnchor, constant: -12),
        ])

        let single = UITapGestureRecognizer { [weak self] _ in self?.show("Tap", "recognized") }
        let double = UITapGestureRecognizer { [weak self] _ in self?.show("Double tap", "recognized") }
        double.numberOfTapsRequired = 2
        single.require(toFail: double)
        let long = UILongPressGestureRecognizer { [weak self] g in self?.show("Long press", g.state.name) }
        let swipe = UISwipeGestureRecognizer { [weak self] _ in self?.show("Swipe", "left") }
        swipe.direction = .left
        let pinch = UIPinchGestureRecognizer { [weak self] g in
            self?.show("Pinch", "\(g.state.name) scale \(String(format: "%.2f", (g as! UIPinchGestureRecognizer).scale))")
        }
        let rotation = UIRotationGestureRecognizer { [weak self] g in
            let r = (g as! UIRotationGestureRecognizer).rotation
            self?.show("Rotation", "\(g.state.name) \(Int(r * 180 / .pi))°")
        }
        pinch.delegate = self
        rotation.delegate = self
        for g in [single, double, long, swipe, pinch, rotation] { pad.addGestureRecognizer(g) }
        render()
        return pad
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        (gestureRecognizer is UIPinchGestureRecognizer && other is UIRotationGestureRecognizer)
            || (gestureRecognizer is UIRotationGestureRecognizer && other is UIPinchGestureRecognizer)
    }

    private func makeCard() -> UIView {
        card.backgroundColor = .systemIndigo
        card.layer.cornerRadius = 16
        card.heightAnchor.constraint(equalToConstant: 120).isActive = true
        let label = UILabel()
        label.text = "Photo card"
        label.textColor = .white
        label.font = .systemFont(ofSize: 22, weight: .bold)
        label.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: card.centerYAnchor),
        ])
        card.addInteraction(UIContextMenuInteraction(delegate: self))
        return card
    }

    private func makeMenuButtons() -> UIView {
        let pullDown = pill("Actions")
        pullDown.menu = UIMenu(children: [
            UIAction(title: "Copy Link") { [weak self] _ in self?.note("Copied link") },
            UIMenu(title: "More", children: [
                UIAction(title: "Rename") { [weak self] _ in self?.note("Rename") },
                UIAction(title: "Duplicate") { [weak self] _ in self?.note("Duplicate") },
            ]),
            UIMenu(options: .displayInline, children: [
                UIAction(title: "Delete", attributes: .destructive) { [weak self] _ in self?.note("Deleted") },
            ]),
        ])
        pullDown.showsMenuAsPrimaryAction = true

        // A configured pop-up button shows the chevrons after its title, as on iOS.
        var popUpConfiguration = UIButton.Configuration.gray()
        popUpConfiguration.title = "Size"
        popUpConfiguration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = .systemFont(ofSize: 17, weight: .semibold)
            return attributes
        }
        let popUp = UIButton(configuration: popUpConfiguration)
        popUp.heightAnchor.constraint(equalToConstant: 44).isActive = true
        popUp.menu = UIMenu(children: ["Small", "Medium", "Large"].map { size in
            UIAction(title: size) { [weak self] _ in self?.note("Size: \(size)") }
        })
        popUp.showsMenuAsPrimaryAction = true
        popUp.changesSelectionAsPrimaryAction = true

        let row = UIStackView(arrangedSubviews: [pullDown, popUp])
        row.spacing = 12
        row.distribution = .fillEqually
        return row
    }

    private func pill(_ title: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        button.backgroundColor = .tertiarySystemFill
        button.layer.cornerRadius = 10
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        return button
    }

    private func makeText() -> UIView {
        let field = UITextField()
        field.borderStyle = .roundedRect
        field.text = "Select me with a double tap"
        let text = UITextView()
        text.font = .preferredFont(forTextStyle: .body)
        text.text = "Press and hold a word to select it, then drag the handles. The edit menu offers Cut, Copy, "
            + "Paste and Select All, as on iOS."
        text.layer.cornerRadius = 8
        text.heightAnchor.constraint(equalToConstant: 110).isActive = true
        let column = UIStackView(arrangedSubviews: [field, text])
        column.axis = .vertical
        column.spacing = 8
        return column
    }

    private func makeHaptics() -> UIView {
        let items: [(String, () -> Void)] = [
            ("Light", { UIImpactFeedbackGenerator(style: .light).impactOccurred() }),
            ("Heavy", { UIImpactFeedbackGenerator(style: .heavy).impactOccurred() }),
            ("Select", { UISelectionFeedbackGenerator().selectionChanged() }),
            ("Success", { UINotificationFeedbackGenerator().notificationOccurred(.success) }),
            ("Error", { UINotificationFeedbackGenerator().notificationOccurred(.error) }),
        ]
        let row = UIStackView(arrangedSubviews: items.map { title, play in
            let button = UIButton(type: .system)
            button.setTitle(title, for: .normal)
            button.addAction(UIAction { _ in play() }, for: .touchUpInside)
            return button
        })
        row.distribution = .fillEqually
        return row
    }

    // MARK: Readout

    private func show(_ gesture: String, _ text: String) {
        lines[gesture] = text
        render()
    }

    private func render() {
        let order = ["Tap", "Double tap", "Long press", "Swipe", "Pinch", "Rotation", "Edge pan"]
        padLabel.text = order.map { "\($0): \(lines[$0] ?? "–")" }.joined(separator: "\n")
    }

    private func note(_ text: String) { menuLabel.text = text }
}

extension InteractionDemoViewController: UIContextMenuInteractionDelegate {
    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            UIMenu(children: [
                UIAction(title: "Share") { _ in self?.note("Shared") },
                UIAction(title: "Favorite") { _ in self?.note("Favorited") },
                UIAction(title: "Delete", attributes: .destructive) { _ in self?.note("Deleted") },
            ])
        }
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration, animator: any UIContextMenuInteractionCommitAnimating) {
        note("Tapped the preview")
    }
}

private extension UIGestureRecognizer.State {
    var name: String {
        switch self {
        case .possible: "possible"
        case .began: "began"
        case .changed: "changed"
        case .ended: "ended"
        case .cancelled: "cancelled"
        case .failed: "failed"
        @unknown default: "?"
        }
    }
}

#if os(Android)
extension InteractionDemoViewController: SelectorPerforming {
    func perform(_ selector: Selector, with sender: Any?) {
        if selector == "reset:" { reset(sender) }
    }
}
#endif
