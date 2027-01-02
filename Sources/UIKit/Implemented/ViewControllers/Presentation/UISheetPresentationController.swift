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

/// The card sheet of `.pageSheet`, `.formSheet` and `.automatic`, as on iOS 15 and later: attached to the
/// bottom edge in compact widths, with rounded top corners, resting at its detents (`.large()` by default,
/// `.medium()` and custom ones too), draggable between them with rubber-banding past the ends, and swiped
/// down to dismiss. While it's at the large detent a sheet it's presented from recedes behind it, and with
/// themes whose sheets shrink the presenter (iOS before 26, `UITheme.iOSCompatible`) so does any presenter,
/// with rounded corners, over black. In regular widths a form sheet is a centred card. In compact heights
/// (landscape phones) it fills the height, unless `prefersEdgeAttachedInCompactHeight`. A floating sheet (iOS 26's)
/// lays its content out as at the screen's edges and draws it scaled down inside its margins, as iOS does.
@preconcurrency @MainActor open class UISheetPresentationController: UIPresentationController {
    override var _isElevated: Bool { true }

    // MARK: Configuration

    /// The heights the sheet rests at, from the smallest. iOS's default is `[.large()]`.
    open var detents: [UISheetPresentationController.Detent] = [.large()] { didSet { _setNeedsLayout() } }

    /// The detent the sheet rests at; nil is the smallest. Setting it moves the sheet at once, or with an
    /// animation inside `animateChanges(_:)`.
    open var selectedDetentIdentifier: UISheetPresentationController.Detent.Identifier? { didSet { _setNeedsLayout() } }

    /// The largest detent at which the views behind stay undimmed and take touches; nil dims at every detent.
    open var largestUndimmedDetentIdentifier: UISheetPresentationController.Detent.Identifier? { didSet { _setNeedsLayout() } }
    open var prefersGrabberVisible = false { didSet { _setNeedsLayout() } }
    /// The corner radius; nil is the system's (10 points).
    @preconcurrency @MainActor public var preferredCornerRadius: CGFloat? { didSet { _setNeedsLayout() } }
    /// Whether scrolling up in a scroll view at its top edge expands the sheet to the next detent first.
    open var prefersScrollingExpandsWhenScrolledToEdge = true
    open var prefersEdgeAttachedInCompactHeight = false { didSet { _setNeedsLayout() } }
    open var widthFollowsPreferredContentSizeWhenEdgeAttached = false { didSet { _setNeedsLayout() } }
    open var prefersPageSizing = true { didSet { _setNeedsLayout() } }
    open var preferredPlacement: UISheetPresentationController.Placement = .automatic
    open var sourceView: UIView?

    /// Animates changes to the configuration (the selected detent, detents, the grabber).
    open func animateChanges(_ changes: () -> Void) {
        UIView._animate(_transitionTheme._motion(\.sheetDetents), options: .allowUserInteraction, animations: {
            changes()
            self._container?.setNeedsLayout()
            self._container?.layoutIfNeeded()
        })
    }

    /// Resolves the detents again (custom resolvers may answer differently now).
    open func invalidateDetents() { _setNeedsLayout() }

    // MARK: Views and state

    private var _wrapper: _SheetWrapperView?
    private var _dimming: _DimmingView?
    private var _effect: _PresenterEffect?
    /// Where the sheet's top edge is while the user drags it (nil when it rests at its detent).
    private var _dragTop: CGFloat?
    private var _dragStartTop: CGFloat = 0
    private var _dragBaseline: CGFloat = 0
    private var _dragScrollView: UIScrollView?
    private var _dragRefusedDismissal: Bool?
    private var _lastTranslation: CGFloat = 0
    private var _pan: UIPanGestureRecognizer?
    private let _gestureDelegate = _SheetGestureDelegate()

    public override init(presentedViewController: UIViewController, presenting presentingViewController: UIViewController?) {
        super.init(presentedViewController: presentedViewController, presenting: presentingViewController)
        _style = .pageSheet
    }

    open override var presentedView: UIView? { _wrapper ?? super.presentedView }
    open override var shouldRemovePresentersView: Bool { false }

    open override var frameOfPresentedViewInContainerView: CGRect {
        guard let container = containerView else { return .zero }
        let g = _geometry(in: container)
        return g.frame(top: g.restingTop(self))
    }

    func _setNeedsLayout() {
        guard let c = _container else { return }
        c.setNeedsLayout()
        if CALayer._implicitAnimation == nil, _transitionInFlight == nil { c.layoutIfNeeded() }
    }

    private var _transitionInFlight: _TransitionContext? {
        guard let t = _presented._presentation.transition, !t._isFinished, !t._isSizeTransition else { return nil }
        return t
    }

    override func _containerDidInstall(_ container: UIView) {
        let dimming = _DimmingView(frame: container.bounds)
        dimming.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(dimming)
        _dimming = dimming
        let wrapper = _SheetWrapperView(frame: .zero)
        wrapper._controller = self
        if let content = presentedViewController.view {
            content.frame = wrapper.clip.bounds
            content.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            wrapper.clip.insertSubview(content, at: 0)
        }
        _wrapper = wrapper
        let pan = UIPanGestureRecognizer { [weak self] g in self?._handlePan(g as! UIPanGestureRecognizer) }
        _gestureDelegate.controller = self
        pan.delegate = _gestureDelegate
        wrapper.addGestureRecognizer(pan)
        _pan = pan
        if let view = _presenterEffectView { _effect = _PresenterEffect(view: view) }
    }

    override func _willTearDown() {
        _effect?.remove()
        _effect = nil
        _StatusBarContent.set(light: false, for: self)
    }

    override func _hideForChainDismissal() {
        super._hideForChainDismissal()
        // The presenter shows at full size behind the topmost controller as it leaves.
        _effect?.remove()
        _effect = nil
        _StatusBarContent.set(light: false, for: self)
    }

    override func _tearDownContainer() {
        super._tearDownContainer()
        _StatusBarContent.set(light: false, for: self)
        _wrapper?.removeFromSuperview()
        _wrapper = nil
        _dimming = nil
        _pan = nil
    }

    /// The presenter's view that shrinks back while the sheet is large: the presenter's own, or the sheet a
    /// presenting sheet shows it in.
    private var _presenterEffectView: UIView? {
        let p = presentingViewController
        if let pc = p._presentation.active, pc is UISheetPresentationController { return pc.presentedView }
        guard let v = p.viewIfLoaded, let window = v.window, v.convert(v.bounds, to: window).width >= window.bounds.width - 1 else { return nil }
        return v
    }

    // MARK: Geometry

    /// Where the sheet goes in a container: a bottom-attached sheet with detents, or a centred card.
    @MainActor struct _Geometry {
        var bounds: CGRect
        var safe: UIEdgeInsets
        var x: CGFloat
        var width: CGFloat
        /// The top of the largest (full-height) detent, and the bottom the detents measure from.
        var largeTop: CGFloat
        var detentBottom: CGFloat
        /// A centred card (regular widths): no detents.
        var card: CGRect?
        /// Detents apply (a bottom-attached sheet that isn't forced to full height).
        var usesDetents: Bool
        var allowsPresenterEffect: Bool
        /// How far a sheet below full height floats inside the screen's sides and bottom (iOS 26's), or 0.
        var floatingMargin: CGFloat = 0

        var maximumDetentValue: CGFloat { max(0, detentBottom - largeTop) }

        /// The scale a sheet whose top is at `top` is drawn at: 1, or less while it floats inside the margins (its
        /// content is laid out at the full width and scaled down to `frame(top:)`, as on iOS 26).
        func scale(top: CGFloat) -> CGFloat {
            guard card == nil, width > 0 else { return 1 }
            return max(0.01, min(1, frame(top: top).width / width))
        }

        func frame(top: CGFloat) -> CGRect {
            if let card { return card }
            // The inset grows over the first points below full height, so a drag from there moves smoothly.
            let inset = floatingMargin * min(1, max(0, (top - largeTop) / max(1, 5 * floatingMargin)))
            return CGRect(x: x + inset, y: top, width: max(0, width - 2 * inset), height: max(0, bounds.maxY - inset - top))
        }

        func top(forValue v: CGFloat) -> CGFloat {
            let v = min(max(0, v), maximumDetentValue)
            guard floatingMargin > 0, v < maximumDetentValue - 0.5, width > 2 * floatingMargin else { return detentBottom - v }
            // As high as the sheet would be at the screen's edges (the value and the bottom safe area), scaled with its width.
            let scale = (width - 2 * floatingMargin) / width
            return bounds.maxY - floatingMargin - (v + bounds.maxY - detentBottom) * scale
        }

        /// The detents' tops, largest sheet first, with their identifiers.
        func tops(_ sheet: UISheetPresentationController) -> [(id: Detent.Identifier, top: CGFloat)] {
            guard usesDetents, card == nil else { return [(.large, largeTop)] }
            let context = _DetentResolutionContext(containerTraitCollection: sheet.traitCollection, maximumDetentValue: maximumDetentValue)
            var result: [(Detent.Identifier, CGFloat)] = []
            for d in sheet.detents {
                guard let v = d.resolvedValue(in: context) else { continue }
                result.append((d.identifier, top(forValue: v)))
            }
            if result.isEmpty { result = [(.large, largeTop)] }
            return result.sorted { $0.1 < $1.1 }
        }

        /// The top the sheet rests at: the selected detent (the smallest when none is), or the largest while
        /// the keyboard is up.
        func restingTop(_ sheet: UISheetPresentationController) -> CGFloat {
            let all = tops(sheet)
            if _KeyboardFrames.height > 0 { return all.first!.top }
            if let id = sheet.selectedDetentIdentifier, let match = all.first(where: { $0.id == id }) { return match.top }
            return all.last!.top
        }
    }

    func _geometry(in container: UIView) -> _Geometry {
        let b = container.bounds
        let safe = container.window?.safeAreaInsets ?? container.safeAreaInsets
        let traits = container.traitCollection
        let compactHeight = traits.verticalSizeClass == .compact
        let regularWidth = traits.horizontalSizeClass == .regular && !compactHeight
        let floating = (container.traitCollection.theme)._control(\.sheet).floating
        let radiusTop = safe.top + (floating?.largeTopSpacing ?? 10)
        // A sheet presented from a sheet makes that one recede, whatever the theme; other presenters shrink only with
        // themes that say so (on iOS 26 the screen behind a full-height sheet stays full size).
        let fromSheet = presentingViewController._presentation.active is UISheetPresentationController
        var g = _Geometry(bounds: b, safe: safe, x: 0, width: b.width, largeTop: radiusTop, detentBottom: b.maxY - safe.bottom,
                          card: nil, usesDetents: true,
                          allowsPresenterEffect: !compactHeight && !regularWidth && (_sheetStyle.shrinksPresenter || fromSheet))
        if let floating, !compactHeight, !regularWidth { g.floatingMargin = floating.margin }
        if regularWidth {
            // A centred card: a form sheet's preferred size (540 × 620 by default), or a wider page sheet.
            let preferred = presentedViewController.preferredContentSize
            var size = _style == .formSheet || !prefersPageSizing
                ? CGSize(width: preferred.width > 0 ? preferred.width : 540, height: preferred.height > 0 ? preferred.height : 620)
                : CGSize(width: min(704, b.width - 80), height: b.height - safe.top - safe.bottom - 40)
            size.width = min(size.width, b.width - 40)
            let keyboard = _KeyboardFrames.height
            let available = b.height - safe.top - max(safe.bottom, keyboard) - 40
            size.height = min(size.height, available)
            let y = safe.top + 20 + max(0, (available - size.height) / 2)
            g.card = CGRect(x: (b.width - size.width) / 2, y: y, width: size.width, height: size.height).integral
            g.usesDetents = false
        } else if compactHeight {
            if prefersEdgeAttachedInCompactHeight {
                let preferred = presentedViewController.preferredContentSize.width
                g.width = min(b.width, widthFollowsPreferredContentSizeWhenEdgeAttached && preferred > 0 ? preferred : max(b.height, 390))
                g.x = (b.width - g.width) / 2
            } else {
                g.usesDetents = false
            }
            g.largeTop = max(safe.top, 8) + 2
        }
        return g
    }

    // MARK: Layout

    override func _layoutContainer(_ container: _PresentationContainerView) {
        guard let wrapper = _wrapper else { return }
        let g = _geometry(in: container)
        _dimming?.frame = container.bounds
        wrapper._radius = _cornerRadius(card: g.card != nil)
        wrapper._allCorners = g.card != nil
        wrapper._floats = g.floatingMargin > 0
        wrapper._grabberVisible = prefersGrabberVisible && g.card == nil
        guard _transitionInFlight == nil else { return }
        let top = _dragTop ?? g.restingTop(self)
        _place(wrapper, top: top, geometry: g)
        _applyDecorations(top: top, geometry: g)
    }

    /// Puts the sheet where its top is `top`: at `frame(top:)`, drawn at `scale(top:)` around its center, so that a
    /// floating sheet's content keeps the full width and the bottom safe area it has at the screen's edges.
    private func _place(_ wrapper: UIView, top: CGFloat, geometry g: _Geometry) {
        let f = g.frame(top: top)
        let s = g.scale(top: top)
        let transform = s < 0.9999 ? CGAffineTransform(scaleX: s, y: s) : .identity
        if wrapper.transform != transform { wrapper.transform = transform }
        let size = CGSize(width: f.width / s, height: f.height / s)
        if wrapper.bounds.size != size { wrapper.bounds = CGRect(origin: .zero, size: size) }
        guard transform != .identity, size.height > 0 else {
            if wrapper.layer.anchorPoint != CGPoint(x: 0.5, y: 0.5) { wrapper.layer.anchorPoint = CGPoint(x: 0.5, y: 0.5) }
            wrapper.center = CGPoint(x: f.midX, y: f.midY)
            return
        }
        // Scaled about the point half its width above its bottom centre, as on iOS: the sheet's own layout (its
        // safe area) is then that of a full-width sheet whose bottom is the drawn one's plus the side margin, so the
        // bottom of a resting sheet's layout is the screen's.
        let anchor = CGPoint(x: 0.5, y: 1 - size.width / 2 / size.height)
        if wrapper.layer.anchorPoint != anchor { wrapper.layer.anchorPoint = anchor }
        wrapper.center = CGPoint(x: f.midX, y: f.maxY - f.width / 2)
    }

    private var _sheetStyle: UITheme.Controls.Sheet { (_wrapper?.traitCollection.theme ?? .current)._control(\.sheet) }

    private func _cornerRadius(card: Bool) -> CGFloat {
        if let preferredCornerRadius { return preferredCornerRadius }
        let shapes = (_wrapper?.traitCollection.theme ?? .current).shapes
        return shapes.radius(card ? _sheetStyle.cardCorner : _sheetStyle.corner, for: CGSize(width: 320, height: 320))
    }

    /// The dimming and the presenter's shrinking for a sheet whose top is at `top`.
    private func _applyDecorations(top: CGFloat, geometry g: _Geometry) {
        _dimming?.alpha = _dimAlpha(top: top, geometry: g)
        let passes = _passesTouches(top: top, geometry: g)
        _dimming?.isUserInteractionEnabled = !passes
        // While touches reach the views behind an undimmed sheet, VoiceOver and TalkBack reach them too.
        if let container = _container, container.accessibilityViewIsModal == passes { container.accessibilityViewIsModal = !passes }
        let progress = g.allowsPresenterEffect ? _effectProgress(top: top, geometry: g) : 0
        _effect?.set(progress: progress, geometry: g)
        // The backdrop behind the shrunken presenter is black, up to the screen's top: the status bar's
        // clock and icons go light over it, as on iOS. Where the screen behind keeps its size, they don't.
        _StatusBarContent.set(light: _effect != nil && progress > 0.5 && _sheetStyle.shrinksPresenter, for: self)
    }

    private func _dimAlpha(top: CGFloat, geometry g: _Geometry) -> CGFloat {
        let scrim = (_wrapper?.traitCollection.theme ?? .current)._control(\.scrim), full = scrim.opacity
        if g.card != nil { return scrim.cardOpacity }
        let tops = g.tops(self)
        var alpha = full
        if let undimmed = largestUndimmedDetentIdentifier, let i = tops.firstIndex(where: { $0.id == undimmed }) {
            let undimmedTop = tops[i].top
            if i == 0 { alpha = 0 } else {
                let next = tops[i - 1].top
                alpha = full * min(1, max(0, (undimmedTop - top) / max(1, undimmedTop - next)))
            }
        }
        // Below the smallest detent (dismissing), it fades out.
        let smallest = tops.last!.top
        if top > smallest {
            alpha *= max(0, 1 - (top - smallest) / max(1, g.bounds.maxY - smallest))
        }
        return alpha
    }

    private func _passesTouches(top: CGFloat, geometry g: _Geometry) -> Bool {
        guard g.card == nil, let undimmed = largestUndimmedDetentIdentifier,
              let match = g.tops(self).first(where: { $0.id == undimmed }) else { return false }
        return top >= match.top - 0.5
    }

    /// How far the presenter has shrunk back: 1 at the full-height detent, falling to 0 at the next smaller
    /// detent (or the bottom edge, with no smaller one).
    private func _effectProgress(top: CGFloat, geometry g: _Geometry) -> CGFloat {
        let tops = g.tops(self)
        guard let first = tops.first, first.top <= g.largeTop + 0.5 else { return 0 }
        let lower = tops.count > 1 ? tops[1].top : g.bounds.maxY
        return min(1, max(0, (lower - top) / max(1, lower - g.largeTop)))
    }

    override func _hitOutside(_ point: CGPoint, in container: _PresentationContainerView) -> UIView? {
        let g = _geometry(in: container)
        let top = _dragTop ?? g.restingTop(self)
        return _passesTouches(top: top, geometry: g) ? nil : container
    }

    // MARK: Transitions

    override func _transitionMotion(presenting: Bool) -> UITheme.Animation? {
        if _transitionStyle == .crossDissolve { return .easeOut(0.3) }
        let motion = _transitionTheme._motion(\.sheet)
        return presenting ? motion.enter : motion.exit
    }

    private func _fadesInTransition(_ g: _Geometry) -> Bool {
        _transitionStyle == .crossDissolve || g.card != nil && _transitionStyle != .coverVertical || _transitionTheme._reducesMotion
    }

    override func _transitionWillAnimate(presenting: Bool, context: any UIViewControllerContextTransitioning) {
        guard let container = _container, let wrapper = _wrapper else { return }
        let g = _geometry(in: container)
        if presenting {
            if wrapper.superview !== container { container.addSubview(wrapper) }
            UIView.performWithoutAnimation {
                wrapper._radius = _cornerRadius(card: g.card != nil)
                wrapper._allCorners = g.card != nil
                wrapper._floats = g.floatingMargin > 0
                wrapper._grabberVisible = prefersGrabberVisible && g.card == nil
                _place(wrapper, top: g.restingTop(self), geometry: g)
                wrapper.layoutIfNeeded()
                if _fadesInTransition(g) {
                    wrapper.alpha = 0
                } else {
                    wrapper.frame.origin.y = g.bounds.maxY
                }
                _dimming?.alpha = 0
            }
        } else {
            // From wherever it is now (a drag may have moved it).
            if let shown = wrapper.layer.presentation()?.frame, shown != wrapper.frame {
                wrapper.layer.removeAllAnimations()
                UIView.performWithoutAnimation { wrapper.frame = shown }
            }
        }
    }

    override func _transitionAnimations(presenting: Bool, context: any UIViewControllerContextTransitioning) {
        guard let container = _container, let wrapper = _wrapper else { return }
        let g = _geometry(in: container)
        let fade = _fadesInTransition(g)
        if presenting {
            let top = g.restingTop(self)
            if fade { wrapper.alpha = 1 } else { _place(wrapper, top: top, geometry: g) }
            _applyDecorations(top: top, geometry: g)
        } else {
            if fade { wrapper.alpha = 0 } else { wrapper.frame.origin.y = g.bounds.maxY }
            _dimming?.alpha = 0
            _effect?.set(progress: 0, geometry: g)
            _StatusBarContent.set(light: false, for: self)
        }
    }

    override func _transitionDidEnd(presenting: Bool, completed: Bool) {
        if presenting == completed { UIView.performWithoutAnimation { _wrapper?.alpha = 1 } }
        if !presenting, !completed {
            _container?.setNeedsLayout()
            _container?.layoutIfNeeded()
        }
    }

    override func _didPresent() {
        _container?.setNeedsLayout()
    }

    // MARK: Dragging

    /// The scroll view under a point in the sheet that scrolls vertically, if any.
    private func _scrollView(at point: CGPoint) -> UIScrollView? {
        guard let wrapper = _wrapper, var v = wrapper.hitTest(point, with: nil) else { return nil }
        while v !== wrapper {
            if let s = v as? UIScrollView, s.isScrollEnabled,
               s.contentSize.height > s.bounds.height - s.adjustedContentInset.top - s.adjustedContentInset.bottom + 0.5 || s.alwaysBounceVertical {
                return s
            }
            guard let next = v.superview else { break }
            v = next
        }
        return nil
    }

    private static func _isAtTop(_ s: UIScrollView) -> Bool { s.contentOffset.y <= -s.adjustedContentInset.top + 0.5 }

    /// Stops a scroll view's drag so the sheet moves instead, holding its content at the top.
    private func _takeOver(from s: UIScrollView) {
        let pan = s.panGestureRecognizer
        if pan.state == .began || pan.state == .changed {
            pan.isEnabled = false
            pan.isEnabled = true
        }
        s.contentOffset.y = -s.adjustedContentInset.top
    }

    private func _currentTop(_ g: _Geometry) -> CGFloat {
        if let shown = _wrapper?.layer.presentation()?.frame.minY { return shown }
        return _wrapper?.frame.minY ?? g.restingTop(self)
    }

    func _handlePan(_ pan: UIPanGestureRecognizer) {
        guard let container = _container, let wrapper = _wrapper, _transitionInFlight == nil else { return }
        let g = _geometry(in: container)
        guard g.card == nil else { return }
        let t = pan.translation(in: container).y
        switch pan.state {
        case .began:
            let top = _currentTop(g)
            wrapper.layer.removeAllAnimations()
            _dragScrollView = _scrollView(at: pan.location(in: wrapper))
            _dragRefusedDismissal = nil
            _lastTranslation = t
            let tops = g.tops(self)
            var drags = true
            if let s = _dragScrollView {
                let expands = prefersScrollingExpandsWhenScrolledToEdge && top > tops.first!.top + 0.5
                drags = (t > 0 && Self._isAtTop(s)) || (t < 0 && expands)
                if drags { _takeOver(from: s) }
            }
            // From the sheet itself it follows the finger from the touch down; from a scroll view, from the handover.
            if drags { _beginDrag(top: top, translation: _dragScrollView == nil ? 0 : t) }
        case .changed:
            defer { _lastTranslation = t }
            if _dragTop == nil {
                // Hand over from a scroll view that reached its top while the finger moves down.
                guard let s = _dragScrollView, t > _lastTranslation, Self._isAtTop(s) else { return }
                _takeOver(from: s)
                _beginDrag(top: _currentTop(g), translation: t)
            }
            if let s = _dragScrollView { s.contentOffset.y = -s.adjustedContentInset.top }
            _drag(to: _dragStartTop + (t - _dragBaseline), geometry: g)
        case .ended, .cancelled:
            guard _dragTop != nil else { return }
            _release(velocity: pan.state == .ended ? pan.velocity(in: container).y : 0, geometry: g)
        default:
            break
        }
    }

    private func _beginDrag(top: CGFloat, translation: CGFloat) {
        _dragTop = top
        _dragStartTop = top
        _dragBaseline = translation
    }

    private func _drag(to raw: CGFloat, geometry g: _Geometry) {
        let tops = g.tops(self)
        let highest = tops.first!.top, lowest = tops.last!.top
        var top = raw
        if raw < highest {
            top = highest - UIScrollView._rubberBand(highest - raw, dimension: g.bounds.height)
        } else if raw > lowest {
            if _dragRefusedDismissal == nil { _dragRefusedDismissal = !_mayDismissByUser() }
            if _dragRefusedDismissal == true {
                top = lowest + UIScrollView._rubberBand(raw - lowest, dimension: g.bounds.height)
            }
        }
        _dragTop = top
        if let wrapper = _wrapper { _place(wrapper, top: top, geometry: g) }
        _applyDecorations(top: top, geometry: g)
    }

    /// Whether the presented controller and the delegate allow a swipe down to dismiss.
    private func _mayDismissByUser() -> Bool {
        if presentedViewController._isModalInPresentationIncludingChildren { return false }
        let reported = _reportedController
        return _delegate.flatMap { d in _OptionalRequirement.probe { d.presentationControllerShouldDismiss(reported) } } ?? true
    }

    private func _release(velocity v: CGFloat, geometry g: _Geometry) {
        guard let top = _dragTop else { return }
        _dragTop = nil
        _dragScrollView = nil
        let tops = g.tops(self)
        let lowest = tops.last!.top
        // Where the sheet would get to, carried by the finger's speed.
        let projected = top + v * 0.2
        let pastBottom = projected > lowest + (g.bounds.maxY - lowest) * 0.5 || (v > 1000 && top > lowest)
        if pastBottom || top > lowest + 1 {
            // The delegate was asked when the drag went below the smallest detent; it isn't asked twice.
            if pastBottom, _dragRefusedDismissal != true, _dragRefusedDismissal == false || _mayDismissByUser() {
                _dismissFromDrag()
                return
            }
            if _dragRefusedDismissal == true || pastBottom {
                _delegate?.presentationControllerDidAttemptToDismiss(_reportedController)
            }
        }
        var target = tops[0]
        for candidate in tops where abs(candidate.top - projected) < abs(target.top - projected) { target = candidate }
        let changed = selectedDetentIdentifier != target.id && !(selectedDetentIdentifier == nil && target.id == tops.last!.id)
        UIView._animate(_transitionTheme._motion(\.sheetDrag), options: .allowUserInteraction, animations: {
            if changed { self.selectedDetentIdentifier = target.id }
            if let wrapper = self._wrapper { self._place(wrapper, top: target.top, geometry: g) }
            self._applyDecorations(top: target.top, geometry: g)
        })
        if changed { (_delegate as? UISheetPresentationControllerDelegate)?.sheetPresentationControllerDidChangeSelectedDetentIdentifier(self) }
    }

    private func _dismissFromDrag() {
        presentedViewController._dismissPresented(animated: true, byUser: true, completion: nil)
    }

    // MARK: Accessibility

    /// The grabber's activation: the next larger detent, or back to the smallest from the largest.
    func _cycleDetent() {
        guard let container = _container else { return }
        let tops = _geometry(in: container).tops(self)
        guard tops.count > 1 else { return }
        let current = selectedDetentIdentifier ?? tops.last!.id
        let i = tops.firstIndex { $0.id == current } ?? tops.count - 1
        let next = i == 0 ? tops.last!.id : tops[i - 1].id
        animateChanges { selectedDetentIdentifier = next }
        (_delegate as? UISheetPresentationControllerDelegate)?.sheetPresentationControllerDidChangeSelectedDetentIdentifier(self)
    }

    // MARK: @generated stubs begin UISheetPresentationController
    // MARK: @generated stubs end
}

extension UISheetPresentationController {
    /// A height a sheet rests at.
    @preconcurrency @MainActor open class Detent: NSObject {
        let _identifier: UISheetPresentationController.Detent.Identifier
        let _resolver: ((any UISheetPresentationControllerDetentResolutionContext) -> CGFloat?)?

        init(_identifier: UISheetPresentationController.Detent.Identifier,
             resolver: ((any UISheetPresentationControllerDetentResolutionContext) -> CGFloat?)?) {
            self._identifier = _identifier
            self._resolver = resolver
            super.init()
        }

        open var identifier: UISheetPresentationController.Detent.Identifier { _identifier }
        open var backgroundEffect: UIVisualEffect?

        /// The full height.
        @discardableResult open class func large() -> Self {
            Detent(_identifier: .large, resolver: nil) as! Self
        }

        /// About half the full height.
        @discardableResult open class func medium() -> Self {
            Detent(_identifier: .medium, resolver: nil) as! Self
        }

        /// A height the resolver works out from the context (nil leaves the detent out).
        @preconcurrency @MainActor public static func custom(identifier: UISheetPresentationController.Detent.Identifier? = nil,
                                             resolver: @escaping (any UISheetPresentationControllerDetentResolutionContext) -> CGFloat?) -> UISheetPresentationController.Detent {
            Detent(_identifier: identifier ?? .init(rawValue: "custom." + UUID().uuidString), resolver: resolver)
        }

        /// The detent's height in a context: the sheet's height above the bottom safe area.
        @preconcurrency @MainActor public func resolvedValue(in context: any UISheetPresentationControllerDetentResolutionContext) -> CGFloat? {
            if let resolver = _resolver { return resolver(context).map { min(max(0, $0), context.maximumDetentValue) } }
            switch _identifier {
            case .large: return context.maximumDetentValue
            case .medium:
                let fraction = context.containerTraitCollection.theme._control(\.sheet).floating?.mediumFraction ?? 0.5
                return (context.maximumDetentValue * fraction).rounded()
            default: return nil
            }
        }

        // MARK: @generated stubs begin UISheetPresentationController.Detent
        // MARK: @generated stubs end
    }
}

@MainActor final class _DetentResolutionContext: NSObject, UISheetPresentationControllerDetentResolutionContext {
    let containerTraitCollection: UITraitCollection
    let maximumDetentValue: CGFloat

    init(containerTraitCollection: UITraitCollection, maximumDetentValue: CGFloat) {
        self.containerTraitCollection = containerTraitCollection
        self.maximumDetentValue = maximumDetentValue
    }
}

/// Lets the sheet's drag run alongside scroll views in it, and start only on vertical drags.
@MainActor final class _SheetGestureDelegate: NSObject, UIGestureRecognizerDelegate {
    weak var controller: UISheetPresentationController?

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
        let t = pan.translation(in: pan.view)
        return abs(t.y) >= abs(t.x)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        other.view is UIScrollView
    }
}

/// The sheet's own view: its shadow, and inside a rounded clip the presented controller's view and the grabber.
final class _SheetWrapperView: UIView {
    weak var _controller: UISheetPresentationController?
    /// Holds the presented view, clipped to the sheet's rounded corners.
    let clip = UIView()
    private let grabber = _SheetGrabberView(frame: CGRect(x: 0, y: 0, width: 36, height: 5))
    var _radius: CGFloat = 10 { didSet { if _radius != oldValue { _applyCorners() } } }
    var _allCorners = false { didSet { if _allCorners != oldValue { _applyCorners() } } }
    /// Inset from the screen's sides, a floating sheet is rounded at its bottom corners too.
    var _floats = false { didSet { if _floats != oldValue { _applyCorners() } } }
    private var _roundsAllCorners: Bool { _allCorners || _floats && frame.minX > 0.5 }
    private var _appliedAllCorners: Bool?
    var _grabberVisible = false { didSet { grabber.isHidden = !_grabberVisible } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        clip.clipsToBounds = true
        clip.frame = bounds
        addSubview(clip)
        grabber.isHidden = true
        grabber._wrapper = self
        clip.addSubview(grabber)
        _applyTheme()
        _applyCorners()
    }

    private var _style = UITheme.current._control(\.sheet)

    private func _applyTheme() {
        _style = traitCollection.theme._control(\.sheet)
        _style.shadow.apply(to: layer)
        layer.shadowOffset.height *= -1
        clip.backgroundColor = _style.background?.dynamic
        grabber.backgroundColor = _style.grabber.dynamic
        grabber.layer.cornerRadius = _style.grabberSize.height / 2
        _syncFrames()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard _style != traitCollection.theme._control(\.sheet) || previousTraitCollection?.theme != traitCollection.theme else { return }
        _applyTheme()
        _controller?._setNeedsLayout()
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    private func _applyCorners() {
        _appliedAllCorners = _roundsAllCorners
        let corners: CACornerMask = _roundsAllCorners ? [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
            : [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        for l in [layer, clip.layer] {
            l.cornerRadius = _radius
            l.maskedCorners = corners
        }
    }

    // The clip and the presented view follow the sheet's size at once, so they move with it when a frame
    // change is animated (a drag let go, a detent change) rather than at the next layout pass.
    override var frame: CGRect { didSet { if frame.size != oldValue.size { _syncFrames() } } }
    override var bounds: CGRect { didSet { if bounds.size != oldValue.size { _syncFrames() } } }

    func _syncFrames() {
        if _appliedAllCorners != _roundsAllCorners { _applyCorners() }
        if clip.frame != bounds { clip.frame = bounds }
        for content in clip.subviews where content !== grabber && content.frame != clip.bounds { content.frame = clip.bounds }
        let size = _style.grabberSize
        let pill = CGRect(x: (bounds.width - size.width) / 2, y: _style.grabberTop, width: size.width, height: size.height)
        if grabber.frame != pill { grabber.frame = pill }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        _syncFrames()
        if clip.subviews.last !== grabber { clip.bringSubviewToFront(grabber) }
    }
}

/// The grabber at the top of a sheet: a pill VoiceOver/TalkBack calls "Sheet Grabber", whose activation
/// moves the sheet to its next detent.
final class _SheetGrabberView: UIView {
    weak var _wrapper: _SheetWrapperView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityLabel = "Sheet Grabber"
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { false }

    override func accessibilityActivate() -> Bool {
        _wrapper?._controller?._cycleDetent()
        return true
    }
}

/// The status bar's content color: light while a presentation asks for it (a page sheet's black backdrop
/// reaches the top of the screen), else what the scene's `statusBarStyle` says (the top controller's
/// `preferredStatusBarStyle`, else dark content in light mode). Checked every frame, so it follows dark mode
/// changes, pushes, presentations and `setNeedsStatusBarAppearanceUpdate()`; Android hears only changes.
@MainActor enum _StatusBarContent {
    private struct Request { weak var owner: AnyObject? }
    /// Who asks for light content now. Held weakly: a controller freed without a dismissal stops counting.
    private static var requests: [ObjectIdentifier: Request] = [:]
    /// What Android was last told.
    private static var applied: Bool?

    static func set(light: Bool, for owner: AnyObject) {
        let id = ObjectIdentifier(owner)
        if light {
            guard requests[id]?.owner !== owner else { return }
            requests[id] = Request(owner: owner)
        } else {
            guard requests.removeValue(forKey: id) != nil else { return }
        }
        update()
    }

    /// Tells Android the content color, if it changed.
    static func update() {
        if requests.values.contains(where: { $0.owner == nil }) { requests = requests.filter { $0.value.owner != nil } }
        guard let service = StatusBarServices.override ?? (Platforms.current as? any StatusBarServiceProviding)?.statusBar else { return }
        let light = !requests.isEmpty || _styleIsLight
        guard light != applied else { return }
        applied = light
        service.setStatusBarContent(light: light)
    }

    private static var _styleIsLight: Bool {
        if let scene = UIApplication._shared?._scenes.first as? UIWindowScene, let manager = scene.statusBarManager {
            return manager.statusBarStyle == .lightContent
        }
        return UIStatusBarManager._style(in: _SystemBars.window) == .lightContent
    }

    /// Forgets every request (tests start from a known state).
    static func _reset() { requests = [:]; applied = nil }
}

/// The presenter shrinking back behind a full-height sheet: a scale and rounded corners, drawn only (the
/// layer's model values stay put, so the presenter's layout and safe area don't change).
@MainActor final class _PresenterEffect {
    private weak var view: UIView?
    private var progress: CGFloat = 0
    private let savedMasksToBounds: Bool
    private static let transformKey = "_uikitSheetPresenterTransform"
    private static let radiusKey = "_uikitSheetPresenterCornerRadius"
    private var shownTransform = CATransform3DIdentity
    private var shownRadius: CGFloat = 0

    init(view: UIView) {
        self.view = view
        savedMasksToBounds = view.layer.masksToBounds
        shownTransform = CATransform3DMakeAffineTransform(view.transform)
    }

    func set(progress p: CGFloat, geometry g: UISheetPresentationController._Geometry) {
        guard let view, abs(p - progress) > 0.0001 || (p == 0 && progress != 0) else { return }
        progress = p
        let layer = view.layer
        // A floating sheet behind is already drawn scaled down: the effect goes on top of that.
        let own = view.transform, base = own.b == 0 && own.c == 0 && own.a > 0 ? own.a : 1
        let h = layer.bounds.height * base, w = layer.bounds.width * base
        guard h > 0, w > 0 else { return }
        // At full progress the presenter is inset by 16 points a side, its top just under the status bar. A
        // sheet under a sheet goes to the same place, over the card behind it, never up under the status bar.
        let scale = 1 - (32 / w) * p
        let frameInWindow = view.window.map { view.convert(view.bounds, to: $0) } ?? view.frame
        let targetTop = frameInWindow.minY + (g.safe.top - frameInWindow.minY) * p
        let scaledTop = frameInWindow.minY + h * (1 - scale) / 2
        let dy = targetTop - scaledTop
        let transform = CATransform3DConcat(CATransform3DMakeScale(scale * base, scale * base, 1), CATransform3DMakeTranslation(0, dy, 0))
        let radius = max(layer.cornerRadius, 10 * p)
        layer.masksToBounds = p > 0 ? true : savedMasksToBounds
        let duration = CALayer._implicitAnimation.map { $0.duration } ?? 0
        add(Self.transformKey, "transform", from: shownTransform, to: transform, duration: duration)
        add(Self.radiusKey, "cornerRadius", from: shownRadius, to: radius, duration: duration)
        shownTransform = transform
        shownRadius = radius
    }

    private func add(_ key: String, _ path: String, from: Any, to: Any, duration: CFTimeInterval) {
        guard let layer = view?.layer else { return }
        let anim = CABasicAnimation(keyPath: path)
        // Animate from what shows now, when an animation is under way.
        anim.fromValue = duration > 0 ? from : to
        anim.toValue = to
        anim.duration = duration > 0 ? duration : 0.0001
        anim.timingFunction = CAMediaTimingFunction(name: .easeOut)
        anim.fillMode = .both
        anim.isRemovedOnCompletion = false
        layer.add(anim, forKey: key)
    }

    func remove() {
        guard let layer = view?.layer else { return }
        layer.removeAnimation(forKey: Self.transformKey)
        layer.removeAnimation(forKey: Self.radiusKey)
        layer.masksToBounds = savedMasksToBounds
    }
}
