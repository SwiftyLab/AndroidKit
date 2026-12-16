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
/// down draws its spinner's spokes one by one; past the threshold it starts refreshing, sends
/// `.valueChanged` and holds the content below the spinning indicator until `endRefreshing()`.
@MainActor open class UIRefreshControl: UIControl {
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

    let _spinner = _UIRefreshSpinnerView()
    private let _titleLabel = UILabel()
    private weak var _scrollView: UIScrollView?
    private var _isRefreshing = false
    /// The height the control takes above the content while refreshing.
    static let _height: CGFloat = 60
    /// How far the content must be pulled to start refreshing.
    static let _threshold: CGFloat = 96
    /// Space added above the content while refreshing (after the finger lifts).
    private(set) var _extraTopInset: CGFloat = 0
    /// Refreshing began during the current drag: the inset is added when the drag ends.
    private var _armedDuringDrag = false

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

    /// Starts refreshing (the app's own refresh, not a pull): the spinner turns, and the scroll view keeps
    /// room for it above the content.
    open func beginRefreshing() {
        guard !_isRefreshing else { return }
        _isRefreshing = true
        _spinner.progress = 1
        _spinner.isSpinning = true
        _setExtraInset(Self._height)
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
            _spinner.progress = min(1, pull / Self._threshold)
            // Pulled far enough while dragging: refreshing starts.
            if sv.isDragging, pull >= Self._threshold, isEnabled {
                _isRefreshing = true
                _armedDuringDrag = true
                _spinner.isSpinning = true
                sendActions(for: .valueChanged)
            }
        }
        _layoutInScrollView()
    }

    /// The finger lifted: a refresh begun by this pull now keeps its room above the content.
    func _scrollViewWillEndDragging() {
        guard _armedDuringDrag else { return }
        _armedDuringDrag = false
        if _isRefreshing { _setExtraInset(Self._height) }
    }

    /// Fills the gap above the content (at least the control's height), the spinner centered in it.
    private func _layoutInScrollView() {
        guard let sv = _scrollView else { return }
        let height = max(_pull, Self._height)
        let frame = CGRect(x: 0, y: -height, width: sv.bounds.width, height: height)
        if self.frame != frame { self.frame = frame }
        alpha = _isRefreshing || _pull > 0 ? 1 : 0
        setNeedsLayout()
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds
        let size: CGFloat = 28
        let titleHeight: CGFloat = _titleLabel.isHidden ? 0 : ceil(_titleLabel.sizeThatFits(CGSize(width: b.width, height: 100)).height)
        let block = size + (titleHeight > 0 ? 6 + titleHeight : 0)
        // In the last `_height` points above the content.
        let top = b.height - Self._height + (Self._height - block) / 2
        _spinner.frame = CGRect(x: (b.width - size) / 2, y: top, width: size, height: size)
        _titleLabel.frame = CGRect(x: 16, y: top + size + 6, width: max(0, b.width - 32), height: titleHeight)
    }

    // MARK: @generated stubs begin UIRefreshControl
    // MARK: @generated stubs end
}

/// The refresh control's spinner: eight spokes that appear one by one as the content is pulled, then turn.
@MainActor final class _UIRefreshSpinnerView: UIView {
    var color: UIColor? { didSet { setNeedsDisplay() } }
    var progress: CGFloat = 0 {
        didSet {
            let steps = Int((progress * 8).rounded(.up))
            if steps != Int((oldValue * 8).rounded(.up)) { setNeedsDisplay() }
        }
    }
    var isSpinning = false {
        didSet {
            guard isSpinning != oldValue else { return }
            if isSpinning {
                let spin = CABasicAnimation(keyPath: "transform.rotation")
                spin.fromValue = 0
                spin.toValue = 2 * CGFloat.pi
                spin.duration = 1
                spin.repeatCount = .infinity
                layer.add(spin, forKey: "spin")
            } else {
                layer.removeAnimation(forKey: "spin")
            }
            setNeedsDisplay()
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
        let outer = min(bounds.width, bounds.height) / 2, inner = outer * 0.45
        let shown = isSpinning ? 8 : Int((progress * 8).rounded(.up))
        let base = (color ?? .secondaryLabel).resolvedColor(with: traitCollection)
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
}
