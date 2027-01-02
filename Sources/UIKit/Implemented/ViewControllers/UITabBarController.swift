import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import UIKitPlatform
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// iOS's tab bar controller: a tab bar along the bottom and the selected tab's view above (and, while the
/// bar is translucent, under) it. Children get the bar's height in their safe area. Beyond five tabs (eight
/// in a regular width) the last one is "More", a navigation controller listing the rest.
@preconcurrency @MainActor open class UITabBarController: UIViewController, UITabBarDelegate, _BottomBarHosting {
    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        _tabBarSetup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _tabBarSetup()
    }

    public init(tabs: [UITab]) {
        super.init(nibName: nil, bundle: nil)
        _tabBarSetup()
        setTabs(tabs, animated: false)
    }

    private let _tabBar = UITabBar()
    open var tabBar: UITabBar { _tabBar }
    open weak var delegate: (any UITabBarControllerDelegate)?

    private func _tabBarSetup() {
        _tabBar.delegate = self
    }

    // MARK: View controllers

    private var _viewControllers: [UIViewController]?
    /// The selection: one of the view controllers, or the More navigation controller showing its list.
    private weak var _selected: UIViewController?
    /// The controller whose view shows: the selection, or the More navigation controller when the selection
    /// is one of its controllers.
    private weak var _shown: UIViewController?

    open var viewControllers: [UIViewController]? {
        get { _viewControllers }
        set { setViewControllers(newValue, animated: false) }
    }

    open func setViewControllers(_ viewControllers: [UIViewController]?, animated: Bool) {
        let previous = _selected
        let previousIndex = selectedIndex
        // As on iOS, a controller given twice is one tab.
        var new: [UIViewController] = []
        for vc in viewControllers ?? [] where !new.contains(where: { $0 === vc }) { new.append(vc) }
        let viewControllers = viewControllers.map { _ in new }
        // A navigation controller showing in the More stack gets its own stack back before the tabs change:
        // it may leave, or move into the bar.
        _returnBorrowedStack()
        for vc in _viewControllers ?? [] where !new.contains(where: { $0 === vc }) {
            if vc === _shown || (vc === previous && _shown === _moreNavigationController) { _hideShown() }
            vc.willMove(toParent: nil)
            vc.removeFromParent()
        }
        for vc in new where vc.parent !== self {
            addChild(vc)
            vc.didMove(toParent: self)
        }
        _viewControllers = viewControllers
        // As on iOS: reselect the selected controller, else the same index, else the first.
        let next: UIViewController?
        if let previous, new.contains(where: { $0 === previous }) {
            next = previous
        } else if previous === _moreNavigationController, _overflow.count > 0 {
            next = previous
        } else if previousIndex != NSNotFound, previousIndex < new.count {
            next = new[previousIndex]
        } else {
            next = new.first
        }
        _selected = nil
        _refreshTabBarItems()
        if let next { _select(next, animated: false) } else { _hideShown() }
    }

    open var customizableViewControllers: [UIViewController]?

    open var selectedViewController: UIViewController? {
        get { _selected }
        set {
            guard let newValue else { return }
            guard (_viewControllers ?? []).contains(where: { $0 === newValue }) || newValue === _moreNavigationController else { return }
            _select(newValue, animated: false)
        }
    }

    open var selectedIndex: Int {
        get {
            guard let selected = _selected else { return NSNotFound }
            return _viewControllers?.firstIndex { $0 === selected } ?? NSNotFound
        }
        set {
            guard let vcs = _viewControllers, newValue >= 0, newValue < vcs.count else { return }
            _select(vcs[newValue], animated: false)
        }
    }

    // MARK: More

    /// The most items the bar shows: five on phones, eight in a regular width.
    private var _maxItems: Int { traitCollection.horizontalSizeClass == .regular ? 8 : 5 }
    private var _barControllers: [UIViewController] {
        let all = _viewControllers ?? []
        return all.count > _maxItems ? Array(all.prefix(_maxItems - 1)) : all
    }
    private var _overflow: [UIViewController] {
        let all = _viewControllers ?? []
        return all.count > _maxItems ? Array(all.dropFirst(_maxItems - 1)) : []
    }

    private var _moreNavigationController: UINavigationController?
    private lazy var _moreItem = UITabBarItem(tabBarSystemItem: .more, tag: 0)

    open var moreNavigationController: UINavigationController {
        if let nav = _moreNavigationController { return nav }
        let list = _MoreListViewController()
        list._owner = self
        let nav = UINavigationController(rootViewController: list)
        nav._containment.tabBarItem = _moreItem
        _moreNavigationController = nav
        return nav
    }

    /// A navigation controller in the More list lends its stack to the More navigation controller while it shows.
    private var _borrowed: (nav: UINavigationController, stack: [UIViewController])?

    fileprivate var _moreListControllers: [UIViewController] { _overflow }

    fileprivate func _moreListSelected(_ vc: UIViewController) {
        if let should = _OptionalRequirement.probe({ delegate?.tabBarController(self, shouldSelect: vc) }), should == false { return }
        _selected = vc
        _pushIntoMore(vc, animated: true)
        _refreshTabBarItems()
        delegate?.tabBarController(self, didSelect: vc)
    }

    private func _pushIntoMore(_ vc: UIViewController, animated: Bool) {
        let more = moreNavigationController
        guard let list = more.viewControllers.first else { return }
        _returnBorrowedStack()
        if let nav = vc as? UINavigationController {
            let stack = nav.viewControllers
            nav.setViewControllers([], animated: false)
            _borrowed = (nav, stack)
            more.setViewControllers([list] + stack, animated: false)
        } else if animated, more.viewControllers.count == 1 {
            more.pushViewController(vc, animated: true)
        } else {
            more.setViewControllers([list, vc], animated: false)
        }
    }

    /// The More list showed again: its controllers go back where they belong.
    fileprivate func _moreListAppeared() {
        guard let more = _moreNavigationController, more.viewControllers.count == 1 else { return }
        if _selected !== more, !_barControllers.contains(where: { $0 === _selected }) {
            _selected = more
            _refreshTabBarItems()
        }
        _returnBorrowedStack()
    }

    private func _returnBorrowedStack() {
        guard let (nav, stack) = _borrowed, let more = _moreNavigationController else { return }
        _borrowed = nil
        let lent = more.viewControllers.dropFirst()
        if !lent.isEmpty { more.setViewControllers(Array(more.viewControllers.prefix(1)), animated: false) }
        nav.setViewControllers(lent.isEmpty ? stack : Array(lent), animated: false)
    }

    // MARK: Selection

    private func _select(_ vc: UIViewController, animated: Bool) {
        if vc !== _moreNavigationController, _overflow.contains(where: { $0 === vc }) {
            _selected = vc
            _pushIntoMore(vc, animated: false)
            _show(moreNavigationController)
        } else {
            if vc === _moreNavigationController || _barControllers.contains(where: { $0 === vc }) { _returnBorrowedStack() }
            if vc === _moreNavigationController, let more = _moreNavigationController, more.viewControllers.count > 1 {
                more.setViewControllers(Array(more.viewControllers.prefix(1)), animated: false)
            }
            _selected = vc
            _show(vc)
        }
        _refreshTabBarItems()
    }

    /// Puts a controller's view in the content area, with appearance calls when the tab bar controller shows.
    private func _show(_ vc: UIViewController) {
        let old = _shown
        guard old !== vc else { return }
        if vc === _moreNavigationController, vc.parent !== self {
            addChild(vc)
            vc.didMove(toParent: self)
        }
        let visible = _isVisible && isViewLoaded
        if visible {
            old?._beginAppearance(false)
            vc._beginAppearance(true)
        }
        old?.viewIfLoaded?.removeFromSuperview()
        old?._setContainerSafeAreaInsets(.zero)
        _shown = vc
        if isViewLoaded {
            view.insertSubview(vc.view, belowSubview: _tabBar)
            _bottomBarHiddenByPush = _wantsBottomBarHidden
            view.setNeedsLayout()
            view.layoutIfNeeded()
        }
        if visible {
            old?._endAppearance()
            vc._endAppearance()
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
        _updateScrollEdge()
    }

    private func _hideShown() {
        guard let old = _shown else { return }
        let visible = _isVisible
        if visible { old._beginAppearance(false) }
        old.viewIfLoaded?.removeFromSuperview()
        if visible { old._endAppearance() }
        _shown = nil
        _selected = nil
    }

    override var _appearanceChildren: [UIViewController] { _shown.map { [$0] } ?? [] }

    // MARK: Tab bar

    open func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
        guard tabBar === _tabBar, let index = _tabBar.items?.firstIndex(where: { $0 === item }) else { return }
        let bar = _barControllers
        let target: UIViewController = index < bar.count ? bar[index] : moreNavigationController
        let tab = target.tab ?? _tabs.first { $0._loadedViewController === target }
        if let should = _OptionalRequirement.probe({ delegate?.tabBarController(self, shouldSelect: target) }), should == false {
            _refreshTabBarItems()
            return
        }
        if let tab, let should = _OptionalRequirement.probe({ delegate?.tabBarController(self, shouldSelectTab: tab) }), should == false {
            _refreshTabBarItems()
            return
        }
        let previousTab = selectedTab
        let reselected = target === _selected || (target === _moreNavigationController && _shown === target)
        if reselected {
            // Tapping the selected tab goes back to its first screen, as on iOS.
            if let nav = _shown as? UINavigationController, nav.viewControllers.count > 1 {
                if nav === _moreNavigationController {
                    _selected = nav
                    _ = nav.popToRootViewController(animated: true)
                } else {
                    _ = nav.popToRootViewController(animated: true)
                }
            }
        } else {
            _select(target, animated: false)
        }
        _refreshTabBarItems()
        delegate?.tabBarController(self, didSelect: target)
        if let tab = selectedTab { delegate?.tabBarController(self, didSelectTab: tab, previousTab: previousTab) }
    }

    /// The tab bar's item for a controller: its tab's, else its own `tabBarItem`.
    private func _item(for vc: UIViewController) -> UITabBarItem {
        if let tab = vc.tab ?? _tabs.first(where: { $0._loadedViewController === vc }) { return tab._item }
        return vc.tabBarItem
    }

    /// Rebuilds the bar's items when the controllers or their items change.
    func _refreshTabBarItems() {
        var items = _barControllers.map { _item(for: $0) }
        if !_overflow.isEmpty { items.append(_moreItem) }
        if (_tabBar.items ?? []).count != items.count || !zip(_tabBar.items ?? [], items).allSatisfy({ $0 === $1 }) {
            _tabBar.setItems(items.isEmpty ? nil : items, animated: false)
        }
        var selectedItem: UITabBarItem?
        if let selected = _selected {
            if let i = _barControllers.firstIndex(where: { $0 === selected }) {
                selectedItem = items[i]
            } else if !_overflow.isEmpty {
                selectedItem = _moreItem
            }
        }
        if _tabBar.selectedItem !== selectedItem { _tabBar.selectedItem = selectedItem }
    }

    // MARK: Hiding the bar

    private var _tabBarHidden = false
    open var isTabBarHidden: Bool {
        get { _tabBarHidden }
        set { setTabBarHidden(newValue, animated: false) }
    }

    open func setTabBarHidden(_ hidden: Bool, animated: Bool) {
        guard hidden != _tabBarHidden else { return }
        _tabBarHidden = hidden
        _animateBarChange(animated: animated, sideways: false)
    }

    /// Whether the shown navigation controller shows a controller that hides the bar (it, or one below it in
    /// the stack, has `hidesBottomBarWhenPushed`).
    private var _wantsBottomBarHidden: Bool {
        guard let nav = _shown as? UINavigationController else { return false }
        return nav._hidesBottomBars
    }
    private var _bottomBarHiddenByPush = false

    /// A controller in the shown navigation controller is appearing: hide or show the bar for
    /// `hidesBottomBarWhenPushed`, sliding it with the push or pop.
    func _updateBottomBarVisibility(animated: Bool) {
        let hide = _wantsBottomBarHidden
        guard hide != _bottomBarHiddenByPush else { return }
        _bottomBarHiddenByPush = hide
        // It slides out with the pushed screen, or down where that one only moves a little.
        _animateBarChange(animated: animated && _isVisible, sideways: traitCollection.theme._motion(\.navigation).style == .cover)
    }

    private var _barIsHidden: Bool { _tabBarHidden || _bottomBarHiddenByPush }

    /// The shown navigation controller's push or pop changed whether its controller hides the bottom bar
    /// (UINavigationController's `_updateBottomBarHiding`, which runs as the transition starts and after an
    /// edge swipe finishes). Switching tabs is handled as the new tab is shown (`_show`).
    func _navigationController(_ navigationController: UINavigationController, setsBottomBarHidden hidden: Bool, animated: Bool) {
        guard navigationController === _shown else { return }
        _updateBottomBarVisibility(animated: animated)
    }

    private func _animateBarChange(animated: Bool, sideways: Bool) {
        guard let view = viewIfLoaded else { return }
        guard animated else {
            view.setNeedsLayout()
            view.layoutIfNeeded()
            return
        }
        let hiding = _barIsHidden
        let width = view.bounds.width
        // Lay out for the end state (the content's frame and safe area, the bar's place), then move the bar
        // there from where it was.
        let start = _tabBar.frame
        _barAnimating = false
        view.setNeedsLayout()
        view.layoutIfNeeded()
        let end = _tabBar.frame
        _barAnimating = true
        _barAnimation += 1
        let animation = _barAnimation
        _tabBar.isHidden = false
        let from: CGRect, to: CGRect
        if hiding {
            from = start
            to = sideways ? start.offsetBy(dx: -width, dy: 0) : start.offsetBy(dx: 0, dy: start.height)
        } else {
            from = sideways ? end.offsetBy(dx: -width, dy: 0) : end.offsetBy(dx: 0, dy: end.height)
            to = end
        }
        UIView.performWithoutAnimation { _tabBar.frame = from }
        UIView.animate(withDuration: sideways ? 0.35 : 0.3, delay: 0, options: [.curveEaseInOut], animations: {
            self._tabBar.frame = to
        }, completion: { _ in
            // A newer change has taken over the bar.
            guard animation == self._barAnimation else { return }
            self._barAnimating = false
            // The layout hides the bar again if that's where it ended.
            self._appliedBarHidden = nil
            self.view.setNeedsLayout()
        })
    }
    /// Counts the bar's animations, so only the last one's end puts the bar in its final place.
    private var _barAnimation = 0
    private var _barAnimating = false
    /// The hidden state the layout last gave the bar.
    private var _appliedBarHidden: Bool? = false

    // MARK: Layout

    open override func loadView() {
        let v = _TabBarContainerView(frame: UIScreen.main.bounds)
        v._controller = self
        v.addSubview(_tabBar)
        v.insertSubview(_accessoryHost, belowSubview: _tabBar)
        view = v
        if let shown = _shown { v.insertSubview(shown.view, belowSubview: _tabBar) }
        let key = ObjectIdentifier(self)
        _ContainerHooks.scrollEdgeObservers[key] = { [weak self] in
            guard let self else { _ContainerHooks.scrollEdgeObservers[key] = nil; return }
            self._updateScrollEdge()
        }
    }

    func _layoutContainer() {
        guard let view = viewIfLoaded else { return }
        // A rotation can change how many items fit.
        _refreshTabBarItems()
        let bounds = view.bounds
        let safeBottom = view.safeAreaInsets.bottom
        let contentHeight = _tabBar._contentHeight(safeBottom: safeBottom)
        let barHeight = contentHeight + safeBottom
        var hidden = _barIsHidden
        if !_barAnimating {
            // Only when our own state changes: an app that hides the bar itself (`tabBar.isHidden = true`)
            // keeps it hidden, and its content gets the space.
            if _appliedBarHidden != hidden {
                _appliedBarHidden = hidden
                _tabBar.isHidden = hidden
            }
            hidden = hidden || _tabBar.isHidden
            _tabBar.frame = CGRect(x: 0, y: hidden ? bounds.height : bounds.height - barHeight, width: bounds.width, height: barHeight)
        }
        // The bottom accessory floats above the bar while the bar shows.
        var accessoryInset: CGFloat = 0
        if let accessory = bottomAccessory, !hidden {
            let h = Self._accessoryHeight, gap = Self._accessoryGap
            let left = Self._accessoryMargin + view.safeAreaInsets.left, right = Self._accessoryMargin + view.safeAreaInsets.right
            let barTop = bounds.height - barHeight
            _accessoryHost.isHidden = false
            _accessoryHost.frame = CGRect(x: left, y: barTop - gap - h, width: max(0, bounds.width - left - right), height: h)
            accessory.contentView.frame = _accessoryHost.bounds
            // Right under the bar, above the shown controller's view (which goes under the bar when it's shown).
            let subviews = view.subviews
            let i = subviews.firstIndex { $0 === _accessoryHost }, j = subviews.firstIndex { $0 === _tabBar }
            if i == nil || j == nil || i! + 1 != j! { view.insertSubview(_accessoryHost, belowSubview: _tabBar) }
            accessoryInset = h + gap
        } else {
            _accessoryHost.isHidden = true
        }
        guard let shown = _shown, let child = shown.viewIfLoaded, child.superview === view else { return }
        // Translucent bars cover the content, which gets their height in its safe area; opaque ones end it,
        // unless the controller extends its layout under them. The accessory covers the content either way.
        let under = hidden || (shown.edgesForExtendedLayout.contains(.bottom) && (_tabBar.isTranslucent || shown.extendedLayoutIncludesOpaqueBars))
        var frame = bounds
        if !under { frame.size.height = max(0, bounds.height - barHeight) }
        if child._alUntransformedFrame != frame { child._alSetFrame(frame) }
        shown._setContainerSafeAreaInsets(UIEdgeInsets(top: 0, left: 0, bottom: (under && !hidden ? contentHeight : 0) + accessoryInset, right: 0))
        _layoutContentGuide(bottomInset: hidden ? 0 : barHeight)
        _updateScrollEdge()
    }

    /// The tab bar takes the scroll edge appearance while the content is scrolled to its bottom.
    private func _updateScrollEdge() {
        guard isViewLoaded else { return }
        var atEdge = true
        if let scrollView = _shown?.contentScrollView(for: .bottom), scrollView.window != nil {
            let maxOffset = scrollView.contentSize.height + scrollView.adjustedContentInset.bottom - scrollView.bounds.height
            atEdge = scrollView.contentOffset.y >= maxOffset - 0.5
        }
        _tabBar._atScrollEdge = atEdge
    }

    open override func contentScrollView(for edge: NSDirectionalRectEdge) -> UIScrollView? {
        if let stored = _containmentStorage?.contentScrollViews[edge.rawValue] { return stored.view }
        return _shown?.contentScrollView(for: edge)
    }

    // MARK: Content layout guide

    private var _contentGuide: UILayoutGuide?
    private var _contentGuideBottom: NSLayoutConstraint?

    /// The area above the tab bar.
    open var contentLayoutGuide: UILayoutGuide {
        if let guide = _contentGuide { return guide }
        let guide = UILayoutGuide()
        view.addLayoutGuide(guide)
        let bottom = guide.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        NSLayoutConstraint.activate([
            guide.topAnchor.constraint(equalTo: view.topAnchor),
            guide.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            guide.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottom,
        ])
        _contentGuide = guide
        _contentGuideBottom = bottom
        view.setNeedsLayout()
        return guide
    }

    private func _layoutContentGuide(bottomInset: CGFloat) {
        guard let bottom = _contentGuideBottom, bottom.constant != -bottomInset else { return }
        bottom.constant = -bottomInset
    }

    /// The size classes decide the bar's height and how many items it holds.
    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        viewIfLoaded?.setNeedsLayout()
    }

    // MARK: Status bar

    open override var childForStatusBarStyle: UIViewController? { _shown }
    open override var childForStatusBarHidden: UIViewController? { _shown }

    // MARK: Tabs (iOS 18)

    private var _tabs: [UITab] = []
    open var tabs: [UITab] {
        get { _tabs }
        set { setTabs(newValue, animated: false) }
    }

    open func setTabs(_ tabs: [UITab], animated: Bool) {
        for tab in _tabs where !tabs.contains(where: { $0 === tab }) { _setController(nil, of: tab) }
        _tabs = tabs
        for tab in tabs { _setController(self, of: tab) }
        _tabsDidChange(animated: animated)
    }

    private func _setController(_ controller: UITabBarController?, of tab: UITab) {
        tab.tabBarController = controller
        if let group = tab as? UITabGroup { for c in group.children { _setController(controller, of: c) } }
    }

    /// The tabs the bar shows: not hidden, and among `compactTabIdentifiers` in a compact width when set.
    private var _visibleTabs: [UITab] {
        var visible = _tabs.filter { !$0.isHidden }
        if let ids = compactTabIdentifiers, traitCollection.horizontalSizeClass != .regular {
            visible = ids.compactMap { id in visible.first { $0.identifier == id } }
        }
        return visible
    }

    func _tabsDidChange(animated: Bool = false) {
        guard _batching == 0, !_tabs.isEmpty || _viewControllers != nil else { return }
        let previous = selectedTab
        let vcs = _visibleTabs.map { $0._resolvedViewController() }
        setViewControllers(vcs, animated: animated)
        if let changed = previous, changed.isHidden || !_visibleTabs.contains(where: { $0 === changed || $0 === changed.parent }) {
            delegate?.tabBarController(self, visibilityDidChangeFor: [changed])
        }
    }

    open var selectedTab: UITab? {
        get {
            guard let selected = _selected else { return nil }
            guard let tab = _tabs.first(where: { $0._loadedViewController === selected }) else { return selected.tab }
            if let group = tab as? UITabGroup, let child = group.selectedChild { return child }
            return tab
        }
        set {
            guard let tab = newValue else { return }
            var top = tab
            while let parent = top.parent, top.tabBarController === self, !_tabs.contains(where: { $0 === top }) { top = parent }
            if top !== tab, let group = top as? UITabGroup {
                var child: UITab = tab
                while let p = child.parent, p !== group { child = p }
                group.selectedChild = child
            }
            guard _tabs.contains(where: { $0 === top }) else { return }
            if top.isHidden { return }
            _select(top._resolvedViewController(), animated: false)
        }
    }

    @discardableResult open func tab(forIdentifier identifier: String) -> UITab? {
        for tab in _tabs {
            if tab.identifier == identifier { return tab }
            if let group = tab as? UITabGroup, let found = group.tab(forIdentifier: identifier) { return found }
        }
        return nil
    }

    open var compactTabIdentifiers: [String]? { didSet { _tabsDidChange() } }
    open var mode: UITabBarController.Mode = .automatic
    open var tabBarMinimizeBehavior: UITabBarController.MinimizeBehavior = .automatic
    open var customizationIdentifier: String?
    open var prominentTabIdentifier: String?
    open func setProminentTabIdentifier(_ identifier: String?, animated: Bool) { prominentTabIdentifier = identifier }
    /// A view shown above the tab bar, as on iOS 26: a capsule as wide as the bar less its margins, while the bar
    /// shows. The content's safe area ends above it. Its content view has the `.regular` tab accessory environment
    /// (the bar doesn't minimize here, so never `.inline`).
    open var bottomAccessory: UITabAccessory? {
        didSet {
            guard oldValue !== bottomAccessory else { return }
            if let oldValue {
                oldValue.contentView.removeFromSuperview()
                oldValue.contentView.traitOverrides.tabAccessoryEnvironment = .unspecified
            }
            _accessoryHost.isHidden = bottomAccessory == nil
            if let accessory = bottomAccessory {
                accessory.contentView.traitOverrides.tabAccessoryEnvironment = .regular
                _accessoryHost.addSubview(accessory.contentView)
            }
            viewIfLoaded?.setNeedsLayout()
        }
    }
    open func setBottomAccessory(_ bottomAccessory: UITabAccessory?, animated: Bool) {
        self.bottomAccessory = bottomAccessory
        guard animated, let view = viewIfLoaded else { return }
        _accessoryHost.alpha = 0
        view.layoutIfNeeded()
        UIView.animate(withDuration: 0.25) { self._accessoryHost.alpha = 1 }
    }

    /// The capsule the bottom accessory's content view is in.
    lazy var _accessoryHost: _TabAccessoryHostView = {
        let host = _TabAccessoryHostView()
        host.isHidden = true
        return host
    }()

    /// The accessory's height and its gap above the bar and margins at the sides, as iOS 26's.
    static let _accessoryHeight: CGFloat = 48
    static let _accessoryGap: CGFloat = 8
    static let _accessoryMargin: CGFloat = 16

    /// Runs changes to the tabs, then shows them once.
    open func performBatchUpdates(_ updates: () -> Void) {
        _batching += 1
        updates()
        _batching -= 1
        _tabsDidChange()
    }
    private var _batching = 0

    private lazy var _sidebar = UITabBarController.Sidebar()
    /// The sidebar iPadOS shows tabs in. There's no sidebar here: it's never available.
    open var sidebar: UITabBarController.Sidebar { _sidebar }

    // MARK: @generated stubs begin UITabBarController
    // MARK: @generated stubs end
}

/// The capsule a tab bar controller's bottom accessory shows in.
final class _TabAccessoryHostView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .secondarySystemBackground
        layer.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.12
        layer.shadowRadius = 8
        layer.shadowOffset = CGSize(width: 0, height: 2)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
        for view in subviews { view.frame = bounds }
    }
}

/// The tab bar controller's view: lays out the tab bar and the selected controller's view.
final class _TabBarContainerView: UIView {
    weak var _controller: UITabBarController?
    override func layoutSubviews() {
        super.layoutSubviews()
        _controller?._layoutContainer()
    }
}

extension UITabBarController {
    /// iPadOS's tab sidebar, which isn't available here: it keeps its settings and never shows.
    @preconcurrency @MainActor open class Sidebar: NSObject {
        open var isAvailable: Bool { false }
        open var isHidden = true
        open weak var delegate: (any UITabBarController.Sidebar.Delegate)?
        open var bottomBarView: UIView?
        @preconcurrency @MainActor public var headerContentConfiguration: (any UIContentConfiguration)?
        @preconcurrency @MainActor public var footerContentConfiguration: (any UIContentConfiguration)?
        open var navigationOverflowItems: UIDeferredMenuElement?
        open var preferredLayout: UITabBarController.Sidebar.Layout = .automatic
        open var preferredPlacement: UITabBarController.Sidebar.Placement = .automatic
        open func reconfigureItem(for tab: UITab) {}
        @preconcurrency @MainActor public func scroll(to target: UITabBarController.Sidebar.ScrollTarget, animated: Bool) {}

        // MARK: @generated stubs begin UITabBarController.Sidebar
        // MARK: @generated stubs end
    }
}

/// The More tab's list: the controllers that don't fit in the bar, with their items' titles and images.
@MainActor final class _MoreListViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    weak var _owner: UITabBarController?
    private let table = UITableView(frame: .zero, style: .plain)

    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        title = "More"
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    override func loadView() {
        table.dataSource = self
        table.delegate = self
        view = table
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        table.reloadData()
        if let selected = table.indexPathForSelectedRow { table.deselectRow(at: selected, animated: animated) }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // After the pop that showed the list has finished with the controller it took away.
        DispatchQueue.main.async { [weak self] in self?._owner?._moreListAppeared() }
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { _owner?._moreListControllers.count ?? 0 }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "more") ?? UITableViewCell(style: .default, reuseIdentifier: "more")
        guard let vc = _owner?._moreListControllers[indexPath.row] else { return cell }
        let item = vc.tab?._item ?? vc.tabBarItem
        cell.textLabel?.text = item?.title ?? vc.title
        cell.imageView?.image = item?.image
        cell.imageView?.tintColor = _owner?.tabBar.tintColor
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard let owner = _owner, indexPath.row < owner._moreListControllers.count else { return }
        owner._moreListSelected(owner._moreListControllers[indexPath.row])
    }
}
