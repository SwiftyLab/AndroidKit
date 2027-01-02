import Accessibility
import UIKit

/// Lays out views in a scrolling vertical stack.
@MainActor private func scrollingStack(in controller: UIViewController, _ views: [UIView]) {
    controller.view.backgroundColor = .systemBackground
    let scroll = UIScrollView()
    scroll.translatesAutoresizingMaskIntoConstraints = false
    controller.view.addSubview(scroll)
    let stack = UIStackView(arrangedSubviews: views)
    stack.axis = .vertical
    stack.spacing = 12
    stack.translatesAutoresizingMaskIntoConstraints = false
    scroll.addSubview(stack)
    NSLayoutConstraint.activate([
        scroll.topAnchor.constraint(equalTo: controller.view.safeAreaLayoutGuide.topAnchor),
        scroll.bottomAnchor.constraint(equalTo: controller.view.bottomAnchor),
        scroll.leadingAnchor.constraint(equalTo: controller.view.leadingAnchor),
        scroll.trailingAnchor.constraint(equalTo: controller.view.trailingAnchor),
        stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
        stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
        stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 16),
        stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -16),
    ])
}

@MainActor private func multilineLabel(_ style: UIFont.TextStyle = .body) -> UILabel {
    let label = UILabel()
    label.numberOfLines = 0
    label.font = .preferredFont(forTextStyle: style)
    return label
}

@MainActor private func button(_ title: String, _ action: @escaping () -> Void) -> UIButton {
    let button = UIButton(type: .system)
    button.setTitle(title, for: .normal)
    button.contentHorizontalAlignment = .leading
    button.addAction(UIAction { _ in action() }, for: .touchUpInside)
    return button
}

/// The accessibility settings, refreshed when they change, an announcement, and the Settings pages for features.
final class AccessibilitySettingsDemoViewController: UIViewController {
    private let settings = multilineLabel()
    private let result = multilineLabel(.footnote)
    private var observers: [any NSObjectProtocol] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        let features: [(String, AccessibilitySettings.Feature)] = [
            ("Caption styles", .captionStyles), ("AssistiveTouch", .assistiveTouch), ("Dwell control", .dwellControl),
            ("Personal Voice", .personalVoiceAllowAppsToRequestToUse),
        ]
        var views: [UIView] = [settings]
        views.append(button("Announce “Settings read”") {
            AccessibilityNotification.Announcement("Settings read").post()
        })
        for (name, feature) in features {
            views.append(button("Open \(name) settings") { [weak self] in self?.open(name, feature) })
        }
        views.append(result)
        scrollingStack(in: self, views)

        let names: [Notification.Name] = [
            AccessibilitySettings.animatedImagesEnabledDidChangeNotification,
            AccessibilitySettings.applicationAccessibilityEnabledDidChangeNotification,
        ]
        for name in names {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            })
        }
        refresh()
    }

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }

    private func refresh() {
        func mark(_ on: Bool) -> String { on ? "on" : "off" }
        settings.text = """
        Animated images: \(mark(AccessibilitySettings.animatedImagesEnabled))
        App accessibility in use: \(mark(AccessibilitySettings.isApplicationAccessibilityEnabled))
        Assistive Access: \(mark(AccessibilitySettings.isAssistiveAccessEnabled))
        Horizontal text layout: \(mark(AccessibilitySettings.prefersHorizontalTextLayout))
        Non-blinking cursor: \(mark(AccessibilitySettings.prefersNonBlinkingTextInsertionIndicator))
        Show borders: \(mark(AccessibilitySettings.showBordersEnabled))
        Current request: \(AccessibilityRequest.current.map { $0.technology.rawValue } ?? "none")
        Updated \(DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium))
        """
    }

    private func open(_ name: String, _ feature: AccessibilitySettings.Feature) {
        guard AccessibilitySettings.canOpenSettings(for: feature) else {
            result.text = "\(name): no settings page on this device"
            return
        }
        Task { @MainActor in
            do {
                try await AccessibilitySettings.openSettings(for: feature)
                result.text = "\(name): opened"
            } catch {
                result.text = "\(name): \(error.localizedDescription)"
            }
        }
    }
}

/// Translates what's typed into braille with the device's table for English or computer braille, and back.
final class BrailleDemoViewController: UIViewController, UITextFieldDelegate {
    private let field = UITextField()
    private let tableControl = UISegmentedControl(items: ["English", "Computer"])
    private let braille = UILabel()
    private let back = multilineLabel()
    private let tables: [AXBrailleTable?] = [
        AXBrailleTable.defaultTable(for: Locale(identifier: "en_US")),
        AXBrailleTable.languageAgnosticTables().first(where: \.isEightDot) ?? AXBrailleTable.languageAgnosticTables().first,
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        field.borderStyle = .roundedRect
        field.text = "Hello, World 2026!"
        field.addAction(UIAction { [weak self] _ in self?.translate() }, for: .editingChanged)
        tableControl.selectedSegmentIndex = 0
        tableControl.addAction(UIAction { [weak self] _ in self?.translate() }, for: .valueChanged)
        braille.numberOfLines = 0
        braille.font = .systemFont(ofSize: 28)
        scrollingStack(in: self, [field, tableControl, braille, back])
        translate()
    }

    private func translate() {
        guard let table = tables[tableControl.selectedSegmentIndex] else {
            braille.text = "No braille table"
            back.text = nil
            return
        }
        let translator = AXBrailleTranslator(brailleTable: table)
        let result = translator.translatePrintText(field.text ?? "")
        braille.text = result.resultString
        let reverse = translator.backTranslateBraille(result.resultString)
        back.text = """
        Table: \(table.localizedName)\(table.isEightDot ? " (8-dot)" : "")
        Cells: \(result.resultString.count)
        Back to print: \(reverse.resultString)
        """
    }
}

/// A bar chart that describes itself to assistive technologies.
final class RainChartView: UIView, @preconcurrency AXChart {
    var accessibilityChartDescriptor: AXChartDescriptor?
    let values: [(String, Double)] = [("Jan", 80), ("Feb", 55), ("Mar", 62), ("Apr", 30)]

    override init(frame: CGRect) {
        super.init(frame: frame)
        let bars = UIStackView()
        bars.axis = .horizontal
        bars.alignment = .bottom
        bars.distribution = .fillEqually
        bars.spacing = 8
        bars.translatesAutoresizingMaskIntoConstraints = false
        addSubview(bars)
        for (_, value) in values {
            let bar = UIView()
            bar.backgroundColor = .systemBlue
            bar.heightAnchor.constraint(equalToConstant: CGFloat(value)).isActive = true
            bars.addArrangedSubview(bar)
        }
        NSLayoutConstraint.activate([
            bars.leadingAnchor.constraint(equalTo: leadingAnchor),
            bars.trailingAnchor.constraint(equalTo: trailingAnchor),
            bars.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(equalToConstant: 100),
        ])

        let x = AXCategoricalDataAxisDescriptor(title: "Month", categoryOrder: values.map(\.0))
        let y = AXNumericDataAxisDescriptor(title: "Rain", range: 0...100, gridlinePositions: [0, 50, 100]) { "\(Int($0)) millimeters" }
        let series = AXDataSeriesDescriptor(name: "Rain", isContinuous: false,
                                            dataPoints: values.map { AXDataPoint(x: $0.0, y: $0.1) })
        let chart = AXChartDescriptor(title: "Monthly rain", summary: "Rain falls from 80 mm in January to 30 mm in April",
                                      xAxis: x, yAxis: y, series: [series])
        accessibilityChartDescriptor = chart
        isAccessibilityElement = true
        accessibilityLabel = chart.title
        accessibilityValue = chart.summary
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

/// A chart's descriptor, a formula's reading, and the name of a color picked with a slider.
final class AccessibilityDescriptorsDemoViewController: UIViewController {
    private let chart = RainChartView()
    private let chartInfo = multilineLabel(.footnote)
    private let math = multilineLabel()
    private let swatch = UIView()
    private let hue = UISlider()
    private let lightness = UISlider()
    private let colorName = multilineLabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        if let descriptor = chart.accessibilityChartDescriptor, let y = descriptor.yAxis {
            let points = descriptor.series.first?.dataPoints.count ?? 0
            chartInfo.text = """
            \(descriptor.title ?? ""): \(descriptor.summary ?? "")
            x: \(descriptor.xAxis.title), y: \(y.title) \(y.valueDescriptionProvider(y.range.lowerBound)) to \
            \(y.valueDescriptionProvider(y.range.upperBound)), \(points) points
            """
        }

        let x = AXMathExpressionIdentifier(content: "x")
        let quadratic = AXMathExpressionRow(expressions: [
            x, AXMathExpressionOperator(content: "="),
            AXMathExpressionFraction(
                numeratorExpression: AXMathExpressionRow(expressions: [
                    AXMathExpressionOperator(content: "-"), AXMathExpressionIdentifier(content: "b"),
                    AXMathExpressionOperator(content: "±"),
                    AXMathExpressionRoot(radicandExpressions: [
                        AXMathExpressionSubSuperscript(baseExpression: [AXMathExpressionIdentifier(content: "b")],
                                                       subscriptExpressions: [],
                                                       superscriptExpressions: [AXMathExpressionNumber(content: "2")]),
                        AXMathExpressionOperator(content: "-"), AXMathExpressionNumber(content: "4"),
                        AXMathExpressionIdentifier(content: "a"), AXMathExpressionIdentifier(content: "c"),
                    ], rootIndexExpression: AXMathExpressionNumber(content: "2")),
                ]),
                denimonatorExpression: AXMathExpressionRow(expressions: [AXMathExpressionNumber(content: "2"), AXMathExpressionIdentifier(content: "a")])),
        ])
        math.text = "Formula read as: \(quadratic.description)"

        swatch.heightAnchor.constraint(equalToConstant: 44).isActive = true
        swatch.layer.cornerRadius = 8
        hue.value = 0.6
        lightness.value = 0.5
        for slider in [hue, lightness] {
            slider.addAction(UIAction { [weak self] _ in self?.updateColor() }, for: .valueChanged)
        }
        scrollingStack(in: self, [chart, chartInfo, math, swatch, hue, lightness, colorName])
        updateColor()
    }

    private func updateColor() {
        let color = UIColor(hue: CGFloat(hue.value), saturation: 0.8, brightness: CGFloat(0.2 + lightness.value * 0.8), alpha: 1)
        swatch.backgroundColor = color
        colorName.text = "Color name: \(AXNameFromColor(color.cgColor))"
        swatch.accessibilityLabel = colorName.text
    }
}
