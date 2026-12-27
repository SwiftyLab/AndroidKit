import Foundation
import Testing
@testable import UIKit
@testable import UIKitPlatform

extension SharedStateTests {
/// Navigation bars, toolbars, tab bars and search bars in themes: Material's sizes and colors, what the app sets in them,
/// and changes of the theme at runtime.
@MainActor @Suite struct ThemeBarsTests {
    private static let traits = UITraitCollection { $0.userInterfaceStyle = .light; $0.theme = .material }

    private func color(_ path: KeyPath<UITheme.Colors, UITheme.Color>) -> UIColor { UITheme.StyleColor(path).resolved(with: Self.traits) }
    private func resolved(_ color: UIColor?) -> UIColor? { color?.resolvedColor(with: Self.traits) }

    /// Runs `body` with `root` in a visible window, with the app in `theme` and the light appearance.
    private func withWindow(_ root: UIViewController, _ theme: UITheme = .material, _ body: @MainActor (UIWindow) throws -> Void) rethrows {
        let app = UIApplication._shared ?? UIApplication(), savedShared = UIApplication._shared, windows = app._windows
        UIApplication._shared = app
        UITheme.current = theme
        defer {
            UITheme.current = .iOSCompatible
            app._windows = windows
            UIApplication._shared = savedShared
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = root
        window.makeKeyAndVisible()
        _TraitChanges.updateAll(fallback: nil)
        window.layoutIfNeeded()
        try body(window)
    }

    private func screen(_ title: String) -> UIViewController {
        let vc = UIViewController()
        vc.title = title
        return vc
    }

    // MARK: Navigation bar

    @Test func navigationBarIsMaterialsTopAppBar() throws {
        let first = screen("First"), second = screen("Second")
        let add = UIBarButtonItem(barButtonSystemItem: .add, target: nil, action: nil)
        let save = UIBarButtonItem(title: "Save", style: .plain, target: nil, action: nil)
        second.navigationItem.rightBarButtonItems = [save, add]
        let nav = UINavigationController(rootViewController: first)
        try withWindow(nav) { window in
            let bar = nav.navigationBar
            #expect(bar.frame.height == 64 && first.view.safeAreaInsets.top == bar.frame.maxY)
            #expect(bar._content?.titleLabel.frame.minX == 16)

            nav.pushViewController(second, animated: false)
            window.layoutIfNeeded()
            let content = try #require(bar._content), back = try #require(content.backButton)
            #expect(back.frame == CGRect(x: 4, y: 0, width: 48, height: 64) && back._title == nil)
            #expect(back.accessibilityLabel == "First" && back._indicator === _BarGlyphs.backArrow)
            #expect(content.titleLabel.frame.minX == 56)
            let font = content.titleLabel.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont
            #expect(font?.pointSize == 22)

            let saveButton = try #require(save._view as? _BarButton), addButton = try #require(add._view as? _BarButton)
            #expect(saveButton.frame.maxX == 396)
            #expect(addButton.frame.width == 48 && addButton.frame.maxX == saveButton.frame.minX)
            #expect(addButton.imageView?.tintColor == color(\.onSurfaceVariant))
            #expect(resolved(saveButton.tintColor) == color(\.primary))
            add.tintColor = .red
            window.layoutIfNeeded()
            #expect((add._view as? UIButton)?.imageView?.tintColor == .red)
        }
    }

    /// A cancel item in a top app bar is the close icon, as a full-screen dialog's, and still reads "Cancel". In a toolbar,
    /// and in the iOS theme before iOS 26, it keeps its title.
    @Test func cancelItemsInATopAppBarAreTheCloseIcon() throws {
        func items() -> (UIViewController, UIBarButtonItem, UIBarButtonItem) {
            let root = screen("Root")
            let cancel = UIBarButtonItem(barButtonSystemItem: .cancel, target: nil, action: nil)
            let inToolbar = UIBarButtonItem(barButtonSystemItem: .cancel, target: nil, action: nil)
            root.navigationItem.leftBarButtonItem = cancel
            root.toolbarItems = [inToolbar]
            return (root, cancel, inToolbar)
        }
        let (root, cancel, inToolbar) = items()
        let nav = UINavigationController(rootViewController: root)
        nav.isToolbarHidden = false
        try withWindow(nav) { _ in
            let button = try #require(cancel._view as? _BarButton)
            #expect(button._isImageItem && button.currentImage === _BarGlyphs.image(for: .stop) && button.currentTitle == nil)
            #expect(button.accessibilityLabel == "Cancel")
            let toolbarButton = try #require(inToolbar._view as? _BarButton)
            #expect(!toolbarButton._isImageItem && toolbarButton.currentTitle == "Cancel")
        }
        let (compatibleRoot, compatibleCancel, _) = items()
        try withWindow(UINavigationController(rootViewController: compatibleRoot), .iOSCompatible) { _ in
            let button = try #require(compatibleCancel._view as? _BarButton)
            #expect(!button._isImageItem && button.currentTitle == "Cancel")
        }
    }

    @Test func titlesAndBackTitlesOfTheAppWin() throws {
        let first = screen("First"), second = screen("Second")
        first.navigationItem.backButtonTitle = "Home"
        second.navigationItem.titleAlignment = .center
        let nav = UINavigationController(rootViewController: first)
        try withWindow(nav) { window in
            nav.pushViewController(second, animated: false)
            window.layoutIfNeeded()
            let content = try #require(nav.navigationBar._content)
            #expect(content.backButton?._title == "Home" && content.backButton?.accessibilityLabel == "Home")
            #expect(abs(content.titleLabel.frame.midX - 200) <= 1)

            second.navigationItem.titleAlignment = .automatic
            second.navigationItem.titleView = UIView(frame: CGRect(x: 0, y: 0, width: 80, height: 30))
            window.layoutIfNeeded()
            #expect(second.navigationItem.titleView?.center == CGPoint(x: 200, y: 32))
            let image = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).image { _ in }
            nav.navigationBar.backIndicatorImage = image
            nav.navigationBar.backIndicatorTransitionMaskImage = image
            #expect(nav.navigationBar._content?.backButton?._indicator === image)
        }
    }

    @Test func largeTitlesCollapseAndTheBarChangesColor() throws {
        let vc = screen("Large"), scroll = UIScrollView()
        vc.view = scroll
        let nav = UINavigationController(rootViewController: vc)
        nav.navigationBar.prefersLargeTitles = true
        try withWindow(nav) { window in
            scroll.contentSize = CGSize(width: 400, height: 3000)
            window.layoutIfNeeded()
            let bar = nav.navigationBar, fill = bar._background.subviews[0], line = bar._background.subviews[2]
            #expect(bar.frame.height == 112 && scroll.adjustedContentInset.top == bar.frame.maxY)
            #expect(fill.backgroundColor == nil)
            scroll.contentOffset.y += 48
            window.layoutIfNeeded()
            #expect(bar.frame.height == 64)
            scroll.contentOffset.y += 100
            window.layoutIfNeeded()
            #expect(resolved(fill.backgroundColor) == color(\.surfaceContainer))
            #expect(resolved(line.backgroundColor)?._a ?? 0 == 0)
            bar.barTintColor = .red
            #expect(fill.backgroundColor == .red)

            // A subtitle makes the area higher.
            scroll.contentOffset.y = -scroll.adjustedContentInset.top
            vc.navigationItem.largeSubtitle = "Subtitle"
            window.layoutIfNeeded()
            #expect(scroll.adjustedContentInset.top == bar.frame.minY + 136)
        }
    }

    @Test func aChangeOfThemeLaysOutTheBarsAndContentAgain() throws {
        let vc = screen("Screen"), scroll = UIScrollView()
        vc.view = scroll
        vc.toolbarItems = [UIBarButtonItem(barButtonSystemItem: .add, target: nil, action: nil)]
        let nav = UINavigationController(rootViewController: vc)
        nav.isToolbarHidden = false
        let tabs = UITabBarController()
        tabs.viewControllers = [nav]
        withWindow(tabs, .iOSCompatible) { window in
            scroll.contentSize = CGSize(width: 400, height: 3000)
            window.layoutIfNeeded()
            @MainActor func expect(top: CGFloat, toolbar: CGFloat, tabBar: CGFloat) {
                window.layoutIfNeeded()
                let bar = nav.navigationBar
                #expect(bar.frame.height == top && nav.toolbar.frame.height == toolbar)
                #expect(tabs.tabBar.frame.height == tabBar + window.safeAreaInsets.bottom)
                #expect(nav.toolbar.frame.maxY == tabs.tabBar.frame.minY)
                #expect(scroll.adjustedContentInset.top == bar.frame.maxY)
                #expect(scroll.adjustedContentInset.bottom == 800 - nav.toolbar.frame.minY)
                #expect(scroll.contentOffset.y == -scroll.adjustedContentInset.top)
            }
            expect(top: 44, toolbar: 44, tabBar: 49)
            UITheme.current = .material
            expect(top: 64, toolbar: 64, tabBar: 64)
            UITheme.current = .iOSCompatible
            expect(top: 44, toolbar: 44, tabBar: 49)
            // iOS 26's: a 54-point bar, and a floating tab bar 62 points high and 21 from the bottom.
            UITheme.current = .iOS
            expect(top: 54, toolbar: 44, tabBar: 83)
            // On one controller rather than the app.
            tabs.traitOverrides.theme = .material
            expect(top: 64, toolbar: 64, tabBar: 64)
        }
    }

    @Test func aChangeOfThemeReachesTheScreensBelowAPushedOne() throws {
        let first = screen("First"), second = screen("Second"), scroll = UIScrollView()
        first.view = scroll
        second.navigationItem.largeTitleDisplayMode = .never
        let nav = UINavigationController(rootViewController: first), bar = nav.navigationBar
        bar.prefersLargeTitles = true
        withWindow(nav, .iOSCompatible) { window in
            scroll.contentSize = CGSize(width: 400, height: 3000)
            window.layoutIfNeeded()
            scroll.contentOffset.y = 500
            window.layoutIfNeeded()
            #expect(bar.frame.height == 44 && scroll.adjustedContentInset.top == bar.frame.minY + 96)
            nav.pushViewController(second, animated: false)
            window.layoutIfNeeded()
            UITheme.current = .material
            _TraitChanges.updateAll(fallback: nil)
            window.layoutIfNeeded()
            #expect(bar.frame.height == 64 && bar._content?.backButton?._title == nil)
            #expect(second.view.safeAreaInsets.top == bar.frame.maxY)
            nav.popViewController(animated: false)
            window.layoutIfNeeded()
            #expect(bar.frame.height == 64 && scroll.adjustedContentInset.top == bar.frame.minY + 112)
            #expect(scroll.contentOffset.y > 0 && bar._content?.largeTitleLabel.superview != nil)
            scroll.contentOffset.y = -scroll.adjustedContentInset.top
            window.layoutIfNeeded()
            #expect(bar.frame.height == 112)
        }
    }

    @Test func appearancesOfTheAppWin() throws {
        let vc = screen("Screen")
        let nav = UINavigationController(rootViewController: vc), bar = nav.navigationBar
        try withWindow(nav) { window in
            let appearance = UINavigationBarAppearance()
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = .green
            appearance.titleTextAttributes = [.foregroundColor: UIColor.red]
            (bar.standardAppearance, bar.scrollEdgeAppearance) = (appearance, appearance)
            window.layoutIfNeeded()
            #expect(bar._resolvedAppearance().backgroundColor == .green)
            let title = try #require(bar._content?.titleLabel.attributedText)
            #expect(title.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor == .red)
            #expect((title.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)?.pointSize == 22)

            appearance.configureWithTransparentBackground()
            bar.standardAppearance = appearance
            bar._atScrollEdge = false
            #expect(bar._resolvedAppearance().backgroundColor == nil && !bar._resolvedAppearance()._usesMaterial)
        }
    }

    @Test func barsStayUsableInCompactHeight() {
        let bar = UINavigationBar(), tabBar = UITabBar(), toolbar = UIToolbar()
        for view in [bar, tabBar, toolbar] as [UIView] {
            view.traitOverrides.theme = .material
            view.traitOverrides.verticalSizeClass = .compact
            view.traitOverrides.userInterfaceIdiom = .phone
        }
        #expect(bar._rowHeight == 48 && tabBar._contentHeight == 48 && toolbar._rowHeight == 48)
    }

    // MARK: Toolbar

    @Test func toolbarIsMaterialsDockedToolbar() throws {
        let vc = screen("Screen")
        let add = UIBarButtonItem(barButtonSystemItem: .add, target: nil, action: nil), trash = UIBarButtonItem(barButtonSystemItem: .trash, target: nil, action: nil)
        vc.toolbarItems = [add, trash]
        let nav = UINavigationController(rootViewController: vc)
        nav.isToolbarHidden = false
        try withWindow(nav) { window in
            let first = try #require(add._view), second = try #require(trash._view)
            #expect(first.frame == CGRect(x: 16, y: 0, width: 48, height: 64) && second.frame.minX == first.frame.maxX + 4)
            // The same color with nothing behind it.
            #expect(nav.toolbar._atScrollEdge && resolved(nav.toolbar._background.subviews[0].backgroundColor) == color(\.surfaceContainer))

            // Many items move closer together to fit.
            let items = (0..<8).map { _ in UIBarButtonItem(barButtonSystemItem: .add, target: nil, action: nil) }
            nav.toolbar.items = items
            window.layoutIfNeeded()
            #expect(try #require(items.last?._view).frame.maxX <= 400)
        }
    }

    // MARK: Tab bar

    private func tabBar(_ count: Int = 3) -> (UITabBarController, [UITabBarItem]) {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24)).image { _ in }
        let tabs = UITabBarController()
        let screens = (0..<count).map { screen("Tab \($0)") }
        for vc in screens { vc.tabBarItem = UITabBarItem(title: vc.title, image: image, tag: 0) }
        tabs.viewControllers = screens
        return (tabs, screens.map { $0.tabBarItem })
    }

    @Test func tabBarIsMaterialsNavigationBar() throws {
        let (tabs, items) = tabBar()
        try withWindow(tabs) { window in
            let bar = tabs.tabBar, button = try #require(items[0]._button), other = try #require(items[1]._button)
            #expect(bar.frame.height == 64 + window.safeAreaInsets.bottom && resolved(bar.subviews[0].backgroundColor) == color(\.surfaceContainer))
            let capsule = button.subviews[0]
            #expect(capsule.bounds.size == CGSize(width: 56, height: 32) && capsule.layer.cornerRadius == 16 && capsule.alpha == 1)
            #expect(capsule.center == button.imageView.center)
            #expect(resolved(capsule.backgroundColor) == color(\.secondaryContainer) && other.subviews[0].alpha == 0)
            #expect(resolved(button.imageView.tintColor) == color(\.onSecondaryContainer) && resolved(button.titleLabel.textColor) == color(\.secondary))
            #expect(resolved(other.imageView.tintColor) == color(\.onSurfaceVariant) && button.titleLabel.font.pointSize == 12)

            items[1].badgeValue = "3"
            items[2].badgeValue = ""
            window.layoutIfNeeded()
            let icon = other.imageView.frame
            #expect(other.badgeView.frame == CGRect(x: icon.maxX - 12, y: icon.minY - 2, width: 16, height: 16))
            #expect(resolved(other.badgeView.backgroundColor) == color(\.error) && resolved(other.badgeLabel.textColor) == color(\.onError))
            #expect(items[2]._button?.badgeView.frame.size == CGSize(width: 6, height: 6))

            tabs.selectedIndex = 1
            #expect(button.isSelected == false && resolved(other.imageView.tintColor) == color(\.onSecondaryContainer))
        }
    }

    @Test func tabBarAppearanceAndTintOfTheAppWin() throws {
        let (tabs, items) = tabBar()
        try withWindow(tabs) { window in
            let bar = tabs.tabBar, button = try #require(items[0]._button), other = try #require(items[1]._button)
            bar.tintColor = .red
            #expect(button.imageView.tintColor == .red && button.titleLabel.textColor == .red)
            bar.unselectedItemTintColor = .green
            #expect(other.imageView.tintColor == .green && other.titleLabel.textColor == .green)
            let appearance = UITabBarAppearance()
            appearance.backgroundColor = .yellow
            appearance.stackedLayoutAppearance.selected.iconColor = .blue
            appearance.selectionIndicatorTintColor = .purple
            bar.standardAppearance = appearance
            #expect(bar.subviews[0].backgroundColor == .yellow && button.imageView.tintColor == .blue && button.subviews[0].backgroundColor == .purple)
            appearance.selectionIndicatorImage = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).image { _ in }
            bar.standardAppearance = appearance
            #expect(button.imageView.tintColor == .blue && !bar.subviews[5].isHidden)
        }
    }

    @Test func moreThanFiveTabsKeepTheMoreTab() {
        let (tabs, _) = tabBar(7)
        withWindow(tabs) { _ in
            #expect(tabs.tabBar.items?.count == 5 && tabs.tabBar.items?.last?.title == "More")
            #expect(tabs.tabBar.items?.last?._button?.frame == CGRect(x: 320, y: 0, width: 80, height: 64))
        }
    }

    // MARK: Search bar

    @Test func searchBarHasMaterialsShapeAndColors() throws {
        let vc = screen("Search"), search = UISearchController(searchResultsController: nil)
        vc.navigationItem.searchController = search
        vc.navigationItem.hidesSearchBarWhenScrolling = false
        let nav = UINavigationController(rootViewController: vc)
        try withWindow(nav) { window in
            #expect(nav.navigationBar.frame.height == 128 && vc.view.safeAreaInsets.top == nav.navigationBar.frame.maxY)
            let field = search.searchBar.searchTextField
            #expect(field.frame.height == 56 && field.layer.cornerRadius == 28 && field.font?.pointSize == 16)
            #expect(field.convert(field.bounds, to: nav.navigationBar).minY == 68)
            #expect(resolved(field.backgroundColor) == color(\.surfaceContainerHigh))
            let icon = try #require(field.leftView)
            #expect(icon.frame == CGRect(x: 16, y: 16, width: 24, height: 24) && field.textRect(forBounds: field.bounds).minX == 56)

            UITheme.current = .iOSCompatible
            window.layoutIfNeeded()
            #expect(field.frame.height == 36 && field.layer.cornerRadius == 10 && field.font?.pointSize == 17 && icon.frame.width == 20)
            #expect(nav.navigationBar.frame.height == 96)
            field.font = .systemFont(ofSize: 12)
            field.layer.cornerRadius = 3
            UITheme.current = .material
            window.layoutIfNeeded()
            #expect(field.font?.pointSize == 12 && field.layer.cornerRadius == 3)
        }
    }

    @Test func scopeBarFollowsTheSegmentedControl() {
        let bar = UISearchBar()
        bar.traitOverrides.theme = .material
        bar.scopeButtonTitles = ["All", "New"]
        bar.showsScopeBar = true
        #expect(bar.intrinsicContentSize.height == 116)
        bar.frame = CGRect(x: 0, y: 0, width: 400, height: 116)
        bar.layoutIfNeeded()
        #expect(bar.subviews.compactMap { $0 as? _SearchScopeBar }.first?.frame == CGRect(x: 8, y: 68, width: 384, height: 40))
    }

    // MARK: Theme files

    @Test func themeFilesChangeBars() throws {
        let json = #"{ "base": "material", "controls": { "tabBar": { "indicator": "primary", "badge": { "height": 20 } }, "navigationBar": { "backIndicator": "chevron", "height": 70, "buttons": { "icon": "tint" } } } }"#
        let theme = try JSONDecoder().decode(UITheme.self, from: Data(json.utf8))
        #expect(theme.controls.tabBar.indicator == .init(\.primary) && theme.controls.tabBar.badge.height == 20)
        #expect(theme.controls.navigationBar.backIndicator == .chevron && theme.controls.navigationBar.height == 70)
        #expect(theme.controls.navigationBar.buttons.icon == .tint && theme.controls.navigationBar.title.size == 22)
    }

    @Test func themeFilesChangeASizeOrAWeightOfTitles() throws {
        let json = #"{ "base": "material", "controls": { "navigationBar": { "title": { "size": 20 }, "largeTitle": { "weight": "bold" }, "subtitle": { "size": 13, "weight": 0.25 } } } }"#
        let bar = try JSONDecoder().decode(UITheme.self, from: Data(json.utf8)).controls.navigationBar
        #expect(bar.title == .init(size: 20))
        #expect(bar.largeTitle == .init(size: 28, weight: .bold))
        #expect(bar.subtitle == .init(size: 13, weight: .init(rawValue: 0.25)))
    }
}
}
