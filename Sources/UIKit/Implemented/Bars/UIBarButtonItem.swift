import Foundation
import CoreGraphics
import UIKitFoundationShims
import UIKitPlatform
import Symbols
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import DeveloperToolsSupport

// MARK: - Bar items

@preconcurrency @MainActor open class UIBarItem: NSObject, UIAccessibilityIdentification, UIAppearance {
    public override init() { super.init() }
    public required init?(coder: NSCoder) {
        super.init()
        if _Appearance.isMakingProxy { _Appearance.madeWhileMakingProxy(self) }
    }

    // Setting what's already there changes nothing, so the bar doesn't rebuild its views for it.
    open var title: String? { didSet { if title != oldValue { _changed() } } }
    open var image: UIImage? { didSet { if image !== oldValue { _changed() } } }
    open var imageInsets: UIEdgeInsets = .zero { didSet { _changed() } }
    open var landscapeImagePhone: UIImage? { didSet { _changed() } }
    open var landscapeImagePhoneInsets: UIEdgeInsets = .zero { didSet { _changed() } }
    open var largeContentSizeImage: UIImage?
    open var largeContentSizeImageInsets: UIEdgeInsets = .zero
    open var isEnabled = true { didSet { if isEnabled != oldValue { _enabledChanged() } } }
    open var tag = 0
    open var accessibilityIdentifier: String? { didSet { _AccessibilityTree.setNeedsUpdate() } }

    // The informal accessibility protocol, which iOS gives every NSObject: a bar item isn't a UIResponder
    // here, so it gets the parts the view a bar shows for it reads (see `UIBarButtonItem._makeView()`).
    open var isAccessibilityElement = false
    open var accessibilityLabel: String? { didSet { _AccessibilityTree.setNeedsUpdate() } }
    open var accessibilityHint: String? { didSet { _AccessibilityTree.setNeedsUpdate() } }
    open var accessibilityValue: String? { didSet { _AccessibilityTree.setNeedsUpdate() } }
    open var accessibilityLanguage: String? { didSet { _AccessibilityTree.setNeedsUpdate() } }
    /// Nil until set: the bar's view then keeps its own traits (a button's).
    open var accessibilityTraits: UIAccessibilityTraits {
        get { _accessibilityTraits ?? .none }
        set { _accessibilityTraits = newValue; _AccessibilityTree.setNeedsUpdate() }
    }
    var _accessibilityTraits: UIAccessibilityTraits?

    private var _titleAttributes: [UInt: [NSAttributedString.Key: Any]] = [:]

    /// Attributes for the title in a state; states without their own use `.normal`'s, as on iOS.
    open func setTitleTextAttributes(_ attributes: [NSAttributedString.Key: Any]?, for state: UIControl.State) {
        _titleAttributes[state.rawValue] = attributes
        _changed()
    }

    open func titleTextAttributes(for state: UIControl.State) -> [NSAttributedString.Key: Any]? {
        _titleAttributes[state.rawValue]
    }

    /// Whether this item is an appearance proxy (its changes restyle nothing directly).
    var _isAppearanceProxy = false
    /// Appearance proxies (see BarItemExtras.swift): an item's look falls back to its class's proxies.
    public class func appearance() -> Self { _BarItemAppearance.proxy(for: self, trait: nil, containers: nil) }
    public class func appearance(for trait: UITraitCollection) -> Self { _BarItemAppearance.proxy(for: self, trait: trait, containers: nil) }
    public class func appearance(for trait: UITraitCollection, whenContainedInInstancesOf containerTypes: [any UIAppearanceContainer.Type]) -> Self {
        _BarItemAppearance.proxy(for: self, trait: trait, containers: containerTypes)
    }
    public class func appearance(whenContainedInInstancesOf containerTypes: [any UIAppearanceContainer.Type]) -> Self {
        _BarItemAppearance.proxy(for: self, trait: nil, containers: containerTypes)
    }

    /// Something that changes how the item looks changed.
    func _changed() {}
    func _enabledChanged() { _changed() }

    // MARK: @generated stubs begin UIBarItem
    // MARK: @generated stubs end
}

/// A bar that shows bar button items and redraws them when they change.
@MainActor protocol _BarItemHost: AnyObject {
    func _barItemDidChange(_ item: UIBarButtonItem)
}

@preconcurrency @MainActor open class UIBarButtonItem: UIBarItem, UISpringLoadedInteractionSupporting, UIPopoverPresentationControllerSourceItem {
    open var style: UIBarButtonItem.Style = .plain { didSet { if style != oldValue { _changed() } } }
    open weak var target: AnyObject?
    /// Targets made for Interface Builder actions (see InterfaceBuilder.swift), which only the item holds.
    var _retainedActionTargets: [AnyObject] = []
    open var action: Selector? { didSet { _updateMenuIsPrimary() } }
    open var primaryAction: UIAction? {
        didSet {
            _adoptPrimaryAction()
            _changed()
        }
    }

    /// As on iOS, the action's title and image become the item's. The initializers call it too: Swift doesn't
    /// run a property's observers when its own class's initializers set it.
    private func _adoptPrimaryAction() {
        guard let primaryAction else { return }
        if !primaryAction.title.isEmpty { title = primaryAction.title }
        if let image = primaryAction.image { self.image = image }
    }
    open var menu: UIMenu? { didSet { _changed() } }
    open var preferredMenuElementOrder: UIContextMenuConfiguration.ElementOrder = .automatic
    open var customView: UIView? { didSet { _changed() } }
    open var tintColor: UIColor? { didSet { if tintColor != oldValue { _changed() } } }
    /// For a fixed space, its width; for other items, a fixed width (0 sizes the item to its content).
    open var width: CGFloat = 0 { didSet { if width != oldValue { _changed() } } }
    open var possibleTitles: Set<String>? { didSet { _changed() } }
    open var isHidden = false { didSet { if isHidden != oldValue { _changed() } } }
    open var isSelected = false {
        didSet {
            guard isSelected != oldValue else { return }
            if let button = _view as? _BarButton, button._item === self { button.isSelected = isSelected } else { _changed() }
        }
    }
    open var changesSelectionAsPrimaryAction = false
    open var identifier: String?
    open var isSpringLoaded = false
    open var isSymbolAnimationEnabled = true
    open var hidesSharedBackground = false { didSet { _changed() } }
    open var sharesBackground = true { didSet { _changed() } }
    open var isPaddingRemoved = false { didSet { _changed() } }
    open var axisBehavior: UIBarButtonItem.AxisBehavior = .automatic
    open var visibilityPriority: UIBarButtonItemVisibilityPriority = .standard
    open var menuRepresentation: UIMenuElement?
    open internal(set) weak var buttonGroup: UIBarButtonItemGroup?

    var _systemItem: UIBarButtonItem.SystemItem?
    /// The bar showing the item, told when it changes.
    weak var _host: (any _BarItemHost)?
    /// The view a bar shows for the item, while it shows.
    weak var _view: UIView?

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    public convenience init(title: String?, style: UIBarButtonItem.Style, target: Any?, action: Selector?) {
        self.init()
        self.title = title
        self.style = style
        self.target = target as AnyObject?
        self.action = action
    }

    public convenience init(image: UIImage?, style: UIBarButtonItem.Style, target: Any?, action: Selector?) {
        self.init()
        self.image = image
        self.style = style
        self.target = target as AnyObject?
        self.action = action
    }

    public convenience init(image: UIImage?, landscapeImagePhone: UIImage?, style: UIBarButtonItem.Style, target: Any?, action: Selector?) {
        self.init(image: image, style: style, target: target, action: action)
        self.landscapeImagePhone = landscapeImagePhone
    }

    public convenience init(barButtonSystemItem systemItem: UIBarButtonItem.SystemItem, target: Any?, action: Selector?) {
        self.init()
        _setSystemItem(systemItem)
        self.target = target as AnyObject?
        self.action = action
    }

    public convenience init(systemItem: UIBarButtonItem.SystemItem, primaryAction: UIAction? = nil, menu: UIMenu? = nil) {
        self.init()
        self.primaryAction = primaryAction
        self.menu = menu
        // The system item's look wins over the action's title and image.
        _setSystemItem(systemItem)
    }

    public convenience init(title: String? = nil, image: UIImage? = nil, primaryAction: UIAction? = nil, menu: UIMenu? = nil) {
        self.init()
        self.primaryAction = primaryAction
        self.menu = menu
        _adoptPrimaryAction()
        if let title { self.title = title }
        if let image { self.image = image }
    }

    @preconcurrency @MainActor public convenience init(title: String?, image: UIImage?, target: AnyObject?, action: Selector?, menu: UIMenu? = nil) {
        self.init()
        self.title = title
        self.image = image
        self.target = target
        self.action = action
        self.menu = menu
    }

    public convenience init(customView: UIView) {
        self.init()
        self.customView = customView
    }

    @discardableResult open class func fixedSpace(_ width: CGFloat) -> Self {
        let item = self.init(coder: NSCoder())!
        item._setSystemItem(.fixedSpace)
        item.width = width
        return item
    }

    /// A fixed space of the system's default width.
    @discardableResult open class func fixedSpace() -> Self { fixedSpace(_BarLayout.defaultFixedSpace) }

    @discardableResult open class func flexibleSpace() -> Self {
        let item = self.init(coder: NSCoder())!
        item._setSystemItem(.flexibleSpace)
        return item
    }

    private func _setSystemItem(_ item: UIBarButtonItem.SystemItem) {
        _systemItem = item
        title = Self._title(for: item)
        if item == .done || item == .save { style = .prominent }
    }

    var _isFlexibleSpace: Bool { _systemItem == .flexibleSpace }
    var _isFixedSpace: Bool { _systemItem == .fixedSpace }
    var _isSpace: Bool { _isFlexibleSpace || _isFixedSpace }

    override func _changed() { _host?._barItemDidChange(self) }

    /// The button showing the item takes the new state as it is: an app may enable and disable an item on
    /// every keystroke, which mustn't rebuild the bar (or drop a touch on another of its buttons).
    override func _enabledChanged() {
        if let button = _view as? _BarButton, button._item === self { button.isEnabled = isEnabled } else { _changed() }
    }

    /// The text iOS shows for a system item: titles for the textual ones, and the spoken name for those
    /// drawn as glyphs (which accessibility reads; see `_spokenName(for:)`).
    private static func _title(for item: UIBarButtonItem.SystemItem) -> String? {
        switch item {
        case .done: return "Done"
        case .cancel: return "Cancel"
        case .edit: return "Edit"
        case .save: return "Save"
        default: return nil
        }
    }

    /// What a screen reader calls a system item drawn as a glyph.
    static func _spokenName(for item: UIBarButtonItem.SystemItem) -> String? {
        switch item {
        case .add: return "Add"
        case .close: return "Close"
        case .refresh: return "Refresh"
        case .play: return "Play"
        case .pause: return "Pause"
        case .stop: return "Stop"
        case .bookmarks: return "Bookmarks"
        case .camera: return "Camera"
        case .organize: return "Organize"
        case .rewind: return "Rewind"
        case .fastForward: return "Fast Forward"
        case .pageCurl: return "Page Curl"
        case .compose: return "Compose"
        case .reply: return "Reply"
        case .action: return "Share"
        case .search: return "Search"
        case .trash: return "Delete"
        case .undo: return "Undo"
        case .redo: return "Redo"
        case .writingTools: return "Writing Tools"
        default: return nil
        }
    }

    // MARK: The view a bar shows

    /// The view the navigation bar or toolbar shows for this item: its custom view, or a button. `appearance`
    /// is the bar's button appearance for the item's style, `style` the bar's in its theme, and `icon` the color of
    /// images where it isn't the style's.
    func _makeView(appearance: UIBarButtonItemAppearance? = nil, dark: Bool = false, traits: UITraitCollection = .current,
                   style barStyle: KeyPath<UITheme.Controls, UITheme.Controls.BarButtons> = \.navigationBar.buttons,
                   icon: UITheme.StyleColor? = nil) -> UIView {
        if let customView {
            // VoiceOver reads the item's label on a custom view that has none of its own, as on iOS.
            if customView.accessibilityLabelBlock == nil {
                customView.accessibilityLabelBlock = { [weak self, weak customView] in
                    (customView?._axStorage?.values["label"] as? String) ?? self?.accessibilityLabel
                }
            }
            _view = customView
            return customView
        }
        let button = _BarButton(type: .system)
        button._item = self
        let theme = traits.theme, barStyle = theme._control(barStyle), buttonStyle = theme._control(\.button)
        button._style = barStyle
        button._icon = icon ?? barStyle.icon
        // iOS 26's navigation bars show close and cancel as an x in a glass circle, and Material's show cancel as close.
        let inNavigationBar = barStyle == theme._control(\.navigationBar.buttons)
        let isGlass = inNavigationBar && theme._control(\.navigationBar).glass != nil
        let cancelIsClose = isGlass || inNavigationBar && theme._control(\.navigationBar).showsCancelAsClose
        let systemGlyph: UIImage? = _systemItem.flatMap { item in
            if isGlass, item == .close { return _BarGlyphs.image(for: .stop) }
            if cancelIsClose, item == .cancel {
                return buttonStyle.closeDisc == nil || isGlass ? _BarGlyphs.image(for: .stop) : _BarGlyphs.closeImage(dark: dark)
            }
            guard item == .close else { return _BarGlyphs.image(for: item) }
            return buttonStyle.closeDisc == nil ? _BarGlyphs.image(for: .stop) : _BarGlyphs.closeImage(dark: dark)
        }
        if let glyph = systemGlyph ?? image {
            button.setImage(glyph, for: .normal)
            button._isImageItem = true
            button.imageEdgeInsets = imageInsets
        } else {
            let font = (style == .prominent ? barStyle.prominentTitle : barStyle.title)._font
            let disabledColor = buttonStyle.palette?.plain.content.resolved(.disabled, with: traits) ?? .tertiaryLabel
            for state in [UIControl.State.normal, .highlighted, .disabled] {
                var attributes: [NSAttributedString.Key: Any] = [.font: font]
                if let appearance { attributes.merge(appearance._titleAttributes(for: state)) { _, new in new } }
                attributes.merge(_appearanceTitleAttributes(for: state)) { _, new in new }
                if let own = titleTextAttributes(for: .normal) { attributes.merge(own) { _, new in new } }
                if state != .normal, let own = titleTextAttributes(for: state) { attributes.merge(own) { _, new in new } }
                if state == .disabled, attributes[.foregroundColor] == nil {
                    attributes[.foregroundColor] = disabledColor
                }
                button.setAttributedTitle(NSAttributedString(string: title ?? "", attributes: attributes), for: state)
                if let background = _shownBackgroundImage(for: state) { button.setBackgroundImage(background, for: state) }
            }
            if let adjustment = _titlePositionAdjustment ?? _appearanceValue({ (proxy: UIBarButtonItem) in proxy._titlePositionAdjustment })
                ?? appearance.map({ $0.normal.titlePositionAdjustment }), adjustment != .zero {
                button.titleEdgeInsets = UIEdgeInsets(top: adjustment.vertical, left: adjustment.horizontal,
                                                      bottom: -adjustment.vertical, right: -adjustment.horizontal)
            }
            if let titles = possibleTitles, !titles.isEmpty {
                button._minimumContentWidth = titles.map { t in
                    NSAttributedString(string: t, attributes: [.font: font]).size().width.rounded(.up)
                }.max() ?? 0
            }
        }
        if let tint = tintColor ?? _appearanceTintColor {
            button.tintColor = tint
            button._hasItemTint = true
        }
        button._inGlass = isGlass
        button.isEnabled = isEnabled
        button.isSelected = isSelected
        if width > 0 { button._fixedWidth = width }
        // The button reads the item's accessibility values while it shows, so later changes reach it.
        let spoken = _systemItem.flatMap(Self._spokenName(for:))
        button.accessibilityLabelBlock = { [weak self, weak button] in
            if let label = self?.accessibilityLabel { return label }
            if let spoken { return spoken }
            if let title = button?.currentTitle, !title.isEmpty { return title }
            return self?.title
        }
        button.accessibilityHintBlock = { [weak self] in self?.accessibilityHint }
        button.accessibilityValueBlock = { [weak self] in self?.accessibilityValue }
        button.accessibilityLanguageBlock = { [weak self] in self?.accessibilityLanguage }
        button.accessibilityIdentifierBlock = { [weak self] in self?.accessibilityIdentifier }
        button.accessibilityTraitsBlock = { [weak self, weak button] in
            self?._accessibilityTraits ?? button?._axDefaultTraits ?? .button
        }
        button.addAction(UIAction { [weak self] _ in self?._fire() }, for: .touchUpInside)
        // The item's menu goes on its button (Interaction/UIContextMenuInteraction.swift): a tap shows it when
        // the item has no action of its own, else a long press does.
        if let menu {
            button.menu = menu
            button.preferredMenuElementOrder = preferredMenuElementOrder
            button.showsMenuAsPrimaryAction = primaryAction == nil && action == nil
        }
        _attachBadge(to: button)
        _view = button
        return button
    }

    /// The showing button's menu is its primary action only while the item has no action of its own.
    private func _updateMenuIsPrimary() {
        guard let button = _view as? UIButton, button.menu != nil else { return }
        button.showsMenuAsPrimaryAction = primaryAction == nil && action == nil
    }

    func _fire() {
        if changesSelectionAsPrimaryAction { isSelected.toggle() }
        if let primaryAction { primaryAction._perform(sender: self); return }
        if let action {
            UIApplication.shared.sendAction(action, to: target, from: self, for: nil)
            return
        }
        // An item with only a menu shows it (its button normally does on touch down, see `_makeView`; this is
        // for an accessibility activation, which sends no touches).
        if menu != nil, let button = _view as? UIButton { _ = button._presentMenuAsPrimaryAction() }
    }

    public func frame(in referenceView: UIView) -> CGRect? {
        guard let view = _view, view.window != nil, view.window === referenceView.window else { return nil }
        return view.convert(view.bounds, to: referenceView)
    }

    // MARK: Groups

    @discardableResult open func creatingFixedGroup() -> UIBarButtonItemGroup {
        UIBarButtonItemGroup.fixedGroup(items: [self])
    }

    @discardableResult open func creatingMovableGroup(customizationIdentifier: String) -> UIBarButtonItemGroup {
        UIBarButtonItemGroup.movableGroup(customizationIdentifier: customizationIdentifier, items: [self])
    }

    @preconcurrency @MainActor public func creatingOptionalGroup(customizationIdentifier: String, isInDefaultCustomization: Bool = true) -> UIBarButtonItemGroup {
        UIBarButtonItemGroup.optionalGroup(customizationIdentifier: customizationIdentifier,
                                           isInDefaultCustomization: isInDefaultCustomization, items: [self])
    }

    // MARK: Legacy appearance customization

    private var _backgroundImages: [UInt: UIImage] = [:]
    private var _styledBackgroundImages: [String: UIImage] = [:]
    private var _backButtonBackgroundImages: [UInt: UIImage] = [:]
    private var _titlePositionAdjustment: UIOffset?
    private var _backButtonTitlePositionAdjustment: UIOffset?
    private var _backgroundVerticalAdjustment: CGFloat = 0
    private var _backButtonBackgroundVerticalAdjustment: CGFloat = 0

    open func setBackgroundImage(_ backgroundImage: UIImage?, for state: UIControl.State, barMetrics: UIBarMetrics) {
        _backgroundImages[state.rawValue] = backgroundImage
        _changed()
    }

    @discardableResult open func backgroundImage(for state: UIControl.State, barMetrics: UIBarMetrics) -> UIImage? {
        _backgroundImages[state.rawValue]
    }

    open func setBackgroundImage(_ backgroundImage: UIImage?, for state: UIControl.State, style: UIBarButtonItem.Style, barMetrics: UIBarMetrics) {
        _styledBackgroundImages["\(state.rawValue)/\(style.rawValue)"] = backgroundImage
        if style == self.style, !_isAppearanceProxy { setBackgroundImage(backgroundImage, for: state, barMetrics: barMetrics) }
    }

    @discardableResult open func backgroundImage(for state: UIControl.State, style: UIBarButtonItem.Style, barMetrics: UIBarMetrics) -> UIImage? {
        _styledBackgroundImages["\(state.rawValue)/\(style.rawValue)"]
    }

    /// The item's own background image, else its proxies': one for its style, or for any.
    private func _shownBackgroundImage(for state: UIControl.State) -> UIImage? {
        if let own = _backgroundImages[state.rawValue] { return own }
        let styled = "\(state.rawValue)/\(style.rawValue)"
        return _appearanceValue { (proxy: UIBarButtonItem) in proxy._styledBackgroundImages[styled] ?? proxy._backgroundImages[state.rawValue] }
    }

    open func setBackgroundVerticalPositionAdjustment(_ adjustment: CGFloat, for barMetrics: UIBarMetrics) { _backgroundVerticalAdjustment = adjustment }
    @discardableResult open func backgroundVerticalPositionAdjustment(for barMetrics: UIBarMetrics) -> CGFloat { _backgroundVerticalAdjustment }

    open func setTitlePositionAdjustment(_ adjustment: UIOffset, for barMetrics: UIBarMetrics) {
        _titlePositionAdjustment = adjustment
        _changed()
    }
    @discardableResult open func titlePositionAdjustment(for barMetrics: UIBarMetrics) -> UIOffset { _titlePositionAdjustment ?? .zero }

    open func setBackButtonBackgroundImage(_ backgroundImage: UIImage?, for state: UIControl.State, barMetrics: UIBarMetrics) {
        _backButtonBackgroundImages[state.rawValue] = backgroundImage
    }
    @discardableResult open func backButtonBackgroundImage(for state: UIControl.State, barMetrics: UIBarMetrics) -> UIImage? {
        _backButtonBackgroundImages[state.rawValue]
    }
    open func setBackButtonTitlePositionAdjustment(_ adjustment: UIOffset, for barMetrics: UIBarMetrics) { _backButtonTitlePositionAdjustment = adjustment }
    @discardableResult open func backButtonTitlePositionAdjustment(for barMetrics: UIBarMetrics) -> UIOffset { _backButtonTitlePositionAdjustment ?? .zero }

    /// The item's, else its proxies', for the back button `bar` shows for it.
    func _shownBackButtonTitleAdjustment(in bar: UIView) -> UIOffset? {
        _backButtonTitlePositionAdjustment ?? _appearanceValue(in: bar) { (proxy: UIBarButtonItem) in proxy._backButtonTitlePositionAdjustment }
    }
    func _shownBackButtonBackgroundImage(for state: UIControl.State, in bar: UIView) -> UIImage? {
        _backButtonBackgroundImages[state.rawValue]
            ?? _appearanceValue(in: bar) { (proxy: UIBarButtonItem) in proxy._backButtonBackgroundImages[state.rawValue] }
    }
    open func setBackButtonBackgroundVerticalPositionAdjustment(_ adjustment: CGFloat, for barMetrics: UIBarMetrics) {
        _backButtonBackgroundVerticalAdjustment = adjustment
    }
    @discardableResult open func backButtonBackgroundVerticalPositionAdjustment(for barMetrics: UIBarMetrics) -> CGFloat {
        _backButtonBackgroundVerticalAdjustment
    }

    // MARK: Badges and symbol effects (iOS 26)

    /// A badge drawn at the item's top trailing corner: a count, a short string, or a dot.
    @preconcurrency @MainActor public var badge: UIBarButtonItem.Badge? { didSet { if badge != oldValue { _badgeDidChange() } } }

    /// Symbol effects don't animate on Android (see docs/uikit/limits.md): adding or removing one changes nothing.
    @preconcurrency @MainActor public func addSymbolEffect(_ effect: some DiscreteSymbolEffect & IndefiniteSymbolEffect & SymbolEffect, options: SymbolEffectOptions = .default, animated: Bool = true) {}
    @preconcurrency @MainActor public func addSymbolEffect(_ effect: some DiscreteSymbolEffect & SymbolEffect, options: SymbolEffectOptions = .default, animated: Bool = true) {}
    @preconcurrency @MainActor public func addSymbolEffect(_ effect: some IndefiniteSymbolEffect & SymbolEffect, options: SymbolEffectOptions = .default, animated: Bool = true) {}
    @preconcurrency @MainActor public func removeAllSymbolEffects(options: SymbolEffectOptions = .default, animated: Bool = true) {}
    @preconcurrency @MainActor public func removeSymbolEffect(ofType effect: some DiscreteSymbolEffect & IndefiniteSymbolEffect & SymbolEffect, options: SymbolEffectOptions = .default, animated: Bool = true) {}
    @preconcurrency @MainActor public func removeSymbolEffect(ofType effect: some DiscreteSymbolEffect & SymbolEffect, options: SymbolEffectOptions = .default, animated: Bool = true) {}
    @preconcurrency @MainActor public func removeSymbolEffect(ofType effect: some IndefiniteSymbolEffect & SymbolEffect, options: SymbolEffectOptions = .default, animated: Bool = true) {}
    /// Sets the image at once, without the content transition.
    @preconcurrency @MainActor public func setSymbolImage(_ image: UIImage, contentTransition: some ContentTransitionSymbolEffect & SymbolEffect, options: SymbolEffectOptions = .default) {
        self.image = image
    }

    // MARK: @generated stubs begin UIBarButtonItem
    // MARK: @generated stubs end
}

extension UIBarButtonItem.Style {
    /// `.done` was renamed `.prominent` in iOS 26; both exist.
    public static var done: UIBarButtonItem.Style { .prominent }
}

/// The button a bar shows for a bar button item.
final class _BarButton: UIButton {
    weak var _item: UIBarButtonItem?
    /// Whether it shows an image or glyph rather than a title.
    var _isImageItem = false
    /// The bar's style, and the color of an image without a tint of the app's.
    var _style = UITheme.iOS._control(\.navigationBar.buttons)
    var _icon = UITheme.StyleColor.tint
    /// Whether it's in a navigation bar whose buttons are glass (iOS 26), and whether the item has a tint of its own.
    var _inGlass = false
    var _hasItemTint = false
    /// The item's `width`, when set.
    var _fixedWidth: CGFloat?
    /// The widest of the item's `possibleTitles`.
    var _minimumContentWidth: CGFloat = 0

    /// The visible content's width; the button's frame adds `_BarLayout.padding(for:)` on each side for touches.
    var _contentWidth: CGFloat {
        if let _fixedWidth { return _fixedWidth }
        let natural = sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: 44)).width
        return max(natural, _minimumContentWidth)
    }
    /// The item's badge, drawn over the button's top trailing corner (see BarItemExtras.swift).
    var _badgeView: _BarBadgeView?

    override func layoutSubviews() {
        super.layoutSubviews()
        _layoutBadge()
        // A capsule as high as Material's small buttons, which is a circle around an icon.
        if let _stateLayer, currentBackgroundImage == nil {
            let height = min(bounds.height, traitCollection.theme._control(\.button).medium.height)
            let width = _isImageItem ? max(height, bounds.width - 2 * _style.imagePadding + 16) : bounds.width
            _stateLayer.layout(CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height), cornerRadius: height / 2)
        }
    }

    override func _imageTintColor(for state: UIControl.State) -> UIColor { titleColor(for: state) ?? tintColor }

    /// Images have the theme's color, unless the app sets a tint on the item, the bar or what it's in. Selected ones have the tint.
    /// In glass, images and titles have the label color unless the item itself has a tint: iOS 26 ignores the bar's
    /// tint there (measured on an iOS 27 simulator).
    override func _defaultTitleColor(for state: UIControl.State) -> UIColor? {
        if _inGlass, !_hasItemTint, _item?.style != .prominent, state.isDisjoint(with: [.disabled, .selected]) {
            return (_icon == .tint ? UITheme.StyleColor(\.label) : _icon).resolved(with: traitCollection)
        }
        guard _isImageItem, _icon != .tint, tintColor === UIColor.tintColor, state.isDisjoint(with: [.disabled, .selected]) else {
            return super._defaultTitleColor(for: state)
        }
        return _icon.resolved(with: traitCollection)
    }
}

// MARK: - Groups

@preconcurrency @MainActor open class UIBarButtonItemGroup: NSObject {
    public init(barButtonItems: [UIBarButtonItem], representativeItem: UIBarButtonItem?) {
        self.barButtonItems = barButtonItems
        self.representativeItem = representativeItem
        super.init()
        for item in barButtonItems { item.buttonGroup = self }
    }

    public required init?(coder: NSCoder) {
        barButtonItems = []
        super.init()
    }

    public override init() {
        barButtonItems = []
        super.init()
    }

    open var barButtonItems: [UIBarButtonItem] {
        didSet {
            for item in oldValue where item.buttonGroup === self { item.buttonGroup = nil }
            for item in barButtonItems { item.buttonGroup = self }
            _changed?()
        }
    }
    open var representativeItem: UIBarButtonItem?
    open var isHidden = false { didSet { _changed?() } }
    open var alwaysAvailable = false
    open var menuRepresentation: UIMenuElement?
    /// Groups show their items: there's no overflow that would collapse them into the representative item.
    open var isDisplayingRepresentativeItem: Bool { false }
    var _customizationIdentifier: String?
    /// Called when the items or visibility change, by the navigation item showing the group.
    var _changed: (() -> Void)?

    @preconcurrency @MainActor public class func fixedGroup(representativeItem: UIBarButtonItem? = nil, items: [UIBarButtonItem]) -> UIBarButtonItemGroup {
        UIBarButtonItemGroup(barButtonItems: items, representativeItem: representativeItem)
    }

    @preconcurrency @MainActor public class func movableGroup(customizationIdentifier: String, representativeItem: UIBarButtonItem? = nil, items: [UIBarButtonItem]) -> UIBarButtonItemGroup {
        let group = UIBarButtonItemGroup(barButtonItems: items, representativeItem: representativeItem)
        group._customizationIdentifier = customizationIdentifier
        return group
    }

    @preconcurrency @MainActor public class func optionalGroup(customizationIdentifier: String, isInDefaultCustomization: Bool = true, representativeItem: UIBarButtonItem? = nil, items: [UIBarButtonItem]) -> UIBarButtonItemGroup {
        let group = movableGroup(customizationIdentifier: customizationIdentifier, representativeItem: representativeItem, items: items)
        group.isHidden = !isInDefaultCustomization
        return group
    }

    /// A group holding just a fixed space.
    @discardableResult open class func fixedSpace() -> UIBarButtonItemGroup {
        UIBarButtonItemGroup(barButtonItems: [.fixedSpace()], representativeItem: nil)
    }

    // MARK: @generated stubs begin UIBarButtonItemGroup
    // MARK: @generated stubs end
}

// MARK: - Laying out a row of items

/// How navigation bars and toolbars place bar button items, with the theme's metrics.
@MainActor enum _BarLayout {
    /// The bar's margin to the first and last items' visible content.
    static func margin(width: CGFloat, _ style: UITheme.Controls.BarButtons) -> CGFloat { width >= 400 ? style.wideMargin : style.margin }
    static let defaultFixedSpace: CGFloat = 8

    /// Extra touch area on each side of a button's visible content.
    static func padding(for view: UIView) -> CGFloat {
        guard let button = view as? _BarButton else { return 0 }
        return button._isImageItem ? button._style.imagePadding : button._style.titlePadding
    }

    /// The width of a view's visible content.
    static func contentWidth(of view: UIView, height: CGFloat) -> CGFloat {
        if let button = view as? _BarButton { return button._contentWidth }
        return fittingSize(of: view, height: height).width
    }

    /// A custom view's size: its frame's, else what it says fits.
    static func fittingSize(of view: UIView, height: CGFloat) -> CGSize {
        if view.bounds.size != .zero && view.translatesAutoresizingMaskIntoConstraints { return view.bounds.size }
        if !view.translatesAutoresizingMaskIntoConstraints {
            let s = view.systemLayoutSizeFitting(CGSize(width: 0, height: height))
            if s.width > 0 { return CGSize(width: s.width, height: min(s.height > 0 ? s.height : height, height)) }
        }
        let intrinsic = view.intrinsicContentSize
        if intrinsic.width > 0 { return CGSize(width: intrinsic.width, height: intrinsic.height > 0 ? min(intrinsic.height, height) : height) }
        let s = view.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: height))
        if s.width <= 0, !view.subviews.isEmpty {
            // A view without a frame whose content is laid out by constraints is as big as they make it, as on iOS.
            let fitted = view.systemLayoutSizeFitting(CGSize(width: 0, height: height))
            if fitted.width > 0 { return CGSize(width: fitted.width, height: min(fitted.height > 0 ? fitted.height : height, height)) }
        }
        return CGSize(width: s.width, height: s.height > 0 ? min(s.height, height) : height)
    }

    /// Places a view whose visible content starts at `x` (or ends there, going leftwards) in a row of
    /// `height` at `y`. Returns the content's far edge.
    static func place(_ view: UIView, at x: CGFloat, leftwards: Bool, y: CGFloat, height: CGFloat) -> CGFloat {
        let width = contentWidth(of: view, height: height)
        let pad = padding(for: view)
        let h: CGFloat = view is _BarButton ? height : fittingSize(of: view, height: height).height
        let start = leftwards ? x - width : x
        view.frame = CGRect(x: start - pad, y: y + (height - h) / 2, width: width + 2 * pad, height: h)
        return leftwards ? start : start + width
    }
}
