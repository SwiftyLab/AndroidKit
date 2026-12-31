import UIKit

/// A studio's page: a scroll view holding a stack of child view controllers. Scrolling fades a top bar in, moves
/// the anchor tabs into a strip pinned under it once they reach the top, and keeps the tab of the section on top
/// highlighted. Tapping a tab jumps to its section. A horizontal strip of times centers the one chosen and enables
/// the book button, which opens the booking sheet.
final class StudioProfileViewController: UIViewController, UIScrollViewDelegate, UICollectionViewDelegate,
                                         UIAdaptivePresentationControllerDelegate {
    static let bottom: CGFloat = 592
    private static let barHeight: CGFloat = 76
    private static let tabsHeight: CGFloat = 44

    let studio: String
    private let art: DiscoveryViewController.Workshop
    private let scroll = UIScrollView()
    private let stack = UIStackView()
    private let bar = UIView()
    private let barTitle: UILabel
    private let tabs = UIStackView()
    private let tabSlot = UIView()
    private let pinned = UIView()
    private let book = WorkshopStyle.primary("Choose a time", enabled: false)
    private let names = ["Times", "About", "Reviews"]
    private var sections: [UIViewController] = []
    private(set) var times = ["10:00", "11:30", "13:00", "14:30", "16:00", "17:30"]
    private var slots: UICollectionView!
    private(set) var chosenTime: String?
    var finished: (() -> Void)?

    init(studio: String, art: DiscoveryViewController.Workshop) {
        self.studio = studio
        self.art = art
        barTitle = WorkshopStyle.label(studio, size: 17, weight: .bold)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = WorkshopStyle.paper
        scroll.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: Self.bottom)
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.showsVerticalScrollIndicator = false
        scroll.delegate = self
        scroll.contentInset.bottom = 84
        view.addSubview(scroll)
        stack.axis = .vertical
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
        ])
        add(hero(), height: 180)
        add(info(), height: 90)
        let tabHolder = UIViewController()
        tabHolder.view.addSubview(tabSlot)
        tabSlot.frame = CGRect(x: 0, y: 0, width: 360, height: Self.tabsHeight)
        add(tabHolder, height: Self.tabsHeight)
        sections = [timesSection(), text("About", lines: [
            "A shared room by the river, with two wheels,",
            "a drying rack and a long table for glazing.",
            "Sessions are small: six people at most, so",
            "everyone gets time at a wheel. Aprons, clay",
            "and tools are ready when you arrive.",
        ]), reviews()]
        add(sections[0], height: 100)
        add(sections[1], height: 200)
        add(sections[2], height: 330)
        add(text("Getting there", lines: ["Riverside Yard, unit 4", "Five minutes from the ferry stop"]), height: 120)

        bar.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: Self.barHeight)
        bar.backgroundColor = WorkshopStyle.paper
        bar.alpha = 0
        barTitle.frame = CGRect(x: 20, y: 44, width: 320, height: 24)
        bar.addSubview(barTitle)
        view.addSubview(bar)
        pinned.frame = CGRect(x: 0, y: Self.barHeight, width: view.bounds.width, height: Self.tabsHeight)
        pinned.backgroundColor = WorkshopStyle.paper
        pinned.isHidden = true
        view.addSubview(pinned)
        tabs.frame = CGRect(x: 20, y: 4, width: 320, height: 36)
        tabs.distribution = .fillEqually
        tabs.spacing = 8
        for (index, name) in names.enumerated() {
            let tab = WorkshopStyle.chip(name, selected: index == 0)
            tab.addAction(UIAction { [weak self] _ in self?.jump(to: index) }, for: .touchUpInside)
            tabs.addArrangedSubview(tab)
        }
        tabSlot.addSubview(tabs)

        let footer = UIView(frame: CGRect(x: 0, y: Self.bottom - 76, width: view.bounds.width, height: 76))
        footer.backgroundColor = WorkshopStyle.paper
        book.frame = CGRect(x: 20, y: 12, width: 320, height: 52)
        book.addAction(UIAction { [weak self] _ in self?.showBooking() }, for: .touchUpInside)
        footer.addSubview(book)
        view.addSubview(footer)
    }

    private var reported = false

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !reported else { return }
        reported = true
        view.layoutIfNeeded()
        screen("profile") {
            try check("Profile.ChildStack", children.count == 7 && stack.arrangedSubviews.count == 7
                      && children.allSatisfy { $0.view.superview === stack })
            try check("Profile.BarHidden", bar.alpha == 0 && tabs.superview === tabSlot && !book.isEnabled)
        }
    }

    private func add(_ child: UIViewController, height: CGFloat) {
        addChild(child)
        child.view.translatesAutoresizingMaskIntoConstraints = false
        child.view.heightAnchor.constraint(equalToConstant: height).isActive = true
        stack.addArrangedSubview(child.view)
        child.didMove(toParent: self)
    }

    private func hero() -> UIViewController {
        let page = UIViewController()
        let art = UIImageView(image: DiscoveryViewController.banner(self.art))
        art.frame = CGRect(x: 0, y: 0, width: 360, height: 180)
        art.contentMode = .scaleAspectFill
        art.clipsToBounds = true
        page.view.addSubview(art)
        return page
    }

    private func info() -> UIViewController {
        let page = UIViewController()
        let name = WorkshopStyle.label(studio, size: 26, weight: .bold)
        name.frame = CGRect(x: 20, y: 16, width: 320, height: 34)
        page.view.addSubview(name)
        let detail = WorkshopStyle.label("River District   /   4.8 from 126 visits", size: 15, color: WorkshopStyle.muted)
        detail.frame = CGRect(x: 20, y: 54, width: 320, height: 22)
        page.view.addSubview(detail)
        return page
    }

    private func heading(_ title: String, in page: UIViewController) {
        let label = WorkshopStyle.label(title, size: 13, weight: .bold, color: WorkshopStyle.muted)
        label.frame = CGRect(x: 20, y: 8, width: 320, height: 20)
        page.view.addSubview(label)
    }

    private func text(_ title: String, lines: [String]) -> UIViewController {
        let page = UIViewController()
        heading(title.uppercased(), in: page)
        let body = WorkshopStyle.label(lines.joined(separator: "\n"), size: 15, lines: 0)
        body.frame = CGRect(x: 20, y: 34, width: 320, height: CGFloat(lines.count) * 24)
        page.view.addSubview(body)
        return page
    }

    private func reviews() -> UIViewController {
        let page = UIViewController()
        heading("REVIEWS", in: page)
        let quotes = [("Mira", "The wheel day was the best part of my week."),
                      ("Jon", "Clear teaching and plenty of clay to go round."),
                      ("Ada", "Small group, so lots of time on the wheel."),
                      ("Rui", "Left with six cups I actually like.")]
        for (index, quote) in quotes.enumerated() {
            let card = UIView(frame: CGRect(x: 20, y: 36 + CGFloat(index) * 72, width: 320, height: 62))
            card.backgroundColor = .white
            card.layer.cornerRadius = 12
            let who = WorkshopStyle.label(quote.0, size: 14, weight: .bold)
            who.frame = CGRect(x: 14, y: 8, width: 290, height: 20)
            card.addSubview(who)
            let said = WorkshopStyle.label(quote.1, size: 14, color: WorkshopStyle.muted)
            said.frame = CGRect(x: 14, y: 30, width: 296, height: 22)
            card.addSubview(said)
            page.view.addSubview(card)
        }
        return page
    }

    private func timesSection() -> UIViewController {
        let page = UIViewController()
        heading("TIMES ON SAT 18 MAY", in: page)
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 84, height: 40)
        layout.minimumLineSpacing = 10
        layout.sectionInset = UIEdgeInsets(top: 0, left: 20, bottom: 0, right: 20)
        slots = UICollectionView(frame: CGRect(x: 0, y: 40, width: 360, height: 40), collectionViewLayout: layout)
        slots.backgroundColor = .clear
        slots.showsHorizontalScrollIndicator = false
        slots.delegate = self
        let cell = UICollectionView.CellRegistration<UICollectionViewCell, String> { [weak self] cell, _, time in
            cell.contentView.subviews.forEach { $0.removeFromSuperview() }
            let chip = WorkshopStyle.chip(time, selected: time == self?.chosenTime)
            chip.isUserInteractionEnabled = false
            chip.frame = cell.contentView.bounds
            chip.layer.cornerRadius = 12
            cell.contentView.addSubview(chip)
        }
        let source = UICollectionViewDiffableDataSource<Int, String>(collectionView: slots) { view, path, time in
            view.dequeueConfiguredReusableCell(using: cell, for: path, item: time)
        }
        var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
        snapshot.appendSections([0])
        snapshot.appendItems(times)
        source.apply(snapshot, animatingDifferences: false)
        slotsSource = source
        page.view.addSubview(slots)
        return page
    }
    private var slotsSource: AnyObject?

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        chosenTime = times[indexPath.item]
        for path in collectionView.indexPathsForVisibleItems {
            if let chip = collectionView.cellForItem(at: path)?.contentView.subviews.first as? UIButton {
                WorkshopStyle.style(chip, selected: path == indexPath)
            }
        }
        collectionView.scrollToItem(at: indexPath, at: .centeredHorizontally, animated: false)
        book.setTitle("Book \(chosenTime!)", for: .normal)
        WorkshopStyle.setEnabled(book, true)
        screen("profile-slot") {
            let frame = try unwrapped(collectionView.layoutAttributesForItem(at: indexPath)?.frame)
            try check("Profile.SlotCentered", abs(frame.midX - collectionView.contentOffset.x - collectionView.bounds.width / 2) < 1
                      && collectionView.indexPathsForSelectedItems == [indexPath] && book.isEnabled
                      && bar.alpha == 1 && tabs.superview === pinned)
        }
    }

    // MARK: Scrolling

    /// Where each section's top sits under the bar and the pinned tabs.
    private func anchor(of index: Int) -> CGFloat {
        sections[index].view.frame.minY - Self.barHeight - Self.tabsHeight
    }

    // The strip of times reports to this delegate too: only the page's own scrolling moves the bar and the tabs.
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView === scroll else { return }
        let offset = scrollView.contentOffset.y
        bar.alpha = min(max((offset - 60) / 60, 0), 1)
        let pin = offset + Self.barHeight >= tabSlot.superview!.frame.minY
        if pin, tabs.superview !== pinned {
            pinned.addSubview(tabs)
            pinned.isHidden = false
        } else if !pin, tabs.superview !== tabSlot {
            tabSlot.addSubview(tabs)
            pinned.isHidden = true
        }
        let current = (0..<sections.count).last { anchor(of: $0) <= offset + 1 } ?? 0
        highlight(current)
    }

    private func highlight(_ index: Int) {
        for (position, tab) in tabs.arrangedSubviews.enumerated() {
            if let tab = tab as? UIButton { WorkshopStyle.style(tab, selected: position == index) }
        }
    }

    // A drag comes to rest on the nearest section, so the page never stops halfway through one.
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if scrollView === scroll, !decelerate { settle() }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        if scrollView === scroll { settle() }
    }

    private func settle() {
        let offset = scroll.contentOffset.y
        let stops = [0] + (0..<sections.count).map(anchor(of:))
        let nearest = stops.min { abs($0 - offset) < abs($1 - offset) } ?? 0
        scroll.setContentOffset(CGPoint(x: 0, y: nearest), animated: false)
        guard !settledOnce else { return }
        settledOnce = true
        screen("profile-scrolled") {
            try check("Profile.StickyTabs", tabs.superview === pinned && !pinned.isHidden && bar.alpha == 1)
            try check("Profile.TabFollowsScroll", selectedTab == 1 && nearest == anchor(of: 1))
        }
    }
    private var settledOnce = false

    private var selectedTab: Int? {
        tabs.arrangedSubviews.firstIndex { ($0 as? UIButton)?.isSelected == true }
    }

    private func jump(to index: Int) {
        scroll.setContentOffset(CGPoint(x: 0, y: anchor(of: index)), animated: false)
        screen("profile-" + names[index].lowercased()) {
            try check("Profile.AnchorTabs", selectedTab == index && tabs.superview === pinned
                      && abs(sections[index].view.convert(CGPoint.zero, to: view).y - Self.barHeight - Self.tabsHeight) < 0.5)
        }
    }

    // MARK: Booking

    private func showBooking() {
        guard let chosenTime else { return }
        let sheet = BookingSheetViewController(studio: studio, times: times, time: chosenTime) { [weak self] booking in
            self?.dismiss(animated: false) {
                screen("booked") {
                    try check("Booking.Confirmed", booking.guests == 2 && booking.time == "14:30" && booking.day == "Sat 18 May")
                }
                self?.finished?()
            }
        }
        sheet.presentationController?.delegate = self
        present(sheet, animated: false)
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        screen("booking-dismissed") {
            try check("Booking.DragDismiss", presentedViewController == nil && chosenTime == "14:30" && book.isEnabled)
        }
    }
}

private struct MissingValue: Error {}

/// The value, or a failure the journey reports.
func unwrapped<T>(_ value: T?) throws -> T {
    guard let value else { throw MissingValue() }
    return value
}
