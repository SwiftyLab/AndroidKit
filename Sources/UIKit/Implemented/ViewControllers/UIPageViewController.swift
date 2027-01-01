import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import UIKitPlatform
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

/// Pages through view controllers its data source provides, by swiping or in code. Pages slide in a paging
/// scroll view, `interPageSpacing` apart; `.pageCurl` slides too (there's no curl), and also turns pages with
/// taps near the edges. With a data source that gives a presentation count and index, a horizontal scrolling
/// page view controller shows page dots under its pages, as on iOS.
@preconcurrency @MainActor open class UIPageViewController: UIViewController {
    private var _transitionStyle: UIPageViewController.TransitionStyle = .pageCurl
    private var _navigationOrientation: UIPageViewController.NavigationOrientation = .horizontal
    private var _interPageSpacing: CGFloat = 0
    private var _spineOption: UIPageViewController.SpineLocation?

    public init(transitionStyle style: UIPageViewController.TransitionStyle, navigationOrientation: UIPageViewController.NavigationOrientation,
                options: [UIPageViewController.OptionsKey: Any]? = nil) {
        _transitionStyle = style
        _navigationOrientation = navigationOrientation
        super.init(nibName: nil, bundle: nil)
        if let spacing = options?[.interPageSpacing] {
            _interPageSpacing = (spacing as? CGFloat) ?? (spacing as? Double).map { CGFloat($0) } ?? (spacing as? Int).map { CGFloat($0) }
                ?? (spacing as? NSNumber).map { CGFloat($0.doubleValue) } ?? 0
        }
        if let spine = options?[.spineLocation] {
            let raw = (spine as? Int) ?? (spine as? NSNumber)?.intValue ?? (spine as? UIPageViewController.SpineLocation)?.rawValue
            _spineOption = raw.flatMap { UIPageViewController.SpineLocation(rawValue: $0) }
        }
        _pageSetup()
    }

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        _pageSetup()
    }

    /// From a storyboard, with the scene's transition style, navigation orientation and spine location (a
    /// page curl, horizontal, when it has none).
    public required init?(coder: NSCoder) {
        if let style: UIPageViewController.TransitionStyle = coder._interfaceBuilderValue("transitionStyle") { _transitionStyle = style }
        if let orientation: UIPageViewController.NavigationOrientation = coder._interfaceBuilderValue("navigationOrientation") {
            _navigationOrientation = orientation
        }
        _spineOption = coder._interfaceBuilderValue("spineLocation")
        super.init(coder: coder)
        _pageSetup()
    }

    open weak var dataSource: (any UIPageViewControllerDataSource)? {
        didSet { _neighborsLoaded = false; _updatePageDots(); viewIfLoaded?.setNeedsLayout() }
    }
    open weak var delegate: (any UIPageViewControllerDelegate)?

    open var transitionStyle: UIPageViewController.TransitionStyle { _transitionStyle }
    open var navigationOrientation: UIPageViewController.NavigationOrientation { _navigationOrientation }
    /// Ignored: pages have one side.
    open var isDoubleSided = false

    /// Where the spine is: the option, else the delegate's choice for page curls, else `.min` for page curls
    /// and `.none` for scrolling.
    open var spineLocation: UIPageViewController.SpineLocation {
        if let _spineOption { return _spineOption }
        guard _transitionStyle == .pageCurl else { return .none }
        if let delegate, let spine = _OptionalRequirement.probe({
            delegate.pageViewController(self, spineLocationFor: _interfaceOrientationForSpine)
        }) { return spine }
        return .min
    }

    private var _interfaceOrientationForSpine: UIInterfaceOrientation {
        let size = viewIfLoaded?.window?.bounds.size ?? UIScreen.main.bounds.size
        return size.width > size.height ? .landscapeRight : .portrait
    }

    /// iOS lists them only for page curls: a pan and a tap.
    open var gestureRecognizers: [UIGestureRecognizer] {
        _transitionStyle == .pageCurl ? [_scrollView.panGestureRecognizer, _tap] : []
    }

    // MARK: Pages

    private var _current: UIViewController?
    open var viewControllers: [UIViewController]? { _current.map { [$0] } }

    private let _scrollView = _PageScrollView()
    private let _scrollDelegate = _PageScrollDelegate()
    private let _dots = _PageDotsView()
    private lazy var _tap: UITapGestureRecognizer = {
        let tap = UITapGestureRecognizer { [weak self] gesture in self?._edgeTapped(gesture) }
        return tap
    }()

    /// The pages laid out in the scroll view: the one before the current page (if any), the current page, and
    /// the one after (if any).
    private var _slots: [UIViewController] = []
    private var _currentSlot = 0
    private var _neighborsLoaded = false
    /// The neighbor coming into view during a swipe or an animated turn.
    private var _pending: UIViewController?
    private var _userTurn = false
    private var _programmaticCompletion: ((Bool) -> Void)??
    private var _settling = false

    private func _pageSetup() {
        _scrollDelegate.owner = self
        _scrollView.delegate = _scrollDelegate
        _scrollView.isPagingEnabled = true
        _scrollView.showsHorizontalScrollIndicator = false
        _scrollView.showsVerticalScrollIndicator = false
        _scrollView.scrollsToTop = false
        _scrollView.contentInsetAdjustmentBehavior = .never
        _scrollView.clipsToBounds = false
        if _navigationOrientation == .horizontal { _scrollView.alwaysBounceHorizontal = true } else { _scrollView.alwaysBounceVertical = true }
    }

    open override func loadView() {
        let v = _PageContainerView(frame: UIScreen.main.bounds)
        v._controller = self
        v.clipsToBounds = true
        v.addSubview(_scrollView)
        v.addSubview(_dots)
        _dots._owner = self
        if _transitionStyle == .pageCurl { v.addGestureRecognizer(_tap) }
        view = v
        if let current = _current { _install(current) }
    }

    override var _appearanceChildren: [UIViewController] { _current.map { [$0] } ?? [] }

    open func setViewControllers(_ viewControllers: [UIViewController]?, direction: UIPageViewController.NavigationDirection,
                                 animated: Bool, completion: ((Bool) -> Void)? = nil) {
        // As on iOS, the count must be what the transition shows: two for a page curl with the spine in the middle.
        let required = _transitionStyle == .pageCurl && spineLocation == .mid ? 2 : 1
        precondition((viewControllers?.count ?? 0) == required,
                     "UIKit: the page view controller needs \(required) view controller\(required == 1 ? "" : "s") for this transition, not \(viewControllers?.count ?? 0)")
        guard let next = viewControllers?.first else { return }
        _finishMotionNow()
        guard next !== _current else {
            _neighborsLoaded = false
            _relayout()
            completion?(true)
            return
        }
        let old = _current
        let visible = _isVisible && isViewLoaded
        if animated, visible, let old, view.window != nil {
            // Slide to the new page from the side the direction says, as a page turn without the delegate.
            _userTurn = false
            _programmaticCompletion = .some(completion)
            _slots = direction == .forward ? [old, next] : [next, old]
            _currentSlot = direction == .forward ? 0 : 1
            _neighborsLoaded = true
            _relayout()
            _beginPending(next, notify: false)
            let target = _slotOrigin(direction == .forward ? 1 : 0)
            _scrollView.setContentOffset(target, animated: true)
            return
        }
        if visible {
            old?._beginAppearance(false)
            next._beginAppearance(true)
        }
        _remove(old)
        _current = next
        // The page is a child at once, as on iOS; its view joins when the page view controller's loads.
        if next.parent !== self { addChild(next) }
        if isViewLoaded { _install(next) }
        _neighborsLoaded = false
        _slots = [next]
        _currentSlot = 0
        if visible {
            old?._endAppearance()
            next._endAppearance()
        }
        _relayout()
        _updatePageDots()
        completion?(true)
    }

    // MARK: Children

    private func _install(_ vc: UIViewController) {
        if vc.parent !== self { addChild(vc) }
        if vc.view.superview !== _scrollView { _scrollView.addSubview(vc.view) }
        vc.didMove(toParent: self)
    }

    private func _remove(_ vc: UIViewController?) {
        guard let vc, vc.parent === self else { return }
        vc.willMove(toParent: nil)
        vc.viewIfLoaded?.removeFromSuperview()
        vc.removeFromParent()
    }

    // MARK: Layout

    /// The area pages fill: the view, less the strip page dots take.
    private var _pageArea: CGRect {
        guard let view = viewIfLoaded else { return .zero }
        var area = view.bounds
        if !_dots.isHidden {
            area.size.height = max(0, area.height - _PageDotsView.stripHeight - view.safeAreaInsets.bottom)
        }
        return area
    }

    /// One page plus the spacing between pages.
    private var _stride: CGFloat {
        let area = _pageArea
        return (_navigationOrientation == .horizontal ? area.width : area.height) + _interPageSpacing
    }

    /// Horizontal pages run right to left in a right-to-left layout, as on iOS: the page after is on the left.
    private var _rtl: Bool {
        _navigationOrientation == .horizontal && viewIfLoaded?.effectiveUserInterfaceLayoutDirection == .rightToLeft
    }

    private func _slotOrigin(_ slot: Int) -> CGPoint {
        guard _navigationOrientation == .horizontal else { return CGPoint(x: 0, y: CGFloat(slot) * _stride) }
        return CGPoint(x: CGFloat(_rtl ? _slots.count - 1 - slot : slot) * _stride, y: 0)
    }

    func _layoutContainer() {
        guard let view = viewIfLoaded else { return }
        let area = _pageArea
        let dotsHeight = _PageDotsView.stripHeight
        _dots.frame = CGRect(x: 0, y: view.bounds.height - view.safeAreaInsets.bottom - dotsHeight, width: view.bounds.width, height: dotsHeight)
        if _navigationOrientation == .horizontal {
            _scrollView.frame = CGRect(x: area.minX, y: area.minY, width: area.width + _interPageSpacing, height: area.height)
        } else {
            _scrollView.frame = CGRect(x: area.minX, y: area.minY, width: area.width, height: area.height + _interPageSpacing)
        }
        _relayout()
    }

    /// Fetches the neighbors at rest and places the pages, keeping the current one in view.
    private func _relayout(atRest: Bool = false) {
        guard isViewLoaded else { return }
        let moving = !atRest && (_scrollView.isDragging || _scrollView.isDecelerating || _scrollView._isMoving || _pending != nil)
        if !moving, let current = _current {
            if !_neighborsLoaded {
                let before = dataSource?.pageViewController(self, viewControllerBefore: current)
                let after = dataSource?.pageViewController(self, viewControllerAfter: current)
                _slots = [before, current, after].compactMap { $0 }
                _currentSlot = before == nil ? 0 : 1
                _neighborsLoaded = true
            }
        }
        let area = _pageArea
        let stride = _stride
        _settling = true
        defer { _settling = false }
        if _navigationOrientation == .horizontal {
            _scrollView.contentSize = CGSize(width: max(1, CGFloat(_slots.count)) * stride, height: area.height)
        } else {
            _scrollView.contentSize = CGSize(width: area.width, height: max(1, CGFloat(_slots.count)) * stride)
        }
        for (i, vc) in _slots.enumerated() {
            guard let v = vc.viewIfLoaded, v.superview === _scrollView else { continue }
            let origin = _slotOrigin(i)
            let frame = CGRect(origin: origin, size: area.size)
            if v._alUntransformedFrame != frame { v._alSetFrame(frame) }
        }
        if !moving {
            let target = _slotOrigin(_currentSlot)
            if _scrollView.contentOffset != target { _scrollView.contentOffset = target }
        }
    }

    // MARK: Turning pages

    /// The pages showing moved: neighbors coming into view join as the pending page.
    func _didScroll() {
        // Resizing the scroll view can clamp its offset before the pages have their
        // new frames. That is not a turn and must not silently install a pending page.
        guard !_settling, _userTurn || _programmaticCompletion != nil, !_slots.isEmpty, _current != nil else { return }
        let o = _navigationOrientation == .horizontal ? _scrollView.contentOffset.x : _scrollView.contentOffset.y
        let rest = _navigationOrientation == .horizontal ? _slotOrigin(_currentSlot).x : _slotOrigin(_currentSlot).y
        guard abs(o - rest) > 0.5 else { return }
        let slot = (o > rest) != _rtl ? _currentSlot + 1 : _currentSlot - 1
        guard slot >= 0, slot < _slots.count else { return }
        let neighbor = _slots[slot]
        if let pending = _pending, pending !== neighbor {
            // The swipe turned back past the current page: the other neighbor is coming now.
            _cancelPending(pending, notify: false)
        }
        if _pending == nil { _beginPending(neighbor, notify: _userTurn) }
    }

    private func _beginPending(_ vc: UIViewController, notify: Bool) {
        guard _pending == nil else { return }
        if notify { delegate?.pageViewController(self, willTransitionTo: [vc]) }
        _pending = vc
        // The appearance starts before the view joins the window, so it isn't taken for a view that simply
        // appeared (which would end it at once): viewDidAppear comes when the page settles, as on iOS.
        if vc.parent !== self { addChild(vc) }
        if _isVisible {
            _current?._beginAppearance(false)
            vc._beginAppearance(true)
        }
        _install(vc)
        _settling = true
        if let i = _slots.firstIndex(where: { $0 === vc }) {
            vc.view._alSetFrame(CGRect(origin: _slotOrigin(i), size: _pageArea.size))
        }
        _settling = false
    }

    private func _cancelPending(_ vc: UIViewController, notify: Bool) {
        if _isVisible {
            vc._beginAppearance(false)
            _current?._beginAppearance(true)
        }
        _remove(vc)
        _pending = nil
        if _isVisible {
            vc._endAppearance()
            _current?._endAppearance()
        }
    }

    /// The scroll view came to rest: the page in view is the current one.
    func _didSettle() {
        guard !_slots.isEmpty, let current = _current else { return }
        let o = _navigationOrientation == .horizontal ? _scrollView.contentOffset.x : _scrollView.contentOffset.y
        let position = max(0, min(_slots.count - 1, Int((o / max(1, _stride)).rounded())))
        let slot = _rtl ? _slots.count - 1 - position : position
        let user = _userTurn
        _userTurn = false
        let completion = _programmaticCompletion
        _programmaticCompletion = nil
        if slot != _currentSlot, let pending = _pending, _slots[slot] === pending {
            let previousSlot = _currentSlot
            _pending = nil
            _remove(current)
            _current = pending
            _currentSlot = slot
            if _isVisible {
                current._endAppearance()
                pending._endAppearance()
            }
            _neighborsLoaded = false
            _relayout(atRest: true)
            // iOS asks the data source for the index only after `setViewControllers`; a swipe moves the dots
            // itself (apps often update their index in didFinishAnimating, which comes after this).
            if user, !_dots.isHidden {
                _dots.currentPage = max(0, min(_dots.numberOfPages - 1, _dots.currentPage + (slot > previousSlot ? 1 : -1)))
            } else {
                _updatePageDots()
            }
            if user { delegate?.pageViewController(self, didFinishAnimating: true, previousViewControllers: [current], transitionCompleted: true) }
            completion??(true)
            if _isVisible { UIAccessibility.post(notification: .pageScrolled, argument: _dots.accessibilityValue) }
        } else {
            if let pending = _pending {
                _cancelPending(pending, notify: user)
                if user { delegate?.pageViewController(self, didFinishAnimating: true, previousViewControllers: [current], transitionCompleted: false) }
            }
            if completion != nil {
                // An animated `setViewControllers` that didn't land: show the new page anyway.
                _neighborsLoaded = false
            }
            _relayout(atRest: true)
            completion??(false)
        }
    }

    /// Ends a swipe or turn under way at once, keeping the current page.
    private func _finishMotionNow() {
        guard _pending != nil || _scrollView._isMoving else { return }
        _scrollView.stopScrollingAndZooming()
        if let pending = _pending {
            // A programmatic turn under way lands on its page.
            if case .some = _programmaticCompletion, let i = _slots.firstIndex(where: { $0 === pending }) {
                _settling = true
                _scrollView.contentOffset = _slotOrigin(i)
                _settling = false
            }
            _didSettle()
        }
    }

    /// Turns a page as a user would (taps near the edge of a page curl, the page dots' adjustable actions).
    func _turnPage(forward: Bool) {
        guard _pending == nil, !_scrollView.isDragging, let current = _current else { return }
        if !_neighborsLoaded { _relayout() }
        guard let i = _slots.firstIndex(where: { $0 === current }) else { return }
        let slot = forward ? i + 1 : i - 1
        guard slot >= 0, slot < _slots.count else { return }
        _userTurn = true
        _beginPending(_slots[slot], notify: true)
        _scrollView.setContentOffset(_slotOrigin(slot), animated: true)
    }

    private func _edgeTapped(_ gesture: UIGestureRecognizer) {
        guard gesture.state == .ended, let view = viewIfLoaded else { return }
        let p = gesture.location(in: view)
        let (position, length) = _navigationOrientation == .horizontal ? (p.x, view.bounds.width) : (p.y, view.bounds.height)
        if position < length * 0.2 { _turnPage(forward: _rtl) } else if position > length * 0.8 { _turnPage(forward: !_rtl) }
    }

    fileprivate func _willBeginDragging() {
        _userTurn = true
        if !_neighborsLoaded { _relayout() }
    }

    // MARK: Page dots

    private func _updatePageDots() {
        guard _transitionStyle == .scroll, _navigationOrientation == .horizontal, let dataSource,
              let count = _OptionalRequirement.probe({ dataSource.presentationCount(for: self) }),
              let index = _OptionalRequirement.probe({ dataSource.presentationIndex(for: self) }) else {
            if !_dots.isHidden { _dots.isHidden = true; viewIfLoaded?.setNeedsLayout() }
            return
        }
        let wasHidden = _dots.isHidden
        _dots.isHidden = count <= 0
        _dots.numberOfPages = count
        _dots.currentPage = index
        if wasHidden != _dots.isHidden { viewIfLoaded?.setNeedsLayout() }
    }

    // MARK: @generated stubs begin UIPageViewController
    // MARK: @generated stubs end
}

/// The page view controller's view: lays out the scroll view and page dots.
final class _PageContainerView: UIView {
    weak var _controller: UIPageViewController?
    override func layoutSubviews() {
        super.layoutSubviews()
        _controller?._layoutContainer()
    }
}

/// The scroll view pages slide in.
final class _PageScrollView: UIScrollView {}

@MainActor final class _PageScrollDelegate: NSObject, UIScrollViewDelegate {
    weak var owner: UIPageViewController?
    func scrollViewDidScroll(_ scrollView: UIScrollView) { owner?._didScroll() }
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { owner?._willBeginDragging() }
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { owner?._didSettle() }
    }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { owner?._didSettle() }
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { owner?._didSettle() }
}

/// The page dots a scrolling page view controller shows: iOS's page control, 7 point dots 9 points apart.
@MainActor final class _PageDotsView: UIView {
    static let stripHeight: CGFloat = 37
    weak var _owner: UIPageViewController?

    var numberOfPages = 0 { didSet { if numberOfPages != oldValue { _rebuild() } } }
    var currentPage = 0 { didSet { _recolor() } }
    private var dots: [UIView] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        isHidden = true
        isAccessibilityElement = true
        accessibilityTraits = .adjustable
        // As with iOS's page control: a tap on the trailing half turns to the next page, on the leading half
        // to the one before.
        addGestureRecognizer(UITapGestureRecognizer { [weak self] gesture in
            guard let self, gesture.state == .ended else { return }
            let trailing = (gesture.location(in: self).x > self.bounds.midX) != self._rtl
            self._owner?._turnPage(forward: trailing)
        })
    }

    private var _rtl: Bool { (superview ?? self).effectiveUserInterfaceLayoutDirection == .rightToLeft }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    private func _rebuild() {
        for d in dots { d.removeFromSuperview() }
        dots = (0..<max(0, numberOfPages)).map { _ in
            let d = UIView()
            d.isUserInteractionEnabled = false
            d.layer.cornerRadius = 3.5
            addSubview(d)
            return d
        }
        _recolor()
        setNeedsLayout()
    }

    private func _recolor() {
        for (i, d) in dots.enumerated() {
            d.backgroundColor = i == currentPage ? UIColor.label : UIColor.label.withAlphaComponent(0.3)
        }
        accessibilityValue = numberOfPages > 0 ? "Page \(currentPage + 1) of \(numberOfPages)" : nil
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _recolor()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size: CGFloat = 7, gap: CGFloat = 9
        let total = CGFloat(dots.count) * size + CGFloat(max(0, dots.count - 1)) * gap
        var x = (bounds.width - total) / 2
        // The first page's dot leads: it's on the right in a right-to-left layout.
        for d in _rtl ? dots.reversed() : dots {
            d.frame = CGRect(x: x, y: (bounds.height - size) / 2, width: size, height: size)
            x += size + gap
        }
    }

    override func accessibilityIncrement() { _owner?._turnPage(forward: true) }
    override func accessibilityDecrement() { _owner?._turnPage(forward: false) }
}
