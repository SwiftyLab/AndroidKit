import CoreGraphics
import QuartzCore

/// The glass behind iOS 26's bar items, back button and floating tab bar: a capsule of a translucent color with a
/// hairline outline and a soft shadow. It doesn't blur what's behind it.
@MainActor final class _GlassCapsuleView: UIView {
    private var outline = UITheme.StyleColor(UITheme.Color(.clear))
    /// A color of the app's in place of the theme's, such as the tint behind a prominent item.
    var _fill: UIColor? { didSet { backgroundColor = _fill ?? fill?.dynamic } }
    private var fill: UITheme.StyleColor?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.cornerCurve = .continuous
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    func apply(fill: UITheme.StyleColor, outline: UITheme.StyleColor, shadow: UITheme.Shadow) {
        self.fill = fill
        self.outline = outline
        backgroundColor = _fill ?? fill.dynamic
        layer.borderWidth = 1 / max(1, traitCollection.displayScale)
        shadow.apply(to: layer)
        _resolveOutline()
    }

    private func _resolveOutline() {
        layer.borderColor = outline.resolved(with: traitCollection).cgColor
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _resolveOutline()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = min(bounds.width, bounds.height) / 2
    }
}
