import Foundation
import Testing
@testable import UIKit
@testable import UIKitPlatform

extension SharedStateTests {
/// iOS 26's look in the iOS theme: the floating tab bar, glass bar items and floating sheets, with the measurements of
/// iOS 26's own (taken on its simulator), and the pre-iOS 26 look of `iOSCompatible`.
@MainActor @Suite struct ThemeGlassTests {
    private static let traits = UITraitCollection { $0.userInterfaceStyle = .light; $0.theme = .iOS }

    private func resolved(_ color: UIColor?) -> UIColor? { color?.resolvedColor(with: Self.traits) }

    /// Runs `body` with `root` in a visible window 411 points wide, as a phone's, in `theme` and the light appearance.
    private func withWindow(_ root: UIViewController, _ theme: UITheme = .iOS, _ body: @MainActor (UIWindow) throws -> Void) rethrows {
        let app = UIApplication._shared ?? UIApplication(), savedShared = UIApplication._shared, windows = app._windows
        UIApplication._shared = app
        UITheme.current = theme
        defer {
            UITheme.current = .iOSCompatible
            app._windows = windows
            UIApplication._shared = savedShared
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 411, height: 800))
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = root
        window.makeKeyAndVisible()
        _TraitChanges.updateAll(fallback: nil)
        window.layoutIfNeeded()
        try body(window)
    }

    private func all<V: UIView>(_ type: V.Type, in view: UIView) -> [V] {
        view.subviews.flatMap { (($0 as? V).map { [$0] } ?? []) + all(type, in: $0) }
    }

    private func screen(_ title: String) -> UIViewController {
        let vc = UIViewController()
        vc.title = title
        vc.view.backgroundColor = .systemBackground
        return vc
    }

    private func image(_ side: CGFloat = 24) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { _ in
            UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: side, height: side)).fill()
        }
    }

    private final class Grid: UICollectionViewController, @unchecked Sendable {
        init() {
            let layout = UICollectionViewFlowLayout()
            layout.itemSize = CGSize(width: 100, height: 60)
            super.init(collectionViewLayout: layout)
        }
        required init?(coder: NSCoder) { nil }
        override func viewDidLoad() {
            super.viewDidLoad()
            collectionView.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        }
        override func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { 50 }
        override func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
            collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
        }
    }

    private func tabs(_ count: Int, first: UIViewController) -> UITabBarController {
        let controller = UITabBarController()
        var screens = [first]
        for i in 1..<count { screens.append(screen("Tab \(i)")) }
        for (i, vc) in screens.enumerated() { vc.tabBarItem = UITabBarItem(title: "Tab \(i)", image: image(), tag: i) }
        controller.viewControllers = screens
        return controller
    }

    // MARK: Tab bar

    @Test func tabBarIsAFloatingCapsuleOverScrolledContent() throws {
        let grid = Grid()
        let controller = tabs(4, first: grid)
        try withWindow(controller) { window in
            grid.collectionView.contentOffset.y = 600
            window.layoutIfNeeded()
            let bar = controller.tabBar
            // iOS 26: the capsule is 62 points high, 21 from the sides and from the screen's bottom.
            #expect(bar.frame == CGRect(x: 0, y: 717, width: 411, height: 83))
            let platter = try #require(all(_GlassCapsuleView.self, in: bar).first)
            #expect(!platter.isHidden && platter.frame == CGRect(x: 21, y: 0, width: 369, height: 62))
            #expect(platter.layer.cornerRadius == 31)
            let fill = try #require(resolved(platter.backgroundColor))
            #expect(fill._a > 0.8)
            // Items 4 points inside it, each reaching 10 points past its share; the content stays clear of them.
            let buttons = bar.subviews.compactMap { $0 as? _TabBarButton }
            #expect(buttons.count == 4)
            #expect(buttons.first?.frame.minX == 25 && buttons.last?.frame.maxX == 386)
            #expect(buttons.allSatisfy { $0.frame.minY == 4 && $0.frame.height == 54 && abs($0.frame.width - 100.25) < 0.01 })
            let selected = try #require(buttons.first), other = buttons[1]
            #expect(selected.titleLabel.frame.minY == 35 && abs(selected.imageView.frame.midY - 20) < 0.5)
            #expect(resolved(other.titleLabel.textColor) == resolved(.label) && resolved(other.imageView.tintColor) == resolved(.label))
            #expect(resolved(selected.titleLabel.textColor) == resolved(.tintColor))
            #expect(grid.collectionView.adjustedContentInset.bottom == 83)
            // At the content's end, the capsule keeps its glass.
            grid.collectionView.contentOffset.y = grid.collectionView.contentSize.height - grid.collectionView.bounds.height + 83
            window.layoutIfNeeded()
            #expect(!platter.isHidden && (resolved(platter.backgroundColor)?._a ?? 0) > 0.8)
        }
    }

    @Test func tabBarLensFollowsTheSelectionAndAFewTabsMakeANarrowerCapsule() throws {
        let controller = tabs(3, first: screen("Tab 0"))
        try withWindow(controller) { window in
            let bar = controller.tabBar
            let platter = try #require(all(_GlassCapsuleView.self, in: bar).first)
            #expect(platter.frame == CGRect(x: 51.5, y: 0, width: 308, height: 62))
            let buttons = bar.subviews.compactMap { $0 as? _TabBarButton }
            let lens = try #require(bar.subviews.first { $0 !== platter && $0.layer.cornerRadius == 27 && !$0.isHidden })
            #expect(lens.frame == buttons[0].frame)
            controller.selectedIndex = 2
            window.layoutIfNeeded()
            #expect(lens.frame == buttons[2].frame)
        }
    }

    // MARK: Navigation bar

    @Test func backButtonIsAGlassCircleAndImageItemsShareACapsule() throws {
        let first = screen("First"), second = screen("Second")
        let save = UIBarButtonItem(image: image(), style: .plain, target: nil, action: nil)
        let share = UIBarButtonItem(image: image(), style: .plain, target: nil, action: nil)
        second.navigationItem.rightBarButtonItems = [share, save]
        first.navigationItem.backButtonTitle = "Home"
        let nav = UINavigationController(rootViewController: first)
        try withWindow(nav) { window in
            nav.pushViewController(second, animated: false)
            window.layoutIfNeeded()
            let bar = nav.navigationBar
            // iOS 26: a 54-point bar with 44-point capsules at its top, 16 points from its sides.
            #expect(bar.frame.height == 54 && second.view.safeAreaInsets.top == bar.frame.maxY)
            let content = try #require(bar._content), back = try #require(content.backButton)
            #expect(back.frame == CGRect(x: 16, y: 0, width: 44, height: 44) && back._title == nil)
            #expect(back.accessibilityLabel == "Home")
            #expect(all(_GlassCapsuleView.self, in: back).first?.frame == back.bounds)
            let capsules = all(_GlassCapsuleView.self, in: bar).filter { $0.superview === bar }
            #expect(capsules.count == 1)
            let capsule = try #require(capsules.first)
            // Two 24-point images, 10 points from the ends and 28 apart.
            #expect(capsule.frame == CGRect(x: 299, y: 0, width: 96, height: 44) && capsule.layer.cornerRadius == 22)
            let saveButton = try #require(save._view as? _BarButton), shareButton = try #require(share._view as? _BarButton)
            #expect(saveButton.frame.minX >= capsule.frame.minX && shareButton.frame.maxX <= capsule.frame.maxX)
            #expect(saveButton.frame.maxX <= shareButton.frame.minX && saveButton.frame.height == 36 && saveButton.frame.minY == 4)
            #expect(saveButton.imageView?.frame.size == CGSize(width: 24, height: 24))
            #expect(saveButton.imageView.map { $0.convert($0.bounds, to: bar).minX } == 309)
            // In glass, iOS 26 draws them in the label color (measured on an iOS 27 simulator).
            #expect(resolved(saveButton.currentTitleColor) == resolved(.label))
            // The title stays clear of the items, centered.
            #expect(content.titleLabel.frame.minX >= 72 && content.titleLabel.frame.maxX <= capsule.frame.minX - 12)
            #expect(content.titleLabel.frame.midY == 22)
        }
    }

    /// In glass, iOS 26 ignores the bar's tint: the chevron, titles and images have the label color, and only an
    /// item's own tint colors it (measured on an iOS 27 simulator with a red bar tint and a green item).
    @Test func glassItemsIgnoreTheBarsTint() throws {
        let first = screen("First"), second = screen("Second")
        let mine = UIBarButtonItem(image: image(), style: .plain, target: nil, action: nil)
        mine.tintColor = .systemGreen
        let share = UIBarButtonItem(image: image(), style: .plain, target: nil, action: nil)
        second.navigationItem.rightBarButtonItems = [share, mine]
        second.navigationItem.leftItemsSupplementBackButton = true
        let edit = UIBarButtonItem(title: "Edit", style: .plain, target: nil, action: nil)
        second.navigationItem.leftBarButtonItem = edit
        let nav = UINavigationController(rootViewController: first)
        nav.navigationBar.tintColor = .systemRed
        try withWindow(nav) { window in
            nav.pushViewController(second, animated: false)
            window.layoutIfNeeded()
            let back = try #require(nav.navigationBar._content?.backButton)
            back.layoutIfNeeded()
            let chevron = try #require(all(UIImageView.self, in: back).first)
            #expect(resolved(chevron.tintColor) == resolved(.label))
            #expect(resolved((share._view as? UIButton)?.currentTitleColor) == resolved(.label))
            #expect(resolved((edit._view as? UIButton)?.currentTitleColor) == resolved(.label))
            #expect(resolved((mine._view as? UIButton)?.currentTitleColor) == resolved(.systemGreen))
        }
    }

    @Test func titledAndProminentItemsHaveTheirOwnCapsules() throws {
        let root = screen("Root")
        let done = UIBarButtonItem(title: "Done", style: .plain, target: nil, action: nil)
        let add = UIBarButtonItem(title: "Add", style: .prominent, target: nil, action: nil)
        let picture = UIBarButtonItem(image: image(), style: .plain, target: nil, action: nil)
        root.navigationItem.rightBarButtonItems = [add, done, picture]
        let nav = UINavigationController(rootViewController: root)
        try withWindow(nav) { window in
            let bar = nav.navigationBar
            let capsules = all(_GlassCapsuleView.self, in: bar).filter { $0.superview === bar }.sorted { $0.frame.minX < $1.frame.minX }
            #expect(capsules.count == 3)
            #expect(capsules.map(\.frame.maxX).last == 395)
            // 12 points apart; a lone image is a circle, a title 16 points from the capsule's ends.
            #expect(capsules[0].frame.size == CGSize(width: 44, height: 44))
            #expect(capsules[1].frame.minX - capsules[0].frame.maxX == 12 && capsules[2].frame.minX - capsules[1].frame.maxX == 12)
            let doneButton = try #require(done._view as? _BarButton)
            #expect(abs(capsules[1].frame.width - (doneButton._contentWidth + 32)) < 0.01)
            #expect(resolved(capsules[2].backgroundColor) == resolved(.tintColor))
            #expect(resolved((add._view as? UIButton)?.currentTitleColor) == resolved(.white))
        }
    }

    @Test func closeAndCancelAreAnXInACircle() throws {
        let root = screen("Root")
        let close = UIBarButtonItem(barButtonSystemItem: .close, target: nil, action: nil)
        let cancel = UIBarButtonItem(barButtonSystemItem: .cancel, target: nil, action: nil)
        root.navigationItem.leftBarButtonItem = close
        root.navigationItem.rightBarButtonItem = cancel
        let nav = UINavigationController(rootViewController: root)
        try withWindow(nav) { window in
            let bar = nav.navigationBar
            let x = _BarGlyphs.image(for: .stop)
            for (item, label) in [(close, "Close"), (cancel, "Cancel")] {
                let button = try #require(item._view as? _BarButton)
                #expect(button._isImageItem && button.currentImage === x && button.currentTitle == nil)
                #expect(button.accessibilityLabel == label)
            }
            let capsules = all(_GlassCapsuleView.self, in: bar).filter { $0.superview === bar }.sorted { $0.frame.minX < $1.frame.minX }
            #expect(capsules.map(\.frame) == [CGRect(x: 16, y: 0, width: 44, height: 44), CGRect(x: 351, y: 0, width: 44, height: 44)])
        }
    }

    @Test func customViewsTakeTheirOwnSizeAndTheItemsLabel() throws {
        let root = screen("Root")
        let button = UIButton(frame: CGRect(x: 0, y: 0, width: 16, height: 16))
        button.setImage(image(), for: .normal)
        let item = UIBarButtonItem(customView: button)
        item.accessibilityLabel = "Save"
        root.navigationItem.rightBarButtonItem = item
        let nav = UINavigationController(rootViewController: root)
        try withWindow(nav) { _ in
            // iOS 26 sizes the button to its image, whatever its frame.
            #expect(button.frame.size == CGSize(width: 24, height: 24) && button.frame.midY == 22)
            #expect(button.accessibilityLabel == "Save")
            button.accessibilityLabel = "Saved"
            #expect(button.accessibilityLabel == "Saved")
        }
    }

    @Test func titleViewLaidOutByConstraintsIsAsWideAsItsContent() throws {
        let root = screen("Root")
        let titleView = UIView(frame: .zero), label = UILabel()
        label.text = "A long screen title"
        label.translatesAutoresizingMaskIntoConstraints = false
        label.setContentCompressionResistancePriority(.defaultLow - 100, for: .horizontal)
        titleView.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: titleView.leadingAnchor), label.trailingAnchor.constraint(equalTo: titleView.trailingAnchor),
            label.topAnchor.constraint(equalTo: titleView.topAnchor), label.bottomAnchor.constraint(equalTo: titleView.bottomAnchor),
        ])
        root.navigationItem.titleView = titleView
        let nav = UINavigationController(rootViewController: root)
        try withWindow(nav) { window in
            let width = label.intrinsicContentSize.width
            #expect(width > 100 && abs(titleView.frame.width - width) < 1 && abs(titleView.frame.midX - 205.5) < 1)
            window.layoutIfNeeded()
            #expect(abs(label.frame.width - width) < 1)
        }
    }

    // MARK: Sheets

    @Test func mediumSheetFloatsInsideTheScreensEdges() throws {
        let root = screen("Root")
        try withWindow(root) { window in
            let vc = screen("Sheet")
            let sheet = try #require(vc.sheetPresentationController)
            sheet.detents = [.medium(), .large()]
            root.present(vc, animated: false)
            window.layoutIfNeeded()
            let wrapper = try #require(sheet.presentedView as? _SheetWrapperView)
            // iOS 26: 8 points from the sides and bottom, as high as an edge-to-edge sheet scaled with the width, and
            // the medium detent is 0.56 of the full height.
            let height = 448 * (395 / 411.0)
            #expect(abs(wrapper.frame.minX - 8) < 0.01 && abs(wrapper.frame.width - 395) < 0.01 && abs(wrapper.frame.maxY - 792) < 0.01)
            #expect(abs(wrapper.frame.height - height) < 0.01)
            // As on iOS 26, its content is laid out at the screen's width and drawn scaled down to fit.
            #expect(wrapper.bounds.width == 411 && abs(wrapper.bounds.height - 448) < 0.01)
            #expect(abs(wrapper.transform.a - 395 / 411.0) < 0.0001)
            #expect(wrapper._radius == 38 && wrapper.clip.layer.maskedCorners.contains([.layerMinXMaxYCorner, .layerMaxXMaxYCorner]))
            #expect(vc.view.frame.minY == 0)
            sheet.animateChanges { sheet.selectedDetentIdentifier = .large }
            window.layoutIfNeeded()
            #expect(wrapper.frame == CGRect(x: 0, y: 0, width: 411, height: 800))
            #expect(wrapper.transform == .identity)
            #expect(!wrapper.clip.layer.maskedCorners.contains(.layerMinXMaxYCorner))
            vc.dismiss(animated: false)
        }
    }

    /// Runs `body` on a screen of an iPhone's size and safe area (402 × 874, 62 and 34 points), in the iOS theme.
    private func withPhoneScreen(_ root: UIViewController, _ body: @MainActor (UIWindow) throws -> Void) rethrows {
        let saved = UIScreen.main._display
        UIScreen.main._update(DisplayInfo(width: 402, height: 874, scale: 1, safeArea: SIMD4(62, 0, 34, 0)))
        defer { UIScreen.main._update(saved) }
        let app = UIApplication._shared ?? UIApplication(), savedShared = UIApplication._shared, windows = app._windows
        UIApplication._shared = app
        UITheme.current = .iOS
        defer {
            UITheme.current = .iOSCompatible
            app._windows = windows
            UIApplication._shared = savedShared
        }
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = root
        window.makeKeyAndVisible()
        _TraitChanges.updateAll(fallback: nil)
        window.layoutIfNeeded()
        try body(window)
    }

    // Measured in the iOS 26 simulator on the same screen: a sheet whose detent is its content's height (the content
    // pinned to the bottom safe area) rests 8 points inside the screen's edges, laid out 402 points wide and 420 + 34
    // high and drawn at 386 / 402; its content's top is the sheet's, and selecting and centring an item in a
    // horizontal collection view inside it, then sizing it again, moves nothing.
    @Test func aContentSizedFloatingSheetStaysPutWhenItsContentScrolls() throws {
        let root = screen("Root")
        try withPhoneScreen(root) { window in
            let vc = ContentSizedSheet()
            root.present(vc, animated: false)
            window.layoutIfNeeded()
            let sheet = try #require(vc.sheetPresentationController?.presentedView)
            func check(_ step: String) {
                let f = sheet.frame
                #expect(abs(f.minX - 8) < 0.1 && abs(f.minY - 430.1) < 0.1 && abs(f.width - 386) < 0.1 && abs(f.height - 435.9) < 0.1,
                        "\(step): sheet \(f)")
                #expect(abs(vc.view.bounds.width - 402) < 0.01 && abs(vc.view.bounds.height - 454) < 0.01, "\(step): content \(vc.view.bounds)")
                #expect(vc.view.safeAreaInsets.top == 0 && vc.view.safeAreaInsets.bottom == 34, "\(step): \(vc.view.safeAreaInsets)")
                let panel = vc.panel.convert(vc.panel.bounds, to: vc.view)
                #expect(abs(panel.minY) < 0.01 && abs(panel.height - 420) < 0.01, "\(step): panel \(panel)")
                #expect(abs(vc.preferredContentSize.height - 420) < 0.01, "\(step): \(vc.preferredContentSize)")
            }
            vc.select(8)
            window.layoutIfNeeded()
            check("after selecting")
            #expect(vc.collection.contentOffset.x == 288)
            vc.select(2)
            vc.refresh()
            window.layoutIfNeeded()
            check("after selecting again")
            #expect(vc.collection.contentOffset.x == 0)
            vc.dismiss(animated: false)
        }
    }

    // Measured in the iOS 26 simulator: behind a full-height sheet the screen keeps its size, dimmed by black at 0.2
    // up to the screen's top (under the status bar), and the status bar's content isn't turned light. A sheet
    // presented from a sheet still makes that one recede, to 16 points a side.
    @Test func aFullHeightSheetDimsTheScreenBehindWithoutShrinkingIt() throws {
        let root = screen("Root")
        try withPhoneScreen(root) { window in
            let bar = RecordingStatusBar()
            _StatusBarContent._reset()
            StatusBarServices.override = bar
            defer { StatusBarServices.override = nil }
            let vc = screen("Sheet")
            root.present(vc, animated: false)
            window.layoutIfNeeded()
            let wrapper = try #require(vc.sheetPresentationController?.presentedView)
            #expect(wrapper.frame == CGRect(x: 0, y: 62, width: 402, height: 812))
            #expect(root.view.layer.animation(forKey: "_uikitSheetPresenterTransform") == nil)
            let dimming = try #require(vc.sheetPresentationController?.containerView?.subviews.first { $0 is _DimmingView })
            #expect(dimming.convert(dimming.bounds, to: window).contains(window.bounds))
            #expect(abs(dimming.alpha - 0.2) < 0.01)
            #expect(!bar.log.contains(true))
            let second = screen("Second")
            vc.present(second, animated: false)
            window.layoutIfNeeded()
            let recede = wrapper.layer.animation(forKey: "_uikitSheetPresenterTransform") as? CABasicAnimation
            let t = try #require(recede?.toValue as? CATransform3D)
            #expect(abs(t.m11 - (1 - 32 / 402.0)) < 0.001)
            second.dismiss(animated: false)
            vc.dismiss(animated: false)
        }
    }

    // MARK: Before iOS 26

    @Test func compatibleThemeKeepsTheLookBeforeIOS26() throws {
        #expect(UITheme.named("ios compatible") == .iOSCompatible)
        let first = screen("First"), second = screen("Second")
        let nav = UINavigationController(rootViewController: first)
        let controller = UITabBarController()
        nav.tabBarItem = UITabBarItem(title: "Home", image: image(), tag: 0)
        controller.viewControllers = [nav, screen("Other")]
        try withWindow(controller, .iOSCompatible) { window in
            nav.pushViewController(second, animated: false)
            window.layoutIfNeeded()
            #expect(nav.navigationBar.frame.height == 44)
            #expect(nav.navigationBar._content?.backButton?._title == "First")
            #expect(all(_GlassCapsuleView.self, in: nav.navigationBar).isEmpty)
            #expect(controller.tabBar.frame.height == 49)
            let capsules = all(_GlassCapsuleView.self, in: controller.tabBar)
            #expect(capsules.allSatisfy { $0.isHidden })
            let vc = screen("Sheet")
            vc.sheetPresentationController?.detents = [.medium()]
            controller.present(vc, animated: false)
            window.layoutIfNeeded()
            #expect(vc.sheetPresentationController?.presentedView?.frame.minX == 0)
            vc.dismiss(animated: false)
        }
    }
}
}

/// A sheet sized to its content (a custom detent from `preferredContentSize`), whose content is pinned to the bottom safe
/// area, with a horizontal collection view that selects and centres an item.
@MainActor private final class ContentSizedSheet: UIViewController, UICollectionViewDataSource {
    let container = UIView()
    let panel = UIView()
    let heading = UILabel()
    private(set) var collection: UICollectionView!
    let box = UIView()
    let button = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 50, height: 50)
        layout.minimumInteritemSpacing = 8
        layout.minimumLineSpacing = 8
        collection = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collection.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "c")
        collection.dataSource = self
        heading.text = "Heading"
        button.setTitle("Done", for: .normal)
        for v in [container, panel, heading, collection!, box, button] as [UIView] { v.translatesAutoresizingMaskIntoConstraints = false }
        view.addSubview(container)
        container.addSubview(panel)
        for v in [heading, collection!, box, button] as [UIView] { panel.addSubview(v) }
        NSLayoutConstraint.activate([
            container.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            container.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            panel.topAnchor.constraint(equalTo: container.topAnchor, constant: 16),
            panel.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            panel.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            heading.topAnchor.constraint(equalTo: panel.topAnchor, constant: 16),
            heading.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            heading.heightAnchor.constraint(equalToConstant: 24),
            collection.topAnchor.constraint(equalTo: heading.bottomAnchor, constant: 16),
            collection.leadingAnchor.constraint(equalTo: panel.leadingAnchor),
            collection.trailingAnchor.constraint(equalTo: panel.trailingAnchor),
            collection.heightAnchor.constraint(equalToConstant: 50),
            box.topAnchor.constraint(equalTo: collection.bottomAnchor, constant: 32),
            box.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            box.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),
            box.heightAnchor.constraint(equalToConstant: 200),
            button.topAnchor.constraint(equalTo: box.bottomAnchor, constant: 16),
            button.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            button.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),
            button.heightAnchor.constraint(equalToConstant: 50),
            panel.bottomAnchor.constraint(equalTo: button.bottomAnchor, constant: 16),
        ])
        sheetPresentationController?.detents = [.custom(identifier: .init("content")) { [weak self] _ in self?.preferredContentSize.height ?? 0 }]
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { 20 }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        collectionView.dequeueReusableCell(withReuseIdentifier: "c", for: indexPath)
    }

    /// Sizes the sheet to the content, as an app does after changing it.
    func refresh() {
        panel.layoutIfNeeded()
        preferredContentSize = CGSize(width: 400, height: panel.safeAreaLayoutGuide.layoutFrame.height)
        if presentingViewController != nil { sheetPresentationController?.invalidateDetents() }
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        refresh()
    }

    func select(_ item: Int) {
        collection.selectItem(at: IndexPath(item: item, section: 0), animated: false, scrollPosition: .centeredHorizontally)
        refresh()
    }
}

@MainActor private final class RecordingStatusBar: StatusBarService {
    var log: [Bool] = []
    func setStatusBarContent(light: Bool) { log.append(light) }
}
