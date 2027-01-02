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


/// Lays out its arranged subviews in a row or column with Auto Layout: it makes the constraints for its
/// axis, distribution, alignment and spacing, as UIKit's stack view does, and remakes them in
/// `updateConstraints()` when any of those or the arrangement changes. Hidden arranged views collapse to
/// zero size along the axis, without spacing.
///
/// `isBaselineRelativeArrangement` is stored but ignored: spacing in vertical stacks is always measured
/// between frames, not baselines. Baseline alignment uses the approximate baselines described in
/// docs/uikit/layout-and-gestures.md, "Auto Layout".
@preconcurrency @MainActor open class UIStackView: UIView {
    private var _arranged: [UIView] = []
    private var _customSpacing: [ObjectIdentifier: CGFloat] = [:]
    private var _arrangementConstraints: [NSLayoutConstraint] = []
    private var _spacingGuides: [UILayoutGuide] = []
    private var _needsArrangement = false

    public override init(frame: CGRect) {
        super.init(frame: frame)
    }

    public required init(coder: NSCoder) {
        super.init(coder: coder)!
    }

    public convenience init(arrangedSubviews views: [UIView]) {
        self.init(frame: .zero)
        for v in views { addArrangedSubview(v) }
    }

    // MARK: Configuration

    open var axis: NSLayoutConstraint.Axis = .horizontal { didSet { if axis != oldValue { _setNeedsArrangement() } } }
    open var distribution: UIStackView.Distribution = .fill { didSet { if distribution != oldValue { _setNeedsArrangement() } } }
    open var alignment: UIStackView.Alignment = .fill { didSet { if alignment != oldValue { _setNeedsArrangement() } } }
    open var spacing: CGFloat = 0 { didSet { if spacing != oldValue { _setNeedsArrangement() } } }
    /// Stored, but spacing is always between frames (see the class comment).
    open var isBaselineRelativeArrangement = false
    open var isLayoutMarginsRelativeArrangement = false { didSet { if isLayoutMarginsRelativeArrangement != oldValue { _setNeedsArrangement() } } }

    public class var spacingUseDefault: CGFloat { CGFloat(Float.greatestFiniteMagnitude) }
    public class var spacingUseSystem: CGFloat { CGFloat(Float.leastNormalMagnitude) }

    @discardableResult open func customSpacing(after arrangedSubview: UIView) -> CGFloat {
        _customSpacing[ObjectIdentifier(arrangedSubview)] ?? UIStackView.spacingUseDefault
    }

    open func setCustomSpacing(_ spacing: CGFloat, after arrangedSubview: UIView) {
        _customSpacing[ObjectIdentifier(arrangedSubview)] = spacing == UIStackView.spacingUseDefault ? nil : spacing
        _setNeedsArrangement()
    }

    // MARK: Arranged subviews

    open var arrangedSubviews: [UIView] { _arranged }

    open func addArrangedSubview(_ view: UIView) {
        insertArrangedSubview(view, at: _arranged.count)
    }

    /// Adds `view` as a subview too if it isn't one.
    open func insertArrangedSubview(_ view: UIView, at stackIndex: Int) {
        guard view !== self else { return }
        precondition(stackIndex >= 0 && stackIndex <= _arranged.count,
                     "UIKit: arranged subview index \(stackIndex) is out of bounds: it can be 0 through \(_arranged.count)")
        _arranged.removeAll { $0 === view }
        _arranged.insert(view, at: min(max(0, stackIndex), _arranged.count))
        view.translatesAutoresizingMaskIntoConstraints = false
        if view.superview !== self { addSubview(view) }
        _setNeedsArrangement()
    }

    /// Takes `view` out of the arrangement; it stays a subview, as on iOS.
    open func removeArrangedSubview(_ view: UIView) {
        guard _arranged.contains(where: { $0 === view }) else { return }
        _arranged.removeAll { $0 === view }
        _customSpacing[ObjectIdentifier(view)] = nil
        _setNeedsArrangement()
    }

    /// An arranged subview left the stack view (`removeFromSuperview()`).
    func _arrangedSubviewRemoved(_ view: UIView) { removeArrangedSubview(view) }

    /// An arranged subview was hidden or shown, or its content size changed.
    func _arrangedSubviewChanged(_ view: UIView) {
        if _arranged.contains(where: { $0 === view }) { _setNeedsArrangement() }
    }

    private func _setNeedsArrangement() {
        _needsArrangement = true
        setNeedsUpdateConstraints()
    }

    open override func updateConstraints() {
        if _needsArrangement { _arrange() }
        super.updateConstraints()
    }

    open override var forFirstBaselineLayout: UIView {
        _arranged.first { !$0.isHidden }?.forFirstBaselineLayout ?? self
    }

    open override var forLastBaselineLayout: UIView {
        (axis == .vertical ? _arranged.last { !$0.isHidden } : _arranged.first { !$0.isHidden })?.forLastBaselineLayout ?? self
    }

    // MARK: Constraints

    private func _spacing(after view: UIView) -> CGFloat {
        var s = _customSpacing[ObjectIdentifier(view)] ?? spacing
        if s == UIStackView.spacingUseDefault { s = spacing }
        return s == UIStackView.spacingUseSystem ? _systemSpacing : s
    }

    /// Remakes the arrangement's constraints (UIKit's "UISV-" constraints).
    private func _arrange() {
        _needsArrangement = false
        let previous = _arrangementConstraints
        if !_spacingGuides.isEmpty {
            NSLayoutConstraint.deactivate(previous.filter { c in _spacingGuides.contains { c._references($0) } })
            for g in _spacingGuides { removeLayoutGuide(g) }
            _spacingGuides = []
        }

        let horizontal = axis == .horizontal
        let lead: NSLayoutConstraint.Attribute = horizontal ? .leading : .top
        let trail: NSLayoutConstraint.Attribute = horizontal ? .trailing : .bottom
        let size: NSLayoutConstraint.Attribute = horizontal ? .width : .height
        let center: NSLayoutConstraint.Attribute = horizontal ? .centerX : .centerY
        let crossLead: NSLayoutConstraint.Attribute = horizontal ? .top : .leading
        let crossTrail: NSLayoutConstraint.Attribute = horizontal ? .bottom : .trailing
        let crossSize: NSLayoutConstraint.Attribute = horizontal ? .height : .width
        let crossCenter: NSLayoutConstraint.Attribute = horizontal ? .centerY : .centerX
        let canvas: AnyObject = isLayoutMarginsRelativeArrangement ? layoutMarginsGuide : self

        var cs: [NSLayoutConstraint] = []
        func add(_ a: AnyObject, _ aa: NSLayoutConstraint.Attribute, _ relation: NSLayoutConstraint.Relation = .equal,
                 _ b: AnyObject? = nil, _ ba: NSLayoutConstraint.Attribute = .notAnAttribute, multiplier: CGFloat = 1,
                 constant: CGFloat = 0, priority: UILayoutPriority = .required, _ name: String) {
            let c = NSLayoutConstraint(item: a, attribute: aa, relatedBy: relation, toItem: b, attribute: ba,
                                       multiplier: multiplier, constant: constant)
            c.priority = priority
            c.identifier = name
            c._origin = "UIStackView"
            cs.append(c)
        }

        let baseline = horizontal && (alignment == .firstBaseline || alignment == .lastBaseline)
        let views = _arranged.filter { $0.superview === self }
        let visible = views.filter { !$0.isHidden }
        // As on iOS, a hidden view collapses just short of required, so a required size of the app's wins
        // without a conflict; it takes no room (nor spacing) in the arrangement, sitting weakly after the visible
        // view before it (half a spacing after it when a visible view follows, else against it) or against the
        // one after it, aligned with the first visible view.
        let hiding = UILayoutPriority(999.999), weak = UILayoutPriority(50)
        for (i, v) in views.enumerated() where v.isHidden {
            add(v, size, constant: 0, priority: hiding, "UISV-hiding")
            if let before = views[..<i].last(where: { !$0.isHidden }) {
                let between = views[(i + 1)...].contains { !$0.isHidden }
                add(v, lead, .equal, before, trail, constant: between ? _spacing(after: before) / 2 : 0, priority: weak,
                    "UISV-spacing-hidden")
            } else if let after = views[(i + 1)...].first(where: { !$0.isHidden }) {
                add(after, lead, .equal, v, trail, priority: weak, "UISV-spacing-hidden")
            } else {
                add(v, lead, .equal, canvas, lead, priority: weak, "UISV-spacing-hidden")
            }
            let reference: AnyObject = visible.first ?? canvas
            switch alignment {
            case .trailing: add(v, crossTrail, .equal, reference, crossTrail, "UISV-alignment")
            case .center: add(v, crossCenter, .equal, reference, crossCenter, "UISV-alignment")
            case .fill:
                add(v, crossLead, .equal, reference, crossLead, "UISV-alignment")
                add(v, crossTrail, .equal, reference, crossTrail, "UISV-alignment")
            default: add(v, crossLead, .equal, reference, crossLead, "UISV-alignment")
            }
        }

        // The stack hugs its content where nothing else sizes it. A view with nothing sizing it (an empty
        // container) stays at zero along the axis rather than going below to let the stack shrink further.
        // iOS has no such constraint, so it stays short of required: it never conflicts with the app's.
        for v in visible { add(v, size, .greaterThanOrEqual, constant: 0, priority: hiding, "UISV-nonnegative-size") }
        add(canvas, size, constant: 0, priority: UILayoutPriority(1), "UISV-canvas-fit")
        // Across the axis, an alignment that doesn't stretch the views wraps them just above
        // `fittingSizeLevel`, as iOS's spanning guide does, so a self-sizing cell measured at a large estimate
        // still hugs them; views that size nothing there (an empty spacer) stay at zero. A baseline alignment
        // only hugs them weakly, as on iOS.
        let wraps = alignment != .fill && !baseline
        add(canvas, crossSize, constant: 0, priority: UILayoutPriority(wraps ? 51 : 1), wraps ? "UISV-spanning-fit" : "UISV-canvas-fit")
        if alignment != .fill {
            for v in visible { add(v, crossSize, constant: 0, priority: UILayoutPriority(25), "UISV-ambiguity-suppression") }
        }

        if let first = visible.first, let last = visible.last {
            add(first, lead, .equal, canvas, lead, "UISV-canvas-connection")
            add(last, trail, .equal, canvas, trail, "UISV-canvas-connection")
        }

        // Along the axis.
        let pairs = zip(visible, visible.dropFirst()).map { ($0, $1) }
        switch distribution {
        case .fill, .fillEqually, .fillProportionally:
            for (a, b) in pairs { add(b, lead, .equal, a, trail, constant: _spacing(after: a), "UISV-spacing") }
            if distribution == .fillEqually, let first = visible.first {
                for v in visible.dropFirst() { add(v, size, .equal, first, size, "UISV-fill-equally") }
            } else if distribution == .fillProportionally {
                let sizes = visible.map { v -> CGFloat in
                    let s = v.intrinsicContentSize
                    return max(0, horizontal ? s.width : s.height)
                }
                let total = sizes.reduce(0, +)
                let spacingTotal = pairs.reduce(CGFloat(0)) { $0 + _spacing(after: $1.0) }
                if total > 0 {
                    for (v, s) in zip(visible, sizes) {
                        let k = s / total
                        add(v, size, .equal, canvas, size, multiplier: k, constant: -spacingTotal * k,
                            priority: UILayoutPriority(999), "UISV-fill-proportionally")
                    }
                } else if let first = visible.first {
                    for v in visible.dropFirst() { add(v, size, .equal, first, size, "UISV-fill-equally") }
                }
            } else {
                // Ties in hugging or compression resistance: the first view stretches, the last shrinks.
                for (i, v) in visible.enumerated() {
                    add(v, size, constant: 0, priority: UILayoutPriority(Float(i + 1) / Float(visible.count + 1) * 0.5),
                        "UISV-fill-order")
                }
            }
        case .equalSpacing, .equalCentering:
            var firstGuide: UILayoutGuide?
            for (a, b) in pairs {
                let g = UILayoutGuide()
                g.identifier = distribution == .equalSpacing ? "UISV-distributing" : "UISV-centering"
                addLayoutGuide(g)
                _spacingGuides.append(g)
                let gap = _spacing(after: a)
                if distribution == .equalSpacing {
                    add(g, lead, .equal, a, trail, "UISV-distributing-edge")
                    add(g, trail, .equal, b, lead, "UISV-distributing-edge")
                    add(g, size, .greaterThanOrEqual, constant: gap, "UISV-spacing")
                } else {
                    add(b, lead, .greaterThanOrEqual, a, trail, constant: gap, "UISV-spacing")
                    add(g, lead, .equal, a, center, "UISV-distributing-edge")
                    add(g, trail, .equal, b, center, "UISV-distributing-edge")
                }
                if let firstGuide {
                    // Equal centers give way to the views' compression resistance, as on iOS: views that only
                    // just fit keep their sizes at the minimum spacing.
                    let equal = UILayoutPriority(distribution == .equalSpacing ? 999 : 149)
                    add(g, size, .equal, firstGuide, size, priority: equal, "UISV-distributing")
                } else {
                    firstGuide = g
                }
                // Cross-axis placement, so the guide's frame is determined.
                add(g, crossLead, .equal, canvas, crossLead, "UISV-distributing-edge")
                add(g, crossSize, constant: 0, "UISV-distributing-edge")
            }
        }

        // Across the axis.
        let baselineAttribute: NSLayoutConstraint.Attribute = alignment == .firstBaseline ? .firstBaseline : .lastBaseline
        for (i, v) in visible.enumerated() {
            switch alignment {
            case .leading:
                add(v, crossLead, .equal, canvas, crossLead, "UISV-alignment")
                add(v, crossTrail, .lessThanOrEqual, canvas, crossTrail, "UISV-canvas-connection")
            case .trailing:
                add(v, crossTrail, .equal, canvas, crossTrail, "UISV-alignment")
                add(v, crossLead, .greaterThanOrEqual, canvas, crossLead, "UISV-canvas-connection")
            case .center:
                add(v, crossCenter, .equal, canvas, crossCenter, "UISV-alignment")
                add(v, crossLead, .greaterThanOrEqual, canvas, crossLead, "UISV-canvas-connection")
                add(v, crossTrail, .lessThanOrEqual, canvas, crossTrail, "UISV-canvas-connection")
            case .firstBaseline where baseline, .lastBaseline where baseline:
                if i > 0 { add(v, baselineAttribute, .equal, visible[0], baselineAttribute, "UISV-alignment") }
                add(v, crossLead, .greaterThanOrEqual, canvas, crossLead, "UISV-canvas-connection")
                add(v, crossTrail, .lessThanOrEqual, canvas, crossTrail, "UISV-canvas-connection")
                // Keep the block against the top (first baseline) or bottom (last baseline).
                let edge = alignment == .firstBaseline ? crossLead : crossTrail
                add(v, edge, .equal, canvas, edge, priority: UILayoutPriority(1), "UISV-baseline-edge")
            default:
                add(v, crossLead, .equal, canvas, crossLead, "UISV-alignment")
                add(v, crossTrail, .equal, canvas, crossTrail, "UISV-alignment")
            }
        }

        // Constraints the arrangement keeps stay as they are, so hiding a view or arranging again with nothing
        // changed touches only what differs, as on iOS, rather than sending the whole tree through the solver.
        var unmatched = previous.filter(\.isActive)
        var kept: [NSLayoutConstraint] = []
        var added: [NSLayoutConstraint] = []
        for c in cs {
            if let i = unmatched.firstIndex(where: { Self._sameArrangement($0, c) }) {
                kept.append(unmatched.remove(at: i))
            } else {
                added.append(c)
            }
        }
        NSLayoutConstraint.deactivate(unmatched)
        _arrangementConstraints = kept + added
        NSLayoutConstraint.activate(added)
    }

    private static func _sameArrangement(_ a: NSLayoutConstraint, _ b: NSLayoutConstraint) -> Bool {
        a.firstItem === b.firstItem && a.secondItem === b.secondItem && a.firstAttribute == b.firstAttribute
            && a.secondAttribute == b.secondAttribute && a.relation == b.relation && a.multiplier == b.multiplier
            && a.constant == b.constant && a.priority == b.priority && a.identifier == b.identifier
    }

    // MARK: @generated stubs begin UIStackView
    // MARK: @generated stubs end
}

extension UIStackView.Alignment {
    public static var top: UIStackView.Alignment { .leading }
    public static var bottom: UIStackView.Alignment { .trailing }
}
