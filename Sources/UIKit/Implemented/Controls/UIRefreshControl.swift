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

/// Pull to refresh: set as a scroll view's `refreshControl`, it sits above the content. Pulling the content
/// down draws its spinner bit by bit: iOS's spokes, or Material's arrow on a disc, as the theme has it
/// (`UITheme.Controls.RefreshControl`). Past the threshold it starts refreshing, sends
/// `.valueChanged` and holds the content below the spinning indicator until `endRefreshing()`.
@preconcurrency @MainActor open class UIRefreshControl: UIControl {
    public init() {
        super.init(frame: .zero)
        _setup()
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _setup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _setup()
    }

    private var _style: UITheme.Controls.RefreshControl { traitCollection.theme._control(\.refreshControl) }
    let _spinner = _UIRefreshSpinnerView()
    /// The disc behind the spinner, in themes that have it.
    private(set) var _container: UIView?
    private let _titleLabel = UILabel()
    private weak var _scrollView: UIScrollView?
    private var _isRefreshing = false
    /// Space added above the content while refreshing (after the finger lifts).
    private(set) var _extraTopInset: CGFloat = 0
    /// Refreshing began during the current drag: the inset is added when the drag ends.
    private var _armedDuringDrag = false
    /// A pull starts at most one refresh: set when this drag started one, cleared when the finger lifts.
    private var _firedThisDrag = false

    private func _setup() {
        isOpaque = false
        _withoutAppearanceTracking { backgroundColor = .clear }
        clipsToBounds = false
        _titleLabel.textAlignment = .center
        _titleLabel.numberOfLines = 1
        // The title's own attributes win; without a color it's gray under the spinner.
        _titleLabel.textColor = .secondaryLabel
        _titleLabel.font = .preferredFont(forTextStyle: .footnote)
        _titleLabel.isHidden = true
        addSubview(_spinner)
        addSubview(_titleLabel)
        isAccessibilityElement = true
        accessibilityTraits = .updatesFrequently
    }

    open var isRefreshing: Bool { _isRefreshing }

    open var attributedTitle: NSAttributedString? {
        didSet {
            _titleLabel.attributedText = attributedTitle
            _titleLabel.isHidden = (attributedTitle?.length ?? 0) == 0
            accessibilityLabel = attributedTitle?.string
            setNeedsLayout()
            _appearanceDidSet(.refreshControlTitle, \UIRefreshControl.attributedTitle)
        }
    }

    /// The tint the app set on the control itself. Without one the spinner is gray, as on iOS, rather
    /// than the inherited tint.
    private var _ownTintColor: UIColor?

    open override var tintColor: UIColor! {
        get { super.tintColor }
        set {
            _ownTintColor = newValue
            super.tintColor = newValue
        }
    }

    open override func tintColorDidChange() {
        super.tintColorDidChange()
        _spinner.color = _ownTintColor
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.theme != traitCollection.theme {
            _titleLabel.font = .preferredFont(forTextStyle: .footnote, compatibleWith: traitCollection)
            if _extraTopInset > 0 { _setExtraInset(_style.height) }
            _layoutInScrollView()
        }
        setNeedsLayout()
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
    }

    /// Starts refreshing (the app's own refresh, not a pull): the spinner turns, and the scroll view keeps
    /// room for it above the content.
    open func beginRefreshing() {
        guard !_isRefreshing else { return }
        _isRefreshing = true
        _spinner.progress = 1
        _spinner.updateStyle(_style)
        _spinner.isSpinning = true
        _setExtraInset(_style.height)
        _layoutInScrollView()
    }

    /// Ends refreshing: the spinner stops and the content slides back up.
    open func endRefreshing() {
        guard _isRefreshing else { return }
        _isRefreshing = false
        _armedDuringDrag = false
        _spinner.isSpinning = false
        guard let sv = _scrollView else { _extraTopInset = 0; return }
        let base = sv.adjustedContentInset.top - _extraTopInset
        // Scroll back (animated) while the room is still there, then take the room away.
        if sv.contentOffset.y < -base, !sv.isDragging {
            sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: -base), animated: true)
        }
        _setExtraInset(0)
        _layoutInScrollView()
    }

    private func _setExtraInset(_ inset: CGFloat) {
        guard inset != _extraTopInset else { return }
        _extraTopInset = inset
        _scrollView?._updateAdjustedContentInset()
    }

    // MARK: Scroll view

    func _attach(to scrollView: UIScrollView) {
        _scrollView = scrollView
        _spinner.color = _ownTintColor
        _layoutInScrollView()
    }

    func _detach() {
        _extraTopInset = 0
        _scrollView = nil
        removeFromSuperview()
    }

    /// How far the content is pulled below its resting top.
    private var _pull: CGFloat {
        guard let sv = _scrollView else { return 0 }
        let base = sv.adjustedContentInset.top - _extraTopInset
        return max(0, -(sv.contentOffset.y + base))
    }

    func _scrollViewDidScroll() {
        guard let sv = _scrollView else { return }
        let pull = _pull
        if !_isRefreshing {
            let threshold = _style.threshold
            _spinner.progress = min(1, pull / threshold)
            // Pulled far enough while dragging: refreshing starts.
            if sv.isDragging, !_firedThisDrag, pull >= threshold, isEnabled {
                _isRefreshing = true
                _firedThisDrag = true
                _armedDuringDrag = true
                _spinner.isSpinning = true
                sendActions(for: .valueChanged)
            }
        }
        _layoutInScrollView()
    }

    /// The finger lifted: a refresh begun by this pull now keeps its room above the content.
    func _scrollViewWillEndDragging() {
        _firedThisDrag = false
        guard _armedDuringDrag else { return }
        _armedDuringDrag = false
        if _isRefreshing { _setExtraInset(_style.height) }
    }

    /// Fills the gap above the content (at least the control's height), the spinner centered in it.
    private func _layoutInScrollView() {
        guard let sv = _scrollView else { return }
        let height = max(_pull, _style.height)
        let frame = CGRect(x: 0, y: -height, width: sv.bounds.width, height: height)
        if self.frame != frame { self.frame = frame }
        alpha = _isRefreshing || _pull > 0 ? 1 : 0
        setNeedsLayout()
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds
        let style = _style, size = max(style.spinnerSize, style.containerSize)
        _spinner.updateStyle(style)
        let titleHeight: CGFloat = _titleLabel.isHidden ? 0 : ceil(_titleLabel.sizeThatFits(CGSize(width: b.width, height: 100)).height)
        let block = size + (titleHeight > 0 ? 6 + titleHeight : 0)
        // In the last `_height` points above the content.
        let top = b.height - _style.height + (_style.height - block) / 2
        let box = CGRect(x: (b.width - size) / 2, y: top, width: size, height: size)
        // Room around the ring for the arrow's head.
        let inset = style.spinner == .ring ? 0 : (size - style.spinnerSize) / 2
        _spinner.frame = box.insetBy(dx: inset, dy: inset)
        if style.containerSize > 0 {
            let container = _container ?? {
                let container = UIView()
                container.isUserInteractionEnabled = false
                insertSubview(container, at: 0)
                _container = container
                return container
            }()
            container.frame = box
            container.layer.cornerRadius = size / 2
            container.backgroundColor = style.container.resolved(with: traitCollection)
            style.containerShadow.apply(to: container.layer)
        } else {
            _container?.removeFromSuperview()
            _container = nil
        }
        _titleLabel.frame = CGRect(x: 16, y: top + size + 6, width: max(0, b.width - 32), height: titleHeight)
    }

    // MARK: @generated stubs begin UIRefreshControl
    // MARK: @generated stubs end
}

/// The refresh control's spinner: eight spokes that appear one by one as the content is pulled, then turn. Or Material's
/// arrow, which grows around a circle and then becomes the indeterminate ring.
@MainActor final class _UIRefreshSpinnerView: UIView {
    private var style = UITheme.current._control(\.refreshControl)
    private(set) var _ring: _IndeterminateRing?
    var color: UIColor? { didSet { setNeedsDisplay(); updateRing() } }

    func updateStyle(_ style: UITheme.Controls.RefreshControl) {
        if style != self.style {
            self.style = style
            setNeedsDisplay()
            spin()
        }
        updateRing()
    }

    private func updateRing() {
        _ring?.color = resolvedColor
        // Material's arrow is faint until the pull is enough to refresh.
        let opacity: CGFloat = style.spinner == .ring && !isSpinning && progress < 1 ? 0.3 : 1
        if alpha != opacity { alpha = opacity }
    }
    private var resolvedColor: UIColor { color?.resolvedColor(with: traitCollection) ?? style.color.resolved(with: traitCollection) }

    override func layoutSubviews() {
        super.layoutSubviews()
        let inset = (bounds.width - style.spinnerSize) / 2
        _ring?.frame = bounds.insetBy(dx: inset, dy: inset)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        setNeedsDisplay()
        updateRing()
    }

    var progress: CGFloat = 0 {
        didSet {
            if style.spinner == .ring {
                if progress != oldValue { setNeedsDisplay(); updateRing() }
                return
            }
            let steps = Int((progress * 8).rounded(.up))
            if steps != Int((oldValue * 8).rounded(.up)) { setNeedsDisplay() }
        }
    }
    var isSpinning = false {
        didSet {
            guard isSpinning != oldValue else { return }
            spin()
            setNeedsDisplay()
        }
    }

    private func spin() {
        layer.removeAnimation(forKey: "spin")
        _ring?.removeFromSuperview()
        _ring = nil
        guard isSpinning else { return updateRing() }
        if style.spinner == .ring {
            let ring = _IndeterminateRing()
            ring.stroke = style.stroke
            ring.isSpinning = true
            addSubview(ring)
            _ring = ring
            setNeedsLayout()
            updateRing()
        } else {
            let spin = CABasicAnimation(keyPath: "transform.rotation")
            spin.fromValue = 0
            spin.toValue = 2 * CGFloat.pi
            spin.duration = 1
            spin.repeatCount = .infinity
            layer.add(spin, forKey: "spin")
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) isn't supported") }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let c = CGPoint(x: bounds.midX, y: bounds.midY)
        if style.spinner == .ring {
            if !isSpinning { drawArrow(in: ctx, center: c) }
            return
        }
        let outer = min(bounds.width, bounds.height) / 2, inner = outer * 0.45
        let shown = isSpinning ? 8 : Int((progress * 8).rounded(.up))
        let base = resolvedColor
        ctx.setLineCap(.round)
        ctx.setLineWidth(max(2, outer * 0.2))
        for i in 0..<shown {
            // From the top, clockwise; while spinning the spokes fade around the circle.
            let angle = -CGFloat.pi / 2 + CGFloat(i) * .pi / 4
            let alpha: CGFloat = isSpinning ? 1 - CGFloat(i) / 8 * 0.75 : 0.8
            ctx.setStrokeColor(base.withAlphaComponent(alpha).cgColor)
            ctx.move(to: CGPoint(x: c.x + cos(angle) * inner, y: c.y + sin(angle) * inner))
            ctx.addLine(to: CGPoint(x: c.x + cos(angle) * outer, y: c.y + sin(angle) * outer))
            ctx.strokePath()
        }
    }

    /// The arrow in PullToRefresh.kt (ArrowValues, drawCircularIndicator and drawArrow), which starts to show at 40% of
    /// the pull.
    private func drawArrow(in ctx: CGContext, center: CGPoint) {
        let shown = max(min(1, progress) - 0.4, 0) * 5 / 3
        guard shown > 0 else { return }
        let start = (-0.25 + 0.4 * shown) * .pi, end = start + shown * 0.8 * 2 * .pi
        let radius = style.spinnerSize / 2 - style.stroke + style.stroke / 2
        ctx.setStrokeColor(resolvedColor.cgColor)
        ctx.setLineWidth(style.stroke)
        ctx.setLineCap(.butt)
        ctx.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: false)
        ctx.strokePath()
        // The head, 10 points wide and 5 long at full size, on the arc's end and turned with it.
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: end - style.stroke * .pi / 180)
        let y = -style.stroke
        ctx.move(to: CGPoint(x: radius - 5 * shown, y: y))
        ctx.addLine(to: CGPoint(x: radius, y: y + 5 * shown))
        ctx.addLine(to: CGPoint(x: radius + 5 * shown, y: y))
        ctx.strokePath()
    }
}
