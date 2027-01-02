import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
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

/// A tab bar's look: the bar's background (see `UIBarAppearance`, Bars/UIBarAppearance.swift) and its items'
/// colors, fonts and badges in each layout. `UITabBar` draws from it (see UITabBar.swift).
@preconcurrency @MainActor open class UITabBarAppearance: UIBarAppearance {
    override class var _themeBackground: KeyPath<UITheme.Controls, UITheme.Controls.BarBackground> { \.tabBar.background }

    open var stackedLayoutAppearance = UITabBarItemAppearance(style: .stacked) { didSet { _adopt(stackedLayoutAppearance); _didChange() } }
    open var inlineLayoutAppearance = UITabBarItemAppearance(style: .inline) { didSet { _adopt(inlineLayoutAppearance); _didChange() } }
    open var compactInlineLayoutAppearance = UITabBarItemAppearance(style: .compactInline) { didSet { _adopt(compactInlineLayoutAppearance); _didChange() } }
    open var stackedItemPositioning: UITabBar.ItemPositioning = .automatic { didSet { _didChange() } }
    open var stackedItemSpacing: CGFloat = 0 { didSet { _didChange() } }
    open var stackedItemWidth: CGFloat = 0 { didSet { _didChange() } }
    open var selectionIndicatorTintColor: UIColor? { didSet { _didChange() } }
    open var selectionIndicatorImage: UIImage? { didSet { _didChange() } }

    public override init(idiom: UIUserInterfaceIdiom) { super.init(idiom: idiom) }
    public override init(barAppearance: UIBarAppearance) { super.init(barAppearance: barAppearance) }
    public required init(coder: NSCoder) { super.init(coder: coder) }

    /// The item appearances report their changes as this appearance's.
    override func _hookChildren() {
        _adopt(stackedLayoutAppearance)
        _adopt(inlineLayoutAppearance)
        _adopt(compactInlineLayoutAppearance)
    }

    private func _adopt(_ item: UITabBarItemAppearance) {
        item._onChange = { [weak self] in self?._didChange() }
    }

    /// `init(barAppearance:)` and `copy()`: the background, and the items' look when `other` is a tab bar
    /// appearance.
    override func _copyOwnFields(from other: UIBarAppearance) {
        super._copyOwnFields(from: other)
        guard let other = other as? UITabBarAppearance else { return }
        stackedLayoutAppearance = UITabBarItemAppearance(copying: other.stackedLayoutAppearance)
        inlineLayoutAppearance = UITabBarItemAppearance(copying: other.inlineLayoutAppearance)
        compactInlineLayoutAppearance = UITabBarItemAppearance(copying: other.compactInlineLayoutAppearance)
        stackedItemPositioning = other.stackedItemPositioning
        stackedItemSpacing = other.stackedItemSpacing
        stackedItemWidth = other.stackedItemWidth
        selectionIndicatorTintColor = other.selectionIndicatorTintColor
        selectionIndicatorImage = other.selectionIndicatorImage
    }

    /// The item appearance for a layout.
    func _itemAppearance(_ style: UITabBarItemAppearance.Style) -> UITabBarItemAppearance {
        switch style {
        case .stacked: stackedLayoutAppearance
        case .inline: inlineLayoutAppearance
        case .compactInline: compactInlineLayoutAppearance
        }
    }

    // MARK: @generated stubs begin UITabBarAppearance
    // MARK: @generated stubs end
}

/// The look of a tab bar's items in one layout, per state.
@preconcurrency @MainActor open class UITabBarItemAppearance: NSObject {
    private let _cfHeader = _cfSwiftObjectHeader
    private var _style: UITabBarItemAppearance.Style
    private var _normal = UITabBarItemStateAppearance()
    private var _selected = UITabBarItemStateAppearance()
    private var _disabled = UITabBarItemStateAppearance()
    private var _focused = UITabBarItemStateAppearance()

    public init(style: UITabBarItemAppearance.Style) {
        _style = style
        super.init()
        _adoptStates()
    }

    public override convenience init() { self.init(style: .stacked) }

    public required init(coder: NSCoder) {
        _style = .stacked
        super.init()
        _adoptStates()
    }

    convenience init(copying other: UITabBarItemAppearance) {
        self.init(style: other._style)
        _normal = UITabBarItemStateAppearance(copying: other._normal)
        _selected = UITabBarItemStateAppearance(copying: other._selected)
        _disabled = UITabBarItemStateAppearance(copying: other._disabled)
        _focused = UITabBarItemStateAppearance(copying: other._focused)
        _adoptStates()
    }

    open var normal: UITabBarItemStateAppearance { _normal }
    open var selected: UITabBarItemStateAppearance { _selected }
    open var disabled: UITabBarItemStateAppearance { _disabled }
    open var focused: UITabBarItemStateAppearance { _focused }

    /// Resets every state to the defaults for a layout style.
    open func configureWithDefault(for style: UITabBarItemAppearance.Style) {
        _style = style
        _normal = UITabBarItemStateAppearance()
        _selected = UITabBarItemStateAppearance()
        _disabled = UITabBarItemStateAppearance()
        _focused = UITabBarItemStateAppearance()
        _adoptStates()
        _onChange?()
    }

    var _onChange: (() -> Void)?

    private func _adoptStates() {
        for state in [_normal, _selected, _disabled, _focused] {
            state._onChange = { [weak self] in self?._onChange?() }
        }
    }

    // MARK: @generated stubs begin UITabBarItemAppearance
    // MARK: @generated stubs end
}

/// The look of a tab bar item in one state: title attributes and offset, icon color, and the badge.
@preconcurrency @MainActor open class UITabBarItemStateAppearance: NSObject {
    private let _cfHeader = _cfSwiftObjectHeader

    override init() { super.init() }

    convenience init(copying other: UITabBarItemStateAppearance) {
        self.init()
        titleTextAttributes = other.titleTextAttributes
        titlePositionAdjustment = other.titlePositionAdjustment
        iconColor = other.iconColor
        badgeBackgroundColor = other.badgeBackgroundColor
        badgeTextAttributes = other.badgeTextAttributes
        badgePositionAdjustment = other.badgePositionAdjustment
        badgeTitlePositionAdjustment = other.badgeTitlePositionAdjustment
    }

    open var titleTextAttributes: [NSAttributedString.Key: Any] = [:] { didSet { _onChange?() } }
    open var titlePositionAdjustment: UIOffset = .zero { didSet { _onChange?() } }
    open var iconColor: UIColor? { didSet { _onChange?() } }
    open var badgeBackgroundColor: UIColor? { didSet { _onChange?() } }
    open var badgeTextAttributes: [NSAttributedString.Key: Any] = [:] { didSet { _onChange?() } }
    open var badgePositionAdjustment: UIOffset = .zero { didSet { _onChange?() } }
    open var badgeTitlePositionAdjustment: UIOffset = .zero { didSet { _onChange?() } }

    var _onChange: (() -> Void)?

    // MARK: @generated stubs begin UITabBarItemStateAppearance
    // MARK: @generated stubs end
}
