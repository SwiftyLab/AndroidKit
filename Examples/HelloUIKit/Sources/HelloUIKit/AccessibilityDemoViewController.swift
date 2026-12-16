import UIKit

/// Accessibility and keyboard focus: the live status of the system's accessibility features (turn TalkBack,
/// color correction, color inversion or the font size on and off and come back), an announcement that reports
/// when it finishes, an item with custom actions and a "rotor" that TalkBack lists as actions, a toolbar whose
/// buttons show the large content viewer at accessibility text sizes (long press them), and a grid that a
/// hardware keyboard moves through with Tab and the arrows, each tile drawing the focus halo.
final class AccessibilityDemoViewController: UIViewController {
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let statusLabel = UILabel()
    private let announcementLabel = UILabel()
    private let rotorLabel = UILabel()
    private let focusLabel = UILabel()
    private let toolbar = UIStackView()
    private var headings: [UILabel] = []
    private var observers: [NSObjectProtocol] = []
    private var typedObservers: [NotificationCenter.ObservationToken] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Accessibility"
        view.backgroundColor = .systemGroupedBackground

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(toolbar)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: toolbar.topAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -16),
            toolbar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            toolbar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            toolbar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            toolbar.heightAnchor.constraint(equalToConstant: 56),
        ])

        stack.addArrangedSubview(heading("Status"))
        statusLabel.numberOfLines = 0
        statusLabel.font = .preferredFont(forTextStyle: .footnote)
        stack.addArrangedSubview(statusLabel)

        stack.addArrangedSubview(heading("Announcements"))
        announcementLabel.numberOfLines = 0
        announcementLabel.font = .preferredFont(forTextStyle: .footnote)
        announcementLabel.text = "Finishes are reported while TalkBack runs."
        stack.addArrangedSubview(button("Announce something") {
            UIAccessibility.post(notification: .announcement, argument: "Hello from UIKit on Android")
        })
        stack.addArrangedSubview(announcementLabel)

        stack.addArrangedSubview(heading("Actions and rotor"))
        stack.addArrangedSubview(actionsCard())
        rotorLabel.numberOfLines = 0
        rotorLabel.font = .preferredFont(forTextStyle: .footnote)
        rotorLabel.text = "With TalkBack, open the card's actions: \"Next Headings\" moves to the next section title."
        stack.addArrangedSubview(rotorLabel)
        let code = UILabel()
        code.text = "Code: A1B2"
        code.accessibilityAttributedLabel = NSAttributedString(string: "Code A1B2", attributes: [
            .accessibilitySpeechSpellOut: true,
        ])
        stack.addArrangedSubview(code)

        stack.addArrangedSubview(heading("Keyboard focus"))
        focusLabel.numberOfLines = 0
        focusLabel.font = .preferredFont(forTextStyle: .footnote)
        focusLabel.text = "With a hardware keyboard, Tab moves between groups, the arrows move within one, and Enter activates."
        stack.addArrangedSubview(focusLabel)
        stack.addArrangedSubview(focusGrid(group: "letters", titles: ["A", "B", "C", "D", "E", "F"]))
        stack.addArrangedSubview(focusGrid(group: "numbers", titles: ["1", "2", "3"]))

        buildToolbar()

        observers = Self.statusNames.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateStatus() }
            }
        }
        // The typed messages follow the classic notifications.
        typedObservers.append(NotificationCenter.default.addObserver(of: UIAccessibility.self, for: .announcementDidFinish) { [weak self] message in
            self?.announcementLabel.text = "Finished \"\(message.announcement)\": \(message.wasSuccessful ? "spoken" : "interrupted")"
        })
        typedObservers.append(NotificationCenter.default.addObserver(of: UIFocusSystem.self, for: .didUpdate) { [weak self] message in
            let next = message.updateContext?.nextFocusedView?.accessibilityLabel ?? "nothing"
            self?.focusLabel.text = "Focused: \(next)"
        })
        updateStatus()
    }

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        for token in typedObservers { NotificationCenter.default.removeObserver(token) }
    }

    private static let statusNames: [Notification.Name] = [
        UIAccessibility.voiceOverStatusDidChangeNotification, UIAccessibility.switchControlStatusDidChangeNotification,
        UIAccessibility.reduceMotionStatusDidChangeNotification, UIAccessibility.boldTextStatusDidChangeNotification,
        UIAccessibility.grayscaleStatusDidChangeNotification, UIAccessibility.invertColorsStatusDidChangeNotification,
        UIAccessibility.differentiateWithoutColorDidChangeNotification, UIAccessibility.darkerSystemColorsStatusDidChangeNotification,
        UIAccessibility.closedCaptioningStatusDidChangeNotification, UIAccessibility.monoAudioStatusDidChangeNotification,
        UIAccessibility.speakScreenStatusDidChangeNotification, UIAccessibility.guidedAccessStatusDidChangeNotification,
        UIContentSizeCategory.didChangeNotification, UILargeContentViewerInteraction.enabledStatusDidChangeNotification,
    ]

    private func updateStatus() {
        func on(_ value: Bool) -> String { value ? "on" : "off" }
        statusLabel.text = """
        Screen reader (VoiceOver): \(on(UIAccessibility.isVoiceOverRunning))
        Switch Control: \(on(UIAccessibility.isSwitchControlRunning))
        Speak screen: \(on(UIAccessibility.isSpeakScreenEnabled))
        Reduce motion: \(on(UIAccessibility.isReduceMotionEnabled))
        Bold text: \(on(UIAccessibility.isBoldTextEnabled))
        Grayscale: \(on(UIAccessibility.isGrayscaleEnabled))
        Differentiate without color: \(on(UIAccessibility.shouldDifferentiateWithoutColor))
        Invert colors: \(on(UIAccessibility.isInvertColorsEnabled))
        Darker system colors: \(on(UIAccessibility.isDarkerSystemColorsEnabled))
        Closed captions: \(on(UIAccessibility.isClosedCaptioningEnabled))
        Mono audio: \(on(UIAccessibility.isMonoAudioEnabled))
        Guided Access (screen pinning): \(on(UIAccessibility.isGuidedAccessEnabled))
        Text size: \(traitCollection.preferredContentSizeCategory.rawValue)
        Large content viewer: \(on(UILargeContentViewerInteraction.isEnabled))
        """
    }

    // MARK: Actions and rotor

    /// A card with custom actions and a custom rotor over the section headings.
    private func actionsCard() -> UIView {
        let card = UILabel()
        card.text = "Message from Sam"
        card.textAlignment = .center
        card.backgroundColor = .secondarySystemGroupedBackground
        card.layer.cornerRadius = 10
        card.clipsToBounds = true
        card.heightAnchor.constraint(equalToConstant: 56).isActive = true
        card.isAccessibilityElement = true
        card.accessibilityLabel = "Message from Sam"
        card.accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: "Reply") { [weak self] _ in self?.rotorLabel.text = "Replied"; return true },
            UIAccessibilityCustomAction(name: "Archive") { [weak self] _ in self?.rotorLabel.text = "Archived"; return true },
        ]
        let rotor = UIAccessibilityCustomRotor(systemType: .heading) { [weak self] predicate in
            guard let self, !self.headings.isEmpty else { return nil }
            let current = self.headings.firstIndex { $0 === predicate.currentItem.targetElement } ?? -1
            let next = predicate.searchDirection == .next ? current + 1 : current - 1
            guard self.headings.indices.contains(next) else { return nil }
            self.rotorLabel.text = "Rotor moved to \(self.headings[next].text ?? "")"
            return UIAccessibilityCustomRotorItemResult(targetElement: self.headings[next], targetRange: nil)
        }
        card.accessibilityCustomRotors = [rotor]
        return card
    }

    // MARK: Large content viewer

    private func buildToolbar() {
        toolbar.axis = .horizontal
        toolbar.distribution = .fillEqually
        toolbar.backgroundColor = .secondarySystemBackground
        for (symbol, title) in [("square.and.arrow.up", "Share"), ("heart", "Favorite"), ("trash", "Delete"), ("gearshape", "Settings")] {
            let item = UIButton(type: .system)
            item.setImage(UIImage(systemName: symbol), for: .normal)
            item.accessibilityLabel = title
            item.showsLargeContentViewer = true
            item.largeContentTitle = title
            item.addAction(UIAction { [weak self] _ in self?.announcementLabel.text = "Tapped \(title)" }, for: .touchUpInside)
            toolbar.addArrangedSubview(item)
        }
        toolbar.addInteraction(UILargeContentViewerInteraction())
    }

    // MARK: Keyboard focus

    private func focusGrid(group: String, titles: [String]) -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 12
        row.distribution = .fillEqually
        row.focusGroupIdentifier = group
        for title in titles {
            let tile = FocusTile(type: .system)
            tile.backgroundColor = .secondarySystemGroupedBackground
            tile.layer.cornerRadius = 8
            tile.setTitle(title, for: .normal)
            tile.accessibilityLabel = "Tile \(title)"
            tile.addAction(UIAction { [weak self] _ in self?.focusLabel.text = "Activated tile \(title)" }, for: .primaryActionTriggered)
            tile.heightAnchor.constraint(equalToConstant: 48).isActive = true
            row.addArrangedSubview(tile)
        }
        return row
    }

    // MARK: Building blocks

    private func heading(_ title: String) -> UILabel {
        let label = UILabel()
        label.text = title.uppercased()
        label.font = .preferredFont(forTextStyle: .caption1)
        label.textColor = .secondaryLabel
        label.accessibilityTraits = .header
        label.accessibilityLabel = title
        headings.append(label)
        return label
    }

    private func button(_ title: String, _ action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.contentHorizontalAlignment = .leading
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }
}

/// A button the keyboard can focus (buttons aren't focusable by default, as on an iPad). The system halo
/// follows its corner radius.
private final class FocusTile: UIButton {
    override var canBecomeFocused: Bool { true }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        coordinator.addCoordinatedAnimations { [weak self] in
            guard let self else { return }
            self.backgroundColor = self.isFocused ? .systemBlue.withAlphaComponent(0.2) : .secondarySystemGroupedBackground
        }
    }
}
