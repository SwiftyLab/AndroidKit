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

@preconcurrency @MainActor open class UIView: UIResponder, UITraitChangeObservable, UIAppearance, UIAppearanceContainer, UIDynamicItem, UITraitEnvironment, UICoordinateSpace, UIFocusItem, UIFocusEnvironment, UIFocusItemContainer, UIAccessibilityIdentification, UIPopoverPresentationControllerSourceItem, UILargeContentViewerItem {

    // MARK: Init

    public init(frame: CGRect) {
        let layerType = (type(of: self).layerClass as? CALayer.Type) ?? CALayer.self
        _layer = layerType.init()
        super.init()
        _layer.delegate = self
        _layer.contentsScale = UIScreen.main.scale
        _layer.frame = frame
        if _Appearance.isMakingProxy { _Appearance.madeWhileMakingProxy(self) }
    }

    /// Views can't be decoded on Android (there are no storyboards or nibs): this makes an empty view.
    public required init?(coder: NSCoder) {
        let layerType = (type(of: self).layerClass as? CALayer.Type) ?? CALayer.self
        _layer = layerType.init()
        super.init()
        _layer.delegate = self
        _layer.contentsScale = UIScreen.main.scale
    }

    public override convenience init() { self.init(frame: .zero) }

    // MARK: Layer

    private let _layer: CALayer
    open var layer: CALayer { _layer }
    open class var layerClass: AnyClass { CALayer.self }

    // MARK: Geometry

    open var frame: CGRect {
        get { _layer.frame }
        set {
            let old = _layer.bounds.size, oldPosition = _layer.position
            _layer.frame = newValue
            _boundsSizeChanged(from: old)
            if _layer.position != oldPosition { _positionChanged() }
            _alFrameDidChange()
            if preservesSuperviewLayoutMargins { _layoutMarginsMayHaveChanged() }
        }
    }

    open var bounds: CGRect {
        get { _layer.bounds }
        set {
            let old = _layer.bounds.size
            _layer.bounds = newValue
            _boundsSizeChanged(from: old)
            _alFrameDidChange()
        }
    }

    open var center: CGPoint {
        get { _layer.position }
        set {
            let oldPosition = _layer.position
            _layer.position = newValue
            if newValue != oldPosition { _positionChanged() }
            _alFrameDidChange()
            if preservesSuperviewLayoutMargins { _layoutMarginsMayHaveChanged() }
        }
    }

    open var transform: CGAffineTransform {
        get { _layer.affineTransform() }
        set { _layer.setAffineTransform(newValue) }
    }

    open var transform3D: CATransform3D {
        get { _layer.transform }
        set { _layer.transform = newValue }
    }

    open var contentScaleFactor: CGFloat {
        get { _layer.contentsScale }
        set { _layer.contentsScale = newValue; setNeedsDisplay() }
    }

    /// The view moved in its superview. As on iOS, a move that changes its safe area (out from under a bar, say)
    /// lays it out again, which tells it the safe area changed; a size change lays it out anyway.
    private func _positionChanged() {
        guard window != nil, !_layer.needsLayout(), safeAreaInsets != _lastSafeArea else { return }
        setNeedsLayout()
    }

    /// The bounds' size changed (through `frame` or `bounds`). `UIScrollView` overrides it.
    func _boundsSizeChanged(from old: CGSize) {
        let new = _layer.bounds.size
        guard new != old else { return }
        if autoresizesSubviews { for v in _subviews { v._autoresize(superviewSizeChange: old, to: new) } }
        if contentMode == .redraw { setNeedsDisplay() }
        setNeedsLayout()
        if preservesSuperviewLayoutMargins { _layoutMarginsMayHaveChanged() }
        for v in _subviews where v.preservesSuperviewLayoutMargins { v._layoutMarginsMayHaveChanged() }
    }

    /// Applies `autoresizingMask` after the superview's size changed.
    private func _autoresize(superviewSizeChange old: CGSize, to new: CGSize) {
        let mask = autoresizingMask
        guard !mask.isEmpty else { return }
        var f = frame
        func adjust(_ origin: inout CGFloat, _ size: inout CGFloat, oldTotal: CGFloat, newTotal: CGFloat,
                    flexibleStart: Bool, flexibleSize: Bool, flexibleEnd: Bool) {
            let delta = newTotal - oldTotal
            let end = oldTotal - origin - size
            var parts: CGFloat = 0
            if flexibleStart { parts += origin }
            if flexibleSize { parts += size }
            if flexibleEnd { parts += end }
            guard delta != 0, flexibleStart || flexibleSize || flexibleEnd else { return }
            // Share the change among the flexible parts in proportion to their sizes (equally if all are 0).
            let count = CGFloat([flexibleStart, flexibleSize, flexibleEnd].filter { $0 }.count)
            func share(_ part: CGFloat) -> CGFloat { parts > 0 ? delta * part / parts : delta / count }
            if flexibleStart { origin += share(origin) }
            if flexibleSize { size += share(size) }
        }
        adjust(&f.origin.x, &f.size.width, oldTotal: old.width, newTotal: new.width,
               flexibleStart: mask.contains(.flexibleLeftMargin), flexibleSize: mask.contains(.flexibleWidth),
               flexibleEnd: mask.contains(.flexibleRightMargin))
        adjust(&f.origin.y, &f.size.height, oldTotal: old.height, newTotal: new.height,
               flexibleStart: mask.contains(.flexibleTopMargin), flexibleSize: mask.contains(.flexibleHeight),
               flexibleEnd: mask.contains(.flexibleBottomMargin))
        frame = f
    }

    open var autoresizingMask: UIView.AutoresizingMask = [] {
        didSet { if _alStorage?.isEngineItem == true { _alItemDidChange() } }
    }
    open var autoresizesSubviews = true
    open var translatesAutoresizingMaskIntoConstraints = true {
        didSet { if oldValue != translatesAutoresizingMaskIntoConstraints, _alStorage != nil { _alSetNeedsSolve() } }
    }

    // MARK: Appearance

    private var _backgroundColor: UIColor?
    open var backgroundColor: UIColor? {
        get { _backgroundColor }
        set {
            _backgroundColor = newValue
            _layer.backgroundColor = newValue?.resolvedColor(with: traitCollection).cgColor
            _appearanceDidSet(.backgroundColor, newValue) { $0.backgroundColor = $1 }
        }
    }

    open var alpha: CGFloat {
        get { CGFloat(_layer.opacity) }
        set { _layer.opacity = Float(newValue) }
    }

    open var isHidden: Bool {
        get { _layer.isHidden }
        set {
            guard newValue != _layer.isHidden else { return }
            _layer.isHidden = newValue
            _alHiddenDidChange()
        }
    }

    open var clipsToBounds: Bool {
        get { _layer.masksToBounds }
        set { _layer.masksToBounds = newValue }
    }

    open var isOpaque = true
    open var tag = 0
    open var accessibilityIdentifier: String? { didSet { _AccessibilityTree.setNeedsUpdate() } }
    open var isUserInteractionEnabled = true
    /// The interactions attached with `addInteraction(_:)` (Interaction/UIView+Interactions.swift).
    var _interactions: [any UIInteraction] = []
    open var isMultipleTouchEnabled = false
    open var isExclusiveTouch = false

    open var contentMode: UIView.ContentMode = .scaleToFill {
        didSet { _layer.needsDisplayOnBoundsChange = contentMode == .redraw }
    }

    open var mask: UIView? {
        didSet { _layer.mask = mask?.layer }
    }

    // MARK: Appearance proxies (Appearance.swift)

    public class func appearance() -> Self { _appearanceProxy() }
    public class func appearance(for trait: UITraitCollection) -> Self { _appearanceProxy(trait: trait) }
    public class func appearance(for trait: UITraitCollection, whenContainedInInstancesOf containerTypes: [any UIAppearanceContainer.Type]) -> Self {
        _appearanceProxy(trait: trait, containers: containerTypes)
    }
    public class func appearance(whenContainedInInstancesOf containerTypes: [any UIAppearanceContainer.Type]) -> Self {
        _appearanceProxy(containers: containerTypes)
    }
    /// Which of the properties proxies can set were set on the view itself, and for setter methods, with which
    /// parameters.
    var _appearanceFlags = _AppearanceFlags()
    /// Whether appearance proxies leave the view alone: a view that stands in for something that isn't a UIKit view
    /// on iOS (SwiftUI's text), which an app's `UILabel.appearance()` doesn't reach there.
    package var _ignoresAppearanceProxies = false
    var _appearanceKeys: [_AppearanceKey] = []

    // MARK: Tint

    private var _tintColor: UIColor?
    /// The tint before dimming: the view's own, else its superview's.
    package var _undimmedTintColor: UIColor { _tintColor ?? superview?._undimmedTintColor ?? UIColor.tintColor }
    open var tintColor: UIColor! {
        get { _effectiveTintAdjustmentMode == .dimmed ? _TintDimming.dimmed(_undimmedTintColor) : _undimmedTintColor }
        set {
            _tintColor = newValue
            _tintColorChanged()
            _appearanceDidSet(.tintColor, newValue) { $0.tintColor = $1 }
        }
    }
    /// `.automatic` follows the superview; a window's content is dimmed while a sheet, alert or popover covers it
    /// (see `_TintDimming` in UIView+Extras.swift).
    /// Reads the effective mode: the first that isn't `.automatic` from the view up, else `.normal`.
    open var tintAdjustmentMode: UIView.TintAdjustmentMode {
        get { _effectiveTintAdjustmentMode }
        set {
            let old = _effectiveTintAdjustmentMode
            _tintAdjustmentMode = newValue
            if old != _effectiveTintAdjustmentMode { _tintColorChanged(all: true) }
        }
    }
    var _tintAdjustmentMode: UIView.TintAdjustmentMode = .automatic
    open func tintColorDidChange() {}

    /// Tells the view and the subviews whose tint follows it that the tint changed (`all`: every subview whose
    /// tint or adjustment mode follows it, as when dimming changes).
    func _tintColorChanged(all: Bool) {
        tintColorDidChange()
        for v in _subviews where v._tintColor == nil || (all && v._tintAdjustmentMode == .automatic) { v._tintColorChanged(all: all) }
    }

    private func _tintColorChanged() {
        tintColorDidChange()
        for v in _subviews where v._tintColor == nil { v._tintColorChanged() }
    }

    // MARK: Hierarchy

    private var _subviews: [UIView] = []
    open var subviews: [UIView] { _subviews }
    open private(set) weak var superview: UIView?
    /// The controller whose `view` this is: the next responder.
    weak var _viewController: UIViewController?

    open var window: UIWindow? {
        var v: UIView? = self
        while let current = v {
            if let w = current as? UIWindow { return w }
            v = current.superview
        }
        return nil
    }

    open override var next: UIResponder? { _viewController ?? superview }

    open func addSubview(_ view: UIView) { insertSubview(view, at: _subviews.count) }

    open func insertSubview(_ view: UIView, at index: Int) {
        precondition(view !== self, "UIKit: a view can't be added as its own subview")
        let oldWindow = view.window
        let newWindow = window
        if view.superview === self, let i = _subviews.firstIndex(where: { $0 === view }) {
            // Reordering within the same superview.
            _subviews.remove(at: i)
            let at = min(max(0, index), _subviews.count)
            _subviews.insert(view, at: at)
            _layer.insertSublayer(view.layer, at: UInt32(_layerIndex(forSubviewAt: at)))
            return
        }
        if oldWindow !== newWindow { view._notifyWillMove(toWindow: newWindow) }
        view.willMove(toSuperview: self)
        view._detach()
        // Moving within its window keeps a text input editing, as on iOS; leaving the window ends it. Joining
        // one keeps it too: iOS makes a text input asked to become first responder before its view is in a
        // window (a pushed screen's `viewWillAppear(_:)`) first responder once it gets there.
        defer { if oldWindow != nil && oldWindow !== newWindow { view._resignEditingAfterRemoval() } }
        let at = min(max(0, index), _subviews.count)
        _subviews.insert(view, at: at)
        view.superview = self
        _layer.insertSublayer(view.layer, at: UInt32(_layerIndex(forSubviewAt: at)))
        didAddSubview(view)
        view.didMoveToSuperview()
        if oldWindow !== newWindow { view._notifyDidMoveToWindow() }
        if view._tintColor == nil { view._tintColorChanged() }
        setNeedsLayout()
        _alDidAddSubview(view)
    }

    /// The sublayer index for a subview position: subview layers keep their order among any other sublayers.
    /// It's an index among the other sublayers, as `insertSublayer(_:at:)` takes the layer out before it puts it
    /// back: a subview moved forward lands before its new next sibling, not after it.
    private func _layerIndex(forSubviewAt index: Int) -> Int {
        let moving = _subviews[index].layer
        let sublayers = (_layer.sublayers ?? []).filter { $0 !== moving }
        if index + 1 < _subviews.count, let next = sublayers.firstIndex(where: { $0 === _subviews[index + 1].layer }) {
            return next
        }
        if index > 0, let prev = sublayers.firstIndex(where: { $0 === _subviews[index - 1].layer }) { return prev + 1 }
        return sublayers.count
    }

    open func insertSubview(_ view: UIView, belowSubview siblingSubview: UIView) {
        guard let i = _subviews.firstIndex(where: { $0 === siblingSubview }) else { return addSubview(view) }
        insertSubview(view, at: i)
    }

    open func insertSubview(_ view: UIView, aboveSubview siblingSubview: UIView) {
        guard let i = _subviews.firstIndex(where: { $0 === siblingSubview }) else { return addSubview(view) }
        insertSubview(view, at: i + 1)
    }

    open func exchangeSubview(at index1: Int, withSubviewAt index2: Int) {
        guard _subviews.indices.contains(index1), _subviews.indices.contains(index2), index1 != index2 else { return }
        let a = _subviews[index1], b = _subviews[index2]
        insertSubview(a, at: index2)
        insertSubview(b, at: index1)
    }

    open func bringSubviewToFront(_ view: UIView) {
        guard view.superview === self else { return }
        insertSubview(view, at: _subviews.count - 1)
    }

    open func sendSubviewToBack(_ view: UIView) {
        guard view.superview === self else { return }
        insertSubview(view, at: 0)
    }

    open func removeFromSuperview() {
        guard let parent = superview else { return }
        let oldWindow = window
        if oldWindow != nil { _notifyWillMove(toWindow: nil) }
        willMove(toSuperview: nil)
        parent.willRemoveSubview(self)
        _detach()
        didMoveToSuperview()
        if oldWindow != nil { _notifyDidMoveToWindow() }
        parent.setNeedsLayout()
        _resignEditingAfterRemoval()
    }

    /// Forced resigns waiting for a list to finish recycling (see `_deferringResigns`).
    private static var _deferredResignDepth = 0
    private static var _deferredResigns: [UIView] = []

    /// Runs `body`, holding back the end of editing in views it removes until it returns: a list recycling
    /// cells finishes its bookkeeping before a text field's delegate (which may reload the list) hears
    /// that editing ended.
    static func _deferringResigns<T>(_ body: () -> T) -> T {
        _deferredResignDepth += 1
        let result = body()
        _deferredResignDepth -= 1
        if _deferredResignDepth == 0, !_deferredResigns.isEmpty {
            let views = _deferredResigns
            _deferredResigns = []
            for view in views { _ = view._resignEditing(force: true) }
        }
        return result
    }

    /// A text input inside a view that left its superview (or window) stops editing; its delegate can't
    /// refuse, as on iOS.
    private func _resignEditingAfterRemoval() {
        guard let responder = UIResponder._firstResponder as? UIView, responder === self || responder.isDescendant(of: self) else { return }
        if Self._deferredResignDepth > 0 {
            if !Self._deferredResigns.contains(where: { $0 === self }) { Self._deferredResigns.append(self) }
            return
        }
        _ = _resignEditing(force: true)
    }

    private func _detach() {
        guard let parent = superview else { return }
        _alWillDetach()
        parent._subviews.removeAll { $0 === self }
        superview = nil
        _layer.removeFromSuperlayer()
    }

    private func _notifyWillMove(toWindow w: UIWindow?) {
        willMove(toWindow: w)
        _viewController?._viewWillMove(toWindow: w)
        for v in _subviews { v._notifyWillMove(toWindow: w) }
    }

    private func _notifyDidMoveToWindow(traits inherited: UITraitCollection? = nil) {
        let inWindow = window != nil
        if inWindow, !UIView._nonDrawingClasses.contains(ObjectIdentifier(type(of: self))), _layer.contents == nil {
            setNeedsDisplay()
        }
        if inWindow { _Appearance.apply(to: self) }
        didMoveToWindow()
        _viewController?._viewDidMoveToWindow()
        if _viewExtras != nil { _MotionEffects.windowChanged(self) }
        // The find bar is in the window, so it would outlive the view it searches.
        if !inWindow { for case let find as UIFindInteraction in _interactions { find.dismissFindNavigator() } }
        // Traits that changed while the view was out of the windows reach it now, as on iOS: a list that
        // was off screen during a text size change re-measures its rows when it comes back.
        var traits: UITraitCollection?
        if inWindow {
            let current = traitCollection
            traits = current
            _reportTraits(current)
        }
        for v in _subviews { v._notifyDidMoveToWindow(traits: traits) }
    }

    /// The traits `traitCollectionDidChange(_:)` last told the view about (or it first saw in a window).
    var _reportedTraits: UITraitCollection?

    /// Records the traits the view now has, telling its view controller and it when they changed since.
    func _reportTraits(_ current: UITraitCollection) {
        _TraitChanges.report(self, current)
    }
    /// Overrides and trait change registrations (UITraits.swift).
    var _traitState: _TraitState?

    open func didAddSubview(_ subview: UIView) {}
    open func willRemoveSubview(_ subview: UIView) {}
    open func willMove(toSuperview newSuperview: UIView?) {}
    open func didMoveToSuperview() {}
    open func willMove(toWindow newWindow: UIWindow?) {}
    open func didMoveToWindow() {}

    open func isDescendant(of view: UIView) -> Bool {
        var v: UIView? = self
        while let current = v {
            if current === view { return true }
            v = current.superview
        }
        return false
    }

    open func viewWithTag(_ tag: Int) -> UIView? {
        if self.tag == tag { return self }
        for v in _subviews { if let found = v.viewWithTag(tag) { return found } }
        return nil
    }

    // MARK: Layout

    open func setNeedsLayout() { _layer.setNeedsLayout() }
    open func layoutIfNeeded() {
        _alPrepareLayout()
        _layer.layoutIfNeeded()
    }
    /// The default applies the frames Auto Layout solved to subviews that don't translate their
    /// autoresizing mask, as on iOS: overrides that use Auto Layout call super.
    open func layoutSubviews() { _alApplySubviewFrames() }

    open func sizeThatFits(_ size: CGSize) -> CGSize { bounds.size }
    open func sizeToFit() {
        let size = sizeThatFits(bounds.size)
        frame = CGRect(origin: frame.origin, size: size)
    }

    open var intrinsicContentSize: CGSize { CGSize(width: -1, height: -1) }
    open func invalidateIntrinsicContentSize() {
        superview?.setNeedsLayout()
        _alInvalidateIntrinsicContentSize()
    }
    open func setNeedsUpdateConstraints() { _alSetNeedsUpdateConstraints() }
    open func updateConstraints() {}

    open func systemLayoutSizeFitting(_ targetSize: CGSize) -> CGSize {
        systemLayoutSizeFitting(targetSize, withHorizontalFittingPriority: .fittingSizeLevel, verticalFittingPriority: .fittingSizeLevel)
    }

    // Safe area and margins

    open var safeAreaInsets: UIEdgeInsets {
        guard let window else { return .zero }
        if self === window { return window._safeAreaInsets }
        // The window's, narrowed by what view controllers add: `additionalSafeAreaInsets`, navigation bars and
        // toolbars, a tab bar (see `_safeRect(in:)` in UIViewController+Navigation.swift). Safe areas follow
        // layout, not transforms.
        let safe = _safeRect(in: window)
        let mine = _untransformedRect(in: window)
        let b = window.bounds
        // Each edge's inset is at most the safe area's inset from the window on that edge: the part of a view
        // beyond the window (content scrolled off screen) isn't unsafe, or a view sized by its margins would
        // grow forever.
        var insets = UIEdgeInsets(top: min(max(0, safe.minY - b.minY), max(0, safe.minY - mine.minY)),
                                  left: min(max(0, safe.minX - b.minX), max(0, safe.minX - mine.minX)),
                                  bottom: min(max(0, b.maxY - safe.maxY), max(0, mine.maxY - safe.maxY)),
                                  right: min(max(0, b.maxX - safe.maxX), max(0, mine.maxX - safe.maxX)))
        // As on iOS, a scroll view's content doesn't see the edges of the safe area its adjusted content inset
        // already keeps it clear of: content scrolled under a bar keeps its margins (and size) as it moves.
        var v = superview
        while let current = v {
            if let scroll = current as? UIScrollView {
                let absorbed = scroll._safeAreaAdjustment
                if absorbed.top > 0 { insets.top = 0 }
                if absorbed.left > 0 { insets.left = 0 }
                if absorbed.bottom > 0 { insets.bottom = 0 }
                if absorbed.right > 0 { insets.right = 0 }
                break
            }
            v = current.superview
        }
        return insets
    }
    open func safeAreaInsetsDidChange() {}
    private var _lastSafeArea = UIEdgeInsets.zero

    /// The margins set on the view. iOS 27 starts every view at zero; a view controller's root view gets at
    /// least `systemMinimumLayoutMargins` at the sides (see `_effectiveLayoutMargins`).
    private var _layoutMargins = UIEdgeInsets.zero
    /// The margins last reported through `layoutMarginsDidChange()` (nil until then).
    private var _reportedLayoutMargins: UIEdgeInsets?
    open var layoutMargins: UIEdgeInsets {
        get { _effectiveLayoutMargins(frameOf: nil) }
        set {
            _layoutMargins = newValue
            _layoutMarginsMayHaveChanged(force: true)
        }
    }
    open var directionalLayoutMargins: NSDirectionalEdgeInsets {
        get {
            let m = layoutMargins
            return NSDirectionalEdgeInsets(top: m.top, leading: m.left, bottom: m.bottom, trailing: m.right)
        }
        set { layoutMargins = UIEdgeInsets(top: newValue.top, left: newValue.leading, bottom: newValue.bottom, right: newValue.trailing) }
    }
    open var preservesSuperviewLayoutMargins = false {
        didSet { if preservesSuperviewLayoutMargins != oldValue { _layoutMarginsMayHaveChanged() } }
    }
    open var insetsLayoutMarginsFromSafeArea = true {
        didSet { if insetsLayoutMarginsFromSafeArea != oldValue { _layoutMarginsMayHaveChanged() } }
    }

    /// The margins as iOS reports them: the margins set on the view, raised to the view controller's minimum for
    /// its root view, measured from the safe area when `insetsLayoutMarginsFromSafeArea`, and, with
    /// `preservesSuperviewLayoutMargins`, at least as far in as the superview's margins reach into the view.
    /// `frameOf` gives views' frames (the layout engine passes those it is solving); nil reads the frames, and
    /// the superview's `layoutMargins`, as they are.
    func _effectiveLayoutMargins(frameOf: ((UIView) -> CGRect)?) -> UIEdgeInsets {
        var m = _layoutMargins
        if let vc = _viewController, vc.viewRespectsSystemMinimumLayoutMargins {
            let minimum = vc.systemMinimumLayoutMargins
            m.top = max(m.top, minimum.top)
            m.left = max(m.left, minimum.leading)
            m.bottom = max(m.bottom, minimum.bottom)
            m.right = max(m.right, minimum.trailing)
        }
        if insetsLayoutMarginsFromSafeArea {
            let s = safeAreaInsets
            m = UIEdgeInsets(top: m.top + s.top, left: m.left + s.left, bottom: m.bottom + s.bottom, right: m.right + s.right)
        }
        if preservesSuperviewLayoutMargins, let superview {
            let sm = frameOf.map { superview._effectiveLayoutMargins(frameOf: $0) } ?? superview.layoutMargins
            let f = frameOf?(self) ?? frame
            let origin = superview.bounds.origin, size = frameOf?(superview).size ?? superview.bounds.size
            // How far the view's edges are in from the superview's bounds; its margins reach the superview's.
            let left = f.minX - origin.x, top = f.minY - origin.y
            let right = origin.x + size.width - f.maxX, bottom = origin.y + size.height - f.maxY
            m.left = max(m.left, sm.left - left)
            m.top = max(m.top, sm.top - top)
            m.right = max(m.right, sm.right - right)
            m.bottom = max(m.bottom, sm.bottom - bottom)
        }
        return m
    }

    /// Reports a change of the margins (they follow the safe area, the superview's margins and the view's
    /// position) to the view, its view controller, Auto Layout and subviews that preserve them.
    func _layoutMarginsMayHaveChanged(force: Bool = false) {
        let m = layoutMargins
        // Until first reported, the margins were the default (none).
        if !force, (_reportedLayoutMargins ?? .zero) == m {
            _reportedLayoutMargins = m
            return
        }
        _reportedLayoutMargins = m
        layoutMarginsDidChange()
        _viewController?.viewLayoutMarginsDidChange()
        _alInsetsDidChange()
        for v in _subviews where v.preservesSuperviewLayoutMargins { v._layoutMarginsMayHaveChanged() }
    }
    open func layoutMarginsDidChange() {}

    // MARK: Auto Layout (see Layout/UIView+AutoLayout.swift and Layout/LayoutEngine.swift)

    var _alStorage: _ViewLayoutState?

    open var constraints: [NSLayoutConstraint] { _alStorage?.constraints ?? [] }
    open func addConstraint(_ constraint: NSLayoutConstraint) { constraint._install(on: self) }
    open func addConstraints(_ constraints: [NSLayoutConstraint]) { for c in constraints { addConstraint(c) } }
    open func removeConstraint(_ constraint: NSLayoutConstraint) { if constraint._container === self { constraint.isActive = false } }
    open func removeConstraints(_ constraints: [NSLayoutConstraint]) { for c in constraints { removeConstraint(c) } }
    @discardableResult open func constraintsAffectingLayout(for axis: NSLayoutConstraint.Axis) -> [NSLayoutConstraint] {
        _AutoLayout.constraints(affecting: self, in: _alRoot, axis: axis)
    }

    open var layoutGuides: [UILayoutGuide] { _alStorage?.layoutGuides ?? [] }
    open func addLayoutGuide(_ layoutGuide: UILayoutGuide) { _alAddLayoutGuide(layoutGuide) }
    open func removeLayoutGuide(_ layoutGuide: UILayoutGuide) { _alRemoveLayoutGuide(layoutGuide) }
    open var safeAreaLayoutGuide: UILayoutGuide { _alSystemGuide(.safeArea) }
    open var layoutMarginsGuide: UILayoutGuide { _alSystemGuide(.margins) }
    /// Approximate: the margins guide, at most 672 points wide, centred.
    open var readableContentGuide: UILayoutGuide { _alSystemGuide(.readableContent) }
    /// The part of the view the soft keyboard covers (see Layout/UIKeyboardLayoutGuide.swift).
    open var keyboardLayoutGuide: UIKeyboardLayoutGuide { _alSystemGuide(.keyboard) as! UIKeyboardLayoutGuide }
    /// Resigns the first responder if it is this view or inside it (see Text/TextEditing.swift).
    @discardableResult open func endEditing(_ force: Bool) -> Bool { _resignEditing(force: force) }

    open var leadingAnchor: NSLayoutXAxisAnchor { _alAnchor(.leading) { NSLayoutXAxisAnchor(_ref: $0) } }
    open var trailingAnchor: NSLayoutXAxisAnchor { _alAnchor(.trailing) { NSLayoutXAxisAnchor(_ref: $0) } }
    open var leftAnchor: NSLayoutXAxisAnchor { _alAnchor(.left) { NSLayoutXAxisAnchor(_ref: $0) } }
    open var rightAnchor: NSLayoutXAxisAnchor { _alAnchor(.right) { NSLayoutXAxisAnchor(_ref: $0) } }
    open var centerXAnchor: NSLayoutXAxisAnchor { _alAnchor(.centerX) { NSLayoutXAxisAnchor(_ref: $0) } }
    open var topAnchor: NSLayoutYAxisAnchor { _alAnchor(.top) { NSLayoutYAxisAnchor(_ref: $0) } }
    open var bottomAnchor: NSLayoutYAxisAnchor { _alAnchor(.bottom) { NSLayoutYAxisAnchor(_ref: $0) } }
    open var centerYAnchor: NSLayoutYAxisAnchor { _alAnchor(.centerY) { NSLayoutYAxisAnchor(_ref: $0) } }
    open var firstBaselineAnchor: NSLayoutYAxisAnchor { _alAnchor(.firstBaseline) { NSLayoutYAxisAnchor(_ref: $0) } }
    open var lastBaselineAnchor: NSLayoutYAxisAnchor { _alAnchor(.lastBaseline) { NSLayoutYAxisAnchor(_ref: $0) } }
    open var widthAnchor: NSLayoutDimension { _alAnchor(.width) { NSLayoutDimension(_ref: $0) } }
    open var heightAnchor: NSLayoutDimension { _alAnchor(.height) { NSLayoutDimension(_ref: $0) } }

    @discardableResult open func contentHuggingPriority(for axis: NSLayoutConstraint.Axis) -> UILayoutPriority { _alPriority(true, axis) }
    open func setContentHuggingPriority(_ priority: UILayoutPriority, for axis: NSLayoutConstraint.Axis) { _alSetPriority(priority, true, axis) }
    @discardableResult open func contentCompressionResistancePriority(for axis: NSLayoutConstraint.Axis) -> UILayoutPriority { _alPriority(false, axis) }
    open func setContentCompressionResistancePriority(_ priority: UILayoutPriority, for axis: NSLayoutConstraint.Axis) { _alSetPriority(priority, false, axis) }

    @discardableResult open func needsUpdateConstraints() -> Bool { _alStorage?.needsUpdateConstraints ?? false }
    open func updateConstraintsIfNeeded() { _AutoLayout.updateConstraints(in: self) }
    open class var requiresConstraintBasedLayout: Bool { false }

    @discardableResult open func systemLayoutSizeFitting(_ targetSize: CGSize, withHorizontalFittingPriority horizontalFittingPriority: UILayoutPriority,
                                                         verticalFittingPriority: UILayoutPriority) -> CGSize {
        _alFittingSize(targetSize, horizontalFittingPriority, verticalFittingPriority)
    }

    open var alignmentRectInsets: UIEdgeInsets { .zero }
    @discardableResult open func alignmentRect(forFrame frame: CGRect) -> CGRect { frame.inset(by: alignmentRectInsets) }
    @discardableResult open func frame(forAlignmentRect alignmentRect: CGRect) -> CGRect {
        let i = alignmentRectInsets
        return alignmentRect.inset(by: UIEdgeInsets(top: -i.top, left: -i.left, bottom: -i.bottom, right: -i.right))
    }
    open var forFirstBaselineLayout: UIView { self }
    open var forLastBaselineLayout: UIView { self }
    @discardableResult open func forBaselineLayout() -> UIView { forLastBaselineLayout }
    open var hasAmbiguousLayout: Bool { false }
    open func exerciseAmbiguityInLayout() {}

    open var semanticContentAttribute: UISemanticContentAttribute {
        get { _alStorage?.semanticContentAttribute ?? .unspecified }
        set {
            guard newValue != semanticContentAttribute else { return }
            _alState.semanticContentAttribute = newValue
            _alSetNeedsSolve()
        }
    }
    open var effectiveUserInterfaceLayoutDirection: UIUserInterfaceLayoutDirection { _alEffectiveLayoutDirection }
    @discardableResult open class func userInterfaceLayoutDirection(for attribute: UISemanticContentAttribute) -> UIUserInterfaceLayoutDirection {
        userInterfaceLayoutDirection(for: attribute, relativeTo: UIApplication._shared?.userInterfaceLayoutDirection ?? .leftToRight)
    }
    @discardableResult open class func userInterfaceLayoutDirection(for semanticContentAttribute: UISemanticContentAttribute,
                                                                    relativeTo layoutDirection: UIUserInterfaceLayoutDirection) -> UIUserInterfaceLayoutDirection {
        switch semanticContentAttribute {
        case .forceRightToLeft: .rightToLeft
        case .forceLeftToRight, .playback, .spatial: .leftToRight
        case .unspecified: layoutDirection
        }
    }

    // MARK: CALayerDelegate

    open func layoutSublayers(of layer: CALayer) {
        guard layer === _layer else { return }
        // Property updates come before layout (UIView+Extras.swift).
        _PropertyUpdates.layoutWillRun(self)
        let safe = safeAreaInsets
        if safe != _lastSafeArea {
            _lastSafeArea = safe
            safeAreaInsetsDidChange()
            _viewController?.viewSafeAreaInsetsDidChange()
            _alInsetsDidChange()
        }
        // The margins follow the safe area, the view controller's minimum (its traits) and the superview's.
        _layoutMarginsMayHaveChanged()
        // Dynamic colors resolve for the view's traits while it lays out, as on iOS.
        traitCollection.performAsCurrent {
            _viewController?._updateContentUnavailableIfNeeded()
            _viewController?.viewWillLayoutSubviews()
            _alPrepareLayout()
            layoutSubviews()
            _viewController?.viewDidLayoutSubviews()
            _viewController?._layoutContentUnavailableView()
        }
        _ViewExtrasLayout.didLayout(self)
    }

    /// Classes known not to override `draw(_:)`: their views get no backing image.
    nonisolated(unsafe) static var _nonDrawingClasses = Set<ObjectIdentifier>()

    open func display(_ layer: CALayer) {
        guard !UIView._nonDrawingClasses.contains(ObjectIdentifier(type(of: self))) else { return }
        // Dynamic colors resolve for the view's traits while it draws.
        traitCollection.performAsCurrent { layer._displayByDrawing() }
    }

    open func draw(_ layer: CALayer, in ctx: CGContext) {
        UIGraphicsPushContext(ctx)
        defer { UIGraphicsPopContext() }
        UIView._defaultDrawRan = false
        ctx._isTouched = false
        draw(bounds)
        guard UIView._defaultDrawRan else { return }
        UIView._defaultDrawRan = false
        // UIView's `draw(_:)` ran. Alone (no override), nothing touched the context: the class gets no backing
        // image. An override that calls `super.draw(rect)` (as iOS code often does) and then draws keeps its
        // drawing, and its class is remembered as one that draws, whatever a given view draws.
        let type = ObjectIdentifier(type(of: self))
        if UIView._drawingClasses.contains(type) { return }
        if ctx._isTouched {
            UIView._drawingClasses.insert(type)
        } else {
            UIView._nonDrawingClasses.insert(type)
            CALayer._didNotDraw()
        }
    }

    open func layerWillDraw(_ layer: CALayer) {}
    /// Views don't animate their layers' changes outside animation blocks; inside them, the block's context
    /// makes the animations (UIView+Animation.swift).
    open func action(for layer: CALayer, forKey event: String) -> (any CAAction)? { NSNull() }

    /// Override to draw the view's contents. The default draws nothing, and UIView remembers that so
    /// views of the class don't get a backing image.
    open func draw(_ rect: CGRect) {
        // `draw(_:in:)` decides, once the override (if any) has returned, whether anything drew.
        UIView._defaultDrawRan = true
    }
    nonisolated(unsafe) static var _defaultDrawRan = false
    /// Classes whose `draw(_:)` override calls UIView's and draws too.
    nonisolated(unsafe) static var _drawingClasses = Set<ObjectIdentifier>()

    /// Printing: a formatter that prints the view's drawing (UIPrintPageRenderer.swift), and the view's drawing for it.
    @discardableResult open func viewPrintFormatter() -> UIViewPrintFormatter { UIViewPrintFormatter(_view: self) }
    /// Override to print something else. The default draws the view as it's on screen, with its subviews.
    open func draw(_ rect: CGRect, for formatter: UIViewPrintFormatter) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        layer.render(in: context)
    }

    open func setNeedsDisplay() { _layer.setNeedsDisplay() }
    open func setNeedsDisplay(_ rect: CGRect) { _layer.setNeedsDisplay(rect) }

    // MARK: Dynamics

    /// How UIKit Dynamics collides the view: its bounds rectangle unless a subclass says otherwise.
    open var collisionBoundsType: UIDynamicItemCollisionBoundsType { .rectangle }
    open var collisionBoundingPath: UIBezierPath { UIBezierPath(rect: CGRect(x: -bounds.width / 2, y: -bounds.height / 2, width: bounds.width, height: bounds.height)) }

    // MARK: Hit testing and coordinates

    open func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, alpha > 0.01, !_isInteractionBlockedByAnimation,
              self.point(inside: point, with: event) else { return nil }
        for v in _subviews.reversed() {
            if let hit = v.hitTest(v.convert(point, from: self), with: event) { return hit }
        }
        return self
    }

    open func point(inside point: CGPoint, with event: UIEvent?) -> Bool { bounds.contains(point) }

    open func convert(_ point: CGPoint, to view: UIView?) -> CGPoint { _layer.convert(point, to: (view ?? window)?.layer) }
    open func convert(_ point: CGPoint, from view: UIView?) -> CGPoint { _layer.convert(point, from: (view ?? window)?.layer) }
    open func convert(_ rect: CGRect, to view: UIView?) -> CGRect { _layer.convert(rect, to: (view ?? window)?.layer) }
    open func convert(_ rect: CGRect, from view: UIView?) -> CGRect { _layer.convert(rect, from: (view ?? window)?.layer) }

    // UICoordinateSpace: views convert directly; any other space (a screen's) is the window's.
    open func convert(_ point: CGPoint, to coordinateSpace: any UICoordinateSpace) -> CGPoint {
        convert(point, to: coordinateSpace as? UIView)
    }
    open func convert(_ point: CGPoint, from coordinateSpace: any UICoordinateSpace) -> CGPoint {
        convert(point, from: coordinateSpace as? UIView)
    }
    open func convert(_ rect: CGRect, to coordinateSpace: any UICoordinateSpace) -> CGRect {
        convert(rect, to: coordinateSpace as? UIView)
    }
    open func convert(_ rect: CGRect, from coordinateSpace: any UICoordinateSpace) -> CGRect {
        convert(rect, from: coordinateSpace as? UIView)
    }

    // MARK: Focus and large content viewer
    // The focus system's defaults (Interaction/Focus) and UILargeContentViewerItem's (App/LargeContentViewer.swift).

    open var canBecomeFocused: Bool { _focusDefaultCanBecomeFocused }
    open var focusEffect: UIFocusEffect? { get { _focusEffectValue } set { _focusEffectValue = newValue } }
    open var focusGroupIdentifier: String? { get { _focusGroupIdentifierValue } set { _focusGroupIdentifierValue = newValue } }
    open var focusGroupPriority: UIFocusGroupPriority { get { _focusGroupPriorityValue } set { _focusGroupPriorityValue = newValue } }
    @preconcurrency @MainActor public var isFocused: Bool { _FocusEngine.isFocused(self) }
    @preconcurrency @MainActor public func contains(_ environment: any UIFocusEnvironment) -> Bool { _FocusEngine.environment(self, contains: environment) }
    open var coordinateSpace: any UICoordinateSpace { self }
    open func focusItems(in rect: CGRect) -> [any UIFocusItem] { _focusItems(in: rect) }
    open func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {}
    open var focusItemContainer: (any UIFocusItemContainer)? { self }
    open var parentFocusEnvironment: (any UIFocusEnvironment)? { _focusParentEnvironment }
    open var preferredFocusEnvironments: [any UIFocusEnvironment] { [] }
    open func setNeedsFocusUpdate() { _FocusEngine.setNeedsFocusUpdate(self) }
    open func shouldUpdateFocus(in context: UIFocusUpdateContext) -> Bool { true }
    open func updateFocusIfNeeded() { _FocusEngine.updateFocusIfNeeded(self) }
    open var showsLargeContentViewer: Bool { get { _largeContent("shows") ?? false } set { _setLargeContent("shows", newValue) } }
    open var largeContentTitle: String? { get { _largeContent("title") ?? _largeContentDefaultTitle } set { _setLargeContent("title", newValue) } }
    open var largeContentImage: UIImage? { get { _largeContent("image") ?? _largeContentDefaultImage } set { _setLargeContent("image", newValue) } }
    open var scalesLargeContentImage: Bool { get { _largeContent("scales") ?? false } set { _setLargeContent("scales", newValue) } }
    open var largeContentImageInsets: UIEdgeInsets { get { _largeContent("insets") ?? .zero } set { _setLargeContent("insets", newValue) } }
    /// Stored for apps that set it; Android's color inversion inverts the whole screen, images included.
    open var accessibilityIgnoresInvertColors: Bool { get { _ax("ignoresInvertColors") ?? false } set { _axSet("ignoresInvertColors", newValue) } }

    // MARK: Gestures

    private var _gestureRecognizers: [UIGestureRecognizer] = []
    open var gestureRecognizers: [UIGestureRecognizer]? {
        get { _gestureRecognizers.isEmpty ? nil : _gestureRecognizers }
        set {
            for g in _gestureRecognizers { g._view = nil }
            _gestureRecognizers = []
            for g in newValue ?? [] { addGestureRecognizer(g) }
        }
    }

    open func addGestureRecognizer(_ gestureRecognizer: UIGestureRecognizer) {
        gestureRecognizer.view?.removeGestureRecognizer(gestureRecognizer)
        _gestureRecognizers.append(gestureRecognizer)
        gestureRecognizer._view = self
    }

    open func removeGestureRecognizer(_ gestureRecognizer: UIGestureRecognizer) {
        _gestureRecognizers.removeAll { $0 === gestureRecognizer }
        if gestureRecognizer.view === self { gestureRecognizer._view = nil }
    }

    /// Asked before a recognizer on this view, or on an ancestor while a touch is in this view, leaves
    /// `possible` to begin; return false to make it fail. `UIScrollView` overrides it.
    @discardableResult open func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool { true }

    // MARK: Traits

    open var overrideUserInterfaceStyle: UIUserInterfaceStyle = .unspecified {
        didSet { if oldValue != overrideUserInterfaceStyle { _TraitChanges.setNeedsUpdate() } }
    }
    /// Inherited from the view controller, superview or scene, with the view's overrides (UITraits.swift).
    open var traitCollection: UITraitCollection { _viewExtras?.hasContentSizeLimits == true ? _limitingContentSize(_resolvedTraitCollection) : _resolvedTraitCollection }
    open func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {}

    open var restorationIdentifier: String?
    open func encodeRestorableState(with coder: NSCoder) {}
    open func decodeRestorableState(with coder: NSCoder) {}

    // MARK: Snapshots, motion effects, hover, property updates, corners (UIView+Extras.swift)

    /// What few views use: motion effects, a hover style, a corner configuration, property updates.
    var _viewExtras: _ViewExtras?
    /// Every view gets one `updateProperties()` before its first layout.
    var _didInitialPropertyUpdate = false
    var _extras: _ViewExtras {
        if let extras = _viewExtras { return extras }
        let extras = _ViewExtras()
        _viewExtras = extras
        return extras
    }

    /// Stored; layers are always cleared before `draw(_:)` here.
    open var clearsContextBeforeDrawing: Bool { get { _viewExtras?.clearsContextBeforeDrawing ?? true } set { _extras.clearsContextBeforeDrawing = newValue } }
    open var motionEffects: [UIMotionEffect] {
        get { _viewExtras?.motionEffects ?? [] }
        set { _MotionEffects.set(newValue, on: self) }
    }
    open func addMotionEffect(_ effect: UIMotionEffect) { _MotionEffects.add(effect, to: self) }
    open func removeMotionEffect(_ effect: UIMotionEffect) { _MotionEffects.remove(effect, from: self) }
    /// Drawn when a mouse or stylus hovers over the view (Interaction/UIHover.swift).
    open var hoverStyle: UIHoverStyle? {
        get { _viewExtras?.hoverStyle }
        set { _extras.hoverStyle = newValue; _HoverRouter.shared.styleChanged(on: self) }
    }
    @discardableResult open func effectiveRadius(corner: UIRectCorner) -> CGFloat { _effectiveCornerRadius(corner) }


    /// Limits on the content size category in the view's traits, and its subviews'.
    open var minimumContentSizeCategory: UIContentSizeCategory? {
        get { _viewExtras?.minimumContentSizeCategory }
        set { _extras.minimumContentSizeCategory = newValue; _TraitChanges.setNeedsUpdate(); setNeedsLayout() }
    }
    open var maximumContentSizeCategory: UIContentSizeCategory? {
        get { _viewExtras?.maximumContentSizeCategory }
        set { _extras.maximumContentSizeCategory = newValue; _TraitChanges.setNeedsUpdate(); setNeedsLayout() }
    }
    open var appliedContentSizeCategoryLimitsDescription: String { _contentSizeLimitsDescription }

    @discardableResult open func snapshotView(afterScreenUpdates afterUpdates: Bool) -> UIView? { _snapshotView(afterScreenUpdates: afterUpdates) }
    @discardableResult open func resizableSnapshotView(from rect: CGRect, afterScreenUpdates afterUpdates: Bool, withCapInsets capInsets: UIEdgeInsets) -> UIView? {
        _resizableSnapshotView(from: rect, afterScreenUpdates: afterUpdates, withCapInsets: capInsets)
    }
    @discardableResult open func drawHierarchy(in rect: CGRect, afterScreenUpdates afterUpdates: Bool) -> Bool {
        _drawHierarchy(in: rect, afterScreenUpdates: afterUpdates)
    }

    /// Marks the view for `updateProperties()`, which runs before its next layout.
    open func setNeedsUpdateProperties() { _PropertyUpdates.setNeedsUpdate(self) }
    /// Override to set properties from the view's state; `@Observable` objects read here invalidate it when
    /// they change.
    open func updateProperties() {}
    open func updatePropertiesIfNeeded() { _PropertyUpdates.updateIfNeeded(self) }

    // MARK: @generated stubs begin UIView
    // MARK: @generated stubs end
}

extension UIView: CALayerDelegate {}
