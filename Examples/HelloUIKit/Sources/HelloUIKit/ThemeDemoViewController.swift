#if os(Android)
import UIKit
import UIKitThemes

/// Themes to choose from, which restyle the whole app at once through `UITheme.current`, over samples of what a theme
/// sets: text styles, semantic colors, and the tint of a button and a switch. Themes are AndroidKit's own, so this
/// screen isn't in the iOS app.
final class ThemeDemoViewController: UIViewController {
    private static let themes: [(title: String, theme: UITheme)] = [
        ("iOS", .iOS),
        ("Material", .material),
        ("Material, green seed", .material(seed: .systemGreen)),
        ("Material, orange seed", .material(seed: .systemOrange)),
        ("Material, pink seed", .material(seed: .systemPink)),
        ("One UI", .oneUI),
        ("HyperOS", .hyperOS),
        ("ColorOS", .colorOS),
        ("OxygenOS", .oxygenOS),
        ("OriginOS", .originOS),
        ("Nothing OS", .nothingOS),
        ("Matching this device (\(UITheme.matchingDevice.name))", .matchingDevice),
    ]
    private static let swatches: [(String, UIColor)] = [
        ("tintColor", .tintColor), ("link", .link), ("label", .label), ("secondaryLabel", .secondaryLabel),
        ("tertiaryLabel", .tertiaryLabel), ("systemBackground", .systemBackground),
        ("secondarySystemBackground", .secondarySystemBackground), ("tertiarySystemBackground", .tertiarySystemBackground),
        ("systemFill", .systemFill), ("separator", .separator),
    ]
    private static let textStyles: [(String, UIFont.TextStyle)] = [
        ("Large title", .largeTitle), ("Title 2", .title2), ("Headline", .headline), ("Body", .body),
        ("Subheadline", .subheadline), ("Footnote", .footnote), ("Caption 2", .caption2),
    ]

    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let picker = UIButton(configuration: .gray())
    private let deviceColors = UISwitch()
    /// In the order of `UIUserInterfaceStyle`'s raw values.
    private let appearance = UISegmentedControl(items: ["System", "Light", "Dark"])
    /// The theme chosen here: an index in `themes`, or nil while the app has the one it started with.
    private var chosen: Int?
    /// The theme the app had when this screen opened, used while none is chosen here.
    private let initial = UITheme.current

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Theme"
        view.backgroundColor = .systemGroupedBackground
        chosen = Self.themes.firstIndex { $0.theme == .current || $0.theme.withoutDeviceColors() == .current }
        deviceColors.isOn = chosen.map { Self.themes[$0].theme == .current } ?? true

        scrollView.alwaysBounceVertical = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        stack.axis = .vertical
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        let content = scrollView.contentLayoutGuide, readable = view.readableContentGuide
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            content.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: readable.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: readable.trailingAnchor),
        ])

        addChoices()
        addControls()
        addTextStyles()
        addSwatches()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        appearance.selectedSegmentIndex = (view.window ?? navigationController?.view.window)?.overrideUserInterfaceStyle.rawValue ?? 0
    }

    // MARK: Choosing

    private func addChoices() {
        picker.showsMenuAsPrimaryAction = true
        updatePicker()
        deviceColors.addAction(UIAction { [weak self] _ in self?.applyTheme() }, for: .valueChanged)

        appearance.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.view.window?.overrideUserInterfaceStyle = UIUserInterfaceStyle(rawValue: self.appearance.selectedSegmentIndex) ?? .unspecified
        }, for: .valueChanged)
        card([picker, row("Use the device's colors", deviceColors), appearance])
    }

    private func updatePicker() {
        picker.configuration?.title = "Theme: " + (chosen.map { Self.themes[$0].title } ?? UITheme.current.name)
        picker.menu = UIMenu(children: Self.themes.enumerated().map { index, item in
            UIAction(title: item.title, state: index == chosen ? .on : .off) { [weak self] _ in
                self?.chosen = index
                self?.applyTheme()
            }
        })
    }

    private func applyTheme() {
        let theme = chosen.map { Self.themes[$0].theme } ?? initial
        UITheme.current = deviceColors.isOn ? theme : theme.withoutDeviceColors()
        updatePicker()
    }

    // MARK: Samples

    private func addControls() {
        let filled = UIButton(configuration: .filled()), plain = UIButton(type: .system)
        filled.configuration?.title = "Filled"
        plain.setTitle("Plain", for: .normal)
        let buttons = UIStackView(arrangedSubviews: [filled, plain])
        buttons.spacing = 12
        buttons.distribution = .fillEqually
        let onOff = UISwitch()
        onOff.isOn = true
        card([buttons, row("Switch", onOff)])
    }

    private func addTextStyles() {
        let labels = Self.textStyles.map { label($0.0, $0.1) }
        let secondary = label("Secondary label", .body), link = label("Link", .body)
        secondary.textColor = .secondaryLabel
        link.textColor = .link
        card(labels + [secondary, link])
    }

    private func addSwatches() {
        card(Self.swatches.map { name, color in
            let swatch = UIView()
            swatch.backgroundColor = color
            swatch.layer.cornerRadius = 8
            swatch.layer.borderWidth = 1
            swatch.layer.borderColor = UIColor.gray.withAlphaComponent(0.4).cgColor
            NSLayoutConstraint.activate([
                swatch.widthAnchor.constraint(equalToConstant: 56),
                swatch.heightAnchor.constraint(equalToConstant: 28),
            ])
            return row(name, swatch)
        })
    }

    // MARK: Building blocks

    private func label(_ text: String, _ style: UIFont.TextStyle) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        return label
    }

    /// A title on the left and a view on the right.
    private func row(_ title: String, _ trailing: UIView) -> UIView {
        let title = label(title, .body)
        title.setContentHuggingPriority(.defaultLow, for: .horizontal)
        trailing.setContentHuggingPriority(.required, for: .horizontal)
        trailing.setContentCompressionResistancePriority(.required, for: .horizontal)
        let row = UIStackView(arrangedSubviews: [title, trailing])
        row.alignment = .center
        row.spacing = 12
        return row
    }

    private func card(_ rows: [UIView]) {
        let card = UIStackView(arrangedSubviews: rows)
        card.axis = .vertical
        card.spacing = 12
        card.isLayoutMarginsRelativeArrangement = true
        card.layoutMargins = UIEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)
        card.backgroundColor = .secondarySystemGroupedBackground
        card.layer.cornerRadius = 12
        stack.addArrangedSubview(card)
    }
}
#endif
