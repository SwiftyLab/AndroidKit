import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims

// Helpers the standard controls (switch, slider, stepper, segmented control, page control, progress and
// activity views, color well, configured buttons) share.

/// A view that draws with a closure: controls use it for glyphs and shapes that aren't plain rounded rects.
@MainActor final class _ControlDrawingView: UIView {
    var drawer: ((CGRect) -> Void)? { didSet { setNeedsDisplay() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isOpaque = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    override func draw(_ rect: CGRect) { drawer?(bounds) }
}

/// Per-state values with UIKit's fallback: the exact state, then `.selected` for selected and highlighted,
/// then `.normal`.
struct _PerState<T> {
    private var values: [UInt: T] = [:]

    subscript(exactly state: UIControl.State) -> T? {
        get { values[state.rawValue] }
        set { values[state.rawValue] = newValue }
    }

    func value(for state: UIControl.State) -> T? {
        if let v = values[state.rawValue] { return v }
        if state.contains(.highlighted), state.contains(.selected), let v = values[UIControl.State.selected.rawValue] { return v }
        if state.contains(.disabled), let v = values[UIControl.State.disabled.rawValue] { return v }
        return values[UIControl.State.normal.rawValue]
    }

    var isEmpty: Bool { values.isEmpty }
}

extension UIColor {
    /// `self` mixed with `other`: `fraction` 0 is `self`, 1 is `other`. Alpha mixes too.
    func _mixed(with other: UIColor, fraction: CGFloat) -> UIColor {
        let a = _resolved, b = other._resolved
        let f = min(max(fraction, 0), 1)
        return UIColor(red: a._r + (b._r - a._r) * f, green: a._g + (b._g - a._g) * f,
                       blue: a._b + (b._b - a._b) * f, alpha: a._a + (b._a - a._a) * f)
    }

    /// Black or white, whichever reads better on the color.
    var _contrasting: UIColor {
        let c = _resolved
        return 0.299 * c._r + 0.587 * c._g + 0.114 * c._b > 0.6 ? .black : .white
    }

    /// The color resolved for `traits`, as components.
    func _resolved(for traits: UITraitCollection) -> UIColor { resolvedColor(with: traits) }

    /// The selected segment's and switch thumb's color: white, or iOS's raised gray in dark mode.
    static var _raisedControlFill: UIColor { _system((255, 255, 255, 1), (99, 99, 102, 1)) }
}

extension UIView {
    /// Takes a new theme's size, with the top left corner where it was. A scaled or rotated control keeps its center.
    func _resize(to size: CGSize) {
        if transform.isIdentity { frame.size = size } else { bounds.size = size }
    }
}

extension UIControl {
    /// iOS dims disabled controls' contents to about half opacity.
    var _disabledAlpha: CGFloat { isEnabled ? 1 : 0.5 }

    /// The tint color as it should show: dimmed (gray) when `tintAdjustmentMode` asks for it.
    var _effectiveTint: UIColor {
        let tint: UIColor = tintColor ?? .tintColor
        return tintAdjustmentMode == .dimmed ? .systemGray : tint
    }
}

/// Clamps a value to a closed range that may be empty (then the lower bound wins), as UIKit's value controls do.
@inline(__always) func _clamp<T: Comparable>(_ value: T, _ lower: T, _ upper: T) -> T {
    max(lower, min(value, max(lower, upper)))
}

// MARK: - Glyphs

/// An image exactly `size` points big drawn by `draw`, at the screen's scale rounded up to a whole number, so
/// whole pixels make whole points.
@MainActor func _controlImage(size: CGSize, draw: (CGRect) -> Void) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = max(1, format.scale.rounded(.up))
    return UIGraphicsImageRenderer(size: size, format: format).image { _ in draw(CGRect(origin: .zero, size: size)) }
}

/// Simple glyphs drawn with strokes, in place of the SF Symbols iOS uses (which aren't available here).
@MainActor enum _ControlGlyph {
    /// A horizontal bar (−), centered in `rect`.
    static func minus(in rect: CGRect, length: CGFloat, width: CGFloat, color: UIColor) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.saveGState()
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: rect.midX - length / 2, y: rect.midY))
        ctx.addLine(to: CGPoint(x: rect.midX + length / 2, y: rect.midY))
        ctx.strokePath()
        ctx.restoreGState()
    }

    /// A plus (+), centered in `rect`.
    static func plus(in rect: CGRect, length: CGFloat, width: CGFloat, color: UIColor) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.saveGState()
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: rect.midX - length / 2, y: rect.midY))
        ctx.addLine(to: CGPoint(x: rect.midX + length / 2, y: rect.midY))
        ctx.move(to: CGPoint(x: rect.midX, y: rect.midY - length / 2))
        ctx.addLine(to: CGPoint(x: rect.midX, y: rect.midY + length / 2))
        ctx.strokePath()
        ctx.restoreGState()
    }

    /// A cross (×), centered in `rect`.
    static func cross(in rect: CGRect, length: CGFloat, width: CGFloat, color: UIColor) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let h = length / 2
        ctx.saveGState()
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: rect.midX - h, y: rect.midY - h))
        ctx.addLine(to: CGPoint(x: rect.midX + h, y: rect.midY + h))
        ctx.move(to: CGPoint(x: rect.midX + h, y: rect.midY - h))
        ctx.addLine(to: CGPoint(x: rect.midX - h, y: rect.midY + h))
        ctx.strokePath()
        ctx.restoreGState()
    }

    /// An "i" in a ring (ⓘ), the detail disclosure and info buttons' glyph.
    static func info(in rect: CGRect, diameter: CGFloat, color: UIColor) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let r = diameter / 2
        let c = CGPoint(x: rect.midX, y: rect.midY)
        ctx.saveGState()
        ctx.setStrokeColor(color.cgColor)
        ctx.setFillColor(color.cgColor)
        ctx.setLineWidth(max(1.2, diameter * 0.075))
        ctx.strokeEllipse(in: CGRect(x: c.x - r + 0.75, y: c.y - r + 0.75, width: diameter - 1.5, height: diameter - 1.5))
        let dot = diameter * 0.12
        ctx.fillEllipse(in: CGRect(x: c.x - dot / 2, y: c.y - r * 0.5 - dot / 2, width: dot, height: dot))
        ctx.setLineWidth(diameter * 0.1)
        ctx.setLineCap(.round)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: c.x, y: c.y - r * 0.12))
        ctx.addLine(to: CGPoint(x: c.x, y: c.y + r * 0.5))
        ctx.strokePath()
        ctx.restoreGState()
    }

    /// A filled circle holding a cross: the close button's glyph.
    static func closeCircle(in rect: CGRect, diameter: CGFloat, fill: UIColor, cross crossColor: UIColor) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let circle = CGRect(x: rect.midX - diameter / 2, y: rect.midY - diameter / 2, width: diameter, height: diameter)
        ctx.saveGState()
        ctx.setFillColor(fill.cgColor)
        ctx.fillEllipse(in: circle)
        ctx.restoreGState()
        cross(in: rect, length: diameter * 0.32, width: diameter * 0.1, color: crossColor)
    }

    /// A ring holding a plus: the contact-add button's glyph.
    static func plusCircle(in rect: CGRect, diameter: CGFloat, color: UIColor) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let r = diameter / 2
        ctx.saveGState()
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(max(1.2, diameter * 0.075))
        ctx.strokeEllipse(in: CGRect(x: rect.midX - r + 0.75, y: rect.midY - r + 0.75, width: diameter - 1.5, height: diameter - 1.5))
        ctx.restoreGState()
        plus(in: rect, length: diameter * 0.45, width: diameter * 0.085, color: color)
    }
}
