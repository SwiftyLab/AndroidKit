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

/// A slider, as the theme has it (`UITheme.Controls.Slider`): a track filled with the tint color up to the value, and a
/// thumb. iOS's has a 4-point track under a white 28-point thumb with a shadow. Material's has a 16-point track with a gap
/// on either side of a narrow bar, and a dot at its end. Drag the thumb, or touch the track to move the thumb there and
/// drag on. It sends `.valueChanged` (and `.primaryActionTriggered`) as the value changes, or once at the end of the drag
/// when `isContinuous` is false. `trackRect(forBounds:)`, `thumbRect(forBounds:trackRect:value:)` and the value
/// image rects can be overridden; images set for the current state (falling back to `.normal`) replace the
/// drawn track and thumb.
@preconcurrency @MainActor open class UISlider: UIControl {
    private var _style: UITheme.Controls.Slider { traitCollection.theme._control(\.slider) }
    private var _appliedStyle = UITheme.current._control(\.slider)
    private static let _imagePadding: CGFloat = 12

    private var _value: Float = 0
    private var _minimumValue: Float = 0
    private var _maximumValue: Float = 1

    private let _minimumTrack = UIImageView()
    private let _maximumTrack = UIImageView()
    private let _thumb = UIImageView()
    /// In themes with a gap around the thumb: the dot at the track's end, and the track before a neutral value with its dot.
    private var _stop: UIView?
    private var _startTrack: UIView?
    private var _startStop: UIView?
    private let _minimumValueImageView = UIImageView()
    private let _maximumValueImageView = UIImageView()

    private var _thumbImages = _PerState<UIImage>()
    private var _minimumTrackImages = _PerState<UIImage>()
    private var _maximumTrackImages = _PerState<UIImage>()

    /// The distance from the touch to the thumb's center along the track, kept during a drag.
    private var _grabOffset: CGFloat = 0
    private var _valueAtTouchDown: Float = 0

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _setUp()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _setUp()
    }

    private func _setUp() {
        for v in [_maximumTrack, _minimumTrack, _minimumValueImageView, _maximumValueImageView, _thumb] {
            v.isUserInteractionEnabled = false
            addSubview(v)
        }
        _minimumValueImageView.contentMode = .center
        _maximumValueImageView.contentMode = .center
        _thumb.contentMode = .center
        _updateAppearance()
    }

    // MARK: Value

    open var value: Float {
        get { _value }
        set { setValue(newValue, animated: false) }
    }

    open func setValue(_ value: Float, animated: Bool) {
        _value = _clamp(value, _minimumValue, _maximumValue)
        _AccessibilityTree.setNeedsUpdate()
        if animated && window != nil {
            UIView.animate(withDuration: 0.25, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) { self._layoutParts() }
        } else {
            setNeedsLayout()
        }
    }

    open var minimumValue: Float {
        get { _minimumValue }
        set {
            _minimumValue = newValue
            if _maximumValue < newValue { _maximumValue = newValue }
            setValue(_value, animated: false)
        }
    }

    open var maximumValue: Float {
        get { _maximumValue }
        set {
            _maximumValue = newValue
            if _minimumValue > newValue { _minimumValue = newValue }
            setValue(_value, animated: false)
        }
    }

    open var isContinuous = true

    /// The value as a fraction of the range, 0 at the minimum.
    private func _fraction(_ value: Float) -> CGFloat {
        let range = _maximumValue - _minimumValue
        return range > 0 ? CGFloat((value - _minimumValue) / range) : 0
    }

    // MARK: Appearance

    open var minimumValueImage: UIImage? { didSet { _updateAppearance(); invalidateIntrinsicContentSize() } }
    open var maximumValueImage: UIImage? { didSet { _updateAppearance(); invalidateIntrinsicContentSize() } }
    open var minimumTrackTintColor: UIColor? {
        didSet {
            _updateAppearance()
            _appearanceDidSet(.sliderMinimumTint, \UISlider.minimumTrackTintColor)
        }
    }
    open var maximumTrackTintColor: UIColor? {
        didSet {
            _updateAppearance()
            _appearanceDidSet(.sliderMaximumTint, \UISlider.maximumTrackTintColor)
        }
    }
    open var thumbTintColor: UIColor? { didSet { _updateAppearance(); _appearanceDidSet(.sliderThumbTint, \UISlider.thumbTintColor) } }
    open var sliderStyle: UISlider.Style = .default { didSet { _updateAppearance() } }
    open var preferredBehavioralStyle: UIBehavioralStyle = .automatic
    open var behavioralStyle: UIBehavioralStyle { .pad }

    open func setThumbImage(_ image: UIImage?, for state: UIControl.State) {
        _thumbImages[exactly: state] = image
        _updateAppearance()
    }
    open func thumbImage(for state: UIControl.State) -> UIImage? { _thumbImages[exactly: state] }

    open func setMinimumTrackImage(_ image: UIImage?, for state: UIControl.State) {
        _minimumTrackImages[exactly: state] = image
        _updateAppearance()
    }
    open func minimumTrackImage(for state: UIControl.State) -> UIImage? { _minimumTrackImages[exactly: state] }

    open func setMaximumTrackImage(_ image: UIImage?, for state: UIControl.State) {
        _maximumTrackImages[exactly: state] = image
        _updateAppearance()
    }
    open func maximumTrackImage(for state: UIControl.State) -> UIImage? { _maximumTrackImages[exactly: state] }

    open var currentThumbImage: UIImage? { _thumbImages.value(for: state) }
    open var currentMinimumTrackImage: UIImage? { _minimumTrackImages.value(for: state) }
    open var currentMaximumTrackImage: UIImage? { _maximumTrackImages.value(for: state) }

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
            // A slider with a height of its own keeps it. Auto Layout asks for the intrinsic size again.
            if bounds.height == _appliedStyle.height { _resize(to: CGSize(width: bounds.width, height: intrinsicContentSize.height)) }
            _appliedStyle = style
            invalidateIntrinsicContentSize()
        }
        _updateAppearance()
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        _updateStyle()
    }

    override func _controlStateDidChange() {
        super._controlStateDidChange()
        _updateAppearance()
    }

    private func _updateAppearance() {
        let traits = traitCollection, theme = traits.theme, style = theme._control(\.slider), state = _styleState
        func configure(_ view: UIImageView, image: UIImage?, color: UIColor) {
            if let image {
                view.image = image
                view.backgroundColor = nil
            } else {
                view.image = nil
                view.backgroundColor = color
            }
        }
        configure(_minimumTrack, image: currentMinimumTrackImage, color: style.minimumTrack.resolved(state, own: minimumTrackTintColor, tint: _effectiveTint, with: traits))
        configure(_maximumTrack, image: currentMaximumTrackImage, color: style.maximumTrack.resolved(state, own: maximumTrackTintColor, with: traits))
        _startTrack?.backgroundColor = _maximumTrack.backgroundColor

        if let image = currentThumbImage {
            _thumb.image = image
            _thumb.backgroundColor = nil
            _thumb.layer.cornerRadius = 0
            _thumb.layer.shadowOpacity = 0
        } else {
            _thumb.image = nil
            _thumb.backgroundColor = style.thumb.resolved(state, own: thumbTintColor, tint: _effectiveTint, with: traits)
            style.thumbShadow.apply(to: _thumb.layer)
        }
        _thumb.isHidden = sliderStyle == .thumbless

        _minimumValueImageView.image = minimumValueImage
        _minimumValueImageView.tintColor = UIColor.secondaryLabel.resolvedColor(with: traits)
        _maximumValueImageView.image = maximumValueImage
        _maximumValueImageView.tintColor = UIColor.secondaryLabel.resolvedColor(with: traits)

        for v in [_minimumTrack, _maximumTrack] { v.alpha = isEnabled ? 1 : style.disabledTrackOpacity }
        for v in [_minimumValueImageView, _maximumValueImageView] { v.alpha = _disabledAlpha }
        _thumb.alpha = isEnabled ? 1 : style.disabledThumbOpacity
        setNeedsLayout()
    }

    // MARK: Geometry

    open func minimumValueImageRect(forBounds bounds: CGRect) -> CGRect {
        guard let size = minimumValueImage?.size else { return CGRect(x: bounds.minX, y: bounds.midY, width: 0, height: 0) }
        return CGRect(x: bounds.minX, y: bounds.midY - size.height / 2, width: size.width, height: size.height)
    }

    open func maximumValueImageRect(forBounds bounds: CGRect) -> CGRect {
        guard let size = maximumValueImage?.size else { return CGRect(x: bounds.maxX, y: bounds.midY, width: 0, height: 0) }
        return CGRect(x: bounds.maxX - size.width, y: bounds.midY - size.height / 2, width: size.width, height: size.height)
    }

    open func trackRect(forBounds bounds: CGRect) -> CGRect {
        var minX = bounds.minX, maxX = bounds.maxX
        if minimumValueImage != nil { minX = minimumValueImageRect(forBounds: bounds).maxX + UISlider._imagePadding }
        if maximumValueImage != nil { maxX = maximumValueImageRect(forBounds: bounds).minX - UISlider._imagePadding }
        let height = currentMinimumTrackImage?.size.height ?? currentMaximumTrackImage?.size.height ?? traitCollection.theme._control(\.slider.trackHeight)
        // Right to left the value images swap sides (see `_layoutParts`), and the track with them.
        if effectiveUserInterfaceLayoutDirection == .rightToLeft {
            (minX, maxX) = (bounds.minX + bounds.maxX - maxX, bounds.minX + bounds.maxX - minX)
        }
        return CGRect(x: minX, y: bounds.midY - height / 2, width: max(0, maxX - minX), height: height)
    }

    private var _thumbSize: CGSize {
        if sliderStyle == .thumbless { return .zero }
        return currentThumbImage?.size ?? traitCollection.theme._control(\.slider.thumbSize)
    }

    open func thumbRect(forBounds bounds: CGRect, trackRect rect: CGRect, value: Float) -> CGRect {
        let size = _thumbSize
        let range = _maximumValue - _minimumValue
        let fraction = range > 0 ? CGFloat((_clamp(value, _minimumValue, _maximumValue) - _minimumValue) / range) : 0
        let travel = max(0, rect.width - size.width)
        let x = effectiveUserInterfaceLayoutDirection == .rightToLeft
            ? rect.maxX - size.width - fraction * travel : rect.minX + fraction * travel
        return CGRect(x: x, y: rect.midY - size.height / 2, width: size.width, height: size.height)
    }

    private func _layoutParts() {
        let theme = traitCollection.theme, style = theme._control(\.slider)
        let track = trackRect(forBounds: bounds)
        var thumb = thumbRect(forBounds: bounds, trackRect: track, value: _value)
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        // The filled part runs from the minimum end to the thumb's center.
        let split = sliderStyle == .thumbless ? (rtl ? track.maxX - _fraction(_value) * track.width : track.minX + _fraction(_value) * track.width) : thumb.midX
        let left = CGRect(x: track.minX, y: track.minY, width: max(0, split - track.minX), height: track.height)
        let right = CGRect(x: split, y: track.minY, width: max(0, track.maxX - split), height: track.height)
        // Track images stretch to fill their part.
        _minimumTrack.frame = rtl ? right : left
        _maximumTrack.frame = rtl ? left : right
        let hasTrackImages = currentMinimumTrackImage != nil || currentMaximumTrackImage != nil
        if currentThumbImage == nil {
            // Only the drawn thumb narrows: its travel is the same while pressed.
            if _styleState == .pressed || _styleState == .focused {
                thumb = thumb.insetBy(dx: max(0, (style.thumbSize.width - style.pressedThumbWidth) / 2), dy: 0)
            }
            _thumb.layer.cornerRadius = theme.shapes.radius(style.thumbCorner, for: thumb.size)
        }
        // Images, for the thumb too, are laid out as iOS does it, with the thumb over the track.
        let hasGap = style.thumbGap > 0 && !hasTrackImages && currentThumbImage == nil
        if hasGap {
            _layoutTrackWithGap(track: track, thumb: thumb, style: style, shapes: theme.shapes, rtl: rtl)
        } else {
            for view in [_stop, _startTrack, _startStop] { view?.isHidden = true }
            let radius = theme.shapes.radius(style.trackCorner, for: track.size)
            for (view, image) in [(_minimumTrack, currentMinimumTrackImage), (_maximumTrack, currentMaximumTrackImage)] {
                view.isHidden = false
                let radius = image == nil ? radius : 0
                _CornerResolver.apply([radius, radius, radius, radius], to: view.layer)
            }
        }
        _thumb.frame = thumb
        let leading = minimumValueImageRect(forBounds: bounds), trailing = maximumValueImageRect(forBounds: bounds)
        _minimumValueImageView.frame = rtl ? CGRect(x: bounds.maxX - leading.maxX, y: leading.minY, width: leading.width, height: leading.height) : leading
        _maximumValueImageView.frame = rtl ? CGRect(x: bounds.maxX - trailing.maxX, y: trailing.minY, width: trailing.width, height: trailing.height) : trailing
        _layoutTrackConfiguration(track: track, thumb: thumb, minimumTrack: _minimumTrack, maximumTrack: _maximumTrack, thumbView: _thumb, hasGap: hasGap, fills: !hasGap && !hasTrackImages)
    }

    /// The track in pieces with space around the thumb, as drawTrack in material3's Slider.kt has it: a piece no longer
    /// than its corners isn't shown. The fill from a neutral value has a gap there too, before the rest of the track.
    private func _layoutTrackWithGap(track: CGRect, thumb: CGRect, style: UITheme.Controls.Slider, shapes: UITheme.Shapes, rtl: Bool) {
        let end = shapes.radius(style.trackCorner, for: track.size), inside = shapes.radius(style.trackInsideCorner, for: track.size)
        // Along the track from the minimum value.
        let value = sliderStyle == .thumbless ? _fraction(_value) * track.width : rtl ? track.maxX - thumb.midX : thumb.midX - track.minX
        let gap = sliderStyle == .thumbless ? 0 : thumb.width / 2 + style.thumbGap
        let neutral = CGFloat(trackConfiguration?.neutralValue ?? 0) * track.width
        let fill = value >= neutral ? (neutral, value - gap) : (value + gap, neutral)

        func place(_ view: UIView, _ from: CGFloat, _ to: CGFloat) {
            let first = from <= 0 ? end : inside, last = to >= track.width ? end : inside, width = max(0, to - from)
            view.isHidden = width <= max(first, last)
            view.frame = CGRect(x: rtl ? track.maxX - from - width : track.minX + from, y: track.minY, width: width, height: track.height)
            let (left, right) = rtl ? (last, first) : (first, last)
            _CornerResolver.apply([left, right, left, right], to: view.layer)
        }
        place(_minimumTrack, fill.0, fill.1)
        place(_maximumTrack, max(value, neutral) + gap, track.width)
        if neutral > 0 {
            place(_piece(&_startTrack), 0, min(value, neutral) - gap)
            _startTrack?.backgroundColor = _maximumTrack.backgroundColor
        } else {
            _startTrack?.isHidden = true
        }

        func dot(_ dot: inout UIView?, at along: CGFloat, on piece: UIView?) {
            // Ticks have their own at the ends.
            guard style.stopSize > 0, let piece, !piece.isHidden, trackConfiguration?.ticks.isEmpty != false else { dot?.isHidden = true; return }
            let view = _piece(&dot), side = style.stopSize
            view.isHidden = false
            view.backgroundColor = style.maximumTick.resolved(_styleState, with: traitCollection)
            view.layer.cornerRadius = side / 2
            view.frame = CGRect(x: (rtl ? track.maxX - along : track.minX + along) - side / 2, y: track.midY - side / 2, width: side, height: side)
        }
        dot(&_stop, at: track.width - end, on: _maximumTrack)
        dot(&_startStop, at: end, on: _startTrack)
    }

    private func _piece(_ piece: inout UIView?) -> UIView {
        if let piece { return piece }
        let view = UIView()
        view.isUserInteractionEnabled = false
        insertSubview(view, belowSubview: _thumb)
        piece = view
        return view
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        _layoutParts()
    }

    open override var intrinsicContentSize: CGSize {
        let height = max(_style.height, _thumbSize.height, minimumValueImage?.size.height ?? 0, maximumValueImage?.size.height ?? 0)
        return CGSize(width: UIView.noIntrinsicMetric, height: height)
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        CGSize(width: max(size.width, 118), height: intrinsicContentSize.height)
    }

    // MARK: Tracking

    override var _primaryActionIsValueChange: Bool { true }
    override var _hasMinimumTouchTarget: Bool { true }
    override var _staysPressedWhileTracking: Bool { true }

    /// The value at `x` along the track, keeping the thumb under the finger where it was grabbed.
    private func _value(atX x: CGFloat) -> Float {
        let track = trackRect(forBounds: bounds)
        let size = _thumbSize
        let travel = max(1, track.width - size.width)
        var fraction = (x - _grabOffset - track.minX - size.width / 2) / travel
        if effectiveUserInterfaceLayoutDirection == .rightToLeft { fraction = 1 - fraction }
        fraction = min(max(fraction, 0), 1)
        return _minimumValue + Float(fraction) * (_maximumValue - _minimumValue)
    }

    open override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        let p = touch.location(in: self)
        let track = trackRect(forBounds: bounds)
        let thumb = thumbRect(forBounds: bounds, trackRect: track, value: _value)
        _valueAtTouchDown = _value
        if thumb.insetBy(dx: -10, dy: -10).contains(p) {
            _grabOffset = p.x - thumb.midX
            return true
        }
        // A touch on the track moves the thumb there.
        guard p.x >= track.minX - 6, p.x < track.maxX + 6, self.point(inside: p, with: event) || bounds.contains(CGPoint(x: bounds.midX, y: p.y)) else { return false }
        _grabOffset = 0
        _move(to: _value(atX: p.x), animated: true)
        return true
    }

    open override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        _move(to: _value(atX: touch.location(in: self).x), animated: false)
        return true
    }

    open override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        if !isContinuous, _value != _valueAtTouchDown { _sendValueChanged() }
    }

    open override func cancelTracking(with event: UIEvent?) {
        if !isContinuous, _value != _valueAtTouchDown { _sendValueChanged() }
    }

    private func _move(to proposed: Float, animated: Bool) {
        let newValue = _constrainedByTrackConfiguration(proposed)
        guard newValue != _value else { return }
        setValue(newValue, animated: animated)
        if !animated { layoutIfNeeded() }
        if isContinuous { _sendValueChanged() }
    }

    /// A sideways drag that starts on the thumb moves the thumb: an ancestor's pan (a scroll view that scrolls
    /// horizontally, a paging container) doesn't begin with it, as on iOS.
    open override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer.view !== self, isEnabled, sliderStyle != .thumbless, let pan = gestureRecognizer as? UIPanGestureRecognizer {
            let t = pan.translation(in: self)
            if abs(t.x) > abs(t.y) {
                let now = pan.location(in: self)
                let start = CGPoint(x: now.x - t.x, y: now.y - t.y)
                let thumb = thumbRect(forBounds: bounds, trackRect: trackRect(forBounds: bounds), value: _valueAtPanCheck)
                if thumb.insetBy(dx: -10, dy: -10).contains(start) { return false }
            }
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    /// The value the thumb had when the touch came down (the drag may already have moved it).
    private var _valueAtPanCheck: Float { isTracking ? _valueAtTouchDown : _value }

    // MARK: Accessibility

    /// A screen reader's swipe up or down moves the value by a tenth of the range, as VoiceOver does.
    open override func accessibilityIncrement() {
        if (_ax("incrementBlock") as AXVoidReturnBlock?) != nil { return super.accessibilityIncrement() }
        _accessibilityStep(1)
    }

    open override func accessibilityDecrement() {
        if (_ax("decrementBlock") as AXVoidReturnBlock?) != nil { return super.accessibilityDecrement() }
        _accessibilityStep(-1)
    }

    private func _accessibilityStep(_ direction: Float) {
        guard isEnabled else { return }
        let old = _value
        setValue(_value + direction * (_maximumValue - _minimumValue) / 10, animated: true)
        if _value != old { _sendValueChanged() }
    }

    /// Ticks, a neutral value the fill starts from, and the part of the track the thumb may use (see
    /// UISlider+TrackConfiguration.swift).
    @preconcurrency @MainActor public var trackConfiguration: UISlider.TrackConfiguration? { didSet { _trackConfigurationChanged() } }

    // MARK: @generated stubs begin UISlider
    // MARK: @generated stubs end
}
