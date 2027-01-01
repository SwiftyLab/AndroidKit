import UIKit

// Launched with fixture://environment?variant=<rtl|dark|large>, after the runner has switched the device's locale
// to a right-to-left language, turned on dark mode or raised the font scale: checks that UIKit follows the
// device as an iOS app would (layout direction, interface style, Dynamic Type), then shows a screen for a
// screenshot. Launched with fixture://restore, it checks state restoration across the system ending the process.

@MainActor func runEnvironmentChecks(_ variant: String, in window: UIWindow) throws {
    guard let root = window.rootViewController else { throw CheckFailure(module: "Environment root") }
    let traits = window.traitCollection
    let page = UIView(frame: root.view.bounds)
    page.backgroundColor = .systemBackground
    root.view.addSubview(page)
    let title = UILabel()
    title.text = "Workshops near you"
    title.font = .preferredFont(forTextStyle: .title2)
    title.adjustsFontForContentSizeCategory = true
    title.textColor = .label
    title.numberOfLines = 0
    let badge = UIView()
    badge.backgroundColor = .systemOrange
    let stack = UIStackView(arrangedSubviews: [FixedBox(width: 60, height: 24), FixedBox(width: 120, height: 24)])
    stack.spacing = 8
    for view in [title, badge, stack] {
        view.translatesAutoresizingMaskIntoConstraints = false
        page.addSubview(view)
    }
    NSLayoutConstraint.activate([
        title.leadingAnchor.constraint(equalTo: page.leadingAnchor, constant: 20),
        title.trailingAnchor.constraint(lessThanOrEqualTo: page.trailingAnchor, constant: -20),
        title.topAnchor.constraint(equalTo: page.safeAreaLayoutGuide.topAnchor, constant: 24),
        badge.leadingAnchor.constraint(equalTo: page.leadingAnchor, constant: 16),
        badge.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 16),
        badge.widthAnchor.constraint(equalToConstant: 40),
        badge.heightAnchor.constraint(equalToConstant: 40),
        stack.leadingAnchor.constraint(equalTo: page.leadingAnchor),
        stack.trailingAnchor.constraint(equalTo: page.trailingAnchor),
        stack.topAnchor.constraint(equalTo: badge.bottomAnchor, constant: 16),
    ])
    page.layoutIfNeeded()
    let width = page.bounds.width
    switch variant {
    case "rtl":
        try check("Environment.RTL.Direction", UIApplication.shared.userInterfaceLayoutDirection == .rightToLeft
                  && traits.layoutDirection == .rightToLeft && page.effectiveUserInterfaceLayoutDirection == .rightToLeft)
        try check("Environment.RTL.Leading", abs(badge.frame.maxX - (width - 16)) < 0.5)
        try check("Environment.RTL.Stack", abs(stack.arrangedSubviews[0].frame.maxX - width) < 0.5
                  && stack.arrangedSubviews[1].frame.maxX < stack.arrangedSubviews[0].frame.minX)
        try check("Environment.RTL.Text", title.frame.maxX > width / 2 && abs(title.frame.maxX - (width - 20)) < 0.5)
    case "dark":
        try check("Environment.Dark.Style", traits.userInterfaceStyle == .dark)
        try check("Environment.Dark.Colors", brightness(UIColor.systemBackground.resolvedColor(with: traits)) < 0.2
                  && brightness(UIColor.label.resolvedColor(with: traits)) > 0.8)
    case "large":
        let category = UIApplication.shared.preferredContentSizeCategory
        try check("Environment.Large.Category", category.isAccessibilityCategory && traits.preferredContentSizeCategory == category)
        let body = UIFont.preferredFont(forTextStyle: .body)
        try check("Environment.Large.Fonts", body.pointSize > 17 * 1.5
                  && UIFontMetrics(forTextStyle: .body).scaledValue(for: 10) > 15)
        try check("Environment.Large.Layout", title.font.pointSize > 22 * 1.5 && title.frame.height > 40)
    default:
        throw CheckFailure(module: "Environment variant \(variant)")
    }
    report("screen environment-\(variant)")
}

private func brightness(_ color: UIColor) -> CGFloat {
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    color.getRed(&r, green: &g, blue: &b, alpha: &a)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b
}

private final class FixedBox: UIView {
    let size: CGSize
    init(width: CGFloat, height: CGFloat) {
        size = CGSize(width: width, height: height)
        super.init(frame: .zero)
        backgroundColor = .systemTeal
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
    override var intrinsicContentSize: CGSize { size }
}

/// The window's root for fixture://restore?step=pick|check: a workshop's sessions, with the chosen one and the list's scroll
/// position kept by state restoration. The runner picks one, sends the app home, has the system end the process,
/// and launches it again: the same session and position must come back.
final class RestoreJourneyController: UIViewController {
    private let sessions = UISegmentedControl(items: ["Morning", "Afternoon", "Evening"])
    private let list = UIScrollView()
    private var restored = false
    /// "pick" on the first launch, "check" on the launch after the process ended.
    private let step: String

    init(step: String) {
        self.step = step
        super.init(nibName: nil, bundle: nil)
        restorationIdentifier = "restore-journey"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        sessions.frame = CGRect(x: 30, y: 120, width: 300, height: 40)
        sessions.selectedSegmentIndex = 0
        sessions.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.list.contentOffset.y = CGFloat(self.sessions.selectedSegmentIndex) * 200
            report("screen restore-picked")
        }, for: .valueChanged)
        view.addSubview(sessions)
        list.frame = CGRect(x: 0, y: 200, width: 360, height: 300)
        list.contentSize = CGSize(width: 360, height: 1200)
        view.addSubview(list)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard step == "pick" else { return }
        report("screen restore-fresh")
    }

    override func encodeRestorableState(with coder: NSCoder) {
        super.encodeRestorableState(with: coder)
        coder.encode(sessions.selectedSegmentIndex, forKey: "session")
        coder.encode(Double(list.contentOffset.y), forKey: "offset")
        if step == "pick" { report("screen restore-saved") }
    }

    override func decodeRestorableState(with coder: NSCoder) {
        super.decodeRestorableState(with: coder)
        restored = true
        loadViewIfNeeded()
        sessions.selectedSegmentIndex = coder.decodeInteger(forKey: "session")
        list.contentOffset.y = CGFloat(coder.decodeDouble(forKey: "offset"))
    }

    override func applicationFinishedRestoringState() {
        super.applicationFinishedRestoringState()
        do {
            guard step == "check" else { return }
            try check("Restore.AfterProcessDeath", restored && sessions.selectedSegmentIndex == 2 && list.contentOffset.y == 400)
            report("screen restore-restored")
        } catch {
            report("FAIL \(error)")
        }
    }
}
