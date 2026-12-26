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

/// Page dots: one per page, the current one in `currentPageIndicatorTintColor` and the rest in
/// `pageIndicatorTintColor`, or else the theme's colors (`UITheme.Controls.PageControl`), which has their size too: iOS's
/// are 7 points, in the label and tertiary label colors. A tap before or
/// after the current dot moves one page that way; a drag along the dots scrubs to the page under the finger
/// (`allowsContinuousInteraction`), showing the background capsule as iOS's `.automatic` style does. Each
/// change sends `.valueChanged` (and `.primaryActionTriggered`). Dots can be images
/// (`preferredIndicatorImage`, `setIndicatorImage(_:forPage:)`), tinted like the dots. Pages run along any
/// `direction`, vertically too. When more dots than fit, they're packed closer together.
@preconcurrency @MainActor open class UIPageControl: UIControl {
    private var _style: UITheme.Controls.PageControl { traitCollection.theme._control(\.pageControl) }
    private var _appliedStyle = UITheme.current._control(\.pageControl)

    private var _numberOfPages = 0
    private var _currentPage = 0
    /// The page the dots show: lags `currentPage` while `defersCurrentPageDisplay` holds it back.
    private var _displayedPage = 0
    private var _dots: [UIImageView] = []
    private let _background = UIView()
    private var _indicatorImages: [Int: UIImage] = [:]
    private var _currentIndicatorImages: [Int: UIImage] = [:]
    private var _interactionState: UIPageControl.InteractionState = .none
    private var _touchStart: CGPoint = .zero

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _setUp()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _setUp()
    }

    private func _setUp() {
        _background.isUserInteractionEnabled = false
        _background.alpha = 0
        addSubview(_background)
        _updateAppearance()
    }

    // MARK: Pages

    open var numberOfPages: Int {
        get { _numberOfPages }
        set {
            _numberOfPages = max(0, newValue)
            _currentPage = _clamp(_currentPage, 0, _numberOfPages - 1)
            _displayedPage = _clamp(_displayedPage, 0, _numberOfPages - 1)
            _rebuildDots()
        }
    }

    open var currentPage: Int {
        get { _currentPage }
        set {
            _currentPage = _clamp(newValue, 0, _numberOfPages - 1)
            _displayedPage = _currentPage
            _AccessibilityTree.setNeedsUpdate()
            _updateAppearance()
        }
    }

    open var hidesForSinglePage = false { didSet { _updateAppearance() } }
    open var defersCurrentPageDisplay = false
    open var allowsContinuousInteraction = true
    open var direction: UIPageControl.Direction = .natural {
        didSet { invalidateIntrinsicContentSize(); setNeedsLayout() }
    }
    open var interactionState: UIPageControl.InteractionState { _interactionState }

    open func updateCurrentPageDisplay() {
        _displayedPage = _currentPage
        _updateAppearance()
    }

    // MARK: Appearance

    open var pageIndicatorTintColor: UIColor? {
        didSet {
            _updateAppearance()
            _appearanceDidSet(.pageIndicatorTint, \UIPageControl.pageIndicatorTintColor)
        }
    }
    open var currentPageIndicatorTintColor: UIColor? {
        didSet {
            _updateAppearance()
            _appearanceDidSet(.currentPageIndicatorTint, \UIPageControl.currentPageIndicatorTintColor)
        }
    }
    open var backgroundStyle: UIPageControl.BackgroundStyle = .automatic { didSet { _updateAppearance() } }
    open var preferredIndicatorImage: UIImage? { didSet { _rebuildDots() } }
    open var preferredCurrentPageIndicatorImage: UIImage? { didSet { _rebuildDots() } }

    open func setIndicatorImage(_ image: UIImage?, forPage page: Int) {
        _indicatorImages[page] = image
        _rebuildDots()
    }

    open func indicatorImage(forPage page: Int) -> UIImage? { _indicatorImages[page] ?? preferredIndicatorImage }

    open func setCurrentPageIndicatorImage(_ image: UIImage?, forPage page: Int) {
        _currentIndicatorImages[page] = image
        _rebuildDots()
    }

    open func currentPageIndicatorImage(forPage page: Int) -> UIImage? {
        _currentIndicatorImages[page] ?? preferredCurrentPageIndicatorImage
    }

    open override func tintColorDidChange() {
        super.tintColorDidChange()
        _updateAppearance()
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _updateStyle()
    }

    private func _updateStyle() {
        let style = _style
        if style != _appliedStyle {
            _appliedStyle = style
            invalidateIntrinsicContentSize()
        }
        _updateAppearance()
    }

    /// The color of the current dot or the others.
    func _dotColor(isCurrent: Bool) -> UIColor {
        let style = _style
        return (isCurrent ? style.currentDot : style.dot)
            .resolved(_styleState, own: isCurrent ? currentPageIndicatorTintColor : pageIndicatorTintColor, with: traitCollection)
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        _updateStyle()
    }

    override func _controlStateDidChange() {
        super._controlStateDidChange()
        _updateAppearance()
    }

    private func _image(forPage page: Int, current: Bool) -> UIImage? {
        let image = current ? (currentPageIndicatorImage(forPage: page) ?? indicatorImage(forPage: page)) : indicatorImage(forPage: page)
        guard let image else { return nil }
        return image.renderingMode == .alwaysOriginal ? image : image.withRenderingMode(.alwaysTemplate)
    }

    private func _rebuildDots() {
        while _dots.count < _numberOfPages {
            let dot = UIImageView()
            dot.isUserInteractionEnabled = false
            dot.contentMode = .center
            addSubview(dot)
            _dots.append(dot)
        }
        while _dots.count > _numberOfPages { _dots.removeLast().removeFromSuperview() }
        _AccessibilityTree.setNeedsUpdate()
        invalidateIntrinsicContentSize()
        _updateAppearance()
    }

    private var _showsBackground: Bool {
        switch backgroundStyle {
        case .prominent: return true
        case .automatic: return _interactionState == .continuous
        default: return false
        }
    }

    private func _updateAppearance() {
        let traits = traitCollection
        let prominent = _showsBackground
        let current = _dotColor(isCurrent: true), other = _dotColor(isCurrent: false), style = _style
        let hidden = hidesForSinglePage && _numberOfPages == 1
        for (i, dot) in _dots.enumerated() {
            let isCurrent = i == _displayedPage
            let color = isCurrent ? current : other
            if let image = _image(forPage: i, current: isCurrent) {
                dot.image = image
                dot.backgroundColor = nil
                dot.layer.cornerRadius = 0
                dot.tintColor = color
            } else {
                dot.image = nil
                dot.backgroundColor = color
                dot.layer.cornerRadius = style.dotSize / 2
            }
            dot.isHidden = hidden
            dot.alpha = isEnabled ? 1 : style.disabledOpacity
        }
        // A light gray fill (lighter than the dots in either appearance) on iOS.
        _background.backgroundColor = style.background.resolved(with: traits)
        let backgroundAlpha: CGFloat = prominent && !hidden ? 1 : 0
        if _background.alpha != backgroundAlpha {
            if window != nil {
                UIView.animate(withDuration: 0.2, delay: 0, options: [.allowUserInteraction]) { self._background.alpha = backgroundAlpha }
            } else {
                _background.alpha = backgroundAlpha
            }
        }
        progress?._sync(page: _displayedPage)
        setNeedsLayout()
    }

    // MARK: Layout

    private var _isVertical: Bool { direction == .topToBottom || direction == .bottomToTop }

    /// Whether pages run against the reading direction (right to left, or bottom to top).
    private var _isReversed: Bool {
        switch direction {
        case .rightToLeft, .bottomToTop: return true
        case .natural: return effectiveUserInterfaceLayoutDirection == .rightToLeft
        default: return false
        }
    }

    open func size(forNumberOfPages pageCount: Int) -> CGSize {
        let n = CGFloat(max(0, pageCount))
        var length = n * _dotLength + max(0, n - 1) * _style.spacing + 2 * _style.padding
        if pageCount == 0 { length = 0 }
        let thickness = max(_style.height, _dotThickness + 8)
        return _isVertical ? CGSize(width: thickness, height: length) : CGSize(width: length, height: thickness)
    }

    /// The largest indicator's size along and across the pages.
    private var _dotLength: CGFloat {
        let images = (0..<_numberOfPages).compactMap { _image(forPage: $0, current: false)?.size }
        let widest = images.map { _isVertical ? $0.height : $0.width }.max() ?? 0
        return max(_style.dotSize, widest)
    }

    private var _dotThickness: CGFloat {
        let images = (0..<_numberOfPages).compactMap { _image(forPage: $0, current: false)?.size }
        return max(_style.dotSize, images.map { _isVertical ? $0.width : $0.height }.max() ?? 0)
    }

    /// Each dot's center along the axis (x, or y when vertical), in page order.
    private func _dotCenters() -> [CGFloat] {
        let n = _numberOfPages
        guard n > 0 else { return [] }
        let axisLength = _isVertical ? bounds.height : bounds.width
        let dot = _dotLength
        let padding = _style.padding
        var spacing = _style.spacing
        let needed = CGFloat(n) * dot + CGFloat(n - 1) * spacing
        if needed > axisLength - 2 * padding, n > 1 {
            spacing = max(-dot * 0.5, (axisLength - 2 * padding - CGFloat(n) * dot) / CGFloat(n - 1))
        }
        let total = CGFloat(n) * dot + CGFloat(n - 1) * spacing
        let start = (axisLength - total) / 2 + dot / 2
        var centers = (0..<n).map { start + CGFloat($0) * (dot + spacing) }
        if _isReversed { centers = centers.map { axisLength - $0 } }
        return centers
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        let centers = _dotCenters(), side = _style.dotSize
        for (i, dot) in _dots.enumerated() where i < centers.count {
            let size = dot.image?.size ?? CGSize(width: side, height: side)
            let center = _isVertical ? CGPoint(x: bounds.midX, y: centers[i]) : CGPoint(x: centers[i], y: bounds.midY)
            dot.frame = CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
        }
        let content = size(forNumberOfPages: _numberOfPages)
        let w = min(bounds.width, content.width), h = min(bounds.height, content.height)
        _background.frame = CGRect(x: bounds.midX - w / 2, y: bounds.midY - h / 2, width: w, height: h)
        _background.layer.cornerRadius = min(w, h) / 2
        _layoutProgress(dots: _dots, current: _displayedPage)
    }

    open override var intrinsicContentSize: CGSize { size(forNumberOfPages: _numberOfPages) }
    open override func sizeThatFits(_ size: CGSize) -> CGSize { intrinsicContentSize }

    // MARK: Tracking

    override var _primaryActionIsValueChange: Bool { true }
    override var _hasMinimumTouchTarget: Bool { true }

    private func _axis(_ p: CGPoint) -> CGFloat { _isVertical ? p.y : p.x }

    /// The page whose dot is nearest along the axis.
    private func _page(nearest position: CGFloat) -> Int {
        let centers = _dotCenters()
        guard !centers.isEmpty else { return 0 }
        return centers.indices.min { abs(centers[$0] - position) < abs(centers[$1] - position) } ?? 0
    }

    private func _userSetPage(_ page: Int) {
        let page = _clamp(page, 0, _numberOfPages - 1)
        guard page != _currentPage else { return }
        _currentPage = page
        if !defersCurrentPageDisplay { _displayedPage = page }
        _AccessibilityTree.setNeedsUpdate()
        _updateAppearance()
        _sendValueChanged()
    }

    open override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        guard _numberOfPages > 1 else { return false }
        _touchStart = touch.location(in: self)
        _interactionState = .discrete
        return true
    }

    open override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        let p = touch.location(in: self)
        if _interactionState != .continuous, allowsContinuousInteraction, abs(_axis(p) - _axis(_touchStart)) > 8 {
            _interactionState = .continuous
            _updateAppearance()
        }
        if _interactionState == .continuous { _userSetPage(_page(nearest: _axis(p))) }
        return true
    }

    open override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        if _interactionState == .discrete, let touch, bounds.insetBy(dx: -20, dy: -20).contains(touch.location(in: self)) {
            // A tap before the current dot goes back a page; after it, forward.
            let centers = _dotCenters()
            if centers.indices.contains(_currentPage) {
                let before = _axis(touch.location(in: self)) < centers[_currentPage]
                _userSetPage(_currentPage + (before != _isReversed ? -1 : 1))
            }
        }
        _interactionState = .none
        _updateAppearance()
    }

    open override func cancelTracking(with event: UIEvent?) {
        _interactionState = .none
        _updateAppearance()
    }

    // MARK: Accessibility

    open override var accessibilityValue: String? {
        get { _ax("value") ?? (_numberOfPages > 0 ? "page \(_currentPage + 1) of \(_numberOfPages)" : nil) }
        set { super.accessibilityValue = newValue }
    }

    open override var accessibilityTraits: UIAccessibilityTraits {
        get {
            if let traits: UIAccessibilityTraits = _ax("traits") { return traits }
            return isEnabled ? .adjustable : [.adjustable, .notEnabled]
        }
        set { super.accessibilityTraits = newValue }
    }

    open override func accessibilityIncrement() {
        if (_ax("incrementBlock") as AXVoidReturnBlock?) != nil { return super.accessibilityIncrement() }
        if isEnabled { _userSetPage(_currentPage + 1) }
    }

    open override func accessibilityDecrement() {
        if (_ax("decrementBlock") as AXVoidReturnBlock?) != nil { return super.accessibilityDecrement() }
        if isEnabled { _userSetPage(_currentPage - 1) }
    }

    /// Drawn in the current dot, which stretches into a capsule while the progress is visible (see
    /// UIPageControlProgress.swift).
    open var progress: UIPageControlProgress? { didSet { _progressChanged(from: oldValue) } }

    // MARK: @generated stubs begin UIPageControl
    // MARK: @generated stubs end
}
