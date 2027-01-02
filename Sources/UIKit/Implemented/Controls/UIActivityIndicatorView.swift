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

/// A spinner, as the theme has it (`UITheme.Controls.ActivityIndicator`). iOS's is eight spokes (twelve for the legacy
/// `.white`, `.whiteLarge` and `.gray` styles) fading from the leading one, turned a spoke at a time by a timer, about
/// once a second. The spokes are drawn once; turning only changes the layer's transform, so spinning redraws nothing.
/// Material's is a turning arc (`_IndeterminateRing`). It's hidden while stopped when
/// `hidesWhenStopped` is true, the default.
@preconcurrency @MainActor open class UIActivityIndicatorView: UIView {
    private var _theme: UITheme.Controls.ActivityIndicator { traitCollection.theme._control(\.activityIndicator) }
    private var _appliedTheme = UITheme.current._control(\.activityIndicator)
    private let _spokes = _ControlDrawingView()
    /// In place of the spokes, in themes that have it.
    private(set) var _ring: _IndeterminateRing?
    private var _style: UIActivityIndicatorView.Style = .medium
    var _color: UIColor?
    private var _isAnimating = false
    private var _timer: DispatchSourceTimer?
    private var _step = 0
    /// Seconds per turn.
    static let _period: CFTimeInterval = 1

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _setUp()
    }

    public init(style: UIActivityIndicatorView.Style) {
        _style = style
        super.init(frame: .zero)
        frame.size = intrinsicContentSize
        _setUp()
    }

    public required init(coder: NSCoder) {
        if let style = coder._interfaceBuilderValue("style", as: UIActivityIndicatorView.Style.self) { _style = style }
        super.init(coder: coder)!
        _setUp()
    }

    private func _setUp() {
        _spokes.isUserInteractionEnabled = false
        _spokes.drawer = { [weak self] rect in self?._drawSpokes(in: rect) }
        addSubview(_spokes)
        isHidden = hidesWhenStopped
        _applyTheme()
    }

    // MARK: Style and color

    open var style: UIActivityIndicatorView.Style {
        get { _style }
        set {
            _style = newValue
            invalidateIntrinsicContentSize()
            _updateColor()
            setNeedsLayout()
            // The spoke count sets the timer's interval.
            _timer?.cancel()
            _timer = nil
            _updateTimer()
        }
    }

    open var color: UIColor! {
        get { _color ?? _defaultColor }
        set {
            _color = newValue
            _updateColor()
            _appearanceDidSet(.activityIndicatorColor, newValue) { ($0 as? UIActivityIndicatorView)?.color = $1 }
        }
    }

    private var _defaultColor: UIColor {
        switch _style {
        case .white, .whiteLarge: return .white
        case .gray: return .gray
        default:
            return UIColor(dynamicProvider: { $0.theme._control(\.activityIndicator).color.resolved(with: $0) })
        }
    }

    private var _isLarge: Bool { _style == .large || _style == .whiteLarge }
    private var _spokeCount: Int { _style == .medium || _style == .large ? 8 : 12 }
    private var _diameter: CGFloat { _isLarge ? _theme.largeSize : _theme.mediumSize }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _updateTheme()
    }

    private func _updateColor() {
        _spokes.setNeedsDisplay()
        _ring?.color = color.resolvedColor(with: traitCollection)
    }

    private func _updateTheme() {
        let theme = _theme
        guard theme != _appliedTheme else { return _updateColor() }
        // A spinner with a frame of its own keeps it. Auto Layout asks for the intrinsic size again.
        let old = _isLarge ? _appliedTheme.largeSize : _appliedTheme.mediumSize
        // It grows around its center, which is what apps place spinners by.
        if bounds.size == CGSize(width: old, height: old) { bounds.size = intrinsicContentSize }
        _appliedTheme = theme
        invalidateIntrinsicContentSize()
        _applyTheme()
    }

    private func _applyTheme() {
        let isRing = _theme.spinner == .ring
        _spokes.isHidden = isRing
        if isRing, _ring == nil {
            let ring = _IndeterminateRing()
            addSubview(ring)
            _ring = ring
        } else if !isRing {
            _ring?.removeFromSuperview()
            _ring = nil
        }
        _updateColor()
        _layoutSpokes()
        _updateTimer()
    }

    private func _drawSpokes(in rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let n = _spokeCount
        let d = min(rect.width, rect.height)
        let outer = d / 2
        let legacy = n == 12
        let inner = outer * (legacy ? 0.5 : 0.45)
        let width = d * (legacy ? 0.085 : (_isLarge ? 0.11 : 0.12))
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let base = color.resolvedColor(with: traitCollection)
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineWidth(width)
        for i in 0..<n {
            // Spoke 0 points up and is the darkest; the ones behind it (counterclockwise) fade.
            let angle = -CGFloat.pi / 2 - CGFloat(i) * 2 * .pi / CGFloat(n)
            let alpha = 1 - CGFloat(i) * (0.75 / CGFloat(n - 1))
            ctx.setStrokeColor(base.withAlphaComponent(base._a * alpha).cgColor)
            ctx.beginPath()
            let r0 = inner + width / 2, r1 = outer - width / 2
            ctx.move(to: CGPoint(x: center.x + cos(angle) * r0, y: center.y + sin(angle) * r0))
            ctx.addLine(to: CGPoint(x: center.x + cos(angle) * r1, y: center.y + sin(angle) * r1))
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    // MARK: Animating

    open var hidesWhenStopped = true {
        didSet { if !_isAnimating { isHidden = hidesWhenStopped } }
    }

    open var isAnimating: Bool { _isAnimating }

    open func startAnimating() {
        guard !_isAnimating else { return }
        _isAnimating = true
        isHidden = false
        _AccessibilityTree.setNeedsUpdate()
        _updateTimer()
    }

    open func stopAnimating() {
        guard _isAnimating else { return }
        _isAnimating = false
        if hidesWhenStopped { isHidden = true }
        _AccessibilityTree.setNeedsUpdate()
        _updateTimer()
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        _updateTheme()
        _updateTimer()
    }

    /// The timer runs only while animating in a window. It fires once per spoke rather than every frame
    /// (as a display link would), so a spinning indicator asks for a frame only when it turns.
    private func _updateTimer() {
        _ring?.isSpinning = _isAnimating && window != nil
        if _isAnimating, window != nil, _ring == nil {
            guard _timer == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: .main)
            let interval = UIActivityIndicatorView._period / Double(_spokeCount)
            timer.schedule(deadline: .now(), repeating: interval, leeway: .milliseconds(5))
            timer.setEventHandler { [weak self] in
                MainActor.assumeIsolated {
                    // Cancelling releases this handler, and with it the timer.
                    guard let self else { timer.cancel(); return }
                    self._advance(to: CACurrentMediaTime())
                }
            }
            timer.resume()
            _timer = timer
        } else {
            _timer?.cancel()
            _timer = nil
        }
    }

    /// Turns the spokes to where they are at `time`, a whole spoke at a time.
    func _advance(to time: CFTimeInterval) {
        let n = _spokeCount
        let step = Int((time / UIActivityIndicatorView._period * Double(n)).rounded(.down)) % n
        guard step != _step else { return }
        _step = step
        _spokes.layer.transform = CATransform3DMakeRotation(CGFloat(step) * 2 * .pi / CGFloat(n), 0, 0, 1)
    }

    /// How many spokes the spinner has turned (for tests).
    var _currentStep: Int { _step }

    // MARK: Layout

    open override func layoutSubviews() {
        super.layoutSubviews()
        _layoutSpokes()
    }

    private func _layoutSpokes() {
        let d = _diameter
        _spokes.bounds = CGRect(x: 0, y: 0, width: d, height: d)
        _spokes.center = CGPoint(x: bounds.midX, y: bounds.midY)
        _ring?.stroke = _isLarge ? _theme.largeStroke : _theme.mediumStroke
        _ring?.frame = CGRect(x: bounds.midX - d / 2, y: bounds.midY - d / 2, width: d, height: d)
    }

    open override var intrinsicContentSize: CGSize { CGSize(width: _diameter, height: _diameter) }
    open override func sizeThatFits(_ size: CGSize) -> CGSize { intrinsicContentSize }

    // MARK: Accessibility

    open override var isAccessibilityElement: Bool {
        get { _ax("isElement") ?? true }
        set { super.isAccessibilityElement = newValue }
    }

    /// "In progress" while spinning, "Progress halted" when stopped but shown, as VoiceOver reads it.
    open override var accessibilityLabel: String? {
        get { _ax("label") ?? (_isAnimating ? "In progress" : "Progress halted") }
        set { super.accessibilityLabel = newValue }
    }

    open override var accessibilityTraits: UIAccessibilityTraits {
        get { _ax("traits") ?? .updatesFrequently }
        set { super.accessibilityTraits = newValue }
    }

    // MARK: @generated stubs begin UIActivityIndicatorView
    // MARK: @generated stubs end
}
