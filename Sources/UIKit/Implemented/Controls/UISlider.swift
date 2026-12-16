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

/// iOS's slider: a 4-point capsule track, filled with the tint color up to the value, and a white 28-point
/// thumb with a shadow. Drag the thumb, or touch the track to move the thumb there and drag on. It sends
/// `.valueChanged` (and `.primaryActionTriggered`) as the value changes, or once at the end of the drag when
/// `isContinuous` is false. `trackRect(forBounds:)`, `thumbRect(forBounds:trackRect:value:)` and the value
/// image rects can be overridden; images set for the current state (falling back to `.normal`) replace the
/// drawn track and thumb.
@MainActor open class UISlider: UIControl {
    private static let _height: CGFloat = 31
    private static let _trackHeight: CGFloat = 4
    private static let _thumbDiameter: CGFloat = 28
    private static let _imagePadding: CGFloat = 12

    private var _value: Float = 0
    private var _minimumValue: Float = 0
    private var _maximumValue: Float = 1

    private let _minimumTrack = UIImageView()
    private let _maximumTrack = UIImageView()
    private let _thumb = UIImageView()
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
        _updateAppearance()
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        _updateAppearance()
    }

    override func _controlStateDidChange() {
        super._controlStateDidChange()
        _updateAppearance()
    }

    private func _updateAppearance() {
        let traits = traitCollection
        func configure(_ view: UIImageView, image: UIImage?, color: UIColor) {
            if let image {
                view.image = image
                view.backgroundColor = nil
                view.layer.cornerRadius = 0
            } else {
                view.image = nil
                view.backgroundColor = color.resolvedColor(with: traits)
                view.layer.cornerRadius = UISlider._trackHeight / 2
            }
        }
        configure(_minimumTrack, image: currentMinimumTrackImage, color: minimumTrackTintColor ?? _effectiveTint)
        configure(_maximumTrack, image: currentMaximumTrackImage, color: maximumTrackTintColor ?? .systemFill)

        if let image = currentThumbImage {
            _thumb.image = image
            _thumb.backgroundColor = nil
            _thumb.layer.cornerRadius = 0
            _thumb.layer.shadowOpacity = 0
        } else {
            _thumb.image = nil
            _thumb.backgroundColor = (thumbTintColor ?? .white).resolvedColor(with: traits)
            _thumb.layer.cornerRadius = UISlider._thumbDiameter / 2
            _thumb.layer.shadowColor = UIColor.black.cgColor
            _thumb.layer.shadowOpacity = 0.22
            _thumb.layer.shadowOffset = CGSize(width: 0, height: 2)
            _thumb.layer.shadowRadius = 3.5
        }
        _thumb.isHidden = sliderStyle == .thumbless

        _minimumValueImageView.image = minimumValueImage
        _minimumValueImageView.tintColor = UIColor.secondaryLabel.resolvedColor(with: traits)
        _maximumValueImageView.image = maximumValueImage
        _maximumValueImageView.tintColor = UIColor.secondaryLabel.resolvedColor(with: traits)

        let alpha = _disabledAlpha
        for v in [_minimumTrack, _maximumTrack, _minimumValueImageView, _maximumValueImageView] { v.alpha = alpha }
        _thumb.alpha = isEnabled ? 1 : 0.8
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
        let height = currentMinimumTrackImage?.size.height ?? currentMaximumTrackImage?.size.height ?? UISlider._trackHeight
        // Right to left the value images swap sides (see `_layoutParts`), and the track with them.
        if effectiveUserInterfaceLayoutDirection == .rightToLeft {
            (minX, maxX) = (bounds.minX + bounds.maxX - maxX, bounds.minX + bounds.maxX - minX)
        }
        return CGRect(x: minX, y: bounds.midY - height / 2, width: max(0, maxX - minX), height: height)
    }

    private var _thumbSize: CGSize {
        if sliderStyle == .thumbless { return .zero }
        return currentThumbImage?.size ?? CGSize(width: UISlider._thumbDiameter, height: UISlider._thumbDiameter)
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
        let track = trackRect(forBounds: bounds)
        let thumb = thumbRect(forBounds: bounds, trackRect: track, value: _value)
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        // The filled part runs from the minimum end to the thumb's center.
        let split = sliderStyle == .thumbless ? (rtl ? track.maxX - _fraction(_value) * track.width : track.minX + _fraction(_value) * track.width) : thumb.midX
        let left = CGRect(x: track.minX, y: track.minY, width: max(0, split - track.minX), height: track.height)
        let right = CGRect(x: split, y: track.minY, width: max(0, track.maxX - split), height: track.height)
        // Track images stretch to fill their part.
        _minimumTrack.frame = rtl ? right : left
        _maximumTrack.frame = rtl ? left : right
        _thumb.frame = thumb
        let leading = minimumValueImageRect(forBounds: bounds), trailing = maximumValueImageRect(forBounds: bounds)
        _minimumValueImageView.frame = rtl ? CGRect(x: bounds.maxX - leading.maxX, y: leading.minY, width: leading.width, height: leading.height) : leading
        _maximumValueImageView.frame = rtl ? CGRect(x: bounds.maxX - trailing.maxX, y: trailing.minY, width: trailing.width, height: trailing.height) : trailing
        _layoutTrackConfiguration(track: track, thumb: thumb, minimumTrack: _minimumTrack, maximumTrack: _maximumTrack, thumbView: _thumb)
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        _layoutParts()
    }

    open override var intrinsicContentSize: CGSize {
        let height = max(UISlider._height, _thumbSize.height, minimumValueImage?.size.height ?? 0, maximumValueImage?.size.height ?? 0)
        return CGSize(width: UIView.noIntrinsicMetric, height: height)
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        CGSize(width: max(size.width, 118), height: intrinsicContentSize.height)
    }

    // MARK: Tracking

    override var _primaryActionIsValueChange: Bool { true }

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
        let hitBand = CGRect(x: track.minX - 6, y: bounds.minY, width: track.width + 12, height: bounds.height)
        guard hitBand.contains(p) else { return false }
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
    @MainActor public var trackConfiguration: UISlider.TrackConfiguration? { didSet { _trackConfigurationChanged() } }

    // MARK: @generated stubs begin UISlider
    // MARK: @generated stubs end
}
