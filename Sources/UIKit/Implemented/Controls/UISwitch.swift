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

/// A sliding switch: a capsule track and a thumb, whose sizes and colors are the theme's (`UITheme.Controls.Switch`).
/// iOS's is 51 × 31 points, green when on, with a white thumb that stretches while pressed. Material's is 52 × 32, with
/// an outline when off and a thumb that's larger when on and larger still while pressed. A tap toggles it; dragging moves
/// the thumb to the side the finger is on, and lifting the finger keeps that side. It sends `.valueChanged` (and
/// `.primaryActionTriggered`) when the user changes it, not when code does.
@preconcurrency @MainActor open class UISwitch: UIControl {
    private var _style: UITheme.Controls.Switch { traitCollection.theme._control(\.switch) }
    /// The style the switch was last laid out with.
    private var _appliedStyle = UITheme.current._control(\.switch)

    private let _track = UIView()
    private let _thumb = UIView()
    /// Around the thumb, in themes that have it.
    private(set) var _stateLayer: _ControlStateLayer?
    private var _isOn = false
    /// The side the thumb shows while a drag is in progress.
    private var _visualOn = false
    private var _pressed = false
    private var _dragged = false
    private var _touchStart: CGPoint = .zero

    public override init(frame: CGRect) {
        super.init(frame: CGRect(origin: frame.origin, size: UITheme.current._control(\.switch).size))
        _setUp()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _setUp()
    }

    private func _setUp() {
        _track.isUserInteractionEnabled = false
        _thumb.isUserInteractionEnabled = false
        addSubview(_track)
        addSubview(_thumb)
        _applyStyle()
    }

    // MARK: Value

    open var isOn: Bool {
        get { _isOn }
        set { setOn(newValue, animated: false) }
    }

    open func setOn(_ on: Bool, animated: Bool) {
        _isOn = on
        _visualOn = on
        _AccessibilityTree.setNeedsUpdate()
        _refresh(animated: animated)
    }

    // MARK: Appearance

    open var onTintColor: UIColor? { didSet { _updateColors(); _appearanceDidSet(.switchOnTint, \UISwitch.onTintColor) } }
    open var thumbTintColor: UIColor? { didSet { _updateColors(); _appearanceDidSet(.switchThumbTint, \UISwitch.thumbTintColor) } }
    /// Ignored since iOS 7, as on iOS.
    open var onImage: UIImage? { didSet { _appearanceDidSet(.switchOnImage, \UISwitch.onImage) } }
    /// Ignored since iOS 7, as on iOS.
    open var offImage: UIImage? { didSet { _appearanceDidSet(.switchOffImage, \UISwitch.offImage) } }
    /// Shown by the checkbox style on the Mac only; stored.
    open var title: String?
    open var preferredStyle: UISwitch.Style = .automatic
    /// Always `.sliding`: the checkbox style is the Mac idiom's.
    open var style: UISwitch.Style { .sliding }

    open override func tintColorDidChange() {
        super.tintColorDidChange()
        _updateColors()
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _updateStyle()
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        _updateStyle()
    }

    override func _controlStateDidChange() {
        super._controlStateDidChange()
        _updateColors()
    }

    /// Takes a style that differs from the last one, and the size that goes with it.
    private func _updateStyle() {
        let style = _style
        guard style != _appliedStyle else {
            setNeedsLayout() // the theme's `shapes` may differ
            return _updateColors()
        }
        // A switch with a frame of its own keeps it. Auto Layout asks for the intrinsic size again.
        if bounds.size == _appliedStyle.size { _resize(to: style.size) }
        _appliedStyle = style
        invalidateIntrinsicContentSize()
        UIView.performWithoutAnimation { _applyStyle() }
    }

    private func _applyStyle() {
        let style = _style
        style.thumbShadow.apply(to: _thumb.layer)
        if style.stateLayerSize > 0, _stateLayer == nil {
            let layer = _ControlStateLayer()
            insertSubview(layer, belowSubview: _thumb)
            _stateLayer = layer
        } else if style.stateLayerSize == 0 {
            _stateLayer?.removeFromSuperview()
            _stateLayer = nil
        }
        _layoutParts()
        _updateColors()
    }

    private func _updateColors() {
        let traits = traitCollection
        let style = _style, state = _styleState
        func set(_ color: UIColor, on view: UIView) { if view.backgroundColor != color { view.backgroundColor = color } }
        set(_visualOn ? style.onTrack.resolved(state, own: onTintColor, with: traits) : style.offTrack.resolved(state, with: traits), on: _track)
        set((_visualOn ? style.onThumb : style.offThumb).resolved(state, own: thumbTintColor, with: traits), on: _thumb)
        _track.layer.borderWidth = _visualOn ? 0 : style.outlineWidth
        if style.outlineWidth > 0 { _track.layer.borderColor = style.outline.resolved(state, with: traits).cgColor }
        _track.alpha = isEnabled ? 1 : style.disabledTrackOpacity
        _thumb.alpha = isEnabled ? 1 : style.disabledThumbOpacity
        _stateLayer?.update(for: self, color: UIColor.label.resolvedColor(with: traits))
    }

    // MARK: Layout

    /// The thumb's frame: at the side the switch shows, larger while pressed.
    private func _thumbFrame(_ style: UITheme.Controls.Switch) -> CGRect {
        let s = style.size
        let thumb = _pressed && isEnabled ? style.pressedThumbSize : _visualOn ? style.onThumbSize : style.offThumbSize
        let y = (s.height - thumb.height) / 2
        // The margin at the end it's at: as above and below it, or whatever keeps its center in place.
        let inset = style.press == .stretch ? y : (s.height - thumb.width) / 2
        // Right to left, the switch is mirrored: on is at the left.
        let atRight = _visualOn != (effectiveUserInterfaceLayoutDirection == .rightToLeft)
        return CGRect(x: atRight ? s.width - inset - thumb.width : inset, y: y, width: thumb.width, height: thumb.height)
    }

    private func _layoutParts() {
        let theme = traitCollection.theme, style = theme._control(\.switch), thumb = _thumbFrame(style)
        _track.frame = CGRect(origin: .zero, size: style.size)
        _track.layer.cornerRadius = theme.shapes.radius(style.corner, for: style.size)
        _thumb.frame = thumb
        _thumb.layer.cornerRadius = min(thumb.width, thumb.height) / 2
        let side = style.stateLayerSize
        _stateLayer?.layout(CGRect(x: thumb.midX - side / 2, y: thumb.midY - side / 2, width: side, height: side), cornerRadius: side / 2)
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        _layoutParts()
    }

    private func _refresh(animated: Bool) {
        if animated && window != nil {
            _animate(\.switch, options: [.beginFromCurrentState, .allowUserInteraction]) {
                self._layoutParts()
                self._updateColors()
            }
        } else {
            UIView.performWithoutAnimation {
                _layoutParts()
                _updateColors()
            }
        }
    }

    open override var intrinsicContentSize: CGSize { _style.size }
    open override func sizeThatFits(_ size: CGSize) -> CGSize { _style.size }

    // MARK: Tracking

    override var _primaryActionIsValueChange: Bool { true }
    override var _hasMinimumTouchTarget: Bool { true }
    override var _staysPressedWhileTracking: Bool { true }

    open override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        _touchStart = touch.location(in: self)
        _pressed = true
        _dragged = false
        _refresh(animated: true)
        return true
    }

    open override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        let p = touch.location(in: self)
        if !_dragged, abs(p.x - _touchStart.x) > 6 { _dragged = true }
        if _dragged {
            let on = (p.x > _style.size.width / 2) != (effectiveUserInterfaceLayoutDirection == .rightToLeft)
            if on != _visualOn {
                _visualOn = on
                _refresh(animated: true)
            }
        }
        return true
    }

    open override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        _pressed = false
        var newValue = _isOn
        if _dragged {
            newValue = _visualOn
        } else if let touch, bounds.insetBy(dx: -70, dy: -70).contains(touch.location(in: self)) {
            newValue = !_isOn
        }
        let changed = newValue != _isOn
        setOn(newValue, animated: true)
        if changed { _sendValueChanged() }
    }

    open override func cancelTracking(with event: UIEvent?) {
        _pressed = false
        _visualOn = _isOn
        _refresh(animated: true)
    }

    // MARK: Accessibility

    /// A double tap with a screen reader toggles the switch, as a tap does.
    open override func accessibilityActivate() -> Bool {
        if super.accessibilityActivate() { return true }
        guard isEnabled else { return false }
        setOn(!_isOn, animated: true)
        _sendValueChanged()
        return true
    }

    // MARK: @generated stubs begin UISwitch
    // MARK: @generated stubs end
}
