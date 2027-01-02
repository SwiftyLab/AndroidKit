import UIKit

/// The start screen: a label, a drawn image, a rounded card with a shadow you can drag and tap, a button that
/// pushes a second screen, and a list of the other demos. Everything sits in a vertical stack in a scroll
/// view, laid out with Auto Layout, so it fits in landscape and at large text sizes. The search bar finds any demo,
/// and any section or row on one, and goes straight to it.
final class HomeViewController: UIViewController {
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let titleLabel = UILabel()
    private let imageView = UIImageView()
    /// The card's place in the stack.
    private let cardArea = UIView()
    private let card = UIView()
    private let cardLabel = UILabel()
    private let button = UIButton(type: .system)
    private var cardX: NSLayoutConstraint!
    private var cardY: NSLayoutConstraint!
    private var colorIndex = 0
    private let colors: [UIColor] = [.systemBlue, .systemPink, .systemGreen, .systemOrange]

    /// How a demo is shown: pushed onto the home screen's navigation stack, or presented full screen in a
    /// navigation controller of its own (for a demo that sets up its own bars: large titles, a toolbar).
    enum Show { case push, ownNavigation }

    /// The other screens, in the order the list shows them.
    static let demos: [(title: String, subtitle: String, color: UIColor, show: Show, make: @MainActor () -> UIViewController)] = [
        ("Auto Layout", "Constraints, stack views and animated changes", .systemIndigo, .push, { AutoLayoutDemoViewController() }),
        ("Scroll view", "Flinging, paging and bouncing", .systemTeal, .push, { ScrollViewDemoViewController() }),
        ("Text input", "Text fields, a text view and the keyboard", .systemGreen, .push, { TextInputDemoViewController() }),
        ("TextKit", "Exclusion paths, attachments, tables and links", .systemBrown, .push, { TextKitDemoViewController() }),
        ("TextKit 2", "A document view built on layout fragments", .systemCyan, .push, { TextKit2DemoViewController() }),
        ("Text services", "Find, fonts, formatting, spelling and input views", .systemMint, .push, { TextServicesDemoViewController() }),
        ("Color emoji", "Emoji with shadows and colored text", .systemYellow, .push, { ColorEmojiDemoViewController() }),
        ("Grouped table", "Cell styles, checkmarks and reused rows", .systemBlue, .push, { TableViewDemoViewController(style: .grouped) }),
        ("Plain table", "The same rows with pinned section headers", .systemPurple, .push, { TableViewDemoViewController(style: .plain) }),
        ("Collection view", "A grid with pinned headers that re-flows", .systemPink, .push, { CollectionViewDemoViewController() }),
        ("Controls", "Switches, sliders, steppers, segments and buttons", .systemOrange, .push, { ControlsDemoViewController() }),
        ("Pickers", "Picker and date picker wheels, a calendar and search", .systemRed, .push, { PickersDemoViewController() }),
        ("Navigation", "Large titles, search, bar buttons and a toolbar", .systemBlue, .ownNavigation, { NavigationDemoViewController() }),
        ("Containers", "Tab bar, page and split view controllers", .systemTeal, .push, { ContainersDemoViewController() }),
        ("Presentation", "Sheets, popovers, alerts and custom transitions", .systemIndigo, .push, { PresentationDemoViewController() }),
        ("Documents", "Files, photos, PDF, printing, notifications, web", .systemBrown, .push, { DocumentsDemoViewController() }),
        ("Animation", "Springs, keyframes, property animators and dynamics", .systemPink, .push, { AnimationDemoViewController() }),
        ("Interaction", "Gestures, menus, the edit menu and haptics", .systemGreen, .push, { InteractionDemoViewController() }),
        ("Accessibility", "Status, rotor, large content and keyboard focus", .systemBlue, .push, { AccessibilityDemoViewController() }),
        ("Lists", "Compositional lists, swipe actions and accessories", .systemPurple, .push, { ListsDemoViewController() }),
        ("Drag and drop", "Items, lists, text and band selection", .systemTeal, .push, { DragDropDemoViewController() }),
        ("Views", "Snapshots, parallax, hover, corners and windows", .systemIndigo, .push, { ViewsDemoViewController() }),
        ("System", "Device, screen, dark mode, symbols and URLs", .systemGray, .push, { SystemDemoViewController() }),
        ("Frameworks", "Maps, SwiftUI, media, contacts and the other frameworks", .systemGreen, .push, { FrameworksViewController() }),
        ("Checks", "Each framework's round trip through Android, with its result", .systemRed, .push, { ChecksViewController() }),
    ] + androidDemos

    #if os(Android)
    static let androidDemos: [(title: String, subtitle: String, color: UIColor, show: Show, make: @MainActor () -> UIViewController)] = [
        ("App controllers", "Immersive mode, segues, the color picker and shortcuts", .systemOrange, .push, { AppControllersDemoViewController() }),
        ("Theme", "Text, colors and controls in each theme, live", .systemPurple, .push, { ThemeDemoViewController() }),
    ]
    #else
    static let androidDemos: [(title: String, subtitle: String, color: UIColor, show: Show, make: @MainActor () -> UIViewController)] = []
    #endif

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Hello, UIKit"
        view.backgroundColor = .systemGroupedBackground
        setUpSearch()

        scrollView.alwaysBounceVertical = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        stack.axis = .vertical
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        titleLabel.text = "UIKit on Android, drawn by Swift."
        titleLabel.font = .preferredFont(forTextStyle: .title2)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.numberOfLines = 0
        titleLabel.textAlignment = .center
        titleLabel.accessibilityTraits = [.staticText, .header]
        stack.addArrangedSubview(titleLabel)

        imageView.image = Self.makeBadge(size: CGSize(width: 96, height: 96))
        imageView.contentMode = .scaleAspectFit
        imageView.accessibilityLabel = "Star badge"
        stack.addArrangedSubview(Self.centering(imageView, size: CGSize(width: 96, height: 96)))

        stack.addArrangedSubview(cardArea)
        setUpCard()

        button.setTitle("Show details", for: .normal)
        button.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.addAction(UIAction { [weak self] _ in
            self?.navigationController?.pushViewController(DetailViewController(), animated: true)
        }, for: .touchUpInside)
        stack.addArrangedSubview(Self.centering(button, size: nil))

        let header = UILabel()
        header.text = "More demos"
        header.font = .preferredFont(forTextStyle: .headline)
        header.adjustsFontForContentSizeCategory = true
        header.accessibilityTraits = [.staticText, .header]
        stack.addArrangedSubview(header)
        stack.setCustomSpacing(8, after: header)
        stack.addArrangedSubview(makeDemoList())

        let content = scrollView.contentLayoutGuide, frame = scrollView.frameLayoutGuide
        let readable = view.readableContentGuide
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            // The content scrolls vertically only: as wide as the scroll view, as tall as the stack.
            content.widthAnchor.constraint(equalTo: frame.widthAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 24),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -32),
            // At a readable width inside the margins and safe area (clear of a landscape camera cutout).
            stack.leadingAnchor.constraint(equalTo: readable.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: readable.trailingAnchor),
        ])
    }

    // MARK: Search

    private lazy var searchIndex = DemoSearchIndex()
    private var searchController: UISearchController?

    private func setUpSearch() {
        let results = DemoSearchResultsController(index: searchIndex)
        results.onChoose = { [weak self] in self?.go(to: $0.destination) }
        let search = UISearchController(searchResultsController: results)
        search.searchResultsUpdater = results
        search.searchBar.placeholder = "Search demos, sections and rows"
        navigationItem.searchController = search
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true
        searchController = search
    }

    /// Ends the search and opens `destination`: its page as the list would, then, for a section or a row, scrolls
    /// to it and flashes it.
    func go(to destination: DemoDestination) {
        if let search = searchController, search.isActive {
            search.searchBar.text = ""
            search.isActive = false
        }
        DemoReveal.whenSettled(self) { [weak self] in self?.open(destination) }
    }

    private func open(_ destination: DemoDestination) {
        guard let navigation = navigationController else { return }
        navigation.popToViewController(self, animated: false)
        switch destination {
        case let .page(i):
            let demo = Self.demos[i]
            show(demo.make(), as: demo.show)
        case let .element(page, locator):
            let demo = Self.demos[page]
            let controller = demo.make()
            show(controller, as: demo.show)
            DemoReveal.reveal(locator, in: controller)
        case let .frameworkGroup(group):
            let frameworks = FrameworksViewController()
            navigation.pushViewController(frameworks, animated: true)
            DemoReveal.reveal(.tableSection(table: 0, section: group), in: frameworks)
        case let .frameworkDemo(group, row):
            let frameworks = FrameworksViewController()
            let controller = frameworks.demoController(at: IndexPath(row: row, section: group))
            // Back from the demo goes to its place on the Frameworks screen, as if it had been opened from there.
            navigation.setViewControllers(navigation.viewControllers + [frameworks, controller], animated: true)
        case let .check(row):
            let checks = ChecksViewController()
            navigation.pushViewController(checks, animated: true)
            DemoReveal.reveal(.tableRow(table: 0, IndexPath(row: row, section: 0)), in: checks)
        }
    }

    // MARK: The card

    private func setUpCard() {
        cardArea.translatesAutoresizingMaskIntoConstraints = false
        card.translatesAutoresizingMaskIntoConstraints = false
        cardLabel.translatesAutoresizingMaskIntoConstraints = false
        card.backgroundColor = colors[0]
        card.layer.cornerRadius = 24
        card.layer.shadowColor = UIColor.black.cgColor
        card.layer.shadowOpacity = 0.3
        card.layer.shadowRadius = 12
        card.layer.shadowOffset = CGSize(width: 0, height: 6)
        cardLabel.text = "Drag me, tap me"
        cardLabel.textColor = .white
        cardLabel.font = UIFontMetrics(forTextStyle: .title3).scaledFont(for: .boldSystemFont(ofSize: 20))
        cardLabel.adjustsFontForContentSizeCategory = true
        cardLabel.textAlignment = .center
        cardLabel.numberOfLines = 0
        card.addSubview(cardLabel)
        // The card sits in the scroll view, over the stack, so it stays on top of (and touchable over) the
        // rest when dragged away from its place in the stack, which `cardArea` keeps.
        scrollView.addSubview(card)

        let pan: UIPanGestureRecognizer
        #if os(Android)
        // No ObjC runtime: Android adds closure-based recognizers (or targets adopting SelectorPerforming).
        card.addGestureRecognizer(UITapGestureRecognizer { [weak self] _ in self?.cardTapped() })
        pan = UIPanGestureRecognizer { [weak self] in self?.cardPanned($0 as! UIPanGestureRecognizer) }
        #else
        card.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(handleTap)))
        pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        #endif
        card.addGestureRecognizer(pan)
        // Dragging the card moves the card; dragging anywhere else scrolls.
        scrollView.panGestureRecognizer.require(toFail: pan)

        // VoiceOver and TalkBack read the card as one button (its label comes from cardLabel); a double tap
        // taps it, and the actions menu can put it back.
        card.isAccessibilityElement = true
        card.accessibilityTraits = .button
        card.accessibilityHint = "Changes its color"
        card.accessibilityCustomActions = [UIAccessibilityCustomAction(name: "Move back") { [weak self] _ in
            self?.moveCardBack()
            return true
        }]

        cardX = card.centerXAnchor.constraint(equalTo: cardArea.centerXAnchor)
        cardY = card.centerYAnchor.constraint(equalTo: cardArea.centerYAnchor)
        let preferredWidth = card.widthAnchor.constraint(equalToConstant: 320)
        preferredWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            cardX, cardY, preferredWidth,
            card.widthAnchor.constraint(lessThanOrEqualTo: cardArea.widthAnchor),
            card.heightAnchor.constraint(equalToConstant: 160),
            cardArea.heightAnchor.constraint(equalToConstant: 184),
            cardLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            cardLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            cardLabel.centerYAnchor.constraint(equalTo: card.centerYAnchor),
        ])
    }

    private func cardTapped() {
        colorIndex = (colorIndex + 1) % colors.count
        UIView.animate(withDuration: 0.3) {
            self.card.backgroundColor = self.colors[self.colorIndex]
            self.card.transform = self.card.transform.scaledBy(x: 1.05, y: 1.05)
        } completion: { _ in
            UIView.animate(withDuration: 0.2) { self.card.transform = self.card.transform.scaledBy(x: 1 / 1.05, y: 1 / 1.05) }
        }
    }

    private func cardPanned(_ pan: UIPanGestureRecognizer) {
        let t = pan.translation(in: view)
        cardX.constant += t.x
        cardY.constant += t.y
        pan.setTranslation(.zero, in: view)
    }

    private func moveCardBack() {
        cardX.constant = 0
        cardY.constant = 0
        UIView.animate(withDuration: 0.3) { self.view.layoutIfNeeded() }
    }

    // MARK: The demo list

    /// A rounded group of rows, one a demo, with separators between them, like a settings list.
    private func makeDemoList() -> UIView {
        let group = UIView()
        group.backgroundColor = .secondarySystemGroupedBackground
        group.layer.cornerRadius = 12
        group.clipsToBounds = true
        let rows = UIStackView()
        rows.axis = .vertical
        rows.translatesAutoresizingMaskIntoConstraints = false
        group.addSubview(rows)
        NSLayoutConstraint.activate([
            rows.topAnchor.constraint(equalTo: group.topAnchor),
            rows.bottomAnchor.constraint(equalTo: group.bottomAnchor),
            rows.leadingAnchor.constraint(equalTo: group.leadingAnchor),
            rows.trailingAnchor.constraint(equalTo: group.trailingAnchor),
        ])
        for (i, demo) in Self.demos.enumerated() {
            if i > 0 { rows.addArrangedSubview(DemoRow.separator()) }
            let row = DemoRow(title: demo.title, subtitle: demo.subtitle, color: demo.color)
            row.addAction(UIAction { [weak self] _ in self?.show(demo.make(), as: demo.show) }, for: .touchUpInside)
            rows.addArrangedSubview(row)
        }
        return group
    }

    private func show(_ demo: UIViewController, as show: Show) {
        switch show {
        case .push:
            navigationController?.pushViewController(demo, animated: true)
        case .ownNavigation:
            // A Close button next to the demo's own leading items; Android's back closes it too.
            demo.loadViewIfNeeded()
            let close = UIBarButtonItem(systemItem: .close, primaryAction: UIAction { [weak demo] _ in
                demo?.dismiss(animated: true)
            })
            demo.navigationItem.leftBarButtonItems = [close] + (demo.navigationItem.leftBarButtonItems ?? [])
            let nav = UINavigationController(rootViewController: demo)
            nav.modalPresentationStyle = .fullScreen
            present(nav, animated: true)
        }
    }

    /// A view that centres `view` horizontally (at `size`, or its own size) and is as tall as it.
    private static func centering(_ view: UIView, size: CGSize?) -> UIView {
        let container = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(view)
        var constraints = [
            view.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            view.topAnchor.constraint(equalTo: container.topAnchor),
            view.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            view.widthAnchor.constraint(lessThanOrEqualTo: container.widthAnchor),
        ]
        if let size {
            constraints += [view.widthAnchor.constraint(equalToConstant: size.width), view.heightAnchor.constraint(equalToConstant: size.height)]
        }
        NSLayoutConstraint.activate(constraints)
        return container
    }

    /// A badge drawn with UIGraphicsImageRenderer: a gradient-free ring, a star path and text.
    static func makeBadge(size: CGSize) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { context in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 4, dy: 4)
            UIColor.systemYellow.setFill()
            UIBezierPath(ovalIn: rect).fill()
            UIColor.systemOrange.setStroke()
            let ring = UIBezierPath(ovalIn: rect)
            ring.lineWidth = 4
            ring.stroke()

            let star = UIBezierPath()
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            for i in 0..<10 {
                let radius: CGFloat = i % 2 == 0 ? size.width * 0.32 : size.width * 0.14
                let angle = CGFloat(i) * .pi / 5 - .pi / 2
                let p = CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
                if i == 0 { star.move(to: p) } else { star.addLine(to: p) }
            }
            star.close()
            UIColor.white.setFill()
            star.fill()
        }
    }
}

/// One row of the demo list: a colored tile, a title and a subtitle, and a chevron. It highlights while
/// touched and sends `.touchUpInside` when tapped; VoiceOver and TalkBack read it as one button.
private final class DemoRow: UIControl {
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()

    init(title: String, subtitle: String, color: UIColor) {
        super.init(frame: .zero)
        let tile = UIView()
        tile.backgroundColor = color
        tile.layer.cornerRadius = 8
        titleLabel.text = title
        titleLabel.font = .preferredFont(forTextStyle: .body)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.numberOfLines = 0
        subtitleLabel.text = subtitle
        subtitleLabel.font = .preferredFont(forTextStyle: .footnote)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = .secondaryLabel
        subtitleLabel.numberOfLines = 0
        let chevron = UIImageView(image: Self.chevron)
        chevron.contentMode = .center
        chevron.tintColor = .tertiaryLabel

        let labels = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        labels.axis = .vertical
        labels.spacing = 2
        for v in [tile, labels, chevron] {
            v.translatesAutoresizingMaskIntoConstraints = false
            v.isUserInteractionEnabled = false
            addSubview(v)
        }
        NSLayoutConstraint.activate([
            tile.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            tile.centerYAnchor.constraint(equalTo: centerYAnchor),
            tile.widthAnchor.constraint(equalToConstant: 30),
            tile.heightAnchor.constraint(equalToConstant: 30),
            labels.leadingAnchor.constraint(equalTo: tile.trailingAnchor, constant: 14),
            labels.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            labels.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
            chevron.leadingAnchor.constraint(equalTo: labels.trailingAnchor, constant: 8),
            chevron.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            chevron.centerYAnchor.constraint(equalTo: centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 10),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 56),
        ])
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isHighlighted: Bool {
        didSet { backgroundColor = isHighlighted ? .systemGray4 : nil }
    }

    /// A hairline between rows, inset to start under the titles.
    static func separator() -> UIView {
        let container = UIView()
        let line = UIView()
        line.backgroundColor = .separator
        line.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(line)
        NSLayoutConstraint.activate([
            container.heightAnchor.constraint(equalToConstant: 1),
            line.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 60),
            line.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            line.topAnchor.constraint(equalTo: container.topAnchor),
            line.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        return container
    }

    /// A disclosure chevron, drawn. A template, so that its color follows the theme and dark mode.
    private static let chevron = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 16)).image { _ in
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 2, y: 2))
        path.addLine(to: CGPoint(x: 8, y: 8))
        path.addLine(to: CGPoint(x: 2, y: 14))
        path.lineWidth = 2.5
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        UIColor.black.setStroke()
        path.stroke()
    }.withRenderingMode(.alwaysTemplate)
}

#if !os(Android)
extension HomeViewController {
    @objc private func handleTap() { cardTapped() }
    @objc private func handlePan(_ pan: UIPanGestureRecognizer) { cardPanned(pan) }
}
#endif
