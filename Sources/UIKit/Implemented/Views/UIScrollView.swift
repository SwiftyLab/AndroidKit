import Foundation
import FoundationNetworking
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// Scrolling as UIKit does it: `contentOffset` is `bounds.origin`, a pan gesture recognizer drags it,
/// and release hands off to frame-driven physics (iOS's exponential deceleration, rubber-banding past
/// the edges and a spring back), run from a `CADisplayLink` with the frames' real durations, so the
/// motion doesn't depend on the frame rate.
@preconcurrency @MainActor open class UIScrollView: UIView, UIFocusItemScrollableContainer {

    // MARK: Init

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _scrollViewSetup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _scrollViewSetup()
    }

    private func _scrollViewSetup() {
        clipsToBounds = true
        _gestureDelegate.scrollView = self
        _panRecognizer.scrollView = self
        _panRecognizer.delegate = _gestureDelegate
        _panRecognizer.addTarget { [weak self] _ in self?._handlePan() }
        addGestureRecognizer(_panRecognizer)
        _delayRecognizer.delegate = _gestureDelegate
        addGestureRecognizer(_delayRecognizer)
        _pinchRecognizer.delegate = _gestureDelegate
        _pinchRecognizer.addTarget { [weak self] _ in self?._handlePinch() }
    }

    // MARK: Content geometry

    open weak var delegate: (any UIScrollViewDelegate)?

    open var contentSize: CGSize = .zero {
        didSet {
            guard contentSize != oldValue else { return }
            _updateAdjustedContentInset()
            _clampContentOffset()
            _layoutIndicators()
            // The content guide's size follows a content size the app sets.
            if _alStorage?.scrollContentGuide?._solvedFrame.map({ $0.size != contentSize }) == true { _alSetNeedsSolve() }
            _ContainerHooks.scrollViewDidChange(self)
            KeyValueObservers.didChange(self, key: "contentSize", from: oldValue, to: contentSize)
        }
    }

    /// The point of the content at the scroll view's top-left corner: the bounds' origin.
    open var contentOffset: CGPoint {
        get { bounds.origin }
        set {
            var b = bounds
            b.origin = newValue
            bounds = b
        }
    }

    open override var bounds: CGRect {
        get { super.bounds }
        set {
            let old = super.bounds
            super.bounds = newValue
            if old.origin != newValue.origin {
                _didScroll()
                KeyValueObservers.didChange(self, key: "contentOffset", from: old.origin, to: super.bounds.origin)
            } else if old.size != newValue.size {
                _layoutIndicators(); _ScrollEdgeEffects.update(self)
            }
        }
    }

    /// A new size (through `frame` or `bounds`) changes the insets the safe area adds and the offsets the
    /// content can take.
    override func _boundsSizeChanged(from old: CGSize) {
        super._boundsSizeChanged(from: old)
        guard bounds.size != old else { return }
        _updateAdjustedContentInset()
        _clampContentOffset()
    }

    open var contentInset: UIEdgeInsets = .zero {
        didSet { if contentInset != oldValue { _updateAdjustedContentInset() } }
    }

    open var contentInsetAdjustmentBehavior: UIScrollView.ContentInsetAdjustmentBehavior = .automatic {
        didSet { _updateAdjustedContentInset() }
    }

    private var _adjustedContentInset = UIEdgeInsets.zero
    /// The part of `_adjustedContentInset` that came from the safe area. The content doesn't see those edges
    /// of the safe area (see `UIView.safeAreaInsets`).
    private(set) var _safeAreaAdjustment = UIEdgeInsets.zero

    /// `contentInset` plus the safe area, as `contentInsetAdjustmentBehavior` decides. Updated as the
    /// safe area, insets, content size or behavior change (and at layout).
    open var adjustedContentInset: UIEdgeInsets { _adjustedContentInset }

    open func adjustedContentInsetDidChange() {}

    open var visibleSize: CGSize { bounds.size }

    /// The safe area insets that `contentInsetAdjustmentBehavior` adds to `contentInset`.
    private func _computeSafeAreaAdjustment() -> UIEdgeInsets {
        let safe = safeAreaInsets
        switch contentInsetAdjustmentBehavior {
        case .never:
            return .zero
        case .always:
            return safe
        case .automatic, .scrollableAxes:
            // Scrollable means the content itself (not counting contentInset) is larger, or it bounces anyway, as
            // on iOS.
            let vertical = contentSize.height > bounds.height || alwaysBounceVertical
                || (contentInsetAdjustmentBehavior == .automatic && _isContentOfBarController)
            let horizontal = contentSize.width > bounds.width || alwaysBounceHorizontal
            return UIEdgeInsets(top: vertical ? safe.top : 0, left: horizontal ? safe.left : 0,
                                bottom: vertical ? safe.bottom : 0, right: horizontal ? safe.right : 0)
        }
    }

    /// Whether this scroll view shows a view controller's content inside a navigation or tab bar controller,
    /// where `.automatic` always adjusts the vertical insets.
    private var _isContentOfBarController: Bool {
        var v: UIView? = self
        while let current = v {
            if let vc = current._viewController { return vc.navigationController != nil || vc.tabBarController != nil }
            v = current.superview
        }
        return false
    }

    func _updateAdjustedContentInset() {
        let adjustment = _computeSafeAreaAdjustment()
        let new = UIEdgeInsets(top: contentInset.top + adjustment.top + (_refreshControl?._extraTopInset ?? 0), left: contentInset.left + adjustment.left,
                               bottom: contentInset.bottom + adjustment.bottom, right: contentInset.right + adjustment.right)
        guard new != _adjustedContentInset else { return }
        let old = _adjustedContentInset, oldAdjustment = _safeAreaAdjustment
        _adjustedContentInset = new
        _safeAreaAdjustment = adjustment
        // Content resting at its top (or leading) edge stays there when the safe area changes.
        if !_isDragging && _motion == .none {
            var o = contentOffset
            if adjustment.top != oldAdjustment.top, abs(o.y + old.top) < 0.5 { o.y = -new.top }
            if adjustment.left != oldAdjustment.left, abs(o.x + old.left) < 0.5 { o.x = -new.left }
            if o != contentOffset { contentOffset = o }
        }
        _clampContentOffset()
        if adjustment != oldAdjustment {
            // The content's safe area changed with it: let it lay out again, with margins built on it.
            func mark(_ v: UIView) {
                v.setNeedsLayout()
                v._alInsetsDidChange()
                for s in v.subviews { mark(s) }
            }
            for s in subviews { mark(s) }
        }
        adjustedContentInsetDidChange()
        delegate?.scrollViewDidChangeAdjustedContentInset(self)
        _layoutIndicators()
    }

    /// Pulls a resting content offset back into range when the range shrank (a smaller content size, a
    /// taller view, smaller insets), without animating, as iOS does; one being dragged, decelerating or
    /// animated is left to its motion. Returns whether it moved.
    @discardableResult
    private func _clampContentOffset() -> Bool {
        guard !_isDragging, !_isTracking, _motion == .none, _scrollAnimation == nil, _zoomAnimation == nil, !_isZooming
        else { return false }
        let o = contentOffset, lo = _minOffset, hi = _maxOffset
        let clamped = CGPoint(x: min(max(o.x, lo.x), hi.x), y: min(max(o.y, lo.y), hi.y))
        guard abs(clamped.x - o.x) > 0.01 || abs(clamped.y - o.y) > 0.01 else { return false }
        contentOffset = clamped
        return true
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        // The safe area (and so the adjusted insets) depends on the window.
        setNeedsLayout()
        if window == nil, _stretchX.isActive || _stretchY.isActive {
            (_stretchX, _stretchY) = (_EdgeStretch(), _EdgeStretch())
            _applyStretch()
        }
    }

    open override func layoutSublayers(of layer: CALayer) {
        if layer === self.layer {
            _updateAdjustedContentInset()
            _layoutIndicators()
        }
        super.layoutSublayers(of: layer)
    }

    /// The smallest and largest content offsets that keep the content (plus insets) covering the view.
    var _minOffset: CGPoint { CGPoint(x: -_adjustedContentInset.left, y: -_adjustedContentInset.top) }
    var _maxOffset: CGPoint {
        let lo = _minOffset
        return CGPoint(x: max(lo.x, contentSize.width + _adjustedContentInset.right - bounds.width),
                       y: max(lo.y, contentSize.height + _adjustedContentInset.bottom - bounds.height))
    }

    private var _canScrollX: Bool { contentSize.width + _adjustedContentInset.left + _adjustedContentInset.right > bounds.width }
    private var _canScrollY: Bool { contentSize.height + _adjustedContentInset.top + _adjustedContentInset.bottom > bounds.height }
    /// Whether a drag moves the content along the axis: it scrolls, or bounces anyway.
    var _movesX: Bool { isScrollEnabled && (_canScrollX || (alwaysBounceHorizontal && bouncesHorizontally)) }
    var _movesY: Bool { isScrollEnabled && (_canScrollY || ((alwaysBounceVertical || _refreshControl != nil) && bouncesVertically)) }

    // MARK: Behavior

    open var bouncesHorizontally = true
    open var bouncesVertically = true
    open var bounces: Bool {
        get { bouncesHorizontally || bouncesVertically }
        set { bouncesHorizontally = newValue; bouncesVertically = newValue }
    }
    open var alwaysBounceVertical = false { didSet { _updateAdjustedContentInset() } }
    open var alwaysBounceHorizontal = false { didSet { _updateAdjustedContentInset() } }

    open var isScrollEnabled = true {
        didSet {
            _panRecognizer.isEnabled = isScrollEnabled
            if !isScrollEnabled { _isTracking = false }
        }
    }
    open var isPagingEnabled = false
    open var isDirectionalLockEnabled = false
    open var decelerationRate: UIScrollView.DecelerationRate = .normal { didSet { _hasOwnDecelerationRate = true } }
    private var _hasOwnDecelerationRate = false

    /// Whether content views get `touchesBegan` only once it's clear the touch isn't a scroll (150 ms
    /// without moving, or the finger lifts).
    open var delaysContentTouches = true { didSet { _delayRecognizer.isEnabled = delaysContentTouches } }
    open var canCancelContentTouches = true

    /// Asked before content views get touches; return false to keep them from `view`.
    open func touchesShouldBegin(_ touches: Set<UITouch>, with event: UIEvent?, in view: UIView) -> Bool { true }

    /// Asked when a drag starts on touches a content view is already tracking. As on iOS, the default
    /// lets the drag take touches from any view except a `UIControl`; override it to scroll from controls.
    open func touchesShouldCancel(in view: UIView) -> Bool { !(view is UIControl) }

    /// No status bar to tap on Android: kept for source compatibility, it never scrolls to the top.
    open var scrollsToTop = true
    /// Stored only: Android has no on-screen keyboard for UIKit yet.
    open var keyboardDismissMode: UIScrollView.KeyboardDismissMode = .none
    open var indexDisplayMode: UIScrollView.IndexDisplayMode = .automatic
    /// Stored only: hardware keys aren't delivered to UIKit yet.
    open var allowsKeyboardScrolling = true

    // MARK: State

    private var _isTracking = false
    private var _isDragging = false
    private var _isDecelerating = false
    private var _isScrollAnimating = false
    private var _isZooming = false
    private var _isZoomBouncing = false
    open var isTracking: Bool { _isTracking }
    open var isDragging: Bool { _isDragging }
    open var isDecelerating: Bool { _isDecelerating }
    open var isScrollAnimating: Bool { _isScrollAnimating }
    open var isZooming: Bool { _isZooming }
    open var isZoomBouncing: Bool { _isZoomBouncing }
    open var isZoomAnimating: Bool { _zoomAnimation != nil }

    // MARK: Gestures

    private let _gestureDelegate = _UIScrollViewGestureDelegate()
    let _panRecognizer = _UIScrollViewPanGestureRecognizer(target: nil, action: nil)
    let _delayRecognizer = _UIScrollViewDelayedTouchesBeganGestureRecognizer(target: nil, action: nil)
    let _pinchRecognizer = UIPinchGestureRecognizer(target: nil, action: nil)

    /// The scroll view's pan recognizer. It's a `UIPanGestureRecognizer` whose delegate is the scroll view.
    open var panGestureRecognizer: UIPanGestureRecognizer { _panRecognizer }
    /// The pinch recognizer, while zooming is possible (`minimumZoomScale < maximumZoomScale`).
    open var pinchGestureRecognizer: UIPinchGestureRecognizer? { _zoomEnabled ? _pinchRecognizer : nil }

    open override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === _panRecognizer { return _panShouldBegin() }
        if gestureRecognizer === _pinchRecognizer { return _zoomEnabled && _zoomView != nil }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    private func _panShouldBegin() -> Bool {
        guard isScrollEnabled else { return false }
        let movesX = _movesX, movesY = _movesY
        guard movesX || movesY else { return false }
        // A drag mostly along an axis this view can't scroll is left to others (an enclosing scroll view).
        let t = _panRecognizer.translation(in: self)
        if !movesX && abs(t.x) > abs(t.y) { return false }
        if !movesY && abs(t.y) > abs(t.x) { return false }
        // Content views already tracking the touch must agree to give it up.
        for touch in _panRecognizer._touches where touch._viewBegan && !touch._cancelledForView {
            guard let v = touch.view, v !== self, v.isDescendant(of: self) else { continue }
            if !canCancelContentTouches || !touchesShouldCancel(in: v) { return false }
        }
        return true
    }

    /// A finger came down: the scroll view is tracking, and a moving scroll view stops where it is.
    func _touchDown(_ touches: Set<UITouch>) {
        _isTracking = true
        guard _isMoving else { return }
        _stopMotion()
        // The touch only stopped the scrolling: content views don't get it.
        for t in touches { t._cancelledForView = true }
        _scheduleIndicatorHide()
    }

    /// The pan recognizer finished (recognized or not) and all its touches are up.
    func _panDidReset() {
        _isTracking = false
        guard !_isDragging, _motion == .none, _zoomAnimation == nil, !_isZooming else { return }
        _settleIfOutOfRange()
    }

    // MARK: Dragging

    private enum _AxisLock { case none, horizontal, vertical }
    private var _lock = _AxisLock.none
    private var _dragStartOffset = CGPoint.zero
    /// The offset the drag would have without rubber-banding, at the start.
    private var _dragStartRaw = CGPoint.zero
    private var _dragBaseline = CGPoint.zero

    private func _handlePan() {
        switch _panRecognizer.state {
        case .began:
            _stopMotion()
            _isDragging = true
            _dragStartOffset = contentOffset
            _rebaseDrag()
            // The content follows the finger from here, less the few points it took to recognize the drag.
            // When the drag begins late (a slow frame left the first events piled up, or the pan waited for
            // another recognizer to fail), the distance already moved counts too, as on iOS, so the content
            // doesn't fall behind the finger for the rest of the drag.
            let t = _dragBaseline, length = hypot(t.x, t.y), slop = _panRecognizer._hysteresis
            if length > slop {
                _dragBaseline = CGPoint(x: t.x * slop / length, y: t.y * slop / length)
            }
            _lock = .none
            if isDirectionalLockEnabled, _movesX, _movesY {
                let t = _dragBaseline
                if abs(t.y) <= abs(t.x) * 0.466 { _lock = .horizontal } else if abs(t.x) <= abs(t.y) * 0.466 { _lock = .vertical }
            }
            delegate?.scrollViewWillBeginDragging(self)
            _showIndicators()
            // The move that began the drag may have gone well past the few points (events piled up).
            _followFinger()
        case .changed:
            guard _isDragging else { return }
            if _isZooming { _rebaseDrag(); return }
            _followFinger()
        case .ended:
            guard _isDragging else { return }
            // Where the finger lifted, if the last move wasn't seen as a change (the drag began on it).
            if !_isZooming { _followFinger() }
            let v = _panRecognizer.velocity(in: self)
            _endDrag(velocity: CGPoint(x: -v.x, y: -v.y))
        case .cancelled:
            guard _isDragging else { return }
            _endDrag(velocity: .zero)
        default:
            break
        }
    }

    /// Measures the drag from here on: the current offset, without rubber-banding, and the current translation.
    private func _rebaseDrag() {
        let o = contentOffset, lo = _minOffset, hi = _maxOffset
        _dragStartRaw = CGPoint(x: Self._unband(o.x, lo.x, hi.x, bounds.width), y: Self._unband(o.y, lo.y, hi.y, bounds.height))
        // A stretch that's still there is caught where it is, unless the content has left that edge since.
        func isAtEdge(_ o: CGFloat, _ lo: CGFloat, _ hi: CGFloat, _ distance: CGFloat) -> Bool { distance < 0 ? o <= lo + 0.01 : o >= hi - 0.01 }
        if isAtEdge(o.x, lo.x, hi.x, _stretchX.distance) { _dragStartRaw.x += _stretchX.distance * bounds.width }
        if isAtEdge(o.y, lo.y, hi.y, _stretchY.distance) { _dragStartRaw.y += _stretchY.distance * bounds.height }
        _dragBaseline = _panRecognizer.translation(in: self)
    }

    // MARK: Stretching

    private var _stretchX = _EdgeStretch()
    private var _stretchY = _EdgeStretch()
    /// The stretch at the edges, for tests: negative at the left and top.
    var _stretch: CGPoint { CGPoint(x: _stretchX.distance, y: _stretchY.distance) }

    /// Whether the content stretches past an edge, in themes where it does, instead of moving. With a refresh control it moves
    /// at the top, as that's what shows the control.
    private func _stretches(vertical: Bool, atStart: Bool) -> Bool {
        guard vertical ? bouncesVertically : bouncesHorizontally, !(vertical && atStart && _refreshControl != nil) else { return false }
        return traitCollection.theme._motion(\.overscroll) == .stretch
    }

    /// Whether the content moves past an edge.
    private func _bounces(vertical: Bool, atStart: Bool) -> Bool {
        (vertical ? bouncesVertically : bouncesHorizontally) && !_stretches(vertical: vertical, atStart: atStart)
    }

    /// Stretches the content as far as a drag to `raw` is past an edge.
    private func _pullStretch(_ raw: CGPoint) {
        func distance(_ raw: CGFloat, _ lo: CGFloat, _ hi: CGFloat, _ size: CGFloat, vertical: Bool) -> CGFloat {
            guard size > 0, raw < lo || raw > hi, _stretches(vertical: vertical, atStart: raw < lo), !traitCollection.theme._reducesMotion else { return 0 }
            return (raw - (raw < lo ? lo : hi)) / size
        }
        let lo = _minOffset, hi = _maxOffset
        let x = _movesX ? distance(raw.x, lo.x, hi.x, bounds.width, vertical: false) : 0
        let y = _movesY ? distance(raw.y, lo.y, hi.y, bounds.height, vertical: true) : 0
        guard x != 0 || y != 0 || _stretchX.isActive || _stretchY.isActive else { return }
        _stretchX.pull(to: x)
        _stretchY.pull(to: y)
        _applyStretch()
    }

    /// Ends a spring (paging, or a target the app chose) that would take the content past an edge where it stretches.
    private func _stopAtStretchingEdge(_ axis: inout _AxisMotion, _ o: inout CGFloat, from: CGFloat, _ lo: CGFloat, _ hi: CGFloat, vertical: Bool) {
        guard o < lo || o > hi, lo...hi ~= from, _stretches(vertical: vertical, atStart: o < lo) else { return }
        o = min(max(o, lo), hi)
        let velocity = axis.velocity
        axis = _AxisMotion()
        axis.edgeVelocity = velocity
    }

    /// A fling that reached an edge stretches the content with the speed it had.
    private func _absorb(_ axis: inout _AxisMotion, vertical: Bool) {
        let velocity = axis.edgeVelocity
        guard velocity != 0 else { return }
        axis.edgeVelocity = 0
        guard _stretches(vertical: vertical, atStart: velocity < 0), !traitCollection.theme._reducesMotion else { return }
        let scale = window?.screen.scale ?? UIScreen.main.scale
        if vertical { _stretchY.absorb(velocity, scale: scale) } else { _stretchX.absorb(velocity, scale: scale) }
    }

    private func _stepStretch(_ dt: CGFloat) {
        guard !_isDragging, _stretchX.isActive || _stretchY.isActive else { return }
        let scale = window?.screen.scale ?? UIScreen.main.scale
        _stretchX.step(dt, size: bounds.width * scale)
        _stretchY.step(dt, size: bounds.height * scale)
        _applyStretch()
    }

    /// Scales everything in the scroll view from the edge, which touches and `convert` follow.
    private func _applyStretch() {
        func axis(_ stretch: _EdgeStretch, _ size: CGFloat, _ anchor: CGFloat) -> (scale: CGFloat, shift: CGFloat) {
            let edge = ((stretch.distance < 0 ? 0 : 1) - anchor) * size
            return (1 + stretch.intensity, -edge * stretch.intensity)
        }
        let x = axis(_stretchX, bounds.width, layer.anchorPoint.x), y = axis(_stretchY, bounds.height, layer.anchorPoint.y)
        UIView.performWithoutAnimation {
            layer.sublayerTransform = x.scale == 1 && y.scale == 1 ? CATransform3DIdentity
                : CATransform3DMakeAffineTransform(CGAffineTransform(a: x.scale, b: 0, c: 0, d: y.scale, tx: x.shift, ty: y.shift))
        }
    }

    /// iOS's rubber band: past an edge, content follows the finger by `(1 - 1 / (x * 0.55 / d + 1)) * d`.
    static func _rubberBand(_ overshoot: CGFloat, dimension d: CGFloat) -> CGFloat {
        guard d > 0, overshoot > 0 else { return 0 }
        return (1 - 1 / (overshoot * 0.55 / d + 1)) * d
    }

    /// The overshoot that rubber-bands to `y`.
    private static func _inverseRubberBand(_ y: CGFloat, dimension d: CGFloat) -> CGFloat {
        guard d > 0, y > 0 else { return 0 }
        let r = min(y / d, 0.999)
        return y / (0.55 * (1 - r))
    }

    private static func _band(_ raw: CGFloat, _ lo: CGFloat, _ hi: CGFloat, _ d: CGFloat, bounces: Bool) -> CGFloat {
        if raw < lo { return bounces ? lo - _rubberBand(lo - raw, dimension: d) : lo }
        if raw > hi { return bounces ? hi + _rubberBand(raw - hi, dimension: d) : hi }
        return raw
    }

    private static func _unband(_ v: CGFloat, _ lo: CGFloat, _ hi: CGFloat, _ d: CGFloat) -> CGFloat {
        if v < lo { return lo - _inverseRubberBand(lo - v, dimension: d) }
        if v > hi { return hi + _inverseRubberBand(v - hi, dimension: d) }
        return v
    }

    private func _rubberBanded(_ raw: CGPoint) -> CGPoint {
        var o = contentOffset
        let lo = _minOffset, hi = _maxOffset
        if _movesX { o.x = Self._band(raw.x, lo.x, hi.x, bounds.width, bounces: _bounces(vertical: false, atStart: raw.x < lo.x)) }
        if _movesY { o.y = Self._band(raw.y, lo.y, hi.y, bounds.height, bounces: _bounces(vertical: true, atStart: raw.y < lo.y)) }
        return o
    }

    /// `1000 · ln(rate)`: the deceleration's exponent per second.
    /// Moves the content with the finger: the pan's translation less what it took to begin the drag.
    private func _followFinger() {
        let now = _panRecognizer.translation(in: self)
        var t = CGPoint(x: now.x - _dragBaseline.x, y: now.y - _dragBaseline.y)
        if _lock == .horizontal { t.y = 0 } else if _lock == .vertical { t.x = 0 }
        let raw = CGPoint(x: _dragStartRaw.x - t.x, y: _dragStartRaw.y - t.y)
        let o = _rubberBanded(raw)
        if o != contentOffset { contentOffset = o }
        _pullStretch(raw)
    }

    private var _decelerationExponent: CGFloat {
        let r = min(max(decelerationRate.rawValue, 0.5), 0.99999)
        return 1000 * log(r)
    }

    /// The finger lifted with `velocity` (points per second, in content-offset direction).
    private func _endDrag(velocity: CGPoint) {
        _refreshControl?._scrollViewWillEndDragging()
        var v = velocity
        if !_movesX || _lock == .vertical { v.x = 0 }
        if !_movesY || _lock == .horizontal { v.y = 0 }
        let o = contentOffset, lo = _minOffset, hi = _maxOffset
        let k = _decelerationExponent
        // Where the content would come to rest, within the scrollable range.
        var proposed = o
        let isSpline = !_hasOwnDecelerationRate && traitCollection.theme._motion(\.fling) == .spline
        func travel(_ v: CGFloat) -> CGFloat { isSpline ? _SplineFling(velocity: v).distance : -v / k }
        if _movesX { proposed.x = min(max(o.x + travel(v.x), lo.x), hi.x) }
        if _movesY { proposed.y = min(max(o.y + travel(v.y), lo.y), hi.y) }
        if isPagingEnabled { proposed = _pageTarget(offset: o, velocity: v) }
        var target = proposed
        withUnsafeMutablePointer(to: &target) { pointer in
            delegate?.scrollViewWillEndDragging(self, withVelocity: CGPoint(x: v.x / 1000, y: v.y / 1000), targetContentOffset: pointer)
        }
        _ScrollTracking.scrollViewWillEndDragging(self, targetContentOffset: &target)
        let explicit = isPagingEnabled || target != proposed
        _axisX = _movesX ? _AxisMotion.afterDrag(position: o.x, velocity: v.x, target: explicit ? target.x : nil,
                                                 range: lo.x...hi.x, paging: isPagingEnabled) : _AxisMotion()
        _axisY = _movesY ? _AxisMotion.afterDrag(position: o.y, velocity: v.y, target: explicit ? target.y : nil,
                                                 range: lo.y...hi.y, paging: isPagingEnabled) : _AxisMotion()
        if isSpline {
            if lo.x...hi.x ~= o.x { _axisX.followSpline() }
            if lo.y...hi.y ~= o.y { _axisY.followSpline() }
        }
        if _axisX.isActive || _axisY.isActive { _motion = .deceleration }
        let willDecelerate = _motion == .deceleration
        _isTracking = false
        delegate?.scrollViewDidEndDragging(self, willDecelerate: willDecelerate)
        _isDragging = false
        // The delegate may have started something else (an animated scroll) meanwhile.
        if willDecelerate, _motion == .deceleration {
            _isDecelerating = true
            delegate?.scrollViewWillBeginDecelerating(self)
            _startTicking()
        } else if _motion == .none {
            _scheduleIndicatorHide()
        }
        if _stretchX.isActive || _stretchY.isActive { _startTicking() }
    }

    /// The page to settle on: the next one in the fling's direction, else the nearest, at most one page
    /// from where the drag started.
    private func _pageTarget(offset o: CGPoint, velocity v: CGPoint) -> CGPoint {
        let lo = _minOffset, hi = _maxOffset
        func axis(_ x: CGFloat, _ v: CGFloat, _ start: CGFloat, _ size: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
            guard size > 0 else { return x }
            let position = x / size, startPage = (start / size).rounded()
            var page: CGFloat
            if v > 300 { page = position.rounded(.down) + 1 } else if v < -300 { page = position.rounded(.up) - 1 } else { page = position.rounded() }
            page = min(max(page, startPage - 1), startPage + 1)
            return min(max(page * size, lo), hi)
        }
        var t = o
        if _movesX { t.x = axis(o.x, v.x, _dragStartOffset.x, bounds.width, lo.x, hi.x) }
        if _movesY { t.y = axis(o.y, v.y, _dragStartOffset.y, bounds.height, lo.y, hi.y) }
        return t
    }

    // MARK: Motion

    private enum _Motion { case none, deceleration, settle }
    private var _motion = _Motion.none
    private var _axisX = _AxisMotion()
    private var _axisY = _AxisMotion()
    private var _scrollAnimation: (from: CGPoint, to: CGPoint, elapsed: CFTimeInterval)?
    private static let scrollAnimationDuration: CFTimeInterval = 0.3

    /// Stops deceleration, bouncing and animated scrolling where they are, without telling the delegate.
    private func _stopMotion() {
        _axisX = _AxisMotion()
        _axisY = _AxisMotion()
        _motion = .none
        _isDecelerating = false
        _scrollAnimation = nil
        _isScrollAnimating = false
        _zoomAnimation = nil
        _isZoomBouncing = false
    }

    /// Springs back into range if the content was left past an edge.
    private func _settleIfOutOfRange() {
        let o = contentOffset, lo = _minOffset, hi = _maxOffset
        if o.x < lo.x - 0.01 || o.x > hi.x + 0.01 { _axisX = _AxisMotion(mode: .spring(target: min(max(o.x, lo.x), hi.x), omega: _AxisMotion.bounceOmega)) }
        if o.y < lo.y - 0.01 || o.y > hi.y + 0.01 { _axisY = _AxisMotion(mode: .spring(target: min(max(o.y, lo.y), hi.y), omega: _AxisMotion.bounceOmega)) }
        guard _axisX.isActive || _axisY.isActive else { return }
        _motion = .settle
        _startTicking()
    }

    open func setContentOffset(_ contentOffset: CGPoint, animated: Bool) {
        _stopMotion()
        guard animated else {
            self.contentOffset = contentOffset
            return
        }
        guard contentOffset != self.contentOffset else { return }
        _scrollAnimation = (self.contentOffset, contentOffset, 0)
        _isScrollAnimating = true
        _showIndicators()
        _startTicking()
    }

    /// Moves the content offset by `delta` along with whatever is moving it (a drag, an animated scroll),
    /// so content that changed size above the visible area doesn't make the visible content jump.
    func _shiftContentOffset(by delta: CGPoint) {
        guard delta != .zero else { return }
        if _isDragging {
            _dragStartRaw.x += delta.x
            _dragStartRaw.y += delta.y
        }
        if var anim = _scrollAnimation {
            anim.from.x += delta.x; anim.from.y += delta.y
            anim.to.x += delta.x; anim.to.y += delta.y
            _scrollAnimation = anim
        }
        contentOffset = CGPoint(x: contentOffset.x + delta.x, y: contentOffset.y + delta.y)
    }

    /// Scrolls the least distance that shows `rect` (in content coordinates), within the scrollable range. A rect
    /// larger than the visible area on an axis shows its far edge there, as on iOS.
    open func scrollRectToVisible(_ rect: CGRect, animated: Bool) {
        let inset = _adjustedContentInset
        let o = contentOffset, lo = _minOffset, hi = _maxOffset
        let visible = CGRect(x: o.x + inset.left, y: o.y + inset.top,
                             width: bounds.width - inset.left - inset.right, height: bounds.height - inset.top - inset.bottom)
        var target = o
        if rect.width > visible.width || rect.maxX > visible.maxX {
            target.x = o.x + rect.maxX - visible.maxX
        } else if rect.minX < visible.minX {
            target.x = rect.minX - inset.left
        }
        if rect.height > visible.height || rect.maxY > visible.maxY {
            target.y = o.y + rect.maxY - visible.maxY
        } else if rect.minY < visible.minY {
            target.y = rect.minY - inset.top
        }
        target.x = min(max(target.x, lo.x), hi.x)
        target.y = min(max(target.y, lo.y), hi.y)
        setContentOffset(target, animated: animated)
    }

    open func stopScrollingAndZooming() {
        let wasDecelerating = _isDecelerating
        _stopMotion()
        if wasDecelerating { delegate?.scrollViewDidEndDecelerating(self) }
        _scheduleIndicatorHide()
    }

    // MARK: Frames

    private var _displayLink: CADisplayLink?
    private var _lastTick: CFTimeInterval?

    private func _startTicking() {
        guard _displayLink == nil else { return }
        _lastTick = nil
        let link = CADisplayLink { [weak self] link in
            MainActor.assumeIsolated {
                guard let self else { link.invalidate(); return }
                self._advance(to: link.timestamp)
            }
        }
        _displayLink = link
        link.add(to: .main, forMode: .common)
    }

    /// Whether anything is moving the content or zoom (deceleration, a bounce, an animation).
    var _isMoving: Bool { _motion != .none || _scrollAnimation != nil || _zoomAnimation != nil }

    private var _isBusy: Bool {
        _axisX.isActive || _axisY.isActive || _scrollAnimation != nil || _zoomAnimation != nil || _indicatorHide != nil
            || !_isDragging && (_stretchX.isActive || _stretchY.isActive)
    }

    /// Advances the physics and animations to `time` (the display link's frame time; tests pass their own).
    /// Each step integrates over the real time since the last frame, so motion doesn't depend on the frame rate.
    func _advance(to time: CFTimeInterval) {
        let dt = CGFloat(_lastTick.map { min(max(time - $0, 0), 1) } ?? 1.0 / 60)
        _lastTick = time

        if var anim = _scrollAnimation {
            anim.elapsed += CFTimeInterval(dt)
            let p = CGFloat(min(1, anim.elapsed / Self.scrollAnimationDuration))
            let e = p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2
            _scrollAnimation = p < 1 ? anim : nil
            contentOffset = CGPoint(x: anim.from.x + (anim.to.x - anim.from.x) * e, y: anim.from.y + (anim.to.y - anim.from.y) * e)
            if p >= 1 {
                _isScrollAnimating = false
                delegate?.scrollViewDidEndScrollingAnimation(self)
                if _motion == .none, _scrollAnimation == nil { _scheduleIndicatorHide() }
            }
        }

        if _axisX.isActive || _axisY.isActive {
            var o = contentOffset
            let lo = _minOffset, hi = _maxOffset, k = _decelerationExponent
            _axisX.step(&o.x, dt: dt, range: lo.x...hi.x, bounces: _bounces(vertical: false, atStart: o.x < lo.x || o.x <= hi.x && _axisX.velocity < 0), exponent: k)
            _axisY.step(&o.y, dt: dt, range: lo.y...hi.y, bounces: _bounces(vertical: true, atStart: o.y < lo.y || o.y <= hi.y && _axisY.velocity < 0), exponent: k)
            _stopAtStretchingEdge(&_axisX, &o.x, from: contentOffset.x, lo.x, hi.x, vertical: false)
            _stopAtStretchingEdge(&_axisY, &o.y, from: contentOffset.y, lo.y, hi.y, vertical: true)
            _absorb(&_axisX, vertical: false)
            _absorb(&_axisY, vertical: true)
            if o != contentOffset { contentOffset = o }
            if !_axisX.isActive && !_axisY.isActive { _finishAxisMotion() }
        }

        _stepStretch(dt)
        if _zoomAnimation != nil { _stepZoomAnimation(dt: CFTimeInterval(dt)) }
        _stepIndicatorFade(dt: CFTimeInterval(dt))

        if !_isBusy {
            _displayLink?.invalidate()
            _displayLink = nil
            _lastTick = nil
        }
    }

    private func _finishAxisMotion() {
        // Deceleration that ran out of speed comes to rest on a whole pixel; targets (an edge, a page, the
        // delegate's choice) are kept exactly.
        let scale = window?.screen.scale ?? UIScreen.main.scale
        let lo = _minOffset, hi = _maxOffset
        var o = contentOffset
        if _axisX.restedFreely { o.x = min(max((o.x * scale).rounded() / scale, lo.x), hi.x) }
        if _axisY.restedFreely { o.y = min(max((o.y * scale).rounded() / scale, lo.y), hi.y) }
        if o != contentOffset { contentOffset = o }
        let motion = _motion
        _motion = .none
        _isDecelerating = false
        if motion == .deceleration { delegate?.scrollViewDidEndDecelerating(self) }
        if _motion == .none, _scrollAnimation == nil { _scheduleIndicatorHide() }
    }

    // MARK: Scroll indicators

    open var showsVerticalScrollIndicator = true { didSet { _layoutIndicators() } }
    open var showsHorizontalScrollIndicator = true { didSet { _layoutIndicators() } }
    open var indicatorStyle: UIScrollView.IndicatorStyle = .default { didSet { _styleIndicators() } }
    open var verticalScrollIndicatorInsets: UIEdgeInsets = .zero { didSet { _layoutIndicators() } }
    open var horizontalScrollIndicatorInsets: UIEdgeInsets = .zero { didSet { _layoutIndicators() } }
    open var automaticallyAdjustsScrollIndicatorInsets = true { didSet { _layoutIndicators() } }
    open var scrollIndicatorInsets: UIEdgeInsets {
        get { verticalScrollIndicatorInsets }
        set { verticalScrollIndicatorInsets = newValue; horizontalScrollIndicatorInsets = newValue }
    }

    private var _verticalIndicator: _UIScrollViewScrollIndicator?
    private var _horizontalIndicator: _UIScrollViewScrollIndicator?
    /// Visible indicators fade once this runs out: (time since scheduled, delay before fading).
    private var _indicatorHide: (elapsed: CFTimeInterval, delay: CFTimeInterval)?
    private var _indicatorsShown = false
    private var _forceIndicators = false
    private static let indicatorFadeDuration: CFTimeInterval = 0.25
    private static let indicatorThickness: CGFloat = 3
    private static let indicatorMargin: CGFloat = 3

    open func flashScrollIndicators() {
        _showIndicators()
        _scheduleIndicatorHide(delay: 0.8)
    }

    open func withScrollIndicatorsShown(forContentOffsetChanges changes: () -> Void) {
        _forceIndicators = true
        changes()
        _forceIndicators = false
        _scheduleIndicatorHide()
    }

    private func _showIndicators() {
        _indicatorsShown = true
        _indicatorHide = nil
        _layoutIndicators()
        for indicator in [_verticalIndicator, _horizontalIndicator] {
            guard let indicator, !indicator.isHidden else { continue }
            indicator.alpha = 1
            // Indicators stay above the content.
            if let i = subviews.firstIndex(where: { $0 === indicator }),
               let last = subviews.lastIndex(where: { !($0 is _UIScrollViewScrollIndicator) }), i < last {
                bringSubviewToFront(indicator)
            }
        }
    }

    private func _scheduleIndicatorHide(delay: CFTimeInterval = 0.4) {
        guard _indicatorsShown else { return }
        _indicatorHide = (0, delay)
        _startTicking()
    }

    private func _stepIndicatorFade(dt: CFTimeInterval) {
        guard var hide = _indicatorHide else { return }
        hide.elapsed += dt
        let fade = (hide.elapsed - hide.delay) / Self.indicatorFadeDuration
        let alpha = CGFloat(min(1, max(0, 1 - fade)))
        for indicator in [_verticalIndicator, _horizontalIndicator] { indicator?.alpha = alpha }
        if fade >= 1 {
            _indicatorHide = nil
            _indicatorsShown = false
        } else {
            _indicatorHide = hide
        }
    }

    private var _indicatorColor: UIColor {
        switch indicatorStyle {
        case .black: return UIColor(white: 0, alpha: 0.35)
        case .white: return UIColor(white: 1, alpha: 0.45)
        default: return traitCollection.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.35) : UIColor(white: 0, alpha: 0.35)
        }
    }

    private func _styleIndicators() {
        let color = _indicatorColor
        _verticalIndicator?.backgroundColor = color
        _horizontalIndicator?.backgroundColor = color
    }

    /// The vertical or horizontal indicator, made (as a subview) the first time it's needed.
    private func _indicator(vertical: Bool) -> _UIScrollViewScrollIndicator {
        if let existing = vertical ? _verticalIndicator : _horizontalIndicator { return existing }
        let indicator = _UIScrollViewScrollIndicator(frame: .zero)
        indicator.alpha = 0
        indicator.backgroundColor = _indicatorColor
        if vertical { _verticalIndicator = indicator } else { _horizontalIndicator = indicator }
        addSubview(indicator)
        return indicator
    }

    /// Places the indicators along the edges of the visible area, sized to the visible fraction of the
    /// content and shortened while the content is pulled past an edge.
    private func _layoutIndicators() {
        guard _indicatorsShown || _verticalIndicator != nil || _horizontalIndicator != nil else { return }
        let adjusted = _adjustedContentInset
        let safe = automaticallyAdjustsScrollIndicatorInsets ? safeAreaInsets : .zero
        let o = contentOffset, size = bounds.size, lo = _minOffset, hi = _maxOffset
        let thickness = Self.indicatorThickness, margin = Self.indicatorMargin
        let contentHeight = contentSize.height + adjusted.top + adjusted.bottom
        let contentWidth = contentSize.width + adjusted.left + adjusted.right
        // Content within half a point of the bounds (fractional pixel sizes from Auto Layout) doesn't scroll
        // that way, so it gets no indicator.
        let showV = showsVerticalScrollIndicator && contentHeight > size.height + 0.5
        let showH = showsHorizontalScrollIndicator && contentWidth > size.width + 0.5

        func knob(track: CGFloat, visible: CGFloat, content: CGFloat, offset: CGFloat, lo: CGFloat, hi: CGFloat) -> (start: CGFloat, length: CGFloat) {
            guard track > 0, content > 0 else { return (0, 0) }
            var length = min(track, max(36, track * visible / content))
            var over: CGFloat = 0
            if offset < lo { over = lo - offset } else if offset > hi { over = offset - hi }
            length = max(min(7, track), length - over)
            let progress = hi > lo ? min(max((offset - lo) / (hi - lo), 0), 1) : 0
            return (progress * (track - length), length)
        }

        if showV || _verticalIndicator != nil {
            let indicator = _indicator(vertical: true)
            indicator.isHidden = !showV
            if showV {
                let insets = UIEdgeInsets(top: safe.top + verticalScrollIndicatorInsets.top, left: 0,
                                          bottom: safe.bottom + verticalScrollIndicatorInsets.bottom + (showH ? thickness + margin : 0),
                                          right: safe.right + verticalScrollIndicatorInsets.right)
                let track = size.height - insets.top - insets.bottom - 2 * margin
                let k = knob(track: track, visible: size.height, content: contentHeight, offset: o.y, lo: lo.y, hi: hi.y)
                indicator.frame = CGRect(x: o.x + size.width - insets.right - margin - thickness, y: o.y + insets.top + margin + k.start,
                                         width: thickness, height: k.length)
            }
        }
        if showH || _horizontalIndicator != nil {
            let indicator = _indicator(vertical: false)
            indicator.isHidden = !showH
            if showH {
                let insets = UIEdgeInsets(top: 0, left: safe.left + horizontalScrollIndicatorInsets.left,
                                          bottom: safe.bottom + horizontalScrollIndicatorInsets.bottom,
                                          right: safe.right + horizontalScrollIndicatorInsets.right + (showV ? thickness + margin : 0))
                let track = size.width - insets.left - insets.right - 2 * margin
                let k = knob(track: track, visible: size.width, content: contentWidth, offset: o.x, lo: lo.x, hi: hi.x)
                indicator.frame = CGRect(x: o.x + insets.left + margin + k.start, y: o.y + size.height - insets.bottom - margin - thickness,
                                         width: k.length, height: thickness)
            }
        }
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _styleIndicators()
    }

    private func _didScroll() {
        setNeedsLayout()
        // Views pinned to the frame guide stay put as the content moves.
        // So do views inside it constrained to views outside it.
        if _alStorage?.scrollFrameGuide?._solvedFrame.map({ $0.origin != bounds.origin }) == true
            || _alStorage?.solvedBoundsOrigin.map({ $0 != bounds.origin }) == true { _alDidScroll() }
        if _isDragging || _isDecelerating || _isScrollAnimating || _isZooming || _forceIndicators || _motion != .none {
            _showIndicators()
        } else {
            _layoutIndicators()
        }
        _refreshControl?._scrollViewDidScroll()
        if let selection = _TextSelectionUI.active, selection.host === self { selection.update() }
        delegate?.scrollViewDidScroll(self)
        _ScrollTracking.scrollViewDidScroll(self)
        _ContainerHooks.scrollViewDidChange(self)
        _ScrollEdgeEffects.update(self)
    }

    // MARK: Refreshing

    private var _refreshControl: UIRefreshControl?

    /// A pull-to-refresh control above the content: pulling down far enough starts it refreshing.
    open var refreshControl: UIRefreshControl? {
        get { _refreshControl }
        set {
            guard newValue !== _refreshControl else { return }
            _refreshControl?._detach()
            _refreshControl = newValue
            if let control = newValue {
                insertSubview(control, at: 0)
                control._attach(to: self)
            }
            _updateAdjustedContentInset()
        }
    }

    // MARK: Zooming

    open var minimumZoomScale: CGFloat = 1 { didSet { _updateZoomGesture() } }
    open var maximumZoomScale: CGFloat = 1 { didSet { _updateZoomGesture() } }
    open var bouncesZoom = true
    private var _zoomScale: CGFloat = 1
    private var _pinchStartScale: CGFloat = 1
    /// The point under the pinch, in the zoomed view's own coordinates.
    private var _pinchAnchor = CGPoint.zero
    private var _pinchCenter = CGPoint.zero

    private var _zoomEnabled: Bool { maximumZoomScale > minimumZoomScale }
    private var _zoomView: UIView? { delegate?.viewForZooming(in: self) }

    private func _updateZoomGesture() {
        let attached = gestureRecognizers?.contains { $0 === _pinchRecognizer } ?? false
        if _zoomEnabled && !attached { addGestureRecognizer(_pinchRecognizer) }
        if !_zoomEnabled && attached { removeGestureRecognizer(_pinchRecognizer) }
    }

    open var zoomScale: CGFloat {
        get { _zoomScale }
        set { setZoomScale(newValue, animated: false) }
    }

    private func _clampedZoom(_ scale: CGFloat) -> CGFloat {
        min(max(scale, minimumZoomScale), max(minimumZoomScale, maximumZoomScale))
    }

    /// Scales the zoomed view, keeping its frame's origin, and sizes the content to it.
    private func _applyZoom(_ scale: CGFloat) {
        guard let z = _zoomView, scale > 0 else { _zoomScale = scale; return }
        let before = z.frame.origin
        z.transform = CGAffineTransform(scaleX: scale, y: scale)
        let after = z.frame.origin
        z.center = CGPoint(x: z.center.x + before.x - after.x, y: z.center.y + before.y - after.y)
        _zoomScale = scale
        contentSize = z.frame.size
        delegate?.scrollViewDidZoom(self)
    }

    /// Zooms so that `anchor` (in the zoomed view's coordinates) sits at `point` of the visible area.
    private func _zoom(_ scale: CGFloat, anchor: CGPoint, at point: CGPoint, clamp: Bool) {
        _applyZoom(scale)
        guard let z = _zoomView else { return }
        let p = z.convert(anchor, to: self)
        var o = CGPoint(x: p.x - point.x, y: p.y - point.y)
        if clamp {
            let lo = _minOffset, hi = _maxOffset
            o.x = min(max(o.x, lo.x), hi.x)
            o.y = min(max(o.y, lo.y), hi.y)
        }
        contentOffset = o
    }

    private var _visibleCenterAnchor: (anchor: CGPoint, point: CGPoint)? {
        guard let z = _zoomView else { return nil }
        let point = CGPoint(x: bounds.width / 2, y: bounds.height / 2)
        let anchor = z.convert(CGPoint(x: contentOffset.x + point.x, y: contentOffset.y + point.y), from: self)
        return (anchor, point)
    }

    open func setZoomScale(_ scale: CGFloat, animated: Bool) {
        let target = _clampedZoom(scale)
        guard let center = _visibleCenterAnchor else { _zoomScale = target; return }
        _stopMotion()
        if animated {
            guard target != _zoomScale else { return }
            _zoomAnimation = _ZoomAnimation(from: _zoomScale, to: target, anchor: center.anchor, point: center.point,
                                            fromOffset: nil, toOffset: nil)
            _startTicking()
        } else {
            _zoom(target, anchor: center.anchor, at: center.point, clamp: true)
        }
    }

    /// Zooms so `rect` (in the zoomed view's coordinates) fills the view, centered.
    open func zoom(to rect: CGRect, animated: Bool) {
        guard let z = _zoomView, rect.width > 0, rect.height > 0 else { return }
        let scale = _clampedZoom(min(bounds.width / rect.width, bounds.height / rect.height))
        let origin = z.frame.origin
        let size = CGSize(width: z.bounds.width * scale, height: z.bounds.height * scale)
        let inset = _adjustedContentInset
        var o = CGPoint(x: origin.x + (rect.midX - z.bounds.minX) * scale - bounds.width / 2,
                        y: origin.y + (rect.midY - z.bounds.minY) * scale - bounds.height / 2)
        o.x = min(max(o.x, -inset.left), max(-inset.left, size.width + inset.right - bounds.width))
        o.y = min(max(o.y, -inset.top), max(-inset.top, size.height + inset.bottom - bounds.height))
        _stopMotion()
        if animated {
            _zoomAnimation = _ZoomAnimation(from: _zoomScale, to: scale, anchor: .zero, point: .zero, fromOffset: contentOffset, toOffset: o)
            _startTicking()
        } else {
            _applyZoom(scale)
            contentOffset = o
        }
    }

    private struct _ZoomAnimation {
        var from: CGFloat, to: CGFloat
        var anchor: CGPoint, point: CGPoint
        var fromOffset: CGPoint?, toOffset: CGPoint?
        var elapsed: CFTimeInterval = 0
        var notifyEnd = true
    }
    private var _zoomAnimation: _ZoomAnimation?

    private func _stepZoomAnimation(dt: CFTimeInterval) {
        guard var anim = _zoomAnimation else { return }
        anim.elapsed += dt
        let p = CGFloat(min(1, anim.elapsed / 0.3))
        let e = 1 - pow(1 - p, 3)
        let scale = anim.from + (anim.to - anim.from) * e
        if let from = anim.fromOffset, let to = anim.toOffset {
            _applyZoom(scale)
            contentOffset = CGPoint(x: from.x + (to.x - from.x) * e, y: from.y + (to.y - from.y) * e)
        } else {
            _zoom(scale, anchor: anim.anchor, at: anim.point, clamp: true)
        }
        _zoomAnimation = p < 1 ? anim : nil
        guard p >= 1 else { return }
        _isZoomBouncing = false
        if anim.notifyEnd { delegate?.scrollViewDidEndZooming(self, with: _zoomView, atScale: _zoomScale) }
        _settleIfOutOfRange()
    }

    private func _handlePinch() {
        guard let z = _zoomView else { return }
        let pinch = _pinchRecognizer
        func center() -> CGPoint {
            let p = pinch.location(in: self)
            return CGPoint(x: p.x - contentOffset.x, y: p.y - contentOffset.y)
        }
        switch pinch.state {
        case .began:
            _stopMotion()
            _isZooming = true
            _pinchStartScale = _zoomScale
            _pinchCenter = center()
            _pinchAnchor = z.convert(pinch.location(in: self), from: self)
            delegate?.scrollViewWillBeginZooming(self, with: z)
            _showIndicators()
            _zoom(_bandedZoom(_pinchStartScale * pinch.scale), anchor: _pinchAnchor, at: _pinchCenter, clamp: false)
        case .changed:
            _pinchCenter = center()
            _zoom(_bandedZoom(_pinchStartScale * pinch.scale), anchor: _pinchAnchor, at: _pinchCenter, clamp: false)
        case .ended, .cancelled:
            _isZooming = false
            let target = _clampedZoom(_zoomScale)
            if abs(target - _zoomScale) > 0.0001 {
                _isZoomBouncing = true
                _zoomAnimation = _ZoomAnimation(from: _zoomScale, to: target, anchor: _pinchAnchor, point: _pinchCenter,
                                                fromOffset: nil, toOffset: nil)
                _startTicking()
            } else {
                delegate?.scrollViewDidEndZooming(self, with: z, atScale: _zoomScale)
                if !_isDragging { _settleIfOutOfRange() }
                if _motion == .none { _scheduleIndicatorHide() }
            }
        default:
            break
        }
    }

    /// Past the zoom limits, the scale rubber-bands (in log space) when `bouncesZoom` is on.
    private func _bandedZoom(_ raw: CGFloat) -> CGFloat {
        let lo = minimumZoomScale, hi = max(minimumZoomScale, maximumZoomScale)
        guard raw > 0, lo > 0 else { return _clampedZoom(raw) }
        guard bouncesZoom else { return _clampedZoom(raw) }
        if raw > hi { return hi * exp(Self._rubberBand(log(raw / hi), dimension: 0.5)) }
        if raw < lo { return lo / exp(Self._rubberBand(log(lo / raw), dimension: 0.5)) }
        return raw
    }

    // MARK: Layout guides

    /// The content's rectangle (origin zero, the content size). Constraints that size it from the content
    /// (edges pinned to it) set `contentSize`, as on iOS.
    open var contentLayoutGuide: UILayoutGuide { _alSystemGuide(.scrollContent) }
    /// The scroll view's own frame, untouched by scrolling: pin content to it to keep it in place, or match its
    /// width for content that scrolls only vertically.
    open var frameLayoutGuide: UILayoutGuide { _alSystemGuide(.scrollFrame) }

    // MARK: Edge effects and other members (UIScrollView+Extras.swift)

    var _edgeEffects: [UIScrollEdgeEffect] = []
    open var topEdgeEffect: UIScrollEdgeEffect { _edgeEffect(.top) }
    open var leftEdgeEffect: UIScrollEdgeEffect { _edgeEffect(.left) }
    open var bottomEdgeEffect: UIScrollEdgeEffect { _edgeEffect(.bottom) }
    open var rightEdgeEffect: UIScrollEdgeEffect { _edgeEffect(.right) }

    /// Stored: where content smaller than the scroll view sits (unit coordinates); content here stays at the
    /// top-left, as with the default.
    open var contentAlignmentPoint: CGPoint = .zero
    /// Stored; nested scroll views here hand nothing to their parents at their edges.
    open var transfersHorizontalScrollingToParent = true
    open var transfersVerticalScrollingToParent = true
    private var _directionalPress: UIGestureRecognizer?
    /// A focus-engine (game controller and remote) recognizer; Android sends no directional presses to it,
    /// so it never recognizes.
    open var directionalPressGestureRecognizer: UIGestureRecognizer {
        if let r = _directionalPress { return r }
        let r = UIGestureRecognizer()
        r.isEnabled = false
        _directionalPress = r
        return r
    }

    // MARK: @generated stubs begin UIScrollView
    // MARK: @generated stubs end
}

// MARK: - Physics

/// One axis of the motion after a drag: exponential deceleration (iOS's `decelerationRate` per
/// millisecond) or Android's, a critically damped spring (bouncing back at an edge, paging), or an exponential
/// approach to a target the delegate chose. Each step is integrated exactly over `dt`.
struct _AxisMotion {
    enum Mode {
        case none
        case decelerate
        case spring(target: CGFloat, omega: CGFloat)
        case approach(target: CGFloat, exponent: CGFloat)
        case fling(_SplineFling)
    }

    var mode: Mode = .none
    /// Points per second.
    var velocity: CGFloat = 0
    /// Set when deceleration ran out of speed within range (rather than reaching a target).
    var restedFreely = false
    /// The speed at which it stopped at an edge that doesn't bounce.
    var edgeVelocity: CGFloat = 0

    /// The bounce back from an edge: about half a second to settle.
    static let bounceOmega: CGFloat = 14
    /// Paging and delegate-chosen targets settle faster.
    static let pagingOmega: CGFloat = 20
    /// Below this speed (points per second) deceleration stops.
    static let stopVelocity: CGFloat = 6

    init(mode: Mode = .none, velocity: CGFloat = 0) {
        self.mode = mode
        self.velocity = velocity
    }

    var isActive: Bool { if case .none = mode { return false } else { return true } }

    /// The motion after the finger lifts at `position` with `velocity`, toward `target` if the delegate or
    /// paging chose one, else decelerating freely.
    static func afterDrag(position x: CGFloat, velocity v: CGFloat, target: CGFloat?, range: ClosedRange<CGFloat>, paging: Bool) -> _AxisMotion {
        guard let t = target else {
            let outOfRange = x < range.lowerBound || x > range.upperBound
            return outOfRange || abs(v) >= stopVelocity ? _AxisMotion(mode: .decelerate, velocity: v) : _AxisMotion()
        }
        let d = t - x
        if abs(d) < 0.25 && abs(v) < stopVelocity { return _AxisMotion() }
        var vel = v
        if d * vel > 0 {
            // Heading for the target: decelerate exponentially onto it if a plausible rate does that.
            if !paging {
                let exponent = -vel / d
                let rate = exp(exponent / 1000)
                if rate >= 0.9 && rate <= 0.9995 { return _AxisMotion(mode: .approach(target: t, exponent: exponent), velocity: vel) }
            }
            // A critically damped spring overshoots when it starts faster than omega · distance.
            vel = (vel > 0 ? 1 : -1) * min(abs(vel), pagingOmega * abs(d))
        }
        return _AxisMotion(mode: .spring(target: t, omega: pagingOmega), velocity: vel)
    }

    /// Slows down as Android does, if it would slow down freely.
    mutating func followSpline() {
        if case .decelerate = mode { mode = .fling(_SplineFling(velocity: velocity)) }
    }

    /// Decelerates for `t` seconds: v(t) = v·e^(k·t), so x moves by v·(e^(k·t) − 1)/k.
    private mutating func advance(_ x: inout CGFloat, by t: CGFloat, exponent k: CGFloat) {
        let decay = exp(k * t)
        x += velocity * (decay - 1) / k
        velocity *= decay
    }

    /// When deceleration from `x` reaches `edge`, if it ever does.
    private func crossingTime(from x: CGFloat, to edge: CGFloat, exponent k: CGFloat) -> CGFloat? {
        guard velocity != 0 else { return nil }
        let arg = 1 + (edge - x) * k / velocity
        guard arg > 0 else { return nil }
        return max(0, log(arg) / k)
    }

    mutating func step(_ x: inout CGFloat, dt: CGFloat, range: ClosedRange<CGFloat>, bounces: Bool, exponent k: CGFloat) {
        var remaining = dt
        var guardCount = 0
        while remaining > 0, guardCount < 8 {
            guardCount += 1
            switch mode {
            case .none:
                return
            case .decelerate:
                let lo = range.lowerBound, hi = range.upperBound
                if x < lo || x > hi {
                    // Past an edge: coast back in if heading in fast enough, else spring back.
                    let edge = x < lo ? lo : hi
                    guard bounces else { x = edge; velocity = 0; mode = .none; return }
                    if (edge - x) * velocity > 0, let t = crossingTime(from: x, to: edge, exponent: k) {
                        if t > remaining { advance(&x, by: remaining, exponent: k); return }
                        advance(&x, by: t, exponent: k)
                        x = edge
                        remaining -= t
                        continue
                    }
                    mode = .spring(target: edge, omega: Self.bounceOmega)
                    continue
                }
                if abs(velocity) < Self.stopVelocity { velocity = 0; mode = .none; restedFreely = true; return }
                // Leaving the range within this step: bounce (or stop) at the edge.
                let edge = velocity > 0 ? hi : lo
                if let t = crossingTime(from: x, to: edge, exponent: k), t <= remaining {
                    advance(&x, by: t, exponent: k)
                    x = edge
                    remaining -= t
                    if bounces { mode = .spring(target: edge, omega: Self.bounceOmega) } else { edgeVelocity = velocity; velocity = 0; mode = .none; return }
                    continue
                }
                advance(&x, by: remaining, exponent: k)
                remaining = 0
                if abs(velocity) < Self.stopVelocity { velocity = 0; mode = .none; restedFreely = true }
            case .fling(var fling):
                let edge = velocity > 0 ? range.upperBound : range.lowerBound
                x += fling.advance(remaining)
                remaining = 0
                if velocity > 0 ? x > edge : x < edge {
                    x = edge
                    if bounces { mode = .spring(target: edge, omega: Self.bounceOmega) } else { edgeVelocity = velocity; velocity = 0; mode = .none }
                    return
                }
                velocity = fling.velocity
                mode = .fling(fling)
                if fling.isDone { velocity = 0; mode = .none; restedFreely = true }
            case .spring(let target, let omega):
                let e0 = x - target, v0 = velocity
                let c = v0 + omega * e0
                let decay = exp(-omega * remaining)
                x = target + (e0 + c * remaining) * decay
                velocity = (v0 - omega * c * remaining) * decay
                remaining = 0
                if abs(x - target) < 0.25 && abs(velocity) < Self.stopVelocity { x = target; velocity = 0; mode = .none }
            case .approach(let target, let exponent):
                let decay = exp(exponent * remaining)
                x = target - (target - x) * decay
                velocity = exponent * (target - x)
                remaining = 0
                if abs(target - x) < 0.25 { x = target; velocity = 0; mode = .none }
            }
        }
    }
}

// MARK: - Recognizers and indicators

/// The scroll view's pan recognizer: tells the scroll view when touches come down and when it's done.
@MainActor final class _UIScrollViewPanGestureRecognizer: UIPanGestureRecognizer {
    weak var scrollView: UIScrollView?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        let first = state == .possible && _touches.count == touches.count
        super.touchesBegan(touches, with: event)
        if first { scrollView?._touchDown(touches) }
    }

    override func reset() {
        super.reset()
        scrollView?._panDidReset()
    }
}

/// Holds content views' `touchesBegan` back for 150 ms, or until the finger lifts, so a touch that turns
/// into a scroll never reaches them (`delaysContentTouches`). It never recognizes.
@MainActor final class _UIScrollViewDelayedTouchesBeganGestureRecognizer: UIGestureRecognizer {
    static let delay: TimeInterval = 0.15
    private var timer: DispatchWorkItem?

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        delaysTouchesBegan = true
        cancelsTouchesInView = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard timer == nil, state == .possible else { return }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.state == .possible, !self._touches.isEmpty else { return }
                self.state = .failed
                _TouchRouter.shared.releaseDelayedTouches()
            }
        }
        timer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.delay, execute: work)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if state == .possible { state = .failed }
    }

    override func reset() {
        timer?.cancel()
        timer = nil
    }
}

/// The delegate of the scroll view's recognizers. Its pan and pinch work together, and a subclass of
/// the scroll view that adopts `UIGestureRecognizerDelegate` answers the rest, as it would on iOS (where
/// the scroll view is its recognizers' delegate).
@MainActor final class _UIScrollViewGestureDelegate: NSObject, UIGestureRecognizerDelegate {
    weak var scrollView: UIScrollView?

    private var forwardee: (any UIGestureRecognizerDelegate)? { scrollView as? any UIGestureRecognizerDelegate }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        if let s = scrollView {
            let own: [UIGestureRecognizer] = [s._panRecognizer, s._pinchRecognizer]
            if own.contains(where: { $0 === gestureRecognizer }) && own.contains(where: { $0 === otherGestureRecognizer }) { return true }
            // The touch delay never recognizes, so it needn't block or be blocked.
            if gestureRecognizer === s._delayRecognizer || otherGestureRecognizer === s._delayRecognizer { return true }
        }
        if let d = forwardee, let answer = _OptionalRequirement.probe({ d.gestureRecognizer(gestureRecognizer, shouldRecognizeSimultaneouslyWith: otherGestureRecognizer) }) {
            return answer
        }
        return false
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if let d = forwardee, let answer = _OptionalRequirement.probe({ d.gestureRecognizer(gestureRecognizer, shouldReceive: touch) }) {
            return answer
        }
        return true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        if let d = forwardee, let answer = _OptionalRequirement.probe({ d.gestureRecognizer(gestureRecognizer, shouldRequireFailureOf: otherGestureRecognizer) }) {
            return answer
        }
        return false
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        if let d = forwardee, let answer = _OptionalRequirement.probe({ d.gestureRecognizer(gestureRecognizer, shouldBeRequiredToFailBy: otherGestureRecognizer) }) {
            return answer
        }
        return false
    }
}

/// A scroll indicator: a thin rounded bar, a subview of the scroll view as on iOS.
@MainActor final class _UIScrollViewScrollIndicator: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.cornerRadius = 1.5
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }
}
