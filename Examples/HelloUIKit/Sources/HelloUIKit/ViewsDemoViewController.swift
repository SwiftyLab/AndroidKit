import UIKit

/// Views and windows: snapshots of a live view, parallax from motion effects (tilt the device), hover effects
/// for a mouse or stylus, corner configurations and shapes, extra windows at different levels, shake to undo,
/// and the tint dimming a presented sheet applies to the views behind it.
final class ViewsDemoViewController: UIViewController {
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let source = UIView()
    private let snapshotRow = UIStackView()
    private let counterLabel = UILabel()
    private var counter = 0
    private var sourceIsTeal = false
    private var overlayWindows: [UIWindow] = []

    override var canBecomeFirstResponder: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Views"
        view.backgroundColor = .systemGroupedBackground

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

        addSnapshots()
        addParallax()
        addHover()
        addCorners()
        addWindows()
        addShakeToUndo()
        addTintDimming()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        becomeFirstResponder()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        overlayWindows.forEach { $0.isHidden = true }
        overlayWindows.removeAll()
    }

    // MARK: Snapshots

    private func addSnapshots() {
        stack.addArrangedSubview(section("Snapshots"))
        source.backgroundColor = .systemIndigo
        source.layer.cornerRadius = 12
        let label = UILabel()
        label.text = "Live view"
        label.textColor = .white
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        source.addSubview(label)
        source.heightAnchor.constraint(equalToConstant: 60).isActive = true
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: source.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: source.centerYAnchor),
        ])
        stack.addArrangedSubview(source)

        snapshotRow.spacing = 8
        snapshotRow.distribution = .fillEqually
        snapshotRow.heightAnchor.constraint(equalToConstant: 60).isActive = true
        stack.addArrangedSubview(snapshotRow)
        stack.addArrangedSubview(row([
            button("Snapshot view") { [weak self] in self?.takeSnapshotView() },
            button("Render image") { [weak self] in self?.renderImage() },
        ]))
    }

    private func takeSnapshotView() {
        sourceIsTeal.toggle()
        source.backgroundColor = sourceIsTeal ? .systemTeal : .systemIndigo
        guard let snapshot = source.snapshotView(afterScreenUpdates: true) else { return }
        appendSnapshot(snapshot)
    }

    private func renderImage() {
        let renderer = UIGraphicsImageRenderer(bounds: source.bounds)
        let image = renderer.image { _ in
            _ = source.drawHierarchy(in: source.bounds, afterScreenUpdates: true)
        }
        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        appendSnapshot(imageView)
    }

    private func appendSnapshot(_ view: UIView) {
        if snapshotRow.arrangedSubviews.count >= 3 {
            snapshotRow.arrangedSubviews.first?.removeFromSuperview()
        }
        view.clipsToBounds = true
        snapshotRow.addArrangedSubview(view)
    }

    // MARK: Parallax

    private func addParallax() {
        stack.addArrangedSubview(section("Parallax (tilt the device)"))
        let container = UIView()
        container.backgroundColor = .secondarySystemGroupedBackground
        container.layer.cornerRadius = 12
        container.clipsToBounds = true
        container.heightAnchor.constraint(equalToConstant: 140).isActive = true

        for (index, color) in [UIColor.systemRed, .systemOrange, .systemYellow].enumerated() {
            let card = UIView()
            card.backgroundColor = color
            card.layer.cornerRadius = 10
            card.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(card)
            let inset = CGFloat(index) * 24
            NSLayoutConstraint.activate([
                card.centerXAnchor.constraint(equalTo: container.centerXAnchor, constant: inset - 24),
                card.centerYAnchor.constraint(equalTo: container.centerYAnchor),
                card.widthAnchor.constraint(equalToConstant: 90),
                card.heightAnchor.constraint(equalToConstant: 70),
            ])
            let depth = CGFloat(index + 1) * 12
            let horizontal = UIInterpolatingMotionEffect(keyPath: "center.x", type: .tiltAlongHorizontalAxis)
            horizontal.minimumRelativeValue = -depth
            horizontal.maximumRelativeValue = depth
            let vertical = UIInterpolatingMotionEffect(keyPath: "center.y", type: .tiltAlongVerticalAxis)
            vertical.minimumRelativeValue = -depth
            vertical.maximumRelativeValue = depth
            let group = UIMotionEffectGroup()
            group.motionEffects = [horizontal, vertical]
            card.addMotionEffect(group)
        }
        stack.addArrangedSubview(container)
    }

    // MARK: Hover

    private func addHover() {
        stack.addArrangedSubview(section("Hover (mouse or stylus)"))
        let lift = button("Lift") {}
        lift.hoverStyle = UIHoverStyle(effect: .lift, shape: .capsule)
        let highlight = button("Highlight") {}
        highlight.hoverStyle = UIHoverStyle(effect: .highlight, shape: .rect(cornerRadius: 8))
        let tip = button("Tool tip") {}
        tip.toolTip = "Shown after resting the pointer here"
        stack.addArrangedSubview(row([lift, highlight, tip]))

        let tracker = UILabel()
        tracker.text = "Hover over this label"
        tracker.textAlignment = .center
        tracker.backgroundColor = .secondarySystemGroupedBackground
        tracker.isUserInteractionEnabled = true
        tracker.heightAnchor.constraint(equalToConstant: 44).isActive = true
        #if os(Android)
        let hover = UIHoverGestureRecognizer { recognizer in
            guard let recognizer = recognizer as? UIHoverGestureRecognizer else { return }
            switch recognizer.state {
            case .began, .changed:
                let point = recognizer.location(in: tracker)
                tracker.text = String(format: "Pointer at %.0f, %.0f", point.x, point.y)
            default:
                tracker.text = "Hover over this label"
            }
        }
        tracker.addGestureRecognizer(hover)
        #endif
        stack.addArrangedSubview(tracker)
    }

    // MARK: Corners and shapes

    private func addCorners() {
        stack.addArrangedSubview(section("Corners and shapes"))
        let outer = UIView()
        outer.backgroundColor = .systemBlue
        outer.cornerConfiguration = .corners(radius: 28)
        outer.heightAnchor.constraint(equalToConstant: 90).isActive = true
        let inner = UIView()
        inner.backgroundColor = .systemBackground
        inner.cornerConfiguration = .corners(radius: .containerConcentric(minimum: 4))
        inner.translatesAutoresizingMaskIntoConstraints = false
        outer.addSubview(inner)
        NSLayoutConstraint.activate([
            inner.topAnchor.constraint(equalTo: outer.topAnchor, constant: 10),
            inner.leadingAnchor.constraint(equalTo: outer.leadingAnchor, constant: 10),
            inner.trailingAnchor.constraint(equalTo: outer.trailingAnchor, constant: -10),
            inner.bottomAnchor.constraint(equalTo: outer.bottomAnchor, constant: -10),
        ])
        stack.addArrangedSubview(outer)

        let capsule = UIView()
        capsule.backgroundColor = .systemGreen
        capsule.cornerConfiguration = .capsule()
        let topOnly = UIView()
        topOnly.backgroundColor = .systemPink
        topOnly.cornerConfiguration = .uniformTopRadius(20)
        let edges = UIView()
        edges.backgroundColor = .systemOrange
        edges.cornerConfiguration = .uniformEdges(leftRadius: 25, rightRadius: 4)
        let shapes = row([capsule, topOnly, edges])
        shapes.heightAnchor.constraint(equalToConstant: 50).isActive = true
        stack.addArrangedSubview(shapes)
    }

    // MARK: Windows

    private func addWindows() {
        stack.addArrangedSubview(section("Windows and levels"))
        stack.addArrangedSubview(row([
            button("Normal window") { [weak self] in self?.showWindow(level: .normal, color: .systemPurple) },
            button("Alert level") { [weak self] in self?.showWindow(level: .alert, color: .systemRed) },
        ]))
        stack.addArrangedSubview(button("Close extra windows") { [weak self] in
            self?.overlayWindows.forEach { $0.isHidden = true }
            self?.overlayWindows.removeAll()
            self?.becomeFirstResponder()
        })
    }

    private func showWindow(level: UIWindow.Level, color: UIColor) {
        let offset = CGFloat(overlayWindows.count) * 30
        let frame = CGRect(x: 40 + offset, y: 160 + offset, width: 220, height: 120)
        let window: UIWindow
        if let scene = view.window?.windowScene {
            window = UIWindow(windowScene: scene)
            window.frame = frame
        } else {
            window = UIWindow(frame: frame)
        }
        window.windowLevel = level
        let controller = UIViewController()
        controller.view.backgroundColor = color.withAlphaComponent(0.9)
        controller.view.layer.cornerRadius = 16
        let label = UILabel()
        label.text = level == .alert ? "Alert level: stays on top" : "Normal level"
        label.textColor = .white
        label.textAlignment = .center
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        controller.view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: controller.view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: controller.view.centerYAnchor),
            label.widthAnchor.constraint(lessThanOrEqualTo: controller.view.widthAnchor, constant: -16),
        ])
        window.rootViewController = controller
        window.isHidden = false
        overlayWindows.append(window)
    }

    // MARK: Shake to undo

    private func addShakeToUndo() {
        stack.addArrangedSubview(section("Shake to undo"))
        counterLabel.font = .preferredFont(forTextStyle: .title2)
        counterLabel.textAlignment = .center
        updateCounter()
        stack.addArrangedSubview(counterLabel)
        stack.addArrangedSubview(row([
            button("Add one") { [weak self] in self?.setCounter((self?.counter ?? 0) + 1) },
            button("Undo") { [weak self] in self?.undoManager?.undo() },
        ]))
        let hint = UILabel()
        hint.text = "Shake the device (or the emulator's Virtual sensors > Shake) for the Undo alert."
        hint.numberOfLines = 0
        hint.font = .preferredFont(forTextStyle: .footnote)
        hint.textColor = .secondaryLabel
        stack.addArrangedSubview(hint)
    }

    private func setCounter(_ value: Int) {
        let old = counter
        undoManager?.registerUndo(withTarget: self) { target in MainActor.assumeIsolated { target.setCounter(old) } }
        undoManager?.setActionName("Count")
        counter = value
        updateCounter()
    }

    private func updateCounter() {
        counterLabel.text = "Count: \(counter)"
    }

    // MARK: Tint dimming

    private func addTintDimming() {
        stack.addArrangedSubview(section("Tint dimming"))
        let swatch = UIView()
        swatch.backgroundColor = .tintColor
        swatch.layer.cornerRadius = 8
        swatch.heightAnchor.constraint(equalToConstant: 24).isActive = true
        stack.addArrangedSubview(swatch)
        stack.addArrangedSubview(button("Present a sheet (dims tint behind)") { [weak self] in
            let sheet = UIViewController()
            sheet.view.backgroundColor = .systemBackground
            sheet.modalPresentationStyle = .formSheet
            let close = UIButton(type: .system)
            close.setTitle("Close", for: .normal)
            close.addAction(UIAction { [weak sheet] _ in sheet?.dismiss(animated: true) }, for: .touchUpInside)
            close.translatesAutoresizingMaskIntoConstraints = false
            sheet.view.addSubview(close)
            NSLayoutConstraint.activate([
                close.centerXAnchor.constraint(equalTo: sheet.view.centerXAnchor),
                close.centerYAnchor.constraint(equalTo: sheet.view.centerYAnchor),
            ])
            self?.present(sheet, animated: true)
        })
        stack.addArrangedSubview(button("Toggle dimmed tint here") { [weak self] in
            guard let view = self?.view else { return }
            view.tintAdjustmentMode = view.tintAdjustmentMode == .dimmed ? .automatic : .dimmed
        })
    }

    // MARK: Helpers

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
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }

    private func row(_ views: [UIView]) -> UIStackView {
        let row = UIStackView(arrangedSubviews: views)
        row.distribution = .fillEqually
        row.spacing = 8
        return row
    }
}
