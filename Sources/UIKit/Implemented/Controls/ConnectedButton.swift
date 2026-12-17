import CoreGraphics
import QuartzCore

/// One of the buttons that a segmented control or a stepper is made of in themes with connected buttons
/// (`UITheme.Controls.ConnectedButtons`): its background and state layer. The control draws the content over it.
@MainActor final class _ConnectedButton: UIView {
    let _stateLayer = _ControlStateLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        addSubview(_stateLayer)
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    /// Takes its place among the buttons: `slot` is its share of the control, where `isFirst` and `isLast` are the ends at
    /// the left and right. `ownCorner`, a selected button's, is for all its corners.
    func layout(in slot: CGRect, isFirst: Bool, isLast: Bool, isPressed: Bool, style: UITheme.Controls.ConnectedButtons,
                outerCorner: UITheme.Corner, ownCorner: UITheme.Corner?, shapes: UITheme.Shapes) {
        let left = isFirst ? 0 : style.gap / 2, right = isLast ? 0 : style.gap / 2
        frame = CGRect(x: slot.minX + left, y: slot.minY, width: max(0, slot.width - left - right), height: slot.height)
        let size = bounds.size, limit = min(size.width, size.height) / 2
        func radius(_ corner: UITheme.Corner) -> Float { Float(min(shapes.radius(corner, for: size), limit)) }
        let outer = radius(outerCorner), inner = radius(isPressed ? style.pressedInnerCorner : ownCorner ?? style.innerCorner)
        let radii = SIMD4(isFirst ? outer : inner, isLast ? outer : inner, isLast ? outer : inner, isFirst ? outer : inner)
        layer._cornerRadii = radii
        _stateLayer.layout(bounds, cornerRadius: CGFloat(radii.max()), cornerRadii: radii)
    }

    func update(for control: UIControl, isPressed: Bool, isFocused: Bool, color: UIColor, content: UIColor) {
        if backgroundColor != color { backgroundColor = color }
        _stateLayer.update(for: control, color: content, isPressed: isPressed, isResting: isFocused)
    }
}
