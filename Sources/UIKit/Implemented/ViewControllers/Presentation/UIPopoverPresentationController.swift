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

/// A popover: a rounded bubble with an arrow pointing at its source (`sourceView` and `sourceRect`,
/// `barButtonItem` or `sourceItem`), placed below, above, beside it as there's room. In compact widths it
/// adapts to a sheet (`adaptiveSheetPresentationController`), unless the delegate's
/// `adaptivePresentationStyle(for:traitCollection:)` returns `.none`. A tap outside dismisses it, if the
/// delegate agrees; touches on `passthroughViews` go to them instead. In themes without arrows
/// (`UITheme.Controls.Popover.showsArrow`) the bubble is beside its source in the same places, and `arrowDirection` still
/// says where.
@preconcurrency @MainActor open class UIPopoverPresentationController: UIPresentationController {
    override var _isElevated: Bool { true }

    open var sourceView: UIView? { didSet { _setNeedsLayout() } }
    /// The rectangle in `sourceView` to point at; empty means the source view's bounds.
    open var sourceRect: CGRect = .zero { didSet { _setNeedsLayout() } }
    open var barButtonItem: UIBarButtonItem? { didSet { _setNeedsLayout() } }
    open var sourceItem: (any UIPopoverPresentationControllerSourceItem)? { didSet { _setNeedsLayout() } }
    open var permittedArrowDirections: UIPopoverArrowDirection = .any { didSet { _setNeedsLayout() } }
    /// The arrow's direction once laid out (`.unknown` before).
    open private(set) var arrowDirection: UIPopoverArrowDirection = .unknown
    open var passthroughViews: [UIView]?
    open var backgroundColor: UIColor? { didSet { _setNeedsLayout() } }
    open var popoverLayoutMargins = UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10) { didSet { _setNeedsLayout() } }
    open var canOverlapSourceViewRect = false
    /// Stored; the popover always draws its own background here.
    open var popoverBackgroundViewClass: (any UIPopoverBackgroundViewMethods.Type)?

    private var _adaptiveSheet: UISheetPresentationController?
    /// The sheet the popover becomes in compact widths; configure its detents before presenting.
    open var adaptiveSheetPresentationController: UISheetPresentationController {
        if let sheet = _adaptiveSheet { return sheet }
        let sheet = UISheetPresentationController(presentedViewController: presentedViewController, presenting: _presenting)
        sheet._style = .formSheet
        sheet._holdsPresentedWeakly = _holdsPresentedWeakly
        _adaptiveSheet = sheet
        return sheet
    }

    private var _popoverView: _PopoverView?
    private var _dimming: _DimmingView?

    public override init(presentedViewController: UIViewController, presenting presentingViewController: UIViewController?) {
        super.init(presentedViewController: presentedViewController, presenting: presentingViewController)
        _style = .popover
    }

    open override var presentedView: UIView? { _popoverView ?? super.presentedView }

    /// Compact widths (and heights) show a sheet; regular ones a popover.
    open override func adaptivePresentationStyle(for traitCollection: UITraitCollection) -> UIModalPresentationStyle {
        traitCollection.horizontalSizeClass == .compact || traitCollection.verticalSizeClass == .compact ? .formSheet : .none
    }

    open override var frameOfPresentedViewInContainerView: CGRect {
        guard let container = containerView else { return .zero }
        return _layout(in: container).frame
    }

    func _prepareForPresentation() {
        (delegate as? UIPopoverPresentationControllerDelegate)?.prepareForPopoverPresentation(self)
        if sourceView == nil, barButtonItem == nil, sourceItem == nil {
            Platforms.current?.log(.warning, "UIKit: a popover needs a sourceView, barButtonItem or sourceItem; it points at the window's centre")
        }
    }

    private func _setNeedsLayout() {
        _container?.setNeedsLayout()
    }

    override func _containerDidInstall(_ container: UIView) {
        let dimming = _DimmingView(frame: container.bounds)
        dimming.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        dimming.backgroundColor = .clear
        dimming.alpha = 1
        dimming.onTap = { [weak self] in self?._tappedOutside() }
        dimming.passesThrough = { [weak self, weak container] p in
            guard let self, let container else { return false }
            return self._passesThrough(p, in: container)
        }
        container.addSubview(dimming)
        _dimming = dimming
        let popover = _PopoverView(frame: .zero)
        if let content = presentedViewController.view { popover.clip.addSubview(content) }
        _popoverView = popover
    }

    override func _tearDownContainer() {
        super._tearDownContainer()
        _popoverView?.removeFromSuperview()
        _popoverView = nil
        _dimming = nil
    }

    // MARK: Layout

    static let arrowHeight: CGFloat = 13
    static let arrowBase: CGFloat = 30

    private var _popoverStyle: UITheme.Controls.Popover { (_popoverView?.traitCollection.theme ?? .current)._control(\.popover) }
    var _cornerRadius: CGFloat {
        (_popoverView?.traitCollection.theme ?? .current).shapes.radius(_popoverStyle.corner, for: CGSize(width: 320, height: 100))
    }

    struct _Layout {
        var frame: CGRect
        var bubble: CGRect
        var arrow: UIPopoverArrowDirection
        /// Where the arrow's tip is, along its edge, in the popover view's coordinates.
        var arrowOffset: CGFloat
    }

    /// The rectangle the arrow points at, in `container`'s coordinates.
    func _anchor(in container: UIView) -> CGRect {
        if let item = barButtonItem, let r = item.frame(in: container) { return r }
        if let item = sourceItem, let r = item.frame(in: container) { return r }
        if let view = sourceView {
            let rect = sourceRect.isEmpty && sourceRect.origin == .zero ? view.bounds : sourceRect
            return container.convert(rect, from: view)
        }
        return CGRect(x: container.bounds.midX, y: container.bounds.midY, width: 0, height: 0)
    }

    func _layout(in container: UIView) -> _Layout {
        let b = container.bounds
        let safe = container.window?.safeAreaInsets ?? .zero
        let m = popoverLayoutMargins
        var area = b.inset(by: UIEdgeInsets(top: safe.top + m.top, left: safe.left + m.left,
                                            bottom: max(safe.bottom, _KeyboardFrames.height) + m.bottom, right: safe.right + m.right))
        if area.isEmpty { area = b }
        let anchor = _anchor(in: container)
        let preferred = preferredContentSize
        var size = CGSize(width: preferred.width > 0 ? preferred.width : 320, height: preferred.height > 0 ? preferred.height : 480)
        size.width = min(size.width, area.width)
        let h = _arrowHeight
        let space: [(UIPopoverArrowDirection, CGFloat)] = [
            (.up, area.maxY - anchor.maxY - h), (.down, anchor.minY - area.minY - h),
            (.left, area.maxX - anchor.maxX - h), (.right, anchor.minX - area.minX - h),
        ]
        let permitted = permittedArrowDirections == .unknown ? .any : permittedArrowDirections
        let candidates = space.filter { permitted.contains($0.0) }
        let fits = candidates.first { dir, room in
            dir == .up || dir == .down ? room >= size.height : room >= size.width && size.height <= area.height
        }
        let (direction, room) = fits ?? candidates.max { $0.1 < $1.1 } ?? (.up, area.height)
        var bubble = CGRect.zero
        switch direction {
        case .up, .down:
            size.height = min(size.height, max(44, room))
            let x = min(max(anchor.midX - size.width / 2, area.minX), area.maxX - size.width)
            let y = direction == .up ? anchor.maxY + h : anchor.minY - h - size.height
            bubble = CGRect(x: x, y: y, width: size.width, height: size.height)
        default:
            size.width = min(size.width, max(44, room))
            size.height = min(size.height, area.height)
            let y = min(max(anchor.midY - size.height / 2, area.minY), area.maxY - size.height)
            let x = direction == .left ? anchor.maxX + h : anchor.minX - h - size.width
            bubble = CGRect(x: x, y: y, width: size.width, height: size.height)
        }
        bubble = bubble.integral
        var frame = bubble
        let inset = _cornerRadius + _arrowBase / 2
        let offset: CGFloat
        switch direction {
        case .up:
            frame.origin.y -= h; frame.size.height += h
            offset = min(max(anchor.midX - frame.minX, inset), frame.width - inset)
        case .down:
            frame.size.height += h
            offset = min(max(anchor.midX - frame.minX, inset), frame.width - inset)
        case .left:
            frame.origin.x -= h; frame.size.width += h
            offset = min(max(anchor.midY - frame.minY, inset), frame.height - inset)
        default:
            frame.size.width += h
            offset = min(max(anchor.midY - frame.minY, inset), frame.height - inset)
        }
        bubble = bubble.offsetBy(dx: -frame.minX, dy: -frame.minY)
        return _Layout(frame: frame, bubble: bubble, arrow: direction, arrowOffset: offset)
    }

    private var _fillColor: UIColor {
        // An action sheet's view has no background of its own.
        let content = presentedViewController is UIAlertController ? nil : presentedViewController.viewIfLoaded?.backgroundColor
        return backgroundColor ?? content ?? _popoverStyle.background.dynamic
    }

    override func _layoutContainer(_ container: _PresentationContainerView) {
        guard let popover = _popoverView else { return }
        _dimming?.frame = container.bounds
        let l = _layout(in: container)
        arrowDirection = l.arrow
        popover.apply(l, color: _fillColor, style: _popoverStyle, cornerRadius: _cornerRadius)
        // On its way out it's scaled, and a frame is for its whole size.
        let transform = popover.transform
        popover.transform = .identity
        popover.frame = l.frame
        popover.transform = transform
        popover._applyCustomBackground(popoverBackgroundViewClass as? UIPopoverBackgroundView.Type, layout: l)
    }

    override func _hitOutside(_ point: CGPoint, in container: _PresentationContainerView) -> UIView? {
        _passesThrough(point, in: container) ? nil : container
    }

    /// Whether a touch at `point` (container coordinates) goes to a passthrough view.
    func _passesThrough(_ point: CGPoint, in container: UIView) -> Bool {
        guard let views = passthroughViews, !views.isEmpty, let window = container.window else { return false }
        let p = window.convert(point, from: container)
        return views.contains { v in v.window === window && v.point(inside: v.convert(p, from: window), with: nil) }
    }

    // MARK: Dismissal

    func _tappedOutside() {
        let reported = _reportedController
        if presentedViewController._isModalInPresentationIncludingChildren || presentedViewController.isModalInPopover {
            _delegate?.presentationControllerDidAttemptToDismiss(reported)
            return
        }
        if let d = delegate as? UIPopoverPresentationControllerDelegate,
           _OptionalRequirement.probe({ d.popoverPresentationControllerShouldDismissPopover(self) }) == false {
            return
        }
        _userRequestedDismissal()
    }

    override func _didDismiss(byUser: Bool) {
        if byUser { (delegate as? UIPopoverPresentationControllerDelegate)?.popoverPresentationControllerDidDismissPopover(self) }
        if byUser, let alert = presentedViewController as? UIAlertController { alert._dismissedByUser() }
    }

    // MARK: Transitions

    override var _usesCustomAnimator: Bool { true }
    override func _transitionMotion(presenting: Bool) -> UITheme.Animation? {
        let motion = _transitionTheme._motion(\.popover)
        return presenting ? motion.enter : motion.exit
    }

    private func _popoverTransform(presenting: Bool) -> CGAffineTransform {
        guard let container = _container, let popover = _popoverView, !_transitionTheme._reducesMotion else { return .identity }
        return _transitionTheme._motion(\.popover).transform(entering: presenting, frame: popover.frame, source: _anchor(in: container))
    }

    override func _transitionWillAnimate(presenting: Bool, context: any UIViewControllerContextTransitioning) {
        guard let container = _container, let popover = _popoverView, presenting else { return }
        container.addSubview(popover)
        UIView.performWithoutAnimation {
            _layoutContainer(container)
            popover.layoutIfNeeded()
            popover.alpha = 0
            popover.transform = _popoverTransform(presenting: true)
        }
    }

    override func _transitionAnimations(presenting: Bool, context: any UIViewControllerContextTransitioning) {
        guard let popover = _popoverView else { return }
        let end = presenting ? .identity : _popoverTransform(presenting: false), motion = _transitionTheme._motion(\.popover)
        guard popover.transform != end else { popover.alpha = presenting ? 1 : 0; return }
        popover.transform = end
        UIView._animate(presenting ? motion.fadeIn : motion.fadeOut, animations: { popover.alpha = presenting ? 1 : 0 })
    }

    override func _transitionDidEnd(presenting: Bool, completed: Bool) {
        UIView.performWithoutAnimation {
            _popoverView?.transform = .identity
            if presenting == completed { _popoverView?.alpha = 1 }
        }
    }

    /// The arrow's size: the custom background view class's, else iOS's.
    var _arrowHeight: CGFloat { (popoverBackgroundViewClass as? UIPopoverBackgroundView.Type)?.arrowHeight() ?? (_popoverStyle.showsArrow ? Self.arrowHeight : _popoverStyle.spacing) }
    var _arrowBase: CGFloat { (popoverBackgroundViewClass as? UIPopoverBackgroundView.Type)?.arrowBase() ?? Self.arrowBase }

    // MARK: @generated stubs begin UIPopoverPresentationController
    // MARK: @generated stubs end
}

/// The popover's view: a rounded bubble with a shadow, the arrow, and the content clipped to the bubble.
final class _PopoverView: UIView {
    let bubble = UIView()
    let arrow = _PopoverArrowView()
    let clip = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        clip.clipsToBounds = true
        arrow.backgroundColor = .clear
        arrow.isOpaque = false
        addSubview(bubble)
        addSubview(arrow)
        addSubview(clip)
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    private var showsArrow = true

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.theme != traitCollection.theme { superview?.setNeedsLayout() }
    }

    func apply(_ l: UIPopoverPresentationController._Layout, color: UIColor, style: UITheme.Controls.Popover, cornerRadius: CGFloat) {
        bubble.layer.cornerRadius = cornerRadius
        clip.layer.cornerRadius = cornerRadius
        style.shadow.apply(to: bubble.layer)
        showsArrow = style.showsArrow
        bubble.frame = l.bubble
        clip.frame = l.bubble
        bubble.backgroundColor = color
        for content in clip.subviews where content.frame != clip.bounds { content.frame = clip.bounds }
        let h = UIPopoverPresentationController.arrowHeight, base = UIPopoverPresentationController.arrowBase
        // The arrow overlaps the bubble by a point so no seam shows.
        switch l.arrow {
        case .up: arrow.frame = CGRect(x: l.arrowOffset - base / 2, y: 0, width: base, height: h + 1)
        case .down: arrow.frame = CGRect(x: l.arrowOffset - base / 2, y: bounds.height - h - 1, width: base, height: h + 1)
        case .left: arrow.frame = CGRect(x: 0, y: l.arrowOffset - base / 2, width: h + 1, height: base)
        default: arrow.frame = CGRect(x: bounds.width - h - 1, y: l.arrowOffset - base / 2, width: h + 1, height: base)
        }
        if l.arrow == .down { arrow.frame.origin.y = l.bubble.maxY - 1 }
        if l.arrow == .right { arrow.frame.origin.x = l.bubble.maxX - 1 }
        if arrow.direction != l.arrow || arrow.color != color {
            arrow.direction = l.arrow
            arrow.color = color
            arrow.setNeedsDisplay()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        for content in clip.subviews where content.frame != clip.bounds { content.frame = clip.bounds }
    }

    /// A `popoverBackgroundViewClass` view, which replaces the bubble and arrow.
    var customBackground: UIPopoverBackgroundView?

    /// Puts the custom background view behind the content (or takes it away): it covers the whole popover,
    /// arrow included, and the content sits in the bubble inset by the class's `contentViewInsets()`.
    func _applyCustomBackground(_ cls: UIPopoverBackgroundView.Type?, layout l: UIPopoverPresentationController._Layout) {
        guard let cls else {
            customBackground?.removeFromSuperview()
            customBackground = nil
            bubble.isHidden = false
            arrow.isHidden = !showsArrow
            return
        }
        if customBackground.map({ type(of: $0) != cls }) ?? true {
            customBackground?.removeFromSuperview()
            let made = cls.init(frame: bounds)
            insertSubview(made, at: 0)
            customBackground = made
        }
        guard let background = customBackground else { return }
        bubble.isHidden = true
        arrow.isHidden = true
        background.frame = bounds
        background.arrowDirection = l.arrow
        let edge = l.arrow == .up || l.arrow == .down ? bounds.width : bounds.height
        background.arrowOffset = l.arrowOffset - edge / 2
        clip.frame = l.bubble.inset(by: cls.contentViewInsets())
        if !cls.wantsDefaultContentAppearance { clip.layer.cornerRadius = 0 }
        for content in clip.subviews where content.frame != clip.bounds { content.frame = clip.bounds }
    }
}

/// The popover's arrow: a triangle with softly rounded tip, drawn in the bubble's color.
final class _PopoverArrowView: UIView {
    var direction: UIPopoverArrowDirection = .up
    var color: UIColor = .white

    override func draw(_ rect: CGRect) {
        let b = bounds
        let path = UIBezierPath()
        switch direction {
        case .up:
            path.move(to: CGPoint(x: 0, y: b.maxY))
            path.addLine(to: CGPoint(x: b.midX - 3, y: 2))
            path.addQuadCurve(to: CGPoint(x: b.midX + 3, y: 2), controlPoint: CGPoint(x: b.midX, y: -1))
            path.addLine(to: CGPoint(x: b.maxX, y: b.maxY))
        case .down:
            path.move(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: b.midX - 3, y: b.maxY - 2))
            path.addQuadCurve(to: CGPoint(x: b.midX + 3, y: b.maxY - 2), controlPoint: CGPoint(x: b.midX, y: b.maxY + 1))
            path.addLine(to: CGPoint(x: b.maxX, y: 0))
        case .left:
            path.move(to: CGPoint(x: b.maxX, y: 0))
            path.addLine(to: CGPoint(x: 2, y: b.midY - 3))
            path.addQuadCurve(to: CGPoint(x: 2, y: b.midY + 3), controlPoint: CGPoint(x: -1, y: b.midY))
            path.addLine(to: CGPoint(x: b.maxX, y: b.maxY))
        default:
            path.move(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: b.maxX - 2, y: b.midY - 3))
            path.addQuadCurve(to: CGPoint(x: b.maxX - 2, y: b.midY + 3), controlPoint: CGPoint(x: b.maxX + 1, y: b.midY))
            path.addLine(to: CGPoint(x: 0, y: b.maxY))
        }
        path.close()
        color.setFill()
        path.fill()
    }
}

// MARK: - Source items

extension UIPopoverPresentationControllerSourceItem {
    /// The item's frame in `referenceView`'s coordinates: a view's bounds, a layout guide's frame, or the
    /// view a bar shows for a bar button item. Nil when it isn't in `referenceView`'s window.
    @preconcurrency @MainActor public func frame(in referenceView: UIView) -> CGRect? {
        switch self {
        case let view as UIView: return view.frame(in: referenceView)
        case let item as UIBarButtonItem: return item.frame(in: referenceView)
        case let guide as UILayoutGuide: return guide.frame(in: referenceView)
        default: return nil
        }
    }
}

extension UIView {
    /// The view's bounds in `referenceView`'s coordinates (nil when they aren't in the same window).
    public func frame(in referenceView: UIView) -> CGRect? {
        guard window === referenceView.window else { return nil }
        return referenceView.convert(bounds, from: self)
    }
}
