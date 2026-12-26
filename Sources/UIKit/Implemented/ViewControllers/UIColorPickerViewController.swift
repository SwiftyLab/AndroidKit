import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import UIKitPlatform
import Rasterizer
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

/// iOS's color picker, drawn in Swift: a title bar with a close button, a Grid / Spectrum / Sliders switch,
/// the opacity slider (with `supportsAlpha`) and a swatch of the selected color. Presented, it's a sheet with
/// medium and large detents. Picking calls the delegate's `colorPickerViewController(_:didSelect:continuously:)`
/// (`continuously` while a finger drags across the spectrum or a slider) and the deprecated
/// `colorPickerViewControllerDidSelectColor(_:)`; closing it, or swiping the sheet away, calls
/// `colorPickerViewControllerDidFinish(_:)`. There's no eyedropper (`supportsEyedropper` is kept), and colors are
/// standard range (`maximumLinearExposure` is kept).
@preconcurrency @MainActor open class UIColorPickerViewController: UIViewController {
    public convenience init() { self.init(nibName: nil, bundle: nil) }
    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        title = "Colors"
    }
    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        title = "Colors"
    }

    open weak var delegate: (any UIColorPickerViewControllerDelegate)?
    /// Setting it in code updates the picker and tells no one, as on iOS.
    open var selectedColor: UIColor = .white { didSet { if isViewLoaded { _content?.show(selectedColor) } } }
    open var supportsAlpha = true { didSet { if isViewLoaded { _content?.setNeedsLayout(); _content?.show(selectedColor) } } }
    open var supportsEyedropper = true
    open var maximumLinearExposure: CGFloat = 1

    private var _content: _ColorPickerView?
    private var _finished = false

    open override func loadView() {
        let content = _ColorPickerView(picker: self)
        _content = content
        view = content
    }

    open override func viewDidLoad() {
        super.viewDidLoad()
        if let sheet = sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        _content?.show(selectedColor)
    }

    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        _finished = false
        _content?.titleLabel.text = title ?? "Colors"
    }

    open override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || presentingViewController == nil { _finish() }
    }

    /// The user picked a color in the picker.
    func _userSelected(_ color: UIColor, continuously: Bool) {
        selectedColor = color
        delegate?.colorPickerViewController(self, didSelect: color, continuously: continuously)
        if !continuously { delegate?.colorPickerViewControllerDidSelectColor(self) }
    }

    func _close() {
        if presentingViewController != nil {
            dismiss(animated: true) { [weak self] in self?._finish() }
        } else {
            _finish()
        }
    }

    private func _finish() {
        guard !_finished else { return }
        _finished = true
        delegate?.colorPickerViewControllerDidFinish(self)
    }
}

// MARK: - The picker's view

@MainActor final class _ColorPickerView: UIView {
    private weak var picker: UIColorPickerViewController?
    let titleLabel = UILabel()
    private let closeButton = UIButton(type: .close)
    let modes = UISegmentedControl(items: ["Grid", "Spectrum", "Sliders"])
    let grid = _ColorGridView()
    let spectrum = _ColorSpectrumView()
    let sliders = _ColorSlidersView()
    let opacityLabel = UILabel()
    let opacity = UISlider()
    let opacityValue = UILabel()
    let swatch = UIView()
    private var hsb: (h: CGFloat, s: CGFloat, b: CGFloat) = (0, 0, 1)
    private var alphaValue: CGFloat = 1

    init(picker: UIColorPickerViewController) {
        self.picker = picker
        super.init(frame: UIScreen.main.bounds)
        backgroundColor = .systemBackground
        titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        titleLabel.textAlignment = .center
        titleLabel.accessibilityTraits = .header
        closeButton.addAction(UIAction { [weak self] _ in self?.picker?._close() }, for: .touchUpInside)
        modes.selectedSegmentIndex = 0
        modes.addAction(UIAction { [weak self] _ in self?.modeChanged() }, for: .valueChanged)
        grid.onPick = { [weak self] color, continuously in self?.pickHSB(color, continuously: continuously) }
        spectrum.onPick = { [weak self] color, continuously in self?.pickHSB(color, continuously: continuously) }
        sliders.onPick = { [weak self] color, continuously in self?.pickHSB(color, continuously: continuously) }
        opacityLabel.text = "OPACITY"
        opacityLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        opacityLabel.textColor = .secondaryLabel
        opacity.minimumValue = 0
        opacity.maximumValue = 1
        opacity.accessibilityLabel = "Opacity"
        opacity.addAction(UIAction { [weak self] _ in self?.opacityChanged(continuously: true) }, for: .valueChanged)
        opacity.addAction(UIAction { [weak self] _ in self?.opacityChanged(continuously: false) }, for: [.touchUpInside, .touchUpOutside])
        opacityValue.font = .monospacedDigitSystemFont(ofSize: 15, weight: .regular)
        opacityValue.textAlignment = .right
        swatch.layer.cornerRadius = 8
        swatch.layer.borderWidth = 0.5
        swatch.layer.borderColor = UIColor.separator.cgColor
        swatch.isAccessibilityElement = true
        swatch.accessibilityLabel = "Selected color"
        for v in [titleLabel, closeButton, modes, grid, spectrum, sliders, opacityLabel, opacity, opacityValue, swatch] as [UIView] { addSubview(v) }
        modeChanged()
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    private func modeChanged() {
        grid.isHidden = modes.selectedSegmentIndex != 0
        spectrum.isHidden = modes.selectedSegmentIndex != 1
        sliders.isHidden = modes.selectedSegmentIndex != 2
        setNeedsLayout()
    }

    /// Shows `color` as the selection, without telling the delegate.
    func show(_ color: UIColor) {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        _ = color.resolvedColor(with: traitCollection).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        hsb = (h, s, b)
        alphaValue = (picker?.supportsAlpha ?? true) ? a : 1
        updateControls()
    }

    private var current: UIColor { UIColor(hue: hsb.h, saturation: hsb.s, brightness: hsb.b, alpha: alphaValue) }

    private func pickHSB(_ color: UIColor, continuously: Bool) {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        _ = color.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        // Grays keep the hue they had, so the spectrum's marker doesn't jump to red.
        hsb = (s < 0.001 || b < 0.001 ? hsb.h : h, s, b)
        updateControls()
        picker?._userSelected(current, continuously: continuously)
    }

    private func opacityChanged(continuously: Bool) {
        alphaValue = CGFloat(opacity.value)
        updateControls()
        picker?._userSelected(current, continuously: continuously)
    }

    private func updateControls() {
        let color = current
        swatch.backgroundColor = color
        grid.selected = UIColor(hue: hsb.h, saturation: hsb.s, brightness: hsb.b, alpha: 1)
        spectrum.marker = (hsb.h, hsb.s, hsb.b)
        sliders.show(UIColor(hue: hsb.h, saturation: hsb.s, brightness: hsb.b, alpha: 1))
        opacity.value = Float(alphaValue)
        opacityValue.text = "\(Int((alphaValue * 100).rounded()))%"
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        _ = color.getRed(&r, green: &g, blue: &b, alpha: &a)
        swatch.accessibilityValue = "red \(Int((r * 100).rounded()))%, green \(Int((g * 100).rounded()))%, blue \(Int((b * 100).rounded()))%"
            + ((picker?.supportsAlpha ?? true) ? ", opacity \(Int((a * 100).rounded()))%" : "")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let safe = safeAreaInsets
        let w = bounds.width, m: CGFloat = 16
        let top = max(safe.top, 8) + 8
        titleLabel.frame = CGRect(x: 60, y: top, width: w - 120, height: 30)
        closeButton.frame = CGRect(x: w - m - 30, y: top, width: 30, height: 30)
        modes.frame = CGRect(x: m, y: titleLabel.frame.maxY + 12, width: w - 2 * m, height: max(32, modes.intrinsicContentSize.height))
        let showsAlpha = picker?.supportsAlpha ?? true
        let bottomArea: CGFloat = (showsAlpha ? 64 : 0) + 64
        let contentTop = modes.frame.maxY + 16
        let available = max(120, bounds.height - safe.bottom - bottomArea - contentTop - 8)
        // The grid keeps its cells square-ish: 12 columns, 10 rows.
        let gridHeight = min(available, (w - 2 * m) * 10 / 12)
        let area = CGRect(x: m, y: contentTop, width: w - 2 * m, height: gridHeight)
        grid.frame = area
        spectrum.frame = area
        // The sliders close up to fit, down to the height their rows need; the opacity row goes below them.
        let slidersHeight = min(_ColorSlidersView.naturalHeight, max(available, _ColorSlidersView.minimumHeight))
        sliders.frame = CGRect(x: m, y: contentTop, width: w - 2 * m, height: slidersHeight)
        var y = max(area.maxY, sliders.isHidden ? 0 : sliders.frame.maxY) + 16
        opacityLabel.isHidden = !showsAlpha
        opacity.isHidden = !showsAlpha
        opacityValue.isHidden = !showsAlpha
        if showsAlpha {
            opacityLabel.frame = CGRect(x: m, y: y, width: w - 2 * m, height: 18)
            opacity.frame = CGRect(x: m, y: y + 22, width: w - 2 * m - 60, height: 30)
            opacityValue.frame = CGRect(x: w - m - 52, y: y + 22, width: 52, height: 30)
            y += 64
        }
        swatch.frame = CGRect(x: m, y: y, width: 56, height: 56)
    }
}

/// The grid: a row of grays over twelve hues in nine shades. A tap (or a drag, continuously) picks a cell.
@MainActor final class _ColorGridView: UIView {
    var onPick: ((UIColor, Bool) -> Void)?
    var selected: UIColor? { didSet { setNeedsDisplay() } }
    static let columns = 12, rows = 10

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        layer.cornerRadius = 8
        clipsToBounds = true
        isAccessibilityElement = true
        accessibilityLabel = "Color grid"
        addGestureRecognizer(UITapGestureRecognizer(handler: { [weak self] g in self?.pick(at: g.location(in: self), continuously: false) }))
        addGestureRecognizer(UIPanGestureRecognizer(handler: { [weak self] g in
            self?.pick(at: g.location(in: self), continuously: g.state != .ended)
        }))
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    static func color(column c: Int, row r: Int) -> UIColor {
        if r == 0 { return UIColor(white: 1 - CGFloat(c) / CGFloat(columns - 1), alpha: 1) }
        let hue = CGFloat(c) / CGFloat(columns)
        // Rows go from dark to pale: brightness rises, then saturation falls.
        let t = CGFloat(r - 1) / CGFloat(rows - 2)
        let brightness = min(1, 0.35 + t * 1.3)
        let saturation = t < 0.5 ? 1 : max(0.2, 1 - (t - 0.5) * 1.6)
        return UIColor(hue: hue, saturation: saturation, brightness: brightness, alpha: 1)
    }

    private func pick(at p: CGPoint, continuously: Bool) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let c = min(max(Int(p.x / bounds.width * CGFloat(Self.columns)), 0), Self.columns - 1)
        let r = min(max(Int(p.y / bounds.height * CGFloat(Self.rows)), 0), Self.rows - 1)
        onPick?(Self.color(column: c, row: r), continuously)
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let cw = bounds.width / CGFloat(Self.columns), ch = bounds.height / CGFloat(Self.rows)
        var mark: CGRect?
        for r in 0..<Self.rows {
            for c in 0..<Self.columns {
                let color = Self.color(column: c, row: r)
                let cell = CGRect(x: CGFloat(c) * cw, y: CGFloat(r) * ch, width: cw, height: ch)
                ctx.setFillColor(color.cgColor)
                ctx.fill(cell.insetBy(dx: -0.5, dy: -0.5))
                if let selected, selected._isClose(to: color) { mark = cell }
            }
        }
        if let mark {
            ctx.setStrokeColor(UIColor.white.cgColor)
            ctx.setLineWidth(3)
            ctx.stroke(mark.insetBy(dx: 1.5, dy: 1.5))
            ctx.setStrokeColor(UIColor.black.withAlphaComponent(0.4).cgColor)
            ctx.setLineWidth(1)
            ctx.stroke(mark.insetBy(dx: 0.5, dy: 0.5))
        }
    }
}

/// The spectrum: hue across, from white at the top through the full color to black at the bottom.
@MainActor final class _ColorSpectrumView: UIView {
    var onPick: ((UIColor, Bool) -> Void)?
    var marker: (h: CGFloat, s: CGFloat, b: CGFloat) = (0, 0, 1) { didSet { setNeedsLayout() } }
    private let markerView = UIView(frame: CGRect(x: 0, y: 0, width: 28, height: 28))
    private let image = UIImageView(image: _ColorSpectrumView.spectrum)

    override init(frame: CGRect) {
        super.init(frame: frame)
        // Only the spectrum is clipped: the marker hangs over its edges for the palest and darkest colors.
        image.layer.cornerRadius = 8
        image.clipsToBounds = true
        image.contentMode = .scaleToFill
        image.isAccessibilityElement = false
        addSubview(image)
        markerView.layer.cornerRadius = 14
        markerView.layer.borderWidth = 3
        markerView.layer.borderColor = UIColor.white.cgColor
        markerView.isUserInteractionEnabled = false
        addSubview(markerView)
        isAccessibilityElement = true
        accessibilityLabel = "Color spectrum"
        addGestureRecognizer(UITapGestureRecognizer(handler: { [weak self] g in self?.pick(at: g.location(in: self), continuously: false) }))
        addGestureRecognizer(UIPanGestureRecognizer(handler: { [weak self] g in
            self?.pick(at: g.location(in: self), continuously: g.state != .ended)
        }))
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    /// The color at a point: the top half fades from white to the hue, the bottom half from it to black.
    static func color(at p: CGPoint, in size: CGSize) -> (h: CGFloat, s: CGFloat, b: CGFloat) {
        let h = min(max(p.x / max(size.width, 1), 0), 0.9999)
        let v = min(max(p.y / max(size.height, 1), 0), 1)
        return v < 0.5 ? (h, v * 2, 1) : (h, 1, 1 - (v - 0.5) * 2)
    }

    private func pick(at p: CGPoint, continuously: Bool) {
        let c = Self.color(at: p, in: bounds.size)
        onPick?(UIColor(hue: c.h, saturation: c.s, brightness: c.b, alpha: 1), continuously)
    }

    /// The spectrum as one small image, made once and stretched (smoothly) over the view: hue and brightness
    /// change in straight lines between a few points, so it needs few pixels.
    static let spectrum: UIImage = {
        let width = 384, height = 192
        var bitmap = Bitmap(width: width, height: height)
        for x in 0..<width {
            // The hue's full color; each row mixes it with white (above) or black (below).
            let h = (CGFloat(x) + 0.5) / CGFloat(width) * 6
            func channel(_ offset: CGFloat) -> CGFloat {
                let k = (offset + h).truncatingRemainder(dividingBy: 6)
                return 1 - max(0, min(1, min(k, 4 - k)))
            }
            let rgb = [channel(5), channel(3), channel(1)]
            for y in 0..<height {
                let v = (CGFloat(y) + 0.5) / CGFloat(height)
                let i = (y * width + x) * 4
                for c in 0..<3 {
                    let value = v < 0.5 ? 1 + (rgb[c] - 1) * v * 2 : rgb[c] * (2 - v * 2)
                    bitmap.pixels[i + c] = UInt8((value * 255).rounded())
                }
                bitmap.pixels[i + 3] = 255
            }
        }
        return UIImage(cgImage: CGImage(bitmap: bitmap))
    }()

    override func layoutSubviews() {
        super.layoutSubviews()
        image.frame = bounds
        let v: CGFloat = marker.b < 1 ? 0.5 + (1 - marker.b) / 2 : marker.s / 2
        markerView.center = CGPoint(x: marker.h * bounds.width, y: v * bounds.height)
        markerView.backgroundColor = UIColor(hue: marker.h, saturation: marker.s, brightness: marker.b, alpha: 1)
        bringSubviewToFront(markerView)
    }
}

/// Red, green and blue sliders with their values, and the color's hex code.
@MainActor final class _ColorSlidersView: UIView {
    var onPick: ((UIColor, Bool) -> Void)?
    private let names = ["RED", "GREEN", "BLUE"]
    private var labels: [UILabel] = []
    private var sliders: [UISlider] = []
    private var values: [UILabel] = []
    private let hex = UILabel()
    /// Three rows 64 points apart and the hex code; at least 48 apart (a title over its slider).
    static let naturalHeight: CGFloat = 64 * 3 + 24, minimumHeight: CGFloat = 48 * 3 + 24

    override init(frame: CGRect) {
        super.init(frame: frame)
        for (i, name) in names.enumerated() {
            let label = UILabel()
            label.text = name
            label.font = .systemFont(ofSize: 13, weight: .semibold)
            label.textColor = .secondaryLabel
            let slider = UISlider()
            slider.minimumValue = 0
            slider.maximumValue = 255
            slider.accessibilityLabel = name.capitalized
            slider.minimumTrackTintColor = [UIColor.systemRed, .systemGreen, .systemBlue][i]
            slider.addAction(UIAction { [weak self] _ in self?.changed(continuously: true) }, for: .valueChanged)
            slider.addAction(UIAction { [weak self] _ in self?.changed(continuously: false) }, for: [.touchUpInside, .touchUpOutside])
            let value = UILabel()
            value.font = .monospacedDigitSystemFont(ofSize: 15, weight: .regular)
            value.textAlignment = .right
            labels.append(label); sliders.append(slider); values.append(value)
            addSubview(label); addSubview(slider); addSubview(value)
        }
        hex.font = .monospacedDigitSystemFont(ofSize: 15, weight: .regular)
        hex.textColor = .secondaryLabel
        addSubview(hex)
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    func show(_ color: UIColor) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        _ = color.getRed(&r, green: &g, blue: &b, alpha: &a)
        for (i, v) in [r, g, b].enumerated() {
            sliders[i].value = Float((v * 255).rounded())
            values[i].text = "\(Int((v * 255).rounded()))"
        }
        hex.text = String(format: "Hex Color #  %02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }

    private func changed(continuously: Bool) {
        let c = sliders.map { CGFloat($0.value.rounded()) / 255 }
        onPick?(UIColor(red: c[0], green: c[1], blue: c[2], alpha: 1), continuously)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        let row = min(64, max(48, (bounds.height - 24) / 3))
        var y: CGFloat = 0
        for i in 0..<names.count {
            labels[i].frame = CGRect(x: 0, y: y, width: w, height: 18)
            sliders[i].frame = CGRect(x: 0, y: y + 22, width: w - 60, height: 30)
            values[i].frame = CGRect(x: w - 52, y: y + 22, width: 52, height: 30)
            y += row
        }
        hex.frame = CGRect(x: 0, y: y, width: w, height: 24)
    }
}

extension UIColor {
    /// Whether two colors are the same to within a rounding step.
    func _isClose(to other: UIColor) -> Bool {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        _ = getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        _ = other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return abs(r1 - r2) < 0.01 && abs(g1 - g2) < 0.01 && abs(b1 - b2) < 0.01
    }
}

// MARK: - The color well's picker

extension UIColorWell {
    /// A tap presents the color picker from the well's view controller, as on iOS: it starts at the well's
    /// color, and each pick sets `selectedColor` and sends `.valueChanged`.
    func _presentColorPicker() {
        guard isEnabled, let presenter = _owningViewController?._frontmostPresenter else { return }
        let picker = UIColorPickerViewController()
        picker.title = title ?? "Colors"
        picker.supportsAlpha = supportsAlpha
        picker.supportsEyedropper = supportsEyedropper
        picker.maximumLinearExposure = maximumLinearExposure
        if let selectedColor { picker.selectedColor = selectedColor }
        let relay = _ColorWellPickerRelay(well: self)
        picker.delegate = relay
        _pickerRelay = relay
        presenter.present(picker, animated: true)
    }
}

extension UIViewController {
    /// The controller a new presentation from this one goes on: the topmost one it (or its ancestors) present.
    var _frontmostPresenter: UIViewController {
        var vc: UIViewController = self
        while let presented = vc.presentedViewController, !presented.isBeingDismissed { vc = presented }
        return vc
    }
}

@MainActor final class _ColorWellPickerRelay: NSObject, UIColorPickerViewControllerDelegate {
    weak var well: UIColorWell?
    init(well: UIColorWell) { self.well = well }

    func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
        guard let well else { return }
        well.selectedColor = color
        well.sendActions(for: .valueChanged)
    }

    func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController) {
        well?._pickerRelay = nil
    }
}
