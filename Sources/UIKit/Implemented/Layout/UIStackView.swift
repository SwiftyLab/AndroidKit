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
/// README's Auto Layout section.
@MainActor open class UIStackView: UIView {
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
        NSLayoutConstraint.deactivate(_arrangementConstraints)
        _arrangementConstraints = []
        for g in _spacingGuides { removeLayoutGuide(g) }
        _spacingGuides = []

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

        let views = _arranged.filter { $0.superview === self }
        let visible = views.filter { !$0.isHidden }
        for v in views where v.isHidden {
            add(v, size, constant: 0, "UISV-hiding")
            add(v, lead, .equal, canvas, lead, "UISV-hiding")
            add(v, crossLead, .equal, canvas, crossLead, "UISV-hiding")
        }

        // The stack hugs its content where nothing else sizes it.
        add(canvas, size, constant: 0, priority: UILayoutPriority(1), "UISV-canvas-fit")
        add(canvas, crossSize, constant: 0, priority: UILayoutPriority(1), "UISV-canvas-fit")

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
                    add(g, size, .equal, firstGuide, size, priority: UILayoutPriority(999), "UISV-distributing")
                } else {
                    firstGuide = g
                }
                // Cross-axis placement, so the guide's frame is determined.
                add(g, crossLead, .equal, canvas, crossLead, "UISV-distributing-edge")
                add(g, crossSize, constant: 0, "UISV-distributing-edge")
            }
        }

        // Across the axis.
        let baseline = horizontal && (alignment == .firstBaseline || alignment == .lastBaseline)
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

        _arrangementConstraints = cs
        NSLayoutConstraint.activate(cs)
    }

    // MARK: @generated stubs begin UIStackView
    // MARK: @generated stubs end
}

extension UIStackView.Alignment {
    public static var top: UIStackView.Alignment { .leading }
    public static var bottom: UIStackView.Alignment { .trailing }
}
