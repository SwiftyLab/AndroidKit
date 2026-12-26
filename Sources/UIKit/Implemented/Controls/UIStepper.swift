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

/// iOS's stepper, 94 × 32 points: a rounded gray capsule split into − and + halves by a divider. Touching a
/// half steps the value at once; holding it repeats (`autorepeat`) after half a second, faster the longer
/// it's held. A half dims when it can't step further (unless `wraps`). Images set for a state replace the
/// drawn glyphs, background and divider. The two halves are separate "Decrement" and "Increment" buttons for
/// screen readers, as on iOS.
///
/// The theme has its measurements and colors (`UITheme.Controls.Stepper`). Material has no stepper, so `.material` makes
/// one of its connected button group: two tonal buttons, with a state layer while pressed, as segmented controls have.
@preconcurrency @MainActor open class UIStepper: UIControl {
    /// The pause before a held half starts repeating, and the repeat intervals as it speeds up.
    static let _autorepeatDelay: TimeInterval = 0.5
    static let _autorepeatInterval: TimeInterval = 0.1
    static let _fastAutorepeatInterval: TimeInterval = 0.05

    private enum _Half { case decrement, increment }

    private var _value: Double = 0
    private var _minimumValue: Double = 0
    private var _maximumValue: Double = 100
    private var _stepValue: Double = 1

    private let _background = UIImageView()
    private let _divider = UIImageView()
    private let _decrementView = _ControlDrawingView()
    private let _incrementView = _ControlDrawingView()
    private let _decrementImageView = UIImageView()
    private let _incrementImageView = UIImageView()
    private let _decrementHighlight = UIView()
    private let _incrementHighlight = UIView()
    /// The halves' buttons, decrement first, in themes with connected buttons.
    private(set) var _buttons: [_ConnectedButton] = []
    /// The theme's style that the stepper is laid out with.
    private var _style = UITheme.current._control(\.stepper)

    private var _backgroundImages = _PerState<UIImage>()
    private var _decrementImages = _PerState<UIImage>()
    private var _incrementImages = _PerState<UIImage>()
    private var _dividerImages: [String: UIImage] = [:]

    private var _pressedHalf: _Half?
    private var _valueAtTouchDown: Double = 0
    /// Bumped whenever autorepeat stops, so a pending repeat from an earlier touch does nothing.
    private var _repeatGeneration = 0
    private(set) var _repeatCount = 0

    public override init(frame: CGRect) {
        super.init(frame: CGRect(origin: frame.origin, size: UITheme.current._control(\.stepper).size))
        _setUp()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _setUp()
    }

    private func _setUp() {
        for v in [_background, _decrementHighlight, _incrementHighlight, _divider, _decrementView, _incrementView,
                  _decrementImageView, _incrementImageView] as [UIView] {
            v.isUserInteractionEnabled = false
            addSubview(v)
        }
        _background.clipsToBounds = true
        _decrementImageView.contentMode = .center
        _incrementImageView.contentMode = .center
        _decrementView.drawer = { [weak self] rect in self?._drawGlyph(.decrement, in: rect) }
        _incrementView.drawer = { [weak self] rect in self?._drawGlyph(.increment, in: rect) }
        _decrementHighlight.alpha = 0
        _incrementHighlight.alpha = 0
        _updateAppearance()
    }

    // MARK: Value

    open var value: Double {
        get { _value }
        set {
            _value = _clamp(newValue, _minimumValue, _maximumValue)
            _AccessibilityTree.setNeedsUpdate()
            _updateAppearance()
        }
    }

    open var minimumValue: Double {
        get { _minimumValue }
        set {
            precondition(newValue <= _maximumValue, "UIKit: UIStepper's minimumValue must not be greater than its maximumValue")
            _minimumValue = newValue
            value = _value
        }
    }

    open var maximumValue: Double {
        get { _maximumValue }
        set {
            precondition(newValue >= _minimumValue, "UIKit: UIStepper's maximumValue must not be less than its minimumValue")
            _maximumValue = newValue
            value = _value
        }
    }

    open var stepValue: Double {
        get { _stepValue }
        set {
            precondition(newValue > 0, "UIKit: UIStepper's stepValue must be greater than 0")
            _stepValue = newValue
        }
    }

    open var isContinuous = true
    open var autorepeat = true
    open var wraps = false { didSet { _updateAppearance() } }

    private func _canStep(_ half: _Half) -> Bool {
        guard isEnabled else { return false }
        if wraps { return true }
        return half == .increment ? _value < _maximumValue : _value > _minimumValue
    }

    /// Steps once, wrapping around the range if `wraps`; returns whether the value changed.
    @discardableResult
    private func _step(_ half: _Half) -> Bool {
        let old = _value
        var next = half == .increment ? _value + _stepValue : _value - _stepValue
        if wraps {
            // Stepping past an end sets the other end, as iOS documents: "incrementing beyond maximumValue
            // sets value to minimumValue; likewise, decrementing below minimumValue sets value to maximumValue".
            if next > _maximumValue { next = _minimumValue }
            else if next < _minimumValue { next = _maximumValue }
        }
        value = next
        guard _value != old else { return false }
        if isContinuous { _sendValueChanged() }
        return true
    }

    // MARK: Images

    open func setBackgroundImage(_ image: UIImage?, for state: UIControl.State) {
        _backgroundImages[exactly: state] = image
        _updateAppearance()
        _appearanceDidSet(_AppearanceKey(slot: .stepperBackgroundImage, a: Int(state.rawValue))) {
            ($0 as? UIStepper)?.setBackgroundImage(image, for: state)
        }
    }
    open func backgroundImage(for state: UIControl.State) -> UIImage? { _backgroundImages[exactly: state] }

    open func setDecrementImage(_ image: UIImage?, for state: UIControl.State) {
        _decrementImages[exactly: state] = image
        _updateAppearance()
        _appearanceDidSet(_AppearanceKey(slot: .stepperDecrementImage, a: Int(state.rawValue))) {
            ($0 as? UIStepper)?.setDecrementImage(image, for: state)
        }
    }
    open func decrementImage(for state: UIControl.State) -> UIImage? { _decrementImages[exactly: state] }

    open func setIncrementImage(_ image: UIImage?, for state: UIControl.State) {
        _incrementImages[exactly: state] = image
        _updateAppearance()
        _appearanceDidSet(_AppearanceKey(slot: .stepperIncrementImage, a: Int(state.rawValue))) {
            ($0 as? UIStepper)?.setIncrementImage(image, for: state)
        }
    }
    open func incrementImage(for state: UIControl.State) -> UIImage? { _incrementImages[exactly: state] }

    private static func _dividerKey(_ left: UIControl.State, _ right: UIControl.State) -> String { "\(left.rawValue)-\(right.rawValue)" }

    open func setDividerImage(_ image: UIImage?, forLeftSegmentState leftState: UIControl.State, rightSegmentState rightState: UIControl.State) {
        _dividerImages[Self._dividerKey(leftState, rightState)] = image
        _updateAppearance()
        _appearanceDidSet(_AppearanceKey(slot: .stepperDividerImage, a: Int(leftState.rawValue), b: Int(rightState.rawValue))) {
            ($0 as? UIStepper)?.setDividerImage(image, forLeftSegmentState: leftState, rightSegmentState: rightState)
        }
    }

    open func dividerImage(forLeftSegmentState state: UIControl.State, rightSegmentState state2: UIControl.State) -> UIImage? {
        _dividerImages[Self._dividerKey(state, state2)]
    }

    // MARK: Appearance

    open override func tintColorDidChange() {
        super.tintColorDidChange()
        _updateAppearance()
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _updateStyle()
    }

    /// Takes the theme's style, and the size that goes with it if the stepper had the last style's.
    private func _updateStyle() {
        let style = traitCollection.theme._control(\.stepper)
        if style != _style {
            let hadItsSize = bounds.size == intrinsicContentSize
            _style = style
            if hadItsSize { _resize(to: intrinsicContentSize) }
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

    /// A half's state for its images: highlighted while pressed, disabled when it can't step.
    private func _state(of half: _Half) -> UIControl.State {
        if !_canStep(half) { return .disabled }
        return _pressedHalf == half ? .highlighted : .normal
    }

    private func _updateAppearance() {
        let traits = traitCollection
        if let image = _backgroundImages.value(for: state) {
            _background.image = image
            _background.backgroundColor = nil
        } else {
            _background.image = nil
            _background.backgroundColor = _style.buttons == nil ? _style.track.resolved(_styleState, with: traits) : nil
        }
        let highlight = UIColor.systemFill.resolvedColor(with: traits)
        _decrementHighlight.backgroundColor = highlight
        _incrementHighlight.backgroundColor = highlight
        _decrementHighlight.isHidden = _style.buttons != nil
        _incrementHighlight.isHidden = _style.buttons != nil
        _decrementHighlight.layer.maskedCorners = [.layerMinXMinYCorner, .layerMinXMaxYCorner]
        _incrementHighlight.layer.maskedCorners = [.layerMaxXMinYCorner, .layerMaxXMaxYCorner]

        let leftState = _state(of: .decrement), rightState = _state(of: .increment)
        if let image = _dividerImages[Self._dividerKey(leftState, rightState)] ?? _dividerImages[Self._dividerKey(.normal, .normal)] {
            _divider.image = image
            _divider.backgroundColor = nil
        } else {
            _divider.image = nil
            _divider.backgroundColor = _style.buttons == nil ? UIColor.separator.resolvedColor(with: traits) : nil
        }
        _updateButtons()

        _decrementImageView.image = _decrementImages.value(for: leftState)
        _incrementImageView.image = _incrementImages.value(for: rightState)
        _decrementView.isHidden = _decrementImageView.image != nil
        _incrementView.isHidden = _incrementImageView.image != nil
        _decrementImageView.tintColor = _glyphColor(for: .decrement)
        _incrementImageView.tintColor = _glyphColor(for: .increment)
        _decrementImageView.alpha = _canStep(.decrement) ? 1 : 0.4
        _incrementImageView.alpha = _canStep(.increment) ? 1 : 0.4
        _decrementView.setNeedsDisplay()
        _incrementView.setNeedsDisplay()
        _background.alpha = isEnabled ? 1 : _style.disabledTrackOpacity
        setNeedsLayout()
    }

    private func _glyphColor(for half: _Half) -> UIColor {
        _style.content.resolved(_canStep(half) ? .normal : .disabled, with: traitCollection)
    }

    private func _updateButtons() {
        if _style.buttons == nil {
            for button in _buttons { button.removeFromSuperview() }
            _buttons = []
            return
        }
        if _buttons.isEmpty {
            _buttons = [_ConnectedButton(), _ConnectedButton()]
            for button in _buttons { insertSubview(button, aboveSubview: _background) }
        }
        for (button, half) in zip(_buttons, [_Half.decrement, .increment]) {
            button.isHidden = _background.image != nil
            button.update(for: self, isPressed: _pressedHalf == half, isFocused: isFocused,
                          color: _style.track.resolved(_canStep(half) ? .normal : .disabled, with: traitCollection), content: _glyphColor(for: half))
        }
    }

    private func _drawGlyph(_ half: _Half, in rect: CGRect) {
        let color = _glyphColor(for: half)
        if half == .decrement {
            _ControlGlyph.minus(in: rect, length: 14, width: 2, color: color)
        } else {
            _ControlGlyph.plus(in: rect, length: 14, width: 2, color: color)
        }
    }

    // MARK: Layout

    private var _halfWidth: CGFloat { bounds.width / 2 }

    open override func layoutSubviews() {
        super.layoutSubviews()
        let w = _halfWidth, h = bounds.height
        _background.frame = bounds
        let left = CGRect(x: 0, y: 0, width: w, height: h), right = CGRect(x: w, y: 0, width: bounds.width - w, height: h)
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let decrementFrame = rtl ? right : left, incrementFrame = rtl ? left : right
        _decrementView.frame = decrementFrame
        _incrementView.frame = incrementFrame
        _decrementImageView.frame = decrementFrame
        _incrementImageView.frame = incrementFrame
        _decrementHighlight.frame = decrementFrame
        _incrementHighlight.frame = incrementFrame
        let shapes = traitCollection.theme.shapes, radius = shapes.radius(_style.trackCorner, for: bounds.size)
        _background.layer.cornerRadius = _background.image == nil ? radius : 0
        _decrementHighlight.layer.cornerRadius = radius
        _incrementHighlight.layer.cornerRadius = radius
        if let style = _style.buttons {
            for (button, (half, slot)) in zip(_buttons, [(_Half.decrement, decrementFrame), (.increment, incrementFrame)]) {
                button.layout(in: slot, isFirst: slot == left, isLast: slot == right, isPressed: _pressedHalf == half, style: style,
                              outerCorner: _style.trackCorner, ownCorner: nil, shapes: shapes)
            }
        }
        if let image = _divider.image {
            _divider.frame = CGRect(x: w - image.size.width / 2, y: (h - image.size.height) / 2, width: image.size.width, height: image.size.height)
        } else {
            let lineHeight: CGFloat = 18
            _divider.frame = CGRect(x: w - 0.5, y: (h - lineHeight) / 2, width: 1, height: lineHeight)
        }
    }

    open override var intrinsicContentSize: CGSize {
        if let image = _backgroundImages.value(for: .normal) {
            return CGSize(width: max(_style.size.width, image.size.width), height: max(_style.size.height, image.size.height))
        }
        return _style.size
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize { intrinsicContentSize }

    // MARK: Tracking

    override var _primaryActionIsValueChange: Bool { true }
    override var _hasMinimumTouchTarget: Bool { true }

    private func _half(at point: CGPoint) -> _Half {
        let left = point.x < _halfWidth
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        return left != rtl ? .decrement : .increment
    }

    private func _setPressed(_ half: _Half?) {
        guard half != _pressedHalf else { return }
        _pressedHalf = half
        UIView.animate(withDuration: half == nil ? 0.2 : 0.05, delay: 0, options: [.allowUserInteraction]) {
            self._decrementHighlight.alpha = half == .decrement ? 1 : 0
            self._incrementHighlight.alpha = half == .increment ? 1 : 0
        }
        _updateAppearance()
    }

    open override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        let half = _half(at: touch.location(in: self))
        _valueAtTouchDown = _value
        guard _canStep(half) else { return false }
        _setPressed(half)
        _step(half)
        if autorepeat { _scheduleRepeat(after: UIStepper._autorepeatDelay) }
        return true
    }

    open override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        let p = touch.location(in: self)
        if let pressed = _pressedHalf {
            // Sliding off the half (or onto the other one) pauses the repeat.
            if !bounds.insetBy(dx: -20, dy: -20).contains(p) || _half(at: p) != pressed {
                _stopRepeat()
                _setPressed(nil)
                _pressedHalfBeforeExit = pressed
            }
        } else if let previous = _pressedHalfBeforeExit, bounds.contains(p), _half(at: p) == previous {
            _setPressed(previous)
            if autorepeat { _scheduleRepeat(after: UIStepper._autorepeatDelay) }
        }
        return true
    }

    private var _pressedHalfBeforeExit: _Half?

    open override func endTracking(_ touch: UITouch?, with event: UIEvent?) { _finishTracking() }
    open override func cancelTracking(with event: UIEvent?) { _finishTracking() }

    private func _finishTracking() {
        _stopRepeat()
        _pressedHalfBeforeExit = nil
        _setPressed(nil)
        if !isContinuous, _value != _valueAtTouchDown { _sendValueChanged() }
    }

    private func _scheduleRepeat(after delay: TimeInterval) {
        _repeatGeneration += 1
        let generation = _repeatGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self._repeatGeneration == generation else { return }
                self._autorepeatFire()
            }
        }
    }

    /// One autorepeat step; schedules the next, faster after ten repeats, and stops at an end of the range.
    func _autorepeatFire() {
        guard let half = _pressedHalf, _canStep(half) else { return }
        _repeatCount += 1
        _step(half)
        guard _canStep(half) else { _setPressed(nil); return }
        _scheduleRepeat(after: _repeatCount > 10 ? UIStepper._fastAutorepeatInterval : UIStepper._autorepeatInterval)
    }

    private func _stopRepeat() {
        _repeatGeneration += 1
        _repeatCount = 0
    }

    // MARK: Accessibility

    /// The stepper reads as its two buttons, as on iOS.
    open override var isAccessibilityElement: Bool {
        get { _ax("isElement") ?? false }
        set { super.isAccessibilityElement = newValue }
    }

    private lazy var _axHalves: [UIAccessibilityElement] = [
        _StepperAccessibilityElement(stepper: self, increments: false),
        _StepperAccessibilityElement(stepper: self, increments: true),
    ]

    open override var accessibilityElements: [Any]? {
        get {
            if let custom: [Any] = _ax("elements") { return custom }
            let w = _halfWidth
            let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
            let left = CGRect(x: 0, y: 0, width: w, height: bounds.height)
            let right = CGRect(x: w, y: 0, width: bounds.width - w, height: bounds.height)
            for case let element as _StepperAccessibilityElement in _axHalves {
                element.accessibilityFrameInContainerSpace = element.increments != rtl ? right : left
            }
            return _axHalves
        }
        set { super.accessibilityElements = newValue }
    }

    /// Steps as a tap on that half does, for a screen reader's activate action.
    func _accessibilityStep(increment: Bool) -> Bool {
        let half: _Half = increment ? .increment : .decrement
        guard _canStep(half) else { return false }
        let old = _value
        _step(half)
        if !isContinuous, _value != old { _sendValueChanged() }
        return true
    }

    func _accessibilityCanStep(increment: Bool) -> Bool { _canStep(increment ? .increment : .decrement) }

    // MARK: @generated stubs begin UIStepper
    // MARK: @generated stubs end
}

/// One half of a stepper for screen readers: a button that steps the value, reading the value after it.
@MainActor final class _StepperAccessibilityElement: UIAccessibilityElement {
    let increments: Bool
    weak var stepper: UIStepper?

    init(stepper: UIStepper, increments: Bool) {
        self.increments = increments
        self.stepper = stepper
        super.init(accessibilityContainer: stepper)
    }

    required init?(coder: NSCoder) {
        increments = false
        super.init(coder: coder)
    }

    override var accessibilityLabel: String? {
        get { super.accessibilityLabel ?? (increments ? "Increment" : "Decrement") }
        set { super.accessibilityLabel = newValue }
    }

    override var accessibilityValue: String? {
        get {
            if let v = super.accessibilityValue { return v }
            guard let value = stepper?.value else { return nil }
            return value == value.rounded() && abs(value) < 1e15 ? String(Int(value)) : String(value)
        }
        set { super.accessibilityValue = newValue }
    }

    override var accessibilityTraits: UIAccessibilityTraits {
        get {
            var traits = super.accessibilityTraits.union(.button)
            if let stepper, !stepper._accessibilityCanStep(increment: increments) { traits.insert(.notEnabled) }
            return traits
        }
        set { super.accessibilityTraits = newValue }
    }

    override func accessibilityActivate() -> Bool {
        if super.accessibilityActivate() { return true }
        return stepper?._accessibilityStep(increment: increments) ?? false
    }
}
