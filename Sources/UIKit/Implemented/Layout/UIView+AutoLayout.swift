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

import UIKitPlatform

/// A constraint the layout state refers to without keeping it.
@MainActor final class _WeakConstraint {
    weak var constraint: NSLayoutConstraint?
    init(_ c: NSLayoutConstraint) { constraint = c }
}

/// A view the layout state refers to without keeping it.
@MainActor final class _WeakView {
    weak var view: UIView?
    init(_ v: UIView) { view = v }
}

/// Auto Layout state a view gets once it takes part (constraints, anchors, guides, priorities). Views
/// that never use Auto Layout don't have one.
@MainActor final class _ViewLayoutState {
    /// Constraints installed on the view (`UIView.constraints`).
    var constraints: [NSLayoutConstraint] = []
    var layoutGuides: [UILayoutGuide] = []
    var anchors: [Int: AnyObject] = [:]
    var hugging = (horizontal: UILayoutPriority.defaultLow, vertical: UILayoutPriority.defaultLow)
    var compression = (horizontal: UILayoutPriority.defaultHigh, vertical: UILayoutPriority.defaultHigh)
    var needsUpdateConstraints = false
    var semanticContentAttribute = UISemanticContentAttribute.unspecified
    var safeAreaGuide: UILayoutGuide?
    var marginsGuide: UILayoutGuide?
    var readableGuide: UILayoutGuide?
    var keyboardGuide: UIKeyboardLayoutGuide?
    var scrollContentGuide: UILayoutGuide?
    var scrollFrameGuide: UILayoutGuide?
    /// Whether some constraint names the view.
    var isReferenced = false

    // On the root of a view tree (the window, or a view without a superview):
    /// The tree's engine; dropped when the view gets a superview.
    var engine: _LayoutEngine?
    /// The tree's constraints changed since the engine last solved them.
    var engineDirty = false
    /// Scroll views' offsets that constraints depend on changed since then.
    var engineScrolled = false
    /// Constraints whose constant alone changed since then (the engine changes just those).
    var changedConstants: [_WeakConstraint] = []
    /// Views whose own engine constraints alone changed since then (their content size, or the frame their
    /// autoresizing mask turns into constraints): the engine remakes just those.
    var changedItems: [_WeakView] = []
    /// Some view in the tree needs `updateConstraints()`.
    var subtreeNeedsUpdateConstraints = false
    var solving = false

    // Set by the engine of the view's tree:
    /// Whether the view is in its tree's engine.
    var isEngineItem = false
    /// The frame the engine solved, for views that don't translate their autoresizing mask.
    var solvedFrame: CGRect?
    /// The frame and superview size the engine's autoresizing constraints were made from.
    var inputFrame: (frame: CGRect, superviewSize: CGSize)?
    /// The content size the engine last used, and the width a multi-line label was measured at.
    var usedContentSize: CGSize?
    var usedLabelWidth: CGFloat?
    /// The safe area and margins the engine last read for the view (nil if it read none).
    var usedSafeArea: UIEdgeInsets?
    var usedMargins: UIEdgeInsets?
    /// For a scroll view that a constraint crosses (between something inside it and something outside): the
    /// bounds origin (content offset) the engine solved with. Scrolling solves again.
    var solvedBoundsOrigin: CGPoint?
}

/// Auto Layout's shared state and the update-constraints pass.
@MainActor enum _AutoLayout {
    /// Set once any view uses Auto Layout: until then the view hooks do nothing.
    static var inUse = false
    /// Messages logged about constraints, newest last (kept for tests; capped).
    static var messages: [String] = []
    /// Constraints already reported as broken: each is logged once.
    static var reportedBroken = Set<String>()

    static func log(_ message: String) {
        messages.append(message)
        if messages.count > 100 { messages.removeFirst(messages.count - 100) }
        Platforms.current?.log(.error, "[LayoutConstraints] " + message)
    }

    /// Calls `updateConstraints()` (or the view controller's `updateViewConstraints()`) on the views in
    /// `view`'s tree that need it, subviews before their superviews, until none do.
    static func updateConstraints(in view: UIView) {
        // Only a pass over the whole tree clears the tree's flag: views outside `view`'s subtree
        // (`updateConstraintsIfNeeded()` or `systemLayoutSizeFitting` on a subview) still need theirs.
        let root = view._alRoot
        for _ in 0..<10 {
            if view === root { root._alStorage?.subtreeNeedsUpdateConstraints = false }
            var updated = false
            func visit(_ v: UIView) {
                for s in v.subviews { visit(s) }
                guard let state = v._alStorage, state.needsUpdateConstraints else { return }
                state.needsUpdateConstraints = false
                updated = true
                if let vc = v._viewController { vc.updateViewConstraints() } else { v.updateConstraints() }
            }
            visit(view)
            if !updated { return }
        }
    }

    /// The active constraints in `root`'s tree that position or size `item` along `axis`.
    static func constraints(affecting item: AnyObject, in root: UIView, axis: NSLayoutConstraint.Axis) -> [NSLayoutConstraint] {
        var result: [NSLayoutConstraint] = []
        func visit(_ v: UIView) {
            for c in v._alStorage?.constraints ?? [] where c._references(item) {
                let attributes = (c._first.leaves + (c._second?.leaves ?? [])).filter { $0.0 === item }.map(\.1)
                if attributes.contains(where: { _LayoutEngine.axis(of: $0) == axis }) { result.append(c) }
            }
            for s in v.subviews { visit(s) }
        }
        visit(root)
        return result
    }
}

extension UIView {
    var _alState: _ViewLayoutState {
        if let s = _alStorage { return s }
        let s = _ViewLayoutState()
        _alStorage = s
        return s
    }

    /// The topmost ancestor: the root of the view's tree, which holds its layout engine.
    var _alRoot: UIView {
        var v = self
        while let s = v.superview { v = s }
        return v
    }

    static func _alCommonAncestor(_ a: UIView, _ b: UIView) -> UIView? {
        var ancestors = Set<ObjectIdentifier>()
        var v: UIView? = a
        while let current = v { ancestors.insert(ObjectIdentifier(current)); v = current.superview }
        v = b
        while let current = v {
            if ancestors.contains(ObjectIdentifier(current)) { return current }
            v = current.superview
        }
        return nil
    }

    // MARK: Invalidation

    /// The tree's constraints changed: solve them again at the next layout pass.
    func _alSetNeedsSolve() {
        guard _AutoLayout.inUse else { return }
        let root = _alRoot
        root._alState.engineDirty = true
        root.setNeedsLayout()
    }

    /// Only the constant of an installed constraint changed: unless something else did too, the engine replaces
    /// just that constraint, without going through the whole tree (scroll-driven headers change one each frame).
    func _alConstantDidChange(_ constraint: NSLayoutConstraint) {
        guard _AutoLayout.inUse else { return }
        let root = _alRoot
        let state = root._alState
        if !state.engineDirty {
            if state.changedConstants.count < 64 { state.changedConstants.append(_WeakConstraint(constraint)) }
            else { state.engineDirty = true }
        }
        root.setNeedsLayout()
    }

    /// Only what the engine makes from this view itself changed (its content size or priorities, or the frame it
    /// translates into constraints): unless something else did too, the engine remakes just those constraints,
    /// without going through the whole tree, as iOS's engine changes just them. Hosting views that update their
    /// content (and their size) often would otherwise solve the whole window each time.
    func _alItemDidChange() {
        guard _AutoLayout.inUse else { return }
        let root = _alRoot
        let state = root._alState
        if !state.engineDirty {
            if state.changedItems.count < 256 {
                if !state.changedItems.contains(where: { $0.view === self }) { state.changedItems.append(_WeakView(self)) }
            } else {
                state.engineDirty = true
            }
        }
        root.setNeedsLayout()
    }

    /// Only a scroll view's offset changed, which fewer constraints depend on.
    func _alDidScroll() {
        guard _AutoLayout.inUse else { return }
        let root = _alRoot
        root._alState.engineScrolled = true
        root.setNeedsLayout()
    }

    func _alSetNeedsUpdateConstraints() {
        _alState.needsUpdateConstraints = true
        _AutoLayout.inUse = true
        let root = _alRoot
        root._alState.subtreeNeedsUpdateConstraints = true
        root.setNeedsLayout()
    }

    /// Solves the tree's constraints if they changed, before views apply the frames in `layoutSubviews()`.
    func _alPrepareLayout() {
        guard _AutoLayout.inUse else { return }
        let root = _alRoot
        guard let state = root._alStorage,
              state.engineDirty || state.engineScrolled || !state.changedConstants.isEmpty || !state.changedItems.isEmpty
                || state.subtreeNeedsUpdateConstraints,
              !state.solving else { return }
        state.solving = true
        defer { state.solving = false }
        if state.subtreeNeedsUpdateConstraints { _AutoLayout.updateConstraints(in: root) }
        let constants = state.engineDirty ? [] : state.changedConstants.compactMap(\.constraint)
        let items = state.engineDirty ? [] : state.changedItems.compactMap(\.view)
        // Unless the tree's constraints changed, only what was noted changes: `updateConstraints()` that remade
        // nothing (a stack view asked to, say) doesn't send the whole tree through the solver again.
        let onlyScrolled = !state.engineDirty
        state.engineDirty = false
        state.engineScrolled = false
        state.changedConstants = []
        state.changedItems = []
        let engine = state.engine ?? _LayoutEngine(root: root)
        state.engine = engine
        engine.update(onlyScrolled: onlyScrolled, changedConstants: constants, changedItems: items)
    }

    /// `layoutSubviews()`'s default: subviews that don't translate their autoresizing mask take the
    /// frames the engine solved.
    func _alApplySubviewFrames() {
        guard _AutoLayout.inUse else { return }
        for v in subviews where !v.translatesAutoresizingMaskIntoConstraints {
            guard let state = v._alStorage, state.isEngineItem, let f = state.solvedFrame else { continue }
            v._alSetFrame(f)
        }
    }

    /// Sets the frame through bounds and center, so it holds under a transform, as Auto Layout does. As on iOS,
    /// the bounds are set even when their size stays the same (views that override `bounds` to round their
    /// corners or update a shadow rely on that), the center only when it moves.
    func _alSetFrame(_ f: CGRect) {
        bounds = CGRect(origin: bounds.origin, size: f.size)
        let anchor = layer.anchorPoint
        let c = CGPoint(x: f.minX + f.width * anchor.x, y: f.minY + f.height * anchor.y)
        if center != c { center = c }
    }

    /// A frame the engine reads (autoresizing constraints, the root's size) changed.
    func _alFrameDidChange() {
        guard let state = _alStorage, state.isEngineItem, translatesAutoresizingMaskIntoConstraints || superview == nil,
              let input = state.inputFrame else { return }
        if input.frame != _alUntransformedFrame || input.superviewSize != (superview?.bounds.size ?? .zero) { _alItemDidChange() }
    }

    /// The frame without the transform, from the center and bounds: what Auto Layout reads and sets.
    var _alUntransformedFrame: CGRect {
        let size = bounds.size, anchor = layer.anchorPoint
        return CGRect(x: center.x - size.width * anchor.x, y: center.y - size.height * anchor.y, width: size.width, height: size.height)
    }

    func _alHiddenDidChange() {
        guard _AutoLayout.inUse, let stack = superview as? UIStackView else { return }
        stack._arrangedSubviewChanged(self)
    }

    func _alInvalidateIntrinsicContentSize() {
        guard _AutoLayout.inUse, let state = _alStorage, state.isEngineItem else { return }
        // Setting a label's text to what it was (each layout pass, say) needn't solve again.
        if let used = state.usedContentSize, _LayoutEngine.measure(self, labelWidth: state.usedLabelWidth) == used { return }
        _alItemDidChange()
        if let stack = superview as? UIStackView, stack.distribution == .fillProportionally { stack._arrangedSubviewChanged(self) }
    }

    /// Margins or safe area changed: guides and margin attributes read them. Unless `force`d (the keyboard
    /// moved), solves again only if the engine read insets that are now different.
    func _alInsetsDidChange(force: Bool = false) {
        guard _AutoLayout.inUse, let state = _alStorage, state.isEngineItem else { return }
        if !force {
            let safeChanged = state.usedSafeArea.map { $0 != safeAreaInsets } ?? false
            let marginsChanged = state.usedMargins.map { $0 != layoutMargins } ?? false
            guard safeChanged || marginsChanged else { return }
        }
        _alSetNeedsSolve()
    }

    /// `view` was just added to this view.
    func _alDidAddSubview(_ view: UIView) {
        if type(of: view).requiresConstraintBasedLayout { view._alSetNeedsUpdateConstraints() }
        guard _AutoLayout.inUse else { return }
        var usesAutoLayout = false
        var needsUpdate = false
        func visit(_ v: UIView) {
            if let state = v._alStorage {
                state.engine = nil
                if !state.constraints.isEmpty || state.isReferenced { usesAutoLayout = true }
                if state.needsUpdateConstraints { needsUpdate = true }
            }
            for s in v.subviews { visit(s) }
        }
        visit(view)
        if needsUpdate {
            let root = _alRoot
            root._alState.subtreeNeedsUpdateConstraints = true
            root.setNeedsLayout()
        }
        if usesAutoLayout { _alSetNeedsSolve() }
    }

    /// The view is about to leave its superview: constraints between it (or its subviews) and views
    /// outside go, as on iOS, and it leaves its stack view's arrangement.
    func _alWillDetach() {
        guard _AutoLayout.inUse, let parent = superview else { return }
        if let stack = parent as? UIStackView { stack._arrangedSubviewRemoved(self) }
        var ancestor: UIView? = parent
        var deactivated = false
        while let a = ancestor {
            if let state = a._alStorage, !state.constraints.isEmpty {
                for c in state.constraints where (c._itemViews ?? []).contains(where: { $0.isDescendant(of: self) }) {
                    c.isActive = false
                    deactivated = true
                }
            }
            ancestor = a.superview
        }
        if _alStorage != nil { _alState.engineDirty = true }
        // Only a subtree the engine laid out changes the tree's solution: a recycled cell without
        // constraints doesn't make the whole window solve again.
        func inEngine(_ v: UIView) -> Bool {
            if v._alStorage?.isEngineItem == true { return true }
            return v.subviews.contains(where: inEngine)
        }
        if deactivated || inEngine(self) { parent._alSetNeedsSolve() }
    }

    // MARK: Members behind the public API

    func _alAnchor<A: AnyObject>(_ attribute: NSLayoutConstraint.Attribute, _ make: (_LayoutAnchorRef) -> A) -> A {
        let state = _alState
        if let a = state.anchors[attribute.rawValue] as? A { return a }
        let a = make(_LayoutAnchorRef(item: self, attribute: attribute))
        state.anchors[attribute.rawValue] = a
        return a
    }

    func _alSystemGuide(_ kind: UILayoutGuide._System) -> UILayoutGuide {
        let state = _alState
        switch kind {
        case .safeArea:
            if let g = state.safeAreaGuide { return g }
            state.safeAreaGuide = UILayoutGuide(_system: .safeArea, owner: self)
            return state.safeAreaGuide!
        case .margins:
            if let g = state.marginsGuide { return g }
            state.marginsGuide = UILayoutGuide(_system: .margins, owner: self)
            return state.marginsGuide!
        case .readableContent:
            if let g = state.readableGuide { return g }
            state.readableGuide = UILayoutGuide(_system: .readableContent, owner: self)
            return state.readableGuide!
        case .keyboard:
            if let g = state.keyboardGuide { return g }
            let g = UIKeyboardLayoutGuide(_system: .keyboard, owner: self)
            state.keyboardGuide = g
            _KeyboardFrames.track(self)
            return g
        case .scrollContent:
            if let g = state.scrollContentGuide { return g }
            state.scrollContentGuide = UILayoutGuide(_system: .scrollContent, owner: self)
            return state.scrollContentGuide!
        case .scrollFrame:
            if let g = state.scrollFrameGuide { return g }
            state.scrollFrameGuide = UILayoutGuide(_system: .scrollFrame, owner: self)
            return state.scrollFrameGuide!
        }
    }

    func _alAddLayoutGuide(_ guide: UILayoutGuide) {
        if let owner = guide._owningView, owner !== self { owner._alRemoveLayoutGuide(guide) }
        _AutoLayout.inUse = true
        let state = _alState
        guard !state.layoutGuides.contains(where: { $0 === guide }) else { return }
        state.layoutGuides.append(guide)
        guide._owningView = self
    }

    func _alRemoveLayoutGuide(_ guide: UILayoutGuide) {
        guard let state = _alStorage, state.layoutGuides.contains(where: { $0 === guide }) else { return }
        // Constraints on the guide go with it.
        var ancestor: UIView? = self
        while let a = ancestor {
            for c in a._alStorage?.constraints ?? [] where c._references(guide) { c.isActive = false }
            ancestor = a.superview
        }
        state.layoutGuides.removeAll { $0 === guide }
        guide._owningView = nil
        guide._solvedFrame = nil
    }

    func _alPriority(_ hugging: Bool, _ axis: NSLayoutConstraint.Axis) -> UILayoutPriority {
        guard let state = _alStorage else { return hugging ? .defaultLow : .defaultHigh }
        let pair = hugging ? state.hugging : state.compression
        return axis == .horizontal ? pair.horizontal : pair.vertical
    }

    func _alSetPriority(_ priority: UILayoutPriority, _ hugging: Bool, _ axis: NSLayoutConstraint.Axis) {
        guard _alPriority(hugging, axis) != priority else { return }
        let state = _alState
        switch (hugging, axis) {
        case (true, .horizontal): state.hugging.horizontal = priority
        case (true, .vertical): state.hugging.vertical = priority
        case (false, .horizontal): state.compression.horizontal = priority
        case (false, .vertical): state.compression.vertical = priority
        }
        if state.isEngineItem { _alItemDidChange() }
    }

    /// `systemLayoutSizeFitting`: solves the view's own subtree in a separate engine, with the target
    /// size as constraints of the given priorities, and returns the view's size.
    func _alFittingSize(_ target: CGSize, _ horizontal: UILayoutPriority, _ vertical: UILayoutPriority) -> CGSize {
        if _AutoLayout.inUse { _AutoLayout.updateConstraints(in: self) }
        let engine = _LayoutEngine(root: self, fitting: .init(size: target, horizontal: horizontal, vertical: vertical))
        return engine.fittingSize()
    }

    var _alEffectiveLayoutDirection: UIUserInterfaceLayoutDirection {
        switch _alStorage?.semanticContentAttribute ?? .unspecified {
        case .forceRightToLeft: return .rightToLeft
        case .forceLeftToRight, .playback, .spatial: return .leftToRight
        case .unspecified: return traitCollection.layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
        }
    }

    // MARK: Fitting sizes and the no-metric value

    public class var noIntrinsicMetric: CGFloat { -1 }
    public class var layoutFittingCompressedSize: CGSize { CGSize(width: 0, height: 0) }
    public class var layoutFittingExpandedSize: CGSize { CGSize(width: 10_000_000, height: 10_000_000) }
}
