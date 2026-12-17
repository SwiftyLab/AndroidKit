import Foundation
import CoreGraphics
import QuartzCore

// Material's feedback for touches, pointers and keyboard focus: a see-through layer over a part of the control. Themes
// choose its opacities (`UITheme.Controls.stateLayer`); with zeros, as iOS's have, controls show no layer.

/// A control's state layer. The control puts it behind or in front of its parts, calls `layout` with them, and `update`
/// from `_controlStateDidChange()`.
@MainActor final class _ControlStateLayer: UIView {
    /// Under a resting pointer or the keyboard's focus.
    private let rest = UIView()
    /// While touched. It's apart from `rest`, as both show at once.
    private let press = _Ripple()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        for layer in [rest, press] {
            layer.alpha = 0
            layer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(layer)
        }
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    /// For tests: what shows the press, and the opacities of hover or focus, and of the press.
    var _ripple: _Ripple { press }
    var _opacities: (rest: CGFloat, press: CGFloat) { (rest.alpha, press.alpha) }

    /// Covers `frame` with round corners, or corners of their own: top left, top right, bottom right, bottom left.
    func layout(_ frame: CGRect, cornerRadius: CGFloat, cornerRadii: SIMD4<Float>? = nil) {
        self.frame = frame
        for layer in [rest, press] {
            layer.frame = bounds
            layer.layer.cornerRadius = cornerRadius
            layer.layer._cornerRadii = cornerRadii
        }
    }

    /// Shows the control's state in `color`, which is what's on the part it covers. A control with several such parts says
    /// which is pressed, and which shows the pointer and the focus.
    func update(for control: UIControl, color: UIColor, isPressed: Bool? = nil, isResting: Bool = true) {
        let opacities = control.traitCollection.theme._control(\.stateLayer)
        if rest.backgroundColor != color { rest.backgroundColor = color }
        let isEnabled = control.isEnabled
        let resting = !isEnabled || !isResting ? 0 : control.isFocused ? opacities.focused : control._isHovered ? opacities.hovered : 0
        if rest.alpha != resting { fade(rest, to: resting, duration: 0.15) }
        if isEnabled && (isPressed ?? (control._styleState == .pressed)) {
            press.press(color.withAlphaComponent(opacities.pressed))
        } else {
            press.release()
        }
    }

    private func fade(_ layer: UIView, to alpha: CGFloat, duration: TimeInterval) {
        guard window != nil else { layer.alpha = alpha; return }
        UIView.animate(withDuration: duration, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction, .curveLinear]) { layer.alpha = alpha }
    }
}

extension UIControl {
    /// The state that themed colors show.
    var _styleState: UITheme._InteractionState {
        if !isEnabled { return .disabled }
        if isHighlighted || _isHeld && _staysPressedWhileTracking { return .pressed }
        if isFocused { return .focused }
        return _isHovered ? .hovered : .normal
    }

    /// A pointer came or left, or the focus did. Only themes with a state layer show it.
    func _pointerOrFocusDidChange() {
        guard traitCollection.theme._control(\.stateLayer) != .none else { return }
        _controlStateDidChange()
    }

    /// Whether a point outside the bounds is in the touch target of the control: the theme's smallest target, centered
    /// on the bounds, less what other controls beside it cover.
    func _isInTouchTarget(_ point: CGPoint) -> Bool {
        let side = traitCollection.theme._control(\.minimumTouchTarget)
        guard bounds.insetBy(dx: min(0, (bounds.width - side) / 2), dy: min(0, (bounds.height - side) / 2)).contains(point) else { return false }
        return !(superview?.subviews.contains { $0 !== self && $0 is UIControl && !$0.isHidden && $0.bounds.contains($0.convert(point, from: self)) } ?? false)
    }
}
