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

/// iOS's progress bar: a 4-point track (rounded for `.default`, square for `.bar`) filled with the tint color
/// up to `progress`. `progressImage` and `trackImage` replace the drawn bars. `observedProgress` is a
/// `Foundation.Progress` the view follows: Foundation here has no key-value observing, so the view reads its
/// `fractionCompleted` ten times a second while it's in a window.
@MainActor open class UIProgressView: UIView {
    private static let _height: CGFloat = 4

    private var _progress: Float = 0
    private let _track = UIImageView()
    private let _bar = UIImageView()
    private var _pollGeneration = 0

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _setUp()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _setUp()
    }

    public convenience init(progressViewStyle style: UIProgressView.Style) {
        self.init(frame: CGRect(x: 0, y: 0, width: 150, height: UIProgressView._height))
        progressViewStyle = style
    }

    private func _setUp() {
        _track.isUserInteractionEnabled = false
        _bar.isUserInteractionEnabled = false
        _track.clipsToBounds = true
        _bar.clipsToBounds = true
        addSubview(_track)
        addSubview(_bar)
        _bar.isHidden = true
        _updateAppearance()
    }

    // MARK: Progress

    open var progress: Float {
        get { _progress }
        set { setProgress(newValue, animated: false) }
    }

    open func setProgress(_ progress: Float, animated: Bool) {
        let value = min(max(progress.isNaN ? 0 : progress, 0), 1)
        guard value != _progress else { return }
        _progress = value
        _AccessibilityTree.setNeedsUpdate()
        if animated && window != nil {
            _bar.isHidden = false
            UIView.animate(withDuration: 0.25, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction], animations: { self._layoutParts() },
                           completion: { _ in self._bar.isHidden = self._progress <= 0 })
        } else {
            UIView.performWithoutAnimation { _layoutParts() }
            _bar.isHidden = _progress <= 0
        }
    }

    open var observedProgress: Progress? {
        didSet {
            _syncObservedProgress(animated: false)
            _startPollingIfNeeded()
        }
    }

    private func _syncObservedProgress(animated: Bool) {
        guard let observed = observedProgress else { return }
        setProgress(Float(observed.fractionCompleted), animated: animated)
    }

    private func _startPollingIfNeeded() {
        _pollGeneration += 1
        guard observedProgress != nil, window != nil else { return }
        _schedulePoll(generation: _pollGeneration)
    }

    /// One poll a tenth of a second from now, then the next, until the progress, the window or the view goes
    /// (the pending poll holds the view weakly).
    private func _schedulePoll(generation: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self._pollGeneration == generation, self.observedProgress != nil, self.window != nil else { return }
                self._syncObservedProgress(animated: true)
                self._schedulePoll(generation: generation)
            }
        }
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        _updateAppearance()
        _syncObservedProgress(animated: false)
        _startPollingIfNeeded()
    }

    // MARK: Appearance

    open var progressViewStyle: UIProgressView.Style = .default { didSet { _updateAppearance() } }
    open var progressTintColor: UIColor? { didSet { _updateAppearance(); _appearanceDidSet(.progressTint, \UIProgressView.progressTintColor) } }
    open var trackTintColor: UIColor? { didSet { _updateAppearance(); _appearanceDidSet(.progressTrackTint, \UIProgressView.trackTintColor) } }
    open var progressImage: UIImage? { didSet { _updateAppearance(); _appearanceDidSet(.progressImage, \UIProgressView.progressImage) } }
    open var trackImage: UIImage? { didSet { _updateAppearance(); _appearanceDidSet(.progressTrackImage, \UIProgressView.trackImage) } }

    open override func tintColorDidChange() {
        super.tintColorDidChange()
        _updateAppearance()
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _updateAppearance()
    }

    private func _updateAppearance() {
        let traits = traitCollection
        let rounded = progressViewStyle == .default
        let radius = rounded ? UIProgressView._height / 2 : 0
        let tint: UIColor = tintAdjustmentMode == .dimmed ? .systemGray : (tintColor ?? .systemBlue)
        if let trackImage {
            _track.image = trackImage
            _track.backgroundColor = nil
        } else {
            _track.image = nil
            _track.backgroundColor = (trackTintColor ?? .systemFill).resolvedColor(with: traits)
        }
        if let progressImage {
            _bar.image = progressImage
            _bar.backgroundColor = nil
        } else {
            _bar.image = nil
            _bar.backgroundColor = (progressTintColor ?? tint).resolvedColor(with: traits)
        }
        _track.layer.cornerRadius = trackImage == nil ? radius : 0
        _bar.layer.cornerRadius = progressImage == nil ? radius : 0
        setNeedsLayout()
    }

    // MARK: Layout

    private func _layoutParts() {
        _track.frame = bounds
        let width = bounds.width * CGFloat(_progress)
        let x = effectiveUserInterfaceLayoutDirection == .rightToLeft ? bounds.maxX - width : bounds.minX
        _bar.frame = CGRect(x: x, y: bounds.minY, width: width, height: bounds.height)
        // An empty bar is hidden (elsewhere, once it has shrunk): its rounded ends would still show a sliver.
        if _progress > 0 { _bar.isHidden = false }
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        _layoutParts()
    }

    open override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: max(UIProgressView._height, progressImage?.size.height ?? 0, trackImage?.size.height ?? 0))
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        CGSize(width: size.width > 0 ? size.width : bounds.width, height: intrinsicContentSize.height)
    }

    // MARK: Accessibility

    open override var isAccessibilityElement: Bool {
        get { _ax("isElement") ?? true }
        set { super.isAccessibilityElement = newValue }
    }

    /// The progress as a percentage, as VoiceOver reads it.
    open override var accessibilityValue: String? {
        get { _ax("value") ?? "\(Int((_progress * 100).rounded()))%" }
        set { super.accessibilityValue = newValue }
    }

    open override var accessibilityTraits: UIAccessibilityTraits {
        get { _ax("traits") ?? .updatesFrequently }
        set { super.accessibilityTraits = newValue }
    }

    // MARK: @generated stubs begin UIProgressView
    // MARK: @generated stubs end
}
