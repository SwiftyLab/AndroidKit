import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

// The order in which proxies win, and when they're applied, was checked against iOS 27's UIKit.

@MainActor private class Panel: UIView {
    var entries: [UIColor?] = []
    override func didMoveToWindow() { if window != nil { entries.append(backgroundColor) } }
}
@MainActor private final class SubPanel: Panel {}
@MainActor private final class Outer: UIView {}
@MainActor private final class Inner: UIView {}
@MainActor private final class PanelController: UIViewController {}

/// What most apps' views look like: `init(coder:)` traps, and properties are set up in `init(frame:)`.
@MainActor private final class CodeOnlyView: UIView {
    let title: String
    private let lines: [String]
    static var deinits = 0
    override init(frame: CGRect) {
        title = "made"
        lines = ["a", "b"]
        super.init(frame: frame)
        backgroundColor = .purple
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit { MainActor.assumeIsolated { Self.deinits += 1 } }
    var text: String { title + lines.joined() }
}

@MainActor private final class CodeOnlyCell: UITableViewCell {
    let note = UILabel()
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        contentView.addSubview(note)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// Sets a property of its own when a proxy's value changes another.
@MainActor private final class TintFollower: UIView {
    override func tintColorDidChange() {
        super.tintColorDidChange()
        backgroundColor = .purple
    }
}

/// Styles itself, and the classes inside it, through proxies from its initializer, which making its proxy runs.
@MainActor private final class SelfStyled: UIView {
    static var inits = 0
    let paste: UIPasteControl
    override init(frame: CGRect) {
        Self.inits += 1
        Inner.appearance(whenContainedInInstancesOf: [SelfStyled.self]).backgroundColor = .blue
        paste = UIPasteControl()
        super.init(frame: frame)
        SelfStyled.appearance().backgroundColor = .red
        SelfStyled.appearance(whenContainedInInstancesOf: [Outer.self]).backgroundColor = .green
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
/// Its initializer makes another class's proxy, then a view that would observe notifications.
@MainActor private final class PasteHolder: UIView {
    private(set) var paste: UIPasteControl?
    override init(frame: CGRect) {
        super.init(frame: frame)
        Inner.appearance().backgroundColor = .blue
        paste = UIPasteControl()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
@MainActor private final class SelfStyledItem: UIBarButtonItem {
    override init() { super.init() }
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        SelfStyledItem.appearance().tintColor = .red
    }
}

/// A label class with an appearance method of its own, which works from each label's current font.
@MainActor private final class BrandLabel: UILabel {
    func useLargerFont(_ ignored: String?) {
        if replaysAppearanceMethod({ $0.useLargerFont(ignored) }) { return }
        font = font.withSize(font.pointSize + 1)
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AppearanceTests {
    private func makeWindow(_ style: UIUserInterfaceStyle = .light) -> UIWindow {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.overrideUserInterfaceStyle = style
        window.isHidden = false
        return window
    }

    private func added<V: UIView>(_ view: V, to parent: UIView) -> V {
        parent.addSubview(view)
        return view
    }

    // MARK: Applying

    @Test func aProxyStylesViewsAsTheyEnterAWindow() {
        defer { _Appearance._reset() }
        Panel.appearance().backgroundColor = .red
        Panel.appearance().tintColor = .green
        let panel = Panel()
        let parent = UIView()
        parent.addSubview(panel)
        #expect(panel.backgroundColor == nil)
        let window = makeWindow()
        window.addSubview(parent)
        #expect(panel.backgroundColor == .red)
        #expect(panel.tintColor == .green)
        // It was there by the time the view heard that it moved.
        #expect(panel.entries == [.red])
        // A subclass gets it too; other classes don't.
        #expect(added(SubPanel(), to: window).backgroundColor == .red)
        #expect(added(Outer(), to: window).backgroundColor == nil)
    }

    /// An app's own appearance method runs on each view its proxy styles, with that view's values, as iOS's proxy
    /// replays it; the proxy itself doesn't take a value for every view from running it once.
    @Test func anAppsAppearanceMethodRunsOnEachView() {
        defer { _Appearance._reset() }
        BrandLabel.appearance().useLargerFont(nil)
        let small = BrandLabel(), large = BrandLabel()
        small.font = .systemFont(ofSize: 10)
        large.font = .systemFont(ofSize: 20)
        let window = makeWindow()
        window.addSubview(small)
        window.addSubview(large)
        #expect(small.font.pointSize == 11 && large.font.pointSize == 21)
        // Recording it again replaces it rather than running it twice.
        BrandLabel.appearance().useLargerFont(nil)
        let next = BrandLabel()
        next.font = .systemFont(ofSize: 10)
        window.addSubview(next)
        #expect(next.font.pointSize == 11)
        // An ordinary label isn't a proxy, so the method does its work at once.
        let direct = BrandLabel()
        direct.font = .systemFont(ofSize: 10)
        direct.useLargerFont(nil)
        #expect(direct.font.pointSize == 11)
    }

    @Test func theViewsOwnValueWins() {
        defer { _Appearance._reset() }
        let window = makeWindow()
        let before = Panel()
        before.backgroundColor = .green
        let cleared = Panel()
        cleared.backgroundColor = nil
        Panel.appearance().backgroundColor = .red
        #expect(added(before, to: window).backgroundColor == .green)
        #expect(added(cleared, to: window).backgroundColor == nil)
        // Set after the proxy's value was applied.
        let later = added(Panel(), to: window)
        #expect(later.backgroundColor == .red)
        later.backgroundColor = .blue
        later.removeFromSuperview()
        #expect(added(later, to: window).backgroundColor == .blue)
    }

    @Test func changingAProxyReachesViewsWhenTheyEnterAgain() {
        defer { _Appearance._reset() }
        let window = makeWindow()
        Panel.appearance().backgroundColor = .red
        let panel = added(Panel(), to: window)
        Panel.appearance().backgroundColor = .blue
        #expect(panel.backgroundColor == .red)
        panel.removeFromSuperview()
        #expect(panel.backgroundColor == .red)
        // The proxy's value didn't count as the view's own, so the new one replaces it.
        #expect(added(panel, to: window).backgroundColor == .blue)
        Panel.appearance().backgroundColor = nil
        panel.removeFromSuperview()
        #expect(added(panel, to: window).backgroundColor == nil)
    }

    // MARK: Which proxy wins

    @Test func containersBeatClassesAndClassesBeatTraits() {
        defer { _Appearance._reset() }
        let window = makeWindow()
        let outer = added(Outer(), to: window)
        let light = UITraitCollection(userInterfaceStyle: .light)

        Panel.appearance(whenContainedInInstancesOf: [Outer.self]).backgroundColor = .red
        SubPanel.appearance().backgroundColor = .blue
        #expect(added(SubPanel(), to: outer).backgroundColor == .red)
        #expect(added(SubPanel(), to: window).backgroundColor == .blue)

        Panel.appearance(for: light).backgroundColor = .orange
        #expect(added(SubPanel(), to: window).backgroundColor == .blue)
        #expect(added(Panel(), to: window).backgroundColor == .orange)
        #expect(added(Panel(), to: outer).backgroundColor == .red)
        Panel.appearance(for: light, whenContainedInInstancesOf: [Outer.self]).backgroundColor = .green
        #expect(added(Panel(), to: outer).backgroundColor == .green)
    }

    @Test func moreTraitsBeatFewerWhateverTheOrder() {
        defer { _Appearance._reset() }
        let window = makeWindow()
        let light = UITraitCollection(userInterfaceStyle: .light)
        let both = UITraitCollection(traitsFrom: [light, UITraitCollection(userInterfaceIdiom: window.traitCollection.userInterfaceIdiom)])
        Panel.appearance(for: both).backgroundColor = .red
        Panel.appearance(for: light).backgroundColor = .blue
        #expect(added(Panel(), to: window).backgroundColor == .red)
        Outer.appearance(for: light).backgroundColor = .blue
        Outer.appearance(for: both).backgroundColor = .red
        #expect(added(Outer(), to: window).backgroundColor == .red)
    }

    @Test func theOutermostContainerWinsThenTheLongerChain() {
        defer { _Appearance._reset() }
        let window = makeWindow()
        let outer = added(Outer(), to: window)
        let inner = added(Inner(), to: outer)
        Panel.appearance(whenContainedInInstancesOf: [Inner.self]).backgroundColor = .red
        Panel.appearance(whenContainedInInstancesOf: [Outer.self]).backgroundColor = .blue
        #expect(added(Panel(), to: inner).backgroundColor == .blue)
        // Containers are listed from the inside out.
        Panel.appearance(whenContainedInInstancesOf: [Inner.self, Outer.self]).backgroundColor = .green
        #expect(added(Panel(), to: inner).backgroundColor == .green)
        Panel.appearance(whenContainedInInstancesOf: [Outer.self, Inner.self]).tintColor = .orange
        #expect(added(Panel(), to: inner).tintColor != .orange)
        // Each class needs a container of its own, and a view isn't its own container.
        Inner.appearance(whenContainedInInstancesOf: [Outer.self, Outer.self]).backgroundColor = .red
        #expect(added(Inner(), to: outer).backgroundColor == nil)
        Outer.appearance(whenContainedInInstancesOf: [Outer.self]).backgroundColor = .red
        #expect(added(Outer(), to: window).backgroundColor == nil)
    }

    @Test func aContainersSubclassBeatsItsSuperclassAndTraits() {
        let light = UITraitCollection(userInterfaceStyle: .light)
        for subclassFirst in [true, false] {
            defer { _Appearance._reset() }
            let window = makeWindow()
            let inner = added(Inner(), to: added(SubPanel(), to: window))
            func sub() { Outer.appearance(whenContainedInInstancesOf: [SubPanel.self]).backgroundColor = .red }
            func base() { Outer.appearance(for: light, whenContainedInInstancesOf: [Panel.self]).backgroundColor = .blue }
            if subclassFirst { sub(); base() } else { base(); sub() }
            #expect(added(Outer(), to: inner).backgroundColor == .red)
            // But the view's own class comes first, and so does a longer chain.
            SubPanel.appearance(whenContainedInInstancesOf: [Panel.self]).backgroundColor = .green
            Panel.appearance(whenContainedInInstancesOf: [SubPanel.self]).backgroundColor = .blue
            #expect(added(SubPanel(), to: inner).backgroundColor == .green)
            Outer.appearance(whenContainedInInstancesOf: [Inner.self, Panel.self]).backgroundColor = .orange
            #expect(added(Outer(), to: inner).backgroundColor == .orange)
            window.isHidden = true
        }
    }

    @Test func theProxyMadeLastWinsATie() {
        defer { _Appearance._reset() }
        let window = makeWindow()
        let light = UITraitCollection(userInterfaceStyle: .light)
        let wide = UITraitCollection(horizontalSizeClass: window.traitCollection.horizontalSizeClass)
        Panel.appearance(for: light).backgroundColor = .red
        Panel.appearance(for: wide).backgroundColor = .blue
        // When it was made counts, not when it was last set.
        Panel.appearance(for: light).backgroundColor = .red
        #expect(added(Panel(), to: window).backgroundColor == .blue)
        Outer.appearance(for: wide).backgroundColor = .blue
        Outer.appearance(for: light).backgroundColor = .red
        #expect(added(Outer(), to: window).backgroundColor == .red)
    }

    @Test func viewControllersAndWindowsAreContainers() {
        defer { _Appearance._reset() }
        let window = makeWindow()
        let controller = PanelController()
        window.rootViewController = controller
        Panel.appearance(whenContainedInInstancesOf: [PanelController.self]).backgroundColor = .red
        #expect(added(Panel(), to: controller.view).backgroundColor == .red)
        #expect(added(Panel(), to: window).backgroundColor == nil)
        Inner.appearance(whenContainedInInstancesOf: [UIWindow.self]).backgroundColor = .red
        #expect(added(Inner(), to: window).backgroundColor == .red)
    }

    @Test func traitProxiesFollowTraitChanges() {
        defer { _Appearance._reset() }
        let window = makeWindow()
        Panel.appearance().backgroundColor = .red
        Panel.appearance(for: UITraitCollection(userInterfaceStyle: .dark)).backgroundColor = .blue
        let panel = added(Panel(), to: window), own = added(Panel(), to: window)
        own.backgroundColor = .green
        #expect(panel.backgroundColor == .red)
        let light = panel.traitCollection, dark = light.modifyingTraits { $0.userInterfaceStyle = .dark }
        panel._traitsDidChange(from: light, to: dark)
        own._traitsDidChange(from: light, to: dark)
        #expect(panel.backgroundColor == .blue)
        #expect(own.backgroundColor == .green)
        panel._traitsDidChange(from: dark, to: light)
        #expect(panel.backgroundColor == .red)
        // A change that other proxies don't follow from doesn't bring in a proxy's later changes.
        Panel.appearance().backgroundColor = .orange
        panel._traitsDidChange(from: light, to: light.modifyingTraits { $0.horizontalSizeClass = .regular })
        #expect(panel.backgroundColor == .red)
        // Resolving the colors again for other traits doesn't count as the app setting them.
        panel.removeFromSuperview()
        #expect(added(panel, to: window).backgroundColor == .orange)
    }

    @Test func whatAViewSetsWhileAProxyAppliesIsItsOwn() {
        defer { _Appearance._reset() }
        let window = makeWindow()
        TintFollower.appearance().tintColor = .red
        let view = added(TintFollower(), to: window)
        #expect(view.backgroundColor == .purple)
        TintFollower.appearance().backgroundColor = .yellow
        view.removeFromSuperview()
        #expect(added(view, to: window).backgroundColor == .purple)
        // The proxy's own property is still the proxy's.
        TintFollower.appearance().tintColor = .green
        view.removeFromSuperview()
        #expect(added(view, to: window).tintColor == .green)
    }

    @Test func aBackgroundColorProxyReplacesACellsConfiguration() {
        defer { _Appearance._reset() }
        let window = makeWindow()
        var blue = UIBackgroundConfiguration.clear()
        blue.backgroundColor = .blue
        let set = UITableViewCell(style: .default, reuseIdentifier: nil)
        set.backgroundConfiguration = blue
        set.backgroundColor = nil
        #expect(set.backgroundConfiguration != nil)
        set.backgroundColor = .green
        #expect(set.backgroundConfiguration == nil && set.backgroundColor == .green)
        UITableViewCell.appearance().backgroundColor = .red
        UICollectionViewCell.appearance().backgroundColor = .red
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil), item = UICollectionViewCell()
        cell.backgroundConfiguration = blue
        item.backgroundConfiguration = blue
        #expect(added(cell, to: window).backgroundColor == .red && cell.backgroundConfiguration == nil)
        #expect(added(item, to: window).backgroundColor == .red && item.backgroundConfiguration == nil)
    }

    @Test func labelProxiesStyleHeaderTitles() throws {
        defer { _Appearance._reset() }
        @MainActor final class Source: NSObject, UITableViewDataSource {
            func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 1 }
            func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell { UITableViewCell() }
            func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { "Head" }
        }
        let proxy = UILabel.appearance(whenContainedInInstancesOf: [UITableViewHeaderFooterView.self])
        proxy.textColor = .red
        proxy.font = .systemFont(ofSize: 31)
        let source = Source()
        for style in [UITableView.Style.plain, .grouped] {
            let table = UITableView(frame: CGRect(x: 0, y: 0, width: 300, height: 400), style: style)
            table.dataSource = source
            let window = makeWindow()
            window.addSubview(table)
            table.layoutIfNeeded()
            let label = try #require(table.headerView(forSection: 0)?.textLabel)
            #expect(label.textColor == .red && label.font.pointSize == 31)
        }
        // A style that arrives once the header shows, and an app's own color.
        let window = makeWindow(), header = UITableViewHeaderFooterView(reuseIdentifier: nil)
        header.textLabel?.textColor = .green
        window.addSubview(header)
        header._tableStyle = .insetGrouped
        #expect(header.textLabel?.textColor == .green && header.textLabel?.font.pointSize == 31)
    }

    // MARK: The proxy

    @Test func theSameConditionsGiveTheSameProxy() {
        defer { _Appearance._reset() }
        #expect(Panel.appearance() === Panel.appearance())
        #expect(Panel.appearance() !== SubPanel.appearance())
        #expect(Panel.appearance(whenContainedInInstancesOf: []) === Panel.appearance())
        #expect(Panel.appearance(whenContainedInInstancesOf: [Outer.self]) === Panel.appearance(whenContainedInInstancesOf: [Outer.self]))
        #expect(Panel.appearance(whenContainedInInstancesOf: [Outer.self]) !== Panel.appearance(whenContainedInInstancesOf: [Inner.self]))
        #expect(Panel.appearance(for: UITraitCollection(userInterfaceStyle: .dark)) === Panel.appearance(for: UITraitCollection(userInterfaceStyle: .dark)))
        #expect(type(of: SubPanel.appearance()) == SubPanel.self)
    }

    @Test func aViewWhoseDecodingTrapsHasAProxy() {
        let deinits = CodeOnlyView.deinits
        do {
            defer { _Appearance._reset() }
            let proxy = CodeOnlyView.appearance()
            #expect(type(of: proxy) == CodeOnlyView.self)
            #expect(proxy.text == "madeab")
            // What the initializer sets isn't recorded.
            #expect(_Appearance.entries.first?.records.isEmpty == true)
            proxy.tintColor = .red
            #expect(proxy.superview == nil && proxy.window == nil)
            let window = makeWindow()
            let view = added(CodeOnlyView(), to: window)
            #expect(view.tintColor == .red)
            // The app holds its windows, when another test left one running.
            view.removeFromSuperview()
            CodeOnlyCell.appearance().backgroundColor = .green
            #expect(CodeOnlyCell.appearance().note.superview != nil)
            #expect(added(CodeOnlyCell(style: .default, reuseIdentifier: nil), to: window).backgroundColor == .green)
        }
        // Only the proxy and the view: both went away whole.
        #expect(CodeOnlyView.deinits == deinits + 2)
    }

    @Test func anInitializerMayUseItsOwnClassesProxies() {
        defer { _Appearance._reset() }
        let window = makeWindow()
        SelfStyled.inits = 0
        let proxy = SelfStyled.appearance()
        #expect(SelfStyled.inits < 10)
        #expect(proxy === SelfStyled.appearance() && proxy._isAppearanceProxy)
        #expect(proxy.paste._observerCount == 0)
        #expect(!_Appearance.isMakingProxy)
        let view = added(SelfStyled(), to: window)
        #expect(view.backgroundColor == .red)
        #expect(view.paste._observerCount > 0)
        #expect(added(SelfStyled(), to: added(Outer(), to: window)).backgroundColor == .green)
        #expect(added(Inner(), to: view).backgroundColor == .blue)
        #expect(SelfStyledItem.appearance().tintColor == .red)
        // One proxy for each class and its conditions.
        #expect(_Appearance.entries.count == 4)
        // Still making a proxy once the one its initializer asked for is made.
        #expect(PasteHolder.appearance().paste?._observerCount == 0)
    }

    /// Every UIKit view class with an appearance proxy: it can be made, and its instances start with none of
    /// the proxies' properties counting as set by the app.
    @Test func everyUIKitViewHasAProxyAndStartsUnset() {
        defer { _Appearance._reset() }
        let classes: [UIView.Type] = [
            UIView.self, UIControl.self, UILabel.self, UIImageView.self, UIButton.self, UISwitch.self, UISlider.self, UIStepper.self,
            UISegmentedControl.self, UIProgressView.self, UIActivityIndicatorView.self, UIPageControl.self, UIColorWell.self,
            UIRefreshControl.self, UITextField.self, UISearchTextField.self, UITextView.self, UIScrollView.self, UITableView.self,
            UITableViewCell.self, UITableViewHeaderFooterView.self, UICollectionView.self, UICollectionReusableView.self,
            UICollectionViewCell.self, UICollectionViewListCell.self, UINavigationBar.self, UIToolbar.self, UITabBar.self,
            UISearchBar.self, UIPickerView.self, UIDatePicker.self, UICalendarView.self, UIStackView.self, UIVisualEffectView.self,
            UIPasteControl.self, UIInputView.self, UIListContentView.self, UIContentUnavailableView.self, UIWebView.self,
            UIBackgroundExtensionView.self, UIWindow.self, UIPopoverBackgroundView.self, UIEventAttributionView.self,
        ]
        for cls in classes {
            let proxy = cls.appearance()
            #expect(type(of: proxy) == cls)
            #expect(proxy._isAppearanceProxy && proxy.superview == nil)
            #expect(_Appearance.entries.last?.records.isEmpty == true)
            // A search field's font is its own, as on iOS.
            if cls == UISearchTextField.self { continue }
            var flags = proxy._appearanceFlags
            flags.isProxy = false
            #expect(flags.isEmpty, "\(cls)")
            #expect(proxy._appearanceKeys.isEmpty, "\(cls)")
        }
        // A paste control refreshes as the clipboard changes; its proxy doesn't listen.
        #expect(UIPasteControl.appearance()._observerCount == 0)
        #expect(UIPasteControl()._observerCount > 0)
    }

    @Test func aWindowsProxyIsntOneOfTheAppsWindows() {
        let app = UIApplication(), saved = UIApplication._shared
        UIApplication._shared = app
        defer { UIApplication._shared = saved; _Appearance._reset() }
        UIWindow.appearance().tintColor = .red
        #expect(app._windows.isEmpty)
        let window = makeWindow()
        #expect(app._windows.count == 1 && app._windows.first === window)
    }

    @Test func aWindowTheAppLetsGoOfGoesAway() {
        let app = UIApplication(), saved = UIApplication._shared
        UIApplication._shared = app
        defer { UIApplication._shared = saved }
        let scene = UIWindowScene(session: UISceneSession(role: .windowApplication, configuration: UISceneConfiguration(name: nil, sessionRole: .windowApplication)), connectionOptions: UIScene.ConnectionOptions())
        let kept = UIWindow(windowScene: scene)
        kept.makeKeyAndVisible()
        // As on iOS, neither the app nor the scene keeps a window alive: a visible one the app releases goes.
        var overlay: UIWindow? = UIWindow(windowScene: scene)
        overlay?.windowLevel = .alert
        overlay?.isHidden = false
        weak let released = overlay
        #expect(app.windows.count == 2 && scene.windows.count == 2)
        overlay = nil
        #expect(released == nil)
        #expect(app.windows.count == 1 && app.windows.first === kept && scene.windows.count == 1)
    }

    @Test func viewsPayNothingWithoutProxies() {
        _Appearance._reset()
        let window = makeWindow()
        let panel = added(Panel(), to: window)
        #expect(panel._appearanceKeys.isEmpty && !panel._isAppearanceProxy)
        #expect(_Appearance.entries.isEmpty)
        // Proxies of other classes cost one lookup, and don't work out the view's containers.
        Outer.appearance(whenContainedInInstancesOf: [Inner.self]).backgroundColor = .red
        defer { _Appearance._reset() }
        var asked = 0
        #expect(_Appearance.matches(for: panel, traits: nil) { asked += 1; return [] }.isEmpty)
        #expect(asked == 0)
    }

    // MARK: Every UI_APPEARANCE_SELECTOR property and method

    private let red = UIColor.red, blue = UIColor.blue
    private let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { $0.fill(CGRect(x: 0, y: 0, width: 4, height: 4)) }

    /// Sets a value through a class's proxy and expects it on a new view in a window, but not on one that set
    /// its own (with `own`).
    private func check<V: UIView, T: Equatable>(_ make: @autoclosure () -> V, _ value: T, own: T, set: (V, T) -> Void, get: (V) -> T,
                                                _ location: SourceLocation = #_sourceLocation) {
        defer { _Appearance._reset() }
        let cls = V.self
        set(cls.appearance(), value)
        let window = makeWindow()
        let view = added(make(), to: window)
        #expect(get(view) == value, "\(cls)", sourceLocation: location)
        // Applying it marks nothing more as the view's own.
        let unstyled = make()
        #expect(view._appearanceFlags == unstyled._appearanceFlags && view._appearanceKeys == unstyled._appearanceKeys, "\(cls)", sourceLocation: location)
        let mine = make()
        set(mine, own)
        #expect(get(added(mine, to: window)) == own, "\(cls)", sourceLocation: location)
    }

    private func check<V: UIView, T: Equatable>(_ make: @autoclosure () -> V, _ path: ReferenceWritableKeyPath<V, T>, _ value: T, own: T, _ location: SourceLocation = #_sourceLocation) {
        check(make(), value, own: own, set: { $0[keyPath: path] = $1 }, get: { $0[keyPath: path] }, location)
    }

    @Test func viewAndLabelProperties() {
        check(UIView(), \.backgroundColor, red, own: blue)
        check(UIView(), \.tintColor, red, own: blue)
        check(UILabel(), \.font, UIFont.systemFont(ofSize: 31), own: .systemFont(ofSize: 12))
        check(UILabel(), \.textColor, red, own: blue)
        check(UILabel(), \.highlightedTextColor, red, own: blue)
        check(UILabel(), \.shadowColor, red, own: blue)
        check(UILabel(), \.shadowOffset, CGSize(width: 2, height: 3), own: .zero)
        check(UILabel(), \.preferredVibrancy, .automatic, own: .none)
        check(UITextField(), \.font, UIFont.systemFont(ofSize: 31), own: .systemFont(ofSize: 12))
        check(UITextField(), \.textColor, red, own: blue)
        check(UITextField(), \.keyboardAppearance, .dark, own: .light)
        check(UISearchTextField(), \.textColor, red, own: blue)
        check(UITextView(), \.font, UIFont.systemFont(ofSize: 31), own: .systemFont(ofSize: 12))
        check(UITextView(), \.textColor, red, own: blue)
        check(UITextView(), \.backgroundColor, red, own: blue)
        check(UITextView(), \.keyboardAppearance, .dark, own: .light)
    }

    @Test func controlProperties() {
        check(UIActivityIndicatorView(), \.color, red, own: blue)
        check(UIPageControl(), \.pageIndicatorTintColor, red, own: blue)
        check(UIPageControl(), \.currentPageIndicatorTintColor, red, own: blue)
        check(UIProgressView(), \.progressTintColor, red, own: blue)
        check(UIProgressView(), \.trackTintColor, red, own: blue)
        check(UIProgressView(), \.progressImage, image, own: nil)
        check(UIProgressView(), \.trackImage, image, own: nil)
        check(UIRefreshControl(), \.attributedTitle, NSAttributedString(string: "Pull"), own: NSAttributedString(string: "Mine"))
        check(UISegmentedControl(), \.selectedSegmentTintColor, red, own: blue)
        check(UISlider(), \.minimumTrackTintColor, red, own: blue)
        check(UISlider(), \.maximumTrackTintColor, red, own: blue)
        check(UISlider(), \.thumbTintColor, red, own: blue)
        check(UISwitch(), \.onTintColor, red, own: blue)
        check(UISwitch(), \.thumbTintColor, red, own: blue)
        check(UISwitch(), \.onImage, image, own: nil)
        check(UISwitch(), \.offImage, image, own: nil)
        check(UIButton(), \.contentEdgeInsets, UIEdgeInsets(top: 1, left: 2, bottom: 3, right: 4), own: .zero)
    }

    @Test func controlSetterMethods() {
        for state in [UIControl.State.normal, .highlighted, .selected] {
            check(UIButton(type: .system), red, own: blue, set: { $0.setTitleColor($1, for: state) }, get: { $0.titleColor(for: state) })
            check(UIButton(), red, own: blue, set: { $0.setTitleShadowColor($1, for: state) }, get: { $0.titleShadowColor(for: state) })
            check(UIButton(), image, own: nil, set: { $0.setBackgroundImage($1, for: state) }, get: { $0.backgroundImage(for: state) })
            check(UIButton(), UIImage.SymbolConfiguration(pointSize: 30), own: nil, set: { $0.setPreferredSymbolConfiguration($1, forImageIn: state) },
                  get: { $0.preferredSymbolConfigurationForImage(in: state) })
            check(UISegmentedControl(), image, own: nil, set: { $0.setBackgroundImage($1, for: state, barMetrics: .compact) },
                  get: { $0.backgroundImage(for: state, barMetrics: .compact) })
            check(UISegmentedControl(), image, own: nil, set: { $0.setDividerImage($1, forLeftSegmentState: .normal, rightSegmentState: state, barMetrics: .default) },
                  get: { $0.dividerImage(forLeftSegmentState: .normal, rightSegmentState: state, barMetrics: .default) })
            check(UISegmentedControl(), red, own: blue, set: { $0.setTitleTextAttributes([.foregroundColor: $1], for: state) },
                  get: { $0.titleTextAttributes(for: state)?[.foregroundColor] as? UIColor ?? .clear })
            check(UIStepper(), image, own: nil, set: { $0.setBackgroundImage($1, for: state) }, get: { $0.backgroundImage(for: state) })
            check(UIStepper(), image, own: nil, set: { $0.setIncrementImage($1, for: state) }, get: { $0.incrementImage(for: state) })
            check(UIStepper(), image, own: nil, set: { $0.setDecrementImage($1, for: state) }, get: { $0.decrementImage(for: state) })
            check(UIStepper(), image, own: nil, set: { $0.setDividerImage($1, forLeftSegmentState: state, rightSegmentState: .normal) },
                  get: { $0.dividerImage(forLeftSegmentState: state, rightSegmentState: .normal) })
        }
        let offset = UIOffset(horizontal: 3, vertical: 4)
        check(UISegmentedControl(), offset, own: .zero, set: { $0.setContentPositionAdjustment($1, forSegmentType: .left, barMetrics: .default) },
              get: { $0.contentPositionAdjustment(forSegmentType: .left, barMetrics: .default) })
    }

    @Test func eachStateIsSetOnItsOwn() {
        defer { _Appearance._reset() }
        UIButton.appearance().setTitleColor(.red, for: .normal)
        UIButton.appearance().setTitleColor(.green, for: .highlighted)
        let button = UIButton()
        button.setTitleColor(.blue, for: .normal)
        let window = makeWindow()
        window.addSubview(button)
        #expect(button.titleColor(for: .normal) == .blue)
        #expect(button.titleColor(for: .highlighted) == .green)
    }

    @Test func tableProperties() {
        check(UITableView(), \.separatorInset, UIEdgeInsets(top: 0, left: 40, bottom: 0, right: 0), own: .zero)
        check(UITableView(), \.separatorColor, red, own: blue)
        check(UITableView(), \.separatorEffect, UIBlurEffect(style: .dark), own: nil)
        check(UITableView(), \.sectionIndexColor, red, own: blue)
        check(UITableView(), \.sectionIndexBackgroundColor, red, own: blue)
        check(UITableView(), \.sectionIndexTrackingBackgroundColor, red, own: blue)
        check(UITableView(), \.sectionHeaderTopPadding, 7, own: 0)
        check(UITableView(), \.backgroundColor, red, own: blue)
        check(UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout()), \.backgroundColor, red, own: blue)
        check(UITableViewCell(), \.separatorInset, UIEdgeInsets(top: 0, left: 40, bottom: 0, right: 0), own: .zero)
        check(UITableViewCell(), \.focusStyle, .custom, own: .default)
        check(UITableViewCell(), \.backgroundColor, red, own: blue)
        check(UICollectionViewCell(), \.backgroundColor, red, own: blue)
    }

    @Test func aTableGivesItsCellsTheirProxysBackground() {
        defer { _Appearance._reset() }
        @MainActor final class Source: NSObject, UITableViewDataSource {
            func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 2 }
            func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
                UITableViewCell(style: .default, reuseIdentifier: nil)
            }
        }
        UITableViewCell.appearance().backgroundColor = .red
        let source = Source()
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 300, height: 400), style: .insetGrouped)
        table.dataSource = source
        let window = makeWindow()
        window.addSubview(table)
        table.layoutIfNeeded()
        #expect(table.visibleCells.map(\.backgroundColor) == [.red, .red])
    }

    @Test func searchBarProperties() {
        check(UISearchBar(), \.barTintColor, red, own: blue)
        check(UISearchBar(), \.backgroundImage, image, own: nil)
        check(UISearchBar(), \.scopeBarBackgroundImage, image, own: nil)
        let offset = UIOffset(horizontal: 3, vertical: 4)
        check(UISearchBar(), \.searchFieldBackgroundPositionAdjustment, offset, own: .zero)
        check(UISearchBar(), \.searchTextPositionAdjustment, offset, own: .zero)
        check(UISearchBar(), image, own: nil, set: { $0.setBackgroundImage($1, for: .any, barMetrics: .defaultPrompt) },
              get: { $0.backgroundImage(for: .any, barMetrics: .defaultPrompt) })
        check(UISearchBar(), image, own: nil, set: { $0.setSearchFieldBackgroundImage($1, for: .normal) }, get: { $0.searchFieldBackgroundImage(for: .normal) })
        check(UISearchBar(), image, own: nil, set: { $0.setImage($1, for: .search, state: .normal) }, get: { $0.image(for: .search, state: .normal) })
        check(UISearchBar(), offset, own: .zero, set: { $0.setPositionAdjustment($1, for: .search) }, get: { $0.positionAdjustment(for: .search) })
        check(UISearchBar(), image, own: nil, set: { $0.setScopeBarButtonBackgroundImage($1, for: .selected) },
              get: { $0.scopeBarButtonBackgroundImage(for: .selected) })
        check(UISearchBar(), image, own: nil, set: { $0.setScopeBarButtonDividerImage($1, forLeftSegmentState: .normal, rightSegmentState: .selected) },
              get: { $0.scopeBarButtonDividerImage(forLeftSegmentState: .normal, rightSegmentState: .selected) })
        check(UISearchBar(), red, own: blue, set: { $0.setScopeBarButtonTitleTextAttributes([.foregroundColor: $1], for: .normal) },
              get: { $0.scopeBarButtonTitleTextAttributes(for: .normal)?[.foregroundColor] as? UIColor ?? .clear })
        // The usual way to style the field inside: a contained proxy.
        defer { _Appearance._reset() }
        UITextField.appearance(whenContainedInInstancesOf: [UISearchBar.self]).textColor = .red
        let window = makeWindow(), bar = added(UISearchBar(), to: window)
        #expect(bar.searchTextField.textColor == .red)
    }

    @Test func navigationBarProperties() {
        check(UINavigationBar(), \.barStyle, .black, own: .default)
        check(UINavigationBar(), \.isTranslucent, false, own: true)
        check(UINavigationBar(), \.prefersLargeTitles, true, own: false)
        check(UINavigationBar(), \.barTintColor, red, own: blue)
        check(UINavigationBar(), \.shadowImage, image, own: nil)
        check(UINavigationBar(), \.backIndicatorImage, image, own: nil)
        check(UINavigationBar(), \.backIndicatorTransitionMaskImage, image, own: nil)
        func color(_ a: [NSAttributedString.Key: Any]?) -> UIColor { a?[.foregroundColor] as? UIColor ?? .clear }
        check(UINavigationBar(), red, own: blue, set: { $0.titleTextAttributes = [.foregroundColor: $1] }, get: { color($0.titleTextAttributes) })
        check(UINavigationBar(), red, own: blue, set: { $0.largeTitleTextAttributes = [.foregroundColor: $1] }, get: { color($0.largeTitleTextAttributes) })
        check(UINavigationBar(), 5, own: 0, set: { $0.setTitleVerticalPositionAdjustment($1, for: .default) }, get: { $0.titleVerticalPositionAdjustment(for: .default) })
        check(UINavigationBar(), image, own: nil, set: { $0.setBackgroundImage($1, for: .default) }, get: { $0.backgroundImage(for: .default) })
        check(UINavigationBar(), image, own: nil, set: { $0.setBackgroundImage($1, for: .top, barMetrics: .compact) },
              get: { $0.backgroundImage(for: .top, barMetrics: .compact) })
        func look(_ color: UIColor) -> UINavigationBarAppearance {
            let a = UINavigationBarAppearance()
            a.backgroundColor = color
            return a
        }
        check(UINavigationBar(), red, own: blue, set: { $0.standardAppearance = look($1) }, get: { $0.standardAppearance.backgroundColor ?? .clear })
        check(UINavigationBar(), red, own: blue, set: { $0.compactAppearance = look($1) }, get: { $0.compactAppearance?.backgroundColor ?? .clear })
        check(UINavigationBar(), red, own: blue, set: { $0.scrollEdgeAppearance = look($1) }, get: { $0.scrollEdgeAppearance?.backgroundColor ?? .clear })
        check(UINavigationBar(), red, own: blue, set: { $0.compactScrollEdgeAppearance = look($1) }, get: { $0.compactScrollEdgeAppearance?.backgroundColor ?? .clear })
    }

    @Test func aBarAppearanceReplacesTheOlderProperties() {
        defer { _Appearance._reset() }
        UINavigationBar.appearance().barTintColor = .red
        let window = makeWindow()
        #expect(added(UINavigationBar(), to: window).standardAppearance.backgroundColor == .red)
        let styled = UINavigationBar(), look = UINavigationBarAppearance()
        look.backgroundColor = .blue
        styled.standardAppearance = look
        #expect(added(styled, to: window).standardAppearance.backgroundColor == .blue)
        let proxied = UINavigationBarAppearance()
        proxied.backgroundColor = .green
        UINavigationBar.appearance().standardAppearance = proxied
        #expect(added(UINavigationBar(), to: window).standardAppearance.backgroundColor == .green)
    }

    @Test func toolbarProperties() {
        check(UIToolbar(), \.barStyle, .black, own: .default)
        check(UIToolbar(), \.isTranslucent, false, own: true)
        check(UIToolbar(), \.barTintColor, red, own: blue)
        check(UIToolbar(), image, own: nil, set: { $0.setBackgroundImage($1, forToolbarPosition: .any, barMetrics: .default) },
              get: { $0.backgroundImage(forToolbarPosition: .any, barMetrics: .default) })
        check(UIToolbar(), image, own: nil, set: { $0.setShadowImage($1, forToolbarPosition: .bottom) }, get: { $0.shadowImage(forToolbarPosition: .bottom) })
        func look(_ color: UIColor) -> UIToolbarAppearance {
            let a = UIToolbarAppearance()
            a.backgroundColor = color
            return a
        }
        check(UIToolbar(), red, own: blue, set: { $0.standardAppearance = look($1) }, get: { $0.standardAppearance.backgroundColor ?? .clear })
        check(UIToolbar(), red, own: blue, set: { $0.compactAppearance = look($1) }, get: { $0.compactAppearance?.backgroundColor ?? .clear })
        check(UIToolbar(), red, own: blue, set: { $0.scrollEdgeAppearance = look($1) }, get: { $0.scrollEdgeAppearance?.backgroundColor ?? .clear })
        check(UIToolbar(), red, own: blue, set: { $0.compactScrollEdgeAppearance = look($1) }, get: { $0.compactScrollEdgeAppearance?.backgroundColor ?? .clear })
    }

    @Test func tabBarProperties() {
        check(UITabBar(), \.barStyle, .black, own: .default)
        check(UITabBar(), \.barTintColor, red, own: blue)
        check(UITabBar(), \.unselectedItemTintColor, red, own: blue)
        check(UITabBar(), \.selectedImageTintColor, red, own: blue)
        check(UITabBar(), \.backgroundImage, image, own: nil)
        check(UITabBar(), \.selectionIndicatorImage, image, own: nil)
        check(UITabBar(), \.shadowImage, image, own: nil)
        check(UITabBar(), \.itemPositioning, .centered, own: .fill)
        check(UITabBar(), \.itemWidth, 70, own: 10)
        check(UITabBar(), \.itemSpacing, 70, own: 10)
        func look(_ color: UIColor) -> UITabBarAppearance {
            let a = UITabBarAppearance()
            a.backgroundColor = color
            return a
        }
        check(UITabBar(), red, own: blue, set: { $0.standardAppearance = look($1) }, get: { $0.standardAppearance.backgroundColor ?? .clear })
        check(UITabBar(), red, own: blue, set: { $0.scrollEdgeAppearance = look($1) }, get: { $0.scrollEdgeAppearance?.backgroundColor ?? .clear })
    }

    // MARK: Bar items

    @Test func tabBarItemProxiesStyleWhatTheBarShows() throws {
        defer { _Appearance._reset() }
        let proxy = UITabBarItem.appearance()
        proxy.badgeColor = .green
        proxy.titlePositionAdjustment = UIOffset(horizontal: 0, vertical: -3)
        proxy.setTitleTextAttributes([.font: UIFont.systemFont(ofSize: 14)], for: .normal)
        proxy.setBadgeTextAttributes([.foregroundColor: UIColor.black], for: .normal)
        let item = UITabBarItem(title: "One", image: nil, tag: 0), own = UITabBarItem(title: "Two", image: nil, tag: 1)
        item.badgeValue = "1"
        own.badgeValue = "2"
        own.badgeColor = .blue
        own.titlePositionAdjustment = .zero
        own.setTitleTextAttributes([.font: UIFont.systemFont(ofSize: 11)], for: .normal)
        let bar = UITabBar(frame: CGRect(x: 0, y: 0, width: 400, height: 49))
        bar.items = [item, own]
        let window = makeWindow()
        window.addSubview(bar)
        bar.layoutIfNeeded()
        #expect(item._button?.titleLabel.font.pointSize == 14)
        #expect(own._button?.titleLabel.font.pointSize == 11)
        #expect(item._shownBadgeColor == .green && own._shownBadgeColor == .blue)
        #expect(item._shownTitlePositionAdjustment.vertical == -3 && own._shownTitlePositionAdjustment == .zero)
        #expect(item._shownBadgeTextAttributes(for: .normal)?[.foregroundColor] as? UIColor == .black)
        // As on iOS, the item's own properties don't change.
        #expect(item.badgeColor == nil && item.titlePositionAdjustment == .zero)

        let look = UITabBarAppearance()
        look.backgroundColor = .red
        proxy.standardAppearance = look
        bar.selectedItem = item
        #expect(bar._effectiveAppearance.backgroundColor == .red)
    }

    @Test func barButtonItemProxiesMatchTheBarsContainers() throws {
        defer { _Appearance._reset() }
        UIBarButtonItem.appearance(whenContainedInInstancesOf: [UINavigationBar.self, Outer.self]).tintColor = .red
        UIBarButtonItem.appearance(whenContainedInInstancesOf: [UIToolbar.self]).tintColor = .green
        UIBarButtonItem.appearance().setBackgroundImage(image, for: .normal, barMetrics: .default)
        UIBarButtonItem.appearance().setTitlePositionAdjustment(UIOffset(horizontal: 2, vertical: 0), for: .default)
        func item() -> UIBarButtonItem { UIBarButtonItem(title: "Go", style: .plain, target: nil, action: nil) }
        // The bars show their items before they're in anything; entering the window finds what they're in.
        let bar = UINavigationBar(frame: CGRect(x: 0, y: 0, width: 400, height: 44)), navigation = UINavigationItem(title: "T")
        let inBar = item()
        navigation.rightBarButtonItem = inBar
        bar.items = [navigation]
        let toolbar = UIToolbar(frame: CGRect(x: 0, y: 100, width: 400, height: 44)), inToolbar = item()
        toolbar.items = [inToolbar]
        let outer = Outer()
        outer.addSubview(bar)
        outer.addSubview(toolbar)
        let window = makeWindow()
        window.addSubview(outer)
        let button = try #require(inBar._view as? UIButton)
        #expect(button.tintColor == .red)
        #expect(button.backgroundImage(for: .normal) === image)
        #expect(button.titleEdgeInsets.left == 2)
        #expect((inToolbar._view as? UIButton)?.tintColor == .green)
    }

    @Test func backButtonsFollowBarButtonItemProxies() throws {
        defer { _Appearance._reset() }
        UIBarButtonItem.appearance().tintColor = .red
        let bar = UINavigationBar(frame: CGRect(x: 0, y: 0, width: 400, height: 44))
        bar.items = [UINavigationItem(title: "First"), UINavigationItem(title: "Second")]
        let window = makeWindow()
        window.addSubview(bar)
        #expect(bar._content?.backButton?.tintColor == .red)
    }

    @Test func backButtonsTakeTheirProxysAdjustmentAndImage() throws {
        defer { _Appearance._reset() }
        func titleX(_ own: UIOffset? = nil) throws -> CGFloat {
            let bar = UINavigationBar(frame: CGRect(x: 0, y: 0, width: 400, height: 44)), first = UINavigationItem(title: "First")
            if let own {
                first.backBarButtonItem = UIBarButtonItem(title: "First", style: .plain, target: nil, action: nil)
                first.backBarButtonItem?.setBackButtonTitlePositionAdjustment(own, for: .default)
            }
            bar.items = [first, UINavigationItem(title: "Second")]
            let window = makeWindow()
            window.addSubview(bar)
            bar.layoutIfNeeded()
            let button = try #require(bar._content?.backButton)
            button.layoutIfNeeded()
            if own == nil, !_Appearance.entries.isEmpty { #expect(button.backgroundImage(for: .normal) === image) }
            return try #require(button.subviews.compactMap { $0 as? UILabel }.first).frame.minX
        }
        let x = try titleX()
        UIBarButtonItem.appearance().setBackButtonTitlePositionAdjustment(UIOffset(horizontal: -1000, vertical: 0), for: .default)
        UIBarButtonItem.appearance().setBackButtonBackgroundImage(image, for: .normal, barMetrics: .default)
        #expect(try titleX() == x - 1000)
        #expect(try titleX(UIOffset(horizontal: 5, vertical: 0)) == x + 5)
    }
}
}
