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

/// iOS's color well: a rainbow ring around a circle of `selectedColor` (empty when there's none), 28 points
/// across. A tap presents `UIColorPickerViewController` from the well's view controller; each pick sets
/// `selectedColor` and sends `.valueChanged`.
@preconcurrency @MainActor open class UIColorWell: UIControl {
    static let _diameter: CGFloat = 28
    private let _ring = _ControlDrawingView()

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _setUp()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _setUp()
    }

    private func _setUp() {
        _ring.drawer = { [weak self] rect in self?._draw(in: rect) }
        addSubview(_ring)
        addAction(UIAction { [weak self] _ in self?._presentColorPicker() }, for: .touchUpInside)
    }

    var _pickerRelay: _ColorWellPickerRelay?

    /// Setting it in code sends nothing, as on iOS.
    open var selectedColor: UIColor? {
        didSet {
            _ring.setNeedsDisplay()
            _AccessibilityTree.setNeedsUpdate()
        }
    }

    open var supportsAlpha = true
    open var supportsEyedropper = true
    open var maximumLinearExposure: CGFloat = 1
    /// The color picker's title.
    open var title: String?

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _ring.setNeedsDisplay()
    }

    override func _controlStateDidChange() {
        super._controlStateDidChange()
        _ring.alpha = isEnabled ? (isHighlighted ? 0.6 : 1) : 0.4
    }

    private func _draw(in rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let d = min(rect.width, rect.height)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = d / 2, ringWidth = d * 0.125
        // The hue ring, as short arcs around the circle, red at the top going clockwise.
        let segments = 90
        ctx.saveGState()
        ctx.setLineWidth(ringWidth)
        for i in 0..<segments {
            let a0 = -CGFloat.pi / 2 + CGFloat(i) / CGFloat(segments) * 2 * .pi
            let a1 = a0 + 2 * .pi / CGFloat(segments) + 0.02
            ctx.setStrokeColor(UIColor(hue: CGFloat(i) / CGFloat(segments), saturation: 0.85, brightness: 1, alpha: 1).cgColor)
            ctx.beginPath()
            ctx.addArc(center: center, radius: outer - ringWidth / 2, startAngle: a0, endAngle: a1, clockwise: false)
            ctx.strokePath()
        }
        ctx.restoreGState()
        guard let selectedColor else { return }
        let inner = outer - ringWidth - d * 0.07
        let color = selectedColor.resolvedColor(with: traitCollection)
        ctx.saveGState()
        ctx.setFillColor(color.cgColor)
        ctx.fillEllipse(in: CGRect(x: center.x - inner, y: center.y - inner, width: inner * 2, height: inner * 2))
        // A hairline keeps a white (or black) color visible against the background.
        ctx.setStrokeColor(UIColor.separator.resolvedColor(with: traitCollection).cgColor)
        ctx.setLineWidth(0.5)
        ctx.strokeEllipse(in: CGRect(x: center.x - inner, y: center.y - inner, width: inner * 2, height: inner * 2))
        ctx.restoreGState()
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        let d = min(bounds.width, bounds.height)
        _ring.frame = CGRect(x: bounds.midX - d / 2, y: bounds.midY - d / 2, width: d, height: d)
    }

    open override var intrinsicContentSize: CGSize { CGSize(width: UIColorWell._diameter, height: UIColorWell._diameter) }
    open override func sizeThatFits(_ size: CGSize) -> CGSize { intrinsicContentSize }

    override var _defaultActionIsSingleTap: Bool { true }

    // MARK: Accessibility

    open override var accessibilityLabel: String? {
        get { _ax("label") ?? title ?? "Color" }
        set { super.accessibilityLabel = newValue }
    }

    open override var accessibilityTraits: UIAccessibilityTraits {
        get {
            if let traits: UIAccessibilityTraits = _ax("traits") { return traits }
            return isEnabled ? .button : [.button, .notEnabled]
        }
        set { super.accessibilityTraits = newValue }
    }

    open override var accessibilityValue: String? {
        get {
            if let value: String = _ax("value") { return value }
            guard let color = selectedColor?.resolvedColor(with: traitCollection) else { return nil }
            return "red \(Int((color._r * 100).rounded()))%, green \(Int((color._g * 100).rounded()))%, blue \(Int((color._b * 100).rounded()))%"
        }
        set { super.accessibilityValue = newValue }
    }

    // MARK: @generated stubs begin UIColorWell
    // MARK: @generated stubs end
}
