import Foundation
import CoreGraphics
import UIKitFoundationShims
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

@preconcurrency @MainActor open class UINavigationItem: NSObject {
    weak var _owner: UIViewController?
    weak var _bar: UINavigationBar?

    public init(title: String) {
        self.title = title
        super.init()
    }

    public required init?(coder: NSCoder) { super.init() }
    /// An item without a title (nil, as on iOS).
    public override init() { super.init() }

    /// Something the bar shows changed: it redraws the item if it shows it.
    func _changed(animated: Bool = false) { if !_changing { _bar?._itemDidChange(self, animated: animated) } }

    /// Makes a change the bar shows once, animated or not (rather than once for each property it sets).
    private var _changing = false
    private func _change(animated: Bool, _ body: () -> Void) {
        _changing = true
        body()
        _changing = false
        _changed(animated: animated)
    }

    // MARK: Title

    open var title: String? { didSet { if title != oldValue { _changed() } } }
    open var titleView: UIView? {
        didSet {
            if oldValue !== titleView { oldValue?.removeFromSuperview() }
            _changed()
        }
    }
    open var subtitle: String? { didSet { _changed() } }
    open var subtitleView: UIView? {
        didSet {
            if oldValue !== subtitleView { oldValue?.removeFromSuperview() }
            _changed()
        }
    }
    /// Shown as plain text: attributes from the `AttributedString` aren't applied.
    @preconcurrency @MainActor public var attributedTitle: AttributedString? { didSet { _changed() } }
    /// Shown as plain text, like `attributedTitle`.
    @preconcurrency @MainActor public var attributedSubtitle: AttributedString? { didSet { _changed() } }
    open var largeTitle: String? { didSet { _changed() } }
    open var largeSubtitle: String? { didSet { _changed() } }
    open var largeSubtitleView: UIView? {
        didSet {
            if oldValue !== largeSubtitleView { oldValue?.removeFromSuperview() }
            _changed()
        }
    }
    @preconcurrency @MainActor public var largeAttributedSubtitle: AttributedString? { didSet { _changed() } }
    open var prompt: String? { didSet { _changed() } }
    open var largeTitleDisplayMode: UINavigationItem.LargeTitleDisplayMode = .automatic { didSet { _changed() } }
    open var style: UINavigationItem.ItemStyle = .navigator { didSet { _changed() } }
    open var titleAlignment: UINavigationItem.TitleAlignment = .automatic { didSet { _changed() } }
    open var titleMenuProvider: (([UIMenuElement]) -> UIMenu?)?
    /// Setting or clearing it rebuilds the bar's title, which a tap then renames (see BarItemExtras.swift).
    @preconcurrency @MainActor public weak var renameDelegate: (any UINavigationItemRenameDelegate)? {
        didSet { if (oldValue == nil) != (renameDelegate == nil) { _changed() } }
    }
    open var documentProperties: UIDocumentProperties?
    open var customizationIdentifier: String?
    open var additionalOverflowItems: UIDeferredMenuElement?
    open var verticalBarCompressionBehavior: UIVerticalBarCompressionBehavior = .automatic
    /// There's no overflow menu, so nothing to present from.
    open var overflowPresentationSource: (any UIPopoverPresentationControllerSourceItem)? { nil }

    /// The text the bar shows as the title.
    var _displayTitle: String? {
        if let attributedTitle { return String(attributedTitle.characters) }
        return title
    }
    var _displaySubtitle: String? {
        if let attributedSubtitle { return String(attributedSubtitle.characters) }
        return subtitle
    }
    var _displayLargeTitle: String? { largeTitle ?? _displayTitle }
    var _displayLargeSubtitle: String? {
        if let largeAttributedSubtitle { return String(largeAttributedSubtitle.characters) }
        return largeSubtitle ?? _displaySubtitle
    }

    // MARK: Back button

    open var backButtonTitle: String? { didSet { _changed() } }
    open var backBarButtonItem: UIBarButtonItem? { didSet { _changed() } }
    open var backButtonDisplayMode: UINavigationItem.BackButtonDisplayMode = .default { didSet { _changed() } }
    /// Performed instead of popping when the back button (or the system back) is used.
    open var backAction: UIAction? { didSet { _changed() } }
    open var hidesBackButton = false { didSet { _changed() } }
    open func setHidesBackButton(_ hidesBackButton: Bool, animated: Bool) {
        _change(animated: animated) { self.hidesBackButton = hidesBackButton }
    }
    open var leftItemsSupplementBackButton = false { didSet { _changed() } }

    // MARK: Bar button items

    open var leftBarButtonItems: [UIBarButtonItem]? { didSet { _changed() } }
    open var rightBarButtonItems: [UIBarButtonItem]? { didSet { _changed() } }
    open var leftBarButtonItem: UIBarButtonItem? {
        get { leftBarButtonItems?.first }
        set { leftBarButtonItems = newValue.map { [$0] } }
    }
    open var rightBarButtonItem: UIBarButtonItem? {
        get { rightBarButtonItems?.first }
        set { rightBarButtonItems = newValue.map { [$0] } }
    }
    open func setLeftBarButton(_ item: UIBarButtonItem?, animated: Bool) {
        _change(animated: animated) { leftBarButtonItem = item }
    }
    open func setRightBarButton(_ item: UIBarButtonItem?, animated: Bool) {
        _change(animated: animated) { rightBarButtonItem = item }
    }
    open func setLeftBarButtonItems(_ items: [UIBarButtonItem]?, animated: Bool) {
        _change(animated: animated) { leftBarButtonItems = items }
    }
    open func setRightBarButtonItems(_ items: [UIBarButtonItem]?, animated: Bool) {
        _change(animated: animated) { rightBarButtonItems = items }
    }

    /// Shown before `leftBarButtonItems`.
    open var leadingItemGroups: [UIBarButtonItemGroup] = [] { didSet { _observe(leadingItemGroups); _changed() } }
    /// Shown after `rightBarButtonItems`, toward the middle of the bar.
    open var trailingItemGroups: [UIBarButtonItemGroup] = [] { didSet { _observe(trailingItemGroups); _changed() } }
    /// Stored: centered groups are only shown in the editor style's customizable toolbar on iOS.
    open var centerItemGroups: [UIBarButtonItemGroup] = [] { didSet { _observe(centerItemGroups) } }
    /// Shown at the trailing edge, after everything else.
    open var pinnedTrailingGroup: UIBarButtonItemGroup? { didSet { _observe(pinnedTrailingGroup.map { [$0] } ?? []); _changed() } }

    private func _observe(_ groups: [UIBarButtonItemGroup]) {
        for g in groups { g._changed = { [weak self] in self?._changed() } }
    }

    /// The items the bar shows on the left, in order from the leading edge.
    var _leadingItems: [UIBarButtonItem] {
        leadingItemGroups.filter { !$0.isHidden }.flatMap(\.barButtonItems) + (leftBarButtonItems ?? [])
    }

    /// The items the bar shows on the right, in order from the trailing edge.
    var _trailingItems: [UIBarButtonItem] {
        let pinned = pinnedTrailingGroup.map { $0.isHidden ? [] : Array($0.barButtonItems.reversed()) } ?? []
        let groups = trailingItemGroups.reversed().filter { !$0.isHidden }.flatMap { Array($0.barButtonItems.reversed()) }
        return pinned + (rightBarButtonItems ?? []) + groups
    }

    // MARK: Search

    open var searchController: UISearchController? {
        didSet {
            if oldValue !== searchController {
                if oldValue?._navigationItem === self { oldValue?._navigationItem = nil }
                searchController?._navigationItem = self
            }
            _changed()
        }
    }
    open var hidesSearchBarWhenScrolling = true { didSet { _changed() } }
    open var preferredSearchBarPlacement: UINavigationItem.SearchBarPlacement = .automatic { didSet { _changed() } }
    /// The search bar is always stacked under the title here.
    open var searchBarPlacement: UINavigationItem.SearchBarPlacement { .stacked }
    open var searchBarPlacementAllowsExternalIntegration = false
    open var searchBarPlacementAllowsToolbarIntegration = false
    private var _searchBarButtonItem: UIBarButtonItem?
    /// An item that activates the search controller, for placing search in a toolbar.
    open var searchBarPlacementBarButtonItem: UIBarButtonItem {
        if let _searchBarButtonItem { return _searchBarButtonItem }
        let item = UIBarButtonItem(systemItem: .search, primaryAction: UIAction { [weak self] _ in
            self?.searchController?.isActive = true
        })
        _searchBarButtonItem = item
        return item
    }

    // MARK: Appearance

    open var standardAppearance: UINavigationBarAppearance? {
        didSet { if let a = standardAppearance, a !== oldValue { standardAppearance = _watched(a.copy()) }; _changed() }
    }
    open var compactAppearance: UINavigationBarAppearance? {
        didSet { if let a = compactAppearance, a !== oldValue { compactAppearance = _watched(a.copy()) }; _changed() }
    }
    open var scrollEdgeAppearance: UINavigationBarAppearance? {
        didSet { if let a = scrollEdgeAppearance, a !== oldValue { scrollEdgeAppearance = _watched(a.copy()) }; _changed() }
    }
    open var compactScrollEdgeAppearance: UINavigationBarAppearance? {
        didSet { if let a = compactScrollEdgeAppearance, a !== oldValue { compactScrollEdgeAppearance = _watched(a.copy()) }; _changed() }
    }

    /// The item's own copies are watched, as the bar's are: changing one in place restyles the bar showing
    /// the item on top.
    private func _watched(_ appearance: UINavigationBarAppearance) -> UINavigationBarAppearance {
        appearance._onChange = { [weak self] in
            guard let self, let bar = self._bar, bar.topItem === self else { return }
            bar._appearanceNeedsUpdate()
        }
        return appearance
    }

    /// How the bar minimizes as content scrolls (iOS 26). Kept: the bar here collapses only its large title.
    @preconcurrency @MainActor public var navigationBarMinimization = UIBarMinimization()

    // MARK: @generated stubs begin UINavigationItem
    // MARK: @generated stubs end
}
