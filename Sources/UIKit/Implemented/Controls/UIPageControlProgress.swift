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

// MARK: - UIPageControlProgress

/// How far through its page the current page is, drawn in a page control's current indicator, which
/// stretches into a capsule that fills from its leading end.
open class UIPageControlProgress: NSObject {
    weak var _pageControl: UIPageControl?
    private var _progress: Float = 0
    /// The page the progress belongs to; a new page starts from the delegate's initial progress.
    var _page: Int?

    open weak var delegate: (any UIPageControlProgressDelegate)?

    /// From 0 to 1.
    open var currentProgress: Float {
        get { _progress }
        set {
            let wasVisible = isProgressVisible
            _progress = min(1, max(0, newValue))
            _changed(wasVisible: wasVisible)
        }
    }

    /// Whether the indicator shows the progress. Always for this class; a timer progress shows it while it
    /// runs or has started.
    open var isProgressVisible: Bool { true }

    func _changed(wasVisible: Bool) {
        if wasVisible != isProgressVisible { delegate?.pageControlProgressVisibilityDidChange(self) }
        if let pc = _pageControl { MainActor.assumeIsolated { pc.setNeedsLayout() } }
    }

    /// The page control's page changed (or the progress was just attached): start the page's progress.
    func _sync(page: Int) {
        guard page != _page else { return }
        _page = page
        let initial = delegate.flatMap { d in _OptionalRequirement.probe { d.pageControlProgress(self, initialProgressForPage: page) } } ?? 0
        _pageDidChange(initialProgress: initial)
    }

    func _pageDidChange(initialProgress: Float) { currentProgress = initialProgress }
}

// MARK: - UIPageControlTimerProgress

/// A progress that fills over each page's duration, then moves the page control to the next page (back
/// to the first after the last with `resetsToInitialPageAfterEnd`), sending `.valueChanged`.
open class UIPageControlTimerProgress: UIPageControlProgress {
    open var preferredDuration: TimeInterval
    open var resetsToInitialPageAfterEnd = true
    private var _durations: [Int: TimeInterval] = [:]
    private var _running = false
    /// Bumped to stop a scheduled tick.
    private var _generation = 0
    private var _lastTick: Date?

    /// How often the progress updates.
    static var _tickInterval: TimeInterval = 1.0 / 30

    public init(preferredDuration: TimeInterval) {
        self.preferredDuration = preferredDuration
        super.init()
    }

    public override init() {
        preferredDuration = 5
        super.init()
    }

    open var isRunning: Bool { _running }

    open override var isProgressVisible: Bool { _running || currentProgress > 0 }

    @discardableResult open func duration(forPage page: Int) -> TimeInterval { _durations[page] ?? preferredDuration }

    open func setDuration(_ duration: TimeInterval, forPage page: Int) { _durations[page] = duration }

    open func resumeTimer() {
        guard !_running else { return }
        let wasVisible = isProgressVisible
        _running = true
        _lastTick = Date()
        _generation += 1
        _changed(wasVisible: wasVisible)
        _schedule(_generation)
    }

    open func pauseTimer() {
        guard _running else { return }
        let wasVisible = isProgressVisible
        _running = false
        _generation += 1
        _lastTick = nil
        _changed(wasVisible: wasVisible)
    }

    private func _schedule(_ generation: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + Self._tickInterval) { [weak self] in
            guard let self, self._running, self._generation == generation else { return }
            MainActor.assumeIsolated { self._tick() }
            if self._running, self._generation == generation { self._schedule(generation) }
        }
    }

    /// Advances the progress by the time since the last tick, turning the page when it fills.
    @MainActor func _tick() {
        let now = Date()
        let elapsed = now.timeIntervalSince(_lastTick ?? now)
        _lastTick = now
        let page = _pageControl?.currentPage ?? _page ?? 0
        let duration = max(0.01, duration(forPage: page))
        let next = currentProgress + Float(elapsed / duration)
        guard next >= 1 else {
            currentProgress = next
            (delegate as? any UIPageControlTimerProgressDelegate)?.pageControlTimerProgressDidChange(self)
            return
        }
        currentProgress = 1
        (delegate as? any UIPageControlTimerProgressDelegate)?.pageControlTimerProgressDidChange(self)
        _advance(from: page)
    }

    @MainActor private func _advance(from page: Int) {
        let count = _pageControl?.numberOfPages ?? 0
        var target = page + 1
        if target >= count {
            guard resetsToInitialPageAfterEnd, count > 0 else { pauseTimer(); return }
            target = 0
        }
        if let d = delegate as? any UIPageControlTimerProgressDelegate,
           _OptionalRequirement.probe({ d.pageControlTimerProgress(self, shouldAdvanceToPage: target) }) == false {
            pauseTimer()
            return
        }
        if let pc = _pageControl {
            pc._timerAdvance(to: target)
        } else {
            _sync(page: target)
        }
    }

    // MARK: @generated stubs begin UIPageControlTimerProgress
    // MARK: @generated stubs end
}

// MARK: - Drawing

/// The fill inside the current indicator.
final class _UIPageControlProgressFill: UIView {}

extension UIPageControl {
    /// How much longer the current indicator grows to show progress.
    static let _progressStretch: CGFloat = 16

    func _progressChanged(from old: UIPageControlProgress?) {
        if let old, old !== progress {
            old._pageControl = nil
            old._page = nil
        }
        progress?._pageControl = self
        progress?._sync(page: currentPage)
        setNeedsLayout()
    }

    /// The timer moved to another page: it changes as a user's tap would.
    func _timerAdvance(to page: Int) {
        guard page != currentPage else { return }
        currentPage = page
        _sendValueChanged()
    }

    /// Stretches the current dot into a capsule (moving the others aside) and fills it to the progress.
    func _layoutProgress(dots: [UIImageView], current: Int) {
        let fill = dots.lazy.flatMap(\.subviews).compactMap { $0 as? _UIPageControlProgressFill }
        guard let progress, progress.isProgressVisible, dots.indices.contains(current), dots[current].image == nil else {
            // The progress went away: the dot it filled gets its own color back.
            for f in fill {
                if let dot = f.superview as? UIImageView, dot.image == nil {
                    let isCurrent = dots.indices.contains(current) && dots[current] === dot
                    dot.backgroundColor = (isCurrent ? currentPageIndicatorTintColor ?? .label : pageIndicatorTintColor ?? .tertiaryLabel)
                        .resolvedColor(with: traitCollection)
                }
                f.removeFromSuperview()
            }
            return
        }
        let vertical = direction == .topToBottom || direction == .bottomToTop
        let stretch = Self._progressStretch
        let reversed: Bool = {
            switch direction {
            case .rightToLeft, .bottomToTop: return true
            case .natural: return effectiveUserInterfaceLayoutDirection == .rightToLeft
            default: return false
            }
        }()
        for (i, dot) in dots.enumerated() where i != current {
            let shift = (i < current) != reversed ? -stretch / 2 : stretch / 2
            dot.frame = vertical ? dot.frame.offsetBy(dx: 0, dy: shift) : dot.frame.offsetBy(dx: shift, dy: 0)
        }
        let dot = dots[current]
        var frame = dot.frame
        if vertical { frame = frame.insetBy(dx: 0, dy: -stretch / 2) } else { frame = frame.insetBy(dx: -stretch / 2, dy: 0) }
        dot.frame = frame
        dot.clipsToBounds = true
        let traits = traitCollection
        let filled = (currentPageIndicatorTintColor ?? .label).resolvedColor(with: traits)
        dot.backgroundColor = (pageIndicatorTintColor ?? .tertiaryLabel).resolvedColor(with: traits)
        let f = fill.first ?? {
            let f = _UIPageControlProgressFill()
            f.isUserInteractionEnabled = false
            dot.addSubview(f)
            return f
        }()
        if f.superview !== dot { dot.addSubview(f) }
        for other in fill where other !== f { other.removeFromSuperview() }
        f.backgroundColor = filled
        let amount = CGFloat(progress.currentProgress)
        let b = dot.bounds
        if vertical {
            let h = b.height * amount
            f.frame = CGRect(x: 0, y: reversed ? b.height - h : 0, width: b.width, height: h)
        } else {
            let w = b.width * amount
            f.frame = CGRect(x: reversed ? b.width - w : 0, y: 0, width: w, height: b.height)
        }
    }
}
