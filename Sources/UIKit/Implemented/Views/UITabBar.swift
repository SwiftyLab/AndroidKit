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

// MARK: - Tab bar item

/// A tab's title, image, selected image and badge. Images are templates (tinted by the bar) unless they're
/// `.alwaysOriginal`, as on iOS.
@preconcurrency @MainActor open class UITabBarItem: UIBarItem, UISpringLoadedInteractionSupporting, UIPopoverPresentationControllerSourceItem {
    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    public convenience init(title: String?, image: UIImage?, tag: Int) {
        self.init()
        self.title = title
        self.image = image
        self.tag = tag
    }

    public convenience init(title: String?, image: UIImage?, selectedImage: UIImage?) {
        self.init()
        self.title = title
        self.image = image
        self.selectedImage = selectedImage
    }

    /// A system item: its title and glyph can't be changed, as on iOS.
    public convenience init(tabBarSystemItem systemItem: UITabBarItem.SystemItem, tag: Int) {
        self.init()
        _systemItem = systemItem
        super.title = _TabBarGlyphs.title(for: systemItem)
        super.image = _TabBarGlyphs.image(for: systemItem)
        self.tag = tag
    }

    private(set) var _systemItem: UITabBarItem.SystemItem?

    open override var title: String? {
        get { super.title }
        set { if _systemItem == nil { super.title = newValue } }
    }

    open override var image: UIImage? {
        get { super.image }
        set { if _systemItem == nil { super.image = newValue } }
    }

    open var selectedImage: UIImage? { didSet { _changed() } }
    /// Moves and resizes the image in its place, as on iOS (image-only tabs push it down with these).
    open override var imageInsets: UIEdgeInsets { didSet { _changed() } }

    // The compact (phone held sideways) image and the large content size image, which `UIBarItem` leaves
    // unimplemented: the bar shows the compact one in its compact inline layout.
    private var _landscapeImagePhone: UIImage?
    private var _landscapeImagePhoneInsets: UIEdgeInsets = .zero
    private var _largeContentSizeImage: UIImage?
    private var _largeContentSizeImageInsets: UIEdgeInsets = .zero
    open override var landscapeImagePhone: UIImage? {
        get { _landscapeImagePhone }
        set { _landscapeImagePhone = newValue; _changed() }
    }
    open override var landscapeImagePhoneInsets: UIEdgeInsets {
        get { _landscapeImagePhoneInsets }
        set { _landscapeImagePhoneInsets = newValue; _changed() }
    }
    open override var largeContentSizeImage: UIImage? {
        get { _largeContentSizeImage }
        set { _largeContentSizeImage = newValue }
    }
    open override var largeContentSizeImageInsets: UIEdgeInsets {
        get { _largeContentSizeImageInsets }
        set { _largeContentSizeImageInsets = newValue }
    }
    open var badgeValue: String? { didSet { _changed() } }
    open var badgeColor: UIColor? { didSet { _changed() } }
    open var titlePositionAdjustment: UIOffset {
        get { _ownTitlePositionAdjustment ?? .zero }
        set { _ownTitlePositionAdjustment = newValue; _changed() }
    }
    private(set) var _ownTitlePositionAdjustment: UIOffset?
    private var _standardAppearance: UITabBarAppearance?
    private var _scrollEdgeAppearance: UITabBarAppearance?
    /// Copied when set, as on iOS; changes to the item's copy reach the bar.
    open var standardAppearance: UITabBarAppearance? {
        get { _standardAppearance }
        set { _standardAppearance = _adopted(newValue); _changed() }
    }
    open var scrollEdgeAppearance: UITabBarAppearance? {
        get { _scrollEdgeAppearance }
        set { _scrollEdgeAppearance = _adopted(newValue); _changed() }
    }
    private func _adopted(_ appearance: UITabBarAppearance?) -> UITabBarAppearance? {
        guard let appearance else { return nil }
        let copy = UITabBarAppearance(barAppearance: appearance)
        copy._onChange = { [weak self] in self?._changed() }
        return copy
    }
    open var isSpringLoaded = false

    private var _badgeTextAttributes: [UInt: [NSAttributedString.Key: Any]] = [:]
    open func setBadgeTextAttributes(_ textAttributes: [NSAttributedString.Key: Any]?, for state: UIControl.State) {
        _badgeTextAttributes[state.rawValue] = textAttributes
        _changed()
    }
    @discardableResult open func badgeTextAttributes(for state: UIControl.State) -> [NSAttributedString.Key: Any]? {
        _badgeTextAttributes[state.rawValue]
    }

    private var _titleTextAttributes: [UInt: [NSAttributedString.Key: Any]] = [:]
    open override func setTitleTextAttributes(_ attributes: [NSAttributedString.Key: Any]?, for state: UIControl.State) {
        _titleTextAttributes[state.rawValue] = attributes
        _changed()
    }
    @discardableResult open override func titleTextAttributes(for state: UIControl.State) -> [NSAttributedString.Key: Any]? {
        _titleTextAttributes[state.rawValue]
    }

    /// The item's frame in a view's coordinates, while a tab bar shows it.
    public func frame(in referenceView: UIView) -> CGRect? {
        guard let button = _button, button.window != nil else { return nil }
        return button.convert(button.bounds, to: referenceView)
    }

    /// The tab bar showing the item and its button there.
    weak var _bar: UITabBar?
    weak var _button: _TabBarButton?

    override func _changed() {
        _bar?._itemDidChange(self)
    }

    // MARK: @generated stubs begin UITabBarItem
    // MARK: @generated stubs end
}

// MARK: - Tab bar

/// A tab bar in the theme's measurements and colors (`UITheme.Controls.TabBar`), which are iOS's or those of Material's
/// navigation bar: items with an image above a title (stacked), or beside it on wide or short screens
/// (inline), badges, and the standard and scroll edge appearances. A tab bar controller lays it out over
/// the bottom of the screen; on its own it draws its items at its top.
@preconcurrency @MainActor open class UITabBar: UIView, UISpringLoadedInteractionSupporting {
    public override init(frame: CGRect) {
        super.init(frame: frame)
        _barSetup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _barSetup()
    }

    private let _backgroundView = UIView()
    private let _backgroundImageView = UIImageView()
    private let _shadowView = UIImageView()
    private let _selectionIndicatorView = UIImageView()
    /// The floating capsule and the lens behind the selected item, in themes whose bar floats (iOS 26's).
    private let _platterView = _GlassCapsuleView()
    private let _lensView = UIView()
    private var _buttons: [_TabBarButton] = []

    private func _barSetup() {
        accessibilityTraits = .tabBar
        _backgroundImageView.isHidden = true
        _platterView.isHidden = true
        _lensView.isHidden = true
        _lensView.layer.cornerCurve = .continuous
        for v in [_backgroundView, _backgroundImageView, _shadowView, _platterView, _lensView, _selectionIndicatorView] as [UIView] {
            v.isUserInteractionEnabled = false
            addSubview(v)
        }
        _selectionIndicatorView.isHidden = true
        _adoptAppearance(_standardAppearance)
        _applyBackground()
    }

    open weak var delegate: (any UITabBarDelegate)?

    /// Apps hide the bar directly too (`tabBarController?.tabBar.isHidden = true`): its controller then gives
    /// the content the bar's space.
    open override var isHidden: Bool {
        didSet { if isHidden != oldValue { superview?.setNeedsLayout() } }
    }

    // MARK: Items

    private var _items: [UITabBarItem]?
    open var items: [UITabBarItem]? {
        get { _items }
        set { setItems(newValue, animated: false) }
    }

    open func setItems(_ items: [UITabBarItem]?, animated: Bool) {
        for item in _items ?? [] where item._bar === self { item._bar = nil; item._button = nil }
        _items = items
        if let selected = _selectedItem, !(items ?? []).contains(where: { $0 === selected }) { _selectedItem = nil }
        _rebuildButtons()
        if animated {
            for b in _buttons { b.alpha = 0 }
            UIView.animate(withDuration: 0.25, delay: 0, options: [.allowUserInteraction]) { for b in self._buttons { b.alpha = 1 } }
        }
    }

    private weak var _selectedItem: UITabBarItem?
    /// Setting it doesn't tell the delegate, as on iOS.
    open var selectedItem: UITabBarItem? {
        get { _selectedItem }
        set {
            guard let newValue else { _select(nil); return }
            guard (_items ?? []).contains(where: { $0 === newValue }) else { return }
            _select(newValue)
        }
    }

    /// Selects an item; the bar's background follows when the old or new item has its own appearance.
    private func _select(_ item: UITabBarItem?) {
        let old = _selectedItem
        _selectedItem = item
        let own = [old, item].contains { $0?._shownStandardAppearance != nil || $0?._shownScrollEdgeAppearance != nil }
        if own, old !== item { _applyBackground() }
        _refreshButtons()
    }

    /// A tap on an item's button.
    func _buttonTapped(_ button: _TabBarButton) {
        guard let item = button.item, item.isEnabled else { return }
        _select(item)
        delegate?.tabBar(self, didSelect: item)
    }

    private func _rebuildButtons() {
        for b in _buttons { b.removeFromSuperview() }
        _buttons = (_items ?? []).map { item in
            let b = _TabBarButton(item: item, bar: self)
            item._bar = self
            item._button = b
            addSubview(b)
            return b
        }
        _refreshButtons()
        setNeedsLayout()
    }

    func _itemDidChange(_ item: UITabBarItem) {
        // The selected item's own appearance, if it has one, is the bar's.
        if item === _selectedItem { _applyBackground() }
        _refreshButtons()
        setNeedsLayout()
    }

    private func _refreshButtons() {
        let appearance = _effectiveAppearance
        let style = _layoutStyle
        for b in _buttons {
            b.isSelected = b.item === _selectedItem
            b.isEnabled = b.item?.isEnabled ?? false
            b.refresh(appearance: appearance._itemAppearance(style), style: style)
        }
        _updateSelectionIndicator()
        setNeedsLayout()
    }

    // MARK: Appearance

    private var _standardAppearance = UITabBarAppearance()
    open var standardAppearance: UITabBarAppearance {
        get { _standardAppearance }
        set {
            // Copied, as on iOS (the property is `@NSCopying`): one appearance object can go to several bars
            // and to both properties, and later changes to it don't reach the bar; changes to the bar's own
            // copy (`tabBar.standardAppearance.backgroundColor = ...`) do.
            _standardAppearance = UITabBarAppearance(barAppearance: newValue)
            _adoptAppearance(_standardAppearance)
            _appearanceChanged()
            _appearanceDidSet(.tabBarStandard, \UITabBar.standardAppearance)
        }
    }

    private var _scrollEdgeAppearance: UITabBarAppearance?
    open var scrollEdgeAppearance: UITabBarAppearance? {
        get { _scrollEdgeAppearance }
        set {
            _scrollEdgeAppearance = newValue.map { UITabBarAppearance(barAppearance: $0) }
            if let _scrollEdgeAppearance { _adoptAppearance(_scrollEdgeAppearance) }
            _appearanceChanged()
            _appearanceDidSet(.tabBarScrollEdge, \UITabBar.scrollEdgeAppearance)
        }
    }

    private func _adoptAppearance(_ appearance: UITabBarAppearance) {
        appearance._onChange = { [weak self] in self?._appearanceChanged() }
    }

    /// Whether the content the bar covers is scrolled to its bottom edge, where the scroll edge appearance
    /// applies. A tab bar controller keeps it current; a bar on its own shows the standard appearance.
    var _atScrollEdge = false {
        didSet { if _atScrollEdge != oldValue { _appearanceChanged() } }
    }

    open var barStyle: UIBarStyle = .default { didSet { _appearanceChanged(); _appearanceDidSet(.tabBarStyle, \UITabBar.barStyle) } }
    open var isTranslucent = true { didSet { _appearanceChanged() } }
    open var barTintColor: UIColor? { didSet { _appearanceChanged(); _appearanceDidSet(.tabBarTint, \UITabBar.barTintColor) } }
    open var backgroundImage: UIImage? { didSet { _appearanceChanged(); _appearanceDidSet(.tabBarBackgroundImage, \UITabBar.backgroundImage) } }
    open var shadowImage: UIImage? { didSet { _appearanceChanged(); _appearanceDidSet(.tabBarShadowImage, \UITabBar.shadowImage) } }
    open var selectionIndicatorImage: UIImage? {
        didSet {
            _appearanceChanged()
            _appearanceDidSet(.tabBarSelectionIndicatorImage, \UITabBar.selectionIndicatorImage)
        }
    }
    open var unselectedItemTintColor: UIColor? {
        didSet {
            _refreshButtons()
            _appearanceDidSet(.tabBarUnselectedTint, \UITabBar.unselectedItemTintColor)
        }
    }
    open var selectedImageTintColor: UIColor? {
        get { _selectedImageTintColor }
        set { _selectedImageTintColor = newValue; _refreshButtons(); _appearanceDidSet(.tabBarSelectedImageTint, \UITabBar.selectedImageTintColor) }
    }
    private var _selectedImageTintColor: UIColor?

    open var itemPositioning: UITabBar.ItemPositioning = .automatic {
        didSet {
            setNeedsLayout()
            _appearanceDidSet(.tabBarItemPositioning, \UITabBar.itemPositioning)
        }
    }
    open var itemWidth: CGFloat = 0 { didSet { setNeedsLayout(); _appearanceDidSet(.tabBarItemWidth, \UITabBar.itemWidth) } }
    open var itemSpacing: CGFloat = 0 { didSet { setNeedsLayout(); _appearanceDidSet(.tabBarItemSpacing, \UITabBar.itemSpacing) } }
    open var isSpringLoaded = false

    /// Customizing (rearranging items in a sheet) isn't supported: the sheet never shows.
    open var isCustomizing: Bool { false }
    open func beginCustomizingItems(_ items: [UITabBarItem]) {}
    @discardableResult open func endCustomizing(animated: Bool) -> Bool { true }

    open override func tintColorDidChange() {
        super.tintColorDidChange()
        _refreshButtons()
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        // The items' proxies and the theme depend on what the bar is in.
        if window != nil, _BarItemAppearance.isUsed || _shownTheme != traitCollection.theme { _appearanceChanged() }
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _appearanceChanged()
        // Another theme has another height, which the bar's controller gives it.
        invalidateIntrinsicContentSize()
        superview?.setNeedsLayout()
    }

    /// The theme the bar was last styled in.
    private var _shownTheme: UITheme?

    private func _appearanceChanged() {
        _shownTheme = traitCollection.theme
        _applyBackground()
        _refreshButtons()
    }

    /// The appearance in effect: the selected item's own, else the bar's, with the legacy properties
    /// (`barTintColor`, `isTranslucent`, images) applied; at the scroll edge, the scroll edge appearance, or
    /// else the same, with a transparent background where the theme has it so, as on iOS 15 and later.
    var _effectiveAppearance: UITabBarAppearance {
        let item = _selectedItem
        if _atScrollEdge {
            if let edge = item?._shownScrollEdgeAppearance ?? scrollEdgeAppearance { return edge }
        }
        let itemStandard = item?._shownStandardAppearance
        let standard = UITabBarAppearance(barAppearance: itemStandard ?? _standardAppearance)
        if itemStandard == nil {
            if barStyle == .black { standard.overrideUserInterfaceStyle = .dark }
            if let barTintColor {
                standard.backgroundColor = barTintColor
                if !isTranslucent { standard.configureOpaque(color: barTintColor) }
            } else if !isTranslucent {
                standard.configureOpaque(color: barStyle == .black ? .black : .systemBackground)
            }
            if let backgroundImage { standard.backgroundImage = backgroundImage }
            if let shadowImage { standard.shadowImage = shadowImage }
            if let selectionIndicatorImage { standard.selectionIndicatorImage = selectionIndicatorImage }
        }
        if _atScrollEdge, _style.background.isClearAtScrollEdge { standard.configureWithTransparentBackgroundKeepingItems() }
        return standard
    }

    /// The traits the bar's colors resolve with: the appearance's style override, if any.
    private func _resolvingTraits(_ appearance: UIBarAppearance) -> UITraitCollection {
        guard appearance.overrideUserInterfaceStyle != .unspecified else { return traitCollection }
        return UITraitCollection(traitsFrom: [traitCollection, UITraitCollection(userInterfaceStyle: appearance.overrideUserInterfaceStyle)])
    }

    private func _applyBackground() {
        let appearance = _effectiveAppearance
        let traits = _resolvingTraits(appearance)
        if let floating = _floating {
            // The capsule is the background: glass, or a color the app gives the appearance. The bar around it is clear.
            _platterView.isHidden = false
            _platterView.apply(fill: floating.background, outline: floating.outline, shadow: floating.shadow)
            _platterView._fill = appearance.backgroundColor?.resolvedColor(with: traits)
            _lensView.backgroundColor = floating.selection.dynamic
            _backgroundView.backgroundColor = nil
            _backgroundImageView.isHidden = true
            _shadowView.isHidden = true
            _updateSelectionIndicator()
            setNeedsLayout()
            return
        }
        _platterView.isHidden = true
        _lensView.isHidden = true
        var colors: [UIColor] = []
        if appearance._hasMaterial { colors.append(appearance._materialColor) }
        if let color = appearance.backgroundColor { colors.append(color) }
        // A color over the material: drawn as the color, which keeps the material's translucency if it has none.
        let resolved = colors.last?.resolvedColor(with: traits)
        _backgroundView.backgroundColor = resolved
        _backgroundImageView.image = appearance.backgroundImage
        _backgroundImageView.isHidden = appearance.backgroundImage == nil
        _backgroundImageView.contentMode = appearance.backgroundImageContentMode
        if let shadowImage = appearance.shadowImage {
            _shadowView.image = shadowImage
            _shadowView.backgroundColor = nil
            _shadowView.isHidden = false
        } else {
            _shadowView.image = nil
            _shadowView.backgroundColor = appearance.shadowColor?.resolvedColor(with: traits)
            _shadowView.isHidden = appearance.shadowColor == nil
        }
        _updateSelectionIndicator()
        setNeedsLayout()
    }

    private func _updateSelectionIndicator() {
        let appearance = _effectiveAppearance
        _selectionIndicatorView.image = appearance.selectionIndicatorImage
        _selectionIndicatorView.tintColor = appearance.selectionIndicatorTintColor
        _selectionIndicatorView.isHidden = appearance.selectionIndicatorImage == nil || _selectedItem == nil
        _lensView.isHidden = _floating == nil || _selectedItem == nil || appearance.selectionIndicatorImage != nil
    }

    // MARK: Layout

    /// iOS's item layouts: stacked on phones held upright, compact inline on phones held sideways
    /// (compact height), inline when wide (regular width).
    var _layoutStyle: UITabBarItemAppearance.Style {
        let traits = traitCollection
        if traits.verticalSizeClass == .compact { return .compactInline }
        if traits.horizontalSizeClass == .regular { return .inline }
        return .stacked
    }

    var _style: UITheme.Controls.TabBar { traitCollection.theme._control(\.tabBar) }

    /// The theme's floating capsule, where the items are stacked.
    var _floating: UITheme.Controls.FloatingTabBar? { _layoutStyle == .stacked ? _style.floating : nil }

    /// The height of the bar's items, without the safe area below them.
    var _contentHeight: CGFloat {
        switch _layoutStyle {
        case .stacked: _style.height
        case .inline: _style.inlineHeight
        case .compactInline: _style.compactHeight
        }
    }

    /// The height above a safe area of `safeBottom`: a floating capsule's, with its margin below it, where that's more.
    func _contentHeight(safeBottom: CGFloat) -> CGFloat {
        guard let floating = _floating else { return _contentHeight }
        return max(_contentHeight, floating.height + floating.margin - safeBottom)
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        CGSize(width: size.width, height: _contentHeight(safeBottom: safeAreaInsets.bottom) + safeAreaInsets.bottom)
    }

    open override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: _contentHeight(safeBottom: safeAreaInsets.bottom) + safeAreaInsets.bottom)
    }

    /// The floating capsule's frame: centered, a margin from the sides, as wide as its items want.
    var _platterFrame: CGRect? {
        guard let floating = _floating else { return nil }
        let safe = safeAreaInsets
        let available = max(0, bounds.width - safe.left - safe.right - 2 * floating.margin)
        let wanted = CGFloat(max(1, _buttons.count)) * floating.itemWidth + 2 * floating.padding
        let width = min(available, wanted)
        return CGRect(x: safe.left + (bounds.width - safe.left - safe.right - width) / 2, y: 0, width: width, height: floating.height)
    }

    private func _layoutFloating(_ floating: UITheme.Controls.FloatingTabBar, in platter: CGRect) {
        _platterView.frame = platter
        let inner = platter.insetBy(dx: floating.padding, dy: floating.padding)
        let count = CGFloat(_buttons.count)
        guard count > 0 else { return }
        // Each item reaches past its share of the capsule; the first and last end at its padding.
        let width = min(inner.width, inner.width / count + floating.itemOverlap)
        let step = count > 1 ? (inner.width - width) / (count - 1) : 0
        for (i, b) in _buttons.enumerated() {
            b.frame = CGRect(x: count > 1 ? inner.minX + CGFloat(i) * step : inner.midX - width / 2, y: inner.minY, width: width, height: inner.height)
        }
        if effectiveUserInterfaceLayoutDirection == .rightToLeft {
            for b in _buttons { b.frame.origin.x = bounds.width - b.frame.maxX }
        }
        if let selected = _buttons.first(where: { $0.isSelected }) {
            let move = { [self] in
                _lensView.frame = selected.frame
                _lensView.layer.cornerRadius = selected.frame.height / 2
            }
            if window != nil, !_lensView.frame.isEmpty, _lensView.frame != selected.frame, !UIAccessibility.isReduceMotionEnabled {
                _animate(\.tabIndicator, options: [.allowUserInteraction, .beginFromCurrentState], animations: move)
            } else {
                move()
            }
        }
        if !_selectionIndicatorView.isHidden, let selected = _buttons.first(where: { $0.isSelected }) {
            _selectionIndicatorView.frame = selected.frame
        }
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        if let floating = _floating, let platter = _platterFrame {
            _backgroundView.frame = bounds
            _layoutFloating(floating, in: platter)
            return
        }
        _backgroundView.frame = bounds
        _backgroundImageView.frame = bounds
        let hairline = 1 / max(1, traitCollection.displayScale)
        let shadowHeight = _shadowView.image.map { $0.size.height } ?? hairline
        _shadowView.frame = CGRect(x: 0, y: 0, width: bounds.width, height: shadowHeight)

        let style = _layoutStyle
        let height = _contentHeight
        let safe = safeAreaInsets
        let area = CGRect(x: safe.left, y: 0, width: max(0, bounds.width - safe.left - safe.right), height: height)
        let count = CGFloat(_buttons.count)
        guard count > 0 else { return }
        let appearance = _effectiveAppearance
        var positioning = itemPositioning != .automatic ? itemPositioning : appearance.stackedItemPositioning
        if positioning == .automatic { positioning = traitCollection.horizontalSizeClass == .regular ? .centered : .fill }
        if positioning == .fill {
            let w = area.width / count
            for (i, b) in _buttons.enumerated() {
                b.frame = CGRect(x: area.minX + CGFloat(i) * w, y: 0, width: w, height: height)
            }
        } else {
            let fixedWidth = itemWidth > 0 ? itemWidth : appearance.stackedItemWidth
            let widths = _buttons.map { b -> CGFloat in
                if fixedWidth > 0 { return fixedWidth }
                return style == .stacked ? 76 : b.sizeThatFits(CGSize(width: area.width, height: height)).width
            }
            let requestedSpacing = itemSpacing > 0 ? itemSpacing : appearance.stackedItemSpacing
            let spacing = requestedSpacing > 0 ? requestedSpacing : (style == .stacked ? 34 : 16)
            let total = widths.reduce(0, +) + spacing * (count - 1)
            // Too wide to center: fill instead.
            if total > area.width {
                let w = area.width / count
                for (i, b) in _buttons.enumerated() { b.frame = CGRect(x: area.minX + CGFloat(i) * w, y: 0, width: w, height: height) }
            } else {
                var x = area.minX + (area.width - total) / 2
                for (b, w) in zip(_buttons, widths) {
                    b.frame = CGRect(x: x, y: 0, width: w, height: height)
                    x += w + spacing
                }
            }
        }
        // Right to left, the first item is on the right.
        if effectiveUserInterfaceLayoutDirection == .rightToLeft {
            for b in _buttons { b.frame.origin.x = bounds.width - b.frame.maxX }
        }
        if let selected = _buttons.first(where: { $0.isSelected }), !_selectionIndicatorView.isHidden {
            _selectionIndicatorView.frame = selected.frame
        }
    }

    // MARK: @generated stubs begin UITabBar
    // MARK: @generated stubs end
}

extension UITabBarAppearance {
    /// An opaque background of one color, with the default shadow.
    func configureOpaque(color: UIColor) {
        backgroundEffect = nil
        _usesMaterial = false
        backgroundColor = color
    }

    /// The scroll edge look iOS derives from the standard appearance: no background or shadow.
    func configureWithTransparentBackgroundKeepingItems() {
        backgroundEffect = nil
        _usesMaterial = false
        backgroundColor = nil
        backgroundImage = nil
        shadowColor = nil
        shadowImage = nil
    }
}

// MARK: - Item button

/// The view a tab bar shows for an item: its image, title and badge, and in themes that have it a capsule behind the
/// selected one.
@MainActor final class _TabBarButton: UIControl {
    weak var item: UITabBarItem?
    private weak var bar: UITabBar?
    let imageView = UIImageView()
    let titleLabel = UILabel()
    let badgeView = UIView()
    let badgeLabel = UILabel()
    private let indicatorView = UIView()
    private let stateLayer = _ControlStateLayer()
    private var style: UITabBarItemAppearance.Style = .stacked
    private var theme = UITheme.iOS._control(\.tabBar)
    private var stateAppearance = UITabBarItemStateAppearance()

    init(item: UITabBarItem, bar: UITabBar) {
        self.item = item
        self.bar = bar
        super.init(frame: .zero)
        isAccessibilityElement = true
        imageView.contentMode = .scaleAspectFit
        titleLabel.textAlignment = .center
        badgeView.isHidden = true
        badgeView.clipsToBounds = true
        badgeLabel.textAlignment = .center
        indicatorView.alpha = 0
        for v in [indicatorView, stateLayer, imageView, titleLabel, badgeView] as [UIView] {
            v.isUserInteractionEnabled = false
            addSubview(v)
        }
        badgeView.addSubview(badgeLabel)
        addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.bar?._buttonTapped(self)
        }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    /// Re-reads the item and the appearance for the button's state.
    func refresh(appearance: UITabBarItemAppearance, style: UITabBarItemAppearance.Style) {
        guard let item, let bar else { return }
        self.style = style
        theme = bar._style
        let state = !isEnabled ? appearance.disabled : isSelected ? appearance.selected : appearance.normal
        stateAppearance = state
        let controlState: UIControl.State = !isEnabled ? .disabled : isSelected ? .selected : .normal

        // A tint of the app's colors the selected item, in place of the theme's colors.
        let tint = bar.selectedImageTintColor ?? bar.tintColor ?? .tintColor
        let hasOwnTint = tint !== UIColor.tintColor
        func themed(_ color: UITheme.StyleColor) -> UIColor { color == .tint || isSelected && hasOwnTint ? tint : color.dynamic }
        let ownColor: UIColor?, color: UIColor, themedTitleColor: UIColor
        if !isEnabled {
            func disabled(_ color: UITheme.StyleColor) -> UIColor {
                let color = color.resolved(with: traitCollection)
                return color.withAlphaComponent(color._a * theme.disabledOpacity)
            }
            ownColor = state.iconColor ?? appearance.normal.iconColor?.withAlphaComponent(theme.disabledOpacity)
            (color, themedTitleColor) = (ownColor ?? disabled(theme.icon), disabled(theme.content))
        } else if isSelected {
            ownColor = state.iconColor
            (color, themedTitleColor) = (ownColor ?? themed(theme.selectedIcon),
                                         themed(style == .stacked ? theme.selectedContent : theme.selectedInlineContent))
        } else {
            ownColor = state.iconColor ?? bar.unselectedItemTintColor
            (color, themedTitleColor) = (ownColor ?? theme.icon.dynamic, theme.content.dynamic)
        }
        var image = isSelected ? (item.selectedImage ?? item.image) : item.image
        if let i = image, i.renderingMode == .automatic { image = i.withRenderingMode(.alwaysTemplate) }
        if style == .compactInline, !isSelected || item.selectedImage == nil, var landscape = item.landscapeImagePhone {
            if landscape.renderingMode == .automatic { landscape = landscape.withRenderingMode(.alwaysTemplate) }
            image = landscape
        }
        imageView.image = image
        imageView.tintColor = color

        var attributes = state.titleTextAttributes
        for (key, value) in item._shownTitleAttributes(for: .normal) where attributes[key] == nil { attributes[key] = value }
        if controlState != .normal {
            for (key, value) in item._shownTitleAttributes(for: controlState) { attributes[key] = value }
        }
        titleLabel.font = (attributes[.font] as? UIFont) ?? (style == .stacked ? theme.title : theme.inlineTitle)._font
        titleLabel.textColor = (attributes[.foregroundColor] as? UIColor) ?? ownColor ?? themedTitleColor
        titleLabel.text = item.title

        if let badge = item.badgeValue {
            badgeView.isHidden = false
            var badgeAttributes = state.badgeTextAttributes
            for (key, value) in item._shownBadgeTextAttributes(for: controlState) ?? [:] {
                badgeAttributes[key] = value
            }
            let ownBadgeColor = item._shownBadgeColor ?? state.badgeBackgroundColor
            badgeView.backgroundColor = ownBadgeColor ?? theme.badge.color.dynamic
            badgeLabel.font = (badgeAttributes[.font] as? UIFont) ?? theme.badge.title._font
            badgeLabel.textColor = (badgeAttributes[.foregroundColor] as? UIColor) ?? (ownBadgeColor == nil ? theme.badge.content.dynamic : .white)
            badgeLabel.text = badge
        } else {
            badgeView.isHidden = true
        }

        // The app's own selection indicator image replaces the capsule.
        let barAppearance = bar._effectiveAppearance
        if let indicator = theme.indicator, barAppearance.selectionIndicatorImage == nil {
            indicatorView.backgroundColor = barAppearance.selectionIndicatorTintColor
                ?? (hasOwnTint ? UIColor(dynamicProvider: { tint.resolvedColor(with: $0).withAlphaComponent(0.15) }) : indicator.dynamic)
            _showIndicator(isSelected)
        } else {
            _showIndicator(false)
        }
        _updateStateLayer()

        accessibilityLabel = item.accessibilityLabel ?? item.title
        accessibilityHint = item.accessibilityHint
        accessibilityIdentifier = item.accessibilityIdentifier
        accessibilityValue = item.accessibilityValue ?? item.badgeValue.flatMap { $0.isEmpty ? nil : $0 }
        var traits: UIAccessibilityTraits = item._accessibilityTraits ?? .button
        if isSelected { traits.insert(.selected) }
        if !isEnabled { traits.insert(.notEnabled) }
        accessibilityTraits = traits
        setNeedsLayout()
    }

    private var showsIndicator = false

    /// The capsule grows from the middle as it fades in.
    private func _showIndicator(_ shows: Bool) {
        guard shows != showsIndicator else { return }
        showsIndicator = shows
        let small = CGAffineTransform(scaleX: 0.4, y: 1)
        let apply = { [indicatorView] in
            indicatorView.alpha = shows ? 1 : 0
            indicatorView.transform = shows ? .identity : small
        }
        guard window != nil, !UIAccessibility.isReduceMotionEnabled else { return apply() }
        _animate(\.tabIndicator, options: [.allowUserInteraction, .beginFromCurrentState], animations: apply)
    }

    override func _controlStateDidChange() {
        super._controlStateDidChange()
        _updateStateLayer()
    }

    private func _updateStateLayer() {
        stateLayer.update(for: self, color: imageView.tintColor.resolvedColor(with: traitCollection))
    }

    /// The image's size in the bar: its own, scaled down to fit the layout's icon area.
    private var imageSize: CGSize {
        guard let image = imageView.image, image.size.width > 0, image.size.height > 0 else { return .zero }
        let limit = style == .compactInline ? theme.compactIconSize : theme.iconSize
        let scale = min(1, limit / max(image.size.width, image.size.height))
        return CGSize(width: image.size.width * scale, height: image.size.height * scale)
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let image = imageSize
        let title = titleLabel.sizeThatFits(CGSize(width: 1000, height: 100))
        if style == .stacked { return CGSize(width: max(image.width, title.width) + 8, height: size.height) }
        return CGSize(width: image.width + (image.width > 0 && title.width > 0 ? theme.inlineTitleSpacing : 0) + title.width + 2 * theme.inlineIndicatorPadding, height: size.height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let image = imageSize
        let title = titleLabel.sizeThatFits(CGSize(width: bounds.width, height: 100))
        let adjust = item?._shownTitlePositionAdjustment ?? .zero
        let stateAdjust = stateAppearance.titlePositionAdjustment
        let hasTitle = !(titleLabel.text ?? "").isEmpty
        if style == .stacked {
            let titleHeight = ceil(title.height)
            let capsule = theme.indicatorSize
            // In a floating bar, the theme places the title. With a capsule, it and the title are in the middle
            // together. Without, the title is at the bottom.
            let floating = theme.floating
            let titleY = floating?.titleTop ?? (theme.indicator == nil ? bounds.height - 5 - titleHeight
                : (bounds.height + capsule.height + theme.titleSpacing - titleHeight) / 2)
            titleLabel.frame = CGRect(x: 2 + adjust.horizontal + stateAdjust.horizontal, y: titleY + adjust.vertical + stateAdjust.vertical,
                                      width: bounds.width - 4, height: titleHeight)
            // The icon sits above the title, or in the middle without one.
            let centerY = !hasTitle ? bounds.height / 2 : floating?.iconCenter
                ?? titleY - theme.titleSpacing - max(image.height, theme.indicator == nil ? 25 : capsule.height) / 2
            _layoutIndicator(CGRect(x: (bounds.width - capsule.width) / 2, y: centerY - capsule.height / 2, width: capsule.width, height: capsule.height))
            imageView.frame = CGRect(x: (bounds.width - image.width) / 2, y: centerY - image.height / 2, width: image.width, height: image.height)
        } else {
            let gap: CGFloat = image.width > 0 && hasTitle ? theme.inlineTitleSpacing : 0
            let titleWidth = min(ceil(title.width), max(0, bounds.width - image.width - gap - (theme.indicator == nil ? 8 : 2 * theme.inlineIndicatorPadding)))
            let total = image.width + gap + titleWidth
            // The image leads the title: it's on the right in a right-to-left layout.
            let rtl = (bar ?? self).effectiveUserInterfaceLayoutDirection == .rightToLeft
            let start = (bounds.width - total) / 2
            let imageX = rtl ? start + titleWidth + gap : start
            let titleX = rtl ? start : start + image.width + gap
            imageView.frame = CGRect(x: imageX, y: (bounds.height - image.height) / 2, width: image.width, height: image.height)
            titleLabel.frame = CGRect(x: titleX + adjust.horizontal + stateAdjust.horizontal,
                                      y: (bounds.height - ceil(title.height)) / 2 + adjust.vertical + stateAdjust.vertical,
                                      width: titleWidth, height: ceil(title.height))
            let height = min(bounds.height, theme.inlineIndicatorHeight), padding = theme.inlineIndicatorPadding
            _layoutIndicator(CGRect(x: start - padding, y: (bounds.height - height) / 2, width: total + 2 * padding, height: height))
        }
        if let item {
            let insets = style == .compactInline && item.landscapeImagePhone != nil ? item.landscapeImagePhoneInsets : item.imageInsets
            if insets != .zero { imageView.frame = imageView.frame.inset(by: insets) }
        }
        if !badgeView.isHidden {
            let text = badgeLabel.sizeThatFits(CGSize(width: 200, height: 40))
            let empty = (badgeLabel.text ?? "").isEmpty
            let badge = theme.badge
            let height = empty ? badge.dotSize : badge.height
            let width = empty ? height : max(height, ceil(text.width) + 2 * badge.padding)
            var anchor = image == .zero ? CGPoint(x: titleLabel.frame.maxX, y: titleLabel.frame.minY)
                // Beside its title, the image keeps the badge off it: over its top corner, away from the title.
                : style != .stacked && !titleLabel.frame.isEmpty
                    ? CGPoint(x: titleLabel.frame.minX > imageView.frame.minX ? imageView.frame.midX - 4 - width : imageView.frame.midX + 4,
                              y: imageView.frame.minY - 3)
                : CGPoint(x: imageView.frame.midX + 4, y: imageView.frame.minY - 3)
            if image != .zero, style == .stacked, let overlap = empty ? badge.dotOverlap : badge.overlap {
                // Over the icon's top trailing corner. Beside a title it would cover that.
                let onLeft = (bar ?? self).effectiveUserInterfaceLayoutDirection == .rightToLeft
                anchor = CGPoint(x: onLeft ? imageView.frame.minX + overlap.width - width : imageView.frame.maxX - overlap.width,
                                 y: imageView.frame.minY + overlap.height - height)
            }
            let offset = stateAppearance.badgePositionAdjustment
            badgeView.frame = CGRect(x: anchor.x + offset.horizontal, y: max(1, anchor.y) + offset.vertical, width: width, height: height)
            badgeView.layer.cornerRadius = height / 2
            let titleOffset = stateAppearance.badgeTitlePositionAdjustment
            badgeLabel.frame = badgeView.bounds.offsetBy(dx: titleOffset.horizontal, dy: titleOffset.vertical)
        }
    }

    private func _layoutIndicator(_ frame: CGRect) {
        // By bounds and center, as its transform can be animating.
        indicatorView.bounds = CGRect(origin: .zero, size: frame.size)
        indicatorView.center = CGPoint(x: frame.midX, y: frame.midY)
        indicatorView.layer.cornerRadius = min(frame.width, frame.height) / 2
        stateLayer.layout(frame, cornerRadius: indicatorView.layer.cornerRadius)
    }
}

// MARK: - System item glyphs

/// Titles and template glyphs for `UITabBarItem.SystemItem`, drawn in place of iOS's artwork.
@MainActor enum _TabBarGlyphs {
    static func title(for item: UITabBarItem.SystemItem) -> String {
        switch item {
        case .more: "More"
        case .favorites: "Favorites"
        case .featured: "Featured"
        case .topRated: "Top Rated"
        case .recents: "Recents"
        case .contacts: "Contacts"
        case .history: "History"
        case .bookmarks: "Bookmarks"
        case .search: "Search"
        case .downloads: "Downloads"
        case .mostRecent: "Most Recent"
        case .mostViewed: "Most Viewed"
        }
    }

    private static var cache: [Int: UIImage] = [:]

    static func image(for item: UITabBarItem.SystemItem) -> UIImage? {
        if let cached = cache[item.rawValue] { return cached }
        let size = CGSize(width: 28, height: 28)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { _ in
            UIColor.black.setFill()
            UIColor.black.setStroke()
            let c = CGPoint(x: 14, y: 14)
            switch item {
            case .more:
                for dx in [-8, 0, 8] as [CGFloat] { UIBezierPath(ovalIn: CGRect(x: c.x + dx - 2.5, y: c.y - 2.5, width: 5, height: 5)).fill() }
            case .favorites, .featured, .topRated:
                star(center: c, outer: 12.5, inner: 5.2).fill()
            case .recents, .history, .mostRecent:
                let ring = UIBezierPath(ovalIn: CGRect(x: 3, y: 3, width: 22, height: 22))
                ring.lineWidth = 2.2
                ring.stroke()
                let hands = UIBezierPath()
                hands.move(to: CGPoint(x: 14, y: 7.5))
                hands.addLine(to: c)
                hands.addLine(to: CGPoint(x: 19, y: 17))
                hands.lineWidth = 2.2
                hands.lineCapStyle = .round
                hands.lineJoinStyle = .round
                hands.stroke()
            case .search:
                let lens = UIBezierPath(ovalIn: CGRect(x: 3, y: 3, width: 16, height: 16))
                lens.lineWidth = 2.6
                lens.stroke()
                let handle = UIBezierPath()
                handle.move(to: CGPoint(x: 17, y: 17))
                handle.addLine(to: CGPoint(x: 25, y: 25))
                handle.lineWidth = 3
                handle.lineCapStyle = .round
                handle.stroke()
            case .contacts:
                UIBezierPath(ovalIn: CGRect(x: 8.5, y: 2, width: 11, height: 11)).fill()
                UIBezierPath(roundedRect: CGRect(x: 3, y: 15, width: 22, height: 12), cornerRadius: 6).fill()
            case .bookmarks:
                let book = UIBezierPath()
                book.move(to: CGPoint(x: 7, y: 3))
                book.addLine(to: CGPoint(x: 21, y: 3))
                book.addLine(to: CGPoint(x: 21, y: 26))
                book.addLine(to: CGPoint(x: 14, y: 20))
                book.addLine(to: CGPoint(x: 7, y: 26))
                book.close()
                book.fill()
            case .downloads:
                let arrow = UIBezierPath()
                arrow.move(to: CGPoint(x: 14, y: 3))
                arrow.addLine(to: CGPoint(x: 14, y: 19))
                arrow.move(to: CGPoint(x: 7, y: 12))
                arrow.addLine(to: CGPoint(x: 14, y: 19))
                arrow.addLine(to: CGPoint(x: 21, y: 12))
                arrow.move(to: CGPoint(x: 4, y: 25))
                arrow.addLine(to: CGPoint(x: 24, y: 25))
                arrow.lineWidth = 2.4
                arrow.lineCapStyle = .round
                arrow.lineJoinStyle = .round
                arrow.stroke()
            case .mostViewed:
                for (i, y) in ([6, 14, 22] as [CGFloat]).enumerated() {
                    UIBezierPath(ovalIn: CGRect(x: 3, y: y - 2, width: 4, height: 4)).fill()
                    UIBezierPath(roundedRect: CGRect(x: 10, y: y - 1.5, width: CGFloat(15 - i * 3), height: 3), cornerRadius: 1.5).fill()
                }
            }
        }.withRenderingMode(.alwaysTemplate)
        cache[item.rawValue] = image
        return image
    }

    private static func star(center c: CGPoint, outer: CGFloat, inner: CGFloat) -> UIBezierPath {
        let path = UIBezierPath()
        for i in 0..<10 {
            let r = i % 2 == 0 ? outer : inner
            let a = -CGFloat.pi / 2 + CGFloat(i) * .pi / 5
            let p = CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.close()
        return path
    }
}
