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

/// A navigation bar in the theme's measurements (`UITheme.Controls.NavigationBar`), which are iOS's or those of
/// Material's top app bar: a row (44 points high on iOS, 32 in compact height) with the back button, the bar button items and the title, an optional prompt row above it, and under it the large title and the
/// search bar, which a navigation controller collapses as its content scrolls.
///
/// A navigation controller's bar extends its background up behind the status bar, as on iOS; its frame is
/// the part below. A bar used on its own lays its rows out from the top of its bounds.
@preconcurrency @MainActor open class UINavigationBar: UIView, UIBarPositioning, _BarItemHost {
    weak var _controller: UINavigationController?
    let _background = _BarBackgroundView()
    private let _largeTitleClip = UIView()
    private let _searchClip = UIView()
    private let _promptLabel = UILabel()
    private var _items: [UINavigationItem] = []
    /// The views for the top item, and while a transition runs, those for the item it replaces.
    private(set) var _content: _NavigationBarContent?
    private var _outgoing: _NavigationBarContent?
    private var _transitionPush = true

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _barSetup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _barSetup()
    }

    private func _barSetup() {
        addSubview(_background)
        _largeTitleClip.clipsToBounds = true
        _searchClip.clipsToBounds = true
        addSubview(_largeTitleClip)
        addSubview(_searchClip)
        _promptLabel.font = .systemFont(ofSize: 13)
        _promptLabel.textAlignment = .center
        _promptLabel.isHidden = true
        addSubview(_promptLabel)
        _watch(_standardAppearance)
        _applyAppearance()
    }

    open weak var delegate: (any UINavigationBarDelegate)?

    open var barPosition: UIBarPosition {
        if _controller != nil { return .topAttached }
        if let delegate, let p = _OptionalRequirement.probe({ delegate.position(for: self) }) { return p == .any ? .top : p }
        return .top
    }

    // MARK: Items

    open var items: [UINavigationItem]? {
        get { _items.isEmpty ? nil : _items }
        set { setItems(newValue, animated: false) }
    }
    open var topItem: UINavigationItem? { _items.last }
    open var backItem: UINavigationItem? { _items.count > 1 ? _items[_items.count - 2] : nil }

    open func setItems(_ items: [UINavigationItem]?, animated: Bool) {
        let new = items ?? []
        let push = new.count >= _items.count
        _setItems(new, animated: animated, push: push)
    }

    open func pushItem(_ item: UINavigationItem, animated: Bool) {
        if _controller == nil, let delegate, _OptionalRequirement.probe({ delegate.navigationBar(self, shouldPush: item) }) == false { return }
        _setItems(_items + [item], animated: animated, push: true)
        if _controller == nil { delegate?.navigationBar(self, didPush: item) }
    }

    @discardableResult
    open func popItem(animated: Bool) -> UINavigationItem? {
        guard let last = _items.last else { return nil }
        if _controller == nil, let delegate, _OptionalRequirement.probe({ delegate.navigationBar(self, shouldPop: last) }) == false { return nil }
        _setItems(Array(_items.dropLast()), animated: animated, push: false)
        if _controller == nil { delegate?.navigationBar(self, didPop: last) }
        return last
    }

    /// Shows `items`, cross-fading the top item's views when animated.
    func _setItems(_ items: [UINavigationItem], animated: Bool = false, push: Bool = true) {
        if animated && window != nil && !UIAccessibility.isReduceMotionEnabled {
            _beginTransition(to: items, push: push)
            UIView.animate(withDuration: 0.35, delay: 0, options: [.curveEaseInOut], animations: {
                self._updateTransition(progress: 1)
            }, completion: { _ in self._endTransition(completed: true) })
        } else {
            _replaceItems(items)
            _rebuild()
        }
    }

    private func _replaceItems(_ items: [UINavigationItem]) {
        for item in _items where item._bar === self { item._bar = nil }
        _items = items
        for item in items { item._bar = self }
    }

    // MARK: Transitions (driven by the navigation controller, or `_setItems(_:animated:)`)

    /// Starts showing `items`: the new top item's views start transparent, offset toward where they come from.
    func _beginTransition(to items: [UINavigationItem], push: Bool) {
        if _outgoing != nil { _endTransition(completed: true) }
        UIView.performWithoutAnimation {
            _outgoing = _content
            _content = nil
            _transitionPush = push
            _replaceItems(items)
            _rebuild(keepingOutgoing: true)
            _updateTransition(progress: 0)
        }
    }

    /// Positions the views `progress` (0 to 1) of the way through the transition.
    func _updateTransition(progress p: CGFloat) {
        let shift: CGFloat = 40 * (_transitionPush ? 1 : -1)
        _content?.setAlpha(p, titleOffset: shift * (1 - p))
        _outgoing?.setAlpha(1 - p, titleOffset: -shift * p)
    }

    /// Ends the transition: the outgoing views go, or, when it was cancelled, come back.
    func _endTransition(completed: Bool) {
        guard let outgoing = _outgoing else { return }
        _outgoing = nil
        if completed {
            outgoing.remove(keeping: _content)
            _content?.setAlpha(1, titleOffset: 0)
        } else {
            _content?.remove(keeping: outgoing)
            _content = outgoing
            outgoing.setAlpha(1, titleOffset: 0)
            if let i = _items.firstIndex(where: { $0 === outgoing.item }) { _replaceItems(Array(_items[...i])) } else {
                _replaceItems(_items + [outgoing.item])
            }
            // The back button's title depends on the item below.
            _rebuild()
        }
        setNeedsLayout()
    }

    /// The items as they were before a cancelled transition (used by the navigation controller).
    func _restoreItems(_ items: [UINavigationItem]) {
        _replaceItems(items)
        _rebuild()
    }

    // MARK: Appearance

    private var _standardAppearance = UINavigationBarAppearance()
    open var standardAppearance: UINavigationBarAppearance {
        get { _standardAppearance }
        set {
            _standardAppearance = newValue.copy(); _watch(_standardAppearance); _appearanceChanged()
            _appearanceDidSet(.navigationBarStandard, \UINavigationBar.standardAppearance)
        }
    }
    open var compactAppearance: UINavigationBarAppearance? {
        didSet {
            if let a = compactAppearance { compactAppearance = a.copy(); _watch(compactAppearance) }; _appearanceChanged()
            _appearanceDidSet(.navigationBarCompact, \UINavigationBar.compactAppearance)
        }
    }
    open var scrollEdgeAppearance: UINavigationBarAppearance? {
        didSet {
            if let a = scrollEdgeAppearance { scrollEdgeAppearance = a.copy(); _watch(scrollEdgeAppearance) }; _appearanceChanged()
            _appearanceDidSet(.navigationBarScrollEdge, \UINavigationBar.scrollEdgeAppearance)
        }
    }
    open var compactScrollEdgeAppearance: UINavigationBarAppearance? {
        didSet {
            if let a = compactScrollEdgeAppearance { compactScrollEdgeAppearance = a.copy(); _watch(compactScrollEdgeAppearance) }
            _appearanceChanged()
            _appearanceDidSet(.navigationBarCompactScrollEdge, \UINavigationBar.compactScrollEdgeAppearance)
        }
    }

    /// The bar's own copies are watched: changing one in place (`bar.standardAppearance.backgroundColor = x`)
    /// restyles the bar at its next layout, as on iOS.
    private func _watch(_ appearance: UINavigationBarAppearance?) {
        appearance?._onChange = { [weak self] in self?._appearanceNeedsUpdate() }
    }

    private var _appearanceDirty = false

    /// An appearance the bar shows changed in place: restyle at the next layout (once for several changes).
    func _appearanceNeedsUpdate() {
        _appearanceDirty = true
        setNeedsLayout()
    }

    open var prefersLargeTitles = false {
        didSet {
            if prefersLargeTitles != oldValue { _contentChanged() }
            _appearanceDidSet(.navigationBarLargeTitles, \UINavigationBar.prefersLargeTitles)
        }
    }

    // Legacy customization, which iOS applies to the standard appearance.

    open var barStyle: UIBarStyle = .default {
        didSet {
            let dark = barStyle != .default
            if dark { _standardAppearance.backgroundColor = UIColor(white: 0.07, alpha: isTranslucent ? 0.9 : 1) }
            else if barTintColor == nil { _legacyBackground() }
            var attributes = _standardAppearance.titleTextAttributes
            attributes[.foregroundColor] = dark ? UIColor.white : nil
            _standardAppearance.titleTextAttributes = attributes
            var large = _standardAppearance.largeTitleTextAttributes
            large[.foregroundColor] = dark ? UIColor.white : nil
            _standardAppearance.largeTitleTextAttributes = large
            _appearanceChanged()
            _appearanceDidSet(.navigationBarStyle, \UINavigationBar.barStyle)
        }
    }
    open var isTranslucent = true {
        didSet {
            if barTintColor == nil && barStyle == .default { _legacyBackground() }
            _appearanceChanged()
            _controller?.viewIfLoaded?.setNeedsLayout()
            _appearanceDidSet(.navigationBarTranslucent, \UINavigationBar.isTranslucent)
        }
    }
    open var barTintColor: UIColor? {
        didSet {
            if let barTintColor { _standardAppearance.backgroundColor = barTintColor; _standardAppearance._usesMaterial = false }
            else { _legacyBackground() }
            _appearanceChanged()
            _appearanceDidSet(.navigationBarTint, \UINavigationBar.barTintColor)
        }
    }
    private func _legacyBackground() {
        if isTranslucent { _standardAppearance.backgroundColor = nil; _standardAppearance._usesMaterial = true }
        else { _standardAppearance.backgroundColor = .systemBackground; _standardAppearance._usesMaterial = false }
    }
    open var titleTextAttributes: [NSAttributedString.Key: Any]? {
        didSet {
            _standardAppearance.titleTextAttributes = titleTextAttributes ?? [:]; _appearanceChanged()
            _appearanceDidSet(.navigationBarTitleAttributes, \UINavigationBar.titleTextAttributes)
        }
    }
    open var largeTitleTextAttributes: [NSAttributedString.Key: Any]? {
        didSet {
            _standardAppearance.largeTitleTextAttributes = largeTitleTextAttributes ?? [:]; _appearanceChanged()
            _appearanceDidSet(.navigationBarLargeTitleAttributes, \UINavigationBar.largeTitleTextAttributes)
        }
    }
    open var shadowImage: UIImage? {
        didSet {
            _standardAppearance.shadowImage = shadowImage; _appearanceChanged()
            _appearanceDidSet(.navigationBarShadowImage, \UINavigationBar.shadowImage)
        }
    }
    open var backIndicatorImage: UIImage? {
        didSet {
            _standardAppearance.setBackIndicatorImage(backIndicatorImage, transitionMaskImage: backIndicatorTransitionMaskImage ?? backIndicatorImage)
            _appearanceChanged()
            _appearanceDidSet(.navigationBarBackIndicatorImage, \UINavigationBar.backIndicatorImage)
        }
    }
    open var backIndicatorTransitionMaskImage: UIImage? {
        didSet {
            _standardAppearance.setBackIndicatorImage(backIndicatorImage, transitionMaskImage: backIndicatorTransitionMaskImage ?? backIndicatorImage)
            _appearanceChanged()
            _appearanceDidSet(.navigationBarBackIndicatorMask, \UINavigationBar.backIndicatorTransitionMaskImage)
        }
    }
    private var _backgroundImages: [String: UIImage] = [:]
    private var _titleAdjustments: [Int: CGFloat] = [:]

    open func setBackgroundImage(_ backgroundImage: UIImage?, for barMetrics: UIBarMetrics) {
        setBackgroundImage(backgroundImage, for: .any, barMetrics: barMetrics)
    }

    open func setBackgroundImage(_ backgroundImage: UIImage?, for barPosition: UIBarPosition, barMetrics: UIBarMetrics) {
        _backgroundImages["\(barPosition.rawValue)/\(barMetrics.rawValue)"] = backgroundImage
        if barMetrics == .default || barMetrics == .defaultPrompt, barPosition == .any || barPosition == .topAttached || barPosition == .top {
            _standardAppearance.backgroundImage = backgroundImage
            // As on iOS, a background image replaces the translucent material.
            if backgroundImage != nil { _standardAppearance._usesMaterial = false } else if barTintColor == nil { _legacyBackground() }
        }
        if barMetrics == .compact || barMetrics == .compactPrompt {
            let compact = compactAppearance ?? _standardAppearance.copy()
            compact.backgroundImage = backgroundImage
            _withoutAppearanceTracking { compactAppearance = compact }
        }
        _appearanceChanged()
        _appearanceDidSet(_AppearanceKey(slot: .navigationBarBackgroundImage, a: barPosition.rawValue, b: barMetrics.rawValue)) {
            ($0 as? UINavigationBar)?.setBackgroundImage(backgroundImage, for: barPosition, barMetrics: barMetrics)
        }
    }

    @discardableResult open func backgroundImage(for barMetrics: UIBarMetrics) -> UIImage? { backgroundImage(for: .any, barMetrics: barMetrics) }
    @discardableResult open func backgroundImage(for barPosition: UIBarPosition, barMetrics: UIBarMetrics) -> UIImage? {
        _backgroundImages["\(barPosition.rawValue)/\(barMetrics.rawValue)"]
    }

    open func setTitleVerticalPositionAdjustment(_ adjustment: CGFloat, for barMetrics: UIBarMetrics) {
        _titleAdjustments[barMetrics.rawValue] = adjustment
        setNeedsLayout()
        _appearanceDidSet(_AppearanceKey(slot: .navigationBarTitleAdjustment, a: barMetrics.rawValue)) {
            ($0 as? UINavigationBar)?.setTitleVerticalPositionAdjustment(adjustment, for: barMetrics)
        }
    }
    @discardableResult open func titleVerticalPositionAdjustment(for barMetrics: UIBarMetrics) -> CGFloat { _titleAdjustments[barMetrics.rawValue] ?? 0 }

    open var preferredBehavioralStyle: UIBehavioralStyle = .automatic
    /// Always the iPad (touch) style: there's no Mac idiom here.
    open var behavioralStyle: UIBehavioralStyle { .pad }
    /// There's no Mac toolbar.
    open var currentNSToolbarSection: UINavigationBar.NSToolbarSection { .none }

    /// Whether the content under the bar is scrolled to its top: the bar then uses its scroll edge appearance.
    var _atScrollEdge = true {
        didSet { if _atScrollEdge != oldValue { _applyAppearance(animated: window != nil) } }
    }

    private var _isCompact: Bool { traitCollection.verticalSizeClass == .compact }

    /// The appearance the bar shows now, as iOS picks it: the top item's over the bar's, compact ones in
    /// compact height, and at the scroll edge the scroll edge appearance, which by default is the standard
    /// one with a transparent background (as since iOS 15), unless the theme keeps it. An opaque bar stays opaque.
    func _resolvedAppearance() -> UINavigationBarAppearance {
        let item = topItem
        var standard = item?.standardAppearance ?? _standardAppearance
        if _isCompact, let compact = item?.compactAppearance ?? compactAppearance { standard = compact }
        guard _atScrollEdge else { return standard }
        if _isCompact, let edge = item?.compactScrollEdgeAppearance ?? compactScrollEdgeAppearance { return edge }
        if let edge = item?.scrollEdgeAppearance ?? scrollEdgeAppearance { return edge }
        if !isTranslucent || !_style.background.isClearAtScrollEdge { return standard }
        let transparent: UINavigationBarAppearance = standard.copy()
        transparent.configureWithTransparentBackground()
        return transparent
    }

    private(set) var _appliedAppearance: UINavigationBarAppearance?

    private func _appearanceChanged() {
        _appearanceDirty = false
        _applyAppearance(animated: false)
        _rebuild()
    }

    func _applyAppearance(animated: Bool = false, rebuilding: Bool = true) {
        let appearance = _resolvedAppearance()
        let textChanged = _appliedAppearance.map { !Self._sameText($0, appearance) } ?? false
        _appliedAppearance = appearance
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.2, delay: 0, options: [.allowUserInteraction]) { self._background.apply(appearance) }
        } else {
            UIView.performWithoutAnimation { _background.apply(appearance) }
        }
        if textChanged && rebuilding { _rebuild() }
    }

    /// Whether two appearances style the title and buttons alike (so switching needs no rebuild).
    private static func _sameText(_ a: UINavigationBarAppearance, _ b: UINavigationBarAppearance) -> Bool {
        func same(_ x: [NSAttributedString.Key: Any], _ y: [NSAttributedString.Key: Any]) -> Bool {
            NSDictionary(dictionary: x).isEqual(to: y)
        }
        return same(a.titleTextAttributes, b.titleTextAttributes) && same(a.largeTitleTextAttributes, b.largeTitleTextAttributes)
            && same(a.buttonAppearance.normal.titleTextAttributes, b.buttonAppearance.normal.titleTextAttributes)
            && same(a.prominentButtonAppearance.normal.titleTextAttributes, b.prominentButtonAppearance.normal.titleTextAttributes)
            && a._hasCustomBackIndicator == b._hasCustomBackIndicator && a.backIndicatorImage === b.backIndicatorImage && a.titlePositionAdjustment == b.titlePositionAdjustment
    }

    // MARK: Geometry

    /// The heights of the bar's parts. A navigation controller sets them as its content scrolls; a bar on
    /// its own works them out from its bounds.
    struct _Geometry: Equatable {
        var prompt: CGFloat = 0
        var row: CGFloat = 44
        /// The large title area: how much shows, and its full height.
        var large: CGFloat = 0
        var largeFull: CGFloat = 0
        /// The search bar area, likewise.
        var search: CGFloat = 0
        var searchFull: CGFloat = 0
        /// How far the background reaches above the bar (behind the status bar).
        var extendsUp: CGFloat = 0
        /// While a search is active and the bar hides for it, only the search bar shows.
        var rowHidden = false

        var height: CGFloat { prompt + (rowHidden ? 0 : row) + large + search }
    }

    var _geometry: _Geometry? { didSet { if _geometry != oldValue { setNeedsLayout() } } }

    static let _promptHeight: CGFloat = 30
    var _style: UITheme.Controls.NavigationBar { traitCollection.theme._control(\.navigationBar) }
    var _searchHeight: CGFloat { _style.searchHeight }

    /// The search row's height for `item`'s search controller, with room for its bar's scope buttons.
    func _searchHeight(for item: UINavigationItem) -> CGFloat {
        guard let search = item.searchController else { return 0 }
        return _searchHeight + search.searchBar._scopeBarHeight
    }

    /// The row's height, which is smaller in compact height on a phone.
    var _rowHeight: CGFloat { _isCompact && traitCollection.userInterfaceIdiom != .pad ? _style.compactHeight : _style.height }

    /// Whether `item` shows a large title in this bar, given the items below it.
    func _wantsLargeTitle(for item: UINavigationItem?, below: [UINavigationItem]) -> Bool {
        guard prefersLargeTitles, !_isCompact, let item else { return false }
        switch item.largeTitleDisplayMode {
        case .always: return true
        case .never, .inline: return false
        case .automatic:
            // Like the item below it; the first item shows one.
            guard let previous = below.last else { return true }
            return _wantsLargeTitle(for: previous, below: Array(below.dropLast()))
        @unknown default: return true
        }
    }

    /// The full height of the large title area for `item`.
    func _largeTitleAreaHeight(for item: UINavigationItem?, below: [UINavigationItem]) -> CGFloat {
        guard let item, _wantsLargeTitle(for: item, below: below) else { return 0 }
        let style = _style
        return style.largeTitleHeight + (item._displayLargeSubtitle != nil || item.largeSubtitleView != nil ? style.largeSubtitleHeight : 0)
    }

    /// The geometry of a bar laid out on its own, from its bounds.
    private func _standaloneGeometry() -> _Geometry {
        var g = _Geometry()
        g.prompt = topItem?.prompt != nil ? Self._promptHeight : 0
        g.row = _rowHeight
        g.largeFull = _largeTitleAreaHeight(for: topItem, below: Array(_items.dropLast()))
        g.large = g.largeFull > 0 ? max(0, bounds.height - g.prompt - g.row) : 0
        return g
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        let g = _geometry ?? {
            var g = _standaloneGeometry()
            g.large = g.largeFull
            return g
        }()
        return CGSize(width: size.width, height: g.height)
    }

    open override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: sizeThatFits(.zero).height) }

    // MARK: Building the item views

    /// Something about the items changed that may change the bar's size: tell the controller.
    private func _contentChanged() {
        _rebuild()
        _controller?._barNeedsLayout()
        invalidateIntrinsicContentSize()
    }

    /// An item changed: rebuild its views if it shows (it, or the item below, whose title the back button shows).
    func _itemDidChange(_ item: UINavigationItem, animated: Bool) {
        guard item === topItem || item === backItem else { return }
        // The item's own appearances may have changed; the rebuild below restyles its text.
        if item === topItem && _outgoing == nil { _applyAppearance(animated: animated, rebuilding: false) }
        if animated && window != nil, _outgoing == nil, item === topItem {
            // Cross-fade to the item's new look.
            let old = _content
            _content = nil
            _rebuild(keepingOutgoing: true)
            let new = _content
            new?.setAlpha(0, titleOffset: 0)
            UIView.animate(withDuration: 0.25, animations: {
                old?.setAlpha(0, titleOffset: 0)
                new?.setAlpha(1, titleOffset: 0)
            }, completion: { _ in
                // Keeping what the bar shows by now: the item may have changed again while this ran.
                if old !== self._content && old !== self._outgoing { old?.remove(keeping: self._content) }
            })
        } else {
            // During a push or pop the outgoing item's views keep fading out.
            _rebuild(keepingOutgoing: _outgoing != nil)
        }
        _controller?._barNeedsLayout()
        invalidateIntrinsicContentSize()
    }

    func _barItemDidChange(_ item: UIBarButtonItem) {
        guard let content = _content, content.contains(item) else { return }
        _rebuild(keepingOutgoing: _outgoing != nil)
    }

    /// The theme the top item's views were made in. The window the bar moves to can have another.
    private var _builtTheme: UITheme?

    /// Recreates the top item's views. With `keepingOutgoing`, the outgoing views (in a transition) stay.
    func _rebuild(keepingOutgoing: Bool = false) {
        if !keepingOutgoing, let outgoing = _outgoing {
            outgoing.remove(keeping: nil)
            _outgoing = nil
        }
        _builtTheme = traitCollection.theme
        let old = _content
        _content = nil
        let appearance = _appliedAppearance ?? _resolvedAppearance()
        _promptLabel.text = topItem?.prompt
        _promptLabel.isHidden = topItem?.prompt == nil
        _promptLabel.textColor = appearance.titleTextAttributes[.foregroundColor] as? UIColor ?? .label
        guard let item = topItem else {
            old?.remove(keeping: nil)
            return
        }
        let content = _NavigationBarContent(item: item, backItem: backItem, bar: self, appearance: appearance,
                                            largeTitle: _wantsLargeTitle(for: item, below: Array(_items.dropLast())),
                                            dark: traitCollection.userInterfaceStyle == .dark,
                                            largeTitleClip: _largeTitleClip, searchClip: _searchClip)
        old?.remove(keeping: content)
        _content = content
        // A view the old content shared (a custom view, a title view) may have been fading out with it.
        if !keepingOutgoing { UIView.performWithoutAnimation { content.setAlpha(1, titleOffset: 0) } }
        setNeedsLayout()
    }

    func _backButtonTapped() {
        if let action = topItem?.backAction {
            action._perform(sender: self)
            return
        }
        if let controller = _controller {
            controller._popFromBackButton()
        } else {
            popItem(animated: true)
        }
    }

    // MARK: Layout

    open override func layoutSubviews() {
        super.layoutSubviews()
        if _appearanceDirty { _appearanceChanged() }
        var g = _geometry ?? _standaloneGeometry()
        // A bar on its own reaches up behind the status bar when its delegate attaches it to the top.
        if _geometry == nil { g.extendsUp = barPosition == .topAttached ? max(0, frame.minY) : 0 }
        _background.frame = CGRect(x: 0, y: -g.extendsUp, width: bounds.width, height: bounds.height + g.extendsUp)
        let width = bounds.width
        _promptLabel.frame = CGRect(x: 0, y: 4, width: width, height: max(0, g.prompt - 8))
        let rowY = g.prompt
        let rowHeight = g.rowHidden ? 0 : g.row
        let largeY = rowY + rowHeight
        _largeTitleClip.frame = CGRect(x: 0, y: largeY, width: width, height: g.large)
        _searchClip.frame = CGRect(x: 0, y: largeY + g.large, width: width, height: g.search)
        let adjustment = titleVerticalPositionAdjustment(for: _isCompact ? .compact : .default)
        for content in [_outgoing, _content].compactMap({ $0 }) {
            content.layout(in: self, rowY: rowY, rowHeight: g.row, rowHidden: g.rowHidden, large: g.large, largeFull: g.largeFull,
                           search: g.search, searchFull: g.searchFull, titleAdjustment: adjustment)
        }
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _applyAppearance(animated: false)
        // Another theme or text size can change the bar's height.
        _contentChanged()
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        _applyAppearance(animated: false)
        if _builtTheme != traitCollection.theme { _contentChanged() } else if _BarItemAppearance.isUsed { _rebuild() }
    }

    /// A right-to-left bar mirrors its row: the back button and left items start at the right edge.
    open override var semanticContentAttribute: UISemanticContentAttribute {
        didSet { if semanticContentAttribute != oldValue { setNeedsLayout() } }
    }

    /// The bar's own touch-free background parts don't take touches; the rest of the bar does, so taps on it
    /// don't reach the content behind.
    open override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0.01, isUserInteractionEnabled, self.point(inside: point, with: event) else { return nil }
        return super.hitTest(point, with: event) ?? self
    }

    // MARK: @generated stubs begin UINavigationBar
    // MARK: @generated stubs end
}

// MARK: - The views for one item

/// The views a navigation bar shows for its top item: the back button, the bar button items, the title (or
/// title view) with its subtitle, the large title and the search bar.
@MainActor final class _NavigationBarContent {
    let item: UINavigationItem
    private(set) var backButton: _BackButton?
    private(set) var leftViews: [(UIView?, CGFloat)] = []
    private(set) var rightViews: [(UIView?, CGFloat)] = []
    let titleLabel = UILabel()
    private(set) var subtitleLabel: UILabel?
    private(set) var titleView: UIView?
    private(set) var subtitleView: UIView?
    let largeTitleLabel = UILabel()
    private(set) var largeSubtitleLabel: UILabel?
    private(set) var largeSubtitleView: UIView?
    private(set) var searchBar: UIView?
    private let showsLargeTitle: Bool
    private var items: [UIBarButtonItem] = []
    private var backTitles: [String?] = []
    private var titleOffset: CGFloat = 0
    /// Whether the small title is showing (it hides while the large title is out).
    private var showsSmallTitle = true
    /// The alpha a transition gave the views.
    private var contentAlpha: CGFloat = 1
    /// The row's views that an active search hid.
    private var hiddenForSearch: [UIView]?
    /// Whether the bar lays out right to left.
    private var mirrored = false
    // The labels' natural widths, measured once: their text doesn't change, and the bar lays out at every
    // step of a collapse. The labels are framed to their text (a label doesn't align attributed text).
    private lazy var titleWidth = titleLabel.intrinsicContentSize.width.rounded(.up)
    private lazy var subtitleWidth = (subtitleLabel?.intrinsicContentSize.width ?? 0).rounded(.up)
    private lazy var largeTitleWidth = largeTitleLabel.intrinsicContentSize.width.rounded(.up)
    private lazy var largeSubtitleWidth = (largeSubtitleLabel?.intrinsicContentSize.width ?? 0).rounded(.up)

    private weak var host: UINavigationBar?
    private let style: UITheme.Controls.NavigationBar

    init(item: UINavigationItem, backItem: UINavigationItem?, bar: UINavigationBar, appearance: UINavigationBarAppearance,
         largeTitle: Bool, dark: Bool, largeTitleClip: UIView, searchClip: UIView) {
        self.item = item
        host = bar
        showsLargeTitle = largeTitle
        let style = bar._style
        self.style = style

        // Title
        var titleAttributes: [NSAttributedString.Key: Any] = [.font: style.title._font,
                                                              .foregroundColor: UIColor.label]
        titleAttributes.merge(appearance.titleTextAttributes) { _, new in new }
        titleLabel.attributedText = NSAttributedString(string: item._displayTitle ?? "", attributes: titleAttributes)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.textAlignment = .center
        titleLabel.accessibilityTraits = [.staticText, .header]
        if let tv = item.titleView {
            titleView = tv
            titleLabel.isHidden = true
            bar.addSubview(tv)
        } else {
            bar.addSubview(titleLabel)
            _NavigationItemRename.attach(to: titleLabel, item: item)
        }
        if let sv = item.subtitleView {
            subtitleView = sv
            bar.addSubview(sv)
        } else if let subtitle = item._displaySubtitle, item.titleView == nil {
            let label = UILabel()
            var attributes: [NSAttributedString.Key: Any] = [.font: style.subtitle._font, .foregroundColor: UIColor.secondaryLabel]
            attributes.merge(appearance.subtitleTextAttributes) { _, new in new }
            label.attributedText = NSAttributedString(string: subtitle, attributes: attributes)
            label.textAlignment = .center
            label.lineBreakMode = .byTruncatingTail
            subtitleLabel = label
            bar.addSubview(label)
        }

        // Large title
        var largeAttributes: [NSAttributedString.Key: Any] = [.font: style.largeTitle._font,
                                                              .foregroundColor: UIColor.label]
        largeAttributes.merge(appearance.largeTitleTextAttributes) { _, new in new }
        largeTitleLabel.attributedText = NSAttributedString(string: item._displayLargeTitle ?? "", attributes: largeAttributes)
        largeTitleLabel.lineBreakMode = .byTruncatingTail
        largeTitleLabel.adjustsFontSizeToFitWidth = false
        largeTitleLabel.accessibilityTraits = [.staticText, .header]
        if largeTitle {
            largeTitleClip.addSubview(largeTitleLabel)
            if let v = item.largeSubtitleView {
                largeSubtitleView = v
                largeTitleClip.addSubview(v)
            } else if let subtitle = item._displayLargeSubtitle {
                let label = UILabel()
                var attributes: [NSAttributedString.Key: Any] = [.font: style.largeSubtitle._font, .foregroundColor: UIColor.secondaryLabel]
                attributes.merge(appearance.largeSubtitleTextAttributes) { _, new in new }
                label.attributedText = NSAttributedString(string: subtitle, attributes: attributes)
                largeSubtitleLabel = label
                largeTitleClip.addSubview(label)
            }
        }

        // Back button
        let leading = item._leadingItems
        if let back = backItem, !item.hidesBackButton, leading.isEmpty || item.leftItemsSupplementBackButton {
            let button = _BackButton(type: .system)
            let explicit = back.backBarButtonItem?.title ?? back.backButtonTitle
            let full: String?
            // Like the back title, the display mode is the back item's (the controller the button returns to).
            switch back.backButtonDisplayMode {
            case .minimal: full = nil
            case .generic: full = explicit ?? "Back"
            default: full = explicit ?? back._displayTitle.flatMap { $0.isEmpty ? nil : $0 } ?? "Back"
            }
            // iOS shortens a back title that doesn't fit to "Back", then to the chevron alone.
            // Themes whose back button is an image alone still show a title that the app sets.
            // In glass, iOS 26 shows the chevron alone, even with a title that the app sets.
            let shown = style.glass == nil && (style.showsBackTitle || explicit != nil) ? full : nil
            backTitles = [shown, shown == nil || shown == "Back" || back.backButtonDisplayMode == .generic ? nil : "Back", nil]
            backTitles = backTitles.enumerated().filter { $0.offset == 0 || $0.element != backTitles[$0.offset - 1] }.map(\.element)
            if let t = shown, t.isEmpty { backTitles = [nil] }
            var backAttributes: [NSAttributedString.Key: Any] = [.font: style.buttons.title._font]
            backAttributes.merge(appearance.backButtonAppearance._titleAttributes(for: .normal)) { _, new in new }
            // A back button is a bar button item too, for its class's appearance proxies.
            let backItem = back.backBarButtonItem ?? UIBarButtonItem()
            backAttributes.merge(backItem._appearanceTitleAttributes(for: .normal, in: bar)) { _, new in new }
            if let own = back.backBarButtonItem?.titleTextAttributes(for: .normal) { backAttributes.merge(own) { _, new in new } }
            button._titleAttributes = backAttributes
            button._indicator = appearance._hasCustomBackIndicator ? appearance.backIndicatorImage : _BarGlyphs.backIndicator(style.backIndicator)
            button._icon = style.leadingIcon
            button._padding = style.backPadding
            button._glass = style.glass
            if let tint = backItem.tintColor ?? backItem._appearanceValue(in: bar, { (proxy: UIBarButtonItem) in proxy.tintColor }) {
                button.tintColor = tint
                button._hasItemTint = true
            }
            button._titleAdjustment = backItem._shownBackButtonTitleAdjustment(in: bar) ?? appearance.backButtonAppearance.normal.titlePositionAdjustment
            for state in [UIControl.State.normal, .highlighted, .disabled] {
                if let image = backItem._shownBackButtonBackgroundImage(for: state, in: bar) { button.setBackgroundImage(image, for: state) }
            }
            button._setTitle(backTitles.first ?? nil)
            button.addAction(UIAction { [weak bar] _ in bar?._backButtonTapped() }, for: .touchUpInside)
            button.accessibilityLabelBlock = { [weak button] in
                // As on iOS: the title, without the chevron; "Back" for the chevron alone.
                let t = button?._title ?? ""
                return t.isEmpty ? (full ?? "Back") : t
            }
            backButton = button
            bar.addSubview(button)
        }

        // Bar button items
        func views(_ items: [UIBarButtonItem], icon: UITheme.StyleColor) -> [(UIView?, CGFloat)] {
            // Hidden items stay hosted, so showing one again rebuilds the bar.
            for barItem in items {
                self.items.append(barItem)
                barItem._host = bar
            }
            return items.filter { !$0.isHidden }.map { barItem in
                if barItem._isSpace { return (nil, barItem._isFixedSpace ? barItem.width : 0) }
                let buttonAppearance = barItem.style == .prominent ? appearance.prominentButtonAppearance : appearance.buttonAppearance
                let v = barItem._makeView(appearance: buttonAppearance, dark: dark, traits: bar.traitCollection, icon: icon)
                bar.addSubview(v)
                return (v, 0)
            }
        }
        leftViews = views(leading, icon: style.leadingIcon)
        rightViews = views(item._trailingItems, icon: style.buttons.icon)
        if let glass = style.glass {
            leftGroups = Self.glassGroups(leftViews, glass: glass, bar: bar)
            rightGroups = Self.glassGroups(rightViews, glass: glass, bar: bar)
        }

        // Search
        if let controller = item.searchController {
            let sb = controller.searchBar
            searchBar = sb
            searchClip.addSubview(sb)
        }
    }

    func contains(_ barItem: UIBarButtonItem) -> Bool { items.contains { $0 === barItem } }

    // MARK: Glass

    /// Items that share a glass capsule, and the space before the next capsule (a fixed or flexible space item's).
    struct GlassGroup {
        var views: [UIView]
        let capsule: _GlassCapsuleView
        var inset: CGFloat
        var spaceAfter: CGFloat = 0
    }
    private var leftGroups: [GlassGroup] = []
    private var rightGroups: [GlassGroup] = []

    /// Splits the items into capsules as iOS 26 does: images (and custom views) side by side share one, each title or
    /// prominent item has its own, and a space item ends a capsule.
    private static func glassGroups(_ views: [(UIView?, CGFloat)], glass: UITheme.Controls.GlassButtons, bar: UINavigationBar) -> [GlassGroup] {
        var groups: [GlassGroup] = []
        var joinable = false
        func isImage(_ v: UIView) -> Bool { (v as? _BarButton).map { $0._isImageItem && $0._item?.style != .prominent } ?? true }
        for (view, space) in views {
            guard let view else {
                if !groups.isEmpty { groups[groups.count - 1].spaceAfter += space }
                joinable = false
                continue
            }
            let image = isImage(view)
            if joinable, image, groups[groups.count - 1].views.allSatisfy(isImage) {
                groups[groups.count - 1].views.append(view)
            } else {
                let capsule = _GlassCapsuleView()
                capsule.apply(fill: glass.background, outline: glass.outline, shadow: glass.shadow)
                if let button = view as? _BarButton, button._item?.style == .prominent {
                    // The tint behind a white title or image.
                    capsule._fill = button.tintColor
                    button.tintColor = glass.prominentContent.dynamic
                }
                bar.insertSubview(capsule, belowSubview: view)
                groups.append(GlassGroup(views: [view], capsule: capsule, inset: image ? glass.imageInset : glass.titleInset))
            }
            joinable = true
        }
        return groups
    }

    /// The width of an item's visible content in a capsule. A custom view that has a size of its own is that size there,
    /// as on iOS 26, whatever its frame.
    private static func glassContentSize(of view: UIView, height: CGFloat) -> CGSize {
        if let button = view as? _BarButton { return CGSize(width: button._contentWidth, height: height) }
        let intrinsic = view.intrinsicContentSize
        if view.translatesAutoresizingMaskIntoConstraints, intrinsic.width > 0, intrinsic.height > 0 {
            return CGSize(width: intrinsic.width, height: min(intrinsic.height, height))
        }
        return _BarLayout.fittingSize(of: view, height: height)
    }

    /// Lays out capsules from `x`, rightwards or leftwards, in the row's top `size` points. Returns the far edge of
    /// the last capsule.
    private func layoutGlass(_ groups: [GlassGroup], from x: CGFloat, leftwards: Bool, y: CGFloat, size: CGFloat,
                             glass: UITheme.Controls.GlassButtons) -> CGFloat {
        var edge = x
        for (index, group) in groups.enumerated() {
            let contentHeight = size - 2 * glass.touchInset
            let sizes = group.views.map { Self.glassContentSize(of: $0, height: contentHeight) }
            let content = sizes.reduce(0) { $0 + $1.width } + glass.imageSpacing * CGFloat(max(0, sizes.count - 1))
            let width = max(size, content + 2 * group.inset)
            let start = leftwards ? edge - width : edge
            group.capsule.frame = CGRect(x: start, y: y, width: width, height: size)
            // In order from the capsule's leading end: the views are listed from the trailing end going leftwards.
            var cx = start + (width - content) / 2
            let ordered = leftwards ? Array(zip(group.views, sizes).reversed()) : Array(zip(group.views, sizes))
            for (view, contentSize) in ordered {
                if view is _BarButton {
                    let pad = max((glass.minimumTouchWidth - contentSize.width) / 2, group.inset - glass.touchInset)
                    view.frame = CGRect(x: cx - pad, y: y + glass.touchInset, width: contentSize.width + 2 * pad, height: contentHeight)
                } else {
                    view.frame = CGRect(x: cx, y: y + (size - contentSize.height) / 2, width: contentSize.width, height: contentSize.height)
                }
                cx += contentSize.width + glass.imageSpacing
            }
            edge = leftwards ? start : start + width
            if index < groups.count - 1 { edge += (leftwards ? -1 : 1) * (glass.spacing + group.spaceAfter) }
        }
        return edge
    }

    private var allViews: [UIView] {
        var v: [UIView] = [titleLabel, largeTitleLabel] + (leftGroups + rightGroups).map(\.capsule)
        v += [backButton, subtitleLabel, titleView, subtitleView, largeSubtitleLabel, largeSubtitleView].compactMap { $0 }
        v += leftViews.compactMap(\.0) + rightViews.compactMap(\.0)
        return v
    }

    /// Fades the views; the titles slide by `titleOffset` as they fade.
    func setAlpha(_ alpha: CGFloat, titleOffset: CGFloat) {
        contentAlpha = alpha
        for v in allViews where v !== titleLabel && v !== subtitleLabel && v !== titleView { v.alpha = alpha }
        let small = showsSmallTitle ? alpha : 0
        titleLabel.alpha = small
        subtitleLabel?.alpha = small
        titleView?.alpha = alpha
        searchBar?.alpha = alpha
        let dx = (titleOffset - self.titleOffset) * (mirrored ? -1 : 1)
        self.titleOffset = titleOffset
        for v in [titleLabel, largeTitleLabel] + [subtitleLabel, titleView, largeSubtitleLabel].compactMap({ $0 }) {
            v.center.x += dx
        }
    }

    /// Takes the views out of the bar, except those `other` uses too (a custom view or title view shared by two items).
    func remove(keeping other: _NavigationBarContent?) {
        let kept = other.map { Set($0.allViews.map(ObjectIdentifier.init) + ($0.searchBar.map { [ObjectIdentifier($0)] } ?? [])) } ?? []
        for v in allViews + (searchBar.map { [$0] } ?? []) where !kept.contains(ObjectIdentifier(v)) {
            if v.superview != nil { v.removeFromSuperview() }
        }
        for barItem in items where barItem._host === host && !(other?.contains(barItem) ?? false) {
            barItem._host = nil
        }
    }

    func layout(in bar: UINavigationBar, rowY: CGFloat, rowHeight: CGFloat, rowHidden: Bool, large: CGFloat, largeFull: CGFloat,
                search: CGFloat, searchFull: CGFloat, titleAdjustment: CGFloat) {
        let width = bar.bounds.width
        // Laid out left to right, then mirrored for a right-to-left bar (so the safe area's sides swap first).
        mirrored = bar.effectiveUserInterfaceLayoutDirection == .rightToLeft
        var safe = bar.safeAreaInsets
        if mirrored { swap(&safe.left, &safe.right) }
        let margin = style.glass?.margin ?? _BarLayout.margin(width: width, style.buttons), itemSpacing = style.buttons.spacing
        // In glass, the items and the title are in the row's top part, as high as the capsules.
        let rowHeight = style.glass.map { min(rowHeight, $0.size) } ?? rowHeight
        // While search hides the row, its views hide (and come back as they were).
        if rowHidden && hiddenForSearch == nil {
            let row = allViews.filter { $0.superview === bar && !$0.isHidden }
            for v in row { v.isHidden = true }
            hiddenForSearch = row
        } else if !rowHidden, let hidden = hiddenForSearch {
            for v in hidden { v.isHidden = false }
            hiddenForSearch = nil
        }

        // The title's natural width decides how much room the back button has.
        let titleSize: CGSize = titleView.map { _BarLayout.fittingSize(of: $0, height: rowHeight) }
            ?? CGSize(width: max(titleWidth, subtitleWidth), height: rowHeight)
        let leading: Bool
        switch item.titleAlignment {
        case .leading: leading = true
        case .center: leading = item.style != .navigator
        default: leading = item.style != .navigator || style.titleAlignment == .leading && titleView == nil
        }

        // Right items, from the trailing edge.
        var right = width - safe.right - margin
        var left = safe.left + margin
        if let glass = style.glass {
            if !rightGroups.isEmpty {
                right = layoutGlass(rightGroups, from: right, leftwards: true, y: rowY, size: rowHeight, glass: glass) - glass.titleSpacing + 8
            }
            if let back = backButton {
                back._setTitle(nil)
                back.frame = CGRect(x: safe.left + margin, y: rowY, width: rowHeight, height: rowHeight)
                left = back.frame.maxX + (leftGroups.isEmpty ? 0 : glass.spacing)
            }
            if !leftGroups.isEmpty { left = layoutGlass(leftGroups, from: left, leftwards: false, y: rowY, size: rowHeight, glass: glass) }
            if backButton != nil || !leftGroups.isEmpty { left += glass.titleSpacing }
        }
        for (v, space) in style.glass == nil ? rightViews : [] {
            if let v {
                right = _BarLayout.place(v, at: right, leftwards: true, y: rowY, height: rowHeight) - itemSpacing
            } else {
                right -= space
            }
        }
        if style.glass == nil, rightViews.contains(where: { $0.0 != nil }) { right += itemSpacing }

        // Back button, then left items.
        if style.glass == nil, let back = backButton {
            let x = safe.left + style.backMargin
            let room = leading ? width / 2 : (width - titleSize.width) / 2 - x - 6
            var chosen = backTitles.last ?? nil
            for t in backTitles where back._width(for: t) <= room { chosen = t; break }
            back._setTitle(chosen)
            back.frame = CGRect(x: x, y: rowY, width: back._width(for: chosen), height: rowHeight)
            left = back.frame.maxX + (leftViews.isEmpty ? style.backSpacing - 8 : itemSpacing / 2)
        }
        for (v, space) in style.glass == nil ? leftViews : [] {
            if let v {
                left = _BarLayout.place(v, at: left, leftwards: false, y: rowY, height: rowHeight) + itemSpacing
            } else {
                left += space
            }
        }
        if style.glass == nil {
            if leftViews.contains(where: { $0.0 != nil }) { left -= itemSpacing - 8 }
            if backButton == nil && leftViews.isEmpty { left = safe.left + margin }
        }

        // Title: centered in the bar unless that overlaps the items, then in the room between them.
        let room = max(0, right - 8 - left)
        let w = min(titleSize.width, room)
        var x = leading ? left + (backButton == nil && leftViews.isEmpty || style.glass != nil ? 0 : 8) : (width - w) / 2
        if !leading { x = min(max(x, left), right - 8 - w) }
        let y = rowY + titleAdjustment
        if let tv = titleView {
            let h = min(titleSize.height, rowHeight)
            let subtitleHeight: CGFloat = subtitleView.map { _BarLayout.fittingSize(of: $0, height: 20).height } ?? 0
            tv.frame = CGRect(x: x, y: y + (rowHeight - h - subtitleHeight) / 2, width: w, height: h)
            if let sv = subtitleView { sv.frame = CGRect(x: x, y: tv.frame.maxY, width: w, height: subtitleHeight) }
        } else {
            // Each line is as wide as its text: centered over the other, or both from the leading edge.
            func line(_ natural: CGFloat, y: CGFloat, height: CGFloat) -> CGRect {
                let lw = min(natural, w)
                return CGRect(x: leading ? x : x + (w - lw) / 2, y: y, width: lw, height: height)
            }
            let textTop = y + rowHeight / 2 - ((style.titleLineHeight + 16) / 2).rounded(.up)
            if let sub = subtitleLabel {
                titleLabel.frame = line(titleWidth, y: textTop, height: style.titleLineHeight)
                sub.frame = line(subtitleWidth, y: textTop + style.titleLineHeight, height: 16)
            } else if let sv = subtitleView {
                let s = _BarLayout.fittingSize(of: sv, height: 20)
                titleLabel.frame = line(titleWidth, y: textTop, height: style.titleLineHeight)
                sv.frame = CGRect(x: x + (w - s.width) / 2, y: titleLabel.frame.maxY, width: s.width, height: s.height)
            } else {
                titleLabel.frame = line(titleWidth, y: y, height: rowHeight)
            }
        }
        // Titles keep the transition's offset.
        if titleOffset != 0 {
            for v in [titleLabel] + [subtitleLabel, titleView].compactMap({ $0 }) { v.center.x += titleOffset }
        }

        // Large title: bottom-aligned in its area, sliding up as the area collapses.
        if showsLargeTitle {
            let subtitleHeight: CGFloat = largeFull > style.largeTitleHeight ? 20 : 0
            let top = large - largeFull
            let available = max(0, width - safe.left - safe.right - 2 * margin)
            largeTitleLabel.frame = CGRect(x: safe.left + margin + titleOffset, y: top + style.largeTitleTop,
                                           width: min(largeTitleWidth, available), height: style.largeTitleLineHeight)
            if let label = largeSubtitleLabel ?? largeSubtitleView {
                label.frame = CGRect(x: largeTitleLabel.frame.minX, y: top + style.largeSubtitleTop,
                                     width: largeSubtitleLabel != nil ? min(largeSubtitleWidth, available) : available,
                                     height: subtitleHeight)
            }
        }
        backButton?._isMirrored = mirrored
        if mirrored {
            for v in allViews where v.superview != nil { v.frame.origin.x = width - v.frame.maxX }
        }
        // The small title shows once the large one has scrolled away (or while search hides the bar).
        let wantsSmall = !showsLargeTitle || large <= 0.5
        if wantsSmall != showsSmallTitle {
            showsSmallTitle = wantsSmall
            let target: CGFloat = wantsSmall ? contentAlpha : 0
            if bar.window != nil {
                UIView.animate(withDuration: 0.15, delay: 0, options: [.allowUserInteraction]) {
                    self.titleLabel.alpha = target
                    self.subtitleLabel?.alpha = target
                }
            } else {
                titleLabel.alpha = target
                subtitleLabel?.alpha = target
            }
        }

        // Search bar: fills its area, fading as it collapses.
        if let sb = searchBar, sb.superview != nil {
            let top = search - searchFull
            sb.frame = CGRect(x: safe.left + 8, y: top, width: max(0, width - safe.left - safe.right - 16), height: searchFull)
            sb.alpha = searchFull > 0 ? max(0, min(1, (search - searchFull / 2) / (searchFull / 2))) : 0
        }
    }
}

/// The back button: the back indicator (iOS's chevron or Material's arrow) and, where the theme or the app has one, a title.
final class _BackButton: UIButton {
    var _indicator: UIImage = _BarGlyphs.backChevron { didSet { widths = [:] } }
    var _titleAttributes: [NSAttributedString.Key: Any] = [:] { didSet { widths = [:] } }
    /// The widths measured for the titles tried: the bar asks for them at every layout as it collapses.
    private var widths: [String: CGFloat] = [:]
    private(set) var _title: String?
    /// Moves the title, without changing the button's width.
    var _titleAdjustment = UIOffset.zero
    /// In a right-to-left bar the chevron points right and sits at the button's right end.
    var _isMirrored = false { didSet { if _isMirrored != oldValue { setNeedsLayout() } } }
    private let indicatorView = UIImageView()
    private let label = UILabel()
    private static let gap: CGFloat = 6
    /// Around the content. Without any, the chevron begins at the button's edge.
    var _padding: CGFloat = 0 { didSet { widths = [:] } }
    /// The color where the app sets no tint.
    var _icon = UITheme.StyleColor.tint
    /// iOS 26's glass circle behind the chevron.
    var _glass: UITheme.Controls.GlassButtons? {
        didSet {
            guard let _glass else { capsule?.removeFromSuperview(); capsule = nil; return }
            let view = capsule ?? _GlassCapsuleView()
            view.apply(fill: _glass.background, outline: _glass.outline, shadow: _glass.shadow)
            if capsule == nil { insertSubview(view, at: 0) }
            capsule = view
            setNeedsLayout()
        }
    }
    private var capsule: _GlassCapsuleView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(indicatorView)
        addSubview(label)
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    func _setTitle(_ title: String?) {
        guard title != _title || indicatorView.image == nil else { return }
        _title = title
        indicatorView.image = _indicator.renderingMode == .alwaysOriginal ? _indicator : _indicator.withRenderingMode(.alwaysTemplate)
        label.attributedText = title.map { NSAttributedString(string: $0, attributes: _titleAttributes) }
        label.isHidden = title == nil
        setNeedsLayout()
    }

    /// The button's width with `title`.
    func _width(for title: String?) -> CGFloat {
        if let _glass, title == nil { return _glass.size }
        let indicator = _indicator.size.width
        let slack = _padding > 0 ? 2 * _padding : title == nil ? 8 : 4
        guard let title else { return indicator + slack }
        if let known = widths[title] { return known }
        let text = NSAttributedString(string: title, attributes: _titleAttributes).size().width.rounded(.up)
        widths[title] = indicator + Self.gap + text + slack
        return indicator + Self.gap + text + slack
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = _indicator.size
        capsule?.frame = bounds
        // By bounds and center: mirrored, the chevron is flipped by its transform. In a glass circle it's in the middle.
        indicatorView.bounds = CGRect(origin: .zero, size: size)
        indicatorView.center = _glass != nil && _title == nil ? CGPoint(x: bounds.midX, y: bounds.midY)
            : CGPoint(x: _isMirrored ? bounds.width - _padding - size.width / 2 : _padding + size.width / 2, y: bounds.height / 2)
        indicatorView.transform = _isMirrored ? CGAffineTransform(scaleX: -1, y: 1) : .identity
        let labelWidth = max(0, bounds.width - 2 * _padding - size.width - Self.gap)
        // Without padding the button is 4 points wider than its content; mirrored, that slack is on the left of the title.
        let slack = _isMirrored && _padding == 0 ? min(4, labelWidth) : 0
        label.frame = CGRect(x: _padding + (_isMirrored ? slack : size.width + Self.gap) + _titleAdjustment.horizontal, y: _titleAdjustment.vertical, width: labelWidth - slack, height: bounds.height)
        let color = isEnabled ? _color : UIColor.tertiaryLabel
        indicatorView.tintColor = color
        if _titleAttributes[.foregroundColor] == nil { label.textColor = color }
        var layerFrame = bounds.insetBy(dx: -6, dy: 2) // past the chevron, which begins at the button's edge
        if _padding > 0 {
            let height = min(bounds.height, traitCollection.theme._control(\.button).medium.height)
            layerFrame = bounds.insetBy(dx: _title == nil ? (bounds.width - height) / 2 : 0, dy: (bounds.height - height) / 2)
        }
        _stateLayer?.layout(layerFrame, cornerRadius: min(layerFrame.width, layerFrame.height) / 2)
        let alpha = _pressedContentAlpha
        indicatorView.alpha = alpha
        label.alpha = alpha
    }

    /// Whether the back item (or its appearance proxy) gives the button a tint of its own.
    var _hasItemTint = false
    private var _color: UIColor? {
        // In glass, iOS 26 draws the chevron in the label color whatever the bar's tint (measured on an iOS 27
        // simulator); a tint on the back item itself still colors it.
        if _glass != nil, !_hasItemTint { return (_icon == .tint ? UITheme.StyleColor(\.label) : _icon).resolved(with: traitCollection) }
        return _icon != .tint && tintColor === UIColor.tintColor ? _icon.resolved(with: traitCollection) : tintColor
    }

    /// The state layer's color too.
    override func _defaultTitleColor(for state: UIControl.State) -> UIColor? {
        state.contains(.disabled) ? super._defaultTitleColor(for: state) : _color
    }

    override func _controlStateDidChange() {
        super._controlStateDidChange()
        setNeedsLayout()
    }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        setNeedsLayout()
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize { CGSize(width: _width(for: _title), height: _glass?.size ?? 44) }
}
