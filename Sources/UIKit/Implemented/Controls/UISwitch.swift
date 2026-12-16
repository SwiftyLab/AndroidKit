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

/// iOS's sliding switch, 51 × 31 points: a capsule track (green when on) and a white thumb with a shadow that
/// stretches while pressed. A tap toggles it; dragging moves the thumb to the side the finger is on, and
/// lifting the finger keeps that side. It sends `.valueChanged` (and `.primaryActionTriggered`) when the
/// user changes it, not when code does.
@MainActor open class UISwitch: UIControl {
    static let _size = CGSize(width: 51, height: 31)
    private static let _thumbInset: CGFloat = 2
    private static let _thumbDiameter: CGFloat = 27
    private static let _pressedThumbWidth: CGFloat = 34

    private let _track = UIView()
    private let _thumb = UIView()
    private var _isOn = false
    /// The side the thumb shows while a drag is in progress.
    private var _visualOn = false
    private var _pressed = false
    private var _dragged = false
    private var _touchStart: CGPoint = .zero

    public override init(frame: CGRect) {
        super.init(frame: CGRect(origin: frame.origin, size: UISwitch._size))
        _setUp()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _setUp()
    }

    private func _setUp() {
        _track.isUserInteractionEnabled = false
        _track.layer.cornerRadius = UISwitch._size.height / 2
        _thumb.isUserInteractionEnabled = false
        _thumb.layer.cornerRadius = UISwitch._thumbDiameter / 2
        _thumb.layer.shadowColor = UIColor.black.cgColor
        _thumb.layer.shadowOpacity = 0.2
        _thumb.layer.shadowOffset = CGSize(width: 0, height: 2.5)
        _thumb.layer.shadowRadius = 3.5
        addSubview(_track)
        addSubview(_thumb)
        _layoutParts()
        _updateColors()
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
        _updateColors()
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        _updateColors()
    }

    override func _controlStateDidChange() {
        super._controlStateDidChange()
        _track.alpha = _disabledAlpha
        _thumb.alpha = isEnabled ? 1 : 0.7
    }

    private func _updateColors() {
        let traits = traitCollection
        let on = (onTintColor ?? .systemGreen).resolvedColor(with: traits)
        let off = UIColor.secondarySystemFill.resolvedColor(with: traits)
        _track.backgroundColor = _visualOn ? on : off
        _thumb.backgroundColor = (thumbTintColor ?? .white).resolvedColor(with: traits)
    }

    // MARK: Layout

    /// The thumb's frame: at the side the switch shows, stretched toward the middle while pressed.
    private var _thumbFrame: CGRect {
        let s = UISwitch._size, inset = UISwitch._thumbInset, d = UISwitch._thumbDiameter
        let width = _pressed && isEnabled ? UISwitch._pressedThumbWidth : d
        // Right to left, the switch is mirrored: on is at the left.
        let atRight = _visualOn != (effectiveUserInterfaceLayoutDirection == .rightToLeft)
        let x = atRight ? s.width - inset - width : inset
        return CGRect(x: x, y: inset, width: width, height: d)
    }

    private func _layoutParts() {
        _track.frame = CGRect(origin: .zero, size: UISwitch._size)
        _thumb.frame = _thumbFrame
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        _layoutParts()
    }

    private func _refresh(animated: Bool) {
        if animated && window != nil {
            UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.82, initialSpringVelocity: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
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

    open override var intrinsicContentSize: CGSize { UISwitch._size }
    open override func sizeThatFits(_ size: CGSize) -> CGSize { UISwitch._size }

    // MARK: Tracking

    override var _primaryActionIsValueChange: Bool { true }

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
            let on = (p.x > UISwitch._size.width / 2) != (effectiveUserInterfaceLayoutDirection == .rightToLeft)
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
