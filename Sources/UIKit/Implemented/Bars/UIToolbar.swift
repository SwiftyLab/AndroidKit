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

/// A toolbar: a row of bar button items, with flexible and fixed spaces, in the theme's measurements
/// (`UITheme.Controls.Toolbar`): 44 points high on iOS (32 in compact height), 64 in Material.
/// A navigation controller's toolbar extends its background down behind the home indicator.
@preconcurrency @MainActor open class UIToolbar: UIView, UIBarPositioning, _BarItemHost {
    weak var _controller: UINavigationController?
    let _background = _BarBackgroundView()
    /// How far the background reaches below the toolbar (behind the home indicator).
    var _extendsDown: CGFloat = 0 { didSet { if _extendsDown != oldValue { setNeedsLayout() } } }
    private var _views: [(view: UIView?, item: UIBarButtonItem)] = []

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _toolbarSetup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _toolbarSetup()
    }

    private func _toolbarSetup() {
        _background.shadowAtTop = true
        addSubview(_background)
        _watch(_standardAppearance)
        _applyAppearance(animated: false)
    }

    open weak var delegate: (any UIToolbarDelegate)? { didSet { _applyAppearance(); setNeedsLayout() } }

    open var barPosition: UIBarPosition {
        if _controller != nil { return .bottom }
        if let delegate, let p = _OptionalRequirement.probe({ delegate.position(for: self) }) { return p }
        return .bottom
    }

    // MARK: Items

    open var items: [UIBarButtonItem]? {
        didSet { _rebuild() }
    }

    open func setItems(_ items: [UIBarButtonItem]?, animated: Bool) {
        guard animated, window != nil, !UIAccessibility.isReduceMotionEnabled else {
            self.items = items
            return
        }
        let old = _views.compactMap(\.view)
        let oldItems = _views.map(\.item)
        _views = []
        self.items = items
        let kept = Set(_views.compactMap { $0.view.map(ObjectIdentifier.init) })
        let incoming = _views.compactMap(\.view).filter { v in !old.contains { $0 === v } }
        for v in incoming { v.alpha = 0 }
        // The old views stay until they've faded.
        let leaving = old.filter { !kept.contains(ObjectIdentifier($0)) }
        for v in leaving where v.superview == nil { addSubview(v) }
        UIView.animate(withDuration: 0.25, animations: {
            for v in incoming { v.alpha = 1 }
            for v in leaving { v.alpha = 0 }
        }, completion: { _ in
            for v in leaving where v.superview === self { v.removeFromSuperview(); v.alpha = 1 }
            for item in oldItems where !(self.items ?? []).contains(where: { $0 === item }) && item._host === self { item._host = nil }
        })
    }

    func _barItemDidChange(_ item: UIBarButtonItem) {
        // Hidden items have no entry in `_views`, but showing one again needs a rebuild too.
        guard (items ?? []).contains(where: { $0 === item }) else { return }
        _rebuild()
    }

    /// The theme the items' views were made in.
    private var _builtTheme: UITheme?

    private func _rebuild() {
        _builtTheme = traitCollection.theme
        let old = _views
        _views = []
        let appearance = _resolvedAppearance()
        let dark = traitCollection.userInterfaceStyle == .dark
        for item in items ?? [] {
            item._host = self
            if item.isHidden { continue }
            if item._isSpace { _views.append((nil, item)); continue }
            let buttonAppearance = item.style == .prominent ? appearance.prominentButtonAppearance : appearance.buttonAppearance
            let v = item._makeView(appearance: buttonAppearance, dark: dark, traits: traitCollection, style: \.toolbar.buttons)
            addSubview(v)
            _views.append((v, item))
        }
        let kept = Set(_views.compactMap { $0.view.map(ObjectIdentifier.init) })
        for (v, item) in old {
            if let v, !kept.contains(ObjectIdentifier(v)), v.superview === self { v.removeFromSuperview() }
            if !(items ?? []).contains(where: { $0 === item }), item._host === self { item._host = nil }
        }
        setNeedsLayout()
    }

    // MARK: Appearance

    private var _standardAppearance = UIToolbarAppearance()
    open var standardAppearance: UIToolbarAppearance {
        get { _standardAppearance }
        set {
            _standardAppearance = newValue.copy(); _watch(_standardAppearance); _appearanceChanged()
            _appearanceDidSet(.toolbarStandard, \UIToolbar.standardAppearance)
        }
    }
    open var compactAppearance: UIToolbarAppearance? {
        didSet {
            if let a = compactAppearance { compactAppearance = a.copy(); _watch(compactAppearance) }; _appearanceChanged()
            _appearanceDidSet(.toolbarCompact, \UIToolbar.compactAppearance)
        }
    }
    open var scrollEdgeAppearance: UIToolbarAppearance? {
        didSet {
            if let a = scrollEdgeAppearance { scrollEdgeAppearance = a.copy(); _watch(scrollEdgeAppearance) }; _appearanceChanged()
            _appearanceDidSet(.toolbarScrollEdge, \UIToolbar.scrollEdgeAppearance)
        }
    }
    open var compactScrollEdgeAppearance: UIToolbarAppearance? {
        didSet {
            if let a = compactScrollEdgeAppearance { compactScrollEdgeAppearance = a.copy(); _watch(compactScrollEdgeAppearance) }
            _appearanceChanged()
            _appearanceDidSet(.toolbarCompactScrollEdge, \UIToolbar.compactScrollEdgeAppearance)
        }
    }

    /// As for navigation bars: the toolbar's own copies are watched, and changing one restyles the toolbar.
    private func _watch(_ appearance: UIToolbarAppearance?) {
        appearance?._onChange = { [weak self] in
            guard let self else { return }
            self._appearanceDirty = true
            self.setNeedsLayout()
        }
    }

    private var _appearanceDirty = false

    open var barStyle: UIBarStyle = .default {
        didSet {
            if barStyle != .default { _standardAppearance.backgroundColor = UIColor(white: 0.07, alpha: isTranslucent ? 0.9 : 1) }
            else if barTintColor == nil { _legacyBackground() }
            _appearanceChanged()
            _appearanceDidSet(.toolbarStyle, \UIToolbar.barStyle)
        }
    }
    open var isTranslucent = true {
        didSet {
            if barTintColor == nil && barStyle == .default { _legacyBackground() }
            _appearanceChanged()
            _controller?.viewIfLoaded?.setNeedsLayout()
            _appearanceDidSet(.toolbarTranslucent, \UIToolbar.isTranslucent)
        }
    }
    open var barTintColor: UIColor? {
        didSet {
            if let barTintColor { _standardAppearance.backgroundColor = barTintColor; _standardAppearance._usesMaterial = false }
            else { _legacyBackground() }
            _appearanceChanged()
            _appearanceDidSet(.toolbarTint, \UIToolbar.barTintColor)
        }
    }
    private func _legacyBackground() {
        if isTranslucent { _standardAppearance.backgroundColor = nil; _standardAppearance._usesMaterial = true }
        else { _standardAppearance.backgroundColor = .systemBackground; _standardAppearance._usesMaterial = false }
    }

    private var _backgroundImages: [String: UIImage] = [:]
    private var _shadowImages: [Int: UIImage] = [:]

    open func setBackgroundImage(_ backgroundImage: UIImage?, forToolbarPosition topOrBottom: UIBarPosition, barMetrics: UIBarMetrics) {
        _backgroundImages["\(topOrBottom.rawValue)/\(barMetrics.rawValue)"] = backgroundImage
        if barMetrics == .default {
            _standardAppearance.backgroundImage = backgroundImage
            if backgroundImage != nil { _standardAppearance._usesMaterial = false } else if barTintColor == nil { _legacyBackground() }
        }
        _appearanceChanged()
        _appearanceDidSet(_AppearanceKey(slot: .toolbarBackgroundImage, a: topOrBottom.rawValue, b: barMetrics.rawValue)) {
            ($0 as? UIToolbar)?.setBackgroundImage(backgroundImage, forToolbarPosition: topOrBottom, barMetrics: barMetrics)
        }
    }

    @discardableResult open func backgroundImage(forToolbarPosition topOrBottom: UIBarPosition, barMetrics: UIBarMetrics) -> UIImage? {
        _backgroundImages["\(topOrBottom.rawValue)/\(barMetrics.rawValue)"]
    }

    open func setShadowImage(_ shadowImage: UIImage?, forToolbarPosition topOrBottom: UIBarPosition) {
        _shadowImages[topOrBottom.rawValue] = shadowImage
        _standardAppearance.shadowImage = shadowImage
        _appearanceChanged()
        _appearanceDidSet(_AppearanceKey(slot: .toolbarShadowImage, a: topOrBottom.rawValue)) {
            ($0 as? UIToolbar)?.setShadowImage(shadowImage, forToolbarPosition: topOrBottom)
        }
    }

    @discardableResult open func shadowImage(forToolbarPosition topOrBottom: UIBarPosition) -> UIImage? { _shadowImages[topOrBottom.rawValue] }

    /// Whether the content above reaches its bottom edge here: the toolbar then uses its scroll edge appearance.
    var _atScrollEdge = true {
        didSet { if _atScrollEdge != oldValue { _applyAppearance(animated: window != nil) } }
    }

    private var _isCompact: Bool { traitCollection.verticalSizeClass == .compact }

    /// As for navigation bars: the compact appearance in compact height, and at the scroll edge the scroll edge
    /// appearance, by default the standard one, with a transparent background where the theme has it so.
    func _resolvedAppearance() -> UIToolbarAppearance {
        var standard = _standardAppearance
        if _isCompact, let compact = compactAppearance { standard = compact }
        guard _atScrollEdge else { return standard }
        if _isCompact, let edge = compactScrollEdgeAppearance { return edge }
        if let edge = scrollEdgeAppearance { return edge }
        if !isTranslucent || !_style.background.isClearAtScrollEdge { return standard }
        let transparent: UIToolbarAppearance = standard.copy()
        transparent.configureWithTransparentBackground()
        return transparent
    }

    private func _appearanceChanged() {
        _appearanceDirty = false
        _applyAppearance(animated: false)
        _rebuild()
    }

    func _applyAppearance(animated: Bool = false) {
        let appearance = _resolvedAppearance()
        _background.shadowAtTop = barPosition != .top && barPosition != .topAttached
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.2, delay: 0, options: [.allowUserInteraction]) { self._background.apply(appearance) }
        } else {
            UIView.performWithoutAnimation { _background.apply(appearance) }
        }
    }

    // MARK: Layout

    private var _style: UITheme.Controls.Toolbar { traitCollection.theme._control(\.toolbar) }

    var _rowHeight: CGFloat { _isCompact && traitCollection.userInterfaceIdiom != .pad ? _style.compactHeight : _style.height }

    open override func sizeThatFits(_ size: CGSize) -> CGSize { CGSize(width: size.width, height: _rowHeight) }
    open override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: _rowHeight) }

    open override func layoutSubviews() {
        super.layoutSubviews()
        if _appearanceDirty { _appearanceChanged() }
        let top = barPosition == .top || barPosition == .topAttached
        _background.frame = CGRect(x: 0, y: top ? -_extendsDown : 0, width: bounds.width, height: bounds.height + _extendsDown)
        let safe = safeAreaInsets
        let style = _style.buttons, margin = _BarLayout.margin(width: bounds.width, style)
        let start = safe.left + margin, end = bounds.width - safe.right - margin
        let height = min(bounds.height, _rowHeight)
        // Widths of the items' visible content; flexible spaces share what's left.
        var widths: [CGFloat] = []
        var used: CGFloat = 0
        var flexible = 0, gaps = 0
        var previousWasView = false
        for (v, item) in _views {
            if let v {
                let w = _BarLayout.contentWidth(of: v, height: height)
                widths.append(w)
                used += w
                if previousWasView { gaps += 1 }
                previousWasView = true
            } else {
                let w = item._isFixedSpace ? item.width : 0
                widths.append(w)
                used += w
                if item._isFlexibleSpace { flexible += 1 }
                previousWasView = false
            }
        }
        // Items that don't fit at the theme's spacing move closer, up to iOS's.
        let room = gaps > 0 ? (end - start - used) / CGFloat(gaps) : style.spacing
        let spacing = min(style.spacing, max(room, 16))
        used += spacing * CGFloat(gaps)
        let extra = flexible > 0 ? max(0, (end - start - used) / CGFloat(flexible)) : 0
        var x = start
        previousWasView = false
        for (i, (v, item)) in _views.enumerated() {
            if let v {
                if previousWasView { x += spacing }
                x = _BarLayout.place(v, at: x, leftwards: false, y: 0, height: height)
                previousWasView = true
            } else {
                x += widths[i] + (item._isFlexibleSpace ? extra : 0)
                previousWasView = false
            }
        }
        // A right-to-left toolbar runs its items from the right.
        if effectiveUserInterfaceLayoutDirection == .rightToLeft {
            for (v, _) in _views { if let v { v.frame.origin.x = bounds.width - v.frame.maxX } }
        }
    }

    open override var semanticContentAttribute: UISemanticContentAttribute {
        didSet { if semanticContentAttribute != oldValue { setNeedsLayout() } }
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        // The items' proxies and the theme depend on what the toolbar is in.
        guard window != nil else { return }
        if _builtTheme != traitCollection.theme { _appearanceChanged() } else if _BarItemAppearance.isUsed { _rebuild() }
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _applyAppearance(animated: false)
        _rebuild()
        // Another theme has another height.
        invalidateIntrinsicContentSize()
        _controller?._barNeedsLayout()
    }

    open override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0.01, isUserInteractionEnabled, self.point(inside: point, with: event) else { return nil }
        return super.hitTest(point, with: event) ?? self
    }

    // MARK: @generated stubs begin UIToolbar
    // MARK: @generated stubs end
}
