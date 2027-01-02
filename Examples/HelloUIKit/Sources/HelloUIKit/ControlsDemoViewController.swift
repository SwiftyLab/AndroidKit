import UIKit

/// Every standard control in a scrolling column, each with a label showing its value: switches, sliders,
/// steppers, segmented controls, progress views, activity indicators, a page control, a color well, and
/// buttons in several configurations and system types.
final class ControlsDemoViewController: UIViewController {
    private let scrollView = UIScrollView()
    private let stack = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Controls"
        view.backgroundColor = .systemGroupedBackground

        scrollView.alwaysBounceVertical = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16),
        ])

        addSwitches()
        addSliders()
        addSteppers()
        addSegmentedControls()
        addProgressAndActivity()
        addPageControl()
        addButtons()
        addColorWell()
    }

    // MARK: Building blocks

    private func header(_ text: String) {
        let label = UILabel()
        label.text = text.uppercased()
        // Read (and found by search) as written, not spelled out in capitals.
        label.accessibilityLabel = text
        label.accessibilityTraits = .header
        label.font = .preferredFont(forTextStyle: .footnote)
        label.textColor = .secondaryLabel
        stack.addArrangedSubview(label)
        stack.setCustomSpacing(6, after: label)
    }

    /// A card holding rows.
    private func card(_ rows: [UIView]) {
        let card = UIStackView(arrangedSubviews: rows)
        card.axis = .vertical
        card.spacing = 12
        card.isLayoutMarginsRelativeArrangement = true
        card.layoutMargins = UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 16)
        card.backgroundColor = .secondarySystemGroupedBackground
        card.layer.cornerRadius = 10
        stack.addArrangedSubview(card)
        stack.setCustomSpacing(20, after: card)
    }

    /// A row: a title on the left, the control, and an optional value label on the right.
    private func row(_ title: String, _ control: UIView, value: UILabel? = nil, stretch: Bool = false) -> UIView {
        let label = UILabel()
        label.text = title
        label.font = .preferredFont(forTextStyle: .body)
        label.setContentHuggingPriority(.required, for: .horizontal)
        var views: [UIView] = [label]
        if !stretch {
            let spacer = UIView()
            spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
            views.append(spacer)
        }
        views.append(control)
        if let value {
            value.font = .monospacedDigitSystemFont(ofSize: 15, weight: .regular)
            value.textColor = .secondaryLabel
            value.textAlignment = .right
            value.setContentHuggingPriority(.required, for: .horizontal)
            let minimumWidth = value.widthAnchor.constraint(greaterThanOrEqualToConstant: 52)
            minimumWidth.priority = UILayoutPriority(999)
            minimumWidth.isActive = true
            views.append(value)
        }
        let row = UIStackView(arrangedSubviews: views)
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        return row
    }

    /// A small round template image, standing in for SF Symbols (which Android doesn't have).
    private func dot(_ size: CGFloat, filled: Bool = true) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { _ in
            let path = UIBezierPath(ovalIn: CGRect(x: 1, y: 1, width: size - 2, height: size - 2))
            UIColor.black.setFill()
            UIColor.black.setStroke()
            path.lineWidth = 2
            if filled { path.fill() } else { path.stroke() }
        }.withRenderingMode(.alwaysTemplate)
    }

    /// A five-pointed star template image.
    private func star(_ size: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { _ in
            let path = UIBezierPath()
            let c = CGPoint(x: size / 2, y: size / 2)
            for i in 0..<10 {
                let r = i % 2 == 0 ? size / 2 : size / 4.5
                let a = -CGFloat.pi / 2 + CGFloat(i) * .pi / 5
                let p = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
                if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            path.close()
            UIColor.black.setFill()
            path.fill()
        }.withRenderingMode(.alwaysTemplate)
    }

    // MARK: Sections

    private func addSwitches() {
        header("Switches")
        let plainValue = UILabel()
        let plain = UISwitch()
        plain.isOn = true
        plainValue.text = "On"
        plain.addAction(UIAction { [weak plainValue] action in
            plainValue?.text = (action.sender as? UISwitch)?.isOn == true ? "On" : "Off"
        }, for: .valueChanged)

        let tinted = UISwitch()
        tinted.onTintColor = .systemOrange
        tinted.thumbTintColor = .systemYellow
        let disabled = UISwitch()
        disabled.isOn = true
        disabled.isEnabled = false
        card([row("Wi-Fi", plain, value: plainValue), row("Orange", tinted), row("Disabled", disabled)])
    }

    private func addSliders() {
        header("Sliders")
        let value = UILabel()
        let slider = UISlider()
        slider.value = 0.5
        value.text = "0.50"
        slider.addAction(UIAction { [weak value] action in
            guard let s = action.sender as? UISlider else { return }
            value?.text = String(format: "%.2f", s.value)
        }, for: .valueChanged)

        let volume = UISlider()
        volume.minimumValueImage = dot(10)
        volume.maximumValueImage = dot(20)
        volume.value = 0.3

        let colored = UISlider()
        colored.minimumValue = 0
        colored.maximumValue = 100
        colored.value = 70
        colored.minimumTrackTintColor = .systemPink
        colored.maximumTrackTintColor = .systemPink.withAlphaComponent(0.2)
        colored.thumbTintColor = .systemPink

        let endValue = UILabel()
        endValue.text = "40"
        let discrete = UISlider()
        discrete.minimumValue = 0
        discrete.maximumValue = 100
        discrete.value = 40
        discrete.isContinuous = false
        discrete.addAction(UIAction { [weak endValue] action in
            guard let s = action.sender as? UISlider else { return }
            endValue?.text = "\(Int(s.value.rounded()))"
        }, for: .valueChanged)

        card([row("Value", slider, value: value, stretch: true), row("Volume", volume, stretch: true),
              row("Pink", colored, stretch: true), row("On release", discrete, value: endValue, stretch: true)])
    }

    private func addSteppers() {
        header("Steppers")
        let value = UILabel()
        value.text = "0"
        let stepper = UIStepper()
        stepper.maximumValue = 50
        stepper.addAction(UIAction { [weak value] action in
            guard let s = action.sender as? UIStepper else { return }
            value?.text = "\(Int(s.value))"
        }, for: .valueChanged)

        let wrapValue = UILabel()
        wrapValue.text = "1"
        let wrapping = UIStepper()
        wrapping.minimumValue = 1
        wrapping.maximumValue = 5
        wrapping.wraps = true
        wrapping.addAction(UIAction { [weak wrapValue] action in
            guard let s = action.sender as? UIStepper else { return }
            wrapValue?.text = "\(Int(s.value))"
        }, for: .valueChanged)
        card([row("Count (hold)", stepper, value: value), row("Wraps 1–5", wrapping, value: wrapValue)])
    }

    private func addSegmentedControls() {
        header("Segmented controls")
        let value = UILabel()
        let segmented = UISegmentedControl(items: ["List", "Grid", "Map"])
        segmented.selectedSegmentIndex = 0
        value.text = "List"
        segmented.addAction(UIAction { [weak value] action in
            guard let s = action.sender as? UISegmentedControl else { return }
            value?.text = s.titleForSegment(at: s.selectedSegmentIndex)
        }, for: .valueChanged)

        let tinted = UISegmentedControl(items: ["Day", "Week", "Month", "Year"])
        tinted.selectedSegmentIndex = 1
        tinted.selectedSegmentTintColor = .systemBlue
        tinted.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        tinted.setEnabled(false, forSegmentAt: 3)

        let actionValue = UILabel()
        actionValue.text = "–"
        let actions = UISegmentedControl(frame: .zero, actions: [
            UIAction(title: "Small") { [weak actionValue] _ in actionValue?.text = "S" },
            UIAction(title: "Medium") { [weak actionValue] _ in actionValue?.text = "M" },
            UIAction(title: "Large") { [weak actionValue] _ in actionValue?.text = "L" },
        ])

        let taps = UILabel()
        taps.text = "0"
        var count = 0
        let momentary = UISegmentedControl(items: [dot(14), star(16), dot(14, filled: false)])
        momentary.isMomentary = true
        momentary.addAction(UIAction { [weak taps] _ in
            count += 1
            taps?.text = "\(count)"
        }, for: .valueChanged)

        let views = [segmented, tinted, actions, momentary]
        for v in views { v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal) }
        card([row("View", segmented, value: value), row("Range", tinted, stretch: true),
              row("Actions", actions, value: actionValue), row("Momentary", momentary, value: taps)])
    }

    private func addProgressAndActivity() {
        header("Progress and activity")
        let progress = UIProgressView(progressViewStyle: .default)
        progress.progress = 0.3
        let bar = UIProgressView(progressViewStyle: .bar)
        bar.progress = 0.6
        bar.progressTintColor = .systemGreen

        let observed = UIProgressView()
        let task = Progress(totalUnitCount: 20)
        observed.observedProgress = task
        let percent = UILabel()
        percent.text = "0%"

        let animate = UIButton(configuration: .gray(), primaryAction: UIAction(title: "Animate") { _ in
            progress.setProgress(progress.progress >= 0.95 ? 0.05 : progress.progress + 0.3, animated: true)
            bar.setProgress(Float.random(in: 0...1), animated: true)
        })
        animate.configuration?.buttonSize = .small

        let run = UIButton(configuration: .gray(), primaryAction: UIAction(title: "Run task") { [weak percent] _ in
            task.completedUnitCount = 0
            func tick() {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    guard task.completedUnitCount < task.totalUnitCount else { return }
                    task.completedUnitCount += 1
                    percent?.text = "\(Int(task.fractionCompleted * 100))%"
                    tick()
                }
            }
            tick()
        })
        run.configuration?.buttonSize = .small

        let medium = UIActivityIndicatorView(style: .medium)
        let large = UIActivityIndicatorView(style: .large)
        let colored = UIActivityIndicatorView(style: .medium)
        colored.color = .systemPurple
        colored.hidesWhenStopped = false
        for spinner in [medium, large, colored] { spinner.startAnimating() }
        let toggle = UIButton(configuration: .gray(), primaryAction: UIAction(title: "Stop") { action in
            guard let button = action.sender as? UIButton else { return }
            let running = medium.isAnimating
            for spinner in [medium, large, colored] { if running { spinner.stopAnimating() } else { spinner.startAnimating() } }
            button.configuration?.title = running ? "Start" : "Stop"
        })
        toggle.configuration?.buttonSize = .small
        let spinners = UIStackView(arrangedSubviews: [medium, large, colored, toggle])
        spinners.spacing = 20
        spinners.alignment = .center

        card([row("Default", progress, stretch: true), row("Bar", bar, stretch: true), animate,
              row("Observed", observed, value: percent, stretch: true), run, spinners])
    }

    private func addPageControl() {
        header("Page control")
        let value = UILabel()
        value.text = "Page 1"
        let pages = UIPageControl()
        pages.numberOfPages = 6
        pages.addAction(UIAction { [weak value] action in
            guard let p = action.sender as? UIPageControl else { return }
            value?.text = "Page \(p.currentPage + 1)"
        }, for: .valueChanged)

        let prominent = UIPageControl()
        prominent.numberOfPages = 4
        prominent.currentPage = 2
        prominent.backgroundStyle = .prominent
        prominent.preferredIndicatorImage = star(8)

        let tinted = UIPageControl()
        tinted.numberOfPages = 3
        tinted.pageIndicatorTintColor = .systemTeal.withAlphaComponent(0.3)
        tinted.currentPageIndicatorTintColor = .systemTeal
        card([row("Tap or drag", pages, value: value), row("Prominent", prominent), row("Teal", tinted)])
    }

    private func addButtons() {
        header("Buttons")
        func configured(_ config: UIButton.Configuration, _ title: String, subtitle: String? = nil) -> UIButton {
            var config = config
            config.title = title
            config.subtitle = subtitle
            return UIButton(configuration: config)
        }
        let taps = UILabel()
        taps.text = "Tap a button"
        taps.textColor = .secondaryLabel
        taps.font = .preferredFont(forTextStyle: .footnote)
        let report = UIAction { [weak taps] action in
            let button = action.sender as? UIButton
            taps?.text = "Tapped \(button?.currentTitle ?? button?.accessibilityLabel ?? "button")"
        }

        let filled = configured(.filled(), "Filled")
        let tinted = configured(.tinted(), "Tinted")
        let gray = configured(.gray(), "Gray")
        let plain = configured(.plain(), "Plain")
        let firstRow = UIStackView(arrangedSubviews: [filled, tinted, gray, plain])
        firstRow.distribution = .fillEqually
        firstRow.spacing = 8

        var large = UIButton.Configuration.borderedProminent()
        large.buttonSize = .large
        large.cornerStyle = .capsule
        large.image = star(18)
        large.imagePadding = 8
        let capsule = configured(large, "Large capsule with image")

        var stacked = UIButton.Configuration.tinted()
        stacked.image = star(24)
        stacked.imagePlacement = .top
        stacked.imagePadding = 6
        stacked.titlePadding = 2
        stacked.baseBackgroundColor = .systemIndigo
        stacked.baseForegroundColor = .systemIndigo
        let withSubtitle = configured(stacked, "Favorites", subtitle: "12 items")

        var bordered = UIButton.Configuration.plain()
        bordered.background.strokeColor = .systemOrange
        bordered.background.strokeWidth = 1.5
        bordered.cornerStyle = .medium
        bordered.baseForegroundColor = .systemOrange
        let outlined = configured(bordered, "Outlined")
        let secondRow = UIStackView(arrangedSubviews: [withSubtitle, outlined])
        secondRow.distribution = .fillEqually
        secondRow.spacing = 8

        let loading = configured(.filled(), "Save")
        loading.configuration?.imagePadding = 8
        loading.addAction(UIAction { action in
            guard let button = action.sender as? UIButton else { return }
            button.configuration?.showsActivityIndicator = true
            button.configuration?.title = "Saving…"
            button.isEnabled = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                button.configuration?.showsActivityIndicator = false
                button.configuration?.title = "Save"
                button.isEnabled = true
            }
        }, for: .primaryActionTriggered)

        let delete = UIButton(configuration: .gray(), primaryAction: UIAction(title: "Delete") { _ in })
        delete.role = .destructive
        let toggle = configured(.gray(), "Toggle")
        toggle.changesSelectionAsPrimaryAction = true
        let thirdRow = UIStackView(arrangedSubviews: [loading, delete, toggle])
        thirdRow.distribution = .fillEqually
        thirdRow.spacing = 8

        let pressed = UIButton(configuration: .filled())
        pressed.configurationUpdateHandler = { button in
            var config = button.configuration
            config?.title = button.isHighlighted ? "Pressed!" : "Update handler"
            config?.baseBackgroundColor = button.isHighlighted ? .systemGreen : .systemTeal
            button.configuration = config
        }

        let system = UIButton(type: .system)
        system.setTitle("System", for: .normal)
        let close = UIButton(type: .close)
        close.accessibilityLabel = "Close"
        let info = UIButton(type: .detailDisclosure)
        info.accessibilityLabel = "Info"
        let add = UIButton(type: .contactAdd)
        add.accessibilityLabel = "Add contact"
        let disabled = UIButton(type: .system)
        disabled.setTitle("Disabled", for: .normal)
        disabled.isEnabled = false
        let classic = UIStackView(arrangedSubviews: [system, close, info, add, disabled])
        classic.spacing = 20
        classic.alignment = .center

        for button in [filled, tinted, gray, plain, capsule, withSubtitle, outlined, loading, delete, toggle, pressed, system, close, info, add] {
            button.addAction(report, for: .primaryActionTriggered)
        }
        card([firstRow, capsule, secondRow, thirdRow, pressed, classic, taps])
    }

    private func addColorWell() {
        header("Color well")
        let well = UIColorWell()
        well.selectedColor = .systemBlue
        let value = UILabel()
        value.text = "Blue"
        // A tap opens the color picker; the label follows the color picked.
        well.addAction(UIAction { [weak value] action in
            guard let color = (action.sender as? UIColorWell)?.selectedColor else { value?.text = "None"; return }
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            color.getRed(&r, green: &g, blue: &b, alpha: &a)
            value?.text = String(format: "#%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
        }, for: .valueChanged)
        let empty = UIColorWell()
        card([row("Accent", well, value: value), row("No color", empty)])
    }
}
