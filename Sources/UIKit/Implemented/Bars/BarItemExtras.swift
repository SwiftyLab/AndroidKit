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

// MARK: - Appearance proxies

/// `UIBarItem.appearance()` and its variants, in the registry views use (Views/Appearance.swift). A bar reads an
/// item's proxies when it builds the item's button, rather than their values being set on the item, so set them
/// before the items show, as iOS asks. The item's own values win over them all.
@MainActor enum _BarItemAppearance {
    static var entries: [_Appearance.Entry] { _Appearance.entries.filter { $0.proxy is UIBarItem } }
    /// Whether the app made a proxy for bar items: bars then rebuild their buttons when they enter a window, as
    /// what they're in decides which proxies apply.
    private(set) static var isUsed = false

    static func proxy<T: UIBarItem>(for cls: T.Type, trait: UITraitCollection?, containers: [any UIAppearanceContainer.Type]?) -> T {
        isUsed = true
        return _Appearance.proxy(for: cls, trait: trait, containers: containers) {
            let made = cls.init(coder: NSCoder())!
            made._isAppearanceProxy = true
            return made
        }
    }

    /// The proxies that apply to `item` shown in `host`, the winning one last.
    static func proxies(for item: UIBarItem, in host: UIView?) -> [UIBarItem] {
        guard isUsed, !item._isAppearanceProxy else { return [] }
        return _Appearance.matches(for: item, traits: host?.traitCollection) {
            host.map { _Appearance.containers(of: $0, includingSelf: true) } ?? []
        }.compactMap { $0.proxy as? UIBarItem }
    }
}

extension UIBarItem {
    /// The bar showing the item, as a view.
    private var _hostView: UIView? { (self as? UIBarButtonItem)?._host as? UIView ?? (self as? UITabBarItem)?._bar }

    /// The value the most specific of the item's proxies gives, if any.
    func _appearanceValue<Item: UIBarItem, Value>(in host: UIView? = nil, _ value: (Item) -> Value?) -> Value? {
        guard _BarItemAppearance.isUsed else { return nil }
        for proxy in _BarItemAppearance.proxies(for: self, in: host ?? _hostView).reversed() {
            if let proxy = proxy as? Item, let found = value(proxy) { return found }
        }
        return nil
    }

    /// Title attributes the item's appearance proxies give for `state` (its `.normal` ones, then the state's).
    /// `host` is the bar, for an item it doesn't show itself (the one behind a back button).
    func _appearanceTitleAttributes(for state: UIControl.State, in host: UIView? = nil) -> [NSAttributedString.Key: Any] {
        var result: [NSAttributedString.Key: Any] = [:]
        for proxy in _BarItemAppearance.proxies(for: self, in: host ?? _hostView) {
            if let a = proxy.titleTextAttributes(for: .normal) { result.merge(a) { _, new in new } }
            if state != .normal, let a = proxy.titleTextAttributes(for: state) { result.merge(a) { _, new in new } }
        }
        return result
    }

}

extension UIBarButtonItem {
    /// The tint the item's appearance proxies give, if any.
    var _appearanceTintColor: UIColor? { _appearanceValue { (proxy: UIBarButtonItem) in proxy.tintColor } }
}

// What a tab bar shows for an item: its own values, else its proxies'.
extension UITabBarItem {
    var _shownStandardAppearance: UITabBarAppearance? {
        standardAppearance ?? _appearanceValue { (proxy: UITabBarItem) in proxy.standardAppearance }
    }
    var _shownScrollEdgeAppearance: UITabBarAppearance? {
        scrollEdgeAppearance ?? _appearanceValue { (proxy: UITabBarItem) in proxy.scrollEdgeAppearance }
    }
    var _shownBadgeColor: UIColor? { badgeColor ?? _appearanceValue { (proxy: UITabBarItem) in proxy.badgeColor } }
    var _shownTitlePositionAdjustment: UIOffset {
        _ownTitlePositionAdjustment ?? _appearanceValue { (proxy: UITabBarItem) in proxy._ownTitlePositionAdjustment } ?? .zero
    }
    func _shownTitleAttributes(for state: UIControl.State) -> [NSAttributedString.Key: Any] {
        let proxied = _appearanceValue { (proxy: UITabBarItem) in proxy.titleTextAttributes(for: state) }
        return (proxied ?? [:]).merging(titleTextAttributes(for: state) ?? [:]) { _, own in own }
    }
    func _shownBadgeTextAttributes(for state: UIControl.State) -> [NSAttributedString.Key: Any]? {
        badgeTextAttributes(for: state) ?? badgeTextAttributes(for: .normal)
            ?? _appearanceValue { (proxy: UITabBarItem) in proxy.badgeTextAttributes(for: state) ?? proxy.badgeTextAttributes(for: .normal) }
    }
}

// MARK: - Badges

extension UIBarButtonItem {
    @preconcurrency @MainActor public struct Badge: Equatable, Sendable {
        enum _Kind: Equatable, Sendable { case count(Int), string(String), indicator }
        let _kind: _Kind
        nonisolated(unsafe) var _backgroundColor: UIColor?
        nonisolated(unsafe) var _foregroundColor: UIColor?
        nonisolated(unsafe) var _font: UIFont?
        /// The badge's fill; nil is the system red.
        @preconcurrency @MainActor public var backgroundColor: UIColor? { get { _backgroundColor } set { _backgroundColor = newValue } }
        /// The text's color; nil is white.
        @preconcurrency @MainActor public var foregroundColor: UIColor? { get { _foregroundColor } set { _foregroundColor = newValue } }
        /// The text's font; nil is 13-point semibold (11 for a dot has no text).
        @preconcurrency @MainActor public var font: UIFont? { get { _font } set { _font = newValue } }

        public nonisolated static func == (a: Badge, b: Badge) -> Bool {
            a._kind == b._kind && a._backgroundColor == b._backgroundColor && a._foregroundColor == b._foregroundColor && a._font == b._font
        }

        init(_kind: _Kind) { self._kind = _kind }

        @preconcurrency @MainActor public static func count(_ count: Int) -> UIBarButtonItem.Badge { Badge(_kind: .count(count)) }
        @preconcurrency @MainActor public static func string(_ string: String) -> UIBarButtonItem.Badge { Badge(_kind: .string(string)) }
        @preconcurrency @MainActor public static func indicator() -> UIBarButtonItem.Badge { Badge(_kind: .indicator) }

        /// The text the badge shows: the count or string; nil for a dot.
        @preconcurrency @MainActor public var stringValue: String? {
            switch _kind {
            case let .count(n): return "\(n)"
            case let .string(s): return s
            case .indicator: return nil
            }
        }

        /// A count of zero shows no badge, as on iOS.
        var _isVisible: Bool {
            if case let .count(n) = _kind { return n != 0 }
            return true
        }
    }

    func _badgeDidChange() {
        if let button = _view as? _BarButton, button._item === self {
            _attachBadge(to: button)
        } else {
            _changed()
        }
        _AccessibilityTree.setNeedsUpdate()
    }

    /// Puts the badge (or none) on the button showing the item.
    func _attachBadge(to button: _BarButton) {
        guard let badge, badge._isVisible else {
            button._badgeView?.removeFromSuperview()
            button._badgeView = nil
            return
        }
        let view = button._badgeView ?? _BarBadgeView()
        view.apply(badge, style: button._style.badge)
        if view.superview !== button { button.addSubview(view) }
        button._badgeView = view
        button.setNeedsLayout()
    }
}

/// The badge on a bar button: a capsule with the text, or a dot.
final class _BarBadgeView: UIView {
    private let label = UILabel()
    private(set) var isDot = false
    private var style = UITheme.iOS._control(\.navigationBar.buttons.badge)

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        label.textAlignment = .center
        addSubview(label)
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    var text: String? { label.text }

    func apply(_ badge: UIBarButtonItem.Badge, style: UITheme.Controls.Badge) {
        self.style = style
        backgroundColor = badge.backgroundColor ?? style.color.dynamic
        label.textColor = badge.foregroundColor ?? (badge.backgroundColor == nil ? style.content.dynamic : .white)
        label.font = badge.font ?? style.title._font
        label.text = badge.stringValue
        isDot = badge.stringValue == nil
        label.isHidden = isDot
        let size = intrinsicContentSize
        bounds = CGRect(origin: .zero, size: size)
        layer.cornerRadius = size.height / 2
        setNeedsLayout()
    }

    override var intrinsicContentSize: CGSize {
        if isDot { return CGSize(width: style.dotSize, height: style.dotSize) }
        let text = label.intrinsicContentSize
        // Material's is as high as its label's line.
        let height = max(style.height, text.height + (style.overlap == nil ? 2 : 0))
        return CGSize(width: max(height, text.width.rounded(.up) + 2 * style.padding), height: height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds
    }
}

extension _BarButton {
    /// The badge sits over the content's top trailing corner.
    func _layoutBadge() {
        guard let badge = _badgeView else { return }
        let pad = _BarLayout.padding(for: self)
        let size = badge.intrinsicContentSize
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let cornerX = rtl ? pad : bounds.width - pad
        if let overlap = badge.isDot ? _style.badge.dotOverlap : _style.badge.overlap {
            // Over the top corner of the content, which is as high as an icon.
            let top = bounds.midY - 12
            badge.frame = CGRect(x: rtl ? cornerX + overlap.width - size.width : cornerX - overlap.width, y: max(0, top + overlap.height - size.height),
                                 width: size.width, height: size.height)
            bringSubviewToFront(badge)
            return
        }
        let contentTop = max(0, bounds.midY - 13)
        badge.frame = CGRect(x: cornerX - size.width / 2, y: contentTop - size.height / 2 + 2, width: size.width, height: size.height)
        bringSubviewToFront(badge)
    }
}

// MARK: - Visibility priority

extension UIBarButtonItemVisibilityPriority {
    public static func < (lhs: borrowing UIBarButtonItemVisibilityPriority, rhs: borrowing UIBarButtonItemVisibilityPriority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
    public init(higherThan other: UIBarButtonItemVisibilityPriority) { self.init(rawValue: other.rawValue + 1) }
    public init(lowerThan other: UIBarButtonItemVisibilityPriority) { self.init(rawValue: other.rawValue - 1) }
}

// MARK: - Deprecated and renamed enum values

extension UIBarMetrics {
    public static var landscapePhone: UIBarMetrics { .compact }
    public static var landscapePhonePrompt: UIBarMetrics { .compactPrompt }
}

extension UIBarStyle {
    public static var blackOpaque: UIBarStyle { .black }
}

extension UINavigationItem.SearchBarPlacement {
    public static var inline: UINavigationItem.SearchBarPlacement { .integrated }
}

extension UIScreen.OverscanCompensation {
    public static var insetApplicationFrame: UIScreen.OverscanCompensation { .none }
}

// MARK: - Bar minimization (iOS 26)

/// How a bar minimizes as content scrolls. Kept: navigation bars collapse only their large title here, and
/// tab bars don't minimize (see docs/uikit/limits.md).
public struct UIBarMinimization: Hashable, Sendable, Equatable {
    public init() {}
    public var minimizationBehavior: UIBarMinimizationBehavior = .automatic
    public var restorationBehavior: UIBarMinimizationRestorationBehavior = .automatic
    public var safeAreaAdjustment: UIBarMinimizationSafeAreaAdjustment = .automatic
}

// MARK: - Tab accessories and sidebar items

/// A view shown above the tab bar (iOS 26). Kept by `UITabBarController.bottomAccessory`.
@preconcurrency @MainActor open class UITabAccessory: NSObject {
    private let _contentView: UIView
    public init(contentView: UIView) {
        _contentView = contentView
        super.init()
    }
    public override convenience init() { self.init(contentView: UIView()) }
    open var contentView: UIView { _contentView }
}

/// A row of iPadOS's tab sidebar. The sidebar isn't available here (`UITabBarController.Sidebar.isAvailable` is
/// false), so items are never requested; one made by hand keeps its configurations.
@preconcurrency @MainActor open class UITabSidebarItem: NSObject {
    private let _content: UITabSidebarItem.Content

    init(_content content: UITabSidebarItem.Content) {
        _content = content
        super.init()
    }

    public convenience init(request: UITabSidebarItem.Request) { self.init(_content: request.content) }

    @preconcurrency @MainActor public var content: UITabSidebarItem.Content { _content }
    @preconcurrency @MainActor public var configurationState: UICellConfigurationState { UICellConfigurationState(traitCollection: UITraitCollection.current) }
    @preconcurrency @MainActor public lazy var contentConfiguration: any UIContentConfiguration = defaultContentConfiguration()
    @preconcurrency @MainActor public lazy var backgroundConfiguration: UIBackgroundConfiguration = defaultBackgroundConfiguration()
    @preconcurrency @MainActor public var accessories: [UICellAccessory] = []

    /// A sidebar cell's content: the tab's (or action's) title and image.
    @preconcurrency @MainActor public func defaultContentConfiguration() -> UIListContentConfiguration {
        var config = UIListContentConfiguration.sidebarCell()
        switch _content {
        case let .tab(tab):
            config.text = tab.title
            config.image = tab.image
        case let .action(action):
            config.text = action.title
            config.image = action.image
        }
        return config
    }

    @preconcurrency @MainActor public func defaultBackgroundConfiguration() -> UIBackgroundConfiguration { .listSidebarCell() }
}

extension UITabSidebarItem {
    @preconcurrency @MainActor open class Request: NSObject {
        private let _content: UITabSidebarItem.Content
        init(_content content: UITabSidebarItem.Content) {
            _content = content
            super.init()
        }
        public override convenience init() { self.init(_content: .action(UIAction { _ in })) }
        @preconcurrency @MainActor public var content: UITabSidebarItem.Content { _content }
    }
}

/// The search tab: a tab titled "Search" with a magnifying glass.
@preconcurrency @MainActor open class UISearchTab: UITab {
    public init(viewControllerProvider: ((UITab) -> UIViewController)? = nil) {
        super.init(title: "Search", image: UIImage(systemName: "magnifyingglass"), identifier: UISearchTab.identifier,
                   viewControllerProvider: viewControllerProvider)
    }
    public override init(title: String, image: UIImage?, identifier: String, viewControllerProvider: ((UITab) -> UIViewController)? = nil) {
        super.init(title: title, image: image, identifier: identifier, viewControllerProvider: viewControllerProvider)
    }
    public override init() { super.init() }
    /// Whether selecting the tab activates the search controller of its view controller's navigation item.
    open var automaticallyActivatesSearch = false
    open class var identifier: String { "com.apple.UIKit.UISearchTab" }
}

// MARK: - Renaming a navigation item's title

extension UINavigationItemRenameDelegate {
    @preconcurrency @MainActor public func navigationItem(_ navigationItem: UINavigationItem, shouldEndRenamingWith title: String) -> Bool { true }
    @preconcurrency @MainActor public func navigationItem(_ navigationItem: UINavigationItem, willBeginRenamingWith suggestedTitle: String, selectedRange: Swift.Range<String.Index>) -> (String, Swift.Range<String.Index>) {
        (suggestedTitle, selectedRange)
    }
    @preconcurrency @MainActor public func navigationItemShouldBeginRenaming(_ navigationItem: UINavigationItem) -> Bool { true }
}

/// Inline renaming: with a `renameDelegate`, tapping the navigation bar's title turns it into a text field
/// (all of it selected, or what the delegate's `willBeginRenamingWith` says). Return ends it if
/// `shouldEndRenamingWith` agrees, setting the title and calling `didEndRenamingWith`; ending editing any other
/// way (a tap elsewhere, back) keeps the title and calls `didEndRenamingWith` with it, as cancelling does on iOS.
@MainActor enum _NavigationItemRename {
    /// Makes the bar's title label start renaming when tapped, while the item has a rename delegate.
    static func attach(to label: UILabel, item: UINavigationItem) {
        guard item.renameDelegate != nil else { return }
        label.isUserInteractionEnabled = true
        let tap = UITapGestureRecognizer(handler: { [weak label, weak item] _ in
            guard let label, let item else { return }
            begin(item, over: label)
        })
        label.addGestureRecognizer(tap)
        label.accessibilityTraits.insert(.button)
        label.accessibilityHint = "Double tap to rename"
    }

    static func begin(_ item: UINavigationItem, over label: UILabel) {
        guard let delegate = item.renameDelegate, let bar = label.superview, delegate.navigationItemShouldBeginRenaming(item) else { return }
        let title = item.title ?? ""
        let (suggested, range) = delegate.navigationItem(item, willBeginRenamingWith: title, selectedRange: title.startIndex..<title.endIndex)
        let field = _RenameField(item: item, label: label)
        field.text = suggested
        field.font = label.font
        field.textAlignment = .center
        field.borderStyle = .roundedRect
        field.returnKeyType = .done
        field.clearButtonMode = .whileEditing
        let width = min(max(label.bounds.width + 60, 180), bar.bounds.width - 120)
        field.frame = CGRect(x: label.center.x - width / 2, y: label.center.y - 17, width: width, height: 34)
        label.isHidden = true
        bar.addSubview(field)
        _ = field.becomeFirstResponder()
        let utf16 = suggested.utf16
        let lower = range.lowerBound.utf16Offset(in: suggested), upper = range.upperBound.utf16Offset(in: suggested)
        if lower >= 0, upper <= utf16.count, let start = field.position(from: field.beginningOfDocument, offset: lower),
           let end = field.position(from: field.beginningOfDocument, offset: upper) {
            field.selectedTextRange = field.textRange(from: start, to: end)
        }
    }
}

/// The text field a title turns into while it's renamed.
@MainActor final class _RenameField: UITextField, UITextFieldDelegate {
    private weak var item: UINavigationItem?
    private weak var label: UILabel?
    private var finished = false

    init(item: UINavigationItem, label: UILabel) {
        self.item = item
        self.label = label
        super.init(frame: .zero)
        delegate = self
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        guard let item, let delegate = item.renameDelegate else { finish(with: nil); return false }
        let text = textField.text ?? ""
        guard delegate.navigationItem(item, shouldEndRenamingWith: text) else { return false }
        finish(with: text)
        return false
    }

    func textFieldDidEndEditing(_ textField: UITextField) { finish(with: nil) }

    /// Ends renaming: with the new title, or keeping the old one.
    private func finish(with newTitle: String?) {
        guard !finished else { return }
        finished = true
        let item = self.item
        if let newTitle { item?.title = newTitle }
        label?.isHidden = false
        if isFirstResponder { _ = resignFirstResponder() }
        removeFromSuperview()
        if let item { item.renameDelegate?.navigationItem(item, didEndRenamingWith: item.title ?? "") }
    }
}
