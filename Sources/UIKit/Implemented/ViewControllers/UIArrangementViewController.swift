import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims

/// A container that places a primary and a secondary view controller by an arrangement: side by side
/// (`.split`) or the secondary over the primary at an edge (`.overlay`). A split tries its axes in turn
/// (horizontal first) and takes the first where every view's minimum fits; when none fits, as on a phone
/// in portrait, it hides views from the lowest `layoutPriority` up until the rest fit, like iOS. Arrangements
/// other than these two are laid out as the default split.
@preconcurrency @MainActor open class UIArrangementViewController: UIViewController {
    public convenience init() { self.init(nibName: nil, bundle: nil) }
    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) { super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil) }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    private var _controllers: [(placement: ViewPlacement, controller: UIViewController)] = []
    private var _arrangement: any _ArrangementLayout = UISplitArrangement()
    private var _states: [ViewPlacement: ViewState] = [:]

    public final func placement(for viewController: UIViewController) -> UIArrangementViewController.ViewPlacement? {
        _controllers.first { $0.controller === viewController }?.placement
    }

    public final func setViewController(_ viewController: UIViewController?, for placement: UIArrangementViewController.ViewPlacement, animated: Bool = false) {
        if let i = _controllers.firstIndex(where: { $0.placement == placement }) {
            let old = _controllers[i].controller
            if old === viewController { return }
            _controllers.remove(at: i)
            old.willMove(toParent: nil)
            old.view.removeFromSuperview()
            old.removeFromParent()
        }
        guard let viewController else { _relayout(animated: animated); return }
        // A controller lives at one placement.
        if let j = _controllers.firstIndex(where: { $0.controller === viewController }) { _controllers.remove(at: j) }
        if viewController.parent !== self {
            viewController.willMove(toParent: nil)
            viewController.view.removeFromSuperview()
            viewController.removeFromParent()
            addChild(viewController)
        }
        _controllers.append((placement, viewController))
        _controllers.sort { $0.placement._order < $1.placement._order }
        if isViewLoaded {
            view.addSubview(viewController.view)
            viewController.didMove(toParent: self)
            _relayout(animated: animated)
        } else {
            viewController.didMove(toParent: self)
        }
    }

    public final func state(for placement: UIArrangementViewController.ViewPlacement) -> UIArrangementViewController.ViewState? {
        guard _controllers.contains(where: { $0.placement == placement }) else { return nil }
        if let state = _states[placement] { return state }
        if isViewLoaded { _layoutChildren() }
        return _states[placement]
    }

    public final func updateArrangement<A>(_ arrangement: A, animated: Bool = false) where A : UIArrangementViewController.Arrangement {
        _arrangement = (arrangement as? _ArrangementLayout) ?? UISplitArrangement()
        _relayout(animated: animated)
    }

    public final func viewController(for placement: UIArrangementViewController.ViewPlacement) -> UIViewController? {
        _controllers.first { $0.placement == placement }?.controller
    }

    open override func viewDidLoad() {
        super.viewDidLoad()
        for (_, vc) in _controllers where vc.viewIfLoaded?.superview !== view { view.addSubview(vc.view) }
    }

    open override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        _layoutChildren()
    }

    private func _relayout(animated: Bool) {
        guard isViewLoaded else { _states = [:]; return }
        if animated, view.window != nil {
            UIView.animate(withDuration: 0.35, delay: 0, options: [.beginFromCurrentState]) { self._layoutChildren() }
        } else {
            _layoutChildren()
        }
    }

    private func _layoutChildren() {
        let items = _controllers.map { _ArrangedItem(placement: $0.placement, controller: $0.controller) }
        let result = _arrangement._layout(items, in: view.bounds)
        _states = [:]
        for item in items {
            guard let (frame, state) = result[item.placement] else { continue }
            _states[item.placement] = state
            let v = item.controller.view!
            if v.superview !== view { view.addSubview(v) }
            v.isHidden = state.isHidden
            if !state.isHidden { v.frame = frame }
        }
        // Higher z-index views go in front.
        for item in items.sorted(by: { (result[$0.placement]?.1.zIndex ?? 0) < (result[$1.placement]?.1.zIndex ?? 0) }) {
            view.bringSubviewToFront(item.controller.view)
        }
    }
}

extension UIArrangementViewController {
    // The Arrangement protocol is declared by the generator, word for word from the SDK.

    public struct ViewPlacement: Equatable, Hashable, Sendable {
        let _order: Int
        public static var primary: UIArrangementViewController.ViewPlacement { ViewPlacement(_order: 0) }
        public static var secondary: UIArrangementViewController.ViewPlacement { ViewPlacement(_order: 1) }
    }

    public struct ViewState {
        public var isHidden: Bool
        public var splitAxis: UIAxis
        public var zIndex: Int
    }
}

extension UIArrangementViewController.Arrangement where Self == UIOverlayArrangement {
    public static var overlay: UIOverlayArrangement { UIOverlayArrangement() }
}

extension UIArrangementViewController.Arrangement where Self == UISplitArrangement {
    public static var split: UISplitArrangement { UISplitArrangement() }
}

@MainActor struct _ArrangedItem {
    let placement: UIArrangementViewController.ViewPlacement
    let controller: UIViewController
}

/// The arrangements UIKit knows how to lay out.
protocol _ArrangementLayout {
    @MainActor func _layout(_ items: [_ArrangedItem], in bounds: CGRect) -> [UIArrangementViewController.ViewPlacement: (CGRect, UIArrangementViewController.ViewState)]
}

// MARK: - Split

public struct UISplitArrangement: UIArrangementViewController.Arrangement {
    var _axes: UIAxis = [.horizontal, .vertical]
    var _properties: [UIArrangementViewController.ViewPlacement: ViewProperties] = [:]

    public init() {}

    /// The axes the views may be split along, tried horizontal first.
    public func axes(_ axes: UIAxis) -> UISplitArrangement {
        var copy = self
        copy._axes = axes
        return copy
    }

    public var defaultViewProperties: UISplitArrangement.ViewProperties { ViewProperties() }

    public mutating func setViewProperties(_ properties: UISplitArrangement.ViewProperties, for placement: UIArrangementViewController.ViewPlacement) {
        _properties[placement] = properties
    }

    public static var split: UISplitArrangement { UISplitArrangement() }
}

extension UISplitArrangement {
    public struct Dimension: Equatable, Hashable, Sendable {
        enum _Kind: Hashable, Sendable { case absolute(CGFloat), automatic, fractional(CGFloat), intrinsic }
        let _kind: _Kind
        public static func absolute(_ dimension: CGFloat) -> UISplitArrangement.Dimension { Dimension(_kind: .absolute(dimension)) }
        public static var automatic: UISplitArrangement.Dimension { Dimension(_kind: .automatic) }
        public static func fractional(_ dimension: CGFloat) -> UISplitArrangement.Dimension { Dimension(_kind: .fractional(dimension)) }
        public static var intrinsic: UISplitArrangement.Dimension { Dimension(_kind: .intrinsic) }

        /// The length this stands for along an axis `total` long, or nil for automatic.
        func _resolve(total: CGFloat, intrinsic: () -> CGFloat) -> CGFloat? {
            switch _kind {
            case .absolute(let v): return v
            case .fractional(let f): return f * total
            case .intrinsic: return intrinsic()
            case .automatic: return nil
            }
        }
    }

    public struct DimensionRange: Equatable, Hashable, Sendable {
        public init() {}
        public var maximum: UISplitArrangement.Dimension = .automatic
        public var minimum: UISplitArrangement.Dimension = .automatic
        public var preferred: UISplitArrangement.Dimension = .automatic
    }

    public struct ViewProperties {
        public var height = UISplitArrangement.DimensionRange()
        /// Views with lower priority are hidden first when the rest don't fit.
        public var layoutPriority: CGFloat = 0
        public var width = UISplitArrangement.DimensionRange()
    }

    /// The smallest length a view with an automatic minimum gets.
    static let _automaticMinimum: CGFloat = 320
}

extension UISplitArrangement: _ArrangementLayout {
    func _properties(for placement: UIArrangementViewController.ViewPlacement) -> ViewProperties {
        // By default the secondary gives way first.
        _properties[placement] ?? { var p = ViewProperties(); p.layoutPriority = placement == .primary ? 1 : 0; return p }()
    }

    @MainActor func _layout(_ items: [_ArrangedItem], in bounds: CGRect) -> [UIArrangementViewController.ViewPlacement: (CGRect, UIArrangementViewController.ViewState)] {
        typealias State = UIArrangementViewController.ViewState
        let axes: [UIAxis] = [UIAxis.horizontal, .vertical].filter { _axes.contains($0) }
        let tried = axes.isEmpty ? [UIAxis.horizontal] : axes
        func range(_ item: _ArrangedItem, _ axis: UIAxis) -> DimensionRange {
            axis == .horizontal ? _properties(for: item.placement).width : _properties(for: item.placement).height
        }
        func total(_ axis: UIAxis) -> CGFloat { axis == .horizontal ? bounds.width : bounds.height }
        func intrinsic(_ item: _ArrangedItem, _ axis: UIAxis) -> CGFloat {
            let preferred = item.controller.preferredContentSize
            let size = preferred == .zero ? item.controller.view.intrinsicContentSize : preferred
            let v = axis == .horizontal ? size.width : size.height
            return v > 0 ? v : 0
        }
        func minimum(_ item: _ArrangedItem, _ axis: UIAxis, count: Int) -> CGFloat {
            let t = total(axis)
            let r = range(item, axis)
            if let explicit = r.minimum._resolve(total: t, intrinsic: { intrinsic(item, axis) }) { return explicit }
            // With one view showing, an automatic minimum is nothing: it fills the container. Otherwise it's
            // 320 points, or the preferred length when that's less.
            guard count > 1 else { return 0 }
            return min(Self._automaticMinimum, r.preferred._resolve(total: t) { intrinsic(item, axis) } ?? .greatestFiniteMagnitude)
        }
        func fits(_ shown: [_ArrangedItem], _ axis: UIAxis) -> Bool {
            shown.reduce(0) { $0 + minimum($1, axis, count: shown.count) } <= total(axis) + 0.5
        }

        var shown = items
        var axis = tried[0]
        if let fitting = tried.first(where: { fits(shown, $0) }) {
            axis = fitting
        } else {
            // Hide views from the lowest priority up until the rest fit along the first axis.
            // Ties hide the later placement (the secondary before the primary).
            let byPriority = items.sorted {
                let a = _properties(for: $0.placement).layoutPriority, b = _properties(for: $1.placement).layoutPriority
                return a != b ? a < b : $0.placement._order > $1.placement._order
            }
            for item in byPriority where shown.count > 1 && !fits(shown, axis) {
                shown.removeAll { $0.placement == item.placement }
            }
        }

        // Lengths: preferred where given (clamped), the rest share what's left, within their own ranges.
        let t = total(axis)
        var lengths: [CGFloat] = []
        var flexible: [Int] = []
        for (i, item) in shown.enumerated() {
            let r = range(item, axis)
            let lo = minimum(item, axis, count: shown.count)
            let hi = r.maximum._resolve(total: t) { intrinsic(item, axis) } ?? .greatestFiniteMagnitude
            if let p = r.preferred._resolve(total: t, intrinsic: { intrinsic(item, axis) }) {
                lengths.append(min(max(p, lo), hi))
            } else {
                lengths.append(lo)
                flexible.append(i)
            }
        }
        var remaining = t - lengths.reduce(0, +)
        if remaining > 0 {
            // Share the space out, a view at its maximum passing its share on.
            var open = flexible.isEmpty ? Array(shown.indices) : flexible
            while remaining > 0.5, !open.isEmpty {
                let share = remaining / CGFloat(open.count)
                var next: [Int] = []
                for i in open {
                    let item = shown[i]
                    let hi = range(item, axis).maximum._resolve(total: t) { intrinsic(item, axis) } ?? .greatestFiniteMagnitude
                    let add = min(share, hi - lengths[i])
                    lengths[i] += add
                    remaining -= add
                    if lengths[i] < hi - 0.5 { next.append(i) }
                }
                if next.count == open.count { break }
                open = next
            }
        } else if remaining < 0 {
            // Too long: shrink from the lowest priority view, down to its minimum.
            let order = shown.indices.sorted { _properties(for: shown[$0].placement).layoutPriority < _properties(for: shown[$1].placement).layoutPriority }
            for i in order where remaining < 0 {
                let lo = minimum(shown[i], axis, count: shown.count)
                let cut = min(-remaining, max(0, lengths[i] - lo))
                lengths[i] -= cut
                remaining += cut
            }
        }

        var result: [UIArrangementViewController.ViewPlacement: (CGRect, State)] = [:]
        var offset: CGFloat = 0
        for (i, item) in shown.enumerated() {
            let frame = axis == .horizontal
                ? CGRect(x: bounds.minX + offset, y: bounds.minY, width: lengths[i], height: bounds.height)
                : CGRect(x: bounds.minX, y: bounds.minY + offset, width: bounds.width, height: lengths[i])
            offset += lengths[i]
            result[item.placement] = (frame.integral, State(isHidden: false, splitAxis: axis, zIndex: 0))
        }
        for item in items where result[item.placement] == nil {
            result[item.placement] = (.zero, State(isHidden: true, splitAxis: axis, zIndex: 0))
        }
        return result
    }
}

// MARK: - Overlay

public struct UIOverlayArrangement: UIArrangementViewController.Arrangement {
    var _axes: UIAxis = [.horizontal, .vertical]
    var _properties: [UIArrangementViewController.ViewPlacement: ViewProperties] = [:]

    public init() {}

    /// The axes along which an overlaid view may span less than the container.
    public func axes(_ axes: UIAxis) -> UIOverlayArrangement {
        var copy = self
        copy._axes = axes
        return copy
    }

    public var defaultViewProperties: UIOverlayArrangement.ViewProperties { ViewProperties() }

    public static var overlay: UIOverlayArrangement { UIOverlayArrangement() }

    public mutating func setViewProperties(_ properties: UIOverlayArrangement.ViewProperties, for placement: UIArrangementViewController.ViewPlacement) {
        _properties[placement] = properties
    }
}

extension UIOverlayArrangement {
    public struct ViewProperties {
        /// The edges the view is pinned to: all of them fills the container; one edge makes a panel along it.
        public var edge: NSDirectionalRectEdge = .all
    }
}

extension UIOverlayArrangement: _ArrangementLayout {
    func _properties(for placement: UIArrangementViewController.ViewPlacement) -> ViewProperties {
        _properties[placement] ?? ViewProperties(edge: placement == .primary ? .all : .trailing)
    }

    @MainActor func _layout(_ items: [_ArrangedItem], in bounds: CGRect) -> [UIArrangementViewController.ViewPlacement: (CGRect, UIArrangementViewController.ViewState)] {
        var result: [UIArrangementViewController.ViewPlacement: (CGRect, UIArrangementViewController.ViewState)] = [:]
        for (z, item) in items.enumerated() {
            var edge = _properties(for: item.placement).edge
            if edge.isEmpty { edge = .all }
            let rtl = item.controller.view.effectiveUserInterfaceLayoutDirection == .rightToLeft
            let leading = edge.contains(.leading), trailing = edge.contains(.trailing)
            let top = edge.contains(.top), bottom = edge.contains(.bottom)
            let preferred = item.controller.preferredContentSize
            var frame = bounds
            var axis: UIAxis = []
            // Pinned to one side of a pair, the view takes its preferred length (or a third, at least 320).
            if leading != trailing, _axes.contains(.horizontal) {
                let w = min(bounds.width, preferred.width > 0 ? preferred.width : max(320, bounds.width / 3))
                frame.size.width = w
                frame.origin.x = (leading != rtl) ? bounds.minX : bounds.maxX - w
                axis.insert(.horizontal)
            }
            if top != bottom, _axes.contains(.vertical) {
                let h = min(bounds.height, preferred.height > 0 ? preferred.height : max(320, bounds.height / 3))
                frame.size.height = h
                frame.origin.y = top ? bounds.minY : bounds.maxY - h
                axis.insert(.vertical)
            }
            result[item.placement] = (frame.integral, UIArrangementViewController.ViewState(isHidden: false, splitAxis: axis, zIndex: z))
        }
        return result
    }
}
